class_name WorldDesignerFoliagePanel
extends Control
## Compact in-game brush library and foliage tool for Designer Mode.

signal tool_selected(feature_kind: StringName)

const SafeAreaScript := preload("res://ui/layout/safe_area.gd")
const CatalogScript := preload("res://features/world_loading/authored_world_catalog.gd")
const ToolScript := preload("res://features/world_editor/world_designer_foliage_tool.gd")
const ThumbnailScript := preload("res://features/world_editor/foliage_recipe_thumbnail.gd")
const IntentScript := preload("res://features/vegetation/brush_authoring/foliage_stroke_intent.gd")

const CREAM := Color("#f7e8d5")
const BERRY := Color("#a33647")
const INK := Color("#3b342f")
const GOLD := Color("#e2b85f")
const FOOTER_RESERVE_M := 94.0
const EXPANDED_HEIGHT_FRACTION := 0.42

var _host: WorldDesignerHost
var _world_root: AuthoredWorldRoot
var _editor: ShWorldEditorSession
var _library: MyBrushesLibrary
var _tool: WorldDesignerFoliageTool
var _catalog_items: Array[Dictionary] = []
var _active_recipe: Dictionary = {}
var _draft: Dictionary = {}
var _selected_recipe_id := ""
var _edit_origin_id := ""
var _editing := false
var _draft_is_new := false
var _favorites_only := false
var _collapsed := true
var _read_only := false
var _preview_active := false
var _draft_preview := false
var _confirmation_before_draft_preview := true
var _active_feature: StringName = &"placement"
var _current_filter := ""
var _grass_mode := false
var _grass_selecting := false
var _grass_selection: Dictionary = {}
var _plants_body: VBoxContainer
var _grass_body: VBoxContainer
var _plants_tab: Button
var _grass_tab: Button
var _grass_select: Button
var _grass_update: Button
var _grass_radius: SpinBox
var _grass_density: SpinBox
var _grass_player: CheckBox
var _grass_wind: CheckBox
var _grass_selection_label: Label

var _tray: PanelContainer
var _header_title: Label
var _collapse_button: Button
var _paint_button: Button
var _erase_button: Button
var _browse_button: Button
var _open_grass_button: Button
var _favorite_filter_button: Button
var _body: ScrollContainer
var _body_content: VBoxContainer
var _library_row: HFlowContainer
var _recipe_editor: VBoxContainer
var _thumbnail: FoliageRecipeThumbnail
var _recipe_title: Label
var _recipe_name: LineEdit
var _share_summary: Label
var _share_meter: ProgressBar
var _search: LineEdit
var _matches: HFlowContainer
var _ingredients: VBoxContainer
var _brush_size: HSlider
var _brush_size_value: Label
var _spacing: HSlider
var _spacing_value: Label
var _density: HSlider
var _density_value: Label
var _soft_edge: CheckBox
var _confirm_toggle: CheckBox
var _apply_button: Button
var _cancel_button: Button
var _save_button: Button
var _save_as_button: Button
var _cancel_edit_button: Button
var _draft_preview_button: Button
var _status: Label
var _share_fields: Array[SpinBox] = []


func bind(
	host: WorldDesignerHost,
	world_root: AuthoredWorldRoot,
	editor: ShWorldEditorSession,
	library: MyBrushesLibrary
) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(world_root) \
			or not is_instance_valid(editor) or library == null:
		return false
	_host = host
	_world_root = world_root
	_editor = editor
	_library = library
	_read_only = host.is_read_only()
	_catalog_items = _foliage_items(CatalogScript.placement_items())
	if _catalog_items.is_empty():
		return false
	_active_recipe = _library.default_recipe()
	var saved_default := _library.recipe(MyBrushesLibrary.DEFAULT_ID)
	if not saved_default.is_empty():
		_active_recipe = saved_default
	_selected_recipe_id = str(_active_recipe.get("id", MyBrushesLibrary.DEFAULT_ID))
	_tool = ToolScript.new() as WorldDesignerFoliageTool
	_tool.set_recipe(_active_recipe)
	_tool.preview_active_changed.connect(_on_preview_active_changed)
	_tool.status_changed.connect(_on_tool_status_changed)
	_tool.stroke_ready.connect(_on_stroke_ready)
	_tool.grass_selected.connect(_on_grass_selected)
	if not _host.edit_result.is_connected(_on_edit_result):
		_host.edit_result.connect(_on_edit_result)
	_build_ui()
	_refresh_all()
	_refresh_access()
	return true


func attach_to_editor() -> bool:
	if not is_instance_valid(_editor) or not is_instance_valid(_tray) or get_parent() != null:
		return false
	var canvas := _editor.get_node_or_null("CanvasLayer") as CanvasLayer
	if canvas == null:
		return false
	canvas.add_child(self)
	if not _editor.register_interactive_control(_tray):
		_editor.unregister_interactive_control(_tray)
		canvas.remove_child(self)
		return false
	_layout_controls()
	return true


func select_foliage_tool() -> bool:
	if _read_only or not is_instance_valid(_editor) or not _editor.is_open \
			or not is_instance_valid(_tool):
		return false
	if _editing and not _draft_preview:
		_status.text = "Save or cancel this brush draft before painting."
		return false
	_tool.set_recipe(_draft if _draft_preview else _active_recipe)
	if not _editor.set_active_tool(_tool):
		return false
	set_active_feature(&"foliage")
	tool_selected.emit(&"foliage")
	return true


func foliage_tool() -> WorldDesignerFoliageTool:
	return _tool


func set_active_feature(feature_kind: StringName) -> void:
	if feature_kind not in [&"placement", &"terrain", &"foliage", &"water"]:
		return
	_active_feature = feature_kind
	if _tray != null:
		_tray.visible = feature_kind == &"foliage"


func detach_from_editor() -> void:
	if is_instance_valid(_tool) and _tool.is_active():
		_tool.cancel(&"designer_closed")
	if is_instance_valid(_editor):
		_editor.unregister_interactive_control(_tray)
		if _tool != null and _tool.is_active():
			_editor.set_active_tool(null)
	if is_instance_valid(_host) and _host.edit_result.is_connected(_on_edit_result):
		_host.edit_result.disconnect(_on_edit_result)
	if get_parent() != null:
		get_parent().remove_child(self)
	queue_free()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout_controls)
	SafeAreaScript.watch(self, _layout_controls)
	_set_collapsed(_collapsed)
	_layout_controls()


func _build_ui() -> void:
	if _tray != null:
		return
	_tray = PanelContainer.new()
	_tray.name = "FoliageBrushStudio"
	_tray.mouse_filter = Control.MOUSE_FILTER_STOP
	_tray.add_theme_stylebox_override("panel", _panel_style(CREAM, Color("#9b7450")))
	add_child(_tray)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	_tray.add_child(column)
	_build_header(column)
	_body = ScrollContainer.new()
	_body.name = "FoliageStudioScroll"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_body.mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(_body)
	_body_content = VBoxContainer.new()
	_body_content.add_theme_constant_override("separation", 7)
	_body_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(_body_content)
	_plants_body = VBoxContainer.new()
	_body_content.add_child(_plants_body)
	_build_library(_plants_body)
	_build_recipe_editor(_plants_body)
	_build_stroke_controls(_plants_body)
	_grass_body = VBoxContainer.new()
	_body_content.add_child(_grass_body)
	_build_grass_controls(_grass_body)
	_refresh_grass_controls()
	_build_actions(_body_content)
	_set_collapsed(_collapsed)


func _build_header(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	parent.add_child(row)
	_collapse_button = _button("⌃", func() -> void: _set_collapsed(not _collapsed), Vector2(40, 42))
	_collapse_button.tooltip_text = "Expand My Brushes" if _collapsed else "Collapse My Brushes"
	row.add_child(_collapse_button)
	_header_title = Label.new()
	_header_title.text = "FOLIAGE"
	_header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_header_title.add_theme_color_override("font_color", INK)
	_header_title.add_theme_font_size_override("font_size", 16)
	row.add_child(_header_title)
	_browse_button = _button("My Brushes", _open_plants, Vector2(102, 42))
	_browse_button.toggle_mode = true
	row.add_child(_browse_button)
	_open_grass_button = _button("Grass", _open_grass, Vector2(64, 42))
	_open_grass_button.toggle_mode = true
	row.add_child(_open_grass_button)
	_plants_tab = _browse_button
	_grass_tab = _open_grass_button
	_paint_button = _button("Paint", _on_paint_pressed, Vector2(68, 42))
	_paint_button.toggle_mode = true
	row.add_child(_paint_button)
	_erase_button = _button("Erase", _on_erase_pressed, Vector2(68, 42))
	_erase_button.toggle_mode = true
	row.add_child(_erase_button)
	_apply_button = _button("Apply", _on_apply_pressed, Vector2(76, 42))
	_cancel_button = _button("Cancel", _on_cancel_pressed, Vector2(76, 42))
	_apply_button.visible = false
	_cancel_button.visible = false
	row.add_child(_apply_button)
	row.add_child(_cancel_button)


func _build_library(parent: VBoxContainer) -> void:
	var label := Label.new()
	label.text = "MY BRUSHES · Choose a mix or make your own"
	label.add_theme_color_override("font_color", INK)
	parent.add_child(label)
	_library_row = HFlowContainer.new()
	_library_row.name = "MyBrushesCards"
	_library_row.add_theme_constant_override("h_separation", 7)
	_library_row.add_theme_constant_override("v_separation", 5)
	parent.add_child(_library_row)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	parent.add_child(actions)
	actions.add_child(_button("＋ New", _begin_new_recipe, Vector2(90, 40)))
	actions.add_child(_button("Duplicate", _duplicate_recipe, Vector2(100, 40)))
	_favorite_filter_button = _button("Favorites", _toggle_favorites_only, Vector2(106, 40))
	_favorite_filter_button.toggle_mode = true
	actions.add_child(_favorite_filter_button)
	_thumbnail = ThumbnailScript.new() as FoliageRecipeThumbnail
	_thumbnail.name = "CurrentBrushPreview"
	_thumbnail.custom_minimum_size = Vector2(172, 62)
	_thumbnail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(_thumbnail)
	_recipe_title = Label.new()
	_recipe_title.add_theme_color_override("font_color", INK)
	parent.add_child(_recipe_title)
	var edit_actions := HBoxContainer.new()
	edit_actions.add_theme_constant_override("separation", 6)
	parent.add_child(edit_actions)
	edit_actions.add_child(_button("Edit brush", _edit_selected_recipe, Vector2(104, 40)))
	edit_actions.add_child(_button("★ Favorite", _toggle_current_favorite, Vector2(120, 40)))


func _build_recipe_editor(parent: VBoxContainer) -> void:
	_recipe_editor = VBoxContainer.new()
	_recipe_editor.name = "BrushRecipeEditor"
	parent.add_child(_recipe_editor)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	var caption := Label.new()
	caption.text = "Brush name"
	caption.custom_minimum_size.x = 88
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_color_override("font_color", INK)
	name_row.add_child(caption)
	_recipe_name = LineEdit.new()
	_recipe_name.placeholder_text = "Name your brush"
	_recipe_name.max_length = 40
	_recipe_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recipe_name.custom_minimum_size.y = 40
	_recipe_name.text_changed.connect(_on_recipe_name_changed)
	name_row.add_child(_recipe_name)
	_recipe_editor.add_child(name_row)
	var share_row := HBoxContainer.new()
	share_row.add_theme_constant_override("separation", 8)
	_share_summary = Label.new()
	_share_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_share_summary.add_theme_color_override("font_color", INK)
	share_row.add_child(_share_summary)
	_share_meter = ProgressBar.new()
	_share_meter.custom_minimum_size = Vector2(128, 18)
	_share_meter.min_value = 0
	_share_meter.max_value = 100
	_share_meter.show_percentage = false
	share_row.add_child(_share_meter)
	_recipe_editor.add_child(share_row)
	_ingredients = VBoxContainer.new()
	_ingredients.name = "SelectedBrushIngredients"
	_ingredients.add_theme_constant_override("separation", 3)
	_recipe_editor.add_child(_ingredients)
	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 6)
	var search_label := Label.new()
	search_label.text = "Add plants"
	search_label.custom_minimum_size.x = 88
	search_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	search_label.add_theme_color_override("font_color", INK)
	search_row.add_child(search_label)
	_search = LineEdit.new()
	_search.placeholder_text = "Search flowers, ferns, moss…"
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.y = 40
	_search.text_changed.connect(_on_search_changed)
	search_row.add_child(_search)
	_recipe_editor.add_child(search_row)
	_matches = HFlowContainer.new()
	_matches.name = "FoliageCatalogMatches"
	_matches.add_theme_constant_override("h_separation", 5)
	_matches.add_theme_constant_override("v_separation", 4)
	_recipe_editor.add_child(_matches)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	_save_button = _button("Save", _save_recipe, Vector2(88, 42))
	_save_as_button = _button("Save as New", _save_as_new_recipe, Vector2(128, 42))
	_cancel_edit_button = _button("Cancel edit", _cancel_recipe_edit, Vector2(110, 42))
	actions.add_child(_save_button)
	actions.add_child(_save_as_button)
	actions.add_child(_cancel_edit_button)
	_draft_preview_button = _button("Test draft", _toggle_draft_preview, Vector2(106, 42))
	actions.add_child(_draft_preview_button)
	_recipe_editor.add_child(actions)


func _build_stroke_controls(parent: VBoxContainer) -> void:
	var heading := Label.new()
	heading.text = "BRUSH"
	heading.add_theme_color_override("font_color", INK)
	parent.add_child(heading)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	_brush_size = HSlider.new()
	_brush_size.min_value = 2.0
	_brush_size.max_value = 10.0
	_brush_size.step = 0.5
	_brush_size.value = 6.0
	_brush_size.custom_minimum_size.x = 92
	_brush_size.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_brush_size.value_changed.connect(_on_brush_controls_changed)
	row.add_child(_range_group("◌ Size", _brush_size, _brush_size_value))
	_spacing = HSlider.new()
	_spacing.min_value = 0.35
	_spacing.max_value = 6.0
	_spacing.step = 0.05
	_spacing.value = 1.8
	_spacing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spacing.value_changed.connect(_on_brush_controls_changed)
	row.add_child(_range_group("Spacing", _spacing, _spacing_value))
	_density = HSlider.new()
	_density.min_value = 1
	_density.max_value = 5
	_density.step = 1
	_density.value = 1
	_density.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_density.value_changed.connect(_on_brush_controls_changed)
	row.add_child(_range_group("✿ Groups", _density, _density_value))
	_soft_edge = CheckBox.new()
	_soft_edge.text = "Soft edge"
	_soft_edge.button_pressed = true
	_soft_edge.toggled.connect(func(_enabled: bool) -> void: _on_brush_controls_changed(0.0))
	row.add_child(_soft_edge)
	_confirm_toggle = CheckBox.new()
	_confirm_toggle.text = "Preview first"
	_confirm_toggle.button_pressed = true
	_confirm_toggle.toggled.connect(_on_confirmation_toggled)
	parent.add_child(_confirm_toggle)


func _build_grass_controls(parent: VBoxContainer) -> void:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 12)
	row.add_theme_constant_override("v_separation", 5)
	parent.add_child(row)
	_grass_radius = _grass_number(row, "Radius (m)", 1, 12, 0.5, 6)
	_grass_density = _grass_number(row, "Clumps / m²", 1, 64, 1, 56)
	_grass_radius.value_changed.connect(func(_v: float) -> void: _update_grass_settings())
	_grass_density.value_changed.connect(func(_v: float) -> void: _update_grass_settings())
	_grass_player = CheckBox.new()
	_grass_player.text = "Player"
	_grass_player.button_pressed = true
	_grass_player.custom_minimum_size.y = 44
	_style_grass_check(_grass_player)
	_grass_player.toggled.connect(func(_v: bool) -> void: _update_grass_settings())
	row.add_child(_grass_player)
	_grass_wind = CheckBox.new()
	_grass_wind.text = "Wind"
	_grass_wind.button_pressed = true
	_grass_wind.custom_minimum_size.y = 44
	_style_grass_check(_grass_wind)
	_grass_wind.toggled.connect(func(_v: bool) -> void: _update_grass_settings())
	row.add_child(_grass_wind)
	var actions := HFlowContainer.new()
	parent.add_child(actions)
	_grass_select = _button("Select patch", _on_grass_select_pressed, Vector2(110, 44))
	_grass_select.toggle_mode = true
	actions.add_child(_grass_select)
	_grass_update = _button("Preview changes", _on_grass_update_pressed, Vector2(130, 44))
	actions.add_child(_grass_update)
	_grass_selection_label = Label.new()
	_grass_selection_label.add_theme_color_override("font_color", INK)
	parent.add_child(_grass_selection_label)


func _grass_number(parent: Container, caption: String, low: float, high: float, step: float, initial: float) -> SpinBox:
	var group := VBoxContainer.new()
	parent.add_child(group)
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", INK)
	group.add_child(label)
	var controls := HBoxContainer.new()
	group.add_child(controls)
	var number := SpinBox.new()
	number.min_value = low
	number.max_value = high
	number.step = step
	number.value = initial
	number.custom_minimum_size = Vector2(68, 44)
	var blank := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	blank.fill(Color.TRANSPARENT)
	number.add_theme_icon_override("updown", ImageTexture.create_from_image(blank))
	var field := number.get_line_edit()
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_color_override("font_color", INK)
	field.add_theme_color_override("caret_color", BERRY)
	field.add_theme_stylebox_override("normal", _button_style(Color("#fff8ed"), Color("#c9a47f")))
	field.add_theme_stylebox_override("focus", _button_style(Color("#fff8ed"), BERRY))
	controls.add_child(_button("−", func() -> void: number.value = maxf(low, number.value - step), Vector2(44, 44)))
	controls.add_child(number)
	controls.add_child(_button("+", func() -> void: number.value = minf(high, number.value + step), Vector2(44, 44)))
	return number


func _style_grass_check(check: CheckBox) -> void:
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		check.add_theme_color_override(color_name, INK)


func _set_grass_mode(enabled: bool) -> void:
	if _preview_active or _editing or _grass_mode == enabled:
		_refresh_grass_controls()
		return
	_grass_mode = enabled
	_grass_selecting = false
	_grass_selection.clear()
	_tool.set_grass_mode(enabled, Callable(_world_root, "authoring_snapshot"))
	_tool.set_operation(IntentScript.Operation.PAINT)
	_paint_button.set_pressed_no_signal(true)
	_erase_button.set_pressed_no_signal(false)
	_refresh_grass_controls()
	if enabled:
		_update_grass_settings()
	else:
		_update_tool_settings()
	_set_collapsed(false)
	select_foliage_tool()


func _open_grass() -> void:
	if _read_only or _preview_active or _editing:
		return
	_set_grass_mode(true)
	_set_collapsed(false)
	select_foliage_tool()


func _open_plants() -> void:
	if _preview_active or _editing:
		return
	if _grass_mode:
		_set_grass_mode(false)
		_set_collapsed(false)
	else:
		_toggle_expanded()
		_refresh_grass_controls()


func _refresh_grass_controls() -> void:
	if _plants_body == null or _grass_body == null:
		return
	_plants_body.visible = not _grass_mode
	_grass_body.visible = _grass_mode
	_plants_tab.set_pressed_no_signal(not _grass_mode)
	_grass_tab.set_pressed_no_signal(_grass_mode)
	_grass_select.set_pressed_no_signal(_grass_selecting)
	_grass_update.disabled = _grass_selection.is_empty() or _read_only or _preview_active
	_grass_selection_label.text = "Patch selected. Change settings, then preview." \
		if not _grass_selection.is_empty() else "Select a painted patch to edit its settings."


func _update_grass_settings() -> void:
	if _tool == null or _grass_radius == null or _grass_wind == null:
		return
	_tool.set_grass_settings(int(_grass_density.value), _grass_player.button_pressed, _grass_wind.button_pressed)
	if _grass_mode:
		_tool.set_brush(_grass_radius.value, _spacing.value, int(_density.value), _soft_edge.button_pressed)


func _on_grass_select_pressed() -> void:
	if _read_only or _preview_active:
		return
	_grass_selecting = not _grass_selecting
	_grass_selection.clear()
	_tool.set_grass_selecting(_grass_selecting)
	select_foliage_tool()
	_paint_button.set_pressed_no_signal(false)
	_erase_button.set_pressed_no_signal(false)
	if not _grass_selecting:
		_tool.set_operation(IntentScript.Operation.PAINT)
		_paint_button.set_pressed_no_signal(true)
	_refresh_grass_controls()
	_status.text = "Tap a grass patch." if _grass_selecting else "Choose Paint or Erase."


func _on_grass_selected(patch: Dictionary) -> void:
	_grass_selection = patch.duplicate(true)
	if not patch.is_empty():
		_grass_density.set_value_no_signal(float(patch.get("density", 56)))
		_grass_player.set_pressed_no_signal(bool(patch.get("player", true)))
		_grass_wind.set_pressed_no_signal(bool(patch.get("wind", true)))
		_update_grass_settings()
	_refresh_grass_controls()


func _on_grass_update_pressed() -> void:
	if not _read_only and not _preview_active:
		_tool.preview_grass_update()


func _range_group(caption: String, slider: HSlider, value_label: Label) -> VBoxContainer:
	var group := VBoxContainer.new()
	group.custom_minimum_size.x = 142
	var top := HBoxContainer.new()
	var title := Label.new()
	title.text = caption
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", INK)
	value_label = Label.new()
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_color_override("font_color", INK)
	top.add_child(title)
	top.add_child(value_label)
	group.add_child(top)
	group.add_child(slider)
	if caption.begins_with("◌"):
		_brush_size_value = value_label
	elif caption == "Spacing":
		_spacing_value = value_label
	else:
		_density_value = value_label
	return group


func _build_actions(parent: VBoxContainer) -> void:
	_status = Label.new()
	_status.text = "Paint a Forest Floor scatter across ready ground."
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", INK)
	parent.add_child(_status)


func _refresh_all() -> void:
	_refresh_library()
	_refresh_recipe_view()
	_refresh_editor_visibility()
	_refresh_search_results()
	_update_tool_settings()


func _refresh_library() -> void:
	if not is_instance_valid(_library_row):
		return
	for child: Node in _library_row.get_children():
		child.queue_free()
	var values := _library.recipes()
	var shown := 0
	for recipe_value: Dictionary in values:
		if _favorites_only and not bool(recipe_value.get("favorite", false)):
			continue
		shown += 1
		var card := HBoxContainer.new()
		card.add_theme_constant_override("separation", 3)
		_library_row.add_child(card)
		var thumb := ThumbnailScript.new() as FoliageRecipeThumbnail
		thumb.custom_minimum_size = Vector2(104, 46)
		thumb.set_recipe(recipe_value)
		card.add_child(thumb)
		var button := _button("%s\n%d%%" % [recipe_value.name,
			_recipe_total(recipe_value)], Callable(self, "_select_recipe").bind(str(recipe_value.id)),
			Vector2(112, 48))
		button.tooltip_text = "Select %s" % str(recipe_value.name)
		card.add_child(button)
		var favorite := _button("★" if bool(recipe_value.favorite) else "☆",
			Callable(self, "_toggle_recipe_favorite").bind(str(recipe_value.id)), Vector2(38, 46))
		favorite.tooltip_text = "Remove from favorites" if bool(recipe_value.favorite) \
			else "Add to favorites"
		card.add_child(favorite)
	if shown == 0:
		var empty := Label.new()
		empty.text = "No favorites yet. Tap a star to keep a brush here."
		empty.add_theme_color_override("font_color", INK)
		_library_row.add_child(empty)
	if _favorite_filter_button != null:
		_favorite_filter_button.set_pressed_no_signal(_favorites_only)


func _refresh_recipe_view() -> void:
	if _editing:
		_thumbnail.set_recipe(_draft)
		_recipe_title.text = "%s · edit copy" % str(_draft.get("name", "New brush"))
		_recipe_name.text = str(_draft.get("name", ""))
		_refresh_ingredients()
		_update_share_summary(_draft)
	else:
		_thumbnail.set_recipe(_active_recipe)
		_recipe_title.text = "%s · %d%% planned · %d%% open sites" % [
			str(_active_recipe.get("name", "Forest Floor")), _recipe_total(_active_recipe),
			100 - _recipe_total(_active_recipe)]
		if _recipe_name != null:
			_recipe_name.text = str(_active_recipe.get("name", ""))
			_refresh_ingredients()
			_update_share_summary(_active_recipe)
	if _header_title != null:
		var recipe_name := str(_active_recipe.get("name", "Forest Floor"))
		_header_title.text = "FOLIAGE" if _grass_mode else \
			("FOLIAGE · %s" % recipe_name if not _is_compact_layout() else "FOLIAGE")


func _refresh_editor_visibility() -> void:
	if _recipe_name == null:
		return
	_recipe_editor.visible = _editing
	_recipe_name.editable = _editing and not _read_only
	_search.editable = _editing and not _read_only
	_save_button.visible = _editing
	_save_as_button.visible = _editing
	_cancel_edit_button.visible = _editing
	_save_button.disabled = not _editing or _read_only or _preview_active \
		or not MyBrushesLibrary.validate_recipe_data(_draft)
	_save_as_button.disabled = not _editing or _read_only or _preview_active \
		or not MyBrushesLibrary.validate_recipe_data(_draft)
	_cancel_edit_button.disabled = not _editing
	_draft_preview_button.visible = _editing
	_draft_preview_button.disabled = _read_only or _preview_active \
		or not MyBrushesLibrary.validate_recipe_data(_draft)
	_draft_preview_button.text = "Exit test" if _draft_preview else "Test draft"
	for field: SpinBox in _share_fields:
		field.editable = _editing and not _read_only
	for child: Control in _matches.get_children():
		child.visible = _editing
	for button: Control in _library_row.get_children():
		button.visible = true


func _refresh_ingredients() -> void:
	if not is_instance_valid(_ingredients):
		return
	for child: Node in _ingredients.get_children():
		child.queue_free()
	_share_fields.clear()
	var species: Array = _draft.get("species", [])
	if species.is_empty():
		var empty := Label.new()
		empty.text = "Add a flower, plant or moss to start this mix."
		empty.add_theme_color_override("font_color", INK)
		_ingredients.add_child(empty)
	for index in species.size():
		var ingredient: Dictionary = species[index]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_ingredients.add_child(row)
		var name := Label.new()
		name.text = _display_name(str(ingredient.get("asset_id", "")))
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name.add_theme_color_override("font_color", INK)
		row.add_child(name)
		var share := SpinBox.new()
		share.min_value = 0
		share.max_value = 100
		share.step = 1
		share.value = int(ingredient.get("share", 0))
		share.suffix = "%"
		share.custom_minimum_size = Vector2(100, 40)
		share.value_changed.connect(_on_share_changed.bind(index))
		row.add_child(share)
		_share_fields.append(share)
		row.add_child(_button("×", Callable(self, "_remove_ingredient").bind(index), Vector2(38, 40)))
	_update_share_limits()


func _update_share_limits() -> void:
	if not _editing:
		return
	var species: Array = _draft.get("species", [])
	for index in mini(species.size(), _share_fields.size()):
		var available := 100
		for other in species.size():
			if other != index:
				available -= int(species[other].get("share", 0))
		_share_fields[index].max_value = maxf(0.0, float(available))


func _update_share_summary(recipe_value: Dictionary) -> void:
	if _share_summary == null:
		return
	var total := _recipe_total(recipe_value)
	_share_summary.text = "%d%% chosen · %d%% open" % [total, 100 - total]
	_share_meter.value = total


func _refresh_search_results() -> void:
	if not is_instance_valid(_matches):
		return
	for child: Node in _matches.get_children():
		child.queue_free()
	if not _editing:
		return
	var query := _search.text.strip_edges().to_lower()
	var added: Dictionary = {}
	for entry: Dictionary in _draft.get("species", []):
		added[str(entry.get("asset_id", ""))] = true
	var count := 0
	for item: Dictionary in _catalog_items:
		var asset_id := str(item.get("asset_id", ""))
		var haystack := (str(item.get("name", "")) + " " + asset_id).to_lower()
		if added.has(asset_id) or (not query.is_empty() and not haystack.contains(query)):
			continue
		count += 1
		var button := _button("＋ %s" % str(item.get("name", asset_id)),
			Callable(self, "_add_ingredient").bind(asset_id), Vector2(142, 38))
		button.tooltip_text = "Add %s to this brush" % str(item.get("name", asset_id))
		_matches.add_child(button)
		if count >= 18:
			break
	if count == 0:
		var empty := Label.new()
		empty.text = "No unselected plants match that search."
		empty.add_theme_color_override("font_color", INK)
		_matches.add_child(empty)


func _refresh_access() -> void:
	_read_only = _host == null or _host.is_read_only()
	if _paint_button != null:
		_paint_button.disabled = _read_only or _preview_active or (_editing and not _draft_preview)
		_erase_button.disabled = _read_only or _preview_active or (_editing and not _draft_preview)
		_brush_size.editable = not _read_only and not _preview_active
		_spacing.editable = not _read_only and not _preview_active
		_density.editable = not _read_only and not _preview_active
		_soft_edge.disabled = _read_only or _preview_active
		_confirm_toggle.disabled = _read_only or _preview_active
		_refresh_grass_access()
		_refresh_editor_visibility()


func _refresh_grass_access() -> void:
	if _grass_select == null:
		return
	var locked := _read_only or _preview_active or _editing
	_plants_tab.disabled = locked
	_grass_tab.disabled = locked
	_open_grass_button.disabled = locked
	_grass_select.disabled = locked
	_grass_update.disabled = locked or _grass_selection.is_empty()
	_grass_radius.editable = not locked
	_grass_density.editable = not locked
	_grass_player.disabled = locked
	_grass_wind.disabled = locked


func _update_tool_settings() -> void:
	if _tool == null:
		return
	_brush_size_value.text = "%.1f m" % _brush_size.value
	_spacing_value.text = "%.2f m" % _spacing.value
	_density_value.text = "%d / 5" % int(_density.value)
	_tool.set_brush(_brush_size.value, _spacing.value, int(_density.value),
		_soft_edge.button_pressed)
	_tool.set_confirmation(_confirm_toggle.button_pressed)


func _on_paint_pressed() -> void:
	if _preview_active or (_editing and not _draft_preview):
		return
	_tool.set_operation(IntentScript.Operation.PAINT)
	_stop_grass_selection()
	_paint_button.set_pressed_no_signal(true)
	_erase_button.set_pressed_no_signal(false)


func _on_erase_pressed() -> void:
	if _preview_active or (_editing and not _draft_preview):
		return
	_tool.set_operation(IntentScript.Operation.ERASE)
	_stop_grass_selection()
	_paint_button.set_pressed_no_signal(false)
	_erase_button.set_pressed_no_signal(true)


func _stop_grass_selection() -> void:
	if not _grass_mode:
		return
	_grass_selecting = false
	_grass_selection.clear()
	_tool.set_grass_selecting(false)
	_refresh_grass_controls()


func _on_preview_active_changed(active: bool) -> void:
	_preview_active = active
	_apply_button.visible = active and not _draft_preview
	_cancel_button.visible = active
	_paint_button.disabled = active or _read_only or (_editing and not _draft_preview)
	_erase_button.disabled = active or _read_only or (_editing and not _draft_preview)
	_brush_size.editable = not active and not _read_only
	_spacing.editable = not active and not _read_only
	_density.editable = not active and not _read_only
	_soft_edge.disabled = active or _read_only
	_confirm_toggle.disabled = active or _read_only
	_refresh_grass_access()
	_layout_controls()
	_refresh_editor_visibility()
	if active:
		_status.text = "Draft preview only. Cancel to discard the test stroke." \
			if _draft_preview else "Stroke prepared. Apply to commit or cancel to discard."


func _on_edit_result(result: WorldDesignerEditResult) -> void:
	if result == null:
		_status.text = "The world edit service is unavailable."
	elif not result.succeeded:
		_status.text = result.message if not result.message.is_empty() \
			else "This foliage edit could not be applied."
	elif result.receipt_id >= 0:
		_status.text = "Working copy changed. Use Save to make it durable."
	elif _tool != null and _tool.has_preview():
		_status.text = "Draft preview only. Cancel to discard the test stroke." \
			if _draft_preview else "Preview ready. Apply to commit or cancel to discard."


func _on_tool_status_changed(message: String) -> void:
	if _status != null and not _preview_active:
		_status.text = message


func _on_stroke_ready(site_count: int) -> void:
	if _status == null:
		return
	if _grass_mode:
		_status.text = "Grass preview ready. Apply or cancel."
		return
	_status.text = "Draft preview · about %d plants. Cancel to discard." % site_count \
		if _draft_preview else "Preview ready · about %d plants. Apply to commit." % site_count


func _on_apply_pressed() -> void:
	if not _draft_preview and _tool != null and _tool.has_preview():
		_tool.request_apply()


func _on_cancel_pressed() -> void:
	if _tool != null and _tool.has_preview():
		_tool.request_cancel()
		if _draft_preview:
			_status.text = "Draft stroke discarded. The brush draft is still open."


func _on_brush_controls_changed(_value: float) -> void:
	_update_tool_settings()


func _on_confirmation_toggled(required: bool) -> void:
	if _tool != null:
		_tool.set_confirmation(required)


func _on_search_changed(value: String) -> void:
	_current_filter = value.strip_edges().to_lower()
	_refresh_search_results()


func _on_recipe_name_changed(value: String) -> void:
	if not _editing:
		return
	_draft["name"] = value.strip_edges()
	_thumbnail.set_recipe(_draft)
	_update_share_summary(_draft)
	_refresh_editor_visibility()


func _on_share_changed(value: float, index: int) -> void:
	if not _editing or index < 0 or index >= _draft.get("species", []).size():
		return
	var species: Array = _draft["species"]
	species[index]["share"] = clampi(roundi(value), 0, 100)
	_update_share_limits()
	_update_share_summary(_draft)
	_thumbnail.set_recipe(_draft)
	_refresh_editor_visibility()


func _add_ingredient(asset_id: String) -> void:
	if not _editing or _read_only:
		return
	var species: Array = _draft.get("species", [])
	for entry: Dictionary in species:
		if str(entry.get("asset_id", "")) == asset_id:
			return
	var available := 100 - _recipe_total(_draft)
	species.append({"asset_id": asset_id, "share": mini(10, maxi(0, available))})
	species.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return str(left.asset_id) < str(right.asset_id)
	)
	_draft["species"] = species
	_refresh_recipe_view()
	_refresh_search_results()
	_refresh_editor_visibility()


func _remove_ingredient(index: int) -> void:
	if not _editing or _read_only:
		return
	var species: Array = _draft.get("species", [])
	if index < 0 or index >= species.size():
		return
	species.remove_at(index)
	_draft["species"] = species
	_refresh_recipe_view()
	_refresh_search_results()
	_refresh_editor_visibility()


func _select_recipe(recipe_id: String) -> void:
	if _editing or _preview_active:
		return
	var selected := _library.recipe(recipe_id)
	if selected.is_empty():
		return
	_selected_recipe_id = recipe_id
	_active_recipe = selected
	_tool.set_recipe(_active_recipe)
	_refresh_recipe_view()
	_status.text = "%s selected. Paint across ready ground." % str(_active_recipe.name)


func _toggle_recipe_favorite(recipe_id: String) -> void:
	if _library.toggle_favorite(recipe_id):
		_refresh_library()
		if recipe_id == _selected_recipe_id:
			_active_recipe = _library.recipe(recipe_id)
			_tool.set_recipe(_active_recipe)
			_refresh_recipe_view()


func _toggle_current_favorite() -> void:
	if not _selected_recipe_id.is_empty():
		_toggle_recipe_favorite(_selected_recipe_id)


func _toggle_favorites_only() -> void:
	_favorites_only = not _favorites_only
	_refresh_library()


func _edit_selected_recipe() -> void:
	if _read_only or _editing or _preview_active:
		return
	_begin_edit(_active_recipe, false)


func _begin_new_recipe() -> void:
	if _read_only or _editing or _preview_active:
		return
	_begin_edit({"id": "draft-new", "name": "New brush", "favorite": false,
			"species": []}, true)


func _duplicate_recipe() -> void:
	if _read_only or _editing or _preview_active:
		return
	var copy := _active_recipe.duplicate(true)
	copy["id"] = "draft-copy-%d" % Time.get_ticks_usec()
	copy["name"] = "%s Copy" % str(copy.get("name", "Brush"))
	copy["favorite"] = false
	_begin_edit(copy, true)


func _begin_edit(recipe_value: Dictionary, is_new: bool) -> void:
	_edit_origin_id = _selected_recipe_id
	_draft = recipe_value.duplicate(true)
	_editing = true
	_draft_preview = false
	_draft_is_new = is_new
	_tool.set_input_enabled(false)
	_refresh_recipe_view()
	_refresh_editor_visibility()
	_refresh_search_results()
	_refresh_access()
	_set_collapsed(false)
	_status.text = "Draft changes are private until you save this brush."


func _toggle_draft_preview() -> void:
	if not _editing or _read_only:
		return
	if _draft_preview:
		if _tool != null and _tool.has_preview():
			_tool.request_cancel(&"draft_preview_stopped")
		_draft_preview = false
		_tool.set_recipe(_active_recipe)
		_tool.set_input_enabled(false)
		_tool.set_apply_allowed(true)
		_tool.set_confirmation(_confirmation_before_draft_preview)
		_confirm_toggle.set_pressed_no_signal(_confirmation_before_draft_preview)
		_refresh_access()
		_status.text = "Draft preview stopped. Your recipe draft is still open."
		return
	if not MyBrushesLibrary.validate_recipe_data(_draft):
		_status.text = "Add a plant and valid shares before testing this draft."
		return
	_confirmation_before_draft_preview = _confirm_toggle.button_pressed
	_draft_preview = true
	_tool.set_recipe(_draft)
	_tool.set_input_enabled(true)
	_tool.set_apply_allowed(false)
	_tool.set_confirmation(true)
	_confirm_toggle.set_pressed_no_signal(true)
	_tool.set_operation(IntentScript.Operation.PAINT)
	if not select_foliage_tool():
		_draft_preview = false
		_tool.set_recipe(_active_recipe)
		_tool.set_input_enabled(false)
		_tool.set_apply_allowed(true)
		_tool.set_confirmation(_confirmation_before_draft_preview)
		_confirm_toggle.set_pressed_no_signal(_confirmation_before_draft_preview)
		_refresh_access()
		_status.text = "The draft preview could not start."
		return
	_status.text = "Test strokes appear as a cancel-only preview."


func _save_recipe() -> void:
	if not _editing or _read_only or _preview_active:
		return
	var saved: Dictionary
	if _draft_is_new:
		saved = _library.save_as_new(_draft)
	else:
		if not _library.save_recipe(_draft):
			_status.text = "Brush name, ingredients or shares need attention."
			return
		saved = _library.recipe(str(_draft.get("id", "")))
	_finish_recipe_edit(saved)


func _save_as_new_recipe() -> void:
	if not _editing or _read_only or _preview_active:
		return
	var saved := _library.save_as_new(_draft)
	if saved.is_empty():
		_status.text = "This brush could not be saved as a new recipe."
		return
	_finish_recipe_edit(saved)


func _finish_recipe_edit(saved: Dictionary) -> void:
	if saved.is_empty():
		_status.text = "Brush name, ingredients or shares need attention."
		return
	_active_recipe = saved.duplicate(true)
	_selected_recipe_id = str(saved.get("id", ""))
	_tool.set_recipe(_active_recipe)
	_editing = false
	_draft_preview = false
	_tool.set_input_enabled(true)
	_tool.set_apply_allowed(true)
	_draft_is_new = false
	_draft.clear()
	_refresh_all()
	_status.text = "Brush saved to My Brushes."


func _cancel_recipe_edit() -> void:
	if not _editing:
		return
	if _draft_preview:
		if _tool != null and _tool.has_preview():
			_tool.request_cancel(&"draft_recipe_discarded")
		_draft_preview = false
		_tool.set_confirmation(_confirmation_before_draft_preview)
		_confirm_toggle.set_pressed_no_signal(_confirmation_before_draft_preview)
	_editing = false
	_draft_is_new = false
	_draft.clear()
	_selected_recipe_id = _edit_origin_id
	_active_recipe = _library.recipe(_selected_recipe_id)
	if _active_recipe.is_empty():
		_active_recipe = _library.default_recipe()
		_selected_recipe_id = str(_active_recipe.get("id", MyBrushesLibrary.DEFAULT_ID))
	_tool.set_recipe(_active_recipe)
	_tool.set_input_enabled(true)
	_tool.set_apply_allowed(true)
	_refresh_all()
	_status.text = "Brush draft discarded."


func _toggle_expanded() -> void:
	_set_collapsed(not _collapsed)


func _set_collapsed(value: bool) -> void:
	_collapsed = value
	if _body != null:
		_body.visible = not value
	if _collapse_button != null:
		_collapse_button.text = "⌄" if value else "⌃"
		_collapse_button.tooltip_text = "Expand My Brushes" if value else "Collapse My Brushes"
	_layout_controls()


func _layout_controls() -> void:
	if not is_instance_valid(_tray) or not is_inside_tree() or get_viewport() == null:
		return
	var safe: Rect2 = SafeAreaScript.view_bounds(get_viewport())
	var width := minf(1060.0, maxf(264.0, safe.size.x - 16.0))
	var height_fraction := 0.68 if _grass_mode and safe.size.y < 520 else EXPANDED_HEIGHT_FRACTION
	var max_height := maxf(104.0, (safe.size.y - FOOTER_RESERVE_M) * height_fraction)
	var collapsed_height := 58.0
	var desired_height := collapsed_height if _collapsed else max_height
	var height := minf(desired_height, max_height)
	var bottom := safe.end.y - FOOTER_RESERVE_M
	_tray.position = Vector2(safe.position.x + (safe.size.x - width) * 0.5, bottom - height)
	_tray.size = Vector2(width, height)
	if _body != null:
		_body.custom_minimum_size.y = 0.0
	if _is_compact_layout() and _header_title != null:
		_header_title.visible = false
		_header_title.text = "BRUSH"
		_browse_button.text = "Plants" if _grass_mode else "Mix"
		_browse_button.custom_minimum_size.x = 48
	else:
		if _header_title != null:
			_header_title.visible = true
		_browse_button.text = "My Brushes"
		_browse_button.custom_minimum_size.x = 102
		if _grass_mode:
			_header_title.text = "FOLIAGE"
		elif not _editing and _active_recipe.size() > 0:
			_header_title.text = "FOLIAGE · %s" % str(_active_recipe.get("name", "Brush"))
	if _open_grass_button != null:
		_open_grass_button.visible = not _preview_active
	if _browse_button != null:
		_browse_button.visible = not _preview_active
	if _header_title != null and _preview_active and _is_compact_layout():
		_header_title.visible = false


func _is_compact_layout() -> bool:
	var viewport := get_viewport()
	if viewport == null and is_instance_valid(_editor):
		viewport = _editor.get_viewport()
	return viewport != null and viewport.get_visible_rect().size.x < 520.0


func _recipe_total(recipe_value: Dictionary) -> int:
	var total := 0
	for entry_value: Variant in recipe_value.get("species", []):
		if entry_value is Dictionary:
			total += maxi(0, int(entry_value.get("share", 0)))
	return total


func _foliage_items(items: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in items:
		var asset_id := str(item.get("asset_id", ""))
		if CatalogScript.is_foliage_brush_asset(asset_id):
			result.append(item.duplicate(true))
	result.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return str(left.get("name", "")) < str(right.get("name", ""))
	)
	return result


func _display_name(asset_id: String) -> String:
	for item: Dictionary in _catalog_items:
		if str(item.get("asset_id", "")) == asset_id:
			return str(item.get("name", asset_id))
	return asset_id


func _button(label: String, callback: Callable, minimum: Vector2) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = minimum
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", BERRY)
	button.add_theme_color_override("font_pressed_color", BERRY)
	button.add_theme_color_override("font_disabled_color", Color("#766557"))
	button.add_theme_stylebox_override("normal", _button_style(Color("#fff8ed"), Color("#c9a47f")))
	button.add_theme_stylebox_override("hover", _button_style(Color("#fff1d3"), GOLD))
	button.add_theme_stylebox_override("pressed", _button_style(Color("#f4d9ac"), BERRY))
	button.add_theme_stylebox_override("disabled", _button_style(Color("#e5d5c3"), Color("#c9ad91")))
	button.add_theme_stylebox_override("focus", _button_style(Color("#fff8ed"), BERRY))
	button.pressed.connect(callback)
	return button


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(11)
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style


func _panel_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := _button_style(background, border)
	style.set_corner_radius_all(16)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style
