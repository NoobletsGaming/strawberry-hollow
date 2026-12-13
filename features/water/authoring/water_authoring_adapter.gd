class_name WaterAuthoringAdapter
extends "res://features/world_authoring/world_authoring_feature_adapter.gd"
## Chibi policy and live-water bridge for portable bounded fill operations.

const WaterModelScript := preload("res://addons/sh_water/water_model.gd")
const WaterRuntimeScript := preload("res://features/water/authoring/authored_terrain_water_runtime.gd")
const WorldFormatScript := preload("res://addons/sh_world_format/world_format.gd")
const WaterIntentScript := preload("res://features/water/authoring/water_stroke_intent.gd")
const PatchBuildJobScript := preload("res://features/world_authoring/edits/world_authoring_patch_build_job.gd")

const FEATURE_KIND: StringName = &"water"
const OPERATIONS: Array[StringName] = [
	WaterModelScript.FILL, WaterModelScript.RAISE,
	WaterModelScript.LOWER, WaterModelScript.DRAIN,
]

var _last_build_code: StringName = &""
var _last_build_detail := ""


func _init() -> void:
	super(FEATURE_KIND)


func accepts_intent(intent: Variant) -> bool:
	return intent is RefCounted and intent.get_script() == WaterIntentScript \
		and intent.operation in OPERATIONS


func build_patch_plan(intent: Variant,
		snapshot: Dictionary) -> WorldAuthoringEdits.PatchPlan:
	_last_build_code = &""
	_last_build_detail = ""
	if not accepts_intent(intent):
		_last_build_code = &"unsupported_operation"
		_last_build_detail = "The water edit request is unsupported."
		return null
	var stroke: Variant = intent
	var result := WaterModelScript.build_patch(snapshot, stroke.operation,
		stroke.world_xz, stroke.settings)
	if not result.ok:
		_last_build_code = result.code
		_last_build_detail = result.detail
		return null
	var plan := WorldAuthoringEdits.PatchPlan.new(FEATURE_KIND,
		result.data.changed_chunks, result.data.read_cells,
		result.data.bounds, result.data.diagnostics)
	plan._bind_adapter(self)
	return plan


func build_patch_plan_async(intent: Variant,
		snapshot: Dictionary) -> WorldAuthoringEdits.PatchPlan:
	if not accepts_intent(intent):
		return build_patch_plan(intent, snapshot)
	var stroke: Variant = intent
	var frozen_intent := WaterIntentScript.new(stroke.operation,
		stroke.world_xz, stroke.settings)
	return await PatchBuildJobScript.build_async(self, frozen_intent,
		snapshot, self)


func last_build_code() -> StringName:
	return _last_build_code


func last_build_detail() -> String:
	return _last_build_detail


func validate_patch(before_snapshot: Dictionary, after_snapshot: Dictionary,
		plan: WorldAuthoringEdits.PatchPlan) -> StringName:
	if plan == null or plan.feature_kind != FEATURE_KIND \
			or plan.adapter_instance_id != get_instance_id():
		return &"invalid_water_adapter"
	var operation := _operation_from_diagnostics(plan.diagnostics)
	if operation not in OPERATIONS or plan.changed_cells.is_empty() \
			or plan.changed_cells.size() > WaterModelScript.MAX_DOMAIN_CELLS:
		return &"invalid_water_patch"
	var before_chunks: Dictionary = before_snapshot.get("chunks", {})
	var after_chunks: Dictionary = after_snapshot.get("chunks", {})
	for cell in plan.changed_cells:
		if not before_chunks.has(cell) or not after_chunks.has(cell):
			return &"water_cell_unavailable"
		var before_chunk: Variant = before_chunks[cell]
		var after_chunk: Variant = after_chunks[cell]
		if not before_chunk is Dictionary or not after_chunk is Dictionary:
			return &"invalid_water_chunk"
		if before_chunk.get("cell") != after_chunk.get("cell"):
			return &"water_cell_identity_changed"
		var before_other: Dictionary = before_chunk.duplicate(true)
		var after_other: Dictionary = after_chunk.duplicate(true)
		before_other.erase("water_volume_samples_m3")
		after_other.erase("water_volume_samples_m3")
		if before_other != after_other:
			return &"water_changed_other_chunk_fields"
		if WorldFormatScript.encode_chunk(after_chunk,
			WorldFormatScript.SCHEMA_VERSION_WITH_WATER_VOLUME).is_empty():
			return &"invalid_water_chunk"
	return &""


func stage_patch(root: Node, _before_snapshot: Dictionary,
		after_snapshot: Dictionary,
		plan: WorldAuthoringEdits.PatchPlan) -> Variant:
	if not is_instance_valid(root) or plan == null:
		return false
	var runtime_value: Variant = root.get("terrain_water_runtime")
	if not is_instance_valid(runtime_value) or not runtime_value is WaterRuntimeScript:
		return false
	var lease: Dictionary = runtime_value.stage_patch(after_snapshot,
		plan.changed_cells)
	if lease.is_empty():
		return false
	return {"runtime": runtime_value, "lease": lease, "committed": false,
		"closed": false}


func commit_patch(_root: Node, lease: Variant) -> bool:
	if not lease is Dictionary or bool(lease.get("closed", false)) \
			or bool(lease.get("committed", false)):
		return false
	var runtime_value: Variant = lease.get("runtime")
	if not is_instance_valid(runtime_value) \
			or not runtime_value.commit_patch(lease.get("lease", {})):
		return false
	lease["committed"] = true
	return true


func rollback_patch(_root: Node, lease: Variant) -> bool:
	if not lease is Dictionary:
		return false
	if bool(lease.get("closed", false)):
		return true
	var runtime_value: Variant = lease.get("runtime")
	if not is_instance_valid(runtime_value):
		return false
	var rolled_back: bool = runtime_value.rollback_patch(lease.get("lease", {}))
	if rolled_back:
		lease["committed"] = false
		lease["closed"] = true
	return rolled_back


func finalize_patch(_root: Node, lease: Variant) -> void:
	if not lease is Dictionary:
		return
	var runtime_value: Variant = lease.get("runtime")
	if is_instance_valid(runtime_value):
		runtime_value.finalize_patch(lease.get("lease", {}))
	lease["closed"] = true
	lease.erase("runtime")
	lease.erase("lease")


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
