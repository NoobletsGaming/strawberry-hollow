class_name WorldDesignerWaterTool
extends ShWorldEditorTool
## Submits one bounded basin edit on click/release or one debounced wheel burst.

const WaterModel := preload("res://addons/sh_water/water_model.gd")
const WaterIntent := preload("res://features/water/authoring/water_stroke_intent.gd")
const CURSOR_LIFT_M := 0.12
const WHEEL_DEBOUNCE_SEC := 0.24
const HOLD_DELTA_RATE_M_PER_SEC := 0.4
const HOLD_MAX_SEC := 50.0
const CURSOR_COLOR := Color(0.35, 0.9, 0.91, 0.82)

var runtime: AuthoredTerrainWaterRuntime
var operation: StringName = WaterModel.FILL
var level_step_m := 0.1

var _pointer_active := false
var _pointer_id := 0
var _pointer_started_msec := 0
var _pointer_xz := Vector2.ZERO
var _wheel_delta_m := 0.0
var _wheel_xz := Vector2.ZERO
var _wheel_generation := 0
var _cursor_root: Node3D
var _cursor_mesh: MeshInstance3D
var _cursor_material: StandardMaterial3D


func set_runtime(value: AuthoredTerrainWaterRuntime) -> void:
	runtime = value


func set_operation(value: StringName) -> void:
	if value not in [WaterModel.FILL, WaterModel.RAISE, WaterModel.LOWER, WaterModel.DRAIN]:
		return
	operation = value
	_clear_pointer()
	report_status(_operation_hint())


func set_level_step(value: float) -> void:
	if is_finite(value):
		level_step_m = clampf(value, 0.01, WaterModel.MAX_LEVEL_DELTA_M)


func _on_pointer_intent(intent: ShWorldEditorPointerIntent) -> void:
	match intent.phase:
		ShWorldEditorPointerIntent.Phase.PRESS:
			_begin_pointer(intent)
		ShWorldEditorPointerIntent.Phase.MOVE:
			_update_pointer(intent)
		ShWorldEditorPointerIntent.Phase.RELEASE:
			_finish_pointer(intent)
		ShWorldEditorPointerIntent.Phase.CANCEL:
			_clear_pointer()


func _begin_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if _pointer_active or has_preview() or intent.button_index != MOUSE_BUTTON_LEFT:
		return
	var focus := _context.focus_at(intent.position)
	if focus.status != ShWorldEditorFocusResult.Status.HIT:
		report_status(focus.reason if not focus.reason.is_empty() else "No ready terrain at that point.")
		return
	var xz := Vector2(focus.world_position.x, focus.world_position.z)
	if operation != WaterModel.FILL and not _is_wet(xz):
		report_status("Choose an existing water surface for this operation.")
		return
	_pointer_active = true
	_pointer_id = intent.pointer_id
	_pointer_started_msec = Time.get_ticks_msec()
	_pointer_xz = xz
	_update_cursor(focus.world_position)
	report_status(_operation_hint())


func _update_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if not _pointer_active or intent.pointer_id != _pointer_id:
		return
	var focus := _context.focus_at(intent.position)
	if focus.status != ShWorldEditorFocusResult.Status.HIT:
		_clear_pointer()
		report_status(focus.reason if not focus.reason.is_empty() else "Water action cancelled outside ready terrain.")
		return
	var xz := Vector2(focus.world_position.x, focus.world_position.z)
	if operation != WaterModel.FILL and not _is_wet(xz):
		_clear_pointer()
		report_status("Water action cancelled after leaving the connected water surface.")
		return
	_pointer_xz = xz
	_update_cursor(focus.world_position)


func _finish_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if not _pointer_active or intent.pointer_id != _pointer_id:
		return
	var focus := _context.focus_at(intent.position)
	if focus.status != ShWorldEditorFocusResult.Status.HIT:
		_clear_pointer()
		report_status(focus.reason if not focus.reason.is_empty() else "Water action cancelled outside ready terrain.")
		return
	var xz := Vector2(focus.world_position.x, focus.world_position.z)
	if operation != WaterModel.FILL and not _is_wet(xz):
		_clear_pointer()
		report_status("Choose an existing water surface for this operation.")
		return
	var held_seconds := clampf(float(Time.get_ticks_msec() - _pointer_started_msec) / 1000.0,
		0.0, HOLD_MAX_SEC)
	var selected_operation := operation
	var delta := level_step_m
	if operation == WaterModel.RAISE or operation == WaterModel.LOWER:
		delta = minf(WaterModel.MAX_LEVEL_DELTA_M,
			level_step_m + held_seconds * HOLD_DELTA_RATE_M_PER_SEC)
	_clear_pointer()
	_submit_operation(selected_operation, xz, delta)


func _on_wheel_intent(screen_position: Vector2, steps: int) -> bool:
	if has_preview() or _pointer_active or not is_instance_valid(runtime):
		return false
	var focus := _context.focus_at(screen_position)
	if focus.status != ShWorldEditorFocusResult.Status.HIT:
		return false
	var xz := Vector2(focus.world_position.x, focus.world_position.z)
	if not _is_wet(xz):
		return false
	_wheel_xz = xz
	_wheel_delta_m = clampf(_wheel_delta_m + float(steps) * level_step_m,
		-WaterModel.MAX_LEVEL_DELTA_M, WaterModel.MAX_LEVEL_DELTA_M)
	_update_cursor(focus.world_position)
	_wheel_generation += 1
	_schedule_wheel_flush(_wheel_generation)
	report_status("Water level step queued. Release the wheel to settle one basin edit.")
	return true


func _schedule_wheel_flush(generation: int) -> void:
	_flush_wheel_after_delay(generation)


func _flush_wheel_after_delay(generation: int) -> void:
	if _context == null or not is_instance_valid(_context.viewport):
		return
	var tree := _context.viewport.get_tree()
	if tree == null:
		return
	await tree.create_timer(WHEEL_DEBOUNCE_SEC).timeout
	if not is_active() or generation != _wheel_generation:
		return
	var delta := _wheel_delta_m
	var xz := _wheel_xz
	_wheel_delta_m = 0.0
	if is_zero_approx(delta):
		return
	var selected_operation := WaterModel.RAISE if delta > 0.0 else WaterModel.LOWER
	_submit_operation(selected_operation, xz, absf(delta))


func _submit_operation(selected_operation: StringName, xz: Vector2,
		delta: float) -> void:
	if selected_operation != WaterModel.FILL and not _is_wet(xz):
		report_status("Water surface changed before the basin edit could start.")
		return
	var settings := {"level_delta_m": delta}
	var intent := WaterIntent.new(selected_operation, xz, settings)
	report_status("Settling one water basin edit…")
	request_operation(ShWorldEditorOperation.preview(intent))
	request_operation(ShWorldEditorOperation.apply(null))


func _is_wet(xz: Vector2) -> bool:
	if not is_instance_valid(runtime):
		return false
	var sample := runtime.sample_surface(xz)
	return sample.ok and bool(sample.data.get("wet", false))


func _update_cursor(point: Vector3) -> void:
	if not is_instance_valid(_cursor_root):
		return
	_cursor_root.position = Vector3(point.x, point.y + CURSOR_LIFT_M, point.z)
	_cursor_root.visible = true


func _create_cursor(context: ShWorldEditorToolContext) -> void:
	if context == null or not is_instance_valid(context.camera) \
			or not is_instance_valid(context.camera.get_parent()):
		return
	_cursor_root = Node3D.new()
	_cursor_root.name = "WaterActionFootprint"
	_cursor_root.set_as_top_level(true)
	context.camera.get_parent().add_child(_cursor_root)
	var footprint := TorusMesh.new()
	footprint.inner_radius = 0.42
	footprint.outer_radius = 0.58
	footprint.rings = 3
	footprint.ring_segments = 48
	_cursor_material = StandardMaterial3D.new()
	_cursor_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cursor_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cursor_material.albedo_color = CURSOR_COLOR
	_cursor_material.no_depth_test = true
	footprint.material = _cursor_material
	_cursor_mesh = MeshInstance3D.new()
	_cursor_mesh.name = "WaterSampleFootprint"
	_cursor_mesh.mesh = footprint
	_cursor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor_root.add_child(_cursor_mesh)
	_cursor_root.visible = false


func _operation_hint() -> String:
	match operation:
		WaterModel.FILL:
			return "Fill this bounded terrain basin to its first saddle."
		WaterModel.RAISE:
			return "Click or hold to raise water; use the wheel over water for one grouped step."
		WaterModel.LOWER:
			return "Click or hold to lower water; use the wheel over water for one grouped step."
		WaterModel.DRAIN:
			return "Drain the connected basin selected at this sample."
	return "Choose a water operation."


func _clear_pointer() -> void:
	_pointer_active = false
	_pointer_id = 0
	if is_instance_valid(_cursor_root):
		_cursor_root.visible = false


func _on_activate(context: ShWorldEditorToolContext) -> void:
	_create_cursor(context)
	report_status(_operation_hint())


func _on_cancel(_reason: StringName) -> void:
	_clear_pointer()
	_wheel_generation += 1
	_wheel_delta_m = 0.0


func _on_deactivate() -> void:
	_on_cancel(&"deactivated")
	if is_instance_valid(_cursor_root):
		_cursor_root.queue_free()
	_cursor_root = null
	_cursor_mesh = null
