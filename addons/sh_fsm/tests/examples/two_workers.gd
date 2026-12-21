extends SceneTree
## Standalone console example: two workers share rules but own their progress.
## Run with: godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_fsm/tests/examples/two_workers.gd

class WorkOrderEvent extends ShFsmEvent:
	var order_id: StringName
	var task: StringName
	var required_tool: StringName
	var work_units: int

	func _init(
			order_id: StringName,
			task: StringName,
			required_tool: StringName,
			work_units: int
	) -> void:
		super(ShFsmEventId.new(&"order_requested"))
		self.order_id = order_id
		self.task = task
		self.required_tool = required_tool
		self.work_units = work_units


class WorkerHooks extends ShFsmHooks:
	var worker_name: StringName
	var tools: Array[StringName] = []

	func _init(name: StringName, available_tools: Array[StringName]) -> void:
		worker_name = name
		tools.assign(available_tools)
		tools.make_read_only()

	func check(guard: StringName, _before: ShFsmSnapshot, event: ShFsmEvent) -> ShFsmDecision:
		if guard != &"has_required_tool":
			return null
		var order := event as WorkOrderEvent
		if order == null or order.work_units <= 0:
			return ShFsmDecision.reject(&"invalid_order")
		if not tools.has(order.required_tool):
			return ShFsmDecision.reject(&"tool_unavailable")
		return ShFsmDecision.allow()


var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var builder := ShFsmBuilder.new()
	for state_key: StringName in [&"idle", &"assigned", &"working", &"completed"]:
		builder.add_state(ShFsmStateId.new(state_key))
	for event_key: StringName in [&"order_requested", &"begin_work", &"order_completed"]:
		builder.add_event(ShFsmEventId.new(event_key))
	builder.add_transition(ShFsmTransition.new(
		&"assign_order", ShFsmStateId.new(&"idle"),
		ShFsmEventId.new(&"order_requested"), ShFsmStateId.new(&"assigned"),
		[&"has_required_tool"], &"work_order"
	))
	builder.add_transition(ShFsmTransition.new(
		&"begin_order", ShFsmStateId.new(&"assigned"),
		ShFsmEventId.new(&"begin_work"), ShFsmStateId.new(&"working"),
		[], &"work_order"
	))
	builder.add_transition(ShFsmTransition.new(
		&"complete_order", ShFsmStateId.new(&"working"),
		ShFsmEventId.new(&"order_completed"), ShFsmStateId.new(&"completed"),
		[], &"work_order"
	))
	var build := builder.build(ShFsmStateId.new(&"idle"))
	if not _expect(build.definition != null, "shared worker definition builds: %s" % [build.errors]):
		quit(1)
		return

	var maple := _make_worker(build.definition, &"maple", [&"axe"])
	var kiln := _make_worker(build.definition, &"kiln", [&"hammer"])
	_expect(maple.start().accepted, "maple starts idle")
	_expect(kiln.start().accepted, "kiln starts idle")
	_expect(maple.advance(2.0) == ShFsmResult.Code.ACCEPTED, "maple accumulates idle time")
	_expect(kiln.advance(2.0) == ShFsmResult.Code.ACCEPTED, "kiln accumulates idle time")

	_expect(maple.send(WorkOrderEvent.new(&"tree_17", &"fell_tree", &"axe", 3)).accepted,
		"maple accepts an axe order")
	var maple_revision := maple.snapshot().revision
	var refusal := kiln.send(WorkOrderEvent.new(&"tree_17", &"fell_tree", &"axe", 3))
	_expect(refusal.code == ShFsmResult.Code.GUARD_REJECTED, "kiln rejects an order requiring an unavailable axe")
	_expect(refusal.reason == &"tool_unavailable", "kiln reports its domain refusal reason")
	_expect(kiln.current_state().key == &"idle", "kiln stays idle after its rejection")
	_expect(is_equal_approx(kiln.elapsed_seconds(), 2.0), "refusal preserves kiln's nonzero elapsed time")
	_expect(kiln.snapshot().revision == 1, "rejection does not increment kiln's revision")
	_expect(maple.current_state().key == &"assigned" and maple.snapshot().revision == maple_revision,
		"kiln's rejection does not change maple's independent progress")

	_expect(kiln.send(WorkOrderEvent.new(&"repair_04", &"repair_roof", &"hammer", 1)).accepted,
		"kiln accepts a separate hammer order")
	_expect(maple.advance(2.5) == ShFsmResult.Code.ACCEPTED, "maple accumulates assigned time")
	_expect(kiln.advance(1.0) == ShFsmResult.Code.ACCEPTED, "kiln accumulates its own assigned time")
	_expect(maple.send(ShFsmEvent.new(ShFsmEventId.new(&"begin_work"))).accepted,
		"maple starts working")
	_expect(kiln.send(ShFsmEvent.new(ShFsmEventId.new(&"begin_work"))).accepted,
		"kiln starts working")
	_expect(maple.advance(7.5) == ShFsmResult.Code.ACCEPTED, "maple accumulates working time")
	_expect(maple.send(ShFsmEvent.new(ShFsmEventId.new(&"order_completed"))).accepted,
		"maple completes its order")
	_expect(maple.current_state().key == &"completed" and kiln.current_state().key == &"working",
		"maple completing does not complete kiln's order")
	_expect(is_equal_approx(kiln.elapsed_seconds(), 0.0), "maple's completion leaves kiln's timer unchanged")
	_expect(kiln.advance(1.0) == ShFsmResult.Code.ACCEPTED, "kiln advances independently")
	_expect(kiln.send(ShFsmEvent.new(ShFsmEventId.new(&"order_completed"))).accepted,
		"kiln completes independently")
	_expect(kiln.current_state().key == &"completed", "kiln reaches completed")

	var maple_history := maple.history()
	var kiln_history := kiln.history()
	_expect(maple_history.size() == 4, "maple history includes initial entry and three accepted transitions")
	_expect(kiln_history.size() == 5, "kiln history includes initial entry, refusal and three accepted transitions")
	if kiln_history.size() == 5:
		_expect(kiln_history[0].accepted and kiln_history[0].target.key == &"idle",
			"kiln history is oldest-first")
		_expect(not kiln_history[1].accepted and kiln_history[1].reason == &"tool_unavailable",
			"kiln history retains the refusal without an uncommitted-state arrow")

	print("Maple history (oldest first):")
	_print_history(maple_history)
	print("Kiln history (oldest first):")
	_print_history(kiln_history)
	quit(1 if _failures > 0 else 0)


func _make_worker(definition: ShFsmDefinition, name: StringName, tools: Array[StringName]) -> ShFsmMachine:
	var worker_hooks := WorkerHooks.new(name, tools)
	var machine := ShFsmMachine.new(definition, worker_hooks, 8)
	machine.transitioned.connect(_on_transitioned.bind(name))
	machine.rejected.connect(_on_rejected.bind(name))
	return machine


func _on_transitioned(result: ShFsmResult, worker_name: StringName) -> void:
	var line := "%s: start -> %s" % [worker_name, result.target.key] if result.source == null else "%s: %s --%s/%s--> %s" % [
		worker_name, _state_name(result.source), _event_name(result.event),
		result.transition, _state_name(result.target)
	]
	print("TRANSITION " + line)


func _on_rejected(result: ShFsmResult, worker_name: StringName) -> void:
	var line := "%s: %s --%s--> rejected (%s)" % [
		worker_name, _state_name(result.source), _event_name(result.event), result.reason
	]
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
