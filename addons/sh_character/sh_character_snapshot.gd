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


func _init(
	grounded_value: bool = false,
	speed_value: float = 0.0,
	vertical_speed_value: float = 0.0,
	facing_value: Vector3 = Vector3.FORWARD,
	was_reset_value: bool = false,
	sliding_value: bool = false,
	rolling_value: bool = false
) -> void:
	_grounded = grounded_value
	_speed = speed_value
	_vertical_speed = vertical_speed_value
	_facing = facing_value
	_was_reset = was_reset_value
	_sliding = sliding_value
	_rolling = rolling_value
