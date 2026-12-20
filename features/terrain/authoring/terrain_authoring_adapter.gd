class_name TerrainAuthoringAdapter
extends "res://features/world_authoring/world_authoring_feature_adapter.gd"
## Chibi terrain policy and Terrain3D bridge for the portable brush addon.

const BrushScript := preload("res://addons/sh_terrain/brush.gd")
const Terrain3DAdapterScript := preload("res://addons/sh_terrain/terrain3d_adapter.gd")
const WorldFormatScript := preload("res://addons/sh_world_format/world_format.gd")
const WorldCatalogScript := preload("res://features/world_loading/authored_world_catalog.gd")
const StrokeIntentScript := preload("res://features/terrain/authoring/terrain_stroke_intent.gd")
const WaterModelScript := preload("res://addons/sh_water/water_model.gd")
const PatchBuildJobScript := preload("res://features/world_authoring/edits/world_authoring_patch_build_job.gd")
const WaterRuntimeScript := preload("res://features/water/authoring/authored_terrain_water_runtime.gd")

const FEATURE_KIND: StringName = &"terrain"
const HEIGHT_OPERATIONS: Array[StringName] = [
	BrushScript.RAISE,
	BrushScript.LOWER,
	BrushScript.SMOOTH,
	BrushScript.FLATTEN,
	BrushScript.RESTORE_HEIGHT,
]
const MATERIAL_OPERATIONS: Array[StringName] = [
	BrushScript.PAINT,
	BrushScript.RESTORE_MATERIAL,
]

var _baseline_snapshot: Dictionary = {}
var _terrain_seed_revision_id := ""
var _last_build_code: StringName = &""
var _last_build_detail := ""


func _init(baseline_snapshot: Dictionary = {}, seed_revision_id: String = "") -> void:
	super(FEATURE_KIND)
	if baseline_snapshot.get("manifest") is Dictionary \
			and baseline_snapshot.get("chunks") is Dictionary:
		_baseline_snapshot = baseline_snapshot.duplicate(true)
	_terrain_seed_revision_id = seed_revision_id


func terrain_seed_revision_id() -> String:
	return _terrain_seed_revision_id


func accepts_intent(intent: Variant) -> bool:
	if not intent is RefCounted or intent.get_script() != StrokeIntentScript:
		return false
	return intent.operation in HEIGHT_OPERATIONS or intent.operation in MATERIAL_OPERATIONS


func build_patch_plan(
	intent: Variant,
	snapshot: Dictionary
) -> WorldAuthoringEdits.PatchPlan:
	_last_build_code = &""
	_last_build_detail = ""
	if not accepts_intent(intent):
		_last_build_code = &"unsupported_operation"
		_last_build_detail = "The terrain stroke request is unsupported."
		return null
	if _baseline_snapshot.is_empty():
		_last_build_code = &"baseline_unavailable"
		_last_build_detail = "The immutable terrain baseline is unavailable."
		return null
	var stroke: Variant = intent
	var result: BrushScript.Result = BrushScript.build_patch(snapshot,
		_baseline_snapshot, stroke.operation, stroke.points, stroke.settings)
	if result == null or not result.ok:
		_last_build_code = result.code if result != null else &"invalid_stroke"
		_last_build_detail = result.detail if result != null else "Terrain brush could not build a patch."
		return null
	var bounds: Array[AABB] = []
	for bounds_variant: Variant in result.data.bounds:
		if bounds_variant is AABB:
			bounds.append(bounds_variant)
	var replacements: Dictionary = result.data.changed_chunks.duplicate(true)
	var read_cells: Array[Vector2i] = []
	read_cells.assign(result.data.read_cells)
	var diagnostics: Dictionary = result.data.diagnostics.duplicate(true)
	if stroke.operation in HEIGHT_OPERATIONS:
		var reanchor_result := _reanchor_terrain_placements(snapshot, replacements, read_cells)
		if not bool(reanchor_result.get("ok", false)):
			_last_build_code = StringName(str(reanchor_result.get("code", &"invalid_terrain_support")))
			_last_build_detail = str(reanchor_result.get("detail", "Terrain support could not be reconciled."))
			return null
		read_cells.append_array(reanchor_result.get("read_cells", []))
		diagnostics["reanchored_placements"] = int(reanchor_result.get("count", 0))
		var height_cells: Array[Vector2i] = []
		var source_chunks: Dictionary = snapshot.get("chunks", {})
		for cell_variant: Variant in replacements.keys():
			var cell: Vector2i = cell_variant
			var before_chunk: Dictionary = source_chunks.get(cell, {})
			var after_chunk: Dictionary = replacements[cell]
			if before_chunk.get("height_samples_m") != after_chunk.get("height_samples_m"):
				height_cells.append(cell)
		if not height_cells.is_empty():
			var after_chunks := source_chunks.duplicate(false)
			for cell_variant: Variant in replacements.keys():
				after_chunks[cell_variant] = replacements[cell_variant]
			var after_snapshot := {"manifest": snapshot.get("manifest", {}),
				"chunks": after_chunks}
			var water_result := WaterModelScript.reconcile_terrain_patch(snapshot,
				after_snapshot, height_cells)
			if not water_result.ok:
				_last_build_code = water_result.code
				_last_build_detail = water_result.detail
				return null
			for cell_variant: Variant in water_result.data.changed_chunks:
				replacements[cell_variant] = water_result.data.changed_chunks[cell_variant]
			read_cells.append_array(water_result.data.read_cells)
			bounds.append_array(water_result.data.bounds)
			diagnostics["water_reconciliation"] = water_result.data.diagnostics.duplicate(true)
	var plan := WorldAuthoringEdits.PatchPlan.new(FEATURE_KIND,
		replacements, read_cells, bounds, diagnostics)
	plan._bind_adapter(self)
	return plan


func build_patch_plan_async(intent: Variant,
		snapshot: Dictionary) -> WorldAuthoringEdits.PatchPlan:
	if not accepts_intent(intent):
		return build_patch_plan(intent, snapshot)
	var stroke: Variant = intent
	var frozen_intent := StrokeIntentScript.new(stroke.operation,
		stroke.points, stroke.settings)
	return await PatchBuildJobScript.build_async(self, frozen_intent,
		snapshot, self)


func last_build_code() -> StringName:
	return _last_build_code


func last_build_detail() -> String:
	return _last_build_detail


func _reanchor_terrain_placements(
	snapshot: Dictionary,
	replacements: Dictionary,
	read_cells: Array[Vector2i]
) -> Dictionary:
	var source_chunks: Variant = snapshot.get("chunks")
	if not source_chunks is Dictionary:
		return {"ok": false, "code": &"invalid_terrain_snapshot"}
	var height_cells: Array[Vector2i] = []
	for cell_variant: Variant in replacements.keys():
		var cell: Vector2i = cell_variant
		var old_chunk: Variant = source_chunks.get(cell)
		var new_chunk: Variant = replacements.get(cell)
		if old_chunk is Dictionary and new_chunk is Dictionary \
				and old_chunk.get("height_samples_m") != new_chunk.get("height_samples_m"):
			height_cells.append(cell)
	if height_cells.is_empty():
		return {"ok": true, "count": 0}
	var after_chunks: Dictionary = source_chunks.duplicate(false)
	for cell_variant: Variant in replacements.keys():
		after_chunks[cell_variant] = replacements[cell_variant]
	var after_snapshot := {"manifest": snapshot.get("manifest", {}), "chunks": after_chunks}
	var candidate_cells: Dictionary = {}
	for terrain_cell: Vector2i in height_cells:
		for offset_z in range(-1, 2):
			for offset_x in range(-1, 2):
				var candidate := terrain_cell + Vector2i(offset_x, offset_z)
				if source_chunks.has(candidate):
					candidate_cells[candidate] = true
	var reads: Dictionary = {}
	for cell in read_cells:
		reads[cell] = true
	var reanchored_count := 0
	for cell_variant: Variant in candidate_cells.keys():
		var cell: Vector2i = cell_variant
		var source_chunk: Dictionary = source_chunks[cell]
		var source_placements: Array = source_chunk.get("placements", [])
		if source_placements.is_empty():
			continue
		var mutable_chunk: Dictionary = {}
		var mutable_placements: Array = []
		for index in source_placements.size():
			var placement: Dictionary = source_placements[index]
			if not WorldCatalogScript.is_terrain_attached_asset(
					str(placement.get("asset_id", ""))):
				continue
			var local_position: Array = placement.get("position_m", [])
			if local_position.size() != 3:
				return {"ok": false, "code": &"invalid_terrain_placement"}
			var world_position := WorldFormatScript.world_for_position(cell,
				Vector3(float(local_position[0]), float(local_position[1]), float(local_position[2])))
			var xz := Vector2(world_position.x, world_position.z)
			var old_sample := BrushScript.sample_height(snapshot, xz)
			var new_sample := BrushScript.sample_height(after_snapshot, xz)
			if not old_sample.ok or not new_sample.ok:
				return {"ok": false, "code": &"terrain_support_unavailable",
					"detail": "A terrain-attached placement has no validated support sample."}
			var old_surface := float(old_sample.data.height_m)
			var new_surface := float(new_sample.data.height_m)
			if is_equal_approx(old_surface, new_surface):
				continue
			for sample_z in [floori(xz.y), floori(xz.y) + 1]:
				for sample_x in [floori(xz.x), floori(xz.x) + 1]:
					var support_cell := WorldFormatScript.cell_for_position(
						Vector3(float(sample_x), 0.0, float(sample_z)))
					if source_chunks.has(support_cell):
						reads[support_cell] = true
			var vertical_offset := float(local_position[1]) - old_surface
			var next_y := new_surface + vertical_offset
			if not is_finite(next_y) or absf(next_y) > WorldFormatScript.MAX_POSITION_METERS:
				return {"ok": false, "code": &"placement_position_out_of_range",
					"detail": "Terrain contact would move a placement outside world bounds."}
			if is_equal_approx(float(local_position[1]), next_y):
				continue
			if mutable_chunk.is_empty():
				mutable_chunk = replacements.get(cell, source_chunk).duplicate(true)
				mutable_placements = mutable_chunk.get("placements", []).duplicate(true)
			var changed_placement: Dictionary = mutable_placements[index]
			var changed_position: Array = changed_placement.position_m.duplicate()
			changed_position[1] = next_y
			changed_placement["position_m"] = changed_position
			mutable_placements[index] = changed_placement
			reanchored_count += 1
		if not mutable_chunk.is_empty():
			mutable_chunk["placements"] = mutable_placements
			replacements[cell] = mutable_chunk
	var resolved_reads: Array[Vector2i] = []
	for read_variant: Variant in reads.keys():
		var read_cell: Vector2i = read_variant
		if source_chunks.has(read_cell) and not replacements.has(read_cell):
			resolved_reads.append(read_cell)
	return {"ok": true, "count": reanchored_count, "read_cells": resolved_reads}


func validate_patch(
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan
) -> StringName:
	if plan == null or plan.feature_kind != FEATURE_KIND \
			or plan.adapter_instance_id != get_instance_id():
		return &"invalid_terrain_adapter"
	var before_chunks: Variant = before_snapshot.get("chunks")
	var after_chunks: Variant = after_snapshot.get("chunks")
	if not before_chunks is Dictionary or not after_chunks is Dictionary:
		return &"invalid_terrain_snapshot"
	var operation := _operation_from_diagnostics(plan.diagnostics)
	var height_operation := operation in HEIGHT_OPERATIONS
	var material_operation := operation in MATERIAL_OPERATIONS
	if not height_operation and not material_operation:
		return &"invalid_terrain_operation"
	if plan.changed_cells.is_empty() or plan.changed_cells.size() > 64:
		return &"invalid_terrain_cells"
	for cell: Vector2i in plan.changed_cells:
		if not before_chunks.has(cell) or not after_chunks.has(cell):
			return &"terrain_cell_unavailable"
		var before_chunk: Variant = before_chunks[cell]
		var after_chunk: Variant = after_chunks[cell]
		if not before_chunk is Dictionary or not after_chunk is Dictionary:
			return &"invalid_terrain_chunk"
		if before_chunk.get("cell") != after_chunk.get("cell"):
			return &"terrain_placement_changed"
		if material_operation:
			if before_chunk.get("height_samples_m") != after_chunk.get("height_samples_m") \
					or before_chunk.get("placements") != after_chunk.get("placements"):
				return &"terrain_height_or_placement_changed_during_paint"
		if height_operation:
			if before_chunk.get("control_samples_u32", null) \
					!= after_chunk.get("control_samples_u32", null):
				return &"terrain_material_changed_during_sculpt"
		if WorldFormatScript.encode_chunk(after_chunk).is_empty():
			return &"invalid_terrain_chunk"
	if height_operation and not _all_terrain_contacts_follow(before_snapshot,
		after_snapshot, plan.changed_cells):
		return &"terrain_placement_contact_invalid"
	if not WorldCatalogScript.validate_terrain_control_samples(after_chunks):
		return &"terrain_texture_not_allowed"
	return &""


func _operation_from_diagnostics(diagnostics: Dictionary) -> StringName:
	var current := diagnostics
	for _depth in 8:
		if current.has("operation"):
			return StringName(str(current.operation))
		var original: Variant = current.get("original")
		if not original is Dictionary:
			return &""
		current = original
	return &""


func _all_terrain_contacts_follow(
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	changed_cells: Array[Vector2i]
) -> bool:
	var before_chunks: Dictionary = before_snapshot.get("chunks", {})
	var after_chunks: Dictionary = after_snapshot.get("chunks", {})
	var height_cells: Array[Vector2i] = []
	for cell in changed_cells:
		var before_chunk: Variant = before_chunks.get(cell)
		var after_chunk: Variant = after_chunks.get(cell)
		if before_chunk is Dictionary and after_chunk is Dictionary \
				and before_chunk.get("height_samples_m") != after_chunk.get("height_samples_m"):
			height_cells.append(cell)
	var candidate_cells: Dictionary = {}
	for terrain_cell in height_cells:
		for offset_z in range(-1, 2):
			for offset_x in range(-1, 2):
				var candidate := terrain_cell + Vector2i(offset_x, offset_z)
				if before_chunks.has(candidate) and after_chunks.has(candidate):
					candidate_cells[candidate] = true
	for cell_variant: Variant in candidate_cells.keys():
		var cell: Vector2i = cell_variant
		var before_chunk: Variant = before_chunks.get(cell)
		var after_chunk: Variant = after_chunks.get(cell)
		if not before_chunk is Dictionary or not after_chunk is Dictionary \
				or not _placement_records_follow_terrain(before_snapshot,
					after_snapshot, cell, before_chunk, after_chunk):
			return false
	return true


func _placement_records_follow_terrain(
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	cell: Vector2i,
	before_chunk: Dictionary,
	after_chunk: Dictionary
) -> bool:
	var before_placements: Variant = before_chunk.get("placements")
	var after_placements: Variant = after_chunk.get("placements")
	if not before_placements is Array or not after_placements is Array \
			or before_placements.size() != after_placements.size():
		return false
	var after_by_id: Dictionary = {}
	for placement: Variant in after_placements:
		if not placement is Dictionary:
			return false
		var placement_id := str(placement.get("placement_id", ""))
		if placement_id.is_empty() or after_by_id.has(placement_id):
			return false
		after_by_id[placement_id] = placement
	for before_placement: Variant in before_placements:
		if not before_placement is Dictionary:
			return false
		var placement_id := str(before_placement.get("placement_id", ""))
		if not after_by_id.has(placement_id):
			return false
		var after_placement: Dictionary = after_by_id[placement_id]
		if not WorldCatalogScript.is_terrain_attached_asset(
				str(before_placement.get("asset_id", ""))):
			if before_placement != after_placement:
				return false
			continue
		var old_position: Array = before_placement.get("position_m", [])
		var new_position: Array = after_placement.get("position_m", [])
		if old_position.size() != 3 or new_position.size() != 3 \
				or float(old_position[0]) != float(new_position[0]) \
				or float(old_position[2]) != float(new_position[2]):
			return false
		var old_record: Dictionary = before_placement.duplicate(true)
		var new_record: Dictionary = after_placement.duplicate(true)
		old_record.erase("position_m")
		new_record.erase("position_m")
		if old_record != new_record:
			return false
		var world_position := WorldFormatScript.world_for_position(cell,
			Vector3(float(old_position[0]), float(old_position[1]), float(old_position[2])))
		var xz := Vector2(world_position.x, world_position.z)
		var old_sample := BrushScript.sample_height(before_snapshot, xz)
		var new_sample := BrushScript.sample_height(after_snapshot, xz)
		if not old_sample.ok or not new_sample.ok:
			return false
		var expected_y := float(new_sample.data.height_m) \
			+ (float(old_position[1]) - float(old_sample.data.height_m))
		if not is_equal_approx(float(new_position[1]), expected_y):
			return false
	return true


## Material controls are runtime-inherited from the immutable seed when the
## authored chunk has no override. A fresh zero map clears stale live paint
## when a chunk returns to the default terrain material.
static func effective_control_samples(
	cell: Vector2i,
	chunk: Dictionary,
	baseline_snapshot: Dictionary
) -> Array:
	var authored: Variant = chunk.get("control_samples_u32")
	if authored is Array and authored.size() == BrushScript.SAMPLE_COUNT:
		return authored.duplicate()
	var baseline_chunks: Variant = baseline_snapshot.get("chunks")
	if baseline_chunks is Dictionary:
		var baseline_chunk: Variant = baseline_chunks.get(cell)
		if baseline_chunk is Dictionary:
			var baseline_controls: Variant = baseline_chunk.get("control_samples_u32")
			if baseline_controls is Array and baseline_controls.size() == BrushScript.SAMPLE_COUNT:
				return baseline_controls.duplicate()
	var defaults: Array[int] = []
	defaults.resize(BrushScript.SAMPLE_COUNT)
	defaults.fill(0)
	return defaults


static func runtime_render_chunk(
	cell: Vector2i,
	chunk: Dictionary,
	baseline_snapshot: Dictionary
) -> Dictionary:
	var result := chunk.duplicate(false)
	result["control_samples_u32"] = effective_control_samples(
		cell, chunk, baseline_snapshot)
	return result


func stage_patch(
	root: Node,
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan
) -> Variant:
	if not is_instance_valid(root) or plan == null:
		return false
	var terrain_value: Variant = root.get("terrain")
	if not is_instance_valid(terrain_value) or not terrain_value is Node:
		return false
	var terrain := terrain_value as Node
	var render_chunks: Dictionary = after_snapshot.chunks.duplicate(false)
	for cell: Vector2i in plan.changed_cells:
		render_chunks[cell] = runtime_render_chunk(
			cell, after_snapshot.chunks[cell], _baseline_snapshot)
	var render_snapshot := after_snapshot.duplicate(false)
	render_snapshot["chunks"] = render_chunks
	var lease: Dictionary = Terrain3DAdapterScript.stage_patch(terrain,
		before_snapshot, render_snapshot, plan.changed_cells)
	if lease.is_empty():
		return false
	var water_runtime_value: Variant = root.get("terrain_water_runtime")
	var water_lease: Dictionary = {}
	if is_instance_valid(water_runtime_value) \
			and water_runtime_value is WaterRuntimeScript:
		var water_cells: Array[Vector2i] = []
		for cell in plan.changed_cells:
			var before_chunk: Dictionary = before_snapshot.chunks.get(cell, {})
			var after_chunk: Dictionary = after_snapshot.chunks.get(cell, {})
			if before_chunk.get("height_samples_m") != after_chunk.get("height_samples_m") \
					or before_chunk.get("water_volume_samples_m3", []) \
					!= after_chunk.get("water_volume_samples_m3", []):
				water_cells.append(cell)
		if not water_cells.is_empty():
			water_lease = water_runtime_value.stage_patch(after_snapshot, water_cells)
			if not water_lease.is_empty():
				return {"terrain_lease": lease, "water_runtime": water_runtime_value,
					"water_lease": water_lease, "before_snapshot": before_snapshot,
					"after_snapshot": after_snapshot, "runner_committed": false,
					"runner_before": Vector3.ZERO, "closed": false}
			if not water_lease.is_empty():
				water_runtime_value.rollback_patch(water_lease)
			Terrain3DAdapterScript.rollback_patch(lease)
			return false
	return {
		"terrain_lease": lease,
		"water_runtime": water_runtime_value,
		"water_lease": water_lease,
		"before_snapshot": before_snapshot,
		"after_snapshot": after_snapshot,
		"runner_committed": false,
		"runner_before": Vector3.ZERO,
		"closed": false,
	}


func commit_patch(root: Node, lease: Variant) -> bool:
	if not lease is Dictionary or bool(lease.get("closed", false)) \
			or bool(lease.get("runner_committed", false)):
		return false
	var adjustment := prepare_runner_adjustment(root,
		lease.get("before_snapshot", {}), lease.get("after_snapshot", {}))
	if not bool(adjustment.get("ok", false)):
		return false
	var terrain_lease: Dictionary = lease.get("terrain_lease", {})
	if not Terrain3DAdapterScript.commit_patch(terrain_lease):
		return false
	var water_runtime_value: Variant = lease.get("water_runtime")
	var water_lease: Dictionary = lease.get("water_lease", {})
	if not water_lease.is_empty() and (not is_instance_valid(water_runtime_value) \
			or not water_runtime_value.commit_patch(water_lease)):
		Terrain3DAdapterScript.rollback_patch(terrain_lease)
		if is_instance_valid(water_runtime_value):
			water_runtime_value.rollback_patch(water_lease)
		return false
	if not apply_runner_adjustment(adjustment):
		Terrain3DAdapterScript.rollback_patch(terrain_lease)
		if not water_lease.is_empty() and is_instance_valid(water_runtime_value):
			water_runtime_value.rollback_patch(water_lease)
		return false
	if bool(adjustment.get("adjust", false)):
		lease["runner"] = weakref(adjustment.runner)
		lease["runner_before"] = adjustment.before
		lease["runner_committed"] = true
	lease["closed"] = false
	return true


func rollback_patch(_root: Node, lease: Variant) -> bool:
	if not lease is Dictionary:
		return false
	if bool(lease.get("closed", false)):
		return true
	var terrain_lease: Dictionary = lease.get("terrain_lease", {})
	var rolled_back := Terrain3DAdapterScript.rollback_patch(terrain_lease)
	var water_runtime_value: Variant = lease.get("water_runtime")
	var water_lease: Dictionary = lease.get("water_lease", {})
	if not water_lease.is_empty() and is_instance_valid(water_runtime_value):
		rolled_back = water_runtime_value.rollback_patch(water_lease) and rolled_back
	if bool(lease.get("runner_committed", false)):
		var adjustment := {
			"ok": true,
			"adjust": true,
			"runner": lease.get("runner"),
			"before": lease.get("runner_before", Vector3.ZERO),
		}
		rolled_back = restore_runner_adjustment(adjustment) and rolled_back
	if rolled_back:
		lease["runner_committed"] = false
		lease["closed"] = true
		lease.erase("runner")
	return rolled_back


func finalize_patch(_root: Node, lease: Variant) -> void:
	if lease is Dictionary:
		Terrain3DAdapterScript.finalize_patch(lease.terrain_lease)
		var water_runtime_value: Variant = lease.get("water_runtime")
		var water_lease: Dictionary = lease.get("water_lease", {})
		if not water_lease.is_empty() and is_instance_valid(water_runtime_value):
			water_runtime_value.finalize_patch(water_lease)
		lease["closed"] = true
		lease.erase("runner")
		lease.erase("before_snapshot")
		lease.erase("after_snapshot")


static func prepare_runner_adjustment(root: Node, before_snapshot: Dictionary,
		after_snapshot: Dictionary) -> Dictionary:
	if not is_instance_valid(root):
		return {"ok": false}
	var runner_value: Variant = root.get("runner")
	if not is_instance_valid(runner_value) or not runner_value is Node3D \
			or not runner_value.has_method("get_read_view"):
		return {"ok": true, "adjust": false}
	var runner := runner_value as Node3D
	var view: Variant = runner.call("get_read_view")
	if not is_instance_valid(view) or not view.has_method("is_grounded") \
			or not view.has_method("get_world_position") or not bool(view.call("is_grounded")):
		return {"ok": true, "adjust": false}
	var world_position: Variant = view.call("get_world_position")
	if not world_position is Vector3 or not world_position.is_finite():
		return {"ok": false}
	var before_sample := BrushScript.sample_height(before_snapshot,
		Vector2(world_position.x, world_position.z))
	var after_sample := BrushScript.sample_height(after_snapshot,
		Vector2(world_position.x, world_position.z))
	if not before_sample.ok or not after_sample.ok:
		return {"ok": false}
	# The Adaptive player wraps its moving body in a camera rig.
	var movement_body: Node3D = (runner as ChibiPlayer).chibi if runner is ChibiPlayer else runner
	var before_position := movement_body.global_position
	var new_position := before_position
	new_position.y = float(after_sample.data.height_m) \
		+ (before_position.y - float(before_sample.data.height_m))
	if not new_position.is_finite() or absf(new_position.y) > WorldFormatScript.MAX_POSITION_METERS:
		return {"ok": false}
	return {"ok": true, "adjust": not before_position.is_equal_approx(new_position),
		"runner": movement_body, "before": before_position, "after": new_position}


static func apply_runner_adjustment(adjustment: Dictionary) -> bool:
	if not bool(adjustment.get("ok", false)):
		return false
	if not bool(adjustment.get("adjust", false)):
		return true
	var runner_value: Variant = adjustment.get("runner")
	var runner := runner_value as Node3D if runner_value is Node3D else null
	var after_value: Variant = adjustment.get("after")
	if not is_instance_valid(runner) or not after_value is Vector3:
		return false
	runner.global_position = after_value
	return runner.global_position.is_equal_approx(after_value)


static func restore_runner_adjustment(adjustment: Dictionary) -> bool:
	if not bool(adjustment.get("ok", false)) or not bool(adjustment.get("adjust", false)):
		return bool(adjustment.get("ok", false))
	var runner_value: Variant = adjustment.get("runner")
	var runner := runner_value as Node3D if runner_value is Node3D else null
	if runner_value is WeakRef:
		runner = runner_value.get_ref() as Node3D
	var before_value: Variant = adjustment.get("before")
	if not is_instance_valid(runner) or not before_value is Vector3:
		return false
	runner.global_position = before_value
	return runner.global_position.is_equal_approx(before_value)
