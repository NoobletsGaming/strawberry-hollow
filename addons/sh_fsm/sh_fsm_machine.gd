class_name ShFsmMachine
extends RefCounted

## Per-owner dispatcher over a shared, immutable ShFsmDefinition.
##
## A machine has no scene-tree or frame processing. Its owner explicitly calls
## start(), send(), and advance(). Callbacks are synchronous. Nested writes
## return BUSY while a write or callback is in progress.

## Emitted for accepted outer start and send outcomes after recording history.
signal transitioned(result: ShFsmResult)

## Emitted for refused outer start and send outcomes after recording history.
signal rejected(result: ShFsmResult)

var _definition: ShFsmDefinition
var _hooks: ShFsmHooks
var _started: bool = false
var _state: ShFsmStateId
var _elapsed_seconds: float = 0.0
var _revision: int = 0
var _busy: bool = false
var _history_capacity: int = 0
var _history: Array[ShFsmResult] = []
var _history_next: int = 0


func _init(
	definition: ShFsmDefinition,
	hooks: ShFsmHooks,
	history_capacity: int = 0
) -> void:
	_definition = definition
	_hooks = hooks
	_history_capacity = maxi(0, history_capacity)


## Enter the definition's initial state once. Initial entry advances revision
## to 1 and invokes enter_state(result, null) after the state is committed.
func start() -> ShFsmResult:
	if _busy:
		return _result(ShFsmResult.Code.BUSY, &"busy")
	_busy = true
	if _started:
		return _finish(_result(ShFsmResult.Code.ALREADY_STARTED, &"already_started"))
	if _definition == null or _definition.initial == null:
		return _finish(_result(ShFsmResult.Code.INVALID_INPUT, &"invalid_definition"))
	var initial: ShFsmStateId = _definition.initial
	if initial.key == &"":
		return _finish(_result(ShFsmResult.Code.INVALID_INPUT, &"invalid_initial_state"))
	_state = initial
	_started = true
	_elapsed_seconds = 0.0
	_revision += 1
	var change := _result(
		ShFsmResult.Code.ACCEPTED,
		&""
	)
	if _hooks != null:
		_hooks.enter_state(change, null)
	return _finish(change)


## Dispatch an event from the current state. A refused transition leaves the
## state, elapsed time, and revision unchanged.
func send(event: ShFsmEvent) -> ShFsmResult:
	if _busy:
		return _result(ShFsmResult.Code.BUSY, &"busy", _state)
	_busy = true
	if event == null or event.id == null or event.id.key == &"":
		return _finish(_result(ShFsmResult.Code.INVALID_INPUT, &"invalid_event", _state))
	if _definition == null:
		return _finish(_result(ShFsmResult.Code.INVALID_INPUT, &"invalid_definition", _state, event.id))
	if not _started:
		return _finish(_result(ShFsmResult.Code.NOT_STARTED, &"not_started", null, event.id))
	var event_id: ShFsmEventId = event.id
	if not _definition.has_event(event_id):
		return _finish(_result(ShFsmResult.Code.UNKNOWN_EVENT, &"unknown_event", _state, event_id))
	var source: ShFsmStateId = _state
	var edge: ShFsmTransition = _definition.find_transition(source, event_id)
	if edge == null:
		return _finish(_result(ShFsmResult.Code.NO_TRANSITION, &"no_transition", source, event_id))
	var before := snapshot() if not edge.guards.is_empty() else null
	for guard_key: StringName in edge.guards:
		var decision: ShFsmDecision
		if _hooks != null:
			decision = _hooks.check(guard_key, before, event)
		if decision == null:
			return _finish(_result(
				ShFsmResult.Code.MISSING_GUARD, &"missing_guard", source, event_id,
				edge, guard_key
			))
		if not decision.allowed:
			var denial := decision.reason if decision.reason != &"" else &"guard_rejected"
			return _finish(_result(
				ShFsmResult.Code.GUARD_REJECTED, denial, source, event_id,
				edge, guard_key
			))
	var change := _result(
		ShFsmResult.Code.ACCEPTED,
		&"",
		source,
		event_id,
		edge
	)
	if _hooks != null:
		_hooks.exit_state(change, event)
	_state = edge.target
	_elapsed_seconds = 0.0
	_revision += 1
	if _hooks != null:
		_hooks.enter_state(change, event)
	return _finish(change)


## Add finite, nonnegative elapsed time. This does not change revision or call
## hooks. Zero is a successful no-op.
func advance(delta_seconds: float) -> ShFsmResult.Code:
	if _busy:
		return ShFsmResult.Code.BUSY
	if not is_finite(delta_seconds) or delta_seconds < 0.0:
		return ShFsmResult.Code.INVALID_DELTA
	if not _started:
		return ShFsmResult.Code.NOT_STARTED
	var next_elapsed := _elapsed_seconds + delta_seconds
	if not is_finite(next_elapsed) or next_elapsed < _elapsed_seconds:
		return ShFsmResult.Code.INVALID_DELTA
	if delta_seconds != 0.0:
		_elapsed_seconds = next_elapsed
	return ShFsmResult.Code.ACCEPTED


## Current immutable state ID. Returns null before start().
func current_state() -> ShFsmStateId:
	return _state


func elapsed_seconds() -> float:
	return _elapsed_seconds


## A detached snapshot of the committed machine state.
func snapshot() -> ShFsmSnapshot:
	return ShFsmSnapshot.new(_started, _state, _elapsed_seconds, _revision)


## A detached, oldest-first copy of retained start/send outcomes.
func history() -> Array[ShFsmResult]:
	var records: Array[ShFsmResult] = []
	var size := _history.size()
	if _history_capacity <= 0 or size == 0:
		return records
	var oldest := _history_next if size == _history_capacity else 0
	for offset in size:
		records.append(_history[(oldest + offset) % size])
	return records


func _result(
	code: ShFsmResult.Code,
	reason: StringName,
	source: ShFsmStateId = null,
	event_id: ShFsmEventId = null,
	edge: ShFsmTransition = null,
	guard: StringName = &""
) -> ShFsmResult:
	var result_target := edge.target if edge != null else (_state if code == ShFsmResult.Code.ACCEPTED else null)
	var transition_key := edge.key if edge != null else &""
	var transition_tag := edge.tag if edge != null else &""
	var result_revision := _revision + 1 if code == ShFsmResult.Code.ACCEPTED and edge != null else _revision
	return ShFsmResult.new(
		code, reason, guard, source, event_id, result_target, transition_key, transition_tag,
		_elapsed_seconds, result_revision
	)


func _finish(result: ShFsmResult) -> ShFsmResult:
	_record(result)
	if result.accepted:
		transitioned.emit(result)
	else:
		rejected.emit(result)
	_busy = false
	return result


func _record(result: ShFsmResult) -> void:
	if _history_capacity <= 0:
		return
	if _history.size() < _history_capacity:
		_history.append(result)
	else:
		_history[_history_next] = result
	_history_next = (_history_next + 1) % _history_capacity
