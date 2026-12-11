class_name ChibiInput
extends Node

signal diagnostic_action(action: StringName, direction: StringName)
signal camera_zoom_requested(direction: float)

## Aggregates keyboard, mouse, gamepad, and Touch HUD inputs
## into a single clean per-frame interface.

@export var mouse_sensitivity: float = 0.0028
@export var gamepad_look_sensitivity: float = 2.4
@export var touch_look_sensitivity: float = 0.0055

var move_vec: Vector2 = Vector2.ZERO
var look_delta: Vector2 = Vector2.ZERO

var jump_just_pressed: bool = false
var jump_held: bool = false
var slide_just_pressed: bool = false
var slide_held: bool = false
var slide_just_released: bool = false
var pickup_just_pressed: bool = false
var rise_held: bool = false
var dive_held: bool = false
var sprint_held: bool = false

var _mouse_accum: Vector2 = Vector2.ZERO
var _touch_move: Vector2 = Vector2.ZERO
var _touch_look_accum: Vector2 = Vector2.ZERO
var _touch_jump_held: bool = false
var _touch_jump_queued: bool = false
var _touch_slide_held: bool = false
var _touch_slide_queued: bool = false
var _touch_slide_released_queued: bool = false
var _touch_pickup_queued: bool = false
var _touch_active: bool = false
var _menu_open: bool = false
var _pointer_held := false
var _adaptive_facing_enabled := false
var _adaptive_facing_held := false
var _adaptive_facing_release_guarded := false
var _right_mouse_down := false
var _held_at_resume: Array[StringName] = []
var _guarded_movement_actions: Array[StringName] = []
var _gameplay_input_suppressed := false
var _ignore_gamepad_look_until_neutral := false
var _camera_sensitivity: float = 1.0
var _invert_y: bool = false
var _last_diagnostic_movement: StringName = &""
var _last_diagnostic_sprint_held := false


func _ready() -> void:
	add_to_group(&"chibi_input")
	_update_mouse_mode()
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null:
		set_camera_settings(float(settings.get("sensitivity")), bool(settings.get("invert_y")))


func set_camera_settings(sensitivity: float, invert_y: bool) -> void:
	_camera_sensitivity = clampf(sensitivity, 0.5, 2.0)
	_invert_y = invert_y


func set_touch_mode(enabled: bool) -> void:
	_touch_active = enabled
	_update_mouse_mode()


func set_menu_open(open: bool) -> void:
	if _menu_open and not open:
		# A keyboard or gamepad button that closed the menu belongs to that menu.
		_held_at_resume.clear()
		for action in [&"jump", &"slide_roll", &"pick_up", &"sprint"]:
			if Input.is_action_pressed(action):
				_held_at_resume.append(action)
	_menu_open = open
	_pointer_held = false
	_mouse_accum = Vector2.ZERO
	if open:
		guard_adaptive_facing_until_released()
	else:
		_reconcile_adaptive_facing_after_pause()
	_update_mouse_mode()


## Enables the course-only, presentation-only camera-facing request. A button
## already held on entry must be released before it can request facing.
func set_adaptive_facing_enabled(enabled: bool) -> void:
	if _adaptive_facing_enabled == enabled:
		if enabled and (_right_mouse_down or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
			guard_adaptive_facing_until_released()
		return
	_adaptive_facing_enabled = enabled
	_adaptive_facing_held = false
	if _right_mouse_down or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_adaptive_facing_release_guarded = true
	elif not enabled:
		_adaptive_facing_release_guarded = false


## Clears the current facing request and blocks a button held across reset or
## resume until its physical release is observed.
func guard_adaptive_facing_until_released() -> void:
	_adaptive_facing_held = false
	_adaptive_facing_release_guarded = _right_mouse_down \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)


func is_adaptive_facing_active() -> bool:
	return _adaptive_facing_enabled and _adaptive_facing_held \
		and not _adaptive_facing_release_guarded and not _menu_open \
		and not _gameplay_input_suppressed


func is_adaptive_facing_release_guarded() -> bool:
	return _adaptive_facing_release_guarded


## Rooftop's covered Atlas load briefly blocks all gameplay input. On release,
## keep device actions that were held behind the cover blocked until released.
func set_gameplay_input_suppressed(suppressed: bool) -> void:
	if _gameplay_input_suppressed == suppressed:
		return
	_gameplay_input_suppressed = suppressed
	clear_touch_input()
	_mouse_accum = Vector2.ZERO
	if suppressed:
		guard_adaptive_facing_until_released()
	else:
		_reconcile_adaptive_facing_after_pause()
	_held_at_resume.clear()
	_guarded_movement_actions.clear()
	if not suppressed:
		# Alt may have been released while a modal had runner input suspended.
		# Reconcile its pointer hold from the current device state on resume.
		_pointer_held = Input.is_key_pressed(KEY_ALT) and not _menu_open
		for action: StringName in [
			&"move_left", &"move_right", &"move_forward", &"move_back",
			&"jump", &"slide_roll", &"pick_up", &"sprint",
		]:
			if Input.is_action_pressed(action):
				if action in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
					_guarded_movement_actions.append(action)
				else:
					_held_at_resume.append(action)
	_update_mouse_mode()


## Clear the current view delta and ignore a held right stick until it returns
## to neutral. Scene-local resets can use this without changing normal input.
func guard_current_look_until_released() -> void:
	_mouse_accum = Vector2.ZERO
	_touch_look_accum = Vector2.ZERO
	look_delta = Vector2.ZERO
	_ignore_gamepad_look_until_neutral = true


func is_menu_open() -> bool:
	return _menu_open


func _update_mouse_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _menu_open or _touch_active or _pointer_held \
		or OS.has_feature("mobile") else Input.MOUSE_MODE_CAPTURED


func clear_touch_input() -> void:
	_touch_move = Vector2.ZERO
	_touch_look_accum = Vector2.ZERO
	_touch_jump_held = false
	_touch_jump_queued = false
	_touch_slide_held = false
	_touch_slide_queued = false
	_touch_slide_released_queued = false
	_touch_pickup_queued = false
	move_vec = Vector2.ZERO
	look_delta = Vector2.ZERO
	jump_just_pressed = false
	jump_held = false
	slide_just_pressed = false
	slide_held = false
	slide_just_released = false
	pickup_just_pressed = false
	rise_held = false
	dive_held = false
	sprint_held = false


func set_touch_move(vec: Vector2) -> void:
	if _gameplay_input_suppressed:
		return
	_touch_move = vec


func add_touch_look(delta_px: Vector2) -> void:
	if _gameplay_input_suppressed:
		return
	_touch_look_accum += delta_px * touch_look_sensitivity


func set_touch_jump(pressed: bool, canceled: bool = false) -> void:
	if _gameplay_input_suppressed:
		return
	if canceled:
		_touch_jump_queued = false
	elif pressed and not _touch_jump_held:
		_touch_jump_queued = true
	_touch_jump_held = pressed


func set_touch_slide(pressed: bool, canceled: bool = false) -> void:
	if _gameplay_input_suppressed:
		return
	if canceled:
		_touch_slide_queued = false
	if pressed and not _touch_slide_held:
		_touch_slide_queued = true
	elif not pressed and _touch_slide_held:
		_touch_slide_released_queued = true
	_touch_slide_held = pressed


func trigger_touch_pickup() -> void:
	if _gameplay_input_suppressed:
		return
	_touch_pickup_queued = true


func cancel_touch_pickup() -> void:
	_touch_pickup_queued = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		guard_adaptive_facing_until_released()
		return
	if what == NOTIFICATION_UNPAUSED:
		_reconcile_adaptive_facing_after_pause()
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		var facing_was_held := _adaptive_facing_held or _right_mouse_down \
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		_adaptive_facing_held = false
		_adaptive_facing_release_guarded = facing_was_held
		_right_mouse_down = false
		if _pointer_held:
			_pointer_held = false
			_mouse_accum = Vector2.ZERO
			_update_mouse_mode()


func _reconcile_adaptive_facing_after_pause() -> void:
	# Input events can be missed while this node is paused. Read the device state
	# on resume so a release during the pause does not leave stale RMB held.
	_right_mouse_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	_adaptive_facing_held = false
	_adaptive_facing_release_guarded = _right_mouse_down


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_right_mouse_down = event.pressed
		if not event.pressed:
			_adaptive_facing_held = false
			_adaptive_facing_release_guarded = false
		elif _adaptive_facing_enabled and not _adaptive_facing_release_guarded \
			and not _menu_open and not _gameplay_input_suppressed:
			_adaptive_facing_held = true
	if _gameplay_input_suppressed:
		return
	if event is InputEventKey and event.keycode == KEY_ALT and not event.echo and not _menu_open:
		_pointer_held = event.pressed
		_mouse_accum = Vector2.ZERO
		_update_mouse_mode()
	if not _menu_open and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse_accum += event.relative * mouse_sensitivity


func _unhandled_input(event: InputEvent) -> void:
	if _gameplay_input_suppressed:
		return
	if event is InputEventMouseButton and event.pressed:
		var zoom_direction := 0.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_direction = -1.0
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_direction = 1.0
		if not is_zero_approx(zoom_direction) and _can_receive_gameplay_zoom():
			# Treat each wheel event as at most one signed step. This accepts both
			# ordinary wheel clicks and fractional high-resolution mouse events.
			var zoom_amount := clampf(absf(event.factor), 0.0, 1.0)
			if is_zero_approx(zoom_amount):
				zoom_amount = 1.0
			camera_zoom_requested.emit(zoom_direction * zoom_amount)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _menu_open and not _touch_active and not _pointer_held and not OS.has_feature("mobile"):
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _can_receive_gameplay_zoom() -> bool:
	return not _menu_open \
		and not _touch_active \
		and not _pointer_held \
		and not OS.has_feature("mobile") \
		and (DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)


func poll(delta: float) -> void:
	if _adaptive_facing_release_guarded and not _right_mouse_down \
		and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_adaptive_facing_release_guarded = false
	if _gameplay_input_suppressed:
		clear_touch_input()
		_mouse_accum = Vector2.ZERO
		_held_at_resume.clear()
		return
	# A direction held through the covered reveal remains ignored only until
	# the player releases it. Keep pruning after the guard has lifted as well.
	_guarded_movement_actions = _guarded_movement_actions.filter(Input.is_action_pressed)
	var kb_move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if &"move_left" in _guarded_movement_actions:
		kb_move.x = maxf(kb_move.x, 0.0)
	if &"move_right" in _guarded_movement_actions:
		kb_move.x = minf(kb_move.x, 0.0)
	if &"move_forward" in _guarded_movement_actions:
		kb_move.y = maxf(kb_move.y, 0.0)
	if &"move_back" in _guarded_movement_actions:
		kb_move.y = minf(kb_move.y, 0.0)
	# Both movement sources use +X right and +Y down.
	var combined := kb_move + _touch_move
	if combined.length() > 1.0:
		combined = combined.normalized()
	move_vec = combined
	var diagnostics_observed := diagnostic_action.has_connections()
	if diagnostics_observed and not _menu_open:
		var movement_label := _diagnostic_movement_label(move_vec)
		if movement_label != _last_diagnostic_movement:
			if _last_diagnostic_movement.is_empty():
				if not movement_label.is_empty():
					diagnostic_action.emit(&"movement_started", movement_label)
			elif movement_label.is_empty():
				diagnostic_action.emit(&"movement_stopped", &"")
			else:
				diagnostic_action.emit(&"movement_direction_changed", movement_label)
			_last_diagnostic_movement = movement_label
	elif diagnostics_observed:
		_last_diagnostic_movement = &""

	var gp_look := Vector2(
		Input.get_joy_axis(0, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	)
	if gp_look.length() < 0.16:
		gp_look = Vector2.ZERO
		_ignore_gamepad_look_until_neutral = false
	elif _ignore_gamepad_look_until_neutral:
		gp_look = Vector2.ZERO
	look_delta = (_mouse_accum + _touch_look_accum + gp_look * gamepad_look_sensitivity * delta) * _camera_sensitivity
	if _invert_y:
		look_delta.y = -look_delta.y
	_mouse_accum = Vector2.ZERO
	_touch_look_accum = Vector2.ZERO

	var device_jump := &"jump" not in _held_at_resume
	var device_slide := &"slide_roll" not in _held_at_resume
	var device_pickup := &"pick_up" not in _held_at_resume
	var device_sprint := &"sprint" not in _held_at_resume
	jump_just_pressed = (device_jump and Input.is_action_just_pressed("jump")) or _touch_jump_queued
	jump_held = (device_jump and Input.is_action_pressed("jump")) or _touch_jump_held
	slide_just_pressed = (device_slide and Input.is_action_just_pressed("slide_roll")) or _touch_slide_queued
	slide_held = (device_slide and Input.is_action_pressed("slide_roll")) or _touch_slide_held
	slide_just_released = (device_slide and Input.is_action_just_released("slide_roll")) or _touch_slide_released_queued
	pickup_just_pressed = (device_pickup and Input.is_action_just_pressed("pick_up")) or _touch_pickup_queued
	sprint_held = not _menu_open and device_sprint and Input.is_action_pressed("sprint")
	if diagnostics_observed:
		if not _menu_open:
			if jump_just_pressed:
				diagnostic_action.emit(&"jump", &"")
			if slide_just_pressed:
				diagnostic_action.emit(&"slide_roll", &"")
			elif slide_just_released:
				diagnostic_action.emit(&"slide_released", &"")
			if pickup_just_pressed:
				diagnostic_action.emit(&"pick_up", &"")
		if sprint_held != _last_diagnostic_sprint_held:
			diagnostic_action.emit(&"sprint_started" if sprint_held else &"sprint_stopped", &"")
			_last_diagnostic_sprint_held = sprint_held
	if not _held_at_resume.is_empty():
		_held_at_resume = _held_at_resume.filter(Input.is_action_pressed)

	rise_held = jump_held
	dive_held = slide_held

	_touch_jump_queued = false
	_touch_slide_queued = false
	_touch_slide_released_queued = false
	_touch_pickup_queued = false


func _diagnostic_movement_label(direction: Vector2) -> StringName:
	if direction.length_squared() < 0.04:
		return &""
	var horizontal := "right" if direction.x > 0.35 else ("left" if direction.x < -0.35 else "")
	var vertical := "back" if direction.y > 0.35 else ("forward" if direction.y < -0.35 else "")
	if not horizontal.is_empty() and not vertical.is_empty():
		return StringName(vertical + "_" + horizontal)
	if not horizontal.is_empty():
		return StringName(horizontal)
	return StringName(vertical)
