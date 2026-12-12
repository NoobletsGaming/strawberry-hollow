class_name ShFsmSnapshot
extends RefCounted

## A detached point-in-time view of one machine's committed state.

var _started: bool = false
var started: bool:
	get:
		return _started
var _state: ShFsmStateId
var state: ShFsmStateId:
	get:
		return _state
var _elapsed_seconds: float = 0.0
var elapsed_seconds: float:
	get:
		return _elapsed_seconds
var _revision: int = 0
var revision: int:
	get:
		return _revision


func _init(
	is_started: bool = false,
	current: ShFsmStateId = null,
	elapsed: float = 0.0,
	state_revision: int = 0
) -> void:
	_started = is_started
	_state = current
	_elapsed_seconds = elapsed
	_revision = state_revision
