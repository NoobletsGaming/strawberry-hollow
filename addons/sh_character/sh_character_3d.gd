class_name ShCharacter3D
extends CharacterBody3D

## Reusable, world-space locomotion for a foot-origin CharacterBody3D.
## Intent is sampled by the caller and motion is resolved only in physics.

signal motion_updated(state: ShCharacterSnapshot)

const GROUNDED_KEY: StringName = &"grounded"
const AIRBORNE_KEY: StringName = &"airborne"
const SLIDING_KEY: StringName = &"sliding"
const ROLLING_KEY: StringName = &"rolling"
const EXTERNAL_KEY: StringName = &"external"

const Steering := preload("sh_character_steering.gd")
const _GROUND_TRACTION := 8.0
const _FRONTAL_WALL_DOT := 0.94 # Within about 20 degrees of straight into the wall.
const _FRONTAL_WALL_TURN_MULTIPLIER := 2.0
const _MAX_BLOCKED_RECOVERY_TRAVEL := 0.001

static var _state_grounded := ShFsmStateId.new(GROUNDED_KEY)
static var _state_airborne := ShFsmStateId.new(AIRBORNE_KEY)
static var _state_sliding := ShFsmStateId.new(SLIDING_KEY)
static var _state_rolling := ShFsmStateId.new(ROLLING_KEY)
static var _state_external := ShFsmStateId.new(EXTERNAL_KEY)
static var _event_jump := ShFsmEventId.new(&"jump")
static var _event_left_support := ShFsmEventId.new(&"left_support")
static var _event_landed := ShFsmEventId.new(&"landed")
static var _event_slide := ShFsmEventId.new(&"slide")
static var _event_slide_finished := ShFsmEventId.new(&"slide_finished")
static var _event_roll_landed := ShFsmEventId.new(&"roll_landed")
static var _event_roll_finished := ShFsmEventId.new(&"roll_finished")
static var _event_reset := ShFsmEventId.new(&"reset")
static var _event_launch := ShFsmEventId.new(&"launch")
static var _event_enter_external := ShFsmEventId.new(&"enter_external")
static var _event_exit_external := ShFsmEventId.new(&"exit_external")
static var _shared_locomotion_definition: ShFsmDefinition


class _LocomotionHooks extends ShFsmHooks:
	var _actor_ref: WeakRef

	func _init(actor: ShCharacter3D) -> void:
		_actor_ref = weakref(actor)

	func check(guard: StringName, _before: ShFsmSnapshot, _event: ShFsmEvent) -> ShFsmDecision:
		var actor := _actor()
		if actor == null:
			return ShFsmDecision.reject(&"owner_unavailable")
		return actor._check_locomotion_guard(guard)

	func exit_state(change: ShFsmResult, _event: ShFsmEvent) -> void:
		var actor := _actor()
		if actor != null:
			actor._on_locomotion_exit(change.source.key)

	func enter_state(change: ShFsmResult, _event: ShFsmEvent) -> void:
		var actor := _actor()
		if actor != null:
			actor._on_locomotion_enter(change.target.key)

	func _actor() -> ShCharacter3D:
		if _actor_ref == null:
			return null
		var actor := _actor_ref.get_ref() as ShCharacter3D
		return actor if is_instance_valid(actor) else null

@export_group("Movement")
@export var jog_speed: float = 4.8
## Input magnitude that requests the default 1.8 m/s walk speed.
@export_range(0.0, 1.0, 0.01) var walk_input_magnitude: float = 0.375
@export var ground_acceleration: float = 24.0
@export var ground_braking: float = 32.0
@export var air_acceleration: float = 8.0
@export var air_braking: float = 2.0
@export var turn_speed: float = 14.0

@export_group("Jump")
@export var jump_velocity: float = 5.5
@export var gravity: float = 18.0
## Grounded preparation after a jump is accepted. Zero launches immediately.
@export_range(0.0, 1.0, 0.01, "or_greater", "suffix:s") var jump_anticipation_seconds: float = 0.0

@export_group("Slide and Land Roll")
@export var slide_min_speed: float = 2.4
@export var slide_speed_boost: float = 1.2
@export var slide_min_launch_speed: float = 6.8
@export var slide_max_speed: float = 8.2
@export var slide_duration: float = 0.85
@export var slide_deceleration: float = 3.2
@export var slide_capsule_height: float = 0.72
@export var roll_buffer_window: float = 0.38
@export var roll_min_fall_speed: float = 4.6
@export var roll_duration: float = 0.8
@export var roll_speed: float = 5.2

@onready var _body_collider: CollisionShape3D = $CollisionShape3D

var _intent_direction: Vector3 = Vector3.ZERO
var _intent_facing: Vector3 = Vector3.ZERO
var _resolved_intent: Vector2 = Vector2.ZERO
var _resolved_local_travel: Vector2 = Vector2.ZERO
var _resolved_local_velocity: Vector2 = Vector2.ZERO
var _resolved_yaw_delta: float = 0.0
var _last_turn_sign: float = 1.0
var _jump_button_down: bool = false
var _jump_edge_pending: bool = false
var _jump_anticipation_elapsed := 0.0
var _jump_anticipation_duration := 0.0
var _just_jumped := false
var _jump_lift_pending_motion := false
var _launch_just_started: bool = false
var _was_grounded_before_last_move: bool = false
var _last_pre_move_vertical_speed: float = 0.0
var _last_jump_pressed: bool = false
var _last_slide_pressed: bool = false
var _slide_button_down: bool = false
var _slide_edge_pending: bool = false
var _resolved_planar_speed: float = 0.0
var _was_reset: bool = false
var _slide_timer: float = 0.0
var _slide_direction: Vector3 = Vector3.FORWARD
var _slide_speed: float = 0.0
var _roll_timer: float = 0.0
var _roll_buffer_timer: float = 0.0
var _roll_direction: Vector3 = Vector3.FORWARD
var _roll_landing_speed: float = 0.0
var _external_supported: bool = false
var _external_has_target: bool = false
var _external_use_velocity: bool = false
var _external_target_position: Vector3 = Vector3.ZERO
var _external_velocity_hint: Vector3 = Vector3.ZERO
var _external_facing: Vector3 = Vector3.ZERO
var _external_preparation_load: float = 0.0
var _external_speed_cap: float = INF
var _external_drift_velocity: Vector3 = Vector3.ZERO
var _compact_capsule_timer: float = 0.0
var _capsule: CapsuleShape3D
var _standing_clearance: CapsuleShape3D
var _standing_capsule_height: float = 0.0
var _resolving_physics: bool = false
var _emitting_motion: bool = false
var _machine: ShFsmMachine


func _ready() -> void:
	floor_snap_length = maxf(floor_snap_length, 0.2)
	var scene_capsule := _body_collider.shape as CapsuleShape3D
	if scene_capsule != null:
		_capsule = scene_capsule.duplicate(true) as CapsuleShape3D
		_body_collider.shape = _capsule
		_standing_clearance = _capsule.duplicate(true) as CapsuleShape3D
		_standing_capsule_height = _capsule.height
		_set_capsule_height(_standing_capsule_height)
	_machine = ShFsmMachine.new(_locomotion_definition(), _LocomotionHooks.new(self))
	var started := _machine.start()
	if not started.accepted:
		push_error("ShCharacter3D could not start its locomotion machine: %s" % started.reason)


## Set a world-space horizontal direction. Its magnitude is preserved up to 1,
## so a caller can supply analog stick strength or WALK_INPUT magnitude.
## `jump_pressed` and `slide_pressed` are held levels and edge-detected here.
## An optional world-space `facing_direction` steers heading independently.
## A zero or non-finite facing direction preserves the travel-facing default.
func set_intent(
	direction: Vector3,
	jump_pressed: bool,
	slide_pressed: bool = false,
	facing_direction: Vector3 = Vector3.ZERO
) -> void:
	if _emitting_motion:
		push_warning("ShCharacter3D.set_intent() cannot run inside a motion update callback.")
		return
	var planar := Vector3(direction.x, 0.0, direction.z)
	if not planar.is_finite():
		planar = Vector3.ZERO
	_intent_direction = planar.limit_length(1.0)
	var planar_facing := Vector3(facing_direction.x, 0.0, facing_direction.z)
	_intent_facing = planar_facing.normalized() if planar_facing.is_finite() else Vector3.ZERO
	if jump_pressed and not _jump_button_down:
		_jump_edge_pending = true
	_jump_button_down = jump_pressed
	if slide_pressed and not _slide_button_down:
		_slide_edge_pending = true
	_slide_button_down = slide_pressed


## Cancel queued locomotion intent and held buttons, for example before a pause.
func clear_intent() -> void:
	if _emitting_motion:
		push_warning("ShCharacter3D.clear_intent() cannot run inside a motion update callback.")
		return
	_intent_direction = Vector3.ZERO
	_intent_facing = Vector3.ZERO
	_jump_button_down = false
	_jump_edge_pending = false
	_clear_jump_anticipation()
	_slide_button_down = false
	_slide_edge_pending = false
	_roll_buffer_timer = 0.0
	_last_jump_pressed = false
	_last_slide_pressed = false


## Teleport to a world-space foot pose and clear all buffered/transient motion.
## Ground support is re-resolved on the next physics tick.
func reset_to(pose: Transform3D) -> void:
	if _resolving_physics or _emitting_motion:
		push_warning("ShCharacter3D.reset_to() cannot run inside a motion update callback.")
		return
	if not _is_finite_pose(pose):
		push_warning("ShCharacter3D.reset_to() ignored a pose with non-finite values.")
		return
	global_transform = pose
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	clear_intent()
	_just_jumped = false
	_jump_lift_pending_motion = false
	_launch_just_started = false
	_was_grounded_before_last_move = false
	_last_pre_move_vertical_speed = 0.0
	_slide_timer = 0.0
	_slide_speed = 0.0
	_roll_timer = 0.0
	_roll_landing_speed = 0.0
	_resolved_planar_speed = 0.0
	_resolved_intent = Vector2.ZERO
	_resolved_local_travel = Vector2.ZERO
	_resolved_local_velocity = Vector2.ZERO
	_resolved_yaw_delta = 0.0
	_last_turn_sign = 1.0
	_was_reset = true
	_compact_capsule_timer = 0.0
	_external_speed_cap = INF
	_external_drift_velocity = Vector3.ZERO
	_clear_external_state()
	_request_fsm_reset()
	_restore_standing_if_clear()
	_emit_motion_updated()


## Apply an external launch velocity and enter the airborne locomotion state.
## Cancels active grounded actions or external control and applies lift on the next physics tick.
## An optional finite `launch_position` repositions the body before launching.
## An optional positive `compact_hold_seconds` delays restoring standing capsule height
## so a tucked exit can clear a nearby overhead obstacle before expanding.
func launch(
	launch_velocity: Vector3,
	launch_position: Vector3 = Vector3.INF,
	compact_hold_seconds: float = 0.0
) -> bool:
	if _resolving_physics or _emitting_motion:
		push_warning("ShCharacter3D.launch() cannot run inside physics resolution or a motion update callback.")
		return false
	if _machine == null:
		push_warning("ShCharacter3D.launch() ignored before the locomotion machine is ready.")
		return false
	if not launch_velocity.is_finite():
		push_warning("ShCharacter3D.launch() ignored a velocity with non-finite values.")
		return false
	if _state_key() != AIRBORNE_KEY:
		_send_event(_event_launch)
	_clear_jump_anticipation()
	_roll_buffer_timer = 0.0
	_slide_timer = 0.0
	_slide_speed = 0.0
	_roll_timer = 0.0
	_roll_landing_speed = 0.0
	if launch_position != Vector3.INF and launch_position.is_finite():
		global_position = launch_position
	if is_finite(compact_hold_seconds) and compact_hold_seconds > 0.0:
		_compact_capsule_timer = maxf(_compact_capsule_timer, compact_hold_seconds)
	else:
		_compact_capsule_timer = 0.0
		_restore_standing_if_clear()
	velocity = launch_velocity
	var lifting_up := launch_velocity.y > 0.0
	_jump_lift_pending_motion = lifting_up
	_launch_just_started = lifting_up
	return true


## Whether an external controller currently drives the body pose and velocity.
func is_external_control_active() -> bool:
	return _state_key() == EXTERNAL_KEY


## Hand body positioning over to an external controller while keeping input
## telemetry and snapshot emission active.
## An optional finite `start_position` repositions the body immediately on entry.
## An optional positive `capsule_height` sets a compact external collision capsule
## (clamped to `[2 * radius, standing_height]`), restoring when clear on exit.
func begin_external_control(
	supported: bool = true,
	start_position: Vector3 = Vector3.INF,
	capsule_height: float = -1.0
) -> bool:
	if _resolving_physics or _emitting_motion:
		push_warning("ShCharacter3D.begin_external_control() cannot run inside physics resolution or a motion update callback.")
		return false
	if _machine == null:
		push_warning("ShCharacter3D.begin_external_control() ignored before the locomotion machine is ready.")
		return false
	if _state_key() != EXTERNAL_KEY:
		if not _send_event(_event_enter_external):
			return false
	_clear_jump_anticipation()
	_roll_buffer_timer = 0.0
	_slide_timer = 0.0
	_slide_speed = 0.0
	_roll_timer = 0.0
	_roll_landing_speed = 0.0
	_jump_lift_pending_motion = false
	_launch_just_started = false
	if start_position != Vector3.INF and start_position.is_finite():
		global_position = start_position
	if is_finite(capsule_height) and capsule_height > 0.0 and _capsule != null:
		var max_height := _standing_capsule_height if _standing_capsule_height > 0.0 else _capsule.height
		_set_capsule_height(clampf(capsule_height, _capsule.radius * 2.0, max_height))
		_compact_capsule_timer = 0.0
	else:
		_compact_capsule_timer = 0.0
		_restore_standing_if_clear()
	_external_supported = supported
	_external_has_target = false
	_external_use_velocity = false
	_external_target_position = global_position
	_external_velocity_hint = Vector3.ZERO
	_external_facing = Vector3.ZERO
	_external_preparation_load = 0.0
	velocity = Vector3.ZERO
	return true


## Queue the next externally driven foot position, velocity hint, optional
## horizontal facing direction, preparation load, and support state.
func step_external_motion(
	target_position: Vector3,
	velocity_hint: Vector3 = Vector3.ZERO,
	facing_direction: Vector3 = Vector3.ZERO,
	preparation_load: float = 0.0,
	supported: bool = true
) -> bool:
	if _resolving_physics or _emitting_motion:
		push_warning("ShCharacter3D.step_external_motion() cannot run inside physics resolution or a motion update callback.")
		return false
	if _state_key() != EXTERNAL_KEY:
		push_warning("ShCharacter3D.step_external_motion() requires active external control.")
		return false
	if not target_position.is_finite() or not velocity_hint.is_finite() or not is_finite(preparation_load):
		push_warning("ShCharacter3D.step_external_motion() ignored non-finite values.")
		return false
	_external_has_target = true
	_external_use_velocity = false
	_external_target_position = target_position
	_external_velocity_hint = velocity_hint
	_external_supported = supported
	_external_preparation_load = clampf(preparation_load, 0.0, 1.0)
	var planar_facing := Vector3(facing_direction.x, 0.0, facing_direction.z)
	_external_facing = planar_facing.normalized() \
		if facing_direction.is_finite() and not planar_facing.is_zero_approx() else Vector3.ZERO
	return true


## Queue a collision-resolved 3D velocity step while in external control.
## The motor applies `move_and_slide()` on the next physics tick so collision
## ownership stays inside `ShCharacter3D`.
func step_external_velocity(
	target_velocity: Vector3,
	facing_direction: Vector3 = Vector3.ZERO,
	supported: bool = false
) -> bool:
	if _resolving_physics or _emitting_motion:
		push_warning("ShCharacter3D.step_external_velocity() cannot run inside physics resolution or a motion update callback.")
		return false
	if _state_key() != EXTERNAL_KEY:
		push_warning("ShCharacter3D.step_external_velocity() requires active external control.")
		return false
	if not target_velocity.is_finite():
		push_warning("ShCharacter3D.step_external_velocity() ignored a non-finite velocity.")
		return false
	_external_has_target = false
	_external_use_velocity = true
	_external_velocity_hint = target_velocity
	_external_supported = supported
	_external_preparation_load = 0.0
	var planar_facing := Vector3(facing_direction.x, 0.0, facing_direction.z)
	_external_facing = planar_facing.normalized() \
		if facing_direction.is_finite() and not planar_facing.is_zero_approx() else Vector3.ZERO
	return true


## Cap grounded horizontal target speed in metres per second (e.g. wading or mud).
## Pass `INF` or call `clear_external_speed_cap()` to remove the cap.
func set_external_speed_cap(cap: float) -> bool:
	if _emitting_motion:
		push_warning("ShCharacter3D.set_external_speed_cap() cannot run inside a motion update callback.")
		return false
	if cap == INF:
		_external_speed_cap = INF
		return true
	if not is_finite(cap) or cap < 0.0:
		push_warning("ShCharacter3D.set_external_speed_cap() requires a non-negative finite cap or INF.")
		return false
	_external_speed_cap = cap
	return true


## Remove any active external grounded speed cap.
func clear_external_speed_cap() -> void:
	if _emitting_motion:
		push_warning("ShCharacter3D.clear_external_speed_cap() cannot run inside a motion update callback.")
		return
	_external_speed_cap = INF


## Current external grounded speed cap (`INF` when uncapped).
func get_external_speed_cap() -> float:
	return _external_speed_cap


## Apply a world-space horizontal drift velocity in metres per second (e.g. wind or current).
func set_external_drift_velocity(drift: Vector3) -> bool:
	if _emitting_motion:
		push_warning("ShCharacter3D.set_external_drift_velocity() cannot run inside a motion update callback.")
		return false
	var planar := Vector3(drift.x, 0.0, drift.z)
	if not planar.is_finite():
		push_warning("ShCharacter3D.set_external_drift_velocity() ignored a non-finite vector.")
		return false
	_external_drift_velocity = planar
	return true


## Remove any active external horizontal drift velocity.
func clear_external_drift_velocity() -> void:
	if _emitting_motion:
		push_warning("ShCharacter3D.clear_external_drift_velocity() cannot run inside a motion update callback.")
		return
	_external_drift_velocity = Vector3.ZERO


## Current external horizontal drift velocity.
func get_external_drift_velocity() -> Vector3:
	return _external_drift_velocity


## Return control from an external controller back to standard locomotion.
func end_external_control(
	release_velocity: Vector3 = Vector3.ZERO,
	release_position: Vector3 = Vector3.INF
) -> bool:
	if _resolving_physics or _emitting_motion:
		push_warning("ShCharacter3D.end_external_control() cannot run inside physics resolution or a motion update callback.")
		return false
	if _state_key() != EXTERNAL_KEY:
		return false
	if not release_velocity.is_finite():
		push_warning("ShCharacter3D.end_external_control() ignored a velocity with non-finite values.")
		return false
	if release_position != Vector3.INF and release_position.is_finite():
		global_position = release_position
	if not _send_event(_event_exit_external):
		return false
	velocity = release_velocity
	_jump_lift_pending_motion = release_velocity.y > 0.0
	_launch_just_started = false
	return true


## Scale down rising airborne vertical speed, for example on an early jump release.
func dampen_upward_velocity(scale: float) -> bool:
	if _resolving_physics or _emitting_motion:
		push_warning("ShCharacter3D.dampen_upward_velocity() cannot run inside physics resolution or a motion update callback.")
		return false
	if _state_key() != AIRBORNE_KEY or not is_finite(scale) or velocity.y <= 0.0:
		return false
	velocity.y *= clampf(scale, 0.0, 1.0)
	_jump_lift_pending_motion = false
	return true


## Whether the body was on the floor at the start of the latest physics tick, before move_and_slide().
func was_grounded_before_last_move() -> bool:
	return _was_grounded_before_last_move


## Vertical velocity immediately before move_and_slide() on the latest physics tick.
func last_pre_move_vertical_speed() -> float:
	return _last_pre_move_vertical_speed


## Whether the jump input level is currently held.
func is_jump_held() -> bool:
	return _jump_button_down


## Whether a fresh jump press edge was consumed on the latest physics tick.
func was_jump_pressed_last_tick() -> bool:
	return _last_jump_pressed


## Whether the slide/roll input level is currently held.
func is_slide_held() -> bool:
	return _slide_button_down


## Whether a fresh slide/roll press edge was consumed on the latest physics tick.
func was_slide_pressed_last_tick() -> bool:
	return _last_slide_pressed


## Latest queued horizontal world-space movement intent direction.
func get_intent_direction() -> Vector3:
	return _intent_direction


## Standing collision capsule radius in metres.
func get_standing_capsule_radius() -> float:
	return _standing_clearance.radius if _standing_clearance != null else 0.34


## Standing collision capsule height in metres.
func get_standing_capsule_height() -> float:
	return _standing_capsule_height if _standing_capsule_height > 0.0 else 1.36


## World-space center of the currently active collision capsule.
func get_capsule_center_world() -> Vector3:
	return global_position + Vector3.UP * ((_capsule.height * 0.5) if _capsule != null else 0.68)


## Current locomotion state key.
func get_locomotion_state_key() -> StringName:
	return _state_key()


## Return a detached snapshot of the latest resolved state.
func snapshot() -> ShCharacterSnapshot:
	var state_key := _state_key()
	var anticipation := 0.0
	if state_key == EXTERNAL_KEY:
		anticipation = _external_preparation_load
	elif _jump_anticipation_duration > 0.0:
		anticipation = _jump_anticipation_elapsed / _jump_anticipation_duration
	return ShCharacterSnapshot.new(
		_is_supported_state(state_key),
		_resolved_planar_speed,
		velocity.y,
		_facing_direction(),
		_was_reset,
		state_key == SLIDING_KEY,
		state_key == ROLLING_KEY,
		_resolved_local_travel,
		_resolved_local_velocity,
		_resolved_intent,
		_resolved_yaw_delta,
		anticipation,
		_just_jumped
	)


func _physics_process(delta: float) -> void:
	if _machine == null or _resolving_physics:
		return
	_resolving_physics = true
	_was_grounded_before_last_move = is_on_floor()
	_just_jumped = false
	if _launch_just_started:
		_just_jumped = true
		_launch_just_started = false
	var jump_requested := _jump_edge_pending
	_jump_edge_pending = false
	_last_jump_pressed = jump_requested
	var slide_requested := _slide_edge_pending
	_slide_edge_pending = false
	_last_slide_pressed = slide_requested
	if _state_key() == EXTERNAL_KEY:
		_step_external_physics(delta)
		return
	_roll_buffer_timer = maxf(0.0, _roll_buffer_timer - delta)
	_compact_capsule_timer = maxf(0.0, _compact_capsule_timer - delta)
	var began_slide := _consume_slide_edge(slide_requested)

	if _jump_lift_pending_motion:
		# A ledge launch accepted after the last move gets its full first
		# upward step before gravity, just like a launch on level ground.
		_jump_lift_pending_motion = false
	elif is_on_floor():
		velocity.y = minf(velocity.y, 0.0)
	else:
		velocity.y -= gravity * delta

	match _state_key():
		GROUNDED_KEY:
			_update_grounded(delta, jump_requested)
		AIRBORNE_KEY:
			_update_airborne(delta)
		SLIDING_KEY:
			_update_sliding(delta, jump_requested, began_slide)
		ROLLING_KEY:
			_update_rolling(delta)
	var vertical_speed_before_move := velocity.y
	_last_pre_move_vertical_speed = vertical_speed_before_move
	var ground_locomotion_step := _state_key() == GROUNDED_KEY
	var start_position := global_position
	move_and_slide()
	_resolve_locomotion_state(vertical_speed_before_move)
	if not _is_action_state(_state_key()) and _compact_capsule_timer <= 0.0:
		_restore_standing_if_clear()
	var travelled := global_position - start_position
	if _was_grounded_before_last_move and is_on_floor():
		var platform_velocity := get_platform_velocity()
		travelled -= Vector3(platform_velocity.x, 0.0, platform_velocity.z) * delta
	_resolved_yaw_delta = _update_facing(travelled, delta)
	var facing := _facing_direction()
	var right := facing.cross(Vector3.UP)
	_resolved_local_travel = Vector2(travelled.dot(right), travelled.dot(facing))
	if ground_locomotion_step and _is_blocked_ceiling_recovery(_resolved_local_travel):
		_resolved_local_travel = Vector2.ZERO
	_resolved_local_velocity = _resolved_local_travel / delta if delta > 0.0 else Vector2.ZERO
	_resolved_planar_speed = _resolved_local_velocity.length()
	_resolved_intent = Vector2(_intent_direction.dot(right), _intent_direction.dot(facing))
	_was_reset = false
	_emit_motion_updated()
	_resolving_physics = false


func _step_external_physics(delta: float) -> void:
	var start_position := global_position
	if _external_use_velocity:
		velocity = _external_velocity_hint
		_last_pre_move_vertical_speed = velocity.y
		move_and_slide()
	else:
		if _external_has_target:
			global_position = _external_target_position
		velocity = _external_velocity_hint
		_last_pre_move_vertical_speed = velocity.y
	if not _external_facing.is_zero_approx():
		var target_yaw := atan2(-_external_facing.x, -_external_facing.z)
		var current_yaw := global_rotation.y
		var yaw_delta := Steering.yaw_step(current_yaw, target_yaw, turn_speed, delta, _last_turn_sign)
		if not is_zero_approx(yaw_delta):
			_last_turn_sign = signf(yaw_delta)
			global_rotation.y = current_yaw + yaw_delta
		_resolved_yaw_delta = yaw_delta
	else:
		_resolved_yaw_delta = 0.0
	var travelled := global_position - start_position
	var facing := _facing_direction()
	var right := facing.cross(Vector3.UP)
	_resolved_local_travel = Vector2(travelled.dot(right), travelled.dot(facing))
	_resolved_local_velocity = _resolved_local_travel / delta if delta > 0.0 else Vector2.ZERO
	_resolved_planar_speed = _resolved_local_velocity.length()
	_resolved_intent = Vector2(_intent_direction.dot(right), _intent_direction.dot(facing))
	_was_reset = false
	_emit_motion_updated()
	_resolving_physics = false


func _is_blocked_ceiling_recovery(planar_travel: Vector2) -> bool:
	if not is_on_floor() or not is_on_ceiling() or not Vector2(velocity.x, velocity.z).is_zero_approx():
		return false
	# A capsule pinned between a floor and an overhang can shift within the
	# recovery margin even after collision cancels its horizontal velocity.
	# Preserve actual travel along the edge and on a moving support.
	var platform_velocity := get_platform_velocity()
	var margin := minf(safe_margin, _MAX_BLOCKED_RECOVERY_TRAVEL)
	return planar_travel.length_squared() <= margin * margin \
		and Vector2(platform_velocity.x, platform_velocity.z).is_zero_approx()


func _consume_slide_edge(slide_requested: bool) -> bool:
	if not slide_requested:
		return false
	match _state_key():
		GROUNDED_KEY:
			if _jump_anticipation_duration > 0.0:
				return false
			return _send_event(_event_slide)
		AIRBORNE_KEY:
			_roll_buffer_timer = maxf(0.0, roll_buffer_window)
	return false


func _update_grounded(delta: float, jump_requested: bool) -> void:
	_update_planar_velocity(delta)
	if jump_requested and is_on_floor() and _jump_anticipation_duration <= 0.0:
		_jump_anticipation_duration = maxf(0.0, jump_anticipation_seconds)
		if _jump_anticipation_duration == 0.0:
			_launch_grounded_jump()
	if _jump_anticipation_duration > 0.0:
		if _jump_anticipation_elapsed > 0.0 and is_equal_approx(_jump_anticipation_elapsed, _jump_anticipation_duration):
			_launch_grounded_jump()
		else:
			_jump_anticipation_elapsed = minf(_jump_anticipation_elapsed + delta, _jump_anticipation_duration)


func _launch_grounded_jump() -> bool:
	if not _send_event(_event_jump):
		return false
	_clear_jump_anticipation()
	velocity.y = maxf(0.0, jump_velocity)
	_just_jumped = true
	return true


func _clear_jump_anticipation() -> void:
	_jump_anticipation_elapsed = 0.0
	_jump_anticipation_duration = 0.0


func _update_airborne(delta: float) -> void:
	_update_planar_velocity(delta)


func _update_sliding(delta: float, jump_requested: bool, began_slide: bool) -> void:
	if not _slide_button_down and not began_slide:
		_send_event(_event_slide_finished if is_on_floor() else _event_left_support)
		if _state_key() == GROUNDED_KEY:
			_update_grounded(delta, jump_requested)
		else:
			_update_airborne(delta)
		return
	_slide_timer -= delta
	_slide_speed = maxf(0.0, _slide_speed - maxf(0.0, slide_deceleration) * delta)
	velocity.x = _slide_direction.x * _slide_speed + _external_drift_velocity.x
	velocity.z = _slide_direction.z * _slide_speed + _external_drift_velocity.z


func _update_rolling(delta: float) -> void:
	_roll_timer -= delta
	velocity.x = _roll_direction.x * maxf(0.0, roll_speed)
	velocity.z = _roll_direction.z * maxf(0.0, roll_speed)


func _update_planar_velocity(delta: float) -> void:
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var grounded_before_move := is_on_floor() and _state_key() != AIRBORNE_KEY
	var max_speed := maxf(0.0, jog_speed)
	if grounded_before_move and is_finite(_external_speed_cap):
		max_speed = minf(max_speed, _external_speed_cap)
	var target := _intent_direction * max_speed + _external_drift_velocity
	var acceleration := ground_acceleration if grounded_before_move else air_acceleration
	if _intent_direction.is_zero_approx():
		acceleration = ground_braking if grounded_before_move else air_braking
	var traction := _GROUND_TRACTION if grounded_before_move else 0.0
	planar_velocity = Steering.planar_velocity(planar_velocity, target, acceleration, traction, delta)
	velocity.x = planar_velocity.x
	velocity.z = planar_velocity.z


func _resolve_locomotion_state(vertical_speed_before_move: float) -> void:
	var grounded_now := is_on_floor()
	match _state_key():
		GROUNDED_KEY:
			if not grounded_now:
				if _jump_anticipation_duration > 0.0 and _launch_grounded_jump():
					_jump_lift_pending_motion = true
				else:
					_send_event(_event_left_support)
		AIRBORNE_KEY:
			if grounded_now:
				var roll_requested := _roll_buffer_timer > 0.0
				_roll_landing_speed = vertical_speed_before_move
				if not roll_requested or not _send_event(_event_roll_landed):
					_send_event(_event_landed)
				_roll_buffer_timer = 0.0
				_roll_landing_speed = 0.0
		SLIDING_KEY:
			_resolve_sliding()
		ROLLING_KEY:
			_resolve_rolling()
	if grounded_now:
		velocity.y = minf(velocity.y, 0.0)


func _resolve_sliding() -> void:
	if not is_on_floor():
		_send_event(_event_left_support)
	elif _slide_expired():
		_send_event(_event_slide_finished)


func _resolve_rolling() -> void:
	if not is_on_floor():
		_send_event(_event_left_support)
	elif _roll_expired():
		_send_event(_event_roll_finished)


func _update_facing(travelled: Vector3, delta: float) -> float:
	var direction := Vector3(travelled.x, 0.0, travelled.z)
	var heading_speed := turn_speed
	if not _is_action_state(_state_key()):
		var travel_facing := _intent_facing.is_zero_approx()
		direction = _intent_direction if travel_facing else _intent_facing
		if is_on_wall() and not _intent_direction.is_zero_approx():
			var normal := get_wall_normal()
			normal.y = 0.0
			normal = normal.normalized()
			var inward := -_intent_direction.normalized().dot(normal)
			if inward >= _FRONTAL_WALL_DOT:
				direction = _intent_direction
				# A strafe can reach the wall while still facing across the approach.
				# Catch the contact heading promptly without turning before impact.
				if not travel_facing:
					heading_speed *= _FRONTAL_WALL_TURN_MULTIPLIER
			elif travel_facing and inward > 0.0:
				direction = direction.slide(normal)
	if direction.length_squared() < 0.0000000001:
		return 0.0
	var target_yaw := atan2(-direction.x, -direction.z)
	var current_yaw := global_rotation.y
	var yaw_delta := Steering.yaw_step(current_yaw, target_yaw, heading_speed, delta, _last_turn_sign)
	if not is_zero_approx(yaw_delta):
		_last_turn_sign = signf(yaw_delta)
		global_rotation.y = current_yaw + yaw_delta
	return yaw_delta


func _facing_direction() -> Vector3:
	var facing := -global_basis.z
	facing.y = 0.0
	return facing.normalized() if facing.length_squared() > 0.000001 else Vector3.FORWARD


func _request_fsm_reset() -> void:
	if _machine == null or _state_key() == AIRBORNE_KEY:
		return
	_send_event(_event_reset)


func _can_start_slide() -> bool:
	if _resolved_planar_speed < maxf(0.0, slide_min_speed) or _capsule == null:
		return false
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	return is_on_floor() and planar_velocity.length_squared() >= 0.0001


func _begin_slide() -> void:
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	_slide_direction = planar_velocity.normalized()
	_slide_speed = minf(
		maxf(planar_velocity.length() + maxf(0.0, slide_speed_boost),
			maxf(0.0, slide_min_launch_speed)),
		maxf(slide_min_speed, slide_max_speed)
	)
	_slide_timer = maxf(0.0, slide_duration)
	_set_capsule_height(slide_capsule_height)


func _begin_roll() -> void:
	if _capsule == null:
		return
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	_roll_direction = planar_velocity.normalized() if planar_velocity.length_squared() > 0.0001 \
		else Vector3(-global_basis.z.x, 0.0, -global_basis.z.z).normalized()
	if _roll_direction.length_squared() < 0.0001:
		_roll_direction = Vector3.FORWARD
	_roll_timer = maxf(0.0, roll_duration)
	_set_capsule_height(slide_capsule_height)


func _check_locomotion_guard(guard: StringName) -> ShFsmDecision:
	var accepted := false
	match guard:
		&"supported":
			accepted = is_on_floor()
		&"jump_accepted":
			accepted = is_on_floor() or _jump_anticipation_duration > 0.0
		&"unsupported":
			accepted = not is_on_floor()
		&"can_slide":
			accepted = _can_start_slide()
		&"slide_may_finish":
			accepted = not _slide_button_down or _slide_expired()
		&"roll_landing_ready":
			accepted = is_on_floor() and _capsule != null and _roll_buffer_timer > 0.0 \
				and _roll_landing_speed <= -maxf(0.0, roll_min_fall_speed)
		&"roll_expired":
			accepted = _roll_expired()
		_:
			return null
	return ShFsmDecision.allow() if accepted else ShFsmDecision.reject(guard)


func _slide_expired() -> bool:
	return _slide_timer <= 0.0 or _slide_speed <= 0.1


func _roll_expired() -> bool:
	return _roll_timer <= 0.0


func _on_locomotion_exit(state: StringName) -> void:
	if state == SLIDING_KEY:
		_slide_timer = 0.0
	elif state == ROLLING_KEY:
		_roll_timer = 0.0
	elif state == EXTERNAL_KEY:
		_clear_external_state()


func _clear_external_state() -> void:
	_external_supported = false
	_external_has_target = false
	_external_use_velocity = false
	_external_target_position = Vector3.ZERO
	_external_velocity_hint = Vector3.ZERO
	_external_facing = Vector3.ZERO
	_external_preparation_load = 0.0


func _on_locomotion_enter(state: StringName) -> void:
	if state == SLIDING_KEY:
		_begin_slide()
	elif state == ROLLING_KEY:
		_begin_roll()


func _set_capsule_height(height: float) -> void:
	if _capsule == null or _body_collider == null:
		return
	_capsule.height = maxf(2.0 * _capsule.radius, height)
	_body_collider.position.y = _capsule.height * 0.5


func _restore_standing_if_clear() -> void:
	if _capsule == null or _standing_clearance == null:
		return
	if _capsule.height >= _standing_capsule_height - 0.001:
		return
	if _has_standing_clearance():
		_set_capsule_height(_standing_capsule_height)


func _has_standing_clearance() -> bool:
	if _standing_clearance == null or get_world_3d() == null:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _standing_clearance
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var center := global_position + Vector3.UP * (_standing_capsule_height * 0.5 + 0.025)
	query.transform = Transform3D(global_basis.orthonormalized(), center)
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _state_key() -> StringName:
	var state := _machine.current_state() if _machine != null else null
	return state.key if state != null else &""


func _is_supported_state(state_key: StringName) -> bool:
	if state_key == EXTERNAL_KEY:
		return _external_supported
	return state_key == GROUNDED_KEY or state_key == SLIDING_KEY or state_key == ROLLING_KEY


func _is_action_state(state_key: StringName) -> bool:
	return state_key == SLIDING_KEY or state_key == ROLLING_KEY


func _send_event(event_id: ShFsmEventId) -> bool:
	var result := _machine.send(ShFsmEvent.new(event_id))
	if not result.accepted and result.code != ShFsmResult.Code.GUARD_REJECTED:
		push_warning("ShCharacter3D refused locomotion event '%s': %s" % [event_id.key, result.reason])
	return result.accepted


static func _locomotion_definition() -> ShFsmDefinition:
	if _shared_locomotion_definition != null:
		return _shared_locomotion_definition
	var builder := ShFsmBuilder.new()
	var events: Array[ShFsmEventId] = [
		_event_jump,
		_event_left_support,
		_event_landed,
		_event_slide,
		_event_slide_finished,
		_event_roll_landed,
		_event_roll_finished,
		_event_reset,
		_event_launch,
		_event_enter_external,
		_event_exit_external,
	]
	for state: ShFsmStateId in [_state_grounded, _state_airborne, _state_sliding, _state_rolling, _state_external]:
		builder.add_state(state)
	for event in events:
		builder.add_event(event)
	builder.add_transition(ShFsmTransition.new(
		&"jump_from_ground", _state_grounded, _event_jump, _state_airborne, [&"jump_accepted"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"leave_ground_support", _state_grounded, _event_left_support, _state_airborne, [&"unsupported"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"land", _state_airborne, _event_landed, _state_grounded, [&"supported"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"land_into_roll", _state_airborne, _event_roll_landed, _state_rolling, [&"roll_landing_ready"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"begin_slide", _state_grounded, _event_slide, _state_sliding, [&"can_slide"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"finish_slide", _state_sliding, _event_slide_finished, _state_grounded,
		[&"slide_may_finish", &"supported"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"fall_while_sliding", _state_sliding, _event_left_support, _state_airborne, [&"unsupported"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"finish_roll", _state_rolling, _event_roll_finished, _state_grounded,
		[&"roll_expired", &"supported"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"fall_while_rolling", _state_rolling, _event_left_support, _state_airborne, [&"unsupported"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"reset_grounded", _state_grounded, _event_reset, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"reset_sliding", _state_sliding, _event_reset, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"reset_rolling", _state_rolling, _event_reset, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"launch_from_ground", _state_grounded, _event_launch, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"launch_from_slide", _state_sliding, _event_launch, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"launch_from_roll", _state_rolling, _event_launch, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"enter_external_from_ground", _state_grounded, _event_enter_external, _state_external
	))
	builder.add_transition(ShFsmTransition.new(
		&"enter_external_from_airborne", _state_airborne, _event_enter_external, _state_external
	))
	builder.add_transition(ShFsmTransition.new(
		&"enter_external_from_slide", _state_sliding, _event_enter_external, _state_external
	))
	builder.add_transition(ShFsmTransition.new(
		&"enter_external_from_roll", _state_rolling, _event_enter_external, _state_external
	))
	builder.add_transition(ShFsmTransition.new(
		&"exit_external", _state_external, _event_exit_external, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"launch_from_external", _state_external, _event_launch, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"reset_external", _state_external, _event_reset, _state_airborne
	))
	var built := builder.build(_state_airborne)
	if built.definition == null:
		push_error("ShCharacter3D locomotion graph is invalid: %s" % ", ".join(built.errors))
		return null
	_shared_locomotion_definition = built.definition
	return _shared_locomotion_definition


func _emit_motion_updated() -> void:
	_emitting_motion = true
	motion_updated.emit(snapshot())
	_emitting_motion = false


static func _is_finite_pose(pose: Transform3D) -> bool:
	return pose.origin.is_finite() and pose.basis.x.is_finite() \
		and pose.basis.y.is_finite() and pose.basis.z.is_finite()
