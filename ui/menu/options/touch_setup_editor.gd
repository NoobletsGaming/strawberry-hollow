extends Control
## Lets the player drag and resize the touch buttons over the whole screen and
## try them, then saves the layout. Nothing is saved before the player confirms.

signal closed

const SettingsStore := preload("res://settings/game_settings.gd")
const TouchLayout := preload("res://settings/touch_layout.gd")
const Circle := preload("res://ui/hud/touch_control_circle.gd")
const Palette := preload("res://ui/hud/touch_hud_palette.gd")
const HotbarHUD := preload("res://ui/hud/inventory_hotbar_hud.gd")
const SAFE_AREA := preload("res://ui/layout/safe_area.gd")
const MENU_THEME: Theme = preload("res://ui/menu/berry_journal_theme.tres")
const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")

## Name, picture and colour of each button.
const BUTTONS := {
	"jump": ["Jump", "jump", Palette.MINT],
	"slide": ["Slide", "slide", Palette.LAVENDER],
	"grip": ["Grip", "ledge", Palette.MINT],
	"pickup": ["Pick Up", "pickup", Palette.PEACH],
	"pause": ["Pause", "gear", Palette.LAVENDER],
	"expressions": ["Expressions", "expressions", Palette.PEACH],
}
const SIZE_STEP := 8.0
const SCRIM := Color("#271527e8")
const GUIDE := Color(Circle.CREAM, 0.42)
const REFUSED := Color(1.0, 0.45, 0.45)
const INTRO := "Drag a button to move it. Tap one to pick it, then make it smaller or bigger."
const TRY_INTRO := "Tap each button. The one you meant should light up."

var settings: SettingsStore

## The layout being edited, and whether it is still the standard one.
var _places := {}
var _standard := true
var _trying := false
var _bounds := Rect2()
var _rects: Dictionary[String, Rect2] = {}
var _circles: Dictionary[String, Circle] = {}
var _selected := ""
## The button under the finger, where it was, and where the finger took hold of it.
var _pressed := ""
var _pressed_rect := Rect2()
var _grab := Vector2.ZERO
var _problem := ""

var _card: PanelContainer
var _note: Label
var _smaller: Button
var _bigger: Button
var _reset: Button
var _try: Button
var _cancel: Button
var _save: Button


func _init() -> void:
	name = "TouchSetup"


func _ready() -> void:
	theme = MENU_THEME
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 1000
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for control: String in BUTTONS:
		var circle := Circle.new()
		circle.name = control.to_pascal_case()
		circle.caption = BUTTONS[control][0]
		circle.symbol = BUTTONS[control][1]
		circle.accent = BUTTONS[control][2]
		add_child(circle)
		_circles[control] = circle
	_build_card()
	resized.connect(_fit)
	_card.minimum_size_changed.connect(_fit_card)
	SAFE_AREA.watch(self, _fit)
	hide()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not _pressed.is_empty():
		_put_back()


func open() -> void:
	_bounds = _safe_bounds()
	_places = settings.get_touch_layout()
	_standard = TouchLayout.resolve(_places, _bounds).is_empty()
	if _standard:
		_places = TouchLayout.STANDARD.duplicate(true)
	_selected = "jump"
	_pressed = ""
	show()
	_set_trying(false)
	_fit()
	_save.grab_focus.call_deferred()


## Close, keeping the layout from before.
func cancel() -> void:
	_pressed = ""
	hide()
	closed.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.canceled:
			_put_back()
		elif event.pressed:
			_press(event.position)
		else:
			_release()
		accept_event()
	elif event is InputEventMouseMotion and not _pressed.is_empty():
		if not _trying:
			_drag(event.position)
		accept_event()


func _press(point: Vector2) -> void:
	_pressed = ""
	for control in _rects:
		if _rects[control].get_center().distance_to(point) <= (_rects[control].size.x + _gap()) * 0.5:
			_pressed = control
	if _pressed.is_empty():
		return
	_pressed_rect = _rects[_pressed]
	_grab = point - _pressed_rect.position
	_problem = ""
	if _trying:
		_note.text = BUTTONS[_pressed][0]
	else:
		_selected = _pressed
		_note.text = BUTTONS[_selected][0]
	_refresh()


func _drag(point: Vector2) -> void:
	var wanted := Rect2(point - _grab, _pressed_rect.size)
	var rect := TouchLayout.keep_inside(wanted, _bounds)
	_rects[_pressed] = rect
	_problem = _why_not(_pressed, rect)
	if not _problem.is_empty():
		_note.text = _problem
	elif wanted.position.distance_to(rect.position) > rect.size.x * 0.25:
		_note.text = "That is the edge of the safe area."
	else:
		_note.text = BUTTONS[_pressed][0]
	_refresh()


func _release() -> void:
	if _pressed.is_empty():
		return
	if not _problem.is_empty():
		var why := _problem
		_put_back()
		_note.text = "%s It went back." % why
		return
	if _rects[_pressed] != _pressed_rect:
		_keep(_pressed)
	_pressed = ""
	_refresh()


func _put_back() -> void:
	if not _pressed.is_empty():
		_rects[_pressed] = _pressed_rect
	_pressed = ""
	_problem = ""
	_refresh()


func _keep(control: String) -> void:
	_places[control] = TouchLayout.place_at(_rects[control], _bounds)
	_standard = false


func _resize_selected(change: float) -> void:
	var rect := _rects[_selected]
	var old_size: float = rect.size.x / TouchLayout.unit(_bounds)
	var new_size := clampf(old_size + change, TouchLayout.MIN_SIZE, TouchLayout.MAX_SIZE)
	var label: String = BUTTONS[_selected][0]
	if is_equal_approx(old_size, new_size):
		_note.text = "%s is as %s as it can be." % [label, "big" if change > 0.0 else "small"]
		return
	var grown := TouchLayout.keep_inside(
		TouchLayout.circle_rect(rect.get_center(), new_size * TouchLayout.unit(_bounds)), _bounds)
	var why := _why_not(_selected, grown) if change > 0.0 else ""
	if not why.is_empty():
		_note.text = "%s Move %s before making it bigger." % [why, label]
		return
	_rects[_selected] = grown
	_keep(_selected)
	_note.text = label
	_refresh()


## Why a button cannot be at `rect`, or "" when it can.
func _why_not(control: String, rect: Rect2) -> String:
	var near := TouchLayout.neighbour(control, rect, _rects, _gap())
	if not near.is_empty():
		return "Too close to %s." % BUTTONS[near][0]
	if _touches(rect, HotbarHUD.bar_rect(_bounds)):
		return "The item bar needs this space."
	if rect.get_center().distance_to(_gym_reset().get_center()) < (rect.size.x + _gym_reset().size.x) * 0.5:
		return "Reset is here in the Rooftop Gym."
	if _touches(rect, _card.get_rect()):
		return "Keep the middle clear, so you can see Chibi."
	return ""


func _touches(circle: Rect2, area: Rect2) -> bool:
	var center := circle.get_center()
	return center.distance_to(center.clamp(area.position, area.end)) < circle.size.x * 0.5


## Reset stays in this corner, and only the Rooftop Gym's buttons have it.
func _gym_reset() -> Rect2:
	return TouchLayout.circle_rect(_bounds.position + Vector2(52.0, 52.0) * TouchLayout.unit(_bounds),
		96.0 * TouchLayout.unit(_bounds))


func _gap() -> float:
	return TouchLayout.GAP * TouchLayout.unit(_bounds)


func _set_trying(trying: bool) -> void:
	_trying = trying
	_note.text = TRY_INTRO if trying else INTRO
	_try.text = "Keep Editing" if trying else "Try It"
	for button: Button in [_smaller, _bigger, _reset]:
		button.visible = not trying
	var order: Array[Button] = []
	for button: Button in [_smaller, _bigger, _reset, _try, _cancel, _save]:
		if button.visible:
			order.append(button)
	for index in order.size():
		var button := order[index]
		var previous := button.get_path_to(order[index - 1])
		var next := button.get_path_to(order[(index + 1) % order.size()])
		button.focus_previous = previous
		button.focus_neighbor_left = previous
		button.focus_neighbor_top = previous
		button.focus_next = next
		button.focus_neighbor_right = next
		button.focus_neighbor_bottom = next
	_refresh()


func _use_standard() -> void:
	_places = TouchLayout.STANDARD.duplicate(true)
	_standard = true
	_fit()
	_note.text = "These are the standard places. Save to keep them."


func _save_layout() -> void:
	if not settings.save_touch_layout({} if _standard else _places):
		_note.text = "Your layout could not be saved. Try again."
		return
	hide()
	closed.emit()


func _safe_bounds() -> Rect2:
	var to_local := get_global_transform_with_canvas().affine_inverse()
	return (to_local * SAFE_AREA.view_bounds(get_viewport())).intersection(Rect2(Vector2.ZERO, size))


func _fit() -> void:
	if not is_visible_in_tree():
		return
	_bounds = _safe_bounds()
	if not _bounds.has_area():
		return
	_pressed = ""
	_problem = ""
	_rects = TouchLayout.resolve(_places, _bounds)
	if _rects.is_empty():
		_rects = TouchLayout.rects(_places, _bounds)
	_fit_card()
	_refresh()


func _fit_card() -> void:
	_card.size = Vector2(minf(560.0, _bounds.size.x * 0.5), 0.0)
	_card.position = _bounds.get_center() - _card.size * 0.5


func _refresh() -> void:
	for control in _rects:
		var circle := _circles[control]
		circle.position = _rects[control].position
		circle.size = _rects[control].size
		circle.held = control == (_pressed if _trying else _selected)
		# The button under the finger passes over the others.
		circle.z_index = 1 if control == _pressed else 0
		circle.modulate = REFUSED if control == _pressed and not _problem.is_empty() else Color.WHITE
		circle.queue_redraw()
	queue_redraw()


## The parts of the screen the player cannot give to a button.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SCRIM)
	if not _bounds.has_area():
		return
	var scale_factor := TouchLayout.unit(_bounds)
	var bar := HotbarHUD.bar_rect(_bounds)
	draw_rect(bar, GUIDE, false, 1.5, true)
	_draw_caption(bar.get_center(), "Item bar", scale_factor)
	var gym_reset := _gym_reset()
	draw_arc(gym_reset.get_center(), gym_reset.size.x * 0.5, 0.0, TAU, 48, GUIDE, 1.5, true)
	_draw_caption(gym_reset.get_center() - Vector2(0.0, 9.0) * scale_factor, "Reset", scale_factor)
	_draw_caption(gym_reset.get_center() + Vector2(0.0, 9.0) * scale_factor, "(Gym)", scale_factor)
	_draw_caption(_bounds.position + _bounds.size * Vector2(0.17, 0.80), "The move stick appears", scale_factor)
	_draw_caption(_bounds.position + _bounds.size * Vector2(0.17, 0.80) + Vector2(0.0, 22.0) * scale_factor,
		"under your thumb", scale_factor)


func _draw_caption(center: Vector2, caption: String, scale_factor: float) -> void:
	var font := get_theme_default_font()
	var font_size := roundi(16.0 * scale_factor)
	var extent := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, center + Vector2(-extent.x * 0.5, extent.y * 0.3), caption,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(Circle.CREAM, 0.72))


func _build_card() -> void:
	_card = PanelContainer.new()
	_card.name = "TouchSetupCard"
	_card.theme_type_variation = &"PaperDialog"
	add_child(_card)
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override(&"separation", 10)
	_card.add_child(contents)
	_note = Label.new()
	_note.name = "TouchSetupNote"
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_note.accessibility_live = AccessibilityServer.LIVE_POLITE
	_note.add_theme_font_size_override(&"font_size", 18)
	# Room for two lines, so the card keeps its size as notes come and go.
	_note.custom_minimum_size.y = 54.0
	contents.add_child(_note)
	var actions := HFlowContainer.new()
	actions.alignment = FlowContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override(&"h_separation", 10)
	actions.add_theme_constant_override(&"v_separation", 8)
	contents.add_child(actions)
	_smaller = _action(actions, "SmallerButton", "Smaller", _resize_selected.bind(-SIZE_STEP))
	_bigger = _action(actions, "BiggerButton", "Bigger", _resize_selected.bind(SIZE_STEP))
	_reset = _action(actions, "ResetTouchButton", "Reset", _use_standard)
	_try = _action(actions, "TryTouchButton", "Try It", func() -> void: _set_trying(not _trying))
	_cancel = _action(actions, "CancelTouchButton", "Cancel", cancel)
	_save = _action(actions, "SaveTouchButton", "Save", _save_layout)


func _action(parent: Control, control_name: String, caption: String, pressed: Callable) -> Button:
	var button := Button.new()
	button.name = control_name
	button.text = caption
	button.custom_minimum_size = Vector2(156, 60)
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override(&"font_size", 18)
	parent.add_child(button)
	BUTTON_STYLE.apply(button, BUTTON_STYLE.Role.ACTION)
	button.pressed.connect(pressed)
	return button
