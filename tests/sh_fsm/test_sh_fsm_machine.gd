extends "res://tests/sandboxed_test.gd"
## Checks explicit lifecycle, ordered guards, exact accepted/refused traces,
## safe reentry, time accounting, snapshots, and independent owners.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter sh_fsm


class TraceHooks extends ShFsmHooks:
	var trace: Array[String] = []
	var decisions: Dictionary = {}
	var missing_guards: Array[StringName] = []
	var guard_views: Array = []
	var callback_states: Array[Array] = []
	var mutate_guard_views: bool = false
	var reenter_phase: StringName = &""
	var nested_event: ShFsmEvent
	var _machine_ref: WeakRef
	var nested_start_codes: Array[int] = []
	var nested_send_codes: Array[int] = []
	var nested_advance_codes: Array[int] = []

	func check(guard: StringName, before: ShFsmSnapshot, event: ShFsmEvent) -> ShFsmDecision:
		trace.append("check:%s" % guard)
		guard_views.append([
			guard,
			before.started,
			before.state.key if before.state != null else &"",
			before.elapsed_seconds,
			before.revision,
			event.id.key if event != null and event.id != null else &"",
		])
		if mutate_guard_views:
			before.started = false
			before.state = ShFsmStateId.new(&"corrupted")
			before.elapsed_seconds = -50.0
			before.revision = -50
		_try_nested(&"check")
		if missing_guards.has(guard):
			return null
		if decisions.has(guard):
			return decisions[guard] as ShFsmDecision
		return ShFsmDecision.allow()

	func exit_state(change: ShFsmResult, event: ShFsmEvent) -> void:
		trace.append(_trace_entry("exit", change, event))
		var current := _machine()
		callback_states.append([&"exit", current.current_state().key if current != null else &""])
		_try_nested(&"exit")

	func enter_state(change: ShFsmResult, event: ShFsmEvent) -> void:
		trace.append(_trace_entry("enter", change, event))
		var current := _machine()
		callback_states.append([&"enter", current.current_state().key if current != null else &""])
		_try_nested(&"initial_enter" if event == null else &"enter")

	func _trace_entry(phase: String, change: ShFsmResult, event: ShFsmEvent) -> String:
		var source := String(change.source.key) if change.source != null else "none"
		var target := String(change.target.key) if change.target != null else "none"
		var event_key := String(event.id.key) if event != null and event.id != null else "none"
		return "%s:%s>%s:%s:%s" % [phase, source, target, event_key, change.transition]

	func _try_nested(phase: StringName) -> void:
		var current := _machine()
		if current == null or reenter_phase != phase:
			return
		reenter_phase = &""
		nested_start_codes.append(int(current.start().code))
		nested_send_codes.append(int(current.send(nested_event).code))
		nested_advance_codes.append(int(current.advance(10.0)))

	func bind_machine(value: ShFsmMachine) -> void:
		_machine_ref = weakref(value)

	func _machine() -> ShFsmMachine:
		return _machine_ref.get_ref() as ShFsmMachine if _machine_ref != null else null


var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_start_and_dispatch()
	_refusals_and_guard_order()
	_missing_guard()
	_time_validation()
	_snapshot_isolation()
	_independent_machines()
	_reentrant_writes()
	print("=== SH_FSM MACHINE: %d checks, %d failures ===" % [_checks, _failures])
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
		printerr("FAIL: test definition did not compile: %s" % [result.errors])
	return result.definition


func _new_machine(hooks: TraceHooks = null) -> ShFsmMachine:
	var actual_hooks := hooks if hooks != null else TraceHooks.new()
	var machine := ShFsmMachine.new(_definition(), actual_hooks)
	actual_hooks.bind_machine(machine)
	actual_hooks.nested_event = ShFsmEvent.new(ShFsmEventId.new(&"complete"))
	return machine


func _start_and_dispatch() -> void:
	var hooks := TraceHooks.new()
	var machine := _new_machine(hooks)
	var initial := machine.snapshot()
	_check(not initial.started and initial.state == null and initial.elapsed_seconds == 0.0 and initial.revision == 0,
		"A new machine has an unstarted zero snapshot")
	_check(machine.advance(0.5) == ShFsmResult.Code.NOT_STARTED, "Time cannot advance before start")
	var early := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	_check(early.code == ShFsmResult.Code.NOT_STARTED and not early.accepted,
		"Sending a valid event before start is refused")

	var start := machine.start()
	_check(start.code == ShFsmResult.Code.ACCEPTED and start.accepted and start.revision == 1,
		"start() enters the initial state and commits revision one")
	_check(start.source == null and start.event == null and start.target.key == &"idle"
		and start.transition == &"" and start.elapsed_seconds == 0.0,
		"Initial entry records only its target and zero duration")
	_check(hooks.trace == ["enter:none>idle:none:"],
		"Initial entry invokes one callback with no source or event: %s" % [hooks.trace])
	_check(hooks.callback_states == [[&"enter", &"idle"]], "Initial entry observes the committed initial state")
	var duplicate_start := machine.start()
	_check(duplicate_start.code == ShFsmResult.Code.ALREADY_STARTED and machine.snapshot().revision == 1
		and hooks.trace.size() == 1, "A second start is refused without another entry")

	hooks.trace.clear()
	hooks.callback_states.clear()
	_check(machine.advance(0.0) == ShFsmResult.Code.ACCEPTED and machine.elapsed_seconds() == 0.0,
		"Zero delta is an accepted no-op")
	_check(machine.advance(1.25) == ShFsmResult.Code.ACCEPTED
		and machine.advance(1.0) == ShFsmResult.Code.ACCEPTED, "Finite nonnegative deltas accumulate")
	_check(machine.elapsed_seconds() == 2.25 and machine.snapshot().revision == 1 and hooks.trace.is_empty(),
		"Advancing changes elapsed time only, with no hooks or revision change")

	var accepted := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	_check(accepted.code == ShFsmResult.Code.ACCEPTED and accepted.accepted,
		"A declared transition with passing guards is accepted")
	_check(accepted.source.key == &"idle" and accepted.event.key == &"launch"
		and accepted.target.key == &"working" and accepted.transition == &"begin_work"
		and accepted.tag == &"work", "Accepted result identifies the committed edge")
	_check(accepted.elapsed_seconds == 2.25 and accepted.revision == 2,
		"Accepted result reports source duration and the new revision")
	_check(hooks.trace == ["check:can_start", "check:has_ticket", "exit:idle>working:launch:begin_work",
		"enter:idle>working:launch:begin_work"], "Accepted dispatch follows the exact guard/exit/commit/entry order: %s"
		% [hooks.trace])
	_check(hooks.callback_states == [[&"exit", &"idle"], [&"enter", &"working"]],
		"Exit sees the source and entry sees the committed target: %s" % [hooks.callback_states])
	print("TRACE accepted: " + " | ".join(hooks.trace))
	_check(machine.current_state().key == &"working" and machine.elapsed_seconds() == 0.0
		and machine.snapshot().revision == 2, "Accepted transition commits target, resets time and increments revision")

	var declared_but_unmatched := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	_check(declared_but_unmatched.code == ShFsmResult.Code.NO_TRANSITION and declared_but_unmatched.source.key == &"working",
		"A declared event without an edge from the current state reports NO_TRANSITION")
	var unknown := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"not_declared")))
	_check(unknown.code == ShFsmResult.Code.UNKNOWN_EVENT, "An undeclared event reports UNKNOWN_EVENT")
	var invalid := machine.send(null)
	_check(invalid.code == ShFsmResult.Code.INVALID_INPUT, "A null event reports INVALID_INPUT")
	_check(machine.current_state().key == &"working" and machine.elapsed_seconds() == 0.0
		and machine.snapshot().revision == 2, "Non-guard refusals leave the committed machine unchanged")


func _refusals_and_guard_order() -> void:
	var hooks := TraceHooks.new()
	var machine := _new_machine(hooks)
	machine.start()
	machine.advance(3.5)
	hooks.trace.clear()
	hooks.callback_states.clear()
	hooks.decisions[&"can_start"] = ShFsmDecision.reject(&"locked")
	var first_denial := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	_check(first_denial.code == ShFsmResult.Code.GUARD_REJECTED and first_denial.reason == &"locked"
		and first_denial.guard == &"can_start", "The first failed guard supplies a stable reason and guard key")
	_check(first_denial.target.key == &"working" and first_denial.transition == &"begin_work"
		and first_denial.elapsed_seconds == 3.5 and first_denial.revision == 1,
		"A refusal may report its candidate edge without implying a commit")
	_check(hooks.trace == ["check:can_start"], "Guard evaluation stops at the first refusal")
	print("TRACE refused: " + " | ".join(hooks.trace))
	_check(machine.current_state().key == &"idle" and machine.elapsed_seconds() == 3.5
		and machine.snapshot().revision == 1, "First-guard refusal preserves state, elapsed time and revision")

	hooks.trace.clear()
	hooks.decisions[&"can_start"] = ShFsmDecision.allow()
	hooks.decisions[&"has_ticket"] = ShFsmDecision.reject(&"ticket_missing")
	var second_denial := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	_check(second_denial.code == ShFsmResult.Code.GUARD_REJECTED and second_denial.reason == &"ticket_missing"
		and second_denial.guard == &"has_ticket", "The second guard can reject after the first passes")
	_check(hooks.trace == ["check:can_start", "check:has_ticket"],
		"Guards run in declaration order and stop at the first failure")
	_check(machine.current_state().key == &"idle" and machine.elapsed_seconds() == 3.5
		and machine.snapshot().revision == 1 and hooks.trace.size() == 2 and hooks.callback_states.is_empty(),
		"A later guard refusal triggers no exit/entry callbacks and preserves time")


func _missing_guard() -> void:
	var hooks := TraceHooks.new()
	hooks.missing_guards.append(&"has_ticket")
	var machine := _new_machine(hooks)
	machine.start()
	machine.advance(0.75)
	hooks.trace.clear()
	hooks.callback_states.clear()
	var result := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	_check(result.code == ShFsmResult.Code.MISSING_GUARD and result.reason == &"missing_guard"
		and result.guard == &"has_ticket", "An absent guard implementation fails closed with its key")
	_check(hooks.trace == ["check:can_start", "check:has_ticket"], "The missing guard is reached in declaration order")
	_check(machine.current_state().key == &"idle" and machine.elapsed_seconds() == 0.75
		and machine.snapshot().revision == 1, "Missing guard refusal has no lifecycle or state effects")


func _time_validation() -> void:
	var hooks := TraceHooks.new()
	var machine := _new_machine(hooks)
	machine.start()
	machine.advance(4.0)
	var before := machine.snapshot()
	for invalid_delta in [-1.0, NAN, INF]:
		var code := machine.advance(invalid_delta)
		var after := machine.snapshot()
		_check(code == ShFsmResult.Code.INVALID_DELTA, "Invalid delta %s is rejected" % invalid_delta)
		_check(after.started == before.started and after.state.key == before.state.key
			and after.elapsed_seconds == before.elapsed_seconds and after.revision == before.revision,
			"Invalid delta %s leaves the full state unchanged" % invalid_delta)
	_check(machine.advance(1e308) == ShFsmResult.Code.ACCEPTED, "A very large finite delta is accepted before overflow")
	var before_overflow := machine.snapshot()
	_check(machine.advance(1e308) == ShFsmResult.Code.INVALID_DELTA,
		"A delta that would overflow elapsed time is rejected")
	var after_overflow := machine.snapshot()
	_check(is_finite(after_overflow.elapsed_seconds) and after_overflow.elapsed_seconds == before_overflow.elapsed_seconds
		and after_overflow.revision == before_overflow.revision,
		"Overflow rejection preserves the previous finite duration and revision")


func _snapshot_isolation() -> void:
	var hooks := TraceHooks.new()
	hooks.mutate_guard_views = true
	var machine := _new_machine(hooks)
	machine.start()
	machine.advance(6.0)
	var outside := machine.snapshot()
	outside.started = false
	outside.state = ShFsmStateId.new(&"corrupted")
	outside.elapsed_seconds = 90.0
	outside.revision = 90
	var unchanged := machine.snapshot()
	_check(unchanged.started and unchanged.state.key == &"idle" and unchanged.elapsed_seconds == 6.0
		and unchanged.revision == 1, "Mutating a returned snapshot cannot mutate its machine")
	hooks.guard_views.clear()
	var accepted := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	_check(accepted.accepted and accepted.source.key == &"idle" and accepted.elapsed_seconds == 6.0,
		"Mutating guard snapshots cannot alter dispatch inputs or source duration")
	_check(hooks.guard_views.size() == 2 and hooks.guard_views[0] == [&"can_start", true, &"idle", 6.0, 1, &"launch"]
		and hooks.guard_views[1] == [&"has_ticket", true, &"idle", 6.0, 1, &"launch"],
		"Each ordered guard receives a fresh pre-transition snapshot: %s" % [hooks.guard_views])
	_check(machine.current_state().key == &"working" and machine.elapsed_seconds() == 0.0,
		"Snapshot writes remain isolated from the committed state")


func _independent_machines() -> void:
	var definition := _definition()
	var hooks_a := TraceHooks.new()
	var hooks_b := TraceHooks.new()
	hooks_a.decisions[&"has_ticket"] = ShFsmDecision.reject(&"no_ticket")
	var machine_a := ShFsmMachine.new(definition, hooks_a)
	var machine_b := ShFsmMachine.new(definition, hooks_b)
	hooks_a.bind_machine(machine_a)
	hooks_b.bind_machine(machine_b)
	machine_a.start()
	machine_b.start()
	machine_a.advance(5.0)
	machine_b.advance(1.0)
	var result_a := machine_a.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	var result_b := machine_b.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	_check(result_a.code == ShFsmResult.Code.GUARD_REJECTED and result_b.code == ShFsmResult.Code.ACCEPTED,
		"Two machines sharing one definition can decide independently")
	_check(machine_a.current_state().key == &"idle" and machine_a.elapsed_seconds() == 5.0
		and machine_a.snapshot().revision == 1, "Machine A retains its rejected state and time")
	_check(machine_b.current_state().key == &"working" and machine_b.elapsed_seconds() == 0.0
		and machine_b.snapshot().revision == 2, "Machine B commits its accepted edge independently")
	machine_b.advance(0.5)
	_check(machine_a.elapsed_seconds() == 5.0 and machine_a.current_state().key == &"idle"
		and machine_b.elapsed_seconds() == 0.5, "Advancing either instance does not change the other's lifetime")
	_check(hooks_a.trace.has("check:has_ticket") and not hooks_a.trace.has("exit:idle>working:launch:begin_work")
		and hooks_b.trace.has("exit:idle>working:launch:begin_work"),
		"Per-machine hook providers observe only their own dispatch")


func _reentrant_writes() -> void:
	var hooks := TraceHooks.new()
	hooks.reenter_phase = &"initial_enter"
	var machine := _new_machine(hooks)
	var start := machine.start()
	_check(start.accepted and hooks.nested_start_codes == [ShFsmResult.Code.BUSY]
		and hooks.nested_send_codes == [ShFsmResult.Code.BUSY]
		and hooks.nested_advance_codes == [ShFsmResult.Code.BUSY],
		"Writes attempted during initial entry return BUSY without clearing the outer lock")
	_check(machine.current_state().key == &"idle" and machine.snapshot().revision == 1
		and hooks.trace == ["enter:none>idle:none:"], "Initial-entry reentry does not recursively dispatch or re-enter")
	_check(hooks.callback_states == [[&"enter", &"idle"]], "Reentrant initial entry sees only the initial state")

	hooks.nested_start_codes.clear()
	hooks.nested_send_codes.clear()
	hooks.nested_advance_codes.clear()
	hooks.trace.clear()
	hooks.callback_states.clear()
	hooks.reenter_phase = &"check"
	var launch := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"launch")))
	_check(launch.accepted and hooks.nested_start_codes == [ShFsmResult.Code.BUSY]
		and hooks.nested_send_codes == [ShFsmResult.Code.BUSY]
		and hooks.nested_advance_codes == [ShFsmResult.Code.BUSY],
		"Writes attempted from a guard return BUSY")
	_check(hooks.trace == ["check:can_start", "check:has_ticket", "exit:idle>working:launch:begin_work",
		"enter:idle>working:launch:begin_work"], "Guard reentry does not recurse or break the outer transition")
	_check(hooks.callback_states == [[&"exit", &"idle"], [&"enter", &"working"]],
		"Guard reentry preserves source-before-exit and target-before-entry ordering")
	_check(machine.current_state().key == &"working" and machine.elapsed_seconds() == 0.0
		and machine.snapshot().revision == 2, "Guard reentry leaves one accepted outer commit")

	hooks.nested_start_codes.clear()
	hooks.nested_send_codes.clear()
	hooks.nested_advance_codes.clear()
	hooks.trace.clear()
	hooks.callback_states.clear()
	hooks.reenter_phase = &"exit"
	var complete := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"complete")))
	_check(complete.accepted and hooks.nested_start_codes == [ShFsmResult.Code.BUSY]
		and hooks.nested_send_codes == [ShFsmResult.Code.BUSY]
		and hooks.nested_advance_codes == [ShFsmResult.Code.BUSY], "Writes attempted from exit return BUSY")
	_check(hooks.trace == ["check:may_finish", "exit:working>done:complete:finish_work",
		"enter:working>done:complete:finish_work"] and machine.current_state().key == &"done"
		and machine.snapshot().revision == 3, "Exit reentry does not prevent the outer transition from committing")

	hooks.nested_start_codes.clear()
	hooks.nested_send_codes.clear()
	hooks.nested_advance_codes.clear()
	hooks.trace.clear()
	hooks.callback_states.clear()
	hooks.reenter_phase = &"enter"
	var reset := machine.send(ShFsmEvent.new(ShFsmEventId.new(&"reset")))
	_check(reset.accepted and hooks.nested_start_codes == [ShFsmResult.Code.BUSY]
		and hooks.nested_send_codes == [ShFsmResult.Code.BUSY]
		and hooks.nested_advance_codes == [ShFsmResult.Code.BUSY], "Writes attempted from entry return BUSY")
	_check(hooks.trace == ["exit:done>idle:reset:reset_work", "enter:done>idle:reset:reset_work"]
		and machine.current_state().key == &"idle" and machine.snapshot().revision == 4,
		"Entry reentry observes one committed outer transition and no nested effects")
