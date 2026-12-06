extends RefCounted
## Shared visual states for the berry journal's fabric tabs and paper buttons.

enum Role { TAB, RESUME, ACTION, SLOT, CATEGORY, INDEX }

const FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const INK := Color("#4f1939")
const PLUM := Color("#795c9f")
const THEME: Theme = preload("res://ui/menu/berry_journal_theme.tres")
const PEACH_TAB := preload("res://ui/menu/art/pause_journal/tab_peach.png")
const PLUM_TAB := preload("res://ui/menu/art/pause_journal/tab_plum.png")
const PICNIC_BUTTON_STYLE := preload("res://ui/menu/picnic_button_style.gd")
const FABRIC := preload("res://ui/menu/art/buttons/journal_cloth.png")

static var _styles: Dictionary = {}


static func apply(button: Button, role: Role, selected: bool = false,
		picnic_frame_size: PICNIC_BUTTON_STYLE.FrameSize = PICNIC_BUTTON_STYLE.FrameSize.SMALL) -> void:
	if role == Role.RESUME:
		PICNIC_BUTTON_STYLE.attach(button, picnic_frame_size)
	else:
		var key := Vector2i(role, int(selected))
		if not _styles.has(key):
			_styles[key] = _build_styles(role, selected)
		var states: Dictionary = _styles[key]
		for state: StringName in states:
			button.add_theme_stylebox_override(state, states[state])
	button.add_theme_font_override(&"font", THEME.default_font)
	for state in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
		button.add_theme_color_override(state, THEME.get_color(&"font_color", &"Button"))
	var disabled_font_color := Color("#8c7381")
	if role == Role.RESUME:
		disabled_font_color = PICNIC_BUTTON_STYLE.DISABLED_LABEL_COLOR
	button.add_theme_color_override(&"font_disabled_color", disabled_font_color)
	if role == Role.TAB:
		StitchedBorder.attach(button, StitchedBorder.Profile.BOOK_TAB)
	elif role == Role.ACTION:
		StitchedBorder.attach(button, StitchedBorder.Profile.PLAIN)
	elif role == Role.INDEX:
		StitchedBorder.attach(button, StitchedBorder.Profile.FABRIC)


static func _build_styles(role: Role, selected: bool) -> Dictionary:
	var radius := 10 if role == Role.SLOT else 14
	if role == Role.TAB:
		var cloth: Texture2D = PLUM_TAB if selected else PEACH_TAB
		return _states(
			_texture(cloth, Color.WHITE),
			_texture(cloth, Color("#fff2f6")),
			_texture(PLUM_TAB, Color("#e1c7df")),
			_texture(cloth, Color("#beaeb1")), StyleBoxEmpty.new())
	if role == Role.CATEGORY:
		var fill := Color("#ad78ce65") if selected else Color.TRANSPARENT
		var cloth := _flat(fill, Color.TRANSPARENT, 0, 19)
		cloth.set_expand_margin_all(-5.0)
		var pressed := cloth.duplicate() as StyleBoxFlat
		pressed.bg_color = Color("#8a53996b")
		var disabled := cloth.duplicate() as StyleBoxFlat
		disabled.bg_color = Color("#d2c3b477")
		return _states(
			cloth, cloth, pressed, disabled, StyleBoxEmpty.new())
	if role == Role.INDEX:
		var fill := Color("#dfb8ec") if selected else Color("#ffcaad")
		return _states(_index_cloth(fill), _index_cloth(fill.lightened(0.08)),
			_index_cloth(fill.darkened(0.12)), _index_cloth(Color("#cec0b8")), StyleBoxEmpty.new())
	var edge := PLUM if selected else Color("#ba846c")
	var fill := Color("#e8d4ed") if selected else Color("#fff0da")
	var focus: StyleBox = StyleBoxEmpty.new()
	if role == Role.SLOT:
		focus = _flat(Color.TRANSPARENT, INK, 2, radius)
		focus.set_expand_margin_all(-4.0)
	return _states(
		_flat(fill, edge, 3 if selected else 1, radius),
		_flat(Color("#f8dfce") if not selected else Color("#e4caea"), PLUM, 2, radius),
		_flat(Color("#d5b8df"), INK, 2, radius),
		_flat(Color("#fff0da48"), Color("#cfa78d80"), 1, radius), focus)


static func _states(normal: StyleBox, hover: StyleBox, pressed: StyleBox, disabled: StyleBox, focus: StyleBox) -> Dictionary:
	return {
		&"normal": normal, &"hover": hover, &"pressed": pressed, &"hover_pressed": pressed,
		&"disabled": disabled, &"focus": focus,
	}


static func _flat(fill: Color, edge: Color, width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 4.0)
	return style


static func _texture(texture: Texture2D, tint: Color) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.modulate_color = tint
	style.texture_margin_left = 22.0
	style.texture_margin_right = 22.0
	style.texture_margin_top = 21.0
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, 7.0)
	return style


static func _index_cloth(tint: Color) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = FABRIC
	style.modulate_color = tint
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, 12.0)
		style.set_content_margin(side, 8.0)
	return style
