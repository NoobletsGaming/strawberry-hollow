class_name ShCharacterSnapshot
extends RefCounted

## Point-in-time motion facts published after the body resolves a physics tick.
## Treat these fields as read-only; every snapshot is a detached value object.

var _grounded: bool
var _speed: float
var _vertical_speed: float
var _facing: Vector3
var _was_reset: bool
var _sliding: bool
var _rolling: bool
var _local_travel: Vector2
var _local_velocity: Vector2
var _local_intent: Vector2
var _yaw_delta: float
var _jump_anticipation: float
var _just_jumped: bool

var grounded: bool:
	get:
		return _grounded
var speed: float:
	get:
		return _speed
var vertical_speed: float:
	get:
		return _vertical_speed
var facing: Vector3:
	get:
		return _facing
var was_reset: bool:
	get:
		return _was_reset
var sliding: bool:
	get:
		return _sliding
var rolling: bool:
	get:
		return _rolling
## Resolved planar travel in metres, with X right and Y forward.
var local_travel: Vector2:
	get:
		return _local_travel
## Resolved planar velocity in metres per second, with X right and Y forward.
var local_velocity: Vector2:
	get:
		return _local_velocity
## Sampled movement request with X right, Y forward and length at most 1.
var local_intent: Vector2:
	get:
		return _local_intent
## The latest physics tick's signed turn in radians. Positive turns left.
var yaw_delta: float:
	get:
		return _yaw_delta
## Progress through a grounded jump preparation, or zero while inactive.
var jump_anticipation: float:
	get:
		return _jump_anticipation
## True on the physics tick when an accepted jump launches.
var just_jumped: bool:
	get:
		return _just_jumped


func _init(
	grounded_value: bool = false,
	speed_value: float = 0.0,
	vertical_speed_value: float = 0.0,
	facing_value: Vector3 = Vector3.FORWARD,
	was_reset_value: bool = false,
	sliding_value: bool = false,
	rolling_value: bool = false,
	local_travel_value: Vector2 = Vector2.ZERO,
	local_velocity_value: Vector2 = Vector2.ZERO,
	local_intent_value: Vector2 = Vector2.ZERO,
	yaw_delta_value: float = 0.0,
	jump_anticipation_value: float = 0.0,
	just_jumped_value: bool = false
) -> void:
	_grounded = grounded_value
	_speed = speed_value
	_vertical_speed = vertical_speed_value
	_facing = facing_value
	_was_reset = was_reset_value
	_sliding = sliding_value
	_rolling = rolling_value
	_local_travel = local_travel_value
	_local_velocity = local_velocity_value
	_local_intent = local_intent_value
	_yaw_delta = yaw_delta_value
	_jump_anticipation = jump_anticipation_value
	_just_jumped = just_jumped_value
