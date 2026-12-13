extends "res://tests/sandboxed_test.gd"

const Tool := preload("res://features/world_editor/world_designer_terrain_tool.gd")
const Brush := preload("res://addons/sh_terrain/brush.gd")
const Operation := preload("res://addons/sh_world_editor/types/sh_world_editor_operation.gd")
const Pointer := preload("res://addons/sh_world_editor/types/sh_world_editor_pointer_intent.gd")
const ToolContext := preload("res://addons/sh_world_editor/types/sh_world_editor_tool_context.gd")
const FocusResult := preload("res://addons/sh_world_editor/types/sh_world_editor_focus_result.gd")
const StrokeIntent := preload("res://features/terrain/authoring/terrain_stroke_intent.gd")

var _failed := false
var _checks := 0
var _height := 0.0
var _operations: Array = []
var _sampled_height := INF
var _miss_after_x := INF
var _last_status := ""
var _placement_selections := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var tool_script: Script = load("res://features/world_editor/world_designer_terrain_tool.gd")
	_check(tool_script != null and tool_script.can_instantiate(),
		"terrain designer tool loads")
	var panel_script: Script = load("res://features/world_editor/world_designer_terrain_panel.gd")
	_check(panel_script != null and panel_script.can_instantiate(),
		"terrain palette panel loads")
	if panel_script != null:
		var desktop_bounds := Rect2(Vector2.ZERO, Vector2(1280.0, 720.0))
		var touch_bounds := Rect2(Vector2.ZERO, Vector2(844.0, 390.0))
		var desktop_tray: Rect2 = panel_script.call("tray_rect_for_bounds", desktop_bounds, false)
		var touch_tray: Rect2 = panel_script.call("tray_rect_for_bounds", touch_bounds, false)
		var touch_switcher: Rect2 = panel_script.call("switcher_rect_for_bounds", touch_bounds)
		_check(desktop_tray.end.y <= 624.0 and desktop_tray.size.y == 250.0,
			"the 1280x720 tray clears the shell Undo/status/Exit footer")
		_check(touch_tray.position.y >= 140.0 and touch_tray.end.y <= 294.0
			and touch_switcher.end.y <= touch_tray.position.y,
			"the 844x390 tray fits above the footer and below the shared switcher")
	if panel_script != null and panel_script.can_instantiate():
		var panel := panel_script.new() as Control
		panel.call("_build_ui")
		_check(panel.get_node_or_null("TerrainToolTray") != null,
			"terrain palette builds its responsive tray controls")
		var scroll := panel.find_child("TerrainToolSettingsScroll", true, false) as ScrollContainer
		_check(scroll != null,
			"expanded controls scroll within the compact tray")
		_check(panel.find_child("TerrainToolSwitcher", true, false) != null,
			"the common Place and Terrain selector stays separate from the bottom tray")
		var tray := panel.get_node_or_null("TerrainToolTray") as Control
		panel.call("set_active_feature", &"terrain")
		_check(tray != null and tray.visible,
			"selecting terrain reveals its bottom tray")
		panel.call("set_active_feature", &"placement")
		_check(tray != null and not tray.visible,
			"returning to placement hides the terrain tray")
		panel.set("_placement_selector", Callable(self, "_select_placement"))
		panel.call("set_active_feature", &"terrain")
		panel.call("_on_place_tool_pressed")
		_check(_placement_selections == 1 and tray != null and not tray.visible,
			"the common selector invokes the placement consumer and switches back")
		var place_button := panel.get("_place_tool_button") as Button
		place_button.set_pressed_no_signal(false)
		panel.call("_on_place_tool_pressed")
		_check(place_button.button_pressed,
			"the common selector keeps the active Placement choice selected")
		panel.call("set_active_feature", &"terrain")
		var terrain_button := panel.get("_terrain_tool_button") as Button
		terrain_button.set_pressed_no_signal(false)
		panel.call("_on_terrain_tool_pressed")
		_check(terrain_button.button_pressed,
			"the common selector keeps the active Terrain choice selected")
		panel.call("_set_collapsed", true)
		_check(scroll != null and not scroll.visible,
			"the controls can collapse to leave the landscape view clear")
		panel.free()
	if tool_script == null or not tool_script.can_instantiate():
		quit(1)
		return
	var camera := Camera3D.new()
	var rig := Node3D.new()
	rig.add_child(camera)
	var viewport := SubViewport.new()
	var context := ToolContext.new(camera, viewport, Callable(self, "_focus_at"))
	var tool: Variant = tool_script.new()
	tool.operation_requested.connect(_on_operation_requested)
	tool.status_changed.connect(_on_status_changed)
	tool.flatten_height_sampled.connect(_on_height_sampled)
	_check(tool.activate(context), "terrain tool accepts the shared pointer context")
	tool.set_brush(4.0, 0.75, true)
	_check(is_equal_approx(tool._footprint.outer_radius, 4.0),
		"the visible brush ring matches the selected world-space size")
	tool.handle_pointer(_mouse_pointer(Pointer.Phase.PRESS, Vector2(-1.0, -1.0)))
	_check(tool._footprint_mesh.visible,
		"the brush footprint appears at the live ground contact")
	tool.handle_pointer(_mouse_pointer(Pointer.Phase.MOVE, Vector2(0.0, 0.0)))
	_check(tool._stroke_line.visible,
		"the continuous stroke path remains visible while dragging")
	tool.handle_pointer(_mouse_pointer(Pointer.Phase.RELEASE, Vector2(1.0, 1.0)))
	_check(not tool._footprint_mesh.visible and not tool._stroke_line.visible,
		"the brush feedback clears when a stroke is submitted")
	_check(_operations.size() == 2 and _operations[0].kind == Operation.Kind.PREVIEW
		and _operations[1].kind == Operation.Kind.APPLY,
		"shell mouse pointer ID -1 prepares then applies one stroke on release")
	if not _operations.is_empty():
		var stroke: Variant = _operations[0].payload
		_check(stroke is StrokeIntent and stroke.points.size() == 3,
			"a complete path is submitted as one typed continuous stroke")
		_check(stroke.settings.radius_m == 4.0 and stroke.settings.strength == 0.75
			and stroke.settings.soft_edge,
			"brush size, strength, and soft falloff are captured with the stroke")
	tool.cancel(&"test_next_operation")
	_operations.clear()
	tool.set_operation(Brush.FLATTEN)
	_height = 3.25
	tool.sample_flatten_height()
	tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 11, Vector2(0.0, 0.0)))
	tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 11, Vector2(0.0, 0.0)))
	_check(is_equal_approx(_sampled_height, 3.25),
		"sample-height control captures the actual ground contact elevation")
	tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 12, Vector2(-2.0, -2.0)))
	tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 12, Vector2(-2.0, -2.0)))
	_check(_operations.size() == 2 and _operations[0].kind == Operation.Kind.PREVIEW
		and _operations[0].payload.operation == Brush.FLATTEN
		and is_equal_approx(_operations[0].payload.settings.target_height_m, 3.25),
		"flatten strokes use the sampled height target")
	tool.cancel(&"test_next_operation")
	_operations.clear()
	tool.set_operation(Brush.PAINT)
	tool.set_texture(4)
	tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 13, Vector2(-1.0, 0.0)))
	tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 13, Vector2(0.0, 0.0)))
	_check(_operations.size() == 2 and _operations[0].payload.operation == Brush.PAINT
		and int(_operations[0].payload.settings.texture_id) == 4
		and _operations[0].payload.settings.allowed_texture_ids == [0, 1, 2, 3, 4],
		"ground paint submits the selected registered palette slot")
	tool.cancel(&"test_next_operation")
	_operations.clear()
	tool.set_confirmation(true)
	tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 14, Vector2(-1.0, 0.0)))
	tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 14, Vector2(0.0, 0.0)))
	_check(_operations.size() == 1 and _operations[0].kind == Operation.Kind.PREVIEW
		and tool.has_preview(), "preview-first mode waits for explicit confirmation")
	tool.cancel(&"test_confirm_cancel")
	_check(_operations.size() == 2 and _operations[1].kind == Operation.Kind.CANCEL,
		"cancel discards a prepared but uncommitted stroke")
	_operations.clear()
	tool.set_confirmation(false)
	tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 15, Vector2(0.0, 0.0)))
	tool.cancel(&"multitouch")
	tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 15, Vector2(1.0, 0.0)))
	_check(_operations.is_empty(),
		"native multitouch takeover cancels the active path before it can commit")
	tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 16, Vector2(0.0, 0.0)))
	_miss_after_x = 10.0
	tool.handle_pointer(_pointer(Pointer.Phase.MOVE, 16, Vector2(20.0, 0.0)))
	tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 16, Vector2(1.0, 0.0)))
	_check(_operations.is_empty() and _last_status.begins_with("Stroke cancelled:"),
		"a missed or unready segment cancels instead of stitching across it")
	tool.deactivate()
	rig.free()
	viewport.free()
	print("=== TERRAIN_TOOL: %d checks, %s ===" % [
		_checks, "FAILED" if _failed else "passed",
	])
	quit(1 if _failed else 0)


func _focus_at(position: Vector2) -> ShWorldEditorFocusResult:
	if position.x > _miss_after_x:
		return FocusResult.miss("No ready terrain at that point.")
	return FocusResult.hit(Vector3(position.x, _height, position.y))


func _pointer(phase: int, pointer_id: int, position: Vector2) -> ShWorldEditorPointerIntent:
	return Pointer.new(phase, Pointer.Source.TOUCH, pointer_id, position)


func _mouse_pointer(phase: int, position: Vector2) -> ShWorldEditorPointerIntent:
	return Pointer.new(phase, Pointer.Source.MOUSE, -1, position)


func _on_operation_requested(operation: ShWorldEditorOperation) -> void:
	_operations.append(operation)


func _on_height_sampled(height_m: float) -> void:
	_sampled_height = height_m


func _on_status_changed(message: String) -> void:
	_last_status = message


func _select_placement() -> bool:
	_placement_selections += 1
	return true


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)
