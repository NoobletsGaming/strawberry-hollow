extends "res://tests/sandboxed_test.gd"
## Exercise grass controls and shared preview requests at landscape size.

class TestHost extends WorldDesignerHost:
	var editor: ShWorldEditorSession

	func is_open() -> bool:
		return editor != null and editor.is_open

	func is_read_only() -> bool:
		return not is_open()

	func get_editor_session() -> ShWorldEditorSession:
		return editor

	func submit_tool_operation(_operation: ShWorldEditorOperation) -> void:
		pass


class TestWorld extends AuthoredWorldRoot:
	var data: Dictionary

	func authoring_snapshot() -> Dictionary:
		return data.duplicate(true)


const PanelScript := preload("res://features/world_editor/world_designer_foliage_panel.gd")
const Adapter := preload("res://features/vegetation/brush_authoring/foliage_world_authoring_adapter.gd")
const EditorScene := preload("res://addons/sh_world_editor/sh_world_editor_session.tscn")
const Pointer := preload("res://addons/sh_world_editor/types/sh_world_editor_pointer_intent.gd")

var _checks := 0
var _failures := 0
var _operations: Array[ShWorldEditorOperation] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(844, 390)
	root.add_child(viewport)
	var world := TestWorld.new()
	world.data = _fixture()
	var host := TestHost.new()
	var editor := EditorScene.instantiate() as ShWorldEditorSession
	var options := ShWorldEditorSessionOptions.new()
	options.focus_query = Callable(self, "_focus")
	options.start_in_touch_pan_mode = false
	_check(editor.configure(options), "Configure editor")
	viewport.add_child(host)
	viewport.add_child(editor)
	await process_frame
	editor.set_write_access(true)
	_check(editor.begin(), "Begin editor")
	host.editor = editor
	var panel := PanelScript.new() as WorldDesignerFoliagePanel
	_check(panel.bind(host, world, editor, MyBrushesLibrary.new()), "Bind foliage panel")
	_check(panel.attach_to_editor(), "Attach panel")
	panel.set_active_feature(&"foliage")
	await process_frame
	var tray := panel.get_node(^"FoliageBrushStudio") as PanelContainer
	var grass_button := panel.get("_open_grass_button") as Button
	_check(grass_button.visible and tray.get_global_rect().encloses(grass_button.get_global_rect()),
		"Grass is available from the collapsed tray")
	var original_recipe: Dictionary = panel.get("_active_recipe").duplicate(true)
	panel.call("_open_grass")
	await process_frame
	_check(panel.get("_grass_mode") and not (panel.get("_plants_body") as Control).visible
		and (panel.get("_grass_body") as Control).visible, "Grass controls replace plant controls")
	var density := panel.get("_grass_density") as SpinBox
	var radius := panel.get("_grass_radius") as SpinBox
	var player := panel.get("_grass_player") as CheckBox
	var wind := panel.get("_grass_wind") as CheckBox
	_check(density.min_value == 1 and density.max_value == 64 and density.value == 56
		and radius.editable, "Density and radius are available")
	var radius_minus := radius.get_parent().get_child(0) as Button
	var radius_plus := radius.get_parent().get_child(2) as Button
	var initial_radius := radius.value
	radius_plus.pressed.emit()
	radius_minus.pressed.emit()
	_check(is_equal_approx(radius.value, initial_radius), "Touch step buttons adjust the radius")
	_check(player.get_theme_color("font_color").is_equal_approx(WorldDesignerFoliagePanel.INK)
		and wind.get_theme_color("font_color").is_equal_approx(WorldDesignerFoliagePanel.INK),
		"Response labels use the readable foreground color")
	var scroll := panel.find_child("FoliageStudioScroll", true, false) as ScrollContainer
	_check(scroll != null and tray.size.y <= 210,
		"Grass controls use the compact scrolling tray")
	var tool := panel.foliage_tool()
	editor.tool_operation_requested.connect(func(op: ShWorldEditorOperation) -> void: _operations.append(op))
	density.value = 32
	player.button_pressed = false
	wind.button_pressed = true
	# The hidden plant setting must not change grass coverage.
	tool.feathered = false
	_stroke(tool)
	_check(not _operations.is_empty() and _operations.back().kind == ShWorldEditorOperation.Kind.PREVIEW,
		"Paint requests a preview")
	if not _operations.is_empty():
		var intent := _operations.back().payload as FoliageStrokeIntent
		_check(intent != null and intent.grass_mode and intent.grass_density == 32
			and not intent.grass_player and intent.grass_wind, "Paint carries independent grass settings")
		_check(intent != null and intent.feathered, "Grass uses its own edge setting")
	tool.request_cancel()
	panel.call("_on_grass_select_pressed")
	tool.handle_pointer(_pointer(Pointer.Phase.PRESS))
	var selected: Dictionary = panel.get("_grass_selection")
	_check(not selected.is_empty() and int(selected.get("seed", 0)) == 42,
		"Tap selects the painted patch")
	_check(density.value == 56 and player.button_pressed and wind.button_pressed,
		"Selection loads the patch settings")
	density.value = 20
	wind.button_pressed = false
	panel.call("_on_grass_update_pressed")
	if not _operations.is_empty():
		var update := _operations.back().payload as FoliageStrokeIntent
		_check(update != null and update.operation == FoliageStrokeIntent.Operation.UPDATE
			and update.grass_patch_seed == 42 and update.grass_density == 20 and not update.grass_wind,
			"Selected settings preview targets the original seed")
	tool.request_cancel()
	panel.call("_on_erase_pressed")
	_stroke(tool)
	if not _operations.is_empty():
		var erase := _operations.back().payload as FoliageStrokeIntent
		_check(erase != null and erase.grass_mode and erase.operation == FoliageStrokeIntent.Operation.ERASE,
			"Erase resumes grass brushing after selection")
	tool.request_cancel()
	panel.call("_set_grass_mode", false)
	_check(panel.get("_active_recipe") == original_recipe and (panel.get("_plants_body") as Control).visible,
		"Returning to plants preserves the active recipe")
	panel.detach_from_editor()
	editor.close(&"test_complete")
	world.free()
	viewport.queue_free()
	await process_frame
	print("=== GRASS PANEL: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures else 0)


func _fixture() -> Dictionary:
	var heights: Array[float] = []
	heights.resize(4096)
	heights.fill(0.0)
	var snapshot := {
		"manifest": {"level_id": "fe2393fa-6c82-4e4c-993f-147bdf57fac8",
			"catalog": {"id": "sh.chibi", "major": 1, "min_minor": 0},
			"bounds_cells": {"min": [0, 0], "max": [0, 0]}},
		"chunks": {Vector2i.ZERO: {"cell": [0, 0], "height_samples_m": heights, "placements": []}},
	}
	var intent := FoliageStrokeIntent.new(FoliageStrokeIntent.Operation.PAINT,
		[Vector3(2.1, 0, 2.1)], {}, 1.0, 1.8, 1, true, 42,
		"00000000-0000-4000-8000-000000000042")
	intent.grass_mode = true
	var adapter := Adapter.new()
	var plan := adapter.build_patch_plan(intent, snapshot)
	if plan == null:
		_check(false, "Create grass fixture: " + adapter.last_build_detail())
		return snapshot
	for cell: Vector2i in plan.changed_cells:
		snapshot.chunks[cell] = plan.changed_chunks[cell].duplicate(true)
	return snapshot


func _focus(_position: Vector2) -> ShWorldEditorFocusResult:
	return ShWorldEditorFocusResult.hit(Vector3(2.1, 0, 2.1))


func _pointer(phase: int) -> ShWorldEditorPointerIntent:
	return Pointer.new(phase, Pointer.Source.TOUCH, 1, Vector2(50, 80))


func _stroke(tool: WorldDesignerFoliageTool) -> void:
	tool.handle_pointer(_pointer(Pointer.Phase.PRESS))
	tool.handle_pointer(_pointer(Pointer.Phase.RELEASE))


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL " + message)
