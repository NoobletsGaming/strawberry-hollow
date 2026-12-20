extends "res://tests/sandboxed_test.gd"

const Intent := preload("res://features/terrain/authoring/terrain_stroke_intent.gd")
const Brush := preload("res://addons/sh_terrain/brush.gd")
const Edits := preload("res://features/world_authoring/edits/world_authoring_edits.gd")

var _failed := false
var _checks := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var adapter_script: Script = load("res://features/terrain/authoring/terrain_authoring_adapter.gd")
	_check(adapter_script != null and adapter_script.can_instantiate(),
		"terrain game adapter script loads")
	if adapter_script == null or not adapter_script.can_instantiate():
		quit(1)
		return
	var baseline := _snapshot(true, true)
	var adapter: Variant = adapter_script.new(baseline, "seed-revision")
	var raise_intent := Intent.new(Brush.RAISE,
		[Vector3(-1.0, 0.0, -1.0), Vector3(1.0, 0.0, 1.0)],
		{"radius_m": 2.0, "strength": 1.0, "height_rate_m_per_m": 0.2})
	var plan: Variant = adapter.build_patch_plan(raise_intent, baseline)
	_check(plan != null and plan.changed_cells.size() == 4,
		"the typed terrain intent produces one four-cell continuous stroke")
	_check(plan != null and plan.adapter_instance_id == adapter.get_instance_id(),
		"the plan is bound to its trusted game adapter")
	if plan != null:
		var after := _after_snapshot(baseline, plan.changed_chunks)
		_check(adapter.validate_patch(baseline, after, plan).is_empty(),
			"valid height edits pass Chibi terrain policy")
		var reanchored: Dictionary = after.chunks[Vector2i(-1, 0)].placements[0]
		var reanchored_position: Array = reanchored.position_m
		var surface := Brush.sample_height(after, Vector2(-0.5, 1.0))
		_check(surface.ok and is_equal_approx(float(reanchored_position[1])
			- float(surface.data.height_m), 2.0),
			"height strokes preserve each nearby placement's existing terrain offset")
		var fixed_fixture: Dictionary = after.chunks[Vector2i(-1, 0)].placements[1]
		_check(fixed_fixture == baseline.chunks[Vector2i(-1, 0)].placements[1],
			"height strokes leave fixed fixture transforms unchanged")
		var inverse_replacements: Dictionary = {}
		for cell: Vector2i in plan.changed_cells:
			inverse_replacements[cell] = baseline.chunks[cell]
		var inverse_plan := Edits.PatchPlan.new(&"terrain",
			inverse_replacements, [], plan.bounds,
			{"inverse_of": 1, "original": plan.diagnostics})
		inverse_plan._bind_adapter(adapter)
		_check(adapter.validate_patch(after, baseline, inverse_plan).is_empty(),
			"undo and redo diagnostics preserve the terrain operation contract")
		var changed_chunk: Dictionary = after.chunks[Vector2i(-1, 0)].duplicate(true)
		changed_chunk.placements[0].scale = 999.0
		var changed_chunks: Dictionary = after.chunks.duplicate(false)
		changed_chunks[Vector2i(-1, 0)] = changed_chunk
		var bad_after := {"manifest": after.manifest, "chunks": changed_chunks}
		_check(adapter.validate_patch(baseline, bad_after, plan) == &"terrain_placement_contact_invalid",
			"terrain edits cannot change non-contact placement fields")

	var denied: Variant = adapter.build_patch_plan(Intent.new(Brush.PAINT,
		[Vector3.ZERO], {"radius_m": 1.0, "strength": 1.0, "texture_id": 5,
			"allowed_texture_ids": [0, 1, 2, 3, 4]}), baseline)
	_check(denied == null and adapter.last_build_code() == &"texture_not_allowed",
		"Chibi palette policy denies texture slots outside the five registered assets")

	var painted: Variant = adapter.build_patch_plan(Intent.new(Brush.PAINT,
		[Vector3.ZERO], {"radius_m": 1.0, "strength": 1.0, "soft_edge": false,
			"texture_id": 4, "allowed_texture_ids": [0, 1, 2, 3, 4]}), baseline)
	_check(painted != null and not painted.changed_chunks.is_empty(),
		"the interactive meadow palette slot can be painted")
	if painted != null:
		var painted_snapshot := _after_snapshot(baseline, painted.changed_chunks)
		var restore: Variant = adapter.build_patch_plan(Intent.new(Brush.RESTORE_MATERIAL,
			[Vector3.ZERO], {"radius_m": 1.0, "strength": 1.0,
				"soft_edge": false}), painted_snapshot)
		_check(restore != null and not restore.changed_chunks.is_empty(),
			"material restore is generated against the frozen seed, independent of current paint")
		if restore != null:
			for cell: Vector2i in restore.changed_cells:
				_check(not restore.changed_chunks[cell].has("control_samples_u32"),
					"restoring seed material removes the authored control override")

	var legacy_baseline := _snapshot(false)
	var legacy_chunk: Dictionary = legacy_baseline.chunks[Vector2i(0, 0)]
	var defaults: Array = adapter_script.effective_control_samples(Vector2i(0, 0),
		legacy_chunk, legacy_baseline)
	_check(defaults.size() == 4096 and int(defaults[0]) == 0,
		"a legacy seed without control maps renders the registered default texture")
	print("=== TERRAIN_AUTHORING_ADAPTER: %d checks, %s ===" % [
		_checks, "FAILED" if _failed else "passed",
	])
	quit(1 if _failed else 0)


func _snapshot(with_controls: bool, with_placement: bool = false) -> Dictionary:
	var chunks: Dictionary = {}
	for cell in [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 0)]:
		var heights: Array[float] = []
		heights.resize(4096)
		heights.fill(0.0)
		var chunk := {"cell": [cell.x, cell.y], "height_samples_m": heights,
			"placements": []}
		if with_placement and cell == Vector2i(-1, 0):
			chunk.placements.append({
				"placement_id": "00000000-0000-4000-8000-000000000001",
				"asset_id": "scenery.fungus_block",
				"position_m": [63.5, 2.0, 1.0],
				"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
				"scale": 1.0,
				"overrides": {},
			})
			chunk.placements.append({
				"placement_id": "00000000-0000-4000-8000-000000000002",
				"asset_id": "station.balance_beam",
				"position_m": [63.5, 3.0, 1.0],
				"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
				"scale": 1.0,
				"overrides": {"beam_length": 8.0},
			})
		if with_controls:
			var controls: Array[int] = []
			controls.resize(4096)
			controls.fill(0x08400000)
			chunk["control_samples_u32"] = controls
		chunks[cell] = chunk
	return {"manifest": {"bounds_cells": {"min": [-1, -1], "max": [0, 0]}},
		"chunks": chunks}


func _after_snapshot(before: Dictionary, changed_chunks: Dictionary) -> Dictionary:
	var chunks: Dictionary = before.chunks.duplicate(false)
	for cell: Vector2i in changed_chunks:
		chunks[cell] = changed_chunks[cell]
	return {"manifest": before.manifest, "chunks": chunks}


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)
