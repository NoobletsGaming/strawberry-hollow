class_name ShWorldEditorToolbar
extends Control
## Default themeable shell. Projects can subclass it or supply a replacement
## scene implementing the same public signals and state methods.

signal focus_requested
signal top_view_toggled(enabled: bool)
signal return_to_runner_requested
signal pan_mode_toggled(enabled: bool)
signal undo_requested
signal redo_requested
signal lighting_hour_changed(hour: float)
signal lighting_playback_changed(playing: bool)
signal exit_requested

const TOUCH_TARGET_SIZE := Vector2(48.0, 48.0)

var focus_button: Button
var top_view_button: Button
var return_button: Button
var pan_button: Button
var undo_button: Button
var redo_button: Button
var lighting_slider: HSlider
var lighting_play_button: Button
var exit_button: Button
var status_label: Label

var _history_label: String = ""
var _command_message: String = ""
var _multitouch_active: bool = false
var _saved_button_states: Dictionary = {}
var _buttons: Array[BaseButton] = []
var _muting_lighting_controls: bool = false
var _write_access: bool = false
var _write_reason: String = "Read-only session."
var _slider_was_editable: bool = true
var _can_undo: bool = false
var _can_redo: bool = false
var _undo_label: String = ""
var _redo_label: String = ""


func _ready() -> void:
	_build_controls()


func set_theme_for_session(value: Theme) -> void:
	theme = value


func set_touch_pan_mode(enabled: bool) -> void:
	if pan_button == null:
		return
	pan_button.set_pressed_no_signal(enabled)
	pan_button.text = "Pan: On" if enabled else "Pan: Off"


func set_return_button_label(label: String) -> void:
	if return_button != null:
		return_button.text = label if label.strip_edges() != "" else "Return to Player"


func set_safe_area_insets(insets: Vector4) -> void:
	var margin := get_node_or_null("ShellMargin") as MarginContainer
	if margin == null:
		return
	margin.add_theme_constant_override("margin_left", 16 + int(round(insets.x)))
	margin.add_theme_constant_override("margin_top", 16 + int(round(insets.y)))
	margin.add_theme_constant_override("margin_right", 16 + int(round(insets.z)))
	margin.add_theme_constant_override("margin_bottom", 16 + int(round(insets.w)))


func set_top_view(enabled: bool) -> void:
	if top_view_button == null:
		return
	top_view_button.set_pressed_no_signal(enabled)
	top_view_button.text = "Top View: On" if enabled else "Top View"


func set_lighting_state(hour: float, playing: bool, notify_host: bool = false) -> void:
	if lighting_slider == null or lighting_play_button == null:
		return
	_muting_lighting_controls = true
	lighting_slider.set_value_no_signal(fposmod(hour, 24.0))
	lighting_play_button.set_pressed_no_signal(playing)
	lighting_play_button.text = "Pause" if playing else "Play"
	_update_hour_label()
	_muting_lighting_controls = false
	if notify_host:
		lighting_hour_changed.emit(fposmod(hour, 24.0))
		lighting_playback_changed.emit(playing)


func set_lighting_controls_visible(visible: bool) -> void:
	var control := get_node_or_null("ShellMargin/Rows/TopRow/LightingPanel") as Control
	if control != null:
		control.visible = visible


func set_history_controls_visible(visible: bool) -> void:
	var control := get_node_or_null("ShellMargin/Rows/BottomRow/HistoryPanel") as Control
	if control != null:
		control.visible = visible


func set_write_access(allowed: bool, reason: String) -> void:
	if allowed != _write_access or reason != _write_reason:
		_command_message = ""
	_write_access = allowed
	_write_reason = reason
	_update_status()


func set_history_state(can_undo: bool, can_redo: bool, undo_label: String = "",
		redo_label: String = "") -> void:
	_can_undo = can_undo
	_can_redo = can_redo
	_undo_label = undo_label
	_redo_label = redo_label
	if undo_button != null:
		undo_button.disabled = not can_undo or _multitouch_active
		undo_button.tooltip_text = undo_label if undo_label != "" else "Undo"
	if redo_button != null:
		redo_button.disabled = not can_redo or _multitouch_active
		redo_button.tooltip_text = redo_label if redo_label != "" else "Redo"
	if undo_label != "":
		_history_label = undo_label
	elif redo_label != "":
		_history_label = redo_label
	_update_status()


func report_command_result(result: ShWorldEditorCommandResult) -> void:
	if result == null:
		return
	if result.history_label != "":
		_history_label = result.history_label
	_command_message = result.message
	_update_status()


func contains_interactive_point(position: Vector2) -> bool:
	for node_path in [
		"ShellMargin/Rows/TopRow/NavigationPanel",
		"ShellMargin/Rows/TopRow/LightingPanel",
		"ShellMargin/Rows/BottomRow/HistoryPanel",
		"ShellMargin/Rows/BottomRow/ExitPanel",
	]:
		var panel := get_node_or_null(node_path) as Control
		if panel != null and panel.is_visible_in_tree() and panel.get_global_rect().has_point(position):
			return true
	for button in _buttons:
		if is_instance_valid(button) and button.is_visible_in_tree() and button.get_global_rect().has_point(position):
			return true
	if lighting_slider != null and lighting_slider.is_visible_in_tree() and lighting_slider.get_global_rect().has_point(position):
		return true
	return false


func set_multitouch_active(active: bool) -> void:
	if active == _multitouch_active:
		return
	_multitouch_active = active
	if active:
		_slider_was_editable = lighting_slider == null or lighting_slider.editable
		if lighting_slider != null:
			lighting_slider.editable = false
		_saved_button_states.clear()
		for button in _buttons:
			if is_instance_valid(button):
				_saved_button_states[button.get_instance_id()] = button.disabled
				button.disabled = true
	else:
		if lighting_slider != null:
			lighting_slider.editable = _slider_was_editable
		for button in _buttons:
			if is_instance_valid(button):
				var key := button.get_instance_id()
				if _saved_button_states.has(key):
					button.disabled = bool(_saved_button_states[key])
		_saved_button_states.clear()
		set_history_state(_can_undo, _can_redo, _undo_label, _redo_label)
		_update_status()


func _build_controls() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var margin := MarginContainer.new()
	margin.name = "ShellMargin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(rows)

	var top_row := HBoxContainer.new()
	top_row.name = "TopRow"
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(top_row)

	var navigation_panel := _make_panel("NavigationPanel")
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 6)
	navigation_panel.add_child(navigation)
	top_row.add_child(navigation_panel)

	focus_button = _make_button("Focus", "Focus the ready world point at the view centre.")
	focus_button.pressed.connect(func() -> void: focus_requested.emit())
	navigation.add_child(focus_button)

	top_view_button = _make_button("Top View", "Toggle a top-down camera view.")
	top_view_button.toggle_mode = true
	top_view_button.toggled.connect(func(enabled: bool) -> void:
		top_view_button.text = "Top View: On" if enabled else "Top View"
		top_view_toggled.emit(enabled)
	)
	navigation.add_child(top_view_button)

	return_button = _make_button("Return to Player", "Focus the camera on the current player without moving the actor.")
	return_button.pressed.connect(func() -> void: return_to_runner_requested.emit())
	navigation.add_child(return_button)

	pan_button = _make_button("Pan: On", "On touch, drag with one finger to pan. Turn off to use the active tool.")
	pan_button.toggle_mode = true
	pan_button.button_pressed = true
	pan_button.toggled.connect(func(enabled: bool) -> void:
		pan_button.text = "Pan: On" if enabled else "Pan: Off"
		pan_mode_toggled.emit(enabled)
	)
	navigation.add_child(pan_button)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(top_spacer)

	var lighting_panel := _make_panel("LightingPanel")
	var lighting := HBoxContainer.new()
	lighting.add_theme_constant_override("separation", 8)
	lighting_panel.add_child(lighting)
	top_row.add_child(lighting_panel)

	var lighting_title := Label.new()
	lighting_title.text = "Daylight"
	lighting.add_child(lighting_title)
	lighting_slider = HSlider.new()
	lighting_slider.min_value = 0.0
	lighting_slider.max_value = 24.0
	lighting_slider.step = 0.25
	lighting_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lighting_slider.custom_minimum_size = Vector2(160.0, TOUCH_TARGET_SIZE.y)
	lighting_slider.tooltip_text = "Preview local lighting from midnight through the next midnight."
	lighting_slider.value_changed.connect(_on_lighting_hour_changed)
	lighting.add_child(lighting_slider)

	var hour_label := Label.new()
	hour_label.name = "HourLabel"
	hour_label.custom_minimum_size.x = 48.0
	hour_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lighting.add_child(hour_label)

	lighting_play_button = _make_button("Play", "Resume the local lighting preview.")
	lighting_play_button.toggle_mode = true
	lighting_play_button.toggled.connect(_on_lighting_play_toggled)
	lighting.add_child(lighting_play_button)

	var row_spacer := Control.new()
	row_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(row_spacer)

	var bottom_row := HBoxContainer.new()
	bottom_row.name = "BottomRow"
	bottom_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_child(bottom_row)

	var history_panel := _make_panel("HistoryPanel")
	var history := HBoxContainer.new()
	history.add_theme_constant_override("separation", 6)
	history_panel.add_child(history)
	bottom_row.add_child(history_panel)

	undo_button = _make_button("Undo", "Request undo from the host authority.")
	undo_button.disabled = true
	undo_button.pressed.connect(func() -> void: undo_requested.emit())
	history.add_child(undo_button)
	redo_button = _make_button("Redo", "Request redo from the host authority.")
	redo_button.disabled = true
	redo_button.pressed.connect(func() -> void: redo_requested.emit())
	history.add_child(redo_button)
	status_label = Label.new()
	status_label.name = "StatusLabel"
	status_label.text = "Read-only session."
	status_label.custom_minimum_size.x = 220.0
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	history.add_child(status_label)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_row.add_child(bottom_spacer)

	var exit_panel := _make_panel("ExitPanel")
	exit_button = _make_button("Exit Designer", "Close Designer Mode and restore gameplay controls.")
	exit_button.pressed.connect(func() -> void: exit_requested.emit())
	exit_panel.add_child(exit_button)
	bottom_row.add_child(exit_panel)

	set_lighting_state(12.0, false)
	_update_status()


func _make_panel(node_name: String) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.18, 0.13, 0.09, 0.94)
	style.border_color = Color(0.73, 0.55, 0.31, 0.92)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 8.0
	style.content_margin_top = 6.0
	style.content_margin_right = 8.0
	style.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_button(label: String, hint: String) -> Button:
	var button := Button.new()
	button.text = label
	button.tooltip_text = hint
	button.custom_minimum_size = TOUCH_TARGET_SIZE
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 14)
	_buttons.append(button)
	return button


func _on_lighting_hour_changed(hour: float) -> void:
	_update_hour_label()
	if not _muting_lighting_controls:
		lighting_hour_changed.emit(fposmod(hour, 24.0))


func _on_lighting_play_toggled(playing: bool) -> void:
	lighting_play_button.text = "Pause" if playing else "Play"
	if not _muting_lighting_controls:
		lighting_playback_changed.emit(playing)


func _update_hour_label() -> void:
	var label := get_node_or_null("ShellMargin/Rows/TopRow/LightingPanel/HBoxContainer/HourLabel") as Label
	if label == null or lighting_slider == null:
		return
	var minutes := int(round(fposmod(lighting_slider.value, 24.0) * 60.0)) % (24 * 60)
	label.text = "%02d:%02d" % [minutes / 60, minutes % 60]


func _update_status() -> void:
	if status_label == null:
		return
	if _command_message != "":
		status_label.text = _command_message
	elif not _write_access:
		status_label.text = _write_reason if _write_reason != "" else "Read-only session."
	elif _history_label != "":
		status_label.text = _history_label
	else:
		status_label.text = "Ready to edit."
