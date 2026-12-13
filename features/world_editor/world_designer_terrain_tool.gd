class_name WorldDesignerTerrainTool
extends ShWorldEditorTool
## Captures one mouse or native touch path and submits a typed terrain stroke.

signal flatten_height_sampled(height_m: float)

const Brush := preload("res://addons/sh_terrain/brush.gd")
const StrokeIntent := preload("res://features/terrain/authoring/terrain_stroke_intent.gd")

const MAX_PATH_POINTS := Brush.MAX_PATH_POINTS
const MIN_POINT_SPACING_M := 0.04
const FOOTPRINT_LIFT_M := 0.1
const FOOTPRINT_COLOR := Color(0.86, 0.94, 0.56, 0.82)
const STROKE_COLOR := Color(0.98, 0.78, 0.32, 0.9)

var operation: StringName = Brush.RAISE
var radius_m := 6.0
var strength := 0.5
var soft_edge := true
var texture_id := 0
var height_rate_m_per_m := 0.2
var flatten_target_height_m := 0.0
var has_flatten_target := false
var confirm_strokes := false

var _sampling_height := false
var _pointer_id := -1
var _pointer_active := false
var _stroke_invalid := false
var _stroke_points: Array[Vector3] = []
var _cursor_root: Node3D
var _footprint_mesh: MeshInstance3D
var _footprint: TorusMesh
var _stroke_mesh: ImmediateMesh
var _stroke_line: MeshInstance3D
var _footprint_material: StandardMaterial3D
var _stroke_material: StandardMaterial3D


func set_operation(value: StringName) -> void:
	if value not in [Brush.RAISE, Brush.LOWER, Brush.SMOOTH, Brush.FLATTEN,
			Brush.RESTORE_HEIGHT, Brush.PAINT, Brush.RESTORE_MATERIAL]:
		return
	operation = value
	_sampling_height = false
	_pointer_id = -1
	_pointer_active = false
	_stroke_invalid = false
	_stroke_points.clear()
	_set_stroke_visuals(false)
	if operation == Brush.FLATTEN:
		has_flatten_target = false
	report_status(_operation_hint())


func set_brush(radius: float, brush_strength: float, use_soft_edge: bool) -> void:
	if not is_finite(radius) or not is_finite(brush_strength):
		return
	radius_m = clampf(radius, 1.0, Brush.MAX_RADIUS_M)
	strength = clampf(brush_strength, 0.05, 1.0)
	soft_edge = use_soft_edge
	_update_footprint_radius()


func set_confirmation(required: bool) -> void:
	confirm_strokes = required


func set_texture(value: int) -> void:
	if value < 0 or value >= 5:
		return
	texture_id = value


func sample_flatten_height() -> void:
	if operation != Brush.FLATTEN or has_preview():
		return
	_sampling_height = true
	_pointer_id = -1
	_pointer_active = false
	_stroke_points.clear()
	_set_stroke_visuals(false)
	report_status("Tap the ground to choose the flatten height.")


func request_apply() -> void:
	request_operation(ShWorldEditorOperation.apply(null))


func request_cancel(reason: StringName = &"terrain_preview_cancelled") -> void:
	request_operation(ShWorldEditorOperation.cancel(null, reason))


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
	if has_preview() or _pointer_active or intent.button_index != MOUSE_BUTTON_LEFT:
		return
	var focus := _context.focus_at(intent.position)
	if focus.status != ShWorldEditorFocusResult.Status.HIT:
		report_status(focus.reason if not focus.reason.is_empty() else "No ready terrain at that point.")
		return
	if _sampling_height:
		flatten_target_height_m = focus.world_position.y
		has_flatten_target = true
		_sampling_height = false
		_update_footprint(focus.world_position)
		flatten_height_sampled.emit(flatten_target_height_m)
		report_status("Flatten height sampled at %.2f m." % flatten_target_height_m)
		return
	if operation == Brush.FLATTEN and not has_flatten_target:
		report_status("Sample a flatten height before sculpting flat.")
		return
	_pointer_id = intent.pointer_id
	_pointer_active = true
	_stroke_invalid = false
	_stroke_points.clear()
	_add_point(focus.world_position)
	_update_footprint(focus.world_position)
	_set_stroke_visuals(true)
	if not _stroke_points.is_empty():
		report_status("Drag across the ground to shape one continuous stroke.")


func _update_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if not _pointer_active or intent.pointer_id != _pointer_id:
		return
	if _stroke_invalid:
		return
	var focus := _context.focus_at(intent.position)
	if focus.status == ShWorldEditorFocusResult.Status.HIT:
		_add_point(focus.world_position)
		_update_footprint(focus.world_position)
		_refresh_stroke_line()
	else:
		_invalidate_stroke(focus.reason if not focus.reason.is_empty()
			else "The stroke left ready terrain.")


func _finish_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if not _pointer_active or intent.pointer_id != _pointer_id:
		return
	if not _stroke_invalid:
		var focus := _context.focus_at(intent.position)
		if focus.status == ShWorldEditorFocusResult.Status.HIT:
			_add_point(focus.world_position)
			_update_footprint(focus.world_position)
			_refresh_stroke_line()
		else:
			_invalidate_stroke(focus.reason if not focus.reason.is_empty()
				else "The stroke ended outside ready terrain.")
	_pointer_id = -1
	_pointer_active = false
	_set_stroke_visuals(false)
	if _stroke_invalid or _stroke_points.is_empty():
		_stroke_invalid = false
		_stroke_points.clear()
		return
	if operation == Brush.FLATTEN and not has_flatten_target:
		report_status("Sample a flatten height before sculpting flat.")
		_stroke_points.clear()
		return
	var intent_settings := _stroke_settings()
	var stroke := StrokeIntent.new(operation, _stroke_points.duplicate(), intent_settings)
	report_status("Terrain stroke submitted.")
	request_operation(ShWorldEditorOperation.preview(stroke))
	if not confirm_strokes:
		request_operation(ShWorldEditorOperation.apply(null))
	_stroke_points.clear()


func _add_point(point: Vector3) -> void:
	if not point.is_finite():
		return
	if not _stroke_points.is_empty() \
			and _stroke_points.back().distance_to(point) < MIN_POINT_SPACING_M:
		return
	if _stroke_points.size() >= MAX_PATH_POINTS:
		_compact_path()
	_stroke_points.append(point)


func _compact_path() -> void:
	var compacted: Array[Vector3] = []
	for index in range(0, _stroke_points.size(), 2):
		compacted.append(_stroke_points[index])
	if compacted.is_empty() or compacted.back() != _stroke_points.back():
		compacted.append(_stroke_points.back())
	_stroke_points = compacted
	_refresh_stroke_line()


func _stroke_settings() -> Dictionary:
	var settings := {
		"radius_m": radius_m,
		"strength": strength,
		"soft_edge": soft_edge,
		"height_rate_m_per_m": height_rate_m_per_m,
	}
	if operation == Brush.FLATTEN:
		settings["target_height_m"] = flatten_target_height_m
	if operation == Brush.PAINT:
		settings["texture_id"] = texture_id
		settings["allowed_texture_ids"] = [0, 1, 2, 3, 4]
	return settings


func _clear_pointer() -> void:
	_pointer_id = -1
	_pointer_active = false
	_stroke_invalid = false
	_stroke_points.clear()
	_set_stroke_visuals(false)


func _invalidate_stroke(reason: String) -> void:
	_stroke_invalid = true
	_stroke_points.clear()
	_refresh_stroke_line()
	_set_stroke_visuals(false)
	report_status("Stroke cancelled: %s" % reason)


func _on_activate(context: ShWorldEditorToolContext) -> void:
	_create_stroke_visuals(context)


func _create_stroke_visuals(context: ShWorldEditorToolContext) -> void:
	if context == null or not is_instance_valid(context.camera) \
			or not is_instance_valid(context.camera.get_parent()):
		return
	_cursor_root = Node3D.new()
	_cursor_root.name = "TerrainBrushFeedback"
	_cursor_root.set_as_top_level(true)
	context.camera.get_parent().add_child(_cursor_root)
	_footprint = TorusMesh.new()
	_footprint.inner_radius = maxf(0.01, radius_m - 0.04)
	_footprint.outer_radius = radius_m
	_footprint.rings = 4
	_footprint.ring_segments = 64
	_footprint_material = StandardMaterial3D.new()
	_footprint_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_footprint_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_footprint_material.albedo_color = FOOTPRINT_COLOR
	_footprint_material.no_depth_test = true
	_footprint.material = _footprint_material
	_footprint_mesh = MeshInstance3D.new()
	_footprint_mesh.name = "BrushFootprint"
	_footprint_mesh.mesh = _footprint
	_footprint_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor_root.add_child(_footprint_mesh)
	_stroke_mesh = ImmediateMesh.new()
	_stroke_material = StandardMaterial3D.new()
	_stroke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_stroke_material.albedo_color = STROKE_COLOR
	_stroke_material.no_depth_test = true
	_stroke_line = MeshInstance3D.new()
	_stroke_line.name = "StrokePath"
	_stroke_line.mesh = _stroke_mesh
	_stroke_line.material_override = _stroke_material
	_stroke_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor_root.add_child(_stroke_line)
	_cursor_root.visible = false


func _update_footprint(point: Vector3) -> void:
	if not is_instance_valid(_cursor_root):
		return
	# This marker is top-level, so its local position is world-space even when
	# tools are exercised before the camera rig enters the scene tree.
	_cursor_root.position = Vector3(point.x, point.y + FOOTPRINT_LIFT_M, point.z)
	_update_footprint_radius()
	_cursor_root.visible = true


func _update_footprint_radius() -> void:
	if _footprint == null:
		return
	_footprint.inner_radius = maxf(0.01, radius_m - 0.04)
	_footprint.outer_radius = radius_m


func _refresh_stroke_line() -> void:
	if _stroke_mesh == null:
		return
	_stroke_mesh.clear_surfaces()
	if _stroke_points.size() < 2:
		if is_instance_valid(_stroke_line):
			_stroke_line.visible = false
		return
	_stroke_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, _stroke_material)
	for point in _stroke_points:
		_stroke_mesh.surface_add_vertex(point - _cursor_root.position
			+ Vector3.UP * FOOTPRINT_LIFT_M)
	_stroke_mesh.surface_end()
	_stroke_line.visible = true


func _set_stroke_visuals(visible: bool) -> void:
	if is_instance_valid(_footprint_mesh):
		_footprint_mesh.visible = visible
	if is_instance_valid(_stroke_line):
		_stroke_line.visible = visible and _stroke_points.size() >= 2


func _operation_hint() -> String:
	match operation:
		Brush.RAISE: return "Raise terrain with a soft world-space stroke."
		Brush.LOWER: return "Lower terrain with a soft world-space stroke."
		Brush.SMOOTH: return "Smooth terrain using neighbouring samples."
		Brush.FLATTEN: return "Sample a ground height, then flatten along a stroke."
		Brush.RESTORE_HEIGHT: return "Restore seed height independently of materials."
		Brush.PAINT: return "Paint ground material with the selected palette slot."
		Brush.RESTORE_MATERIAL: return "Restore seed material independently of height."
	return "Choose a terrain operation."


func _on_cancel(_reason: StringName) -> void:
	_clear_pointer()
	_sampling_height = false


func _on_deactivate() -> void:
	_clear_pointer()
	_sampling_height = false
	if is_instance_valid(_cursor_root):
		_cursor_root.queue_free()
	_cursor_root = null
