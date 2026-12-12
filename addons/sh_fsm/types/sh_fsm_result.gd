class_name ShFsmResult
extends RefCounted

## The detached outcome of start() or send(). `elapsed_seconds` is the
## duration of the source state before an accepted transition, or the
## unchanged current-state duration on rejection.

enum Code {
	ACCEPTED,
	NOT_STARTED,
	ALREADY_STARTED,
	UNKNOWN_EVENT,
	NO_TRANSITION,
	GUARD_REJECTED,
	MISSING_GUARD,
	INVALID_INPUT,
	INVALID_DELTA,
	BUSY,
}

var _accepted: bool = false
var accepted: bool:
	get:
		return _accepted
var _code: Code = Code.INVALID_INPUT
var code: Code:
	get:
		return _code
var _reason: StringName = &""
var reason: StringName:
	get:
		return _reason
var _guard: StringName = &""
var guard: StringName:
	get:
		return _guard
var _source: ShFsmStateId
var source: ShFsmStateId:
	get:
		return _source
var _event: ShFsmEventId
var event: ShFsmEventId:
	get:
		return _event
var _target: ShFsmStateId
var target: ShFsmStateId:
	get:
		return _target
var _transition: StringName = &""
var transition: StringName:
	get:
		return _transition
var _tag: StringName = &""
var tag: StringName:
	get:
		return _tag
var _elapsed_seconds: float = 0.0
var elapsed_seconds: float:
	get:
		return _elapsed_seconds
var _revision: int = 0
var revision: int:
	get:
		return _revision


func _init(
	result_code: Code = Code.INVALID_INPUT,
	result_reason: StringName = &"",
	failed_guard: StringName = &"",
	source_id: ShFsmStateId = null,
	event_id: ShFsmEventId = null,
	target_id: ShFsmStateId = null,
	transition_key: StringName = &"",
	transition_tag: StringName = &"",
	prior_elapsed_seconds: float = 0.0,
	state_revision: int = 0
) -> void:
	_code = result_code
	_accepted = result_code == Code.ACCEPTED
	_reason = result_reason
	_guard = failed_guard
	_source = source_id
	_event = event_id
	_target = target_id
	_transition = transition_key
	_tag = transition_tag
	_elapsed_seconds = prior_elapsed_seconds
	_revision = state_revision
