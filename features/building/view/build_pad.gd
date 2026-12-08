class_name BuildPad
extends Node

## Arranging with a gamepad. The left stick moves a hand cursor that stands in
## for the mouse, and the view follows it at the edges. North with empty hands
## steps into the bar, where the sticks and D-pad move between its buttons.
##
## Stick positions are kept from the events themselves, so injected events
## behave like a real controller.

const DEADZONE := 0.25
const CURSOR_SPEED := 0.75 # Screen heights per second at full tilt.
## The view starts to follow inside this share of the screen from an edge.
const EDGE := 0.14
const ORBIT_SPEED := 280.0 # Mouse-drag pixels per second.
## A stick pushed this far steps once between buttons.
const STEP_AT := 0.6

## True while the sticks are choosing among the bar's buttons.
var browsing := false
var cursor := Vector2.ZERO

var _view: BuildView
var _axes: Dictionary[int, float] = {}
var _step := Vector2i.ZERO
var _focused: Button
var _marker: Control


func setup(view: BuildView) -> void:
	_view = view
	var layer := CanvasLayer.new()
	layer.layer = 23
	add_child(layer)
	_marker = Control.new()
	_marker.name = "HandCursor"
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.visible = false
	_marker.draw.connect(_draw_marker)
	layer.add_child(_marker)
	Input.joy_connection_changed.connect(func(_device: int, _connected: bool) -> void: release())


## Back to the middle of the floor, as on entering the view.
func centre() -> void:
	var screen := get_viewport().get_visible_rect().size
	cursor = Vector2(screen.x, screen.y - BuildView.BAR_HEIGHT) * 0.5


## Forget held sticks, so nothing drifts after a pause or a lost controller.
func release() -> void:
	_axes.clear()
	_step = Vector2i.ZERO


func stop() -> void:
	close_bar()
	release()
	_marker.visible = false


func handle(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		_axes[motion.axis] = motion.axis_value
		if browsing:
			_stick_step()
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		_press((event as InputEventJoypadButton).button_index)


## Called by the view each frame while it is settled overhead.
func tick(delta: float) -> void:
	var pad := _view.using_pad()
	if browsing and not pad:
		close_bar()
	_marker.visible = pad and not browsing and not _view.help_open()
	if not pad:
		return
	if not browsing:
		_move_cursor(delta)
		var look := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
		if not look.is_zero_approx():
			_view.orbit(look * ORBIT_SPEED * delta)
		var zoom := _trigger(JOY_AXIS_TRIGGER_LEFT) - _trigger(JOY_AXIS_TRIGGER_RIGHT)
		if not is_zero_approx(zoom):
			_view.zoom_by(exp(zoom * BuildView.KEY_ZOOM_RATE * delta), cursor)
	_marker.position = cursor
	_marker.queue_redraw()


func open_bar() -> void:
	var buttons := _view.bar_buttons()
	if buttons.is_empty():
		return
	browsing = true
	_step = Vector2i.ZERO
	var cards := buttons.filter(func(each: Button) -> bool: return each.has_meta(&"card"))
	_focus(buttons[0] if cards.is_empty() else cards[0])


func close_bar() -> void:
	if not browsing:
		return
	browsing = false
	if is_instance_valid(_focused):
		_focused.release_focus()
		_focused.focus_mode = Control.FOCUS_NONE
	_focused = null


func _press(button: JoyButton) -> void:
	if button == JOY_BUTTON_START:
		_view.toggle_help()
		return
	if _view.help_open():
		if button == JOY_BUTTON_B:
			_view.toggle_help()
		return
	if browsing:
		_bar_press(button)
		return
	var tool := _view.tool
	var holding := tool != null and tool.holding()
	match button:
		JOY_BUTTON_A:
			if tool != null and _view.is_settled():
				tool.act()
		JOY_BUTTON_B:
			if holding:
				tool.cancel()
			else:
				_view.leave()
		JOY_BUTTON_X:
			if holding:
				tool.remove_held()
			elif tool != null:
				tool.copy(tool.hovered)
		JOY_BUTTON_Y:
			if holding:
				tool.next_finish()
			else:
				open_bar()
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			var way := -1 if button == JOY_BUTTON_LEFT_SHOULDER else 1
			if holding:
				tool.turn(way)
			else:
				_view.turn(way * BuildView.KEY_TURN)
		JOY_BUTTON_DPAD_LEFT:
			if tool != null:
				tool.undo()
		JOY_BUTTON_DPAD_RIGHT:
			if tool != null:
				tool.redo()
		JOY_BUTTON_DPAD_UP:
			_view.set_walls(_view.walls + 1)
		JOY_BUTTON_DPAD_DOWN:
			_view.set_walls(_view.walls - 1)
		JOY_BUTTON_LEFT_STICK:
			if holding:
				tool.toggle_grid()
		JOY_BUTTON_RIGHT_STICK:
			_view.toggle_top_down()
		JOY_BUTTON_BACK:
			if tool != null:
				tool.toggle_inside()


func _bar_press(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_B, JOY_BUTTON_Y:
			close_bar()
		JOY_BUTTON_A:
			var chosen := _focused
			if not is_instance_valid(chosen) or chosen.disabled:
				return
			if chosen.toggle_mode:
				chosen.button_pressed = true if chosen.has_meta(&"tab") else not chosen.button_pressed
			chosen.pressed.emit()
			if _view.tool != null and _view.tool.holding():
				close_bar()
		JOY_BUTTON_LEFT_SHOULDER:
			_change_tab(-1)
		JOY_BUTTON_RIGHT_SHOULDER:
			_change_tab(1)
		JOY_BUTTON_DPAD_LEFT:
			_move_focus(Vector2.LEFT)
		JOY_BUTTON_DPAD_RIGHT:
			_move_focus(Vector2.RIGHT)
		JOY_BUTTON_DPAD_UP:
			_move_focus(Vector2.UP)
		JOY_BUTTON_DPAD_DOWN:
			_move_focus(Vector2.DOWN)


func _change_tab(way: int) -> void:
	var tabs := _view.bar_buttons().filter(func(each: Button) -> bool: return each.has_meta(&"tab"))
	if tabs.is_empty():
		return
	var current := 0
	for index in tabs.size():
		if (tabs[index] as Button).button_pressed:
			current = index
	var next: Button = tabs[wrapi(current + way, 0, tabs.size())]
	next.pressed.emit()
	var cards := _view.bar_buttons().filter(func(each: Button) -> bool: return each.has_meta(&"card"))
	_focus(next if cards.is_empty() else cards[0])


## The nearest button that way, preferring ones in line with the current one.
func _move_focus(way: Vector2) -> void:
	if not is_instance_valid(_focused):
		open_bar()
		return
	var from := _focused.get_global_rect().get_center()
	var best: Button = null
	var best_cost := INF
	for button: Button in _view.bar_buttons():
		var offset := button.get_global_rect().get_center() - from
		var along := offset.dot(way)
		if button == _focused or along <= 4.0:
			continue
		var cost := along + absf(offset.cross(way)) * 3.0
		if cost < best_cost:
			best_cost = cost
			best = button
	if best != null:
		_focus(best)


func _focus(button: Button) -> void:
	if is_instance_valid(_focused):
		_focused.focus_mode = Control.FOCUS_NONE
	_focused = button
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color("e0457b")
	ring.set_border_width_all(5)
	ring.set_corner_radius_all(12)
	button.add_theme_stylebox_override("focus", ring)
	button.focus_mode = Control.FOCUS_ALL
	button.grab_focus()


## One step each time the left stick is pushed out from the middle.
func _stick_step() -> void:
	var stick := Vector2(_axes.get(JOY_AXIS_LEFT_X, 0.0), _axes.get(JOY_AXIS_LEFT_Y, 0.0))
	var step := Vector2i.ZERO
	if stick.length() >= STEP_AT:
		step = Vector2i(roundi(signf(stick.x)), 0) if absf(stick.x) > absf(stick.y) \
				else Vector2i(0, roundi(signf(stick.y)))
	elif stick.length() > DEADZONE:
		return
	if step != _step:
		_step = step
		if step != Vector2i.ZERO:
			_move_focus(Vector2(step))


func _move_cursor(delta: float) -> void:
	var move := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	var screen := get_viewport().get_visible_rect().size
	var floor_area := Rect2(Vector2.ZERO, Vector2(screen.x, screen.y - BuildView.BAR_HEIGHT))
	var inner := floor_area.grow(-screen.y * EDGE)
	var travel := move * CURSOR_SPEED * screen.y * delta
	var next := cursor + travel
	# Past the inner box the view moves instead of the cursor.
	var held := next.clamp(inner.position.min(cursor), inner.end.max(cursor))
	if not (next - held).is_zero_approx():
		_view.pan_screen(next - held)
	cursor = held
	if _view.tool != null:
		_view.tool.point_at(cursor)


func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	var stick := Vector2(_axes.get(x, 0.0), _axes.get(y, 0.0))
	var length := stick.length()
	if length <= DEADZONE:
		return Vector2.ZERO
	# Gentle near the middle for fine placing, full speed at the rim.
	var strength := minf((length - DEADZONE) / (1.0 - DEADZONE), 1.0)
	return stick / length * strength * strength


func _trigger(axis: JoyAxis) -> float:
	var value: float = _axes.get(axis, 0.0)
	return 0.0 if value <= DEADZONE else value


## A ring with a dot, readable on grass and floorboards alike. While holding,
## only the dot, so the ring does not hide a small item.
func _draw_marker() -> void:
	if _view.tool != null and _view.tool.holding():
		_marker.draw_circle(Vector2.ZERO, 4.5, Color("3a2417"))
		_marker.draw_circle(Vector2.ZERO, 3.0, Color("fff6e4"))
		return
	_marker.draw_arc(Vector2.ZERO, 14.0, 0.0, TAU, 32, Color("3a2417"), 6.0, true)
	_marker.draw_arc(Vector2.ZERO, 14.0, 0.0, TAU, 32, Color("fff6e4"), 3.0, true)
	_marker.draw_circle(Vector2.ZERO, 3.5, Color("e0457b"))
