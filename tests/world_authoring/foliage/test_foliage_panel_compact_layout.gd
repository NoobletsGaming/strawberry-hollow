extends "res://tests/sandboxed_test.gd"

class TestHost extends WorldDesignerHost:
	var editor: ShWorldEditorSession
	var submitted: Array[ShWorldEditorOperation] = []

	func is_open() -> bool:
		return editor != null and editor.is_open

	func is_read_only() -> bool:
		return not is_open()

	func get_editor_session() -> ShWorldEditorSession:
		return editor

	func submit_tool_operation(operation: ShWorldEditorOperation) -> void:
		submitted.append(operation)


const PanelScript := preload("res://features/world_editor/world_designer_foliage_panel.gd")
const RootScript := preload("res://features/world_loading/authored_world_root.gd")
const LibraryScript := preload("res://features/vegetation/brush_authoring/my_brushes_library.gd")
const EditorScene := preload("res://addons/sh_world_editor/sh_world_editor_session.tscn")
const FocusResult := preload("res://addons/sh_world_editor/types/sh_world_editor_focus_result.gd")
const PointerIntent := preload("res://addons/sh_world_editor/types/sh_world_editor_pointer_intent.gd")
const EditorOperation := preload("res://addons/sh_world_editor/types/sh_world_editor_operation.gd")

var _checks := 0
var _failures := 0
var _tool_operations: Array[ShWorldEditorOperation] = []
var _tool_statuses: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(844, 390)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var world_root := RootScript.new() as AuthoredWorldRoot
	var host := TestHost.new()
	var editor := EditorScene.instantiate() as ShWorldEditorSession
	var options := ShWorldEditorSessionOptions.new()
	options.focus_query = Callable(self, "_focus_query")
	options.start_in_touch_pan_mode = false
	_check(editor.configure(options), "the preview editor accepts a ready terrain focus callback")
	viewport.add_child(world_root)
	viewport.add_child(host)
	viewport.add_child(editor)
	await process_frame
	editor.set_write_access(true)
	_check(editor.begin(), "the compact landscape editor session starts")
	host.editor = editor
	var library := LibraryScript.new() as MyBrushesLibrary
	var panel := PanelScript.new() as WorldDesignerFoliagePanel
	_check(panel.bind(host, world_root, editor, library),
		"the foliage panel binds before its first viewport attachment")
	_check(panel.attach_to_editor(), "the foliage panel registers with the shared editor")
	panel.set_active_feature(&"foliage")
	await process_frame
	panel.call("_layout_controls")
	var tray := panel.get_node(^"FoliageBrushStudio") as PanelContainer
	var footer_undo := editor.toolbar.undo_button as Control
	var footer_exit := editor.toolbar.exit_button as Control
	var collapsed := tray.get_global_rect()
	_check(collapsed.size.y <= 68.0
		and not collapsed.intersects(footer_undo.get_global_rect())
		and not collapsed.intersects(footer_exit.get_global_rect()),
		"the collapsed brush tab clears Undo and Exit at 844×390")
	_check(panel.find_child("FoliageStudioScroll", true, false) is ScrollContainer,
		"the catalog and brush controls live in a scrolling tray")

	panel.call("_toggle_expanded")
	await process_frame
	await process_frame
	panel.call("_layout_controls")
	var scroll := panel.find_child("FoliageStudioScroll", true, false) as ScrollContainer
	var safe_height := float(viewport.size.y - 24)
	_check(tray.size.y <= safe_height * 0.42 + 1.0
		and not tray.get_global_rect().intersects(footer_undo.get_global_rect())
		and not tray.get_global_rect().intersects(footer_exit.get_global_rect()),
		"the expanded catalog stays compact and above the shared footer")
	_check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page,
		"the full brush studio stays reachable through vertical scrolling")
	_check(panel.find_child("MyBrushesCards", true, false).get_child_count() > 0
		and panel.find_children("SubViewport", "", true, false).is_empty(),
		"brush cards draw thumbnails without a live viewport per card")

	var initial_recipe: Dictionary = panel.get("_active_recipe")
	var initial_id := str(initial_recipe.get("id", ""))
	panel.call("_begin_new_recipe")
	panel.call("_add_ingredient", "nature.plant.moss_tuft")
	panel.call("_on_share_changed", 60.0, 0)
	var draft: Dictionary = panel.get("_draft")
	_check(panel.get("_editing") and int(draft.species[0].share) == 60
		and str(panel.get("_active_recipe").get("id", "")) == initial_id,
		"a 60% draft recipe keeps its changes separate from Forest Floor")
	panel.call("_on_search_changed", "nature.")
	await process_frame
	var matches := panel.find_child("FoliageCatalogMatches", true, false) as HFlowContainer
	_check(matches.get_child_count() > 0 and matches.get_child_count() <= 18,
		"search filters addable species into a small scrollable result set")
	panel.call("_toggle_draft_preview")
	var tool: Variant = panel.call("foliage_tool")
	_check(panel.get("_draft_preview") and not bool(tool.get("apply_allowed"))
		and bool(tool.call("is_active")),
		"testing a brush draft activates a cancel-only scratch tool")
	tool.status_changed.connect(_on_tool_status)
	editor.tool_operation_requested.connect(_on_tool_operation)
	tool.call("handle_pointer", _pointer(PointerIntent.Phase.PRESS, 41, Vector2(50, 80)))
	tool.call("handle_pointer", _pointer(PointerIntent.Phase.MOVE, 41, Vector2(72, 80)))
	tool.call("handle_pointer", _pointer(PointerIntent.Phase.RELEASE, 41, Vector2(72, 80)))
	var apply_ui := panel.get("_apply_button") as Button
	var cancel_ui := panel.get("_cancel_button") as Button
	_check(bool(tool.call("has_preview")) and not apply_ui.visible and cancel_ui.visible
		and not _tool_operations.is_empty()
		and _tool_operations[0].kind == EditorOperation.Kind.PREVIEW,
		"a draft stroke produces a visible shared preview without an Apply button")
	_check(_tool_statuses.has("Draft preview ready. Cancel to discard."),
		"draft preview status never promises an Apply action")
	tool.call("request_apply")
	_check(not bool(tool.call("has_preview")) and _tool_operations.size() == 2
		and _tool_operations.back().kind == EditorOperation.Kind.CANCEL,
		"a draft Apply request is converted into cancellation before the shared command")
	panel.call("_toggle_draft_preview")
	panel.call("_cancel_recipe_edit")
	_check(not panel.get("_editing")
		and str(panel.get("_active_recipe").get("id", "")) == initial_id,
		"cancelling the recipe draft restores the original selected brush")

	panel.call("_begin_new_recipe")
	panel.call("_add_ingredient", "nature.plant.moss_tuft")
	panel.call("_on_share_changed", 35.0, 0)
	panel.call("_save_as_new_recipe")
	var saved_id := str(panel.get("_selected_recipe_id"))
	_check(not saved_id.is_empty() and saved_id != initial_id
		and not library.recipe(saved_id).is_empty(),
		"Save as New creates and selects a separate personal recipe")

	viewport.size = Vector2i(1280, 720)
	await process_frame
	panel.call("_layout_controls")
	_check(tray.size.x <= 1060.0 and not tray.get_global_rect().intersects(
		footer_undo.get_global_rect()),
		"the desktop brush studio uses the same footer-safe responsive layout")

	panel.detach_from_editor()
	editor.close(&"test_complete")
	viewport.queue_free()
	await process_frame
	print("Foliage panel layout: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _pointer(phase: int, pointer_id: int, position: Vector2) -> ShWorldEditorPointerIntent:
	return PointerIntent.new(phase, PointerIntent.Source.TOUCH, pointer_id, position)


func _focus_query(position: Vector2) -> ShWorldEditorFocusResult:
	return FocusResult.hit(Vector3(position.x * 0.1, 0.0, position.y * 0.1))


func _on_tool_operation(operation: ShWorldEditorOperation) -> void:
	_tool_operations.append(operation)


func _on_tool_status(message: String) -> void:
	_tool_statuses.append(message)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
