class_name ChibiPlayer
extends Node3D

## Optional local input and camera wrapper for a bare Chibi actor.
## The actor owns movement; this wrapper samples local controls and presents a view.

# Match Rooftop Gym's camera input and render smoothing without the full runner.
const MOUSE_LOOK_SENSITIVITY := 0.0028
const TOUCH_LOOK_SENSITIVITY := 0.0055
const STICK_LOOK_SPEED := 2.4
const STICK_LOOK_DEADZONE := 0.16
const LOOK_RESPONSE := 32.0
const INITIAL_CAMERA_PITCH := -0.22
const MIN_CAMERA_PITCH := deg_to_rad(-72.0)
const MAX_CAMERA_PITCH := deg_to_rad(58.0)
const FORWARD_TRAVEL_DOT := cos(deg_to_rad(55.0))
const TRAVEL_TURN_SPEED := 12.0
const TRAVEL_TURN_ACCELERATION := 65.0
const TRAVEL_COHERENCE_DOT := cos(deg_to_rad(18.0))
const TRAVEL_HEADING_RESPONSE := 12.0
const CAMERA_ZOOM_MIN := 2.4
const CAMERA_ZOOM_MAX := 9.5
const CAMERA_ZOOM_STEP := 0.65
const PAN_ZOOM_METERS_PER_UNIT := 0.16
const CEILING_ARM_LENGTH := 1.5
const CEILING_ENTER_RATE := 7.5
const CEILING_EXIT_RATE := 4.0
const SPRINT_MULTIPLIER := 1.25
const SPRINT_TRAIL := preload("res://features/character/chibi_sprint_trail.gd")
const LOCAL_OWNER_META := &"_sh_chibi_player_local_owner"

@onready var chibi: ShCharacter3D = $Chibi
@onready var camera_rig: Node3D = $CameraRig
@onready var camera_arm: SpringArm3D = $CameraRig/SpringArm3D
@onready var camera: Camera3D = $CameraRig/SpringArm3D/Camera3D
@onready var _animation_presenter: ChibiAnimationPresenter = $Chibi/AnimationPresenter

## Disable in a host adapter that simulates touch on a desktop viewport.
@export var capture_pointer_on_ready := true
## Authored camera profile. Defaults preserve Character Practice; another course
## can match its camera without changing this reusable player's defaults.
@export var camera_target_offset := Vector3(0.0, 0.85, 0.0)
@export var camera_zoom_min := CAMERA_ZOOM_MIN
@export var camera_zoom_max := CAMERA_ZOOM_MAX
@export var camera_zoom_step := CAMERA_ZOOM_STEP

var _actor_read_view: ChibiActorReadView
var _spawn_pose := Transform3D.IDENTITY
var _camera_yaw := 0.0
var _camera_pitch := INITIAL_CAMERA_PITCH
var _display_yaw := 0.0
var _display_pitch := INITIAL_CAMERA_PITCH
var _look_accum := Vector2.ZERO
var _camera_sensitivity := 1.0
var _invert_y := false
var _ignore_gamepad_look_until_neutral := false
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
var _held_travel_heading := Vector2.ZERO
var _travel_turn_rate := 0.0
var _sprinting := false
var _pre_sprint_speed := 0.0
var _sprint_trail: SPRINT_TRAIL
var _camera_ceiling_y := INF
var _camera_length_before_ceiling := 0.0
var _camera_ceiling_transition := false
var _guarded_actions: Array[StringName] = []
const LOCAL_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_forward", &"move_back", &"jump", &"slide_roll"
]


## Value-only view used by world streaming, authoring and presentation.
func get_read_view() -> ChibiActorReadView:
	if not is_instance_valid(_actor_read_view):
		var actor := get_node_or_null("Chibi") as ShCharacter3D
		if actor != null:
			_actor_read_view = ChibiActorReadView.new(actor)
	return _actor_read_view


func _ready() -> void:
	# Sample local input before optional movement adapters and the motor.
	process_physics_priority = -30
	_ensure_input_defaults()
	_animation_presenter.face_travel = true
	_spawn_pose = chibi.global_transform
	_camera_yaw = atan2(_spawn_pose.basis.z.x, _spawn_pose.basis.z.z)
	_display_yaw = _camera_yaw
	_original_mouse_mode = Input.mouse_mode
	_desktop_mouse_supported = DisplayServer.get_name() != "headless" and not OS.has_feature("mobile")
	_owns_local_controls = _claim_local_controls()
	camera.current = _owns_local_controls
	if not _owns_local_controls:
		set_process(false)
		set_physics_process(false)
		return
	_create_sprint_trail()
	camera_arm.add_excluded_object(chibi.get_rid())
	camera_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	get_tree().root.window_input.connect(_on_window_input)
	_capture_mouse()
	_apply_camera_orbit()
	_update_camera(1.0)


func _process(delta: float) -> void:
	if not _controls_enabled:
		return
	_update_camera_ceiling(delta)
	var look_weight := 1.0 - exp(-LOOK_RESPONSE * delta)
	_display_yaw = wrapf(lerp_angle(_display_yaw, _camera_yaw, look_weight), -PI, PI)
	_display_pitch = lerpf(_display_pitch, _camera_pitch, look_weight)
	_apply_camera_orbit()
	_update_camera(1.0 - exp(-14.0 * delta))


func _physics_process(delta: float) -> void:
	if not _controls_enabled:
		return
	_consume_look_input(delta)
	_send_movement_intent(delta)
	_update_sprint_trail(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not _controls_enabled or not _owns_local_controls:
		return
	if event.is_action_pressed(&"jump") and &"jump" not in _guarded_actions:
		_jump_input_pending = true
	if event.is_action_pressed(&"slide_roll") and &"slide_roll" not in _guarded_actions:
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
			_set_camera_zoom(-camera_zoom_step * _wheel_scroll_factor(event.factor))
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_camera_zoom(camera_zoom_step * _wheel_scroll_factor(event.factor))
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion and _owns_mouse_capture:
		_look_accum += event.relative * MOUSE_LOOK_SENSITIVITY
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


## Release the pointer when the host switches to touch controls.
func release_pointer_for_touch() -> void:
	_release_mouse_capture()


## Recapture the pointer when the host returns to desktop controls.
func capture_pointer_for_desktop() -> void:
	_capture_mouse()


## Enable or suppress local input and camera controls. Disabling also releases
## the pointer and clears any held touch state so paused movement cannot resume.
func set_controls_enabled(enabled: bool) -> void:
	if not _owns_local_controls or _controls_enabled == enabled:
		return
	_controls_enabled = enabled
	if not enabled:
		_clear_local_input()
		_ignore_gamepad_look_until_neutral = true
		chibi.clear_intent()
		_release_mouse_capture()
	else:
		_guard_held_actions()
		_capture_mouse()


## Restore the actor to this wrapper's authored entry transform and clear motion.
func reset_player() -> void:
	travel_to(_spawn_pose)


## Move to an authored waypoint while preserving the Plaza reset pose.
func travel_to(pose: Transform3D) -> void:
	if not _owns_local_controls:
		return
	_clear_local_input()
	_guard_held_actions()
	clear_camera_ceiling()
	chibi.reset_to(pose)
	_display_yaw = _camera_yaw
	_display_pitch = _camera_pitch
	_apply_camera_orbit()
	_update_camera(1.0)


## Align the camera with a world pose after a region spawn, retaining pitch.
func orient_camera_to(pose: Transform3D) -> void:
	if not _owns_local_controls or not pose.is_finite():
		return
	_camera_yaw = pose.basis.orthonormalized().get_euler().y
	_display_yaw = _camera_yaw
	_display_pitch = _camera_pitch
	_apply_camera_orbit()
	_update_camera(1.0)


## Set touch movement using the same signed direction as Input.get_vector:
## negative Y moves forward and positive Y moves backward.
func set_touch_move(direction: Vector2) -> void:
	if not _owns_local_controls or not _controls_enabled or not direction.is_finite():
		_touch_move = Vector2.ZERO
		return
	_touch_move = direction.limit_length(1.0)


## Queue touch look measured in pixels for the next physics tick.
func look_by(pixel_delta: Vector2) -> void:
	if not _owns_local_controls or not _controls_enabled or not pixel_delta.is_finite():
		return
	_look_accum += pixel_delta * TOUCH_LOOK_SENSITIVITY


## Apply the host's look sensitivity and vertical inversion to all devices.
func set_camera_settings(sensitivity: float, invert_y: bool) -> void:
	_camera_sensitivity = clampf(sensitivity, 0.5, 2.0)
	_invert_y = invert_y


## Reapply an authored camera profile after its exported values change.
func refresh_camera_target() -> void:
	if not _owns_local_controls or not is_node_ready():
		return
	_apply_camera_orbit()
	_update_camera(1.0)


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


## Held actions are shared by keyboard, controller and touch.
func is_rise_held() -> bool:
	return _controls_enabled and (_touch_jump or Input.is_action_pressed(&"jump"))


func is_dive_held() -> bool:
	return _controls_enabled and (_touch_slide or Input.is_action_pressed(&"slide_roll"))


## Constrain the camera below a low ceiling. Pass INF to ease back to the
## user's requested zoom. The pivot stays below the ceiling immediately.
func set_camera_ceiling(ceiling_y: float = INF) -> void:
	if not is_node_ready():
		return
	if is_finite(ceiling_y) and not _camera_ceiling_transition:
		_camera_length_before_ceiling = camera_arm.spring_length
		_camera_ceiling_transition = true
	_camera_ceiling_y = ceiling_y


## Restore the requested zoom immediately when changing scenes or unbinding.
func clear_camera_ceiling() -> void:
	if _camera_ceiling_transition and is_instance_valid(camera_arm):
		camera_arm.spring_length = _camera_length_before_ceiling
	_camera_ceiling_y = INF
	_camera_ceiling_transition = false


func _update_camera_ceiling(delta: float) -> void:
	if not _camera_ceiling_transition:
		return
	var constrained := is_finite(_camera_ceiling_y)
	var target := CEILING_ARM_LENGTH if constrained else _camera_length_before_ceiling
	var rate := CEILING_ENTER_RATE if constrained else CEILING_EXIT_RATE
	camera_arm.spring_length = lerpf(camera_arm.spring_length, target, 1.0 - exp(-rate * delta))
	if absf(camera_arm.spring_length - target) < 0.001:
		camera_arm.spring_length = target
		if not constrained:
			_camera_ceiling_transition = false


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


func _send_movement_intent(delta: float) -> void:
	var direction_2d := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	for action in _guarded_actions.duplicate():
		if not Input.is_action_pressed(action):
			_guarded_actions.erase(action)
	if (&"move_left" in _guarded_actions and direction_2d.x < 0.0) \
			or (&"move_right" in _guarded_actions and direction_2d.x > 0.0):
		direction_2d.x = 0.0
	if (&"move_forward" in _guarded_actions and direction_2d.y < 0.0) \
			or (&"move_back" in _guarded_actions and direction_2d.y > 0.0):
		direction_2d.y = 0.0
	direction_2d = (direction_2d + _touch_move).limit_length(1.0)
	var local_input := Vector3(direction_2d.x, 0.0, direction_2d.y)
	var direction := local_input.rotated(Vector3.UP, _camera_yaw)
	_set_sprint(Input.is_key_pressed(KEY_SHIFT) or Input.is_action_pressed(&"sprint"))
	var facing := Vector3.ZERO
	if direction.is_zero_approx():
		_clear_travel_heading()
	else:
		facing = _movement_facing(direction_2d, delta)
	chibi.set_intent(
		direction,
		_touch_jump or _jump_input_pending or (Input.is_action_pressed("jump") and &"jump" not in _guarded_actions),
		_touch_slide or _slide_input_pending or (Input.is_action_pressed("slide_roll") and &"slide_roll" not in _guarded_actions),
		facing
	)
	_jump_input_pending = false
	_slide_input_pending = false


func _create_sprint_trail() -> void:
	_sprint_trail = SPRINT_TRAIL.new()
	_sprint_trail.name = "SprintTrail"
	add_child(_sprint_trail)


func _update_sprint_trail(delta: float) -> void:
	var state := chibi.snapshot()
	if state.was_reset or chibi.is_external_control_active():
		_clear_sprint_trail()
		return
	var emitting := _sprinting and state.speed > _pre_sprint_speed + 0.1 \
		and not state.sliding and not state.rolling
	var facing := state.facing
	var travel := facing * state.local_velocity.y + facing.cross(Vector3.UP) * state.local_velocity.x
	_sprint_trail.update_trail(chibi.global_position, travel, emitting, delta)


func _clear_sprint_trail() -> void:
	if is_instance_valid(_sprint_trail):
		_sprint_trail.clear_trail()


## Preserve the actor's authored speed while applying the sprint.
## Analog input continues to request a proportional speed through set_intent.
func _set_sprint(enabled: bool) -> void:
	if not is_instance_valid(chibi) or enabled == _sprinting:
		return
	_sprinting = enabled
	if enabled:
		_pre_sprint_speed = chibi.jog_speed
		chibi.jog_speed = _pre_sprint_speed * SPRINT_MULTIPLIER
	else:
		chibi.jog_speed = _pre_sprint_speed


func _movement_facing(local_input: Vector2, delta: float) -> Vector3:
	var heading := local_input.normalized()
	if -heading.y >= FORWARD_TRAVEL_DOT:
		_clear_travel_heading()
		return Vector3(heading.x, 0.0, heading.y).rotated(Vector3.UP, _camera_yaw)
	var body_back := chibi.global_basis.z
	var current_yaw := atan2(body_back.x, body_back.z)
	if _held_travel_heading.dot(heading) < TRAVEL_COHERENCE_DOT:
		_held_travel_heading = heading
		_travel_turn_rate = 0.0
	else:
		# Smooth the facing request without filtering the actual movement input.
		var blend := 1.0 - exp(-TRAVEL_HEADING_RESPONSE * delta)
		_held_travel_heading = _held_travel_heading.lerp(heading, blend).normalized()
	var local_travel_yaw := atan2(-_held_travel_heading.x, -_held_travel_heading.y)
	return _ease_travel_turn(current_yaw, _camera_yaw + local_travel_yaw, delta)


func _ease_travel_turn(current_yaw: float, target_yaw: float, delta: float) -> Vector3:
	var remaining := angle_difference(current_yaw, target_yaw)
	if absf(remaining) >= PI - 0.001:
		# Keep an exact half-turn on one side while the input stays coherent.
		remaining = -PI if _travel_turn_rate < 0.0 else PI
	if _travel_turn_rate * remaining < 0.0:
		_travel_turn_rate = 0.0
	# Ramp up from rest and start braking in time to reach the requested heading.
	var speed := minf(TRAVEL_TURN_SPEED, sqrt(2.0 * TRAVEL_TURN_ACCELERATION * absf(remaining)))
	_travel_turn_rate = move_toward(
		_travel_turn_rate, signf(remaining) * speed, TRAVEL_TURN_ACCELERATION * delta
	)
	var step := clampf(_travel_turn_rate * delta, -absf(remaining), absf(remaining))
	if is_equal_approx(step, remaining):
		_travel_turn_rate = 0.0
	return Vector3.FORWARD.rotated(Vector3.UP, current_yaw + step)


func _clear_travel_heading() -> void:
	_held_travel_heading = Vector2.ZERO
	_travel_turn_rate = 0.0


func _consume_look_input(delta: float) -> void:
	var look := _look_accum
	_look_accum = Vector2.ZERO
	var gamepad := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if gamepad.length_squared() < STICK_LOOK_DEADZONE * STICK_LOOK_DEADZONE:
		_ignore_gamepad_look_until_neutral = false
	elif not _ignore_gamepad_look_until_neutral:
		look += gamepad * STICK_LOOK_SPEED * delta
	look *= _camera_sensitivity
	if _invert_y:
		look.y = -look.y
	_camera_yaw = wrapf(_camera_yaw - look.x, -PI, PI)
	_camera_pitch = clampf(_camera_pitch - look.y, MIN_CAMERA_PITCH, MAX_CAMERA_PITCH)


func _apply_camera_orbit() -> void:
	camera_arm.global_rotation = Vector3(_display_pitch, _display_yaw, 0.0)


func _set_camera_zoom(distance_delta: float) -> void:
	if not _controls_enabled:
		return
	if _camera_ceiling_transition:
		_camera_length_before_ceiling = clampf(
			_camera_length_before_ceiling + distance_delta, camera_zoom_min, camera_zoom_max
		)
		return
	camera_arm.spring_length = clampf(
		camera_arm.spring_length + distance_delta,
		camera_zoom_min,
		camera_zoom_max
	)


func _set_camera_zoom_factor(factor: float) -> void:
	if not _controls_enabled or not is_finite(factor) or factor <= 0.0:
		return
	if _camera_ceiling_transition:
		_camera_length_before_ceiling = clampf(
			_camera_length_before_ceiling / factor, camera_zoom_min, camera_zoom_max
		)
		return
	camera_arm.spring_length = clampf(
		camera_arm.spring_length / factor,
		camera_zoom_min,
		camera_zoom_max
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
	_look_accum = Vector2.ZERO
	_owns_mouse_capture = false
	if _desktop_mouse_supported:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT or not _owns_local_controls:
		return
	_alt_pointer_held = false
	_clear_local_input()
	_ignore_gamepad_look_until_neutral = true
	if is_instance_valid(chibi):
		chibi.clear_intent()
	_release_mouse_capture()


func _clear_local_input() -> void:
	_clear_sprint_trail()
	_set_sprint(false)
	_clear_travel_heading()
	_touch_move = Vector2.ZERO
	_touch_jump = false
	_touch_slide = false
	_jump_input_pending = false
	_slide_input_pending = false
	_look_accum = Vector2.ZERO


func _guard_held_actions() -> void:
	_guarded_actions.clear()
	for action in LOCAL_ACTIONS:
		if Input.is_action_pressed(action):
			_guarded_actions.append(action)


func _exit_tree() -> void:
	_set_sprint(false)
	if _owns_local_controls and _desktop_mouse_supported:
		Input.mouse_mode = _original_mouse_mode
	var viewport := get_viewport()
	if is_instance_valid(viewport) and viewport.has_meta(LOCAL_OWNER_META) \
			and int(viewport.get_meta(LOCAL_OWNER_META)) == get_instance_id():
		viewport.remove_meta(LOCAL_OWNER_META)


func _update_camera(weight: float) -> void:
	var target := chibi.global_position + camera_target_offset
	if is_finite(_camera_ceiling_y):
		target.x = chibi.global_position.x
		target.z = chibi.global_position.z
		target.y = minf(chibi.global_position.y + 0.53, _camera_ceiling_y - 0.22)
	camera_rig.global_position = camera_rig.global_position.lerp(target, clampf(weight, 0.0, 1.0))
	if is_finite(_camera_ceiling_y):
		camera_rig.global_position.y = minf(camera_rig.global_position.y, _camera_ceiling_y - 0.22)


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
	_ensure_axis_action(&"sprint", KEY_SHIFT, KEY_NONE, JOY_AXIS_TRIGGER_RIGHT, 1.0)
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
	if secondary_key != KEY_NONE:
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
