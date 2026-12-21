extends SceneTree
## Standalone console example: a guarded gate whose timers are explicit.
## Run with: godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_fsm/tests/examples/timed_gate.gd

class GateHooks extends ShFsmHooks:
	var unlocked := false

	func check(guard: StringName, _before: ShFsmSnapshot, _event: ShFsmEvent) -> ShFsmDecision:
		if guard != &"gate_unlocked":
			return null
		return ShFsmDecision.allow() if unlocked else ShFsmDecision.reject(&"gate_locked")


var _failures := 0
var _transitions: Array[String] = []
var _rejections: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var builder := ShFsmBuilder.new()
	for state_key: StringName in [&"closed", &"opening", &"open", &"closing"]:
		builder.add_state(ShFsmStateId.new(state_key))
	for event_key: StringName in [&"request_open", &"opening_elapsed", &"hold_elapsed", &"closing_elapsed"]:
		builder.add_event(ShFsmEventId.new(event_key))
	builder.add_transition(ShFsmTransition.new(
		&"open_gate", ShFsmStateId.new(&"closed"),
		ShFsmEventId.new(&"request_open"), ShFsmStateId.new(&"opening"),
		[&"gate_unlocked"]
	))
	builder.add_transition(ShFsmTransition.new(
		&"finish_opening", ShFsmStateId.new(&"opening"),
		ShFsmEventId.new(&"opening_elapsed"), ShFsmStateId.new(&"open")
	))
	builder.add_transition(ShFsmTransition.new(
		&"close_gate", ShFsmStateId.new(&"open"),
		ShFsmEventId.new(&"hold_elapsed"), ShFsmStateId.new(&"closing")
	))
	builder.add_transition(ShFsmTransition.new(
		&"finish_closing", ShFsmStateId.new(&"closing"),
		ShFsmEventId.new(&"closing_elapsed"), ShFsmStateId.new(&"closed")
	))
	var build := builder.build(ShFsmStateId.new(&"closed"))
	if not _expect(build.definition != null, "gate definition builds: %s" % [build.errors]):
		quit(1)
		return

	var hooks := GateHooks.new()
	var machine := ShFsmMachine.new(build.definition, hooks, 16)
	machine.transitioned.connect(_on_transitioned)
	machine.rejected.connect(_on_rejected)
	_expect(machine.start().accepted, "start enters closed while the gate is locked")
	var initial_revision := machine.snapshot().revision
	_expect(machine.advance(0.5) == ShFsmResult.Code.ACCEPTED, "closed gate accumulates explicit time")

	var refusal := _send(machine, &"request_open")
	_expect(refusal.code == ShFsmResult.Code.GUARD_REJECTED, "locked gate refuses open")
	_expect(refusal.reason == &"gate_locked", "refusal has the gate_locked reason")
	_expect(machine.current_state().key == &"closed", "refusal leaves the gate closed")
	_expect(is_equal_approx(machine.elapsed_seconds(), 0.5), "refusal preserves nonzero elapsed time")
	_expect(machine.snapshot().revision == initial_revision, "refusal does not commit a revision")

	hooks.unlocked = true
	_expect(_send(machine, &"request_open").accepted, "open request starts opening")
	_advance_without_transition(machine, 1.25, &"opening", 1.25)
	_expect(_send(machine, &"opening_elapsed").accepted, "owner sends opening_elapsed after the opening timer")
	_expect(machine.current_state().key == &"open", "opening_elapsed enters open")
	_advance_without_transition(machine, 3.0, &"open", 3.0)
	_expect(_send(machine, &"hold_elapsed").accepted, "owner sends hold_elapsed after the open timer")
	_expect(machine.current_state().key == &"closing", "hold_elapsed enters closing")
	_advance_without_transition(machine, 0.75, &"closing", 0.75)
	_expect(_send(machine, &"closing_elapsed").accepted, "owner sends closing_elapsed after the closing timer")
	_expect(machine.current_state().key == &"closed", "closing_elapsed returns to closed")

	var history := machine.history()
	_expect(_transitions.size() == 5, "transition signal includes initial entry and four commits")
	_expect(_rejections.size() == 1, "rejected signal reports the locked open request")
	_expect(history.size() == 6, "bounded history records all outer start/send attempts")
	if history.size() == 6:
		_expect(history[0].accepted and history[0].target.key == &"closed", "history starts with initial entry")
		_expect(not history[1].accepted and history[1].reason == &"gate_locked",
			"history records refusal by reason, without a candidate-state arrow")
		_expect(history[5].accepted and history[5].target.key == &"closed", "history ends with the closed state")

	print("Timed gate history (oldest first):")
	_print_history(history)
	quit(1 if _failures > 0 else 0)


func _send(machine: ShFsmMachine, key: StringName) -> ShFsmResult:
	return machine.send(ShFsmEvent.new(ShFsmEventId.new(key)))


func _advance_without_transition(
		machine: ShFsmMachine,
		delta: float,
		expected_state: StringName,
		expected_elapsed: float
) -> void:
	var transition_count := _transitions.size()
	_expect(machine.advance(delta) == ShFsmResult.Code.ACCEPTED, "advance(%.2f) succeeds" % delta)
	_expect(machine.current_state().key == expected_state, "advance leaves %s unchanged" % expected_state)
	_expect(is_equal_approx(machine.elapsed_seconds(), expected_elapsed), "advance accumulates explicit time")
	_expect(_transitions.size() == transition_count, "advance emits no transition signal")


func _on_transitioned(result: ShFsmResult) -> void:
	var line := "start -> %s" % result.target.key if result.source == null else "%s --%s/%s--> %s" % [
		_state_name(result.source), _event_name(result.event), result.transition, _state_name(result.target)
	]
	_transitions.append(line)
	print("TRANSITION " + line)


func _on_rejected(result: ShFsmResult) -> void:
	var line := "%s --%s--> rejected (%s)" % [
		_state_name(result.source), _event_name(result.event), result.reason
	]
	_rejections.append(line)
	print("REJECT " + line)


func _print_history(history: Array[ShFsmResult]) -> void:
	for result in history:
		if result.source == null and result.accepted:
			print("  rev=%d start -> %s" % [result.revision, result.target.key])
		elif result.accepted:
			print("  rev=%d %s --%s/%s--> %s (elapsed %.2f s)" % [
				result.revision, _state_name(result.source), _event_name(result.event),
				result.transition, _state_name(result.target), result.elapsed_seconds
			])
		else:
			print("  rev=%d rejected %s reason=%s event=%s elapsed=%.2f s" % [
				result.revision, _state_name(result.source), result.reason,
				_event_name(result.event), result.elapsed_seconds
			])


func _state_name(id: ShFsmStateId) -> String:
	return String(id.key) if id != null else "<initial>"


func _event_name(id: ShFsmEventId) -> String:
	return String(id.key) if id != null else "<initial>"


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition
