extends "res://tests/sandboxed_test.gd"
## Exercises terrain-tool handoff through the shared session lifecycle.

class PlacementTool extends ShWorldEditorTool:
	var activation_count := 0

	func _on_activate(_context: ShWorldEditorToolContext) -> void:
		activation_count += 1


const SessionScene := preload("res://addons/sh_world_editor/sh_world_editor_session.tscn")
const TerrainToolScript := preload("res://features/world_editor/world_designer_terrain_tool.gd")
const TerrainPanelScript := preload("res://features/world_editor/world_designer_terrain_panel.gd")
const ToolSelectorScript := preload("res://features/world_editor/world_designer_tool_selector.gd")
const Pointer := preload("res://addons/sh_world_editor/types/sh_world_editor_pointer_intent.gd")
const FocusResult := preload("res://addons/sh_world_editor/types/sh_world_editor_focus_result.gd")
const Operation := preload("res://addons/sh_world_editor/types/sh_world_editor_operation.gd")

var _failures := 0
var _operations: Array[ShWorldEditorOperation] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(844, 390)
	var host := Node3D.new()
	root.add_child(host)
	var session := SessionScene.instantiate() as ShWorldEditorSession
	var options := ShWorldEditorSessionOptions.new()
	options.focus_query = Callable(self, "_focus_query")
	options.start_in_touch_pan_mode = false
	_check(session.configure(options), "configure the shared session")
	host.add_child(session)
	await process_frame
	session.tool_operation_requested.connect(_on_tool_operation)
	session.set_write_access(true)
	_check(session.begin(), "start the shared editor session")
	var terrain_panel := TerrainPanelScript.new() as Control
	terrain_panel.call("_build_ui")
	session.get_node("CanvasLayer").add_child(terrain_panel)
	var terrain_tray := terrain_panel.find_child("TerrainToolTray", true, false) as Control
	var tool_selector := ToolSelectorScript.new() as WorldDesignerToolSelector
	var selected_features: Array[StringName] = []
	_check(tool_selector.register_feature(&"placement", "Place")
		and tool_selector.register_feature(&"terrain", "Terrain")
		and tool_selector.register_feature(&"foliage", "Foliage")
		and tool_selector.register_feature(&"water", "Water"),
		"the shared selector registers four independent designer tools")
	tool_selector.feature_selected.connect(func(feature_kind: StringName) -> void:
		selected_features.append(feature_kind)
	)
	_check(tool_selector.attach_to_editor(session), "attach the selector to the shared canvas")
	var tool_selector_control := tool_selector.control_for_input()
	var footer := session.toolbar.get_node("ShellMargin/Rows/BottomRow") as Control
	var navigation := session.toolbar.get_node("ShellMargin/Rows/TopRow/NavigationPanel") as Control
	_check(session.register_interactive_control(terrain_tray),
		"register the terrain tray with the shared input shell")
	terrain_panel.call("set_active_feature", &"terrain")
	await process_frame
	terrain_panel.call("_layout_controls")
	tool_selector.call("_layout_controls")
	_check(not terrain_tray.get_global_rect().intersects(footer.get_global_rect())
		and not tool_selector_control.get_global_rect().intersects(navigation.get_global_rect()),
		"the four-tool landscape selector clears Undo/status/Exit and top navigation")
	var water_button := tool_selector.button_for_feature(&"water")
	water_button.pressed.emit()
	_check(selected_features == [&"water"],
		"the selector emits feature requests without activating feature tools")
	tool_selector.set_active_feature(&"foliage")
	_check(tool_selector.active_feature() == &"foliage"
		and tool_selector.button_for_feature(&"foliage").button_pressed,
		"the binder can reflect a newly activated feature without re-emitting")
	root.size = Vector2i(1280, 720)
	await process_frame
	terrain_panel.call("_layout_controls")
	tool_selector.call("_layout_controls")
	_check(not terrain_tray.get_global_rect().intersects(footer.get_global_rect()),
		"the real 1280x720 desktop layout leaves the shell footer clear")
	root.size = Vector2i(844, 390)
	await process_frame
	terrain_panel.call("_layout_controls")
	tool_selector.call("_layout_controls")

	var terrain_tool: WorldDesignerTerrainTool = TerrainToolScript.new()
	terrain_tool.set_confirmation(true)
	var placement_tool := PlacementTool.new()
	_check(session.set_active_tool(terrain_tool), "select the terrain tool")
	terrain_tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 71, Vector2(0.0, 0.0)))
	terrain_tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 71, Vector2(1.0, 0.0)))
	_check(terrain_tool.has_preview() and _operations.size() == 1
		and _operations[0].kind == Operation.Kind.PREVIEW,
		"a preview-first stroke waits in the shared pending slot")
	_check(session.set_active_tool(placement_tool), "switch to Placement while a stroke is pending")
	_check(not terrain_tool.has_preview() and not terrain_tool.is_active()
		and placement_tool.is_active() and _operations.size() == 2
		and _operations[1].kind == Operation.Kind.CANCEL,
		"switching tools cancels the pending terrain preview before Placement activates")

	_check(session.set_active_tool(terrain_tool), "switch back to Terrain from Placement")
	_check(terrain_tool.is_active(), "Terrain can be selected again after cancellation")
	terrain_tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 72, Vector2(0.0, 0.0)))
	terrain_tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 72, Vector2(1.0, 0.0)))
	_check(terrain_tool.has_preview(), "the reselected terrain tool accepts a fresh stroke")
	_check(session.set_active_tool(placement_tool), "return to Placement after a terrain stroke")
	_check(placement_tool.is_active() and placement_tool.activation_count == 2
		and not terrain_tool.has_preview() and _operations.back().kind == Operation.Kind.CANCEL,
		"returning to Placement cancels the second pending stroke and reactivates its tool")

	session.close(&"test_complete")
	session.unregister_interactive_control(terrain_tray)
	tool_selector.detach_from_editor()
	terrain_panel.queue_free()
	host.queue_free()
	await process_frame
	print("=== TERRAIN TOOL SWITCH: %d failures ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _focus_query(position: Vector2) -> ShWorldEditorFocusResult:
	return FocusResult.hit(Vector3(position.x, 1.0, position.y))


func _pointer(phase: int, pointer_id: int, position: Vector2) -> ShWorldEditorPointerIntent:
	return Pointer.new(phase, Pointer.Source.TOUCH, pointer_id, position)


func _on_tool_operation(operation: ShWorldEditorOperation) -> void:
	_operations.append(operation)


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
