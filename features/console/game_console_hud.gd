extends Control

## Chibi's themed view for the generic sh_console command registry.

signal submitted(line: String)

const ATLAS_PORTRAIT := preload("res://ui/menu/art/atlas/characters/chibi-portrait.png")
const SEND_HORIZONTAL_ICON := preload("res://features/console/art/send_horizontal.svg")
const ACTIVITY_HOLD_SECONDS := 18.0
const ACTIVITY_FADE_SECONDS := 4.0

const INK := Color("#172a23")
const CREAM := Color("#fff5dc")
const MUTED := Color("#b5c0b0")
const GOOD := Color("#a8d8aa")
const BAD := Color("#e9a1a1")

var _registry: Object
var _panel: PanelContainer
var _content: VBoxContainer
var _activity_scroll: ScrollContainer
var _activity_list: VBoxContainer
var _ghost_composer: HBoxContainer
var _editor_composer: HBoxContainer
var _command_input: LineEdit
var _send_button: Button
var _ghost_hint: Label
var _hotkey_strip: Control
var _hotkey_label: Label
var _editing := false
var _input_has_text := false
var _touch_layout := false
var _rows: Array[Dictionary] = []
var _hotkey_tween: Tween
var _mono_font: SystemFont


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mono_font = SystemFont.new()
	_mono_font.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono", "monospace"])
	_build_view()
	get_viewport().size_changed.connect(_layout_panel)
	call_deferred("_layout_panel")


func bind_registry(registry: Object) -> void:
	_registry = registry
	if registry == null:
		return
	if registry.has_signal("result_added"):
		var added := Callable(self, "_on_result_added")
		if not registry.is_connected("result_added", added):
			registry.connect("result_added", added)
	for result in registry.call("get_log"):
		_add_result(result, Time.get_ticks_msec())
	_refresh_visibility()


func open_editor(initial_text: String = "") -> void:
	_editing = true
	_input_has_text = not initial_text.is_empty()
	_command_input.text = initial_text
	_editor_composer.show()
	_ghost_composer.hide()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.show()
	_update_hotkey_strip(true)
	_refresh_history_rows()
	_refresh_visibility()
	call_deferred("_scroll_to_latest")
	call_deferred("_focus_editor", initial_text.length())


func close_editor() -> void:
	if not _editing:
		return
	_editing = false
	if not is_inside_tree():
		return
	if is_instance_valid(_command_input) and _command_input.is_inside_tree():
		_command_input.release_focus()
	_command_input.clear()
	_input_has_text = false
	_editor_composer.hide()
	_ghost_composer.show()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_hotkey_strip(false)
	_refresh_history_rows()
	_refresh_visibility()


func is_editor_open() -> bool:
	return _editing


func set_touch_layout(enabled: bool) -> void:
	_touch_layout = enabled
	_layout_panel()


func _build_view() -> void:
	_panel = PanelContainer.new()
	_panel.name = "ConsolePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_panel)

	var margins := MarginContainer.new()
	margins.add_theme_constant_override("margin_left", 12)
	margins.add_theme_constant_override("margin_top", 9)
	margins.add_theme_constant_override("margin_right", 12)
	margins.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(margins)

	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 5)
	margins.add_child(_content)

	_activity_scroll = ScrollContainer.new()
	_activity_scroll.name = "RecentCommandActivity"
	_activity_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_activity_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_activity_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_activity_scroll)

	_activity_list = VBoxContainer.new()
	_activity_list.name = "CommandRows"
	_activity_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_activity_list.add_theme_constant_override("separation", 7)
	_activity_scroll.add_child(_activity_list)

	_ghost_composer = HBoxContainer.new()
	_ghost_composer.name = "GhostComposer"
	_ghost_composer.custom_minimum_size.y = 42.0
	_ghost_composer.add_theme_constant_override("separation", 6)
	_ghost_composer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_ghost_composer)
	_ghost_hint = Label.new()
	_ghost_hint.text = "Press / or ` to open the command console"
	_ghost_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ghost_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ghost_hint.add_theme_font_size_override("font_size", 13)
	_ghost_hint.add_theme_color_override("font_color", MUTED)
	_ghost_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost_composer.add_child(_ghost_hint)
	var ghost_send := _make_send_button()
	ghost_send.disabled = true
	ghost_send.modulate = Color(0.72, 0.76, 0.69, 0.55)
	ghost_send.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost_composer.add_child(ghost_send)

	_editor_composer = HBoxContainer.new()
	_editor_composer.name = "EditorComposer"
	_editor_composer.custom_minimum_size.y = 42.0
	_editor_composer.add_theme_constant_override("separation", 6)
	_editor_composer.hide()
	_content.add_child(_editor_composer)
	_command_input = LineEdit.new()
	_command_input.name = "CommandInput"
	_command_input.placeholder_text = "Type a command  ·  / or ` opens"
	_command_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_command_input.custom_minimum_size.y = 40.0
	_command_input.add_theme_stylebox_override("normal", _make_input_style())
	_command_input.add_theme_stylebox_override("focus", _make_input_style(true))
	_command_input.add_theme_color_override("font_color", CREAM)
	_command_input.add_theme_color_override("font_placeholder_color", Color(CREAM, 0.48))
	_command_input.add_theme_font_size_override("font_size", 16)
	_command_input.text_submitted.connect(_submit_current_line)
	_command_input.text_changed.connect(_on_input_text_changed)
	_set_accessibility_label(_command_input, "Developer command")
	_editor_composer.add_child(_command_input)
	_send_button = _make_send_button()
	_send_button.disabled = true
	_send_button.pressed.connect(_submit_current_line.bind(_command_input.text))
	_editor_composer.add_child(_send_button)

	_hotkey_strip = Control.new()
	_hotkey_strip.name = "HotkeyStripSlot"
	_hotkey_strip.custom_minimum_size = Vector2(0.0, 22.0)
	_hotkey_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hotkey_strip.clip_contents = true
	_hotkey_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_hotkey_strip)
	_hotkey_label = Label.new()
	_hotkey_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hotkey_label.offset_top = -6.0
	_hotkey_label.offset_bottom = -6.0
	_hotkey_label.text = "ENTER  Run          ESC  Close"
	_hotkey_label.add_theme_font_size_override("font_size", 12)
	_hotkey_label.add_theme_color_override("font_color", Color(MUTED, 0.85))
	_hotkey_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hotkey_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hotkey_strip.add_child(_hotkey_label)
	_hotkey_strip.modulate.a = 0.0

	_panel.hide()


func _make_send_button() -> Button:
	var button := Button.new()
	button.name = "SendCommand"
	button.custom_minimum_size = Vector2(42.0, 40.0)
	button.icon = SEND_HORIZONTAL_ICON
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.add_theme_constant_override("icon_max_width", 21)
	button.add_theme_stylebox_override("normal", _make_button_style(false))
	button.add_theme_stylebox_override("hover", _make_button_style(true))
	button.add_theme_stylebox_override("pressed", _make_button_style(true))
	button.add_theme_stylebox_override("disabled", _make_button_style(false, true))
	button.add_theme_color_override("icon_normal_color", CREAM)
	button.add_theme_color_override("icon_disabled_color", MUTED)
	button.focus_mode = Control.FOCUS_ALL
	_set_accessibility_label(button, "Send command")
	return button


func _on_result_added(result: Object) -> void:
	_add_result(result, Time.get_ticks_msec())
	_refresh_history_rows()
	_refresh_visibility()


func _add_result(result: Object, created_at_msec: int) -> void:
	if result == null:
		return
	for entry in _rows:
		if entry.get("result") == result:
			return
	var row := _make_result_row(result)
	_activity_list.add_child(row)
	_rows.append({"result": result, "created_at": created_at_msec, "control": row})
	while _rows.size() > 64:
		var oldest: Dictionary = _rows.pop_front()
		var old_control := oldest.get("control") as Control
		if is_instance_valid(old_control):
			old_control.queue_free()
	if is_inside_tree():
		call_deferred("_scroll_to_latest")


func _make_result_row(result: Object) -> Control:
	var succeeded := bool(result.get("succeeded"))
	var accent: Color = GOOD if succeeded else BAD
	var raw_line := str(result.get("input_line"))
	var command_text := raw_line.trim_prefix("/").strip_edges()
	var row := VBoxContainer.new()
	row.name = "CommandResult"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 3)

	var heading := HBoxContainer.new()
	heading.custom_minimum_size.y = 27.0
	heading.add_theme_constant_override("separation", 7)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(heading)
	heading.add_child(_make_command_badge())
	var command_label := RichTextLabel.new()
	command_label.bbcode_enabled = true
	command_label.fit_content = true
	command_label.scroll_active = false
	command_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	command_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	command_label.custom_minimum_size.y = 24.0
	command_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	command_label.add_theme_font_size_override("normal_font_size", 15)
	command_label.add_theme_color_override("default_color", CREAM)
	command_label.text = "[b]Command[/b]  |  %s" % _escape_bbcode(command_text)
	heading.add_child(command_label)

	var response := HBoxContainer.new()
	response.add_theme_constant_override("separation", 8)
	response.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(response)
	var response_style := StyleBoxFlat.new()
	response_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	response_style.border_width_left = 3
	response_style.border_color = accent
	response_style.content_margin_left = 8.0
	response_style.content_margin_top = 2.0
	response_style.content_margin_bottom = 2.0
	var response_panel := PanelContainer.new()
	response_panel.add_theme_stylebox_override("panel", response_style)
	response_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	response_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	response.add_child(response_panel)
	var response_content := HBoxContainer.new()
	response_content.add_theme_constant_override("separation", 7)
	response_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	response_panel.add_child(response_content)
	var status_icon := Label.new()
	status_icon.text = "✓" if succeeded else "×"
	status_icon.custom_minimum_size.x = 18.0
	status_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_icon.add_theme_font_size_override("font_size", 17)
	status_icon.add_theme_color_override("font_color", accent)
	status_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	response_content.add_child(status_icon)
	var response_label := Label.new()
	response_label.text = str(result.get("message"))
	response_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	response_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	response_label.add_theme_font_override("font", _mono_font)
	response_label.add_theme_font_size_override("font_size", 13)
	response_label.add_theme_color_override("font_color", CREAM)
	response_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	response_content.add_child(response_label)
	return row


func _make_command_badge() -> Control:
	var badge := Control.new()
	badge.custom_minimum_size = Vector2(38.0, 27.0)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var backplate := PanelContainer.new()
	backplate.position = Vector2(0.0, 0.0)
	backplate.size = Vector2(25.0, 23.0)
	backplate.add_theme_stylebox_override("panel", _make_badge_style())
	backplate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(backplate)
	var slash := Label.new()
	slash.text = "/"
	slash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slash.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slash.add_theme_font_size_override("font_size", 18)
	slash.add_theme_color_override("font_color", CREAM)
	slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backplate.add_child(slash)
	slash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var portrait := TextureRect.new()
	portrait.texture = ATLAS_PORTRAIT
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.position = Vector2(17.0, 10.0)
	portrait.size = Vector2(19.0, 17.0)
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.z_index = 1
	badge.add_child(portrait)
	return badge


func _on_input_text_changed(text: String) -> void:
	var has_text := not text.strip_edges().is_empty()
	if has_text == _input_has_text:
		_update_send_button()
		return
	_input_has_text = has_text
	_ghost_hint.modulate.a = 0.45 if has_text else 1.0
	_update_hotkey_strip(has_text)
	_update_send_button()


func _update_hotkey_strip(show_strip: bool) -> void:
	if _hotkey_strip == null:
		return
	if _hotkey_tween != null and _hotkey_tween.is_running():
		_hotkey_tween.kill()
	_hotkey_label.offset_top = -6.0 if not show_strip else -2.0
	_hotkey_label.offset_bottom = -6.0 if not show_strip else -2.0
	_hotkey_tween = create_tween()
	_hotkey_tween.set_parallel(true)
	_hotkey_tween.tween_property(_hotkey_strip, "modulate:a", 1.0 if show_strip else 0.0, 0.16)
	_hotkey_tween.tween_property(_hotkey_label, "offset_top", 0.0 if show_strip else -6.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_hotkey_tween.tween_property(_hotkey_label, "offset_bottom", 0.0 if show_strip else -6.0, 0.18) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _update_send_button() -> void:
	if _send_button != null:
		_send_button.disabled = not _editing or _command_input.text.strip_edges().is_empty()


func _submit_current_line(line: String = "") -> void:
	if not _editing:
		return
	var submission := line if not line.is_empty() else _command_input.text
	if submission.strip_edges().is_empty():
		return
	submitted.emit(submission)


func _focus_editor(caret_column: int) -> void:
	if not _editing or not is_instance_valid(_command_input):
		return
	_command_input.grab_focus()
	_command_input.caret_column = clampi(caret_column, 0, _command_input.text.length())


func _refresh_history_rows() -> void:
	var now_msec := Time.get_ticks_msec()
	for entry in _rows:
		var created_at := int(entry.get("created_at", now_msec))
		var age := maxf(0.0, float(now_msec - created_at) / 1000.0)
		var row := entry.get("control") as Control
		if not is_instance_valid(row):
			continue
		row.visible = _editing or age < ACTIVITY_HOLD_SECONDS + ACTIVITY_FADE_SECONDS
		row.modulate.a = 1.0 if _editing or age <= ACTIVITY_HOLD_SECONDS else \
			clampf(1.0 - (age - ACTIVITY_HOLD_SECONDS) / ACTIVITY_FADE_SECONDS, 0.0, 1.0)
	var visible_count := 0
	var max_height := 0.0
	for entry in _rows:
		var row := entry.get("control") as Control
		if is_instance_valid(row) and row.visible:
			visible_count += 1
			max_height += maxf(row.get_combined_minimum_size().y, 47.0) + 7.0
	_activity_scroll.visible = visible_count > 0
	var max_history_height := 148.0 if _editing else 140.0
	_activity_scroll.custom_minimum_size.y = minf(max_height, max_history_height) if visible_count > 0 else 0.0
	_ghost_composer.visible = not _editing
	_editor_composer.visible = _editing
	_hotkey_strip.visible = _editing
	_update_send_button()
	_layout_panel()


func _refresh_visibility() -> void:
	_refresh_history_rows()
	var has_recent_activity := false
	var now_msec := Time.get_ticks_msec()
	for entry in _rows:
		if float(now_msec - int(entry.get("created_at", now_msec))) / 1000.0 < \
				ACTIVITY_HOLD_SECONDS + ACTIVITY_FADE_SECONDS:
			has_recent_activity = true
			break
	_panel.visible = _editing or has_recent_activity
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP if _editing else Control.MOUSE_FILTER_IGNORE
	_layout_panel()


func _layout_panel() -> void:
	if _panel == null or not is_inside_tree():
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var panel_width := minf(640.0, maxf(300.0, viewport_size.x - 48.0))
	var history_height := _activity_scroll.custom_minimum_size.y if _activity_scroll.visible else 0.0
	var footer_height := 42.0 + (22.0 if _editing else 0.0)
	var panel_height := clampf(history_height + footer_height + 31.0, 78.0, 250.0)
	var bottom_clearance := 260.0 if _touch_layout else 150.0
	_panel.position = Vector2(24.0, maxf(12.0, viewport_size.y - bottom_clearance - panel_height))
	_panel.size = Vector2(panel_width, panel_height)


func _scroll_to_latest() -> void:
	if not is_instance_valid(_activity_scroll) or not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_activity_scroll) or not _activity_scroll.is_inside_tree():
		return
	_activity_scroll.scroll_vertical = int(_activity_scroll.get_v_scroll_bar().max_value)


func _process(_delta: float) -> void:
	if _editing or _rows.is_empty() or not _panel.visible:
		return
	_refresh_visibility()


func _escape_bbcode(value: String) -> String:
	return value.replace("[", "[lb]").replace("]", "[rb]")


func _set_accessibility_label(control: Control, accessible_name: String) -> void:
	for property: Dictionary in control.get_property_list():
		if str(property.get("name", "")) == "accessibility_name":
			control.set("accessibility_name", accessible_name)
			return


func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(INK, 0.90)
	style.border_color = Color("#d9c89c", 0.30)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	return style


func _make_input_style(focused: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 1.0, 1.0, 0.055)
	style.border_color = Color(GOOD, 0.86) if focused else Color("#ded7c5", 0.18)
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	return style


func _make_button_style(hovered: bool, disabled: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(GOOD, 0.22) if hovered else Color(GOOD, 0.11)
	if disabled:
		style.bg_color = Color(1.0, 1.0, 1.0, 0.035)
	style.set_corner_radius_all(5)
	style.set_border_width_all(1)
	style.border_color = Color(GOOD, 0.45) if not disabled else Color(CREAM, 0.12)
	return style


func _make_badge_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#547d61", 0.86)
	style.set_corner_radius_all(5)
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style
