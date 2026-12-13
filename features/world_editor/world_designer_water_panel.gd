class_name WorldDesignerWaterPanel
extends Control
## Compact basin controls mounted in the shared designer tray area.

signal tool_selected(feature_kind: StringName)

const CREAM := Color("#f7e8d5")
const BERRY := Color("#a33647")
const INK := Color("#3b342f")
const FOOTER_RESERVE_M := 96.0
const TOP_RESERVE_M := 140.0
const EXPANDED_HEIGHT_M := 152.0
const OPERATION_LABELS: Array[String] = ["Fill", "Raise", "Lower", "Drain"]
const WaterModel := preload("res://addons/sh_water/water_model.gd")
const OPERATION_KINDS: Array[StringName] = [
	WaterModel.FILL, WaterModel.RAISE, WaterModel.LOWER, WaterModel.DRAIN,
]
const WaterToolScript := preload("res://features/world_editor/world_designer_water_tool.gd")
const SafeAreaScript := preload("res://ui/layout/safe_area.gd")

var _host: WorldDesignerHost
var _world_root: AuthoredWorldRoot
var _editor: ShWorldEditorSession
var _tool: WorldDesignerWaterTool
var _runtime: AuthoredTerrainWaterRuntime
var _tray: PanelContainer
var _header: HBoxContainer
var _operation_picker: OptionButton
var _level_step: SpinBox
var _status: Label
var _collapse_button: Button
var _collapsed := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
var _read_only := false
var _active_feature: StringName = &"placement"


func bind(host: WorldDesignerHost, world_root: AuthoredWorldRoot,
		editor: ShWorldEditorSession,
		runtime: AuthoredTerrainWaterRuntime) -> bool:
	if not is_instance_valid(host) or not is_instance_valid(world_root) \
			or not is_instance_valid(editor) or not is_instance_valid(runtime):
		return false
	_host = host
	_world_root = world_root
	_editor = editor
	_runtime = runtime
	_read_only = host.is_read_only()
	_tool = WaterToolScript.new() as WorldDesignerWaterTool
	if _tool == null:
		return false
	_tool.set_runtime(runtime)
	_tool.status_changed.connect(_on_tool_status_changed)
	_tool.preview_active_changed.connect(_on_preview_active_changed)
	if not host.edit_result.is_connected(_on_edit_result):
		host.edit_result.connect(_on_edit_result)
	_build_ui()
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
		canvas.remove_child(self)
		return false
	_layout_controls()
	return true


func select_water_tool() -> bool:
	if _read_only or not is_instance_valid(_editor) or not _editor.is_open \
			or _tool == null:
		return false
	if not _editor.set_active_tool(_tool):
		return false
	set_active_feature(&"water")
	tool_selected.emit(&"water")
	return true


func set_active_feature(feature_kind: StringName) -> void:
	_active_feature = feature_kind
	if is_instance_valid(_tray):
		_tray.visible = feature_kind == &"water"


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


func _build_ui() -> void:
	if _tray != null:
		return
	_tray = PanelContainer.new()
	_tray.name = "WaterToolTray"
	_tray.mouse_filter = Control.MOUSE_FILTER_STOP
	_tray.add_theme_stylebox_override("panel", _panel_style())
	add_child(_tray)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_tray.add_child(column)
	_header = HBoxContainer.new()
	_header.add_theme_constant_override("separation", 8)
	column.add_child(_header)
	_collapse_button = _button("Water ▴", 82.0)
	_collapse_button.pressed.connect(func() -> void: _set_collapsed(not _collapsed))
	_header.add_child(_collapse_button)
	var title := Label.new()
	title.text = "CONNECTED WATER"
	title.add_theme_color_override("font_color", INK)
	title.add_theme_font_size_override("font_size", 15)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_header.add_child(title)
	_status = Label.new()
	_status.text = "Fill, adjust, or drain a bounded basin."
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.add_theme_color_override("font_color", INK)
	_status.add_theme_font_size_override("font_size", 12)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_header.add_child(_status)
	var controls := HBoxContainer.new()
	controls.name = "WaterControls"
	controls.add_theme_constant_override("separation", 8)
	column.add_child(controls)
	var operation_label := Label.new()
	operation_label.text = "Operation"
	operation_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	operation_label.add_theme_color_override("font_color", INK)
	controls.add_child(operation_label)
	_operation_picker = OptionButton.new()
	_operation_picker.name = "WaterOperationPicker"
	_operation_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_operation_picker.custom_minimum_size.y = 40.0
	for label in OPERATION_LABELS:
		_operation_picker.add_item(label)
	_operation_picker.item_selected.connect(_on_operation_selected)
	controls.add_child(_operation_picker)
	var step_label := Label.new()
	step_label.text = "Level step (m)"
	step_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	step_label.add_theme_color_override("font_color", INK)
	controls.add_child(step_label)
	_level_step = SpinBox.new()
	_level_step.name = "WaterLevelStep"
	_level_step.min_value = 0.01
	_level_step.max_value = 2.0
	_level_step.step = 0.01
	_level_step.value = 0.1
	_level_step.custom_minimum_size = Vector2(96.0, 40.0)
	_level_step.value_changed.connect(func(value: float) -> void:
		if _tool != null:
			_tool.set_level_step(value))
	controls.add_child(_level_step)
	_set_collapsed(_collapsed)


func _on_operation_selected(index: int) -> void:
	if _tool == null or index < 0 or index >= OPERATION_KINDS.size():
		return
	_tool.set_operation(OPERATION_KINDS[index])


func _on_preview_active_changed(active: bool) -> void:
	if _operation_picker != null:
		_operation_picker.disabled = _read_only or active
	if _level_step != null:
		_level_step.editable = not _read_only and not active


func _on_tool_status_changed(message: String) -> void:
	if is_instance_valid(_status):
		_status.text = message


func _on_edit_result(result: WorldDesignerEditResult) -> void:
	if result != null:
		_on_tool_status_changed(result.message)


func _refresh_access() -> void:
	_read_only = _host.is_read_only()
	_operation_picker.disabled = _read_only
	_level_step.editable = not _read_only


func _set_collapsed(value: bool) -> void:
	_collapsed = value
	if _collapse_button != null:
		_collapse_button.text = "Water ▸" if value else "Water ▴"
	var controls := _tray.get_node_or_null("VBoxContainer/WaterControls") if _tray != null else null
	if is_instance_valid(controls):
		controls.visible = not value
	_layout_controls()


func _layout_controls() -> void:
	if not is_instance_valid(_tray) or get_viewport() == null:
		return
	var safe: Rect2 = SafeAreaScript.view_bounds(get_viewport())
	var rect := tray_rect_for_bounds(safe, _collapsed)
	_tray.position = rect.position
	_tray.size = rect.size


static func tray_rect_for_bounds(safe: Rect2, collapsed: bool) -> Rect2:
	var width := minf(980.0, maxf(260.0, safe.size.x - 16.0))
	var desired_height := 60.0 if collapsed else EXPANDED_HEIGHT_M
	var available_height := safe.size.y - TOP_RESERVE_M - FOOTER_RESERVE_M
	var height := minf(desired_height, maxf(60.0, available_height))
	var bottom := safe.end.y - FOOTER_RESERVE_M
	var y := maxf(safe.position.y + TOP_RESERVE_M, bottom - height)
	return Rect2(Vector2(safe.position.x + (safe.size.x - width) * 0.5, y),
		Vector2(width, height))


func _button(label: String, width: float) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(width, 40.0)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_stylebox_override("normal", _button_style(CREAM, Color("#9b7450")))
	button.add_theme_stylebox_override("hover", _button_style(Color("#fff4e5"), BERRY))
	button.add_theme_stylebox_override("pressed", _button_style(Color("#ffe0a8"), BERRY))
	return button


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = CREAM
	style.border_color = Color("#9b7450")
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	return style


func _button_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(9)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style
