class_name WorldDesignerPlacementPanel
extends Control

## Game-owned catalog and contextual controls for Designer Mode. The panel
## resolves only trusted catalog IDs and sends typed operations to the shared
## WorldDesignerPlacementTool.

const GRID_STEP_M := 0.5
const PREVIEW_SIZE := Vector2i(240, 176)
const CREAM := Color("#f7e8d5")
const BERRY := Color("#a33647")
const INK := Color("#3b342f")
const GOLD := Color("#e2b85f")

signal tool_selected(feature_kind: StringName)

var _host: WorldDesignerHost
var _world_root: AuthoredWorldRoot
var _editor: ShWorldEditorSession
var _settings: Node
var _tool: WorldDesignerPlacementTool
var _catalog_items: Array[Dictionary] = []
var _favorites: Array[String] = []
var _selected_category := "Nature"
var _selected_folder := "Trees"
var _selected_asset_id := ""
var _selected_ids: Array[StringName] = []
var _favorites_only := false
var _collapsed := true
var _snap_enabled := true
var _preview_active := false
var _active_bubble_group: StringName = &""
var _bubble_anchor := Vector3.ZERO
var _current_filter := ""

var _tray: PanelContainer
var _bubble: PanelContainer
var _body: HBoxContainer
var _grid: GridContainer
var _category_row: HBoxContainer
var _folder_row: HBoxContainer
var _search: LineEdit
var _preview_name: Label
var _preview_meta: Label
var _preview_viewport: SubViewport
var _preview_world_root: Node3D
var _preview_instance: Node3D
var _scale_field: LineEdit
var _degrees_field: LineEdit
var _snap_button: Button
var _multi_button: Button
var _collapse_button: Button
var _bubble_title: Label
var _bubble_groups: GridContainer
var _bubble_details: VBoxContainer
var _rotate_panel: VBoxContainer
var _scale_panel: VBoxContainer
var _nudge_panel: GridContainer
var _more_panel: GridContainer
var _preview_actions: HBoxContainer
var _catalog_selection_label: Label
var _expanded_scroll: ScrollContainer
var _expanded_content: VBoxContainer
var _search_row: HBoxContainer
var _select_button: Button
var _favorites_button: Button


func bind(host: WorldDesignerHost, world_root: AuthoredWorldRoot,
		editor: ShWorldEditorSession, selection_query: Callable) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(world_root) \
			or not is_instance_valid(editor) or not selection_query.is_valid():
		return false
	_host = host
	_world_root = world_root
	_editor = editor
	var world_tree := _world_root.get_tree()
	_settings = world_tree.root.get_node_or_null("GameSettings") if world_tree != null else null
	if not _host.edit_result.is_connected(_on_edit_result):
		_host.edit_result.connect(_on_edit_result)
	_catalog_items = AuthoredWorldCatalog.placement_items()
	if _catalog_items.is_empty():
		return false
	if _settings != null and _settings.has_method("get_designer_placement_favorites"):
		var values: Variant = _settings.call("get_designer_placement_favorites")
		if values is Array:
			for value: Variant in values:
				if value is String and not _favorites.has(value):
					_favorites.append(value)
	_tool = WorldDesignerPlacementTool.new()
	_tool.selection_query = selection_query
	_tool.selection_changed.connect(_on_selection_changed)
	_tool.bubble_hidden.connect(_hide_bubble)
	_tool.preview_active_changed.connect(_on_preview_active_changed)
	_tool.operation_requested.connect(_on_tool_operation_requested)
	_build_ui()
	_refresh_catalog()
	return true


func attach_to_editor() -> bool:
	if not is_instance_valid(_editor) or not is_instance_valid(_tray) \
			or not is_instance_valid(_bubble):
		return false
	var canvas := _editor.get_node_or_null("CanvasLayer") as CanvasLayer
	if canvas == null or get_parent() != null:
		return false
	canvas.add_child(self)
	if not _editor.register_interactive_control(_tray) \
			or not _editor.register_interactive_control(_bubble):
		_editor.unregister_interactive_control(_tray)
		_editor.unregister_interactive_control(_bubble)
		canvas.remove_child(self)
		return false
	_layout_controls()
	return true


func placement_tool() -> WorldDesignerPlacementTool:
	return _tool


func select_placement_tool() -> bool:
	if not is_instance_valid(_editor) or not is_instance_valid(_host) \
			or _host.is_read_only() or _tool == null:
		return false
	if not _editor.set_active_tool(_tool):
		return false
	tool_selected.emit(&"placement")
	return true


func detach_from_editor() -> void:
	if is_instance_valid(_tool) and _tool.is_active():
		_tool.cancel(&"designer_closed")
	if is_instance_valid(_editor):
		_editor.unregister_interactive_control(_tray)
		_editor.unregister_interactive_control(_bubble)
		if _tool != null and _tool.is_active() and _editor.has_method("set_active_tool"):
			_editor.set_active_tool(null)
	if get_parent() != null:
		get_parent().remove_child(self)
	queue_free()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout_controls)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _preview_active:
		_tool.request_cancel(&"cancel_key")
		accept_event()


func _build_ui() -> void:
	if _tray != null:
		return
	_tray = PanelContainer.new()
	_tray.name = "PlacementCatalogTray"
	_tray.mouse_filter = Control.MOUSE_FILTER_STOP
	_tray.add_theme_stylebox_override("panel", _panel_style(CREAM, Color("#9b7450")))
	add_child(_tray)
	var tray_column := VBoxContainer.new()
	tray_column.add_theme_constant_override("separation", 8)
	_tray.add_child(tray_column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	tray_column.add_child(header)
	_collapse_button = _button("⌄", func() -> void: _set_collapsed(not _collapsed), Vector2(48, 44))
	header.add_child(_collapse_button)
	var heading := Label.new()
	heading.text = "GARDEN DESIGNER"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_color_override("font_color", INK)
	heading.add_theme_font_size_override("font_size", 18)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(heading)
	_select_button = _button("Select", func() -> void: _enter_select_mode(), Vector2(90, 44))
	_select_button.name = "PlacementSelectButton"
	header.add_child(_select_button)
	_multi_button = _button("Multi: Off", func() -> void: _toggle_multi_select(), Vector2(100, 44))
	_multi_button.name = "PlacementMultiSelectButton"
	header.add_child(_multi_button)
	_favorites_button = _button("★", func() -> void: _toggle_favorites_only(), Vector2(48, 44))
	_favorites_button.name = "PlacementFavoritesButton"
	_favorites_button.tooltip_text = "Show favorites"
	header.add_child(_favorites_button)
	_expanded_scroll = ScrollContainer.new()
	_expanded_scroll.name = "PlacementCatalogScroll"
	_expanded_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_expanded_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_expanded_scroll.custom_minimum_size.y = 0.0
	_expanded_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_expanded_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_expanded_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
	tray_column.add_child(_expanded_scroll)
	_expanded_content = VBoxContainer.new()
	_expanded_content.name = "PlacementCatalogContent"
	_expanded_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_expanded_scroll.add_child(_expanded_content)
	_search_row = HBoxContainer.new()
	_search_row.add_theme_constant_override("separation", 8)
	_expanded_content.add_child(_search_row)
	_search = LineEdit.new()
	_search.name = "CatalogSearch"
	_search.placeholder_text = "Search plants, trees, stones…"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.y = 42
	_search.text_changed.connect(func(value: String) -> void:
		_current_filter = value.strip_edges().to_lower()
		_refresh_catalog())
	_search_row.add_child(_search)
	_snap_button = _button("Snap: 0.5 m", func() -> void: _toggle_snap(), Vector2(132, 42))
	_snap_button.name = "CatalogSnapButton"
	_search_row.add_child(_snap_button)
	_category_row = HBoxContainer.new()
	_category_row.name = "CatalogCategories"
	_category_row.add_theme_constant_override("separation", 6)
	_expanded_content.add_child(_category_row)
	_folder_row = HBoxContainer.new()
	_folder_row.name = "CatalogFolders"
	_folder_row.add_theme_constant_override("separation", 6)
	_expanded_content.add_child(_folder_row)
	_body = HBoxContainer.new()
	_body.name = "CatalogBody"
	_body.custom_minimum_size.y = 236
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_expanded_content.add_child(_body)
	var browser := ScrollContainer.new()
	browser.name = "CatalogItemList"
	browser.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	browser.size_flags_vertical = Control.SIZE_EXPAND_FILL
	browser.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(browser)
	_grid = GridContainer.new()
	_grid.name = "CatalogItemsGrid"
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	browser.add_child(_grid)
	var detail := VBoxContainer.new()
	detail.custom_minimum_size.x = 278
	detail.add_theme_constant_override("separation", 5)
	_body.add_child(detail)
	_preview_name = Label.new()
	_preview_name.text = "Choose an item"
	_preview_name.add_theme_color_override("font_color", INK)
	_preview_name.add_theme_font_size_override("font_size", 17)
	detail.add_child(_preview_name)
	var viewport_container := SubViewportContainer.new()
	viewport_container.custom_minimum_size = Vector2(PREVIEW_SIZE)
	viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	viewport_container.stretch = true
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_child(viewport_container)
	_preview_viewport = SubViewport.new()
	_preview_viewport.size = PREVIEW_SIZE
	_preview_viewport.own_world_3d = true
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_preview_viewport.transparent_bg = false
	viewport_container.add_child(_preview_viewport)
	_preview_world_root = Node3D.new()
	_preview_world_root.name = "CatalogPreviewRoot"
	_preview_viewport.add_child(_preview_world_root)
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#ece0ce")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#fff3dc")
	environment.ambient_light_energy = 0.8
	environment_node.environment = environment
	_preview_world_root.add_child(environment_node)
	var camera := Camera3D.new()
	camera.name = "CatalogCamera"
	camera.current = true
	_preview_world_root.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38, -32, 0)
	light.light_energy = 1.15
	_preview_world_root.add_child(light)
	_preview_meta = Label.new()
	_preview_meta.text = "Preview of the selected model"
	_preview_meta.add_theme_color_override("font_color", Color("#64564a"))
	_preview_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_preview_meta)
	_catalog_selection_label = Label.new()
	_catalog_selection_label.name = "CatalogSelectionStatus"
	_catalog_selection_label.text = "Tap an item, then tap the garden to place it."
	_catalog_selection_label.add_theme_color_override("font_color", Color("#64564a"))
	_catalog_selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_expanded_content.add_child(_catalog_selection_label)
	_build_bubble()
	_set_collapsed(true)


func _build_bubble() -> void:
	_bubble = PanelContainer.new()
	_bubble.name = "PlacementContextBubble"
	_bubble.mouse_filter = Control.MOUSE_FILTER_STOP
	_bubble.visible = false
	_bubble.custom_minimum_size = Vector2(244, 0)
	_bubble.add_theme_stylebox_override("panel", _panel_style(CREAM, BERRY))
	add_child(_bubble)
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 5)
	_bubble.add_child(contents)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	contents.add_child(header)
	_bubble_title = Label.new()
	_bubble_title.text = "Selected item"
	_bubble_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bubble_title.add_theme_color_override("font_color", INK)
	_bubble_title.add_theme_font_size_override("font_size", 15)
	_bubble_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bubble_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(_bubble_title)
	header.add_child(_button("×", func() -> void: _hide_bubble(), Vector2(44, 42)))
	_bubble_groups = GridContainer.new()
	_bubble_groups.columns = 2
	_bubble_groups.add_theme_constant_override("h_separation", 5)
	_bubble_groups.add_theme_constant_override("v_separation", 5)
	contents.add_child(_bubble_groups)
	_bubble_groups.add_child(_bubble_group_button("↶ ↷  Rotate", &"rotate"))
	_bubble_groups.add_child(_bubble_group_button("🌼  Scale", &"scale"))
	_bubble_groups.add_child(_bubble_group_button("✥  Nudge", &"nudge"))
	_bubble_groups.add_child(_bubble_group_button("•••  More", &"more"))
	_bubble_details = VBoxContainer.new()
	_bubble_details.add_theme_constant_override("separation", 5)
	contents.add_child(_bubble_details)
	_rotate_panel = _build_rotate_panel()
	_scale_panel = _build_scale_panel()
	_nudge_panel = _build_nudge_panel()
	_more_panel = _build_more_panel()
	_bubble_details.add_child(_rotate_panel)
	_bubble_details.add_child(_scale_panel)
	_bubble_details.add_child(_nudge_panel)
	_bubble_details.add_child(_more_panel)
	_set_bubble_group(&"")
	_preview_actions = HBoxContainer.new()
	_bubble_details.add_child(_preview_actions)
	_preview_actions.add_child(_button("Apply", func() -> void: _apply_preview(), Vector2(142, 46)))
	_preview_actions.add_child(_button("Cancel", func() -> void: _cancel_preview(), Vector2(142, 46)))
	_preview_actions.visible = false
	_refresh_bubble_panel_visibility()


func _bubble_group_button(label: String, group: StringName) -> Button:
	var button := _button(label, func() -> void: _toggle_bubble_group(group), Vector2(112, 48))
	button.mouse_entered.connect(func() -> void: _set_bubble_group(group))
	return button


func _build_rotate_panel() -> VBoxContainer:
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 4)
	var arrows := HBoxContainer.new()
	panel.add_child(arrows)
	arrows.add_child(_button("↶  −15°", func() -> void: _rotate_selected(-15.0), Vector2(108, 46)))
	arrows.add_child(_button("↷  +15°", func() -> void: _rotate_selected(15.0), Vector2(108, 46)))
	var exact := HBoxContainer.new()
	panel.add_child(exact)
	_degrees_field = LineEdit.new()
	_degrees_field.placeholder_text = "Degrees"
	_degrees_field.text = "0"
	_degrees_field.custom_minimum_size = Vector2(136, 46)
	_degrees_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_degrees_field.text_submitted.connect(func(_value: String) -> void: _rotate_from_field())
	exact.add_child(_degrees_field)
	exact.add_child(_button("Set °", func() -> void: _rotate_from_field(), Vector2(82, 46)))
	return panel


func _build_scale_panel() -> VBoxContainer:
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 4)
	var blossoms := HBoxContainer.new()
	panel.add_child(blossoms)
	blossoms.add_child(_button("🌼  Small 65%", func() -> void: _set_scale(65.0), Vector2(114, 46)))
	blossoms.add_child(_button("🌸  Large 140%", func() -> void: _set_scale(140.0), Vector2(118, 46)))
	var exact := HBoxContainer.new()
	panel.add_child(exact)
	_scale_field = LineEdit.new()
	_scale_field.placeholder_text = "% of original"
	_scale_field.text = "100"
	_scale_field.custom_minimum_size = Vector2(136, 46)
	_scale_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scale_field.text_submitted.connect(func(_value: String) -> void: _scale_from_field())
	exact.add_child(_scale_field)
	exact.add_child(_button("Set %", func() -> void: _scale_from_field(), Vector2(82, 46)))
	return panel


func _build_nudge_panel() -> GridContainer:
	var panel := GridContainer.new()
	panel.columns = 2
	panel.add_theme_constant_override("h_separation", 5)
	panel.add_theme_constant_override("v_separation", 5)
	panel.add_child(_button("↑", func() -> void: _nudge(Vector3(0, 0, -GRID_STEP_M)), Vector2(108, 48)))
	panel.add_child(_button("↓", func() -> void: _nudge(Vector3(0, 0, GRID_STEP_M)), Vector2(108, 48)))
	panel.add_child(_button("←", func() -> void: _nudge(Vector3(-GRID_STEP_M, 0, 0)), Vector2(108, 48)))
	panel.add_child(_button("→", func() -> void: _nudge(Vector3(GRID_STEP_M, 0, 0)), Vector2(108, 48)))
	return panel


func _build_more_panel() -> GridContainer:
	var panel := GridContainer.new()
	panel.columns = 2
	panel.add_theme_constant_override("h_separation", 5)
	panel.add_theme_constant_override("v_separation", 5)
	panel.add_child(_button("Duplicate", func() -> void: _duplicate_selected(), Vector2(108, 46)))
	panel.add_child(_button("Delete", func() -> void: _delete_selected(), Vector2(108, 46)))
	panel.add_child(_button("Align X", func() -> void: _align_selected(0), Vector2(108, 46)))
	panel.add_child(_button("Align Z", func() -> void: _align_selected(2), Vector2(108, 46)))
	panel.add_child(_button("Space X", func() -> void: _space_selected(0), Vector2(108, 46)))
	panel.add_child(_button("Space Z", func() -> void: _space_selected(2), Vector2(108, 46)))
	return panel


func _toggle_bubble_group(group: StringName) -> void:
	_set_bubble_group(&"" if _active_bubble_group == group else group)


func _set_bubble_group(group: StringName) -> void:
	_active_bubble_group = group
	_refresh_bubble_panel_visibility()
	_layout_controls()


func _refresh_bubble_panel_visibility() -> void:
	if _rotate_panel != null:
		_rotate_panel.visible = _active_bubble_group == &"rotate" and not _preview_active
	if _scale_panel != null:
		_scale_panel.visible = _active_bubble_group == &"scale" and not _preview_active
	if _nudge_panel != null:
		_nudge_panel.visible = _active_bubble_group == &"nudge" and not _preview_active
	if _more_panel != null:
		_more_panel.visible = _active_bubble_group == &"more" and not _preview_active
	if _bubble_groups != null:
		_bubble_groups.visible = not _preview_active
	if _preview_actions != null:
		_preview_actions.visible = _preview_active


func _refresh_catalog() -> void:
	if _grid == null:
		return
	for child: Node in _grid.get_children():
		child.queue_free()
	_rebuild_category_buttons()
	_rebuild_folder_buttons()
	var filtered := _filtered_catalog_items()
	for item: Dictionary in filtered:
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 2)
		var button_text := String(item.name)
		var item_button := _button(button_text, func() -> void: _choose_asset(item), Vector2(154, 56))
		card.add_child(item_button)
		var favorite_button := _button("★ Favorited" if _favorites.has(str(item.asset_id)) else "☆ Favorite",
			func() -> void: _toggle_favorite(str(item.asset_id)), Vector2(154, 36))
		card.add_child(favorite_button)
		_grid.add_child(card)
	if filtered.is_empty():
		var empty := Label.new()
		empty.text = "No garden items match this search."
		empty.add_theme_color_override("font_color", INK)
		_grid.add_child(empty)


func _rebuild_category_buttons() -> void:
	for child: Node in _category_row.get_children():
		child.queue_free()
	var categories: Array[String] = ["Nature", "Stones & Moss", "Lantern Garden"]
	for category: String in categories:
		var button := _button(category, func() -> void:
			_favorites_only = false
			_selected_category = category
			_selected_folder = ""
			_refresh_catalog(), Vector2(144, 42))
		button.button_pressed = _selected_category == category and not _favorites_only
		_category_row.add_child(button)
	var favorite_button := _button("★ Favorites", func() -> void:
		_favorites_only = true
		_selected_folder = ""
		_refresh_catalog(), Vector2(140, 42))
	favorite_button.button_pressed = _favorites_only
	_category_row.add_child(favorite_button)


func _rebuild_folder_buttons() -> void:
	for child: Node in _folder_row.get_children():
		child.queue_free()
	if _favorites_only:
		return
	var folders: Array[String] = []
	for item: Dictionary in _catalog_items:
		if str(item.category) == _selected_category and not folders.has(str(item.folder)):
			folders.append(str(item.folder))
	folders.sort()
	for folder: String in folders:
		var button := _button(folder, func() -> void:
			_selected_folder = folder
			_refresh_catalog(), Vector2(116, 38))
		button.button_pressed = _selected_folder == folder
		_folder_row.add_child(button)


func _filtered_catalog_items() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in _catalog_items:
		if _favorites_only and not _favorites.has(str(item.asset_id)):
			continue
		if not _favorites_only and str(item.category) != _selected_category:
			continue
		if not _favorites_only and not _selected_folder.is_empty() \
				and str(item.folder) != _selected_folder:
			continue
		if not _current_filter.is_empty():
			var searchable := "%s %s %s" % [str(item.name), str(item.folder), str(item.asset_id)]
			if not searchable.to_lower().contains(_current_filter):
				continue
		result.append(item)
	return result


func _choose_asset(item: Dictionary) -> void:
	_selected_asset_id = str(item.asset_id)
	select_placement_tool()
	_tool.set_asset(StringName(_selected_asset_id),
		AuthoredWorldCatalog.default_placement_rotation(_selected_asset_id))
	_preview_name.text = str(item.name)
	_catalog_selection_label.text = "Tap the garden to place %s. It will rest on the ground. Switch Pan off on touch." % str(item.name)
	_show_asset_preview(_selected_asset_id)
	_set_collapsed(true)


func _show_asset_preview(asset_id: String) -> void:
	if not is_instance_valid(_preview_viewport) or not is_instance_valid(_preview_world_root):
		return
	if is_instance_valid(_preview_instance):
		_preview_world_root.remove_child(_preview_instance)
		_preview_instance.queue_free()
	_preview_instance = null
	var resolved := AuthoredWorldCatalog.resolve_asset_scenes([asset_id])
	if not bool(resolved.get("ok", false)):
		_tool.set_placement_preview(_world_root, null)
		_preview_meta.text = "This catalog model is unavailable."
		return
	var packed := resolved.assets.get(asset_id) as PackedScene
	var instance := packed.instantiate() as Node3D if packed != null else null
	if instance == null:
		_tool.set_placement_preview(_world_root, null)
		_preview_meta.text = "This item has no 3D preview."
		return
	_tool.set_placement_preview(_world_root, packed)
	_preview_instance = instance
	_preview_world_root.add_child(instance)
	var local_bounds := AuthoredWorldCatalog.footprint_local_bounds({
		"asset_id": asset_id,
		"overrides": {},
	})
	if local_bounds.size.x <= 0.0 or local_bounds.size.y <= 0.0 or local_bounds.size.z <= 0.0:
		_preview_meta.text = "Preview is ready."
		return
	var center := local_bounds.position + local_bounds.size * 0.5
	instance.position = -center
	var camera := _preview_world_root.get_node("CatalogCamera") as Camera3D
	var span := maxf(local_bounds.size.x, maxf(local_bounds.size.y, local_bounds.size.z))
	camera.position = Vector3(span * 1.45, span * 0.9, span * 1.7)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	_preview_meta.text = "One live model preview. Scale uses the authored size."
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _toggle_favorite(asset_id: String) -> void:
	if _favorites.has(asset_id):
		_favorites.erase(asset_id)
	else:
		_favorites.append(asset_id)
	_favorites.sort()
	if is_instance_valid(_settings) and _settings.has_method("set_designer_placement_favorites"):
		_settings.call("set_designer_placement_favorites", _favorites)
	_refresh_catalog()


func _toggle_favorites_only() -> void:
	_favorites_only = not _favorites_only
	_selected_folder = ""
	_refresh_catalog()


func _enter_select_mode() -> void:
	_selected_asset_id = ""
	select_placement_tool()
	_tool.set_select_mode(true)
	_catalog_selection_label.text = "Tap an item in the garden. Turn on Multi-select to add more."


func _toggle_multi_select() -> void:
	_tool.set_multi_select(not _tool.multi_select)
	_multi_button.text = "Multi: On" if _tool.multi_select else "Multi: Off"


func _toggle_snap() -> void:
	_snap_enabled = not _snap_enabled
	_tool.snap_step = Vector3(GRID_STEP_M, 0.0, GRID_STEP_M) if _snap_enabled else Vector3.ZERO
	_snap_button.text = "Snap: 0.5 m" if _snap_enabled else "Snap: Off"


func _on_selection_changed(ids: Array, anchor: Vector3) -> void:
	_selected_ids.clear()
	for value: Variant in ids:
		if value is StringName and not _selected_ids.has(value):
			_selected_ids.append(value)
	_bubble_anchor = anchor
	if _selected_ids.is_empty():
		if not _preview_active:
			_hide_bubble()
		return
	_bubble_title.text = "%d item selected" % _selected_ids.size()
	_update_selection_actions()
	_show_bubble(anchor)


func _update_selection_actions() -> void:
	if _more_panel == null:
		return
	var buttons := _more_panel.get_children()
	if buttons.size() < 6:
		return
	(buttons[0] as Button).disabled = _selected_ids.is_empty()
	(buttons[1] as Button).disabled = _selected_ids.is_empty()
	(buttons[2] as Button).disabled = _selected_ids.size() < 2
	(buttons[3] as Button).disabled = _selected_ids.size() < 2
	(buttons[4] as Button).disabled = _selected_ids.size() < 3
	(buttons[5] as Button).disabled = _selected_ids.size() < 3


func _on_preview_active_changed(active: bool) -> void:
	_preview_active = active
	_refresh_bubble_panel_visibility()
	if active:
		_bubble_title.text = "Preview the placement"
		_show_bubble(_tool.context_anchor())
	elif not _selected_ids.is_empty():
		_show_bubble(_bubble_anchor)
	else:
		_hide_bubble()


func _on_tool_operation_requested(operation: ShWorldEditorOperation) -> void:
	if operation.kind == ShWorldEditorOperation.Kind.APPLY:
		_catalog_selection_label.text = "Applying this edit…"
	elif operation.kind == ShWorldEditorOperation.Kind.CANCEL:
		_catalog_selection_label.text = "Preview cancelled."


func _on_edit_result(result: WorldDesignerEditResult) -> void:
	if result == null:
		_catalog_selection_label.text = "The world edit service is unavailable."
	elif result.succeeded:
		_catalog_selection_label.text = "Working revision updated. Use Save when you are ready to keep it."
	else:
		_catalog_selection_label.text = result.message if not result.message.is_empty() \
			else "This edit could not be applied."


func _rotate_selected(degrees: float) -> void:
	_submit_selected_transform(Vector3.ZERO, degrees, -1.0, true)


func _rotate_from_field() -> void:
	var degrees := _degrees_field.text.strip_edges().to_float()
	if is_finite(degrees):
		_rotate_selected(degrees)


func _set_scale(percent: float) -> void:
	_scale_field.text = str(int(percent))
	_submit_selected_transform(Vector3.ZERO, 0.0, percent, false)


func _scale_from_field() -> void:
	var percent := _scale_field.text.strip_edges().to_float()
	if is_finite(percent) and percent > 0.0:
		_set_scale(percent)


func _nudge(offset: Vector3) -> void:
	if offset.is_zero_approx():
		return
	_submit_selected_transform(offset, 0.0, -1.0, false)


func _duplicate_selected() -> void:
	if _selected_ids.is_empty():
		return
	var offset := Vector3(GRID_STEP_M, 0.0, GRID_STEP_M)
	_submit(ShPlacementOperation.duplicate(_selected_ids, offset), _bubble_anchor)


func _delete_selected() -> void:
	if _selected_ids.is_empty():
		return
	_submit(ShPlacementOperation.delete(_selected_ids), _bubble_anchor)


func _align_selected(axis: int) -> void:
	if _selected_ids.size() < 2:
		return
	_submit(ShPlacementOperation.align(_selected_ids, axis), _bubble_anchor)


func _space_selected(axis: int) -> void:
	if _selected_ids.size() < 3:
		return
	_submit(ShPlacementOperation.space(_selected_ids, axis), _bubble_anchor)


func _submit_selected_transform(offset: Vector3, degrees: float,
		scale_percent: float, set_rotation: bool) -> void:
	if _selected_ids.is_empty():
		return
	var operation := ShPlacementOperation.transform_group(_selected_ids,
		offset, degrees, scale_percent, set_rotation,
		Vector3(GRID_STEP_M, 0.0, GRID_STEP_M) if _snap_enabled else Vector3.ZERO)
	_submit(operation, _bubble_anchor)


func _submit(operation: ShPlacementOperation, anchor: Vector3) -> void:
	if _tool == null or _host.is_read_only():
		return
	_tool.submit_intent(operation, anchor)


func _apply_preview() -> void:
	if _preview_active and _tool != null:
		_tool.request_apply()


func _cancel_preview() -> void:
	if _preview_active and _tool != null:
		_tool.request_cancel()


func _show_bubble(anchor: Vector3) -> void:
	if not is_instance_valid(_bubble) or not is_instance_valid(_editor) \
			or not is_instance_valid(_editor.camera):
		return
	_bubble_anchor = anchor
	_bubble.visible = true
	var viewport_size := get_viewport_rect().size
	var projected := _editor.camera.unproject_position(anchor)
	var bubble_size := _bubble.get_combined_minimum_size()
	bubble_size.x = minf(maxf(bubble_size.x, 244.0), maxf(1.0, viewport_size.x - 24.0))
	bubble_size.y = minf(maxf(bubble_size.y, 56.0), maxf(1.0, viewport_size.y - 24.0))
	_bubble.size = bubble_size
	var right := projected + Vector2(18.0, -bubble_size.y * 0.5)
	var left := projected - Vector2(bubble_size.x + 18.0, bubble_size.y * 0.5)
	var above := projected + Vector2(-bubble_size.x * 0.5, -bubble_size.y - 18.0)
	var below := projected + Vector2(-bubble_size.x * 0.5, 18.0)
	var candidates: Array[Vector2] = [right, left, above, below]
	var selected := _clamped_bubble_position(candidates[0], bubble_size, viewport_size)
	for candidate: Vector2 in candidates:
		var clamped := _clamped_bubble_position(candidate, bubble_size, viewport_size)
		if _position_avoids_tray(clamped, bubble_size):
			selected = clamped
			break
	_bubble.position = selected


func _clamped_bubble_position(candidate: Vector2, bubble_size: Vector2,
		viewport_size: Vector2) -> Vector2:
	return Vector2(
		clampf(candidate.x, 12.0, maxf(12.0, viewport_size.x - bubble_size.x - 12.0)),
		clampf(candidate.y, 12.0, maxf(12.0, viewport_size.y - bubble_size.y - 12.0))
	)


func _position_avoids_tray(position: Vector2, bubble_size: Vector2) -> bool:
	if _tray == null or not _tray.is_visible_in_tree():
		return true
	var bubble_rect := Rect2(position, bubble_size)
	return not bubble_rect.intersects(_tray.get_global_rect())


func _hide_bubble() -> void:
	if is_instance_valid(_bubble):
		_bubble.visible = false


func _set_collapsed(value: bool) -> void:
	_collapsed = value
	if _collapse_button != null:
		_collapse_button.text = "⌄" if value else "⌃"
	if _body != null:
		_body.visible = not value
	if _expanded_scroll != null:
		_expanded_scroll.visible = not value
	if _select_button != null:
		_select_button.visible = not value
	if _multi_button != null:
		_multi_button.visible = not value
	if _favorites_button != null:
		_favorites_button.visible = not value
	if _category_row != null:
		_category_row.visible = not value
	if _folder_row != null:
		_folder_row.visible = not value
	if _search != null:
		_search.visible = not value
	if _search_row != null:
		_search_row.visible = not value
	if _catalog_selection_label != null:
		_catalog_selection_label.visible = not value
	_layout_controls()


func _layout_controls() -> void:
	if not is_inside_tree() or not is_instance_valid(_tray):
		return
	var viewport_size := get_viewport_rect().size
	var available_width := maxf(1.0, viewport_size.x - 24.0)
	var width := minf(320.0 if _collapsed else 960.0, available_width)
	var expanded_height := minf(410.0, maxf(96.0, (viewport_size.y - 24.0) * 0.4))
	var tray_height := 64.0 if _collapsed else expanded_height
	var bottom_clearance := 12.0 if _collapsed else 96.0
	_tray.position = Vector2((viewport_size.x - width) * 0.5,
		viewport_size.y - tray_height - bottom_clearance)
	_tray.size = Vector2(width, tray_height)
	if _bubble != null and _bubble.visible:
		var anchor := _bubble_anchor
		call_deferred("_show_bubble", anchor)


func _button(label: String, callback: Callable, target: Vector2) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = target
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", BERRY)
	button.add_theme_color_override("font_pressed_color", BERRY)
	button.add_theme_stylebox_override("normal", _panel_style(Color("#fff8ed"), Color("#c9a47f")))
	button.add_theme_stylebox_override("hover", _panel_style(Color("#fff1d3"), GOLD))
	button.add_theme_stylebox_override("pressed", _panel_style(Color("#f4d9ac"), BERRY))
	button.add_theme_stylebox_override("focus", _panel_style(Color("#fff8ed"), BERRY))
	button.pressed.connect(callback)
	return button


func _panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style
