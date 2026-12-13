class_name WorldDesignerToolSelector
extends Control
## A small, reusable feature picker for the in-game world designer.
## It reports a requested feature; the binder owns tool activation and access.

signal feature_selected(feature_kind: StringName)

const SafeAreaScript := preload("res://ui/layout/safe_area.gd")
const CREAM := Color("#f7e8d5")
const BERRY := Color("#a33647")
const INK := Color("#3b342f")
const GOLD := Color("#e2b85f")
const BUTTON_HEIGHT_M := 46.0
const BUTTON_WIDTH_M := 78.0
const SWITCHER_TOP_OFFSET_M := 76.0
const MAX_FEATURES := 4

var _editor: ShWorldEditorSession
var _panel: PanelContainer
var _row: HBoxContainer
var _buttons: Dictionary = {}
var _selected_feature: StringName = &""


func register_feature(feature_kind: StringName, label: String) -> bool:
	if feature_kind.is_empty() or label.strip_edges().is_empty() \
			or _buttons.has(feature_kind) or _buttons.size() >= MAX_FEATURES:
		return false
	_build_ui()
	var button := Button.new()
	button.name = "Feature_%s" % String(feature_kind)
	button.text = label.strip_edges()
	button.tooltip_text = "Switch to %s tools" % label.strip_edges()
	button.custom_minimum_size = Vector2(BUTTON_WIDTH_M, BUTTON_HEIGHT_M)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", BERRY)
	button.add_theme_color_override("font_pressed_color", BERRY)
	button.add_theme_stylebox_override("normal", _button_style(Color("#fff8ed"), Color("#c9a47f")))
	button.add_theme_stylebox_override("hover", _button_style(Color("#fff1d3"), GOLD))
	button.add_theme_stylebox_override("pressed", _button_style(Color("#f4d9ac"), BERRY))
	button.add_theme_stylebox_override("focus", _button_style(Color("#fff8ed"), BERRY))
	button.pressed.connect(_on_feature_pressed.bind(feature_kind))
	_row.add_child(button)
	_buttons[feature_kind] = button
	if _selected_feature.is_empty():
		_selected_feature = feature_kind
	_refresh_button_states()
	_layout_controls()
	return true


func set_active_feature(feature_kind: StringName) -> void:
	if not _buttons.has(feature_kind):
		return
	_selected_feature = feature_kind
	_refresh_button_states()


func active_feature() -> StringName:
	return _selected_feature


func button_for_feature(feature_kind: StringName) -> Button:
	return _buttons.get(feature_kind) as Button


func control_for_input() -> Control:
	return _panel


func attach_to_editor(editor: ShWorldEditorSession) -> bool:
	if not is_instance_valid(editor) or get_parent() != null or _buttons.is_empty():
		return false
	_editor = editor
	_build_ui()
	var canvas := editor.get_node_or_null("CanvasLayer") as CanvasLayer
	if canvas == null:
		return false
	canvas.add_child(self)
	if not editor.register_interactive_control(_panel):
		canvas.remove_child(self)
		return false
	_layout_controls()
	return true


func detach_from_editor() -> void:
	if is_instance_valid(_editor):
		_editor.unregister_interactive_control(_panel)
	if get_parent() != null:
		get_parent().remove_child(self)
	queue_free()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout_controls)
	SafeAreaScript.watch(self, _layout_controls)
	_layout_controls()


func _build_ui() -> void:
	if _panel != null:
		return
	_panel = PanelContainer.new()
	_panel.name = "DesignerToolSelector"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _panel_style(CREAM, Color("#9b7450")))
	add_child(_panel)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 5)
	_panel.add_child(_row)


func _on_feature_pressed(feature_kind: StringName) -> void:
	if _buttons.has(feature_kind):
		feature_selected.emit(feature_kind)


func _refresh_button_states() -> void:
	for feature_kind: Variant in _buttons:
		var button := _buttons[feature_kind] as Button
		button.set_pressed_no_signal(feature_kind == _selected_feature)


func _layout_controls() -> void:
	if not is_instance_valid(_panel) or get_viewport() == null:
		return
	var safe: Rect2 = SafeAreaScript.view_bounds(get_viewport())
	var count := maxi(1, _buttons.size())
	var max_width := maxf(180.0, safe.size.x - 24.0)
	var button_width := minf(BUTTON_WIDTH_M, (max_width - 28.0) / float(count))
	for button_value: Variant in _buttons.values():
		var button := button_value as Button
		button.custom_minimum_size.x = button_width
	var width := minf(max_width, float(count) * button_width + 28.0)
	var height := BUTTON_HEIGHT_M + 14.0
	_panel.position = Vector2(safe.position.x + (safe.size.x - width) * 0.5,
		safe.position.y + SWITCHER_TOP_OFFSET_M)
	_panel.size = Vector2(width, height)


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


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := _panel_style(background, border)
	style.set_corner_radius_all(10)
	return style
