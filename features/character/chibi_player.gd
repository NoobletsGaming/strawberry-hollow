class_name ChibiPlayer
extends Node3D

## Optional local input and camera wrapper for a bare Chibi actor.
## The actor owns movement; this wrapper samples local controls and presents a view.

const WALK_JOG_RATIO := 1.8 / 4.8
const LOOK_SENSITIVITY := 0.0035
const STICK_LOOK_SPEED := 2.5
const CAMERA_ZOOM_MIN := 2.4
const CAMERA_ZOOM_MAX := 9.5
const CAMERA_ZOOM_STEP := 0.65
const PAN_ZOOM_METERS_PER_UNIT := 0.16
const LOCAL_OWNER_META := &"_sh_chibi_player_local_owner"

@onready var chibi: ShCharacter3D = $Chibi
@onready var camera_rig: Node3D = $CameraRig
@onready var camera_arm: SpringArm3D = $CameraRig/SpringArm3D
@onready var camera: Camera3D = $CameraRig/SpringArm3D/Camera3D

## Disable in a host adapter that simulates touch on a desktop viewport.
@export var capture_pointer_on_ready := true

var _spawn_pose := Transform3D.IDENTITY
var _camera_yaw := 0.0
var _movement_yaw := 0.0
var _camera_pitch := -0.28
var _mouse_look_held := false
var _returning_camera := false
var _alt_pointer_held := false
var _desktop_mouse_supported := false
var _owns_mouse_capture := false
var _original_mouse_mode := Input.MOUSE_MODE_VISIBLE
var _controls_enabled := true
var _owns_local_controls := false
var _touch_move := Vector2.ZERO
var _touch_jump := false
var _touch_slide := false
var _jump_input_pending := false
var _slide_input_pending := false
var _last_gesture_event_id := 0


func _ready() -> void:
	_ensure_input_defaults()
	_spawn_pose = chibi.global_transform
	_original_mouse_mode = Input.mouse_mode
	_desktop_mouse_supported = DisplayServer.get_name() != "headless" and not OS.has_feature("mobile")
	_owns_local_controls = _claim_local_controls()
	camera.current = _owns_local_controls
	if not _owns_local_controls:
		set_process(false)
		set_physics_process(false)
		return
	camera_arm.add_excluded_object(chibi.get_rid())
	camera_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	get_tree().root.window_input.connect(_on_window_input)
	_capture_mouse()
	_apply_camera_orbit()
	_update_camera(1.0)


func _process(delta: float) -> void:
	if not _controls_enabled:
		return
	if _returning_camera:
		var yaw_delta: float = wrapf(_movement_yaw - _camera_yaw, -PI, PI)
		_camera_yaw = wrapf(_camera_yaw + yaw_delta * (1.0 - exp(-10.0 * delta)), -PI, PI)
		if absf(yaw_delta) < 0.002:
			_camera_yaw = _movement_yaw
			_returning_camera = false
		_apply_camera_orbit()
	_update_camera(1.0 - exp(-14.0 * delta))


func _physics_process(delta: float) -> void:
	if not _controls_enabled:
		return
	_update_gamepad_orbit(delta)
	_send_movement_intent()


func _unhandled_input(event: InputEvent) -> void:
	if not _controls_enabled or not _owns_local_controls:
		return
	if event.is_action_pressed(&"jump"):
		_jump_input_pending = true
	if event.is_action_pressed(&"slide_roll"):
		_slide_input_pending = true
	if event is InputEventKey and not event.echo:
		if event.keycode == KEY_ESCAPE and event.pressed and _owns_mouse_capture:
			_release_mouse_capture()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ALT:
			var alt_was_held := _alt_pointer_held
			_alt_pointer_held = event.pressed
			if event.pressed:
				_release_mouse_capture()
			elif alt_was_held:
				_capture_mouse()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_camera_zoom(-CAMERA_ZOOM_STEP * _wheel_scroll_factor(event.factor))
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_camera_zoom(CAMERA_ZOOM_STEP * _wheel_scroll_factor(event.factor))
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if _owns_mouse_capture:
			_mouse_look_held = event.pressed
			_returning_camera = not event.pressed
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _owns_mouse_capture:
		look_by(event.relative)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed and not _owns_mouse_capture:
		_capture_mouse()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_R:
		reset_player()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed \
			and event.button_index in [JOY_BUTTON_BACK, JOY_BUTTON_START]:
		reset_player()
		get_viewport().set_input_as_handled()


## Enable or suppress local input and camera controls. Disabling also releases
## the pointer and clears any held touch state so paused movement cannot resume.
func set_controls_enabled(enabled: bool) -> void:
	if not _owns_local_controls or _controls_enabled == enabled:
		return
	_controls_enabled = enabled
	if not enabled:
		_touch_move = Vector2.ZERO
		_touch_jump = false
		_touch_slide = false
		_jump_input_pending = false
		_slide_input_pending = false
		_mouse_look_held = false
		_returning_camera = false
		chibi.set_intent(Vector3.ZERO, false, false)
		_release_mouse_capture()
	else:
		_capture_mouse()


## Restore the actor to this wrapper's authored entry transform and clear motion.
func reset_player() -> void:
	if not _owns_local_controls:
		return
	chibi.reset_to(_spawn_pose)
	_touch_move = Vector2.ZERO
	_touch_jump = false
	_touch_slide = false
	_jump_input_pending = false
	_slide_input_pending = false
	_mouse_look_held = false
	_returning_camera = true
	_update_camera(1.0)


## Set touch movement using the same signed direction as Input.get_vector:
## negative Y moves forward and positive Y moves backward.
func set_touch_move(direction: Vector2) -> void:
	if not _owns_local_controls or not _controls_enabled or not direction.is_finite():
		_touch_move = Vector2.ZERO
		return
	_touch_move = direction.limit_length(1.0)


## Apply a camera look delta measured in pixels (for mouse or touch input).
func look_by(pixel_delta: Vector2) -> void:
	if not _owns_local_controls or not _controls_enabled or not pixel_delta.is_finite():
		return
	var yaw_delta: float = -pixel_delta.x * LOOK_SENSITIVITY
	_camera_yaw = wrapf(_camera_yaw + yaw_delta, -PI, PI)
	_camera_pitch = clampf(_camera_pitch - pixel_delta.y * LOOK_SENSITIVITY, -0.82, 0.08)
	if _returning_camera and not _mouse_look_held:
		_movement_yaw = wrapf(_movement_yaw + yaw_delta, -PI, PI)
	elif not _mouse_look_held:
		_movement_yaw = _camera_yaw
		_returning_camera = false
	_apply_camera_orbit()


## Supply held touch actions through the same edge detection as keyboard input.
func set_touch_actions(jump: bool, slide: bool) -> void:
	if not _owns_local_controls or not _controls_enabled:
		_touch_jump = false
		_touch_slide = false
		return
	if jump and not _touch_jump:
		_jump_input_pending = true
	if slide and not _touch_slide:
		_slide_input_pending = true
	_touch_jump = jump
	_touch_slide = slide


func _on_window_input(event: InputEvent) -> void:
	if not _controls_enabled or not _owns_local_controls:
		return
	if not event is InputEventPanGesture and not event is InputEventMagnifyGesture:
		return
	var event_id := event.get_instance_id()
	if event_id == _last_gesture_event_id:
		return
	_last_gesture_event_id = event_id
	if event is InputEventPanGesture:
		if not is_zero_approx(event.delta.y):
			_set_camera_zoom(event.delta.y * PAN_ZOOM_METERS_PER_UNIT)
		return
	_set_camera_zoom_factor((event as InputEventMagnifyGesture).factor)


func _send_movement_intent() -> void:
	var direction_2d := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	direction_2d = (direction_2d + _touch_move).limit_length(1.0)
	var local_input := Vector3(direction_2d.x, 0.0, direction_2d.y)
	var direction := Basis(Vector3.UP, _movement_yaw) * local_input
	if Input.is_key_pressed(KEY_SHIFT):
		direction *= WALK_JOG_RATIO
	chibi.set_intent(
		direction,
		_touch_jump or _jump_input_pending or Input.is_action_pressed("jump"),
		_touch_slide or _slide_input_pending or Input.is_action_pressed("slide_roll")
	)
	_jump_input_pending = false
	_slide_input_pending = false


func _update_gamepad_orbit(delta: float) -> void:
	var devices := Input.get_connected_joypads()
	if devices.is_empty():
		return
	var device := devices[0]
	var look_x := Input.get_joy_axis(device, JOY_AXIS_RIGHT_X)
	var look_y := Input.get_joy_axis(device, JOY_AXIS_RIGHT_Y)
	if Vector2(look_x, look_y).length_squared() < 0.025:
		return
	_camera_yaw = wrapf(_camera_yaw - look_x * STICK_LOOK_SPEED * delta, -PI, PI)
	_camera_pitch = clampf(_camera_pitch - look_y * STICK_LOOK_SPEED * delta, -0.82, 0.08)
	if not _mouse_look_held:
		_movement_yaw = _camera_yaw
		_returning_camera = false
	_apply_camera_orbit()


func _apply_camera_orbit() -> void:
	camera_arm.rotation = Vector3(_camera_pitch, _camera_yaw, 0.0)


func _set_camera_zoom(distance_delta: float) -> void:
	if not _controls_enabled:
		return
	camera_arm.spring_length = clampf(
		camera_arm.spring_length + distance_delta,
		CAMERA_ZOOM_MIN,
		CAMERA_ZOOM_MAX
	)


func _set_camera_zoom_factor(factor: float) -> void:
	if not _controls_enabled or not is_finite(factor) or factor <= 0.0:
		return
	camera_arm.spring_length = clampf(
		camera_arm.spring_length / factor,
		CAMERA_ZOOM_MIN,
		CAMERA_ZOOM_MAX
	)


func _wheel_scroll_factor(factor: float) -> float:
	var amount := absf(factor)
	return amount if amount > 0.0 and is_finite(amount) else 1.0


func _capture_mouse() -> void:
	if not _owns_local_controls or not _controls_enabled \
			or not capture_pointer_on_ready or not _desktop_mouse_supported or _alt_pointer_held:
		return
	_owns_mouse_capture = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _release_mouse_capture() -> void:
	if not _owns_local_controls:
		return
	_mouse_look_held = false
	_returning_camera = true
	_owns_mouse_capture = false
	if _desktop_mouse_supported:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT or not _owns_local_controls:
		return
	_alt_pointer_held = false
	_touch_move = Vector2.ZERO
	_touch_jump = false
	_touch_slide = false
	_jump_input_pending = false
	_slide_input_pending = false
	chibi.set_intent(Vector3.ZERO, false, false)
	_release_mouse_capture()


func _exit_tree() -> void:
	if _owns_local_controls and _desktop_mouse_supported:
		Input.mouse_mode = _original_mouse_mode
	var viewport := get_viewport()
	if is_instance_valid(viewport) and viewport.has_meta(LOCAL_OWNER_META) \
			and int(viewport.get_meta(LOCAL_OWNER_META)) == get_instance_id():
		viewport.remove_meta(LOCAL_OWNER_META)


func _update_camera(weight: float) -> void:
	var target := chibi.global_position + Vector3.UP * 0.85
	camera_rig.global_position = camera_rig.global_position.lerp(target, clampf(weight, 0.0, 1.0))


func _claim_local_controls() -> bool:
	var viewport := get_viewport()
	if viewport.has_meta(LOCAL_OWNER_META):
		var existing_owner_id := int(viewport.get_meta(LOCAL_OWNER_META))
		if instance_from_id(existing_owner_id) != null:
			return false
	viewport.set_meta(LOCAL_OWNER_META, get_instance_id())
	return true


func _ensure_input_defaults() -> void:
	_ensure_axis_action(&"move_left", KEY_A, KEY_LEFT, JOY_AXIS_LEFT_X, -1.0)
	_ensure_axis_action(&"move_right", KEY_D, KEY_RIGHT, JOY_AXIS_LEFT_X, 1.0)
	_ensure_axis_action(&"move_forward", KEY_W, KEY_UP, JOY_AXIS_LEFT_Y, -1.0)
	_ensure_axis_action(&"move_back", KEY_S, KEY_DOWN, JOY_AXIS_LEFT_Y, 1.0)
	_ensure_button_action(&"jump", KEY_SPACE, JOY_BUTTON_A)
	_ensure_button_action(&"slide_roll", KEY_C, JOY_BUTTON_B, KEY_CTRL)


func _ensure_axis_action(
	action: StringName,
	primary_key: Key,
	secondary_key: Key,
	joy_axis: JoyAxis,
	joy_value: float
) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	_add_physical_key(action, primary_key)
	_add_physical_key(action, secondary_key)
	var stick := InputEventJoypadMotion.new()
	stick.axis = joy_axis
	stick.axis_value = joy_value
	InputMap.action_add_event(action, stick)


func _ensure_button_action(
	action: StringName,
	primary_key: Key,
	joy_button: JoyButton,
	secondary_key: Key = KEY_NONE
) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, 0.2)
	_add_physical_key(action, primary_key)
	if secondary_key != KEY_NONE:
		_add_physical_key(action, secondary_key)
	var button := InputEventJoypadButton.new()
	button.button_index = joy_button
	InputMap.action_add_event(action, button)


func _add_physical_key(action: StringName, key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)
