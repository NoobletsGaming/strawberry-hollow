extends Control

signal play_requested
signal options_requested

enum MenuAction {
	PLAY,
	OPTIONS,
	QUIT,
}

const JOURNAL_FONT := preload("res://ui/menu/berry_journal_font.tres")
const SafeArea := preload("res://ui/layout/safe_area.gd")
const PicnicButtonStyle := preload("res://ui/menu/picnic_button_style.gd")
const ACTION_LABELS: Array[String] = ["Play", "Options", "Quit"]
const ENABLED_ACTIONS: Array[int] = [MenuAction.PLAY, MenuAction.OPTIONS, MenuAction.QUIT]
const MOBILE_LAYOUT_ARGUMENT := "--mobile-menu"

const DESKTOP_POSITIONS: Array[Vector2] = [
	Vector2(28.0, 622.0),
	Vector2(232.0, 622.0),
	Vector2(436.0, 622.0),
]
const DESKTOP_BUTTON_SIZE := Vector2(186.0, 72.0)
const MOBILE_POSITIONS: Array[Vector2] = [
	Vector2(36.0, 452.0),
	Vector2(338.0, 452.0),
	Vector2(187.0, 576.0),
]
const MOBILE_BUTTON_SIZE := Vector2(290.0, 112.0)

const FOCUS_SCALE := Vector2(1.055, 1.055)
const FOCUS_LIFT := 7.0
const MOBILE_FOCUS_SCALE := Vector2(1.08, 1.08)
const MOBILE_FOCUS_LIFT := 8.0
const MOBILE_BOTTOM_MARGIN := 28.0
const MOBILE_SAFE_MARGIN := Vector2(24.0, MOBILE_BOTTOM_MARGIN)
const DESKTOP_SAFE_MARGIN := Vector2(28.0, 26.0)
const MOBILE_ROW_GAP := 18.0
const MOBILE_ROW_MIN_SCALE := 0.70
const MOBILE_COVER_SCALE := 0.78
const MOBILE_COVER_GAP := 16.0
const MOBILE_COVER_CENTER_FRACTION := 0.522

var _buttons: Array[TextureButton] = []
var _base_positions: Array[Vector2] = []
var _lower_decoration_band := Rect2()
var _lower_band_row_active := false
var _wide_cover_layout := false
var mobile_layout := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mobile_layout = OS.has_feature("mobile") or OS.get_cmdline_user_args().has(MOBILE_LAYOUT_ARGUMENT)
	_buttons = [
		$PlayButton as TextureButton,
		$OptionsButton as TextureButton,
		$QuitButton as TextureButton,
	]
	_base_positions.resize(MenuAction.size())

	for action in MenuAction.size():
		var button := _buttons[action]
		var enabled := action in ENABLED_ACTIONS
		button.ignore_texture_size = true
		button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		button.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.disabled = not enabled
		button.gui_input.connect(_on_button_gui_input.bind(action))
		button.mouse_entered.connect(_focus_button.bind(action))
		button.focus_entered.connect(_set_button_focus.bind(action, true))
		button.focus_exited.connect(_set_button_focus.bind(action, false))
		button.pressed.connect(_activate_action.bind(action))
		button.accessibility_name = ACTION_LABELS[action]
		button.tooltip_text = ACTION_LABELS[action]
		_dress_button(button, action)

	_layout_buttons()
	_configure_focus_neighbors()
	_buttons[MenuAction.PLAY].grab_focus()
	_update_button_visuals()


func _dress_button(button: TextureButton, action: int) -> void:
	var frame_size := PicnicButtonStyle.FrameSize.LARGE if mobile_layout else PicnicButtonStyle.FrameSize.MEDIUM
	PicnicButtonStyle.attach(button, frame_size)
	var caption := Label.new()
	caption.name = "Caption"
	caption.text = ACTION_LABELS[action]
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var optical_lift := 6.0 if mobile_layout else 4.0
	caption.offset_top = -optical_lift
	caption.offset_bottom = -optical_lift
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_override("font", JOURNAL_FONT)
	caption.add_theme_font_size_override("font_size", 37 if mobile_layout else 26)
	caption.add_theme_color_override("font_color", Color("#591c35"))
	button.add_child(caption)

	var berry := TextureRect.new()
	berry.name = "FocusBerry"
	berry.texture = preload("res://ui/menu/art/shared/title_berry.png")
	berry.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	berry.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	berry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(berry)
	berry.anchor_left = 0.79
	berry.anchor_right = 0.92
	berry.anchor_top = 0.23
	berry.anchor_bottom = 0.73
	berry.hide()


func _layout_buttons() -> void:
	var safe_bounds := SafeArea.view_bounds(get_viewport())
	var previous_row_layout := _lower_band_row_active
	_lower_band_row_active = false
	if mobile_layout and _wide_cover_layout:
		var stack_height := MOBILE_BUTTON_SIZE.y * MenuAction.size() + MOBILE_COVER_GAP * (MenuAction.size() - 1)
		var scale_limit_x := (safe_bounds.size.x - MOBILE_SAFE_MARGIN.x * 2.0) / MOBILE_BUTTON_SIZE.x
		var scale_limit_y := (safe_bounds.size.y - MOBILE_SAFE_MARGIN.y - MOBILE_BOTTOM_MARGIN) / stack_height
		var cover_scale := clampf(minf(MOBILE_COVER_SCALE, minf(scale_limit_x, scale_limit_y)), 0.58, MOBILE_COVER_SCALE)
		var center_x := safe_bounds.position.x + safe_bounds.size.x * MOBILE_COVER_CENTER_FRACTION
		var left := center_x - MOBILE_BUTTON_SIZE.x * cover_scale * 0.5
		var total_height := stack_height * cover_scale
		var top := safe_bounds.end.y - MOBILE_BOTTOM_MARGIN - total_height
		for action in MenuAction.size():
			var button := _buttons[action]
			button.position = Vector2(
				left,
				top + action * (MOBILE_BUTTON_SIZE.y + MOBILE_COVER_GAP) * cover_scale
			)
			button.size = MOBILE_BUTTON_SIZE * cover_scale
			button.pivot_offset = button.size * 0.5
			_base_positions[action] = button.position
		if previous_row_layout and _buttons.size() == MenuAction.size():
			_configure_focus_neighbors()
		return
	if mobile_layout and _lower_decoration_band.has_area():
		var row_width := MOBILE_BUTTON_SIZE.x * MenuAction.size() + MOBILE_ROW_GAP * (MenuAction.size() - 1)
		var band_top := maxf(
			_lower_decoration_band.position.y + 12.0,
			safe_bounds.position.y + MOBILE_SAFE_MARGIN.y
		)
		var band_bottom := minf(
			_lower_decoration_band.end.y,
			safe_bounds.end.y - MOBILE_BOTTOM_MARGIN
		)
		var band_height := band_bottom - band_top
		var row_scale := minf(
			1.0,
			minf(
				(safe_bounds.size.x - MOBILE_SAFE_MARGIN.x * 2.0) / row_width,
				band_height / MOBILE_BUTTON_SIZE.y
			)
		)
		if band_height >= MOBILE_BUTTON_SIZE.y * MOBILE_ROW_MIN_SCALE and row_scale >= MOBILE_ROW_MIN_SCALE:
			_lower_band_row_active = true
			var total_width := row_width * row_scale
			var row_left := safe_bounds.get_center().x - total_width * 0.5
			var row_top := band_bottom - MOBILE_BUTTON_SIZE.y * row_scale
			for action in MenuAction.size():
				var button := _buttons[action]
				button.position = Vector2(
					row_left + action * (MOBILE_BUTTON_SIZE.x + MOBILE_ROW_GAP) * row_scale,
					row_top
				)
				button.size = MOBILE_BUTTON_SIZE * row_scale
				button.pivot_offset = button.size * 0.5
				_base_positions[action] = button.position
			if previous_row_layout != _lower_band_row_active and _buttons.size() == MenuAction.size():
				_configure_focus_neighbors()
			return

	var first_position: Vector2 = MOBILE_POSITIONS[0] if mobile_layout else DESKTOP_POSITIONS[0]
	var first_size := MOBILE_BUTTON_SIZE if mobile_layout else DESKTOP_BUTTON_SIZE
	var group_left := first_position.x
	var group_right := first_position.x + first_size.x
	var group_top := first_position.y
	var group_bottom := first_position.y + first_size.y
	for action in range(1, MenuAction.size()):
		var base_position: Vector2 = MOBILE_POSITIONS[action] if mobile_layout else DESKTOP_POSITIONS[action]
		var base_size := MOBILE_BUTTON_SIZE if mobile_layout else DESKTOP_BUTTON_SIZE
		group_left = minf(group_left, base_position.x)
		group_right = maxf(group_right, base_position.x + base_size.x)
		group_top = minf(group_top, base_position.y)
		group_bottom = maxf(group_bottom, base_position.y + base_size.y)

	var group_size := Vector2(group_right - group_left, group_bottom - group_top)
	var margin := MOBILE_SAFE_MARGIN if mobile_layout else DESKTOP_SAFE_MARGIN
	var layout_scale := 1.0
	if mobile_layout:
		layout_scale = clampf(
			minf(
				(safe_bounds.size.x - margin.x * 2.0) / group_size.x,
				(safe_bounds.size.y - margin.y * 2.0) / group_size.y
			),
			0.58,
			1.0
		)
	var layout_offset := Vector2(safe_bounds.position.x, safe_bounds.end.y - margin.y - group_bottom)
	if mobile_layout:
		var layout_origin := Vector2(
			safe_bounds.get_center().x - group_size.x * layout_scale * 0.5,
			safe_bounds.end.y - margin.y - group_size.y * layout_scale
		)
		layout_offset = layout_origin - Vector2(group_left, group_top) * layout_scale
	for action in MenuAction.size():
		var button := _buttons[action]
		var target_position := MOBILE_POSITIONS[action] if mobile_layout else DESKTOP_POSITIONS[action]
		var target_size := MOBILE_BUTTON_SIZE if mobile_layout else DESKTOP_BUTTON_SIZE
		target_position = target_position * layout_scale + layout_offset
		button.position = target_position
		button.size = target_size * layout_scale
		button.pivot_offset = button.size * 0.5
		_base_positions[action] = target_position
	if previous_row_layout != _lower_band_row_active and _buttons.size() == MenuAction.size():
		_configure_focus_neighbors()


func set_lower_decoration_band(band: Rect2) -> void:
	_lower_decoration_band = band
	fit_to_visible_area()


func set_wide_cover_layout(enabled: bool) -> void:
	if _wide_cover_layout == enabled:
		return
	_wide_cover_layout = enabled
	fit_to_visible_area()
	_configure_focus_neighbors()


func fit_to_visible_area() -> void:
	_layout_buttons()
	_update_button_visuals()


func _configure_focus_neighbors() -> void:
	for index in ENABLED_ACTIONS.size():
		var action := ENABLED_ACTIONS[index]
		var button := _buttons[action]
		var previous_action := ENABLED_ACTIONS[posmod(index - 1, ENABLED_ACTIONS.size())]
		var next_action := ENABLED_ACTIONS[(index + 1) % ENABLED_ACTIONS.size()]
		button.focus_neighbor_left = button.get_path_to(_buttons[previous_action])
		button.focus_neighbor_right = button.get_path_to(_buttons[next_action])
		button.focus_previous = button.get_path_to(_buttons[previous_action])
		button.focus_next = button.get_path_to(_buttons[next_action])

	if not mobile_layout:
		return
	if _lower_band_row_active:
		_buttons[MenuAction.PLAY].focus_neighbor_left = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.QUIT])
		_buttons[MenuAction.PLAY].focus_neighbor_right = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.OPTIONS])
		_buttons[MenuAction.PLAY].focus_neighbor_top = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.PLAY])
		_buttons[MenuAction.PLAY].focus_neighbor_bottom = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.PLAY])
		_buttons[MenuAction.OPTIONS].focus_neighbor_left = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.PLAY])
		_buttons[MenuAction.OPTIONS].focus_neighbor_right = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.QUIT])
		_buttons[MenuAction.OPTIONS].focus_neighbor_top = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.OPTIONS])
		_buttons[MenuAction.OPTIONS].focus_neighbor_bottom = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.OPTIONS])
		_buttons[MenuAction.QUIT].focus_neighbor_left = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.OPTIONS])
		_buttons[MenuAction.QUIT].focus_neighbor_right = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.PLAY])
		_buttons[MenuAction.QUIT].focus_neighbor_top = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.QUIT])
		_buttons[MenuAction.QUIT].focus_neighbor_bottom = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.QUIT])
		return
	if _wide_cover_layout:
		_buttons[MenuAction.PLAY].focus_neighbor_left = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.PLAY])
		_buttons[MenuAction.PLAY].focus_neighbor_right = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.PLAY])
		_buttons[MenuAction.PLAY].focus_neighbor_top = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.PLAY])
		_buttons[MenuAction.PLAY].focus_neighbor_bottom = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.OPTIONS])
		_buttons[MenuAction.OPTIONS].focus_neighbor_left = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.OPTIONS])
		_buttons[MenuAction.OPTIONS].focus_neighbor_right = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.OPTIONS])
		_buttons[MenuAction.OPTIONS].focus_neighbor_top = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.PLAY])
		_buttons[MenuAction.OPTIONS].focus_neighbor_bottom = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.QUIT])
		_buttons[MenuAction.QUIT].focus_neighbor_left = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.QUIT])
		_buttons[MenuAction.QUIT].focus_neighbor_right = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.QUIT])
		_buttons[MenuAction.QUIT].focus_neighbor_top = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.OPTIONS])
		_buttons[MenuAction.QUIT].focus_neighbor_bottom = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.QUIT])
		return

	_buttons[MenuAction.PLAY].focus_neighbor_left = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.PLAY])
	_buttons[MenuAction.PLAY].focus_neighbor_right = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.OPTIONS])
	_buttons[MenuAction.PLAY].focus_neighbor_top = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.PLAY])
	_buttons[MenuAction.PLAY].focus_neighbor_bottom = _buttons[MenuAction.PLAY].get_path_to(_buttons[MenuAction.QUIT])
	_buttons[MenuAction.OPTIONS].focus_neighbor_left = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.PLAY])
	_buttons[MenuAction.OPTIONS].focus_neighbor_right = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.OPTIONS])
	_buttons[MenuAction.OPTIONS].focus_neighbor_top = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.OPTIONS])
	_buttons[MenuAction.OPTIONS].focus_neighbor_bottom = _buttons[MenuAction.OPTIONS].get_path_to(_buttons[MenuAction.QUIT])
	_buttons[MenuAction.QUIT].focus_neighbor_top = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.PLAY])
	_buttons[MenuAction.QUIT].focus_neighbor_left = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.PLAY])
	_buttons[MenuAction.QUIT].focus_neighbor_right = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.OPTIONS])
	_buttons[MenuAction.QUIT].focus_neighbor_bottom = _buttons[MenuAction.QUIT].get_path_to(_buttons[MenuAction.QUIT])


func _on_button_gui_input(event: InputEvent, action: int) -> void:
	if event is InputEventMouseMotion:
		_focus_button(action)


func _focus_button(action: int) -> void:
	if action in ENABLED_ACTIONS:
		_buttons[action].grab_focus()


func _update_button_visuals() -> void:
	for action in MenuAction.size():
		_set_button_focus(action, _buttons[action].has_focus())


func _set_button_focus(action: int, focused: bool) -> void:
	var button := _buttons[action]
	button.position = _base_positions[action]
	button.scale = Vector2.ONE
	button.z_index = int(focused)
	button.get_node("FocusBerry").visible = focused
	if focused:
		button.position.y -= MOBILE_FOCUS_LIFT if mobile_layout else FOCUS_LIFT
		button.scale = MOBILE_FOCUS_SCALE if mobile_layout else FOCUS_SCALE


func _activate_action(action: int) -> void:
	if action not in ENABLED_ACTIONS:
		return
	_focus_button(action)
	match action:
		MenuAction.PLAY:
			play_requested.emit()
		MenuAction.OPTIONS:
			options_requested.emit()
		MenuAction.QUIT:
			get_tree().quit()
