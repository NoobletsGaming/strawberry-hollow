extends "res://tests/sandboxed_test.gd"
## Checks post-lifecycle observation order, detached bounded history, late
## readers, observer reentry, replay, per-machine isolation, and payload release.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter sh_fsm


class ObservationFormat:
	static func code_name(code: ShFsmResult.Code) -> String:
		return String(ShFsmResult.Code.keys()[int(code)]).to_lower()

	static func result_summary(result: ShFsmResult) -> Array:
		return [
			int(result.code), result.reason, result.guard,
			result.source.key if result.source != null else &"",
			result.event.key if result.event != null else &"",
			result.target.key if result.target != null else &"",
			result.transition, result.tag, result.elapsed_seconds, result.revision,
		]


class AuditHooks extends ShFsmHooks:
	var timeline: Array[String]
	var reject_guard: StringName = &""
	var reject_reason: StringName = &"blocked"

	func _init(log: Array[String] = []) -> void:
		timeline = log

	func check(guard: StringName, _before: ShFsmSnapshot, _event: ShFsmEvent) -> ShFsmDecision:
		timeline.append("check:%s" % guard)
		if guard == reject_guard:
			return ShFsmDecision.reject(reject_reason)
		return ShFsmDecision.allow()

	func exit_state(change: ShFsmResult, event: ShFsmEvent) -> void:
		timeline.append("exit:%s>%s:%s" % [change.source.key, change.target.key, event.id.key])

	func enter_state(change: ShFsmResult, event: ShFsmEvent) -> void:
		var event_key := String(event.id.key) if event != null and event.id != null else "none"
		timeline.append("enter:%s:%s" % [change.target.key, event_key])


class Observer extends RefCounted:
	var timeline: Array[String]
	var _machine_ref: WeakRef
	var reenter := false
	var nested_codes: Array[Array] = []
	var signal_summaries: Array[Array] = []
	var snapshots_seen: Array[Array] = []
	var history_sizes_seen: Array[int] = []

	func _init(log: Array[String] = []) -> void:
		timeline = log

	func bind_machine(machine: ShFsmMachine) -> void:
		_machine_ref = weakref(machine)

	func on_transitioned(result: ShFsmResult) -> void:
		_observe(&"transitioned", result)

	func on_rejected(result: ShFsmResult) -> void:
		_observe(&"rejected", result)

	func _observe(kind: StringName, result: ShFsmResult) -> void:
		var machine := _machine()
		var code_name := ObservationFormat.code_name(result.code)
		timeline.append("signal:%s:%s" % [kind, code_name])
		signal_summaries.append([kind, ObservationFormat.result_summary(result)])
		if machine == null:
			snapshots_seen.append([false, &"", 0.0, 0, -1])
			history_sizes_seen.append(-1)
			return
		var view := machine.snapshot()
		snapshots_seen.append([
			view.started,
			view.state.key if view.state != null else &"",
			view.elapsed_seconds,
			view.revision,
			result.event.key if result.event != null else &"",
		])
		history_sizes_seen.append(machine.history().size())
		if reenter:
			nested_codes.append([
				int(machine.start().code),
				int(machine.send(ShFsmEvent.new(ShFsmEventId.new(&"complete"))).code),
				int(machine.advance(10.0)),
			])

	func _machine() -> ShFsmMachine:
		return _machine_ref.get_ref() as ShFsmMachine if _machine_ref != null else null


class TypedPayload extends RefCounted:
	var value: int

	func _init(number: int) -> void:
		value = number


class PayloadEvent extends ShFsmEvent:
	var payload: TypedPayload

	func _init(event_id: ShFsmEventId, data: TypedPayload) -> void:
		super(event_id)
		payload = data


var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_lifecycle_and_observer_reentry()
	_late_readers()
	_bounded_history()
	_history_capacity_modes()
	_independent_histories()
	_deterministic_replay()
	_payload_is_not_retained()
	print("=== SH_FSM OBSERVATIONS: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _definition() -> ShFsmDefinition:
	var builder := ShFsmBuilder.new()
	for state in [&"idle", &"working", &"done"]:
		builder.add_state(ShFsmStateId.new(state))
	for event in [&"launch", &"complete", &"reset", &"ignored"]:
		builder.add_event(ShFsmEventId.new(event))
	builder.add_transition(ShFsmTransition.new(&"begin_work",
		ShFsmStateId.new(&"idle"), ShFsmEventId.new(&"launch"), ShFsmStateId.new(&"working"),
		[&"can_start", &"has_ticket"], &"work"))
	builder.add_transition(ShFsmTransition.new(&"finish_work",
		ShFsmStateId.new(&"working"), ShFsmEventId.new(&"complete"), ShFsmStateId.new(&"done"),
		[&"may_finish"], &"finished"))
	builder.add_transition(ShFsmTransition.new(&"reset_work",
		ShFsmStateId.new(&"done"), ShFsmEventId.new(&"reset"), ShFsmStateId.new(&"idle")))
	var result := builder.build(ShFsmStateId.new(&"idle"))
	if result.definition == null:
		printerr("FAIL: observation test definition did not compile: %s" % [result.errors])
	return result.definition


func _new_machine(history_capacity: int, hooks: ShFsmHooks = null) -> ShFsmMachine:
	var actual_hooks := hooks if hooks != null else AuditHooks.new()
	return ShFsmMachine.new(_definition(), actual_hooks, history_capacity)


func _lifecycle_and_observer_reentry() -> void:
	var timeline: Array[String] = []
	var hooks := AuditHooks.new(timeline)
	var machine := _new_machine(8, hooks)
	var observer := Observer.new(timeline)
	observer.bind_machine(machine)
	observer.reenter = true
	machine.transitioned.connect(observer.on_transitioned)
	machine.rejected.connect(observer.on_rejected)

	var started := machine.start()
	var history_after_start := machine.history().size()
	var timeline_after_start := timeline.duplicate()
	var advanced := machine.advance(2.0)
	_check(started.code == ShFsmResult.Code.ACCEPTED and history_after_start == 1,
		"Initial entry is recorded in history")
	_check(advanced == ShFsmResult.Code.ACCEPTED and machine.history().size() == 1
		and timeline == timeline_after_start,
		"advance() changes neither signals nor history")

	var launch := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	var missing := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"undeclared")))
	_check(launch.accepted and missing.code == ShFsmResult.Code.UNKNOWN_EVENT,
		"An accepted transition and a refused command both produce observations")
	_check(timeline == [
		"enter:idle:none", "signal:transitioned:accepted",
		"check:can_start", "check:has_ticket", "exit:idle>working:launch",
		"enter:working:launch", "signal:transitioned:accepted",
		"signal:rejected:unknown_event",
	], "Lifecycle callbacks run before the corresponding signal: %s" % [timeline])
	_check(observer.signal_summaries.size() == 3 and observer.history_sizes_seen == [1, 2, 3],
		"History is updated before each outer result signal")
	_check(observer.nested_codes.size() == 3,
		"Each outer observer call attempted a nested write exactly once")
	for codes in observer.nested_codes:
		_check(codes == [ShFsmResult.Code.BUSY, ShFsmResult.Code.BUSY, ShFsmResult.Code.BUSY],
			"Nested start, send and advance return BUSY")
	_check(observer.signal_summaries.size() == 3 and machine.history().size() == 3,
		"Observer reentry emits no recursive signal and appends no nested record")
	_check(observer.snapshots_seen == [
		[true, &"idle", 0.0, 1, &""],
		[true, &"working", 0.0, 2, &"launch"],
		[true, &"working", 0.0, 2, &"undeclared"],
	], "Observers read the committed snapshot and outcome event after lifecycle work")
	_check(_event_keys(machine.history()) == [&"", &"launch", &"undeclared"],
		"History mirrors accepted start, accepted send, then refusal")
	var duplicate := machine.start()
	_check(duplicate.code == ShFsmResult.Code.ALREADY_STARTED and machine.history().back() == duplicate
		and timeline.back() == "signal:rejected:already_started" and machine.snapshot().revision == 2,
		"A repeated start records one rejection and preserves the revision")
	machine.transitioned.disconnect(observer.on_transitioned)
	machine.rejected.disconnect(observer.on_rejected)


func _late_readers() -> void:
	var hooks := AuditHooks.new()
	var machine := _new_machine(5, hooks)
	machine.start()
	machine.advance(1.5)
	machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	var late_snapshot := machine.snapshot()
	_check(late_snapshot.started and late_snapshot.state.key == &"working"
		and late_snapshot.elapsed_seconds == 0.0 and late_snapshot.revision == 2,
		"A late reader can pull the current state and revision")
	var observer := Observer.new()
	observer.bind_machine(machine)
	machine.transitioned.connect(observer.on_transitioned)
	machine.rejected.connect(observer.on_rejected)
	_check(observer.signal_summaries.is_empty(), "Connecting late does not replay earlier outcomes")
	machine.advance(4.25)
	_check(observer.signal_summaries.is_empty() and machine.history().size() == 2,
		"A late listener receives no update for elapsed-time accumulation")
	var complete := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"complete")))
	_check(complete.accepted and observer.signal_summaries.size() == 1
		and observer.signal_summaries[0][0] == &"transitioned",
		"A late listener receives only the next outer outcome")
	_check(observer.snapshots_seen == [[true, &"done", 0.0, 3, &"complete"]]
		and observer.history_sizes_seen == [3], "The late listener reads current state and already recorded history")
	machine.transitioned.disconnect(observer.on_transitioned)
	machine.rejected.disconnect(observer.on_rejected)


func _bounded_history() -> void:
	var machine := _new_machine(3)
	machine.start()
	machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	machine.send(ShFsmEvent.new(ShFsmEventId.new(&"complete")))
	machine.send(ShFsmEvent.new(ShFsmEventId.new(&"reset")))
	var refused := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"ignored")))
	var records := machine.history()
	_check(refused.code == ShFsmResult.Code.NO_TRANSITION and records.size() == 3,
		"History wraps at its configured capacity")
	_check(_event_keys(records) == [&"complete", &"reset", &"ignored"],
		"Wrapped history returns oldest-first, dropping the oldest result")
	_check(_codes(records) == [ShFsmResult.Code.ACCEPTED, ShFsmResult.Code.ACCEPTED,
		ShFsmResult.Code.NO_TRANSITION], "History preserves accepted and refused result order")
	_check(records[0].revision == 3 and records[1].revision == 4 and records[2].revision == 4,
		"History results retain their committed revision")
	records.clear()
	_check(machine.history().size() == 3 and _event_keys(machine.history()) == [&"complete", &"reset", &"ignored"],
		"Mutating the returned history array cannot mutate the machine's ring")


func _history_capacity_modes() -> void:
	var default_machine := ShFsmMachine.new(_definition(), AuditHooks.new())
	default_machine.start()
	_check(default_machine.history().is_empty(), "History is opt-in")
	for capacity in [0, -3]:
		var machine := _new_machine(capacity)
		var observer := Observer.new()
		observer.bind_machine(machine)
		machine.transitioned.connect(observer.on_transitioned)
		machine.rejected.connect(observer.on_rejected)
		machine.start()
		machine.advance(1.0)
		machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
		_check(machine.history().is_empty(), "Capacity %d disables history" % capacity)
		_check(observer.signal_summaries.size() == 2 and observer.history_sizes_seen == [0, 0],
			"Capacity %d still emits outer outcome signals without records" % capacity)
		machine.transitioned.disconnect(observer.on_transitioned)
		machine.rejected.disconnect(observer.on_rejected)

	var single := _new_machine(1)
	single.start()
	single.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	var only := single.history()
	_check(only.size() == 1 and only[0].code == ShFsmResult.Code.ACCEPTED
		and only[0].event.key == &"launch" and only[0].revision == 2,
		"Capacity one retains only the latest result")


func _independent_histories() -> void:
	var definition := _definition()
	var a := ShFsmMachine.new(definition, AuditHooks.new(), 1)
	var b := ShFsmMachine.new(definition, AuditHooks.new(), 3)
	a.start()
	a.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	b.start()
	b.send(ShFsmEvent.new(ShFsmEventId.new(&"ignored")))
	_check(_event_keys(a.history()) == [&"launch"] and _codes(a.history()) == [ShFsmResult.Code.ACCEPTED],
		"Machine A retains only its own one-entry history")
	_check(_event_keys(b.history()) == [&"", &"ignored"]
		and _codes(b.history()) == [ShFsmResult.Code.ACCEPTED, ShFsmResult.Code.NO_TRANSITION],
		"Machine B's separate ring retains its own start and refusal")
	_check(a.current_state().key == &"working" and b.current_state().key == &"idle",
		"Independent histories accompany independent state")


func _deterministic_replay() -> void:
	var with_history := _replay_trace(8)
	var repeated := _replay_trace(8)
	var without_history := _replay_trace(0)
	_check(with_history == repeated, "Identical inputs and guard decisions replay identical traces and outcomes")
	_check(with_history[0] == without_history[0] and with_history[1] == without_history[1]
		and with_history[3] == without_history[3],
		"Enabling history leaves callback/signal traces and final state unchanged")
	_check(with_history[2].size() == 4 and without_history[2].is_empty(),
		"History only changes which diagnostics are retained")


func _replay_trace(history_capacity: int) -> Array:
	var timeline: Array[String] = []
	var hooks := AuditHooks.new(timeline)
	var machine := _new_machine(history_capacity, hooks)
	var observer := Observer.new(timeline)
	observer.bind_machine(machine)
	machine.transitioned.connect(observer.on_transitioned)
	machine.rejected.connect(observer.on_rejected)
	machine.start()
	machine.advance(0.5)
	machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	machine.advance(0.25)
	hooks.reject_guard = &"may_finish"
	hooks.reject_reason = &"not_ready"
	machine.send(ShFsmEvent.new(ShFsmEventId.new(&"complete")))
	hooks.reject_guard = &""
	machine.send(ShFsmEvent.new(ShFsmEventId.new(&"complete")))
	var end_state := machine.snapshot()
	var output := [
		timeline.duplicate(),
		observer.signal_summaries.duplicate(true),
		_result_summaries(machine.history()),
		[end_state.started, end_state.state.key, end_state.elapsed_seconds, end_state.revision],
	]
	machine.transitioned.disconnect(observer.on_transitioned)
	machine.rejected.disconnect(observer.on_rejected)
	return output


func _payload_is_not_retained() -> void:
	var machine := _new_machine(4)
	machine.start()
	var refs := _send_typed_payload(machine)
	_check(refs[0].get_ref() == null and refs[1].get_ref() == null,
		"Neither a typed event nor its payload is retained after dispatch")
	var history := machine.history()
	_check(history.size() == 2 and history[1].event is ShFsmEventId and history[1].event.key == &"launch",
		"History keeps only the event ID, not the typed event or payload")


func _send_typed_payload(machine: ShFsmMachine) -> Array[WeakRef]:
	var payload := TypedPayload.new(42)
	var event := PayloadEvent.new(ShFsmEventId.new(&"launch"), payload)
	var event_ref: WeakRef = weakref(event)
	var payload_ref: WeakRef = weakref(payload)
	var result := machine.send(event)
	_check(result.accepted, "The typed event passes the launch guards")
	return [event_ref, payload_ref]


func _event_keys(records: Array[ShFsmResult]) -> Array[StringName]:
	var keys: Array[StringName] = []
	for result in records:
		keys.append(result.event.key if result.event != null else &"")
	return keys


func _codes(records: Array[ShFsmResult]) -> Array[int]:
	var result_codes: Array[int] = []
	for result in records:
		result_codes.append(int(result.code))
	return result_codes


func _result_summaries(records: Array[ShFsmResult]) -> Array[Array]:
	var summaries: Array[Array] = []
	for result in records:
		summaries.append(ObservationFormat.result_summary(result))
	return summaries
