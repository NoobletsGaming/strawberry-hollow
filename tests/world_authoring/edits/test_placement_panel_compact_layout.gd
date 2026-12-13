extends "res://tests/sandboxed_test.gd"

const PanelScript := preload("res://features/world_editor/world_designer_placement_panel.gd")
const HostScript := preload("res://features/world_editor/world_designer_host.gd")
const RootScript := preload("res://features/world_loading/authored_world_root.gd")
const WorldEditorSessionScene := preload("res://addons/sh_world_editor/sh_world_editor_session.tscn")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var layout_viewport := SubViewport.new()
	layout_viewport.size = Vector2i(844, 390)
	layout_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(layout_viewport)
	var world_root := RootScript.new() as AuthoredWorldRoot
	var host := HostScript.new() as WorldDesignerHost
	var editor := WorldEditorSessionScene.instantiate() as ShWorldEditorSession
	layout_viewport.add_child(world_root)
	layout_viewport.add_child(host)
	layout_viewport.add_child(editor)
	await process_frame
	var panel := PanelScript.new() as WorldDesignerPlacementPanel
	_check(panel.bind(host, world_root, editor, Callable(self, "_selection_query")),
		"the game-owned placement panel builds in the compact landscape viewport")
	_check(panel.attach_to_editor(), "the panel registers its catalog overlay with the editor")
	await process_frame
	panel.call("_layout_controls")
	var tray := panel.get_node("PlacementCatalogTray") as PanelContainer
	var collapsed_rect := tray.get_global_rect()
	var undo_button := editor.toolbar.undo_button as Control
	var exit_button := editor.toolbar.exit_button as Control
	_check(tray.size.y <= 68.0
		and not collapsed_rect.intersects(undo_button.get_global_rect())
		and not collapsed_rect.intersects(exit_button.get_global_rect()),
		"the one-row closed tab leaves the shared Undo and Exit footer hit areas clear")
	_check(not (_find_panel_control(panel, "CatalogSnapButton") as Button).is_visible_in_tree()
		and not (_find_panel_control(panel, "PlacementSelectButton") as Button).is_visible_in_tree(),
		"collapsed state hides second-row and expanded-only controls")

	panel.call("_set_collapsed", false)
	await process_frame
	await process_frame
	var expanded_rect := tray.get_global_rect()
	var scroll := _find_panel_control(panel, "PlacementCatalogScroll") as ScrollContainer
	var safe_height := float(layout_viewport.size.y - 24)
	_check(expanded_rect.size.y <= safe_height * 0.4 + 1.0
		and not expanded_rect.intersects(undo_button.get_global_rect())
		and not expanded_rect.intersects(exit_button.get_global_rect()),
		"expanded tray uses about 40 percent of safe height above the shared footer "
		+ "(tray %s, safe %s, undo %s, exit %s)" % [expanded_rect, safe_height,
			undo_button.get_global_rect(), exit_button.get_global_rect()])
	_check(scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page,
		"the expanded filters, preview, and status are reachable through vertical scrolling")
	for node_name: String in [
		"CatalogSearch", "CatalogSnapButton", "CatalogCategories",
		"CatalogFolders", "CatalogBody", "CatalogSelectionStatus",
	]:
		var control := _find_panel_control(panel, node_name)
		_check(scroll.is_ancestor_of(control),
			"expanded catalog control scrolls with the tray: %s" % node_name)
	var status := _find_panel_control(panel, "CatalogSelectionStatus")
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await process_frame
	_check(scroll.get_global_rect().intersects(status.get_global_rect()),
		"the bottom placement instructions remain reachable at 844×390")
	var item_list := _find_panel_control(panel, "CatalogItemList") as ScrollContainer
	panel.set("_selected_folder", "Flowers")
	panel.call("_refresh_catalog")
	await process_frame
	_check((_find_panel_control(panel, "CatalogItemsGrid") as GridContainer).get_child_count() >= 8
		and item_list.get_v_scroll_bar().max_value > item_list.get_v_scroll_bar().page,
		"long flower lists retain their own scrollable item region")

	panel.detach_from_editor()
	layout_viewport.queue_free()
	print("Placement panel compact layout: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _selection_query(_position: Vector2) -> StringName:
	return &""


func _find_panel_control(panel: Node, node_name: String) -> Control:
	return panel.find_child(node_name, true, false) as Control


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
