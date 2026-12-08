class_name BuildTouch
extends Node

## Arranging by touch. A tap picks something up; with something in hand a tap or
## a drag on it moves it, and it is set down only by the Place button, so a
## finger cannot drop things by accident. One finger elsewhere moves the view;
## two pinch to zoom, twist to turn and slide up or down to tilt.
##
## A held item stays on its spot in the room while the view moves under it.

const MenuTouchPointer := preload("res://ui/hud/menu_touch_pointer.gd")
## Travel that turns a tap into a drag, in screen pixels.
const SLOP := 12.0
## A drag starting this near the held item moves it.
const GRAB_RADIUS := 80.0

enum Drag { NONE, UNDECIDED, ITEM, VIEW }

var _view: BuildView
var _buttons := MenuTouchPointer.new()
var _button_finger := -1
## World fingers still down, by index.
var _fingers: Dictionary[int, Vector2] = {}
var _drag := Drag.NONE
var _start := Vector2.ZERO
## The held item's pointer minus the finger, so a drag does not jump.
var _offset := Vector2.ZERO
## Set while a second finger has been down, until all lift.
var _gesture := false
## Where in the room the held item is.
var _anchor := Vector3.ZERO
var _anchored := false


func setup(view: BuildView) -> void:
	_view = view


## Bring something new from the catalogue to the middle of the floor.
func present() -> void:
	var screen := get_viewport().get_visible_rect().size
	_move_item(Vector2(screen.x, screen.y - BuildView.BAR_HEIGHT) * 0.5)


func release() -> void:
	_fingers.clear()
	_drag = Drag.NONE
	_gesture = false
	if _button_finger != -1:
		_button_finger = -1
		_buttons.reset(get_viewport())


func stop() -> void:
	release()
	_anchored = false


func handle(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			_press(touch)
		else:
			_lift(touch)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _button_finger:
			_buttons.forward(get_viewport(), drag)
		elif _fingers.has(drag.index):
			_move(drag.index, drag.position)


## Keep the held item over its spot as the view moves.
func tick() -> void:
	var tool := _view.tool
	if tool == null or not tool.holding():
		_anchored = false
		return
	if _anchored and _view.using_touch():
		tool.point_at(_view.camera().unproject_position(_anchor))


func _press(touch: InputEventScreenTouch) -> void:
	if _view.over_buttons(touch.position):
		if _button_finger == -1:
			_button_finger = touch.index
			_buttons.forward(get_viewport(), touch)
		return
	if not _view.is_settled():
		return
	_fingers[touch.index] = touch.position
	if _fingers.size() > 1:
		_gesture = true
		_drag = Drag.NONE
		return
	_start = touch.position
	_drag = Drag.UNDECIDED


func _lift(touch: InputEventScreenTouch) -> void:
	if touch.index == _button_finger:
		_button_finger = -1
		_buttons.forward(get_viewport(), touch)
		return
	if not _fingers.erase(touch.index):
		return
	if _drag == Drag.UNDECIDED and not touch.canceled and not _gesture:
		_tap(touch.position)
	_drag = Drag.NONE
	if _fingers.is_empty():
		_gesture = false


func _tap(at: Vector2) -> void:
	var tool := _view.tool
	if tool == null:
		return
	if tool.holding():
		_move_item(at)
		return
	tool.point_at(at)
	tool.act()
	if tool.holding():
		_move_item(at)


func _move(index: int, to: Vector2) -> void:
	if _fingers.size() > 1:
		_two_fingers(index, to)
		return
	var from: Vector2 = _fingers[index]
	_fingers[index] = to
	if _gesture:
		return
	if _drag == Drag.UNDECIDED:
		if to.distance_to(_start) < SLOP:
			return
		_choose_drag()
		from = _start
	if _drag == Drag.ITEM:
		_move_item(to + _offset)
	elif _drag == Drag.VIEW:
		_view.pan_screen(from - to)


## Dragging the held item, or something not yet held, moves it. Anything else
## moves the view.
func _choose_drag() -> void:
	var tool := _view.tool
	_drag = Drag.VIEW
	if tool == null:
		return
	if not tool.holding():
		tool.point_at(_start)
		tool.act()
		if tool.holding():
			_move_item(_start)
			_offset = Vector2.ZERO
			_drag = Drag.ITEM
		return
	var item := tool.pointer()
	var near := _start.distance_to(item) <= GRAB_RADIUS or tool.touches_held(_start)
	if near:
		_offset = item - _start
		_drag = Drag.ITEM


func _two_fingers(index: int, to: Vector2) -> void:
	var other := Vector2.ZERO
	for key: int in _fingers:
		if key != index:
			other = _fingers[key]
			break
	var from: Vector2 = _fingers[index]
	_fingers[index] = to
	var before := from - other
	var after := to - other
	var middle := (to + other) * 0.5
	if before.length() > 1.0 and after.length() > 1.0:
		_view.zoom_by(before.length() / after.length(), middle)
		_view.turn(before.angle_to(after))
	# Both fingers sliding together tilts: each moves the middle by half.
	_view.orbit(Vector2(0.0, (to.y - from.y) * 0.5))


func _move_item(to: Vector2) -> void:
	var tool := _view.tool
	if tool == null or not tool.holding():
		return
	tool.point_at(to)
	tool.refresh()
	_anchor = tool.spot_under(to)
	_anchored = true
