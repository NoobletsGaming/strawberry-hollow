extends "res://tests/sandboxed_test.gd"

const AdapterScript := preload("res://features/vegetation/brush_authoring/foliage_world_authoring_adapter.gd")
const IntentScript := preload("res://features/vegetation/brush_authoring/foliage_stroke_intent.gd")
const LibraryScript := preload("res://features/vegetation/brush_authoring/my_brushes_library.gd")
const CatalogScript := preload("res://features/world_loading/authored_world_catalog.gd")
const Format := preload("res://addons/sh_world_format/world_format.gd")

const TEST_DIR := "user://test_foliage_authoring"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_recipe_validation()
	_library_round_trip()
	_catalog_provenance_policy()
	var adapter := AdapterScript.new() as FoliageWorldAuthoringAdapter
	var snapshot := _snapshot(true)
	_cluster_member_spacing_check(adapter)
	var stroke := _stroke("00000000-0000-4000-8000-000000000167", 51,
		[Vector3(-2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0)], 2.8, 1.4, 2)
	var first := adapter.build_patch_plan(stroke, snapshot)
	var second := adapter.build_patch_plan(stroke, snapshot)
	_check(first != null and second != null,
		"A bounded Forest Floor stroke becomes a typed patch")
	if first != null and second != null:
		_check(first.feature_kind == &"foliage"
			and first.changed_chunks == second.changed_chunks,
			"The same seed and stroke replay to identical placements")
		_check(first.changed_cells.has(Vector2i(-1, 0))
			and first.changed_cells.has(Vector2i(0, 0)),
			"A stroke across the signed origin changes both owner cells")
		var changed_lookup: Dictionary = {}
		for cell: Vector2i in first.changed_cells:
			changed_lookup[cell] = true
		var reads_are_disjoint := true
		for cell: Vector2i in first.read_cells:
			reads_are_disjoint = reads_are_disjoint and not changed_lookup.has(cell)
		_check(reads_are_disjoint, "Neighbour dependencies stay read-only")
		var after := _apply_plan(snapshot, first)
		_check(adapter.validate_patch(snapshot, after, first).is_empty(),
			"Only trusted, painted plant additions pass patch validation")
		await _preview_stage_lifecycle(adapter, snapshot, first)
		var first_ids := _painted_ids(after)
		_check(first_ids.size() > 0 and first_ids.size() <= AdapterScript.MAX_PLACEMENTS_PER_STROKE,
			"The stroke adds a bounded, stable set of plants")
		var first_visuals := adapter.preview_visuals(snapshot, first)
		var repeated_visuals := adapter.preview_visuals(snapshot, second)
		_check(int(first_visuals.get("total_count", -1)) == first_ids.size()
			and first_visuals.get("placements", []) == repeated_visuals.get("placements", []),
			"The disposable visual preview uses deterministic planned plant transforms")
		var hand_id := "00000000-0000-4000-8000-000000000099"
		var hand_chunk: Dictionary = after.chunks[Vector2i(0, 0)].duplicate(true)
		hand_chunk.placements.append(_hand_record(hand_id, Vector3(0.2, 0.0, 0.2)))
		after.chunks[Vector2i(0, 0)] = hand_chunk
		var second_stroke := _stroke("00000000-0000-4000-8000-000000000168", 98,
			[Vector3(-2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0)], 3.6, 1.4, 1)
		var gap_plan := adapter.build_patch_plan(second_stroke, after)
		_check(gap_plan != null, "A later brush can fill remaining open sites")
		if gap_plan != null:
			var gap_after := _apply_plan(after, gap_plan)
			var preserved_hand := false
			for record: Dictionary in gap_after.chunks[Vector2i(0, 0)].placements:
				if str(record.get("placement_id", "")) == hand_id:
					preserved_hand = true
			_check(preserved_hand,
				"The later brush preserves nearby hand-placed content")
			var gap_ids := _painted_ids(gap_after)
			_check(gap_ids.size() >= first_ids.size(),
				"Gap filling keeps existing painted plants and adds into open sites")
			_check(adapter.validate_patch(after, gap_after, gap_plan).is_empty(),
				"Gap filling validates as additions only")
			var erase := _stroke("00000000-0000-4000-8000-000000000169", 6,
				[Vector3(-2.0, 0.0, 0.0), Vector3(2.0, 0.0, 0.0)], 4.0, 1.4, 1,
				IntentScript.Operation.ERASE)
			var erase_plan := adapter.build_patch_plan(erase, gap_after)
			_check(erase_plan != null, "The erase brush creates a selective patch")
			var erased: Dictionary = {}
			if erase_plan != null:
				erased = _apply_plan(gap_after, erase_plan)
				_check(_painted_ids(erased).is_empty(),
					"Painted-only erase removes the generated plants in range")
				var kept_hand := false
				for record: Dictionary in erased.chunks[Vector2i(0, 0)].placements:
					if str(record.get("placement_id", "")) == hand_id:
						kept_hand = true
				_check(kept_hand and adapter.validate_patch(gap_after, erased, erase_plan).is_empty(),
					"Painted-only erase preserves the hand-placed plant")
		var invalid := first.changed_chunks.duplicate(true)
		var cell: Vector2i = first.changed_cells[0]
		var tampered: Dictionary = invalid[cell].duplicate(true)
		tampered["height_samples_m"] = []
		invalid[cell] = tampered
		var tampered_plan := WorldAuthoringEdits.PatchPlan.new(&"foliage", invalid)
		tampered_plan._bind_adapter(adapter)
		_check(not adapter.validate_patch(snapshot, _apply_plan(snapshot, tampered_plan), tampered_plan).is_empty(),
			"Foliage patches cannot change terrain payloads")
	var empty_recipe := _stroke("00000000-0000-4000-8000-000000000170", 52,
		[Vector3(4.0, 0.0, 4.0)], 1.8, 1.2, 1)
	empty_recipe.recipe["species"] = [{"asset_id": "nature.plant.moss_tuft", "share": 0}]
	var empty_plan := adapter.build_patch_plan(empty_recipe, snapshot)
	_check(empty_plan == null and adapter.last_build_code() == &"no_foliage_changes",
		"Independent shares retain open ground when their total is zero")
	var too_large := _stroke("00000000-0000-4000-8000-000000000171", 53,
		[Vector3.ZERO, Vector3(128.0, 0.0, 128.0)], 4.0, 0.35, 5)
	_check(adapter.build_patch_plan(too_large, snapshot) == null,
		"Candidate work is bounded before constructing a dense patch")
	_typical_stroke_benchmark(adapter, snapshot)
	_dense_stroke_benchmark(adapter, snapshot)
	_finish()


func _recipe_validation() -> void:
	var library := LibraryScript.new() as MyBrushesLibrary
	var recipe := library.default_recipe()
	_check(LibraryScript.validate_recipe_data(recipe), "The built-in Forest Floor recipe is valid")
	var reduced := recipe.duplicate(true)
	reduced["species"] = [{"asset_id": "nature.plant.moss_tuft", "share": 35}]
	_check(LibraryScript.validate_recipe_data(reduced),
		"Independent recipe shares may leave an empty-site chance")
	var overfull := reduced.duplicate(true)
	overfull["species"] = [
		{"asset_id": "nature.plant.moss_tuft", "share": 70},
		{"asset_id": "nature.flower.wildflower_sprout", "share": 40},
	]
	_check(not LibraryScript.validate_recipe_data(overfull),
		"Recipe shares over 100 percent are rejected")


func _preview_stage_lifecycle(
	adapter: FoliageWorldAuthoringAdapter,
	snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan
) -> void:
	var stage_parent := Node3D.new()
	stage_parent.name = "FoliagePreviewLeaseTest"
	root.add_child(stage_parent)
	var stage_root := Node3D.new()
	stage_parent.add_child(stage_root)
	var after := _apply_plan(snapshot, plan)
	var lease: Variant = adapter.stage_patch(stage_root, snapshot, after, plan)
	var container := lease.get("container") as Node3D if lease is Dictionary else null
	var sample: Dictionary = adapter.preview_visuals(snapshot, plan)
	_check(lease is Dictionary and is_instance_valid(container)
		and container.get_parent() == stage_parent
		and container.get_child_count() == sample.get("placements", []).size(),
		"Prepare stages exact planned flower scenes in a separate bounded preview layer")
	var has_overlay := false
	if is_instance_valid(container):
		for preview: Node in container.get_children():
			if preview.get_child_count() > 0 and _contains_preview_overlay(preview.get_child(0)):
				has_overlay = true
				break
	_check(has_overlay, "The staged plants use the shared translucent disposable preview")
	_check(adapter.rollback_patch(stage_root, lease)
		and is_instance_valid(container) and container.is_queued_for_deletion(),
		"Cancelling the workspace preview rolls its stage lease back")
	await process_frame
	var committed_lease: Variant = adapter.stage_patch(stage_root, snapshot, after, plan)
	var committed_container := committed_lease.get("container") as Node3D \
		if committed_lease is Dictionary else null
	_check(adapter.commit_patch(stage_root, committed_lease),
		"The foliage preview lease participates in the atomic edit commit")
	adapter.finalize_patch(stage_root, committed_lease)
	_check(is_instance_valid(committed_container)
		and committed_container.is_queued_for_deletion(),
		"Finalizing a successful commit releases all disposable plant ghosts")
	stage_parent.queue_free()
	await process_frame


func _contains_preview_overlay(node: Node) -> bool:
	if node is GeometryInstance3D \
			and (node as GeometryInstance3D).material_overlay != null:
		return true
	for child: Node in node.get_children():
		if _contains_preview_overlay(child):
			return true
	return false


func _library_round_trip() -> void:
	var scope := SaveScope.new(TEST_DIR)
	var library := LibraryScript.new() as MyBrushesLibrary
	_check(scope.register(library), "The brush library registers in the app-style save scope")
	var extra := library.save_as_new({
		"id": "scratch",
		"name": "Soft Fern",
		"favorite": false,
		"species": [{"asset_id": "nature.plant.moss_tuft", "share": 62}],
	})
	_check(not extra.is_empty() and library.toggle_favorite(str(extra.get("id", ""))),
		"A saved brush can be copied into the library and favorited")
	_check(scope.write(library), "The app-scope recipe record writes through SaveHub storage")
	scope.close()
	var reopened_scope := SaveScope.new(TEST_DIR)
	var reopened := LibraryScript.new() as MyBrushesLibrary
	_check(reopened_scope.register(reopened) and reopened.load_result == SaveLoad.Result.SAVE,
		"My Brushes reloads through its SaveParticipant")
	var saved := reopened.recipe(str(extra.get("id", "")))
	_check(bool(saved.get("favorite", false)) and saved.get("species", []).size() == 1,
		"The user recipe and favorite state survive reopening")
	reopened_scope.close()


func _stroke(id: String, seed: int, points: Array[Vector3], radius: float,
		spacing: float, density: int, operation: int = IntentScript.Operation.PAINT) -> FoliageStrokeIntent:
	return IntentScript.new(operation, points, LibraryScript.new().default_recipe(),
		radius, spacing, density, true, seed, id) as FoliageStrokeIntent


func _cluster_member_spacing_check(adapter: FoliageWorldAuthoringAdapter) -> void:
	const spacing := 1.2
	const seed := 137
	var stroke := _stroke("00000000-0000-4000-8000-000000000172", seed,
		[Vector3.ZERO], 1.0, spacing, 5)
	stroke.feathered = false
	stroke.recipe["species"] = [{"asset_id": "nature.plant.moss_tuft", "share": 100}]
	var center := adapter._site_jitter(seed, 0, 0, spacing)
	var member_offset := adapter._group_offset(seed, 0, 0, 0, spacing, 5)
	var hand_position := center + member_offset + member_offset.normalized() * 0.8
	var snapshot := _snapshot(false)
	var hand_cell := Format.cell_for_position(Vector3(hand_position.x, 0.0, hand_position.y))
	var hand_chunk: Dictionary = snapshot.chunks[hand_cell].duplicate(true)
	var hand_id := "00000000-0000-4000-8000-000000000173"
	hand_chunk.placements.append(_hand_record(hand_id,
		Vector3(hand_position.x, 0.0, hand_position.y)))
	snapshot.chunks[hand_cell] = hand_chunk
	var plan := adapter.build_patch_plan(stroke, snapshot)
	var respects_spacing := plan != null
	if plan != null:
		var after := _apply_plan(snapshot, plan)
		for record: Dictionary in after.chunks[hand_cell].placements:
			if str(record.get("placement_id", "")) == hand_id:
				continue
			var overrides: Dictionary = record.get("overrides", {})
			if float(overrides.get("brush_origin", 0.0)) != 1.0:
				continue
			var position_values: Array = record.get("position_m", [])
			var world_position := Format.world_for_position(hand_cell,
				Vector3(position_values[0], position_values[1], position_values[2]))
			if Vector2(world_position.x, world_position.z).distance_to(hand_position) < spacing * 0.72:
				respects_spacing = false
	_check(respects_spacing,
		"Every cluster member respects hand-placement spacing")


func _dense_stroke_benchmark(adapter: FoliageWorldAuthoringAdapter, snapshot: Dictionary) -> void:
	var points: Array[Vector3] = []
	const point_count := 256
	for index in point_count:
		var t := float(index) / float(point_count - 1)
		points.append(Vector3(lerpf(-12.0, 12.0, t), 0.0, 0.0))
	var stroke := _stroke("00000000-0000-4000-8000-000000000174", 139, points,
		5.0, 0.45, 1)
	stroke.feathered = false
	stroke.recipe["species"] = [{"asset_id": "nature.plant.moss_tuft", "share": 60}]
	var started := Time.get_ticks_usec()
	var plan := adapter.build_patch_plan(stroke, snapshot)
	var elapsed_usec := Time.get_ticks_usec() - started
	var plant_count := int(plan.diagnostics.get("placement_count", 0)) if plan != null else 0
	var visual_preview := adapter.preview_visuals(snapshot, plan) \
		if plan != null else {"placements": [], "total_count": 0}
	var bounds: AABB = adapter._stroke_bounds(stroke)
	var min_site_x := floori(bounds.position.x / stroke.spacing_m)
	var max_site_x := floori(bounds.end.x / stroke.spacing_m)
	var min_site_z := floori(bounds.position.z / stroke.spacing_m)
	var max_site_z := floori(bounds.end.z / stroke.spacing_m)
	var candidate_count := (max_site_x - min_site_x + 1) * (max_site_z - min_site_z + 1)
	print("FOLIAGE_DENSE_STROKE: %.2f ms, %d candidates in 256 points, %d plants" % [
		float(elapsed_usec) / 1000.0, candidate_count, plant_count])
	_check(plan != null and plant_count > 500 \
		and plant_count <= AdapterScript.MAX_PLACEMENTS_PER_STROKE,
		"A dense bounded stroke completes within the per-stroke placement cap")
	_check(int(visual_preview.get("total_count", -1)) == plant_count
		and visual_preview.get("placements", []).size() <= AdapterScript.MAX_PREVIEW_VISUALS,
		"Dense preview visuals preserve planned count with a bounded scene sample")


func _typical_stroke_benchmark(adapter: FoliageWorldAuthoringAdapter,
		snapshot: Dictionary) -> void:
	var points: Array[Vector3] = []
	const point_count := 32
	for index in point_count:
		var t := float(index) / float(point_count - 1)
		points.append(Vector3(lerpf(-4.0, 4.0, t), 0.0, 0.0))
	var stroke := _stroke("00000000-0000-4000-8000-000000000175", 151, points,
		6.0, 1.8, 1)
	var started := Time.get_ticks_usec()
	var plan := adapter.build_patch_plan(stroke, snapshot)
	var elapsed_usec := Time.get_ticks_usec() - started
	var plant_count := int(plan.diagnostics.get("placement_count", 0)) if plan != null else 0
	print("FOLIAGE_TYPICAL_STROKE: %.2f ms, 32 points, mixed Forest Floor, %d plants" % [
		float(elapsed_usec) / 1000.0, plant_count])
	_check(plan != null and plant_count > 0 \
		and plant_count <= AdapterScript.MAX_PLACEMENTS_PER_STROKE,
		"A typical mixed Forest Floor preview produces a bounded patch")
	if plan != null:
		var visuals := adapter.preview_visuals(snapshot, plan)
		_check(visuals.get("placements", []).size() == plant_count,
			"A typical stroke previews every planned plant in-world")


func _catalog_provenance_policy() -> void:
	var catalog := CatalogScript.format_catalog()
	_check(int(catalog.get("minor", 0)) >= 3,
		"The game catalog supports brush provenance introduced in minor 3")
	_check(CatalogScript.is_foliage_brush_asset("nature.flower.painted_mixed")
		and CatalogScript.is_foliage_brush_asset("nature.plant.moss_tuft"),
		"Ground-scale blossoms and moss are trusted brush ingredients")
	_check(not CatalogScript.is_foliage_brush_asset("nature.flower.floating_petals")
		and not CatalogScript.is_foliage_brush_asset("nature.moss.creek_bank")
		and not CatalogScript.is_foliage_brush_asset("nature.tree.ancient_oak"),
		"Floating, mound and tree records are excluded from the brush policy")
	var clover_definition := CatalogScript.asset_definition("nature.plant.painted_clover")
	var origin_rule: Dictionary = clover_definition.get("overrides", {}).get("brush_origin", {})
	_check(int(origin_rule.get("min_catalog_minor", 0)) == 3
		and catalog.get("assets", {}).get("nature.plant.painted_clover", {}) \
			.get("overrides", {}).get("brush_origin", {}).get("min_catalog_minor", 0) == 3,
		"The formatted catalog whitelists typed brush provenance at minor 3")
	var chunk := {"placements": [{
		"asset_id": "nature.plant.painted_clover",
		"overrides": {"brush_origin": 1.0},
	}]}
	_check(CatalogScript.required_catalog_minor_for_chunk(chunk) == 3,
		"Saving painted foliage promotes its chunk to catalog minor 3")


func _snapshot(include_hand: bool) -> Dictionary:
	var chunks: Dictionary = {}
	for z in range(-1, 2):
		for x in range(-1, 2):
			var heights: Array[float] = []
			heights.resize(4096)
			heights.fill(0.0)
			var placements: Array = []
			if include_hand and x == 0 and z == 0:
				placements.append(_hand_record("00000000-0000-4000-8000-000000000098",
					Vector3(30.0, 0.0, 30.0)))
			chunks[Vector2i(x, z)] = {
				"cell": [x, z],
				"height_samples_m": heights,
				"placements": placements,
			}
	return {
		"manifest": {
			"level_id": "fe2393fa-6c82-4e4c-993f-147bdf57fac8",
			"catalog": {"id": "sh.chibi", "major": 1, "min_minor": 0},
			"bounds_cells": {"min": [-1, -1], "max": [1, 1]},
		},
		"chunks": chunks,
	}


func _hand_record(id: String, world_position: Vector3) -> Dictionary:
	var local := Format.local_for_position(world_position)
	return {
		"placement_id": id,
		"asset_id": "nature.plant.moss_tuft",
		"position_m": [local.x, local.y, local.z],
		"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0,
		"overrides": {},
	}


func _apply_plan(snapshot: Dictionary, plan: WorldAuthoringEdits.PatchPlan) -> Dictionary:
	var after := snapshot.duplicate(true)
	for cell: Vector2i in plan.changed_cells:
		after.chunks[cell] = plan.changed_chunks[cell].duplicate(true)
	return after


func _painted_ids(snapshot: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for chunk: Dictionary in snapshot.chunks.values():
		for record: Dictionary in chunk.get("placements", []):
			var overrides: Dictionary = record.get("overrides", {})
			if overrides.get("brush_origin", 0.0) == 1.0:
				ids.append(str(record.placement_id))
	return ids


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	else:
		print("PASS: " + message)


func _finish() -> void:
	print("=== FOLIAGE_AUTHORING_ADAPTER: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
