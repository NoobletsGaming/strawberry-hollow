class_name ShCharacter3D
extends CharacterBody3D

## Reusable, world-space locomotion for a foot-origin CharacterBody3D.
## Intent is sampled by the caller and motion is resolved only in physics.

signal motion_updated(state: ShCharacterSnapshot)

const GROUNDED_KEY: StringName = &"grounded"
const AIRBORNE_KEY: StringName = &"airborne"

const _GROUND_TRACTION := 8.0
const _FRONTAL_WALL_DOT := 0.94 # Within about 20 degrees of straight into the wall.

static var _state_grounded := ShFsmStateId.new(GROUNDED_KEY)
static var _state_airborne := ShFsmStateId.new(AIRBORNE_KEY)
static var _event_jump := ShFsmEventId.new(&"jump")
static var _event_left_support := ShFsmEventId.new(&"left_support")
static var _event_landed := ShFsmEventId.new(&"landed")
static var _event_reset := ShFsmEventId.new(&"reset")
static var _shared_locomotion_definition: ShFsmDefinition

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
var _jump_button_down: bool = false
var _jump_edge_pending: bool = false
var _slide_button_down: bool = false
var _slide_edge_pending: bool = false
var _resolved_planar_speed: float = 0.0
var _was_reset: bool = false
var _sliding: bool = false
var _slide_timer: float = 0.0
var _slide_direction: Vector3 = Vector3.FORWARD
var _slide_speed: float = 0.0
var _rolling: bool = false
var _roll_timer: float = 0.0
var _roll_buffer_timer: float = 0.0
var _roll_direction: Vector3 = Vector3.FORWARD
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
	_machine = ShFsmMachine.new(_locomotion_definition(), null)
	var started := _machine.start()
	if not started.accepted:
		push_error("ShCharacter3D could not start its locomotion machine: %s" % started.reason)


## Set a world-space horizontal direction. Its magnitude is preserved up to 1,
## so a caller can supply analog stick strength or WALK_INPUT magnitude.
## `jump_pressed` and `slide_pressed` are held levels and edge-detected here.
## The latter uses the caller's shared C/Ctrl action for slide and roll.
func set_intent(direction: Vector3, jump_pressed: bool, slide_pressed: bool = false) -> void:
	if _emitting_motion:
		push_warning("ShCharacter3D.set_intent() cannot run inside a motion update callback.")
		return
	var planar := Vector3(direction.x, 0.0, direction.z)
	if not planar.is_finite():
		planar = Vector3.ZERO
	_intent_direction = planar.limit_length(1.0)
	if jump_pressed and not _jump_button_down:
		_jump_edge_pending = true
	_jump_button_down = jump_pressed
	if slide_pressed and not _slide_button_down:
		_slide_edge_pending = true
	_slide_button_down = slide_pressed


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
	_intent_direction = Vector3.ZERO
	_jump_button_down = false
	_jump_edge_pending = false
	_slide_button_down = false
	_slide_edge_pending = false
	_sliding = false
	_slide_timer = 0.0
	_slide_speed = 0.0
	_rolling = false
	_roll_timer = 0.0
	_roll_buffer_timer = 0.0
	_resolved_planar_speed = 0.0
	_was_reset = true
	_request_fsm_reset()
	_restore_standing_if_clear()
	_emit_motion_updated()


## Return a detached snapshot of the latest resolved state.
func snapshot() -> ShCharacterSnapshot:
	var facing := -global_basis.z
	facing.y = 0.0
	if facing.length_squared() > 0.000001:
		facing = facing.normalized()
	else:
		facing = Vector3.FORWARD
	return ShCharacterSnapshot.new(
		_state_key() == GROUNDED_KEY,
		_resolved_planar_speed,
		velocity.y,
		facing,
		_was_reset,
		_sliding,
		_rolling
	)


func _physics_process(delta: float) -> void:
	if _machine == null or _resolving_physics:
		return
	_resolving_physics = true
	var jump_requested := _jump_edge_pending
	_jump_edge_pending = false
	var slide_requested := _slide_edge_pending
	_slide_edge_pending = false
	_roll_buffer_timer = maxf(0.0, _roll_buffer_timer - delta)
	var began_slide := false
	if slide_requested and not _sliding and not _rolling:
		if is_on_floor():
			began_slide = _start_slide()
		else:
			_roll_buffer_timer = maxf(0.0, roll_buffer_window)
	if _sliding and not _slide_button_down and not began_slide:
		_sliding = false
		_slide_timer = 0.0

	if is_on_floor():
		velocity.y = minf(velocity.y, 0.0)
	else:
		velocity.y -= gravity * delta

	if _sliding:
		_slide_timer -= delta
		_slide_speed = maxf(0.0, _slide_speed - maxf(0.0, slide_deceleration) * delta)
		velocity.x = _slide_direction.x * _slide_speed
		velocity.z = _slide_direction.z * _slide_speed
		if _slide_timer <= 0.0 or _slide_speed <= 0.1:
			_sliding = false
	elif _rolling:
		_roll_timer -= delta
		velocity.x = _roll_direction.x * maxf(0.0, roll_speed)
		velocity.z = _roll_direction.z * maxf(0.0, roll_speed)
		if _roll_timer <= 0.0:
			_rolling = false
	else:
		_update_planar_velocity(delta)
		if jump_requested and is_on_floor() and _state_key() == GROUNDED_KEY:
			var result := _machine.send(ShFsmEvent.new(_event_jump))
			if result.accepted:
				velocity.y = maxf(0.0, jump_velocity)
	var vertical_speed_before_move := velocity.y
	var start_position := global_position
	move_and_slide()
	_resolve_locomotion_state(vertical_speed_before_move)
	if _sliding and not is_on_floor():
		_sliding = false
		_slide_timer = 0.0
	if not _sliding and not _rolling:
		_restore_standing_if_clear()
	var travelled := global_position - start_position
	var planar_travelled := Vector2(travelled.x, travelled.z).length()
	_resolved_planar_speed = planar_travelled / delta if delta > 0.0 else 0.0
	_update_facing(travelled, delta)
	_was_reset = false
	_emit_motion_updated()
	_resolving_physics = false


func _update_planar_velocity(delta: float) -> void:
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var target := _intent_direction * maxf(0.0, jog_speed)
	var grounded_before_move := is_on_floor()
	var acceleration := ground_acceleration if grounded_before_move else air_acceleration
	if _intent_direction.is_zero_approx():
		acceleration = ground_braking if grounded_before_move else air_braking
	elif grounded_before_move:
		# Redirect existing momentum without changing acceleration from rest.
		var redirected := target.normalized() * planar_velocity.length()
		planar_velocity = planar_velocity.lerp(redirected, minf(_GROUND_TRACTION * delta, 1.0))
	planar_velocity = planar_velocity.move_toward(target, maxf(0.0, acceleration) * delta)
	velocity.x = planar_velocity.x
	velocity.z = planar_velocity.z


func _resolve_locomotion_state(vertical_speed_before_move: float) -> void:
	var grounded_now := is_on_floor()
	if _rolling and not grounded_now:
		_rolling = false
		_roll_timer = 0.0
	match _state_key():
		GROUNDED_KEY:
			if not grounded_now:
				_machine.send(ShFsmEvent.new(_event_left_support))
		AIRBORNE_KEY:
			if grounded_now:
				var result := _machine.send(ShFsmEvent.new(_event_landed))
				var roll_accepted := _roll_buffer_timer > 0.0 \
					and vertical_speed_before_move <= -maxf(0.0, roll_min_fall_speed)
				_roll_buffer_timer = 0.0
				if result.accepted and roll_accepted:
					_start_roll()
	if grounded_now:
		velocity.y = minf(velocity.y, 0.0)


func _update_facing(travelled: Vector3, delta: float) -> void:
	var direction := Vector3(travelled.x, 0.0, travelled.z)
	if not _sliding and not _rolling:
		if _intent_direction.is_zero_approx():
			return
		direction = _intent_direction
		if is_on_wall():
			# A small residual slide at a frontal impact is not a request to turn.
			var normal := get_wall_normal()
			normal.y = 0.0
			var inward := -direction.normalized().dot(normal.normalized())
			if inward > 0.0 and inward < _FRONTAL_WALL_DOT:
				direction = direction.slide(normal.normalized())
	if direction.length_squared() < 0.0000000001:
		return
	var target_yaw := atan2(-direction.x, -direction.z)
	global_rotation.y = rotate_toward(global_rotation.y, target_yaw, maxf(0.0, turn_speed) * delta)


func _request_fsm_reset() -> void:
	if _machine == null or _state_key() == AIRBORNE_KEY:
		return
	var result := _machine.send(ShFsmEvent.new(_event_reset))
	if not result.accepted:
		push_warning("ShCharacter3D could not reset its locomotion state: %s" % result.reason)


func _start_slide() -> bool:
	if _resolved_planar_speed < maxf(0.0, slide_min_speed) or _capsule == null:
		return false
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	if planar_velocity.length_squared() < 0.0001:
		return false
	_slide_direction = planar_velocity.normalized()
	_slide_speed = minf(
		maxf(planar_velocity.length() + maxf(0.0, slide_speed_boost),
			maxf(0.0, slide_min_launch_speed)),
		maxf(slide_min_speed, slide_max_speed)
	)
	_slide_timer = maxf(0.0, slide_duration)
	_sliding = true
	_set_capsule_height(slide_capsule_height)
	return true


func _start_roll() -> void:
	if _capsule == null:
		return
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	_roll_direction = planar_velocity.normalized() if planar_velocity.length_squared() > 0.0001 \
		else Vector3(-global_basis.z.x, 0.0, -global_basis.z.z).normalized()
	if _roll_direction.length_squared() < 0.0001:
		_roll_direction = Vector3.FORWARD
	_roll_timer = maxf(0.0, roll_duration)
	_rolling = true
	_set_capsule_height(slide_capsule_height)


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


static func _locomotion_definition() -> ShFsmDefinition:
	if _shared_locomotion_definition != null:
		return _shared_locomotion_definition
	var builder := ShFsmBuilder.new()
	var events: Array[ShFsmEventId] = [
		_event_jump,
		_event_left_support,
		_event_landed,
		_event_reset,
	]
	for state: ShFsmStateId in [_state_grounded, _state_airborne]:
		builder.add_state(state)
	for event in events:
		builder.add_event(event)
	builder.add_transition(ShFsmTransition.new(
		&"jump_from_ground", _state_grounded, _event_jump, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"leave_support", _state_grounded, _event_left_support, _state_airborne
	))
	builder.add_transition(ShFsmTransition.new(
		&"land", _state_airborne, _event_landed, _state_grounded
	))
	builder.add_transition(ShFsmTransition.new(
		&"reset_grounded", _state_grounded, _event_reset, _state_airborne
	))
	var built := builder.build(_state_airborne)
	if built.definition == null:
		push_error("ShCharacter3D locomotion graph is invalid: %s" % ", ".join(built.errors))
	return built.definition


func _emit_motion_updated() -> void:
	_emitting_motion = true
	motion_updated.emit(snapshot())
	_emitting_motion = false


static func _is_finite_pose(pose: Transform3D) -> bool:
	return pose.origin.is_finite() and pose.basis.x.is_finite() \
		and pose.basis.y.is_finite() and pose.basis.z.is_finite()
