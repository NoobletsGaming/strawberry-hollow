class_name CharacterPracticeTouchControls
extends Control

## Game-owned touch adapter for the reusable Chibi player.

const SAFE_AREA := preload("res://ui/layout/safe_area.gd")
const TouchLayout := preload("res://settings/touch_layout.gd")
const INK := Color("302b3d")
const CREAM := Color("fff8ee")
const MINT := Color("a6dbc7")
const PEACH := Color("f3bd91")
const LAVENDER := Color("c8b6df")

const MOVE_REACH := 62.0
const STICK_DIAMETER := 106.0

enum Role { NONE, MOVE, LOOK, JUMP, SLIDE, RESET, PAUSE, GRIP, PICKUP, HOTBAR }

## The buttons a saved touch layout places, by their name in it.
const LAYOUT_NAMES := {
	Role.JUMP: "jump", Role.SLIDE: "slide", Role.GRIP: "grip", Role.PICKUP: "pickup", Role.PAUSE: "pause",
}

## The buttons moved, because the screen or the player's touch layout changed.
signal layout_changed
signal move_changed(direction: Vector2)
signal look_delta(pixel_delta: Vector2)
signal jump_changed(pressed: bool)
signal slide_changed(pressed: bool)
signal grip_changed(pressed: bool)
signal reset_pressed
signal pause_pressed
signal pickup_pressed
signal hotbar_pressed(slot: int)

var _touch_enabled := false
var _grip_enabled := false
var _pickup_available := false
var _hotbar_slot_at: Callable
var _bounds := Rect2()
var _layout_scale := 1.0
## Places from the player's touch layout; empty while the standard ones are used.
var _places: Dictionary[String, Rect2] = {}
var _settings: Node
var _owners: Dictionary[int, int] = {}
var _touch_origins: Dictionary[int, Vector2] = {}
var _touch_positions: Dictionary[int, Vector2] = {}
var _move_index := -1
var _look_index := -1
var _jump_index := -1
var _slide_index := -1
var _grip_index := -1
var _move_origin := Vector2.ZERO
var _move_offset := Vector2.ZERO


func _ready() -> void:
	anchors_preset = Control.PRESET_FULL_RECT
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	get_viewport().size_changed.connect(_layout)
	SAFE_AREA.watch(self, _layout)
	_settings = get_node_or_null(^"/root/GameSettings")
	if _settings != null:
		_settings.setting_changed.connect(_on_setting_changed)
	_layout()


func set_touch_enabled(enabled: bool) -> void:
	if _touch_enabled == enabled:
		return
	_touch_enabled = enabled
	if not enabled:
		_reset_touches()
	visible = enabled
	queue_redraw()


func is_touch_enabled() -> bool:
	return _touch_enabled


func set_grip_enabled(enabled: bool) -> void:
	if _grip_enabled == enabled:
		return
	_grip_enabled = enabled
	if not _grip_enabled and _grip_index >= 0:
		_owners.erase(_grip_index)
		_touch_origins.erase(_grip_index)
		_touch_positions.erase(_grip_index)
		_grip_index = -1
		grip_changed.emit(false)
	queue_redraw()


func is_grip_enabled() -> bool:
	return _grip_enabled


## Show the pickup action only while an item is reachable.
func set_pickup_available(available: bool) -> void:
	_pickup_available = available
	queue_redraw()


## Route shortcut touches before the look region consumes them.
func bind_hotbar(slot_at: Callable) -> void:
	_hotbar_slot_at = slot_at


func active_touch_count() -> int:
	return _owners.size()


func _layout() -> void:
	_bounds = SAFE_AREA.view_bounds(get_viewport())
	_layout_scale = TouchLayout.unit(_bounds)
	var saved: Dictionary = _settings.get_touch_layout() if _settings != null else {}
	_places = TouchLayout.resolve(saved, _bounds)
	queue_redraw()
	layout_changed.emit()


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	if key == &"touch_layout":
		_reset_touches()
		_layout()


## Where the player put Expressions, or an empty rect for its standard place.
func expressions_rect() -> Rect2:
	return _places.get("expressions", Rect2())


func _input(event: InputEvent) -> void:
	if not _touch_enabled:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		var was_owned := _owners.has(touch.index)
		if touch.pressed:
			_begin_touch(touch.index, touch.position)
		else:
			_end_touch(touch.index, touch.position, touch.canceled)
		if was_owned or _owners.has(touch.index):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_drag_touch(drag.index, drag.position, drag.screen_relative)
		if _owners.has(drag.index):
			get_viewport().set_input_as_handled()


func _begin_touch(index: int, point: Vector2) -> void:
	if not _bounds.has_point(point) or _owners.has(index):
		return
	if _hotbar_slot_at.is_valid():
		var slot := int(_hotbar_slot_at.call(point))
		if slot >= 0:
			_owners[index] = Role.HOTBAR
			hotbar_pressed.emit(slot)
			return
	var role := _role_at(point)
	if role == Role.NONE:
		return
	if role == Role.MOVE and _move_index >= 0:
		return
	if role == Role.LOOK and _look_index >= 0:
		return
	if role == Role.JUMP and _jump_index >= 0:
		return
	if role == Role.SLIDE and _slide_index >= 0:
		return
	if role == Role.GRIP and (_grip_index >= 0 or not _grip_enabled):
		return
	_owners[index] = role
	_touch_origins[index] = point
	_touch_positions[index] = point
	match role:
		Role.MOVE:
			_move_index = index
			_move_origin = point
			_move_offset = Vector2.ZERO
			move_changed.emit(Vector2.ZERO)
		Role.LOOK:
			_look_index = index
		Role.JUMP:
			_jump_index = index
			jump_changed.emit(true)
		Role.SLIDE:
			_slide_index = index
			slide_changed.emit(true)
		Role.GRIP:
			_grip_index = index
			grip_changed.emit(true)
		Role.PICKUP:
			pickup_pressed.emit()
		Role.RESET:
			reset_pressed.emit()
		Role.PAUSE:
			pause_pressed.emit()
	queue_redraw()


func _drag_touch(index: int, point: Vector2, screen_relative: Vector2) -> void:
	if not _owners.has(index):
		return
	var role: int = _owners[index]
	_touch_positions[index] = point
	match role:
		Role.MOVE:
			var reach := MOVE_REACH * _layout_scale
			_move_offset = (point - _move_origin).limit_length(reach)
			var normalized := _move_offset / maxf(reach, 1.0)
			move_changed.emit(normalized.limit_length(1.0))
		Role.LOOK:
			look_delta.emit(screen_relative)
	queue_redraw()


func _end_touch(index: int, point: Vector2, canceled: bool) -> void:
	if not _owners.has(index):
		return
	var role: int = _owners[index]
	_owners.erase(index)
	_touch_origins.erase(index)
	_touch_positions.erase(index)
	match role:
		Role.MOVE:
			_move_index = -1
			_move_offset = Vector2.ZERO
			move_changed.emit(Vector2.ZERO)
		Role.LOOK:
			_look_index = -1
		Role.JUMP:
			_jump_index = -1
			jump_changed.emit(false)
		Role.SLIDE:
			_slide_index = -1
			slide_changed.emit(false)
		Role.GRIP:
			_grip_index = -1
			grip_changed.emit(false)
	queue_redraw()


func _role_at(point: Vector2) -> int:
	if _button_has_point(Role.PAUSE, point):
		return Role.PAUSE
	if _button_has_point(Role.JUMP, point):
		return Role.JUMP
	if _button_has_point(Role.SLIDE, point):
		return Role.SLIDE
	if _pickup_available and _button_has_point(Role.PICKUP, point):
		return Role.PICKUP
	if _grip_enabled and _button_has_point(Role.GRIP, point):
		return Role.GRIP
	if _button_has_point(Role.RESET, point):
		return Role.RESET
	if point.x < _bounds.position.x + _bounds.size.x * 0.43 \
			and point.y > _bounds.position.y + _bounds.size.y * 0.42:
		return Role.MOVE if _move_index < 0 else Role.NONE
	if point.x >= _bounds.position.x + _bounds.size.x * 0.43:
		return Role.LOOK if _look_index < 0 else Role.NONE
	return Role.NONE


func _button_has_point(role: int, point: Vector2) -> bool:
	var rect := _button_rect(role)
	if _places.is_empty() or role == Role.RESET:
		return rect.has_point(point)
	# Buttons the player moved can be close neighbours, so only the circle counts.
	return rect.get_center().distance_to(point) <= (rect.size.x + TouchLayout.GAP * _layout_scale) * 0.5


func _button_center(role: int) -> Vector2:
	if _places.has(LAYOUT_NAMES.get(role, "")):
		return _places[LAYOUT_NAMES[role]].get_center()
	var corner := _bounds.end
	match role:
		Role.JUMP:
			return corner + Vector2(-82.0, -80.0) * _layout_scale
		Role.SLIDE:
			return corner + Vector2(-192.0, -76.0) * _layout_scale
		Role.GRIP:
			return corner + Vector2(-82.0, -182.0) * _layout_scale
		Role.PICKUP:
			return corner + Vector2(-82.0, -284.0) * _layout_scale
		Role.RESET:
			return _bounds.position + Vector2(52.0, 52.0) * _layout_scale
		Role.PAUSE:
			return Vector2(corner.x, _bounds.position.y) + Vector2(-52.0, 52.0) * _layout_scale
	return Vector2.ZERO


func _button_diameter(role: int) -> float:
	if _places.has(LAYOUT_NAMES.get(role, "")):
		return _places[LAYOUT_NAMES[role]].size.x
	return (96.0 if role == Role.JUMP else 78.0 if role in [Role.SLIDE, Role.GRIP, Role.PICKUP] else 96.0) * _layout_scale


func _button_rect(role: int) -> Rect2:
	var diameter := _button_diameter(role)
	return Rect2(_button_center(role) - Vector2.ONE * diameter * 0.5, Vector2.ONE * diameter)


func _reset_touches() -> void:
	for role: int in _owners.values():
		if role == Role.MOVE:
			move_changed.emit(Vector2.ZERO)
		elif role == Role.JUMP:
			jump_changed.emit(false)
		elif role == Role.SLIDE:
			slide_changed.emit(false)
		elif role == Role.GRIP:
			grip_changed.emit(false)
	_owners.clear()
	_touch_origins.clear()
	_touch_positions.clear()
	_move_index = -1
	_look_index = -1
	_jump_index = -1
	_slide_index = -1
	_grip_index = -1
	_move_offset = Vector2.ZERO
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_reset_touches()


func _draw() -> void:
	if not _touch_enabled or not _bounds.has_area():
		return
	var move_center := _move_origin if _move_index >= 0 else (
		_bounds.position + Vector2(112.0, _bounds.size.y - 112.0) * _layout_scale
	)
	_draw_circle_control(move_center, STICK_DIAMETER * _layout_scale, MINT,
		_move_index >= 0, "MOVE")
	if _move_index >= 0:
		var knob_center := move_center + _move_offset
		draw_circle(knob_center, 18.0 * _layout_scale, Color(MINT, 0.72), true, -1.0, true)
		draw_arc(knob_center, 18.0 * _layout_scale, 0.0, TAU, 32,
			Color(CREAM, 0.90), 1.5, true)
	var look_label := "DRAG TO LOOK"
	var look_pos := Vector2(_bounds.position.x + _bounds.size.x * 0.55,
		_bounds.end.y - 20.0 * _layout_scale)
	draw_string(ThemeDB.fallback_font, look_pos, look_label,
		HORIZONTAL_ALIGNMENT_CENTER, _bounds.size.x * 0.30, 19 * _layout_scale,
		Color(CREAM, 0.64))
	_draw_circle_control(_button_center(Role.RESET), _button_diameter(Role.RESET), PEACH,
		false, "RESET")
	_draw_circle_control(_button_center(Role.PAUSE), _button_diameter(Role.PAUSE), LAVENDER,
		false, "PAUSE")
	if _pickup_available:
		_draw_circle_control(_button_center(Role.PICKUP), _button_diameter(Role.PICKUP), PEACH,
			false, "PICK UP")
	if _grip_enabled:
		_draw_circle_control(_button_center(Role.GRIP), _button_diameter(Role.GRIP), PEACH,
			_grip_index >= 0, "GRIP")
	_draw_circle_control(_button_center(Role.SLIDE), _button_diameter(Role.SLIDE), LAVENDER,
		_slide_index >= 0, "SLIDE")
	_draw_circle_control(_button_center(Role.JUMP), _button_diameter(Role.JUMP), MINT,
		_jump_index >= 0, "JUMP")


func _draw_circle_control(center: Vector2, diameter: float, accent: Color,
		held: bool, caption: String) -> void:
	var radius := diameter * 0.5 - 2.0
	var fill := Color(INK, 0.42 if not held else 0.76)
	draw_circle(center + Vector2(0.0, 1.5), radius + 1.0, Color(INK, 0.26), true, -1.0, true)
	draw_circle(center, radius, fill, true, -1.0, true)
	draw_arc(center, radius, 0.0, TAU, 48, Color(CREAM, 0.72), 1.5, true)
	if held:
		draw_arc(center, radius - 4.0, 0.0, TAU, 40, Color(accent, 0.92), 2.0, true)
	var font := ThemeDB.fallback_font
	var font_size := roundi((15.0 if caption == "PICK UP" else 20.0) * _layout_scale)
	var text_size := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	if not _places.is_empty() and text_size.x > diameter * 0.78:
		font_size = maxi(floori(font_size * diameter * 0.78 / text_size.x), 8)
		text_size = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, center + Vector2(-text_size.x * 0.5, text_size.y * 0.34), caption,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, CREAM)
