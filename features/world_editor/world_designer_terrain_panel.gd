class_name WorldDesignerTerrainPanel
extends Control
## Compact Chibi controls for terrain strokes in Designer Mode.

signal tool_selected(feature_kind: StringName)

const CREAM := Color("#f7e8d5")
const BERRY := Color("#a33647")
const INK := Color("#3b342f")
const GOLD := Color("#e2b85f")
const SWITCHER_TOP_OFFSET_M := 76.0
const SWITCHER_HEIGHT_M := 54.0
const TOP_CONTROLS_RESERVE_M := 140.0
const FOOTER_CONTROLS_RESERVE_M := 96.0
const EXPANDED_TRAY_HEIGHT_M := 250.0
const PALETTE_NAMES: Array[String] = [
	"Meadow Grass", "Warm Path", "Creek Earth", "Mossy Stone", "Interactive Meadow",
]
const PALETTE_SWATCHES: Array[Color] = [
	Color("#799454"), Color("#bd8f5c"), Color("#75624d"),
	Color("#87917d"), Color("#9ab45f"),
]
const Brush := preload("res://addons/sh_terrain/brush.gd")
const OPERATIONS: Array[StringName] = [
	Brush.RAISE,
	Brush.LOWER,
	Brush.SMOOTH,
	Brush.FLATTEN,
	Brush.RESTORE_HEIGHT,
	Brush.PAINT,
	Brush.RESTORE_MATERIAL,
]
const OPERATION_LABELS: Array[String] = [
	"Raise", "Lower", "Smooth", "Flatten", "Restore Height", "Paint Ground", "Restore Paint",
]

const SafeAreaScript := preload("res://ui/layout/safe_area.gd")
const TerrainToolScript := preload("res://features/world_editor/world_designer_terrain_tool.gd")

var _host: WorldDesignerHost
var _world_root: AuthoredWorldRoot
var _editor: ShWorldEditorSession
var _tool: Variant
var _placement_selector: Callable
var _active_feature: StringName = &"placement"
var _tray: PanelContainer
var _switcher: PanelContainer
var _place_tool_button: Button
var _terrain_tool_button: Button
var _body: ScrollContainer
var _body_content: VBoxContainer
var _collapse_button: Button
var _operation_picker: OptionButton
var _radius_spin: SpinBox
var _strength_spin: SpinBox
var _soft_edge_toggle: CheckBox
var _confirmation_toggle: CheckBox
var _palette_row: HBoxContainer
var _palette_scroll: ScrollContainer
var _sample_row: HBoxContainer
var _sample_button: Button
var _sample_value: Label
var _status: Label
var _apply_button: Button
var _cancel_button: Button
var _size_small_button: Button
var _size_large_button: Button
var _palette_buttons: Array[Button] = []
var _selected_texture_id := 0
var _read_only := false
var _collapsed := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()


func bind(host: WorldDesignerHost, world_root: AuthoredWorldRoot,
		editor: ShWorldEditorSession,
		placement_selector: Callable = Callable()) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(world_root) \
			or not is_instance_valid(editor):
		return false
	_host = host
	_world_root = world_root
	_editor = editor
	_placement_selector = placement_selector
	_read_only = host.is_read_only()
	_tool = TerrainToolScript.new()
	_tool.operation_requested.connect(_on_tool_operation_requested)
	_tool.preview_active_changed.connect(_on_preview_active_changed)
	_tool.status_changed.connect(_on_tool_status_changed)
	_tool.flatten_height_sampled.connect(_on_flatten_height_sampled)
	if not host.edit_result.is_connected(_on_edit_result):
		host.edit_result.connect(_on_edit_result)
	_build_ui()
	_update_operation_view()
	_refresh_access()
	return true


func attach_to_editor() -> bool:
	if not is_instance_valid(_editor) or not is_instance_valid(_tray) \
			or not is_instance_valid(_switcher) or get_parent() != null:
		return false
	var canvas := _editor.get_node_or_null("CanvasLayer") as CanvasLayer
	if canvas == null:
		return false
	canvas.add_child(self)
	if not _editor.register_interactive_control(_tray) \
			or not _editor.register_interactive_control(_switcher):
		_editor.unregister_interactive_control(_tray)
		_editor.unregister_interactive_control(_switcher)
		canvas.remove_child(self)
		return false
	_layout_controls()
	return true


func detach_from_editor() -> void:
	if is_instance_valid(_tool) and _tool.is_active():
		_tool.cancel(&"designer_closed")
	if is_instance_valid(_editor):
		_editor.unregister_interactive_control(_tray)
		_editor.unregister_interactive_control(_switcher)
		if _tool != null and _tool.is_active() and _editor.has_method("set_active_tool"):
			_editor.set_active_tool(null)
	if is_instance_valid(_host) and _host.edit_result.is_connected(_on_edit_result):
		_host.edit_result.disconnect(_on_edit_result)
	if get_parent() != null:
		get_parent().remove_child(self)
	queue_free()


func select_terrain_tool() -> bool:
	if _read_only or not is_instance_valid(_editor) or not _editor.is_open:
		return false
	if not _editor.set_active_tool(_tool):
		return false
	set_active_feature(&"terrain")
	tool_selected.emit(&"terrain")
	return true


func set_active_feature(feature_kind: StringName) -> void:
	if feature_kind not in [&"placement", &"terrain"]:
		return
	_active_feature = feature_kind
	if _tray != null:
		_tray.visible = feature_kind == &"terrain"
	if _place_tool_button != null:
		_place_tool_button.set_pressed_no_signal(feature_kind == &"placement")
	if _terrain_tool_button != null:
		_terrain_tool_button.set_pressed_no_signal(feature_kind == &"terrain")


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
	_tray.name = "TerrainToolTray"
	_tray.mouse_filter = Control.MOUSE_FILTER_STOP
	_tray.add_theme_stylebox_override("panel", _panel_style(CREAM, Color("#9b7450")))
	add_child(_tray)
	_build_switcher()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	_tray.add_child(column)
	_build_header(column)
	_body = ScrollContainer.new()
	_body.name = "TerrainToolSettingsScroll"
	_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_content = VBoxContainer.new()
	_body_content.add_theme_constant_override("separation", 6)
	_body.add_child(_body_content)
	column.add_child(_body)
	_build_settings(_body_content)
	_build_palette(_body_content)
	_build_sample_controls(_body_content)
	_build_actions(_body_content)
	_set_collapsed(_collapsed)
	set_active_feature(_active_feature)


func _build_switcher() -> void:
	_switcher = PanelContainer.new()
	_switcher.name = "TerrainToolSwitcher"
	_switcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_switcher.add_theme_stylebox_override("panel", _panel_style(CREAM, Color("#9b7450")))
	add_child(_switcher)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_switcher.add_child(row)
	_place_tool_button = _button("Place", _on_place_tool_pressed, Vector2(88, 42))
	_place_tool_button.toggle_mode = true
	_place_tool_button.tooltip_text = "Switch to placement tools"
	row.add_child(_place_tool_button)
	_terrain_tool_button = _button("Terrain", _on_terrain_tool_pressed, Vector2(88, 42))
	_terrain_tool_button.toggle_mode = true
	_terrain_tool_button.tooltip_text = "Switch to sculpt and paint tools"
	row.add_child(_terrain_tool_button)


func _build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	parent.add_child(header)
	var title := Label.new()
	title.text = "TERRAIN"
	title.custom_minimum_size.x = 82.0
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", INK)
	title.add_theme_font_size_override("font_size", 18)
	header.add_child(title)
	_operation_picker = OptionButton.new()
	_operation_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_operation_picker.custom_minimum_size.y = 42.0
	for index in OPERATIONS.size():
		_operation_picker.add_item(OPERATION_LABELS[index], index)
		_operation_picker.set_item_metadata(index, OPERATIONS[index])
	_operation_picker.item_selected.connect(_on_operation_selected)
	header.add_child(_operation_picker)
	_collapse_button = _button("⌃", func() -> void: _set_collapsed(not _collapsed), Vector2(42, 42))
	_collapse_button.tooltip_text = "Collapse terrain controls"
	header.add_child(_collapse_button)


func _build_settings(parent: VBoxContainer) -> void:
	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 6)
	parent.add_child(size_row)
	var size_label := Label.new()
	size_label.text = "Size"
	size_label.custom_minimum_size.x = 34.0
	size_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	size_label.add_theme_color_override("font_color", INK)
	size_row.add_child(size_label)
	_size_small_button = _button("Small", func() -> void: _set_radius(1.0), Vector2(54, 42))
	_size_small_button.tooltip_text = "Small brush: 1 m"
	size_row.add_child(_size_small_button)
	_radius_spin = SpinBox.new()
	_radius_spin.min_value = 1.0
	_radius_spin.max_value = Brush.MAX_RADIUS_M
	_radius_spin.step = 1.0
	_radius_spin.value = 6.0
	_radius_spin.suffix = " m"
	_radius_spin.custom_minimum_size = Vector2(80, 42)
	_radius_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_radius_spin.value_changed.connect(_on_brush_changed)
	size_row.add_child(_radius_spin)
	_size_large_button = _button("Large", func() -> void: _set_radius(Brush.MAX_RADIUS_M), Vector2(54, 42))
	_size_large_button.tooltip_text = "Large brush: %d m" % int(Brush.MAX_RADIUS_M)
	size_row.add_child(_size_large_button)
	var settings := GridContainer.new()
	settings.columns = 2
	settings.add_theme_constant_override("h_separation", 10)
	settings.add_theme_constant_override("v_separation", 4)
	parent.add_child(settings)
	_strength_spin = SpinBox.new()
	_strength_spin.min_value = 0.05
	_strength_spin.max_value = 1.0
	_strength_spin.step = 0.05
	_strength_spin.value = 0.5
	_strength_spin.suffix = "×"
	_strength_spin.custom_minimum_size = Vector2(100, 42)
	_strength_spin.value_changed.connect(_on_brush_changed)
	settings.add_child(_field_column("Strength", _strength_spin))
	var falloff_column := VBoxContainer.new()
	falloff_column.add_theme_constant_override("separation", 2)
	var falloff_label := Label.new()
	falloff_label.text = "Falloff"
	falloff_label.add_theme_color_override("font_color", INK)
	falloff_column.add_child(falloff_label)
	_soft_edge_toggle = CheckBox.new()
	_soft_edge_toggle.text = "Soft edge"
	_soft_edge_toggle.button_pressed = true
	_soft_edge_toggle.custom_minimum_size.y = 42.0
	_soft_edge_toggle.toggled.connect(func(_pressed: bool) -> void: _on_brush_changed(0.0))
	falloff_column.add_child(_soft_edge_toggle)
	settings.add_child(falloff_column)
	_confirmation_toggle = CheckBox.new()
	_confirmation_toggle.text = "Preview first"
	_confirmation_toggle.tooltip_text = "Require Apply after preparing each stroke"
	_confirmation_toggle.toggled.connect(_on_confirmation_toggled)
	settings.add_child(_confirmation_toggle)


func _build_palette(parent: VBoxContainer) -> void:
	_palette_row = HBoxContainer.new()
	_palette_row.add_theme_constant_override("separation", 6)
	_palette_scroll = ScrollContainer.new()
	_palette_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_palette_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_palette_scroll.custom_minimum_size.y = 48.0
	_palette_scroll.add_child(_palette_row)
	parent.add_child(_palette_scroll)
	for index in PALETTE_NAMES.size():
		var button := Button.new()
		button.text = PALETTE_NAMES[index]
		button.tooltip_text = "Ground texture slot %d" % index
		button.custom_minimum_size = Vector2(146, 44)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_color_override("font_color", INK)
		button.add_theme_stylebox_override("normal", _swatch_style(PALETTE_SWATCHES[index], Color("#c9a47f")))
		button.add_theme_stylebox_override("hover", _swatch_style(PALETTE_SWATCHES[index].lightened(0.14), GOLD))
		button.add_theme_stylebox_override("pressed", _swatch_style(PALETTE_SWATCHES[index].darkened(0.12), BERRY))
		button.pressed.connect(_on_palette_selected.bind(index))
		_palette_row.add_child(button)
		_palette_buttons.append(button)


func _build_sample_controls(parent: VBoxContainer) -> void:
	_sample_row = HBoxContainer.new()
	_sample_row.add_theme_constant_override("separation", 8)
	_sample_button = _button("Sample height", _on_sample_height_pressed, Vector2(150, 42))
	_sample_row.add_child(_sample_button)
	_sample_value = Label.new()
	_sample_value.text = "No flatten height selected"
	_sample_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sample_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sample_value.add_theme_color_override("font_color", INK)
	_sample_row.add_child(_sample_value)
	parent.add_child(_sample_row)


func _build_actions(parent: VBoxContainer) -> void:
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_status = Label.new()
	_status.text = "Drag across land; release to apply one undoable stroke."
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", INK)
	actions.add_child(_status)
	_cancel_button = _button("Cancel", _on_cancel_pressed, Vector2(100, 42))
	_apply_button = _button("Apply", _on_apply_pressed, Vector2(110, 42))
	_cancel_button.visible = false
	_apply_button.visible = false
	actions.add_child(_cancel_button)
	actions.add_child(_apply_button)
	parent.add_child(actions)


func _field_column(caption: String, control: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", INK)
	column.add_child(label)
	column.add_child(control)
	return column


func _on_operation_selected(index: int) -> void:
	if index < 0 or index >= OPERATIONS.size():
		return
	_tool.set_operation(OPERATIONS[index])
	_sample_value.text = "No flatten height selected"
	_update_operation_view()


func _on_place_tool_pressed() -> void:
	if _active_feature == &"placement":
		set_active_feature(&"placement")
		return
	if not _placement_selector.is_valid():
		set_active_feature(_active_feature)
		return
	var selected: Variant = _placement_selector.call()
	if selected is bool and selected:
		set_active_feature(&"placement")
	else:
		set_active_feature(_active_feature)


func _on_terrain_tool_pressed() -> void:
	if _active_feature == &"terrain":
		set_active_feature(&"terrain")
		return
	if not select_terrain_tool():
		set_active_feature(_active_feature)


func _on_brush_changed(_value: float) -> void:
	if _tool == null:
		return
	_tool.set_brush(_radius_spin.value, _strength_spin.value, _soft_edge_toggle.button_pressed)


func _set_radius(value: float) -> void:
	_radius_spin.value = value
	_on_brush_changed(value)


func _on_confirmation_toggled(required: bool) -> void:
	if _tool != null:
		_tool.set_confirmation(required)


func _on_palette_selected(index: int) -> void:
	_selected_texture_id = index
	_tool.set_texture(index)
	_update_palette_selection()


func _on_sample_height_pressed() -> void:
	if _tool != null and not _read_only:
		_tool.sample_flatten_height()


func _on_flatten_height_sampled(height_m: float) -> void:
	_sample_value.text = "Flatten to %.2f m" % height_m


func _on_apply_pressed() -> void:
	if _tool != null and _tool.has_preview():
		_status.text = "Applying terrain edit…"
		_tool.request_apply()


func _on_cancel_pressed() -> void:
	if _tool != null and _tool.has_preview():
		_tool.request_cancel()


func _on_tool_operation_requested(operation: ShWorldEditorOperation) -> void:
	if _host != null:
		_host.submit_tool_operation(operation)


func _on_preview_active_changed(active: bool) -> void:
	_apply_button.visible = active and _tool.confirm_strokes
	_cancel_button.visible = active and _tool.confirm_strokes
	_operation_picker.disabled = active or _read_only
	_radius_spin.editable = not active and not _read_only
	_strength_spin.editable = not active and not _read_only
	_soft_edge_toggle.disabled = active or _read_only
	_confirmation_toggle.disabled = active or _read_only
	_size_small_button.disabled = active or _read_only
	_size_large_button.disabled = active or _read_only
	_sample_button.disabled = active or _read_only
	for button in _palette_buttons:
		button.disabled = active or _read_only
	if active:
		_status.text = "Stroke prepared. Apply to commit or cancel to discard." \
			if _tool.confirm_strokes else "Applying this terrain stroke…"


func _on_tool_status_changed(message: String) -> void:
	_status.text = message


func _on_edit_result(result: WorldDesignerEditResult) -> void:
	if result != null:
		_status.text = result.message


func _update_operation_view() -> void:
	if _tool == null:
		return
	_palette_scroll.visible = _tool.operation == Brush.PAINT
	_sample_row.visible = _tool.operation == Brush.FLATTEN
	_update_palette_selection()


func _update_palette_selection() -> void:
	for index in _palette_buttons.size():
		_palette_buttons[index].button_pressed = index == _selected_texture_id


func _refresh_access() -> void:
	_read_only = _host.is_read_only()
	_place_tool_button.disabled = _read_only
	_terrain_tool_button.disabled = _read_only
	_operation_picker.disabled = _read_only
	_radius_spin.editable = not _read_only
	_strength_spin.editable = not _read_only
	_soft_edge_toggle.disabled = _read_only
	_confirmation_toggle.disabled = _read_only
	_size_small_button.disabled = _read_only
	_size_large_button.disabled = _read_only
	_sample_button.disabled = _read_only
	for button in _palette_buttons:
		button.disabled = _read_only


func _layout_controls() -> void:
	if not is_instance_valid(_tray) or get_viewport() == null:
		return
	var safe: Rect2 = SafeAreaScript.view_bounds(get_viewport())
	var tray_rect := tray_rect_for_bounds(safe, _collapsed)
	var compact := safe.size.x < 460.0
	if _collapse_button != null:
		_collapse_button.custom_minimum_size.x = 36.0 if compact else 42.0
	if _operation_picker != null:
		_operation_picker.custom_minimum_size.x = 92.0 if compact else 120.0
	_tray.position = tray_rect.position
	_tray.size = tray_rect.size
	if _switcher != null:
		var switcher_rect := switcher_rect_for_bounds(safe)
		_switcher.position = switcher_rect.position
		_switcher.size = switcher_rect.size


static func tray_rect_for_bounds(safe: Rect2, collapsed: bool) -> Rect2:
	var width := minf(980.0, maxf(260.0, safe.size.x - 16.0))
	var desired_height := 78.0 if collapsed else EXPANDED_TRAY_HEIGHT_M
	var available_height := safe.size.y - TOP_CONTROLS_RESERVE_M - FOOTER_CONTROLS_RESERVE_M
	var height := minf(desired_height, maxf(78.0, available_height))
	var bottom := safe.end.y - FOOTER_CONTROLS_RESERVE_M
	var y := maxf(safe.position.y + TOP_CONTROLS_RESERVE_M, bottom - height)
	return Rect2(Vector2(safe.position.x + (safe.size.x - width) * 0.5, y),
		Vector2(width, height))


static func switcher_rect_for_bounds(safe: Rect2) -> Rect2:
	return Rect2(Vector2(safe.position.x + 12.0, safe.position.y + SWITCHER_TOP_OFFSET_M),
		Vector2(196.0, SWITCHER_HEIGHT_M))


func _set_collapsed(value: bool) -> void:
	_collapsed = value
	if is_instance_valid(_body):
		_body.visible = not value
	if is_instance_valid(_collapse_button):
		_collapse_button.text = "⌄" if value else "⌃"
		_collapse_button.tooltip_text = "Expand terrain controls" if value \
			else "Collapse terrain controls"
	_layout_controls()


func _button(label: String, callback: Callable, target: Vector2) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = target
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
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style


func _swatch_style(background: Color, border: Color) -> StyleBoxFlat:
	return _panel_style(background, border)
