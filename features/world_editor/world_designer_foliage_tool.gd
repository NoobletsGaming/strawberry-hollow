class_name WorldDesignerFoliageTool
extends ShWorldEditorTool
## Captures one foliage pointer path and sends a typed patch through the editor.

signal stroke_ready(placement_count: int)
signal grass_selected(patch: Dictionary)

const IntentScript := preload("res://features/vegetation/brush_authoring/foliage_stroke_intent.gd")
const GrassAdapter := preload("res://features/vegetation/brush_authoring/foliage_world_authoring_adapter.gd")
const MAX_PATH_POINTS := 512
const MIN_POINT_SPACING_M := 0.12
const FOOTPRINT_LIFT_M := 0.12

var operation := IntentScript.Operation.PAINT
var brush_radius_m := 6.0
var spacing_m := 1.8
var density := 1
var feathered := true
var confirm_strokes := true
var apply_allowed := true
var recipe: Dictionary = {}
var input_enabled := true
var grass_mode := false
var grass_density := 56
var grass_player := true
var grass_wind := true
var grass_selecting := false
var _snapshot_source: Callable
var _selected_grass: Dictionary = {}
var _selected_grass_point := Vector3.ZERO
var _grass_adapter := GrassAdapter.new()

var _pointer_id := -1
var _pointer_active := false
var _stroke_invalid := false
var _start_screen := Vector2.ZERO
var _stroke_points: Array[Vector3] = []
var _cursor_root: Node3D
var _footprint: TorusMesh
var _footprint_mesh: MeshInstance3D
var _footprint_material: StandardMaterial3D
var _stroke_mesh: ImmediateMesh
var _stroke_line: MeshInstance3D
var _stroke_material: StandardMaterial3D


func set_recipe(value: Dictionary) -> void:
	recipe = value.duplicate(true)


func set_grass_mode(enabled: bool, snapshot_source: Callable = Callable()) -> void:
	grass_mode = enabled
	_snapshot_source = snapshot_source
	grass_selecting = false
	_selected_grass.clear()
	_clear_pointer()


func set_grass_settings(value_density: int, player: bool, wind: bool) -> void:
	grass_density = clampi(value_density, 1, 64)
	grass_player = player
	grass_wind = wind


func set_grass_selecting(enabled: bool) -> void:
	grass_selecting = enabled
	_clear_pointer()


func preview_grass_update() -> bool:
	if not grass_mode or _selected_grass.is_empty() or has_preview():
		return false
	var identity := _new_stroke_identity()
	var points: Array[Vector3] = [_selected_grass_point]
	var stroke := IntentScript.new(IntentScript.Operation.UPDATE, points, {},
		brush_radius_m, spacing_m, density, feathered, int(identity.seed), str(identity.id))
	_set_grass_intent(stroke)
	stroke.grass_patch_seed = int(_selected_grass.get("seed", 0))
	request_operation(ShWorldEditorOperation.preview(stroke))
	report_status("Grass settings preview is ready. Apply or cancel.")
	return true


func _set_grass_intent(stroke: FoliageStrokeIntent) -> void:
	stroke.grass_mode = grass_mode
	stroke.grass_density = grass_density
	stroke.grass_player = grass_player
	stroke.grass_wind = grass_wind


func set_operation(value: int) -> void:
	if value not in [IntentScript.Operation.PAINT, IntentScript.Operation.ERASE]:
		return
	operation = value
	_clear_pointer()
	_update_footprint_material()
	if grass_mode:
		report_status("Paint grass on ready ground." if operation == IntentScript.Operation.PAINT
			else "Erase painted grass.")
	else:
		report_status("Paint the selected brush." if operation == IntentScript.Operation.PAINT
			else "Erase brush-painted foliage. Hand-placed plants stay put.")


func set_brush(radius: float, spacing: float, plant_density: int, soft_edge: bool) -> void:
	if not is_finite(radius) or not is_finite(spacing):
		return
	brush_radius_m = clampf(radius, 1.0, 12.0)
	spacing_m = clampf(spacing, 0.35, 12.0)
	density = clampi(plant_density, 1, 5)
	feathered = soft_edge
	_update_footprint_radius()


func set_confirmation(required: bool) -> void:
	confirm_strokes = required


func set_apply_allowed(allowed: bool) -> void:
	apply_allowed = allowed
	if not allowed and has_preview():
		request_cancel(&"draft_preview_apply_blocked")


func request_operation(operation: ShWorldEditorOperation) -> bool:
	if not apply_allowed and operation != null \
			and operation.kind == ShWorldEditorOperation.Kind.APPLY:
		return super.request_operation(ShWorldEditorOperation.cancel(
			null, &"draft_preview_apply_blocked"))
	return super.request_operation(operation)


func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		_clear_pointer()


func request_apply() -> void:
	if not apply_allowed:
		request_cancel(&"draft_preview_apply_blocked")
		return
	request_operation(ShWorldEditorOperation.apply(null))
	_clear_stroke_visuals()
	_stroke_points.clear()


func request_cancel(reason: StringName = &"foliage_preview_cancelled") -> void:
	request_operation(ShWorldEditorOperation.cancel(null, reason))
	_clear_stroke_visuals()
	_stroke_points.clear()


func _on_pointer_intent(intent: ShWorldEditorPointerIntent) -> void:
	if not input_enabled:
		return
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
	if not grass_mode and operation == IntentScript.Operation.PAINT and not MyBrushesLibrary.validate_recipe_data(recipe):
		report_status("Add a plant and choose its share before painting.")
		return
	var focus := _context.focus_at(intent.position)
	if focus.status != ShWorldEditorFocusResult.Status.HIT:
		report_status(focus.reason if not focus.reason.is_empty() else "No ready ground at that point.")
		return
	if grass_mode and grass_selecting:
		var snapshot: Dictionary = _snapshot_source.call() if _snapshot_source.is_valid() else {}
		var patch := _grass_adapter.grass_patch_at(snapshot, focus.world_position)
		_selected_grass = patch.duplicate(true)
		_selected_grass_point = focus.world_position
		grass_selected.emit(patch)
		report_status("Grass patch selected." if not patch.is_empty() else "No grass patch at that point.")
		return
	_pointer_id = intent.pointer_id
	_pointer_active = true
	_stroke_invalid = false
	_start_screen = intent.position
	_stroke_points.clear()
	_add_point(focus.world_position)
	_update_footprint(focus.world_position)
	_refresh_stroke_line()
	_set_cursor_visible(true)


func _update_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if not _pointer_active or intent.pointer_id != _pointer_id or _stroke_invalid:
		return
	var focus := _context.focus_at(intent.position)
	if focus.status != ShWorldEditorFocusResult.Status.HIT:
		_invalidate_stroke(focus.reason if not focus.reason.is_empty()
			else "The brush left ready ground.")
		return
	_add_point(focus.world_position)
	_update_footprint(focus.world_position)
	_refresh_stroke_line()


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
				else "The brush ended outside ready ground.")
	_pointer_id = -1
	_pointer_active = false
	if _stroke_invalid or _stroke_points.is_empty():
		_clear_pointer()
		return
	var stroke_identity := _new_stroke_identity()
	var stroke := IntentScript.new(operation, _stroke_points, recipe,
		brush_radius_m, spacing_m, density, true if grass_mode else feathered,
		int(stroke_identity.seed), str(stroke_identity.id))
	_set_grass_intent(stroke)
	request_operation(ShWorldEditorOperation.preview(stroke))
	stroke_ready.emit(0 if grass_mode else _estimated_site_count())
	if apply_allowed:
		report_status("Grass preview is ready. Apply or cancel." if grass_mode
			else "Brush preview is ready. Apply to commit or cancel to discard.")
	else:
		report_status("Draft preview ready. Cancel to discard.")
	if not confirm_strokes and not grass_mode:
		request_apply()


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


func _new_stroke_identity() -> Dictionary:
	var bytes := Crypto.new().generate_random_bytes(16)
	if bytes.size() != 16:
		return {"id": "00000000-0000-4000-8000-000000000167", "seed": 1}
	var seed := int(bytes.decode_u32(0) & 0x7fffffff)
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex := bytes.hex_encode()
	return {
		"id": "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4),
			hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)],
		"seed": seed,
	}


func _estimated_site_count() -> int:
	var length := 0.0
	for index in range(_stroke_points.size() - 1):
		length += _stroke_points[index].distance_to(_stroke_points[index + 1])
	var expected_share := 100.0
	if operation == IntentScript.Operation.PAINT:
		expected_share = 0.0
		for entry_value: Variant in recipe.get("species", []):
			if entry_value is Dictionary:
				expected_share += float(entry_value.get("share", 0))
	var area := length * brush_radius_m * 2.0 + PI * brush_radius_m * brush_radius_m
	var expected_count := area / maxf(spacing_m * spacing_m, 0.01) \
		* expected_share / 100.0 * float(density)
	return maxi(1, roundi(expected_count))


func _invalidate_stroke(reason: String) -> void:
	_stroke_invalid = true
	_stroke_points.clear()
	_refresh_stroke_line()
	_set_cursor_visible(false)
	report_status("Stroke cancelled: %s" % reason)


func _clear_pointer() -> void:
	_pointer_id = -1
	_pointer_active = false
	_stroke_invalid = false
	_stroke_points.clear()
	_clear_stroke_visuals()


func _clear_stroke_visuals() -> void:
	_set_cursor_visible(false)
	_refresh_stroke_line()


func _set_cursor_visible(value: bool) -> void:
	if is_instance_valid(_cursor_root):
		_cursor_root.visible = value


func _on_activate(context: ShWorldEditorToolContext) -> void:
	_create_stroke_visuals(context)


func _on_cancel(_reason: StringName) -> void:
	_clear_pointer()


func _on_deactivate() -> void:
	_clear_pointer()
	if is_instance_valid(_cursor_root):
		_cursor_root.queue_free()
	_cursor_root = null


func _create_stroke_visuals(context: ShWorldEditorToolContext) -> void:
	if context == null or not is_instance_valid(context.camera) \
			or not is_instance_valid(context.camera.get_parent()):
		return
	_cursor_root = Node3D.new()
	_cursor_root.name = "FoliageBrushFeedback"
	_cursor_root.set_as_top_level(true)
	context.camera.get_parent().add_child(_cursor_root)
	_footprint = TorusMesh.new()
	_footprint.inner_radius = maxf(0.01, brush_radius_m - 0.05)
	_footprint.outer_radius = brush_radius_m
	_footprint.rings = 64
	_footprint.ring_segments = 8
	_footprint_material = StandardMaterial3D.new()
	_footprint_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_footprint_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_footprint_material.no_depth_test = true
	_footprint_mesh = MeshInstance3D.new()
	_footprint_mesh.name = "BrushFootprint"
	_footprint_mesh.mesh = _footprint
	_footprint_mesh.material_override = _footprint_material
	_footprint_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor_root.add_child(_footprint_mesh)
	_stroke_mesh = ImmediateMesh.new()
	_stroke_material = StandardMaterial3D.new()
	_stroke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_stroke_material.no_depth_test = true
	_stroke_line = MeshInstance3D.new()
	_stroke_line.name = "BrushStrokePath"
	_stroke_line.mesh = _stroke_mesh
	_stroke_line.material_override = _stroke_material
	_stroke_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor_root.add_child(_stroke_line)
	_update_footprint_material()
	_cursor_root.visible = false


func _update_footprint(point: Vector3) -> void:
	if not is_instance_valid(_cursor_root):
		return
	_cursor_root.position = Vector3(point.x, point.y + FOOTPRINT_LIFT_M, point.z)
	_update_footprint_radius()
	_cursor_root.visible = true


func _update_footprint_radius() -> void:
	if _footprint == null:
		return
	_footprint.inner_radius = maxf(0.01, brush_radius_m - 0.05)
	_footprint.outer_radius = brush_radius_m


func _refresh_stroke_line() -> void:
	if _stroke_mesh == null:
		return
	_stroke_mesh.clear_surfaces()
	if _stroke_points.size() < 2:
		if is_instance_valid(_stroke_line):
			_stroke_line.visible = false
		return
	_stroke_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP, _stroke_material)
	for point: Vector3 in _stroke_points:
		_stroke_mesh.surface_add_vertex(point - _cursor_root.position
			+ Vector3.UP * FOOTPRINT_LIFT_M)
	_stroke_mesh.surface_end()
	_stroke_line.visible = true


func _update_footprint_material() -> void:
	if _footprint_material == null:
		return
	_footprint_material.albedo_color = Color("#df5471bb") \
		if operation == IntentScript.Operation.ERASE else Color("#d8e57acc")
	if _stroke_material != null:
		_stroke_material.albedo_color = Color("#f07883") \
			if operation == IntentScript.Operation.ERASE else Color("#eaf18e")
