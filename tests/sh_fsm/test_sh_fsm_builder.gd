extends "res://tests/sandboxed_test.gd"
## Checks stable ID equality, indexed rule lookup, detached build results,
## and the builder's ordered rejection of malformed declarations.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter sh_fsm

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_value_keys_and_copying()
	_invalid_declarations()
	print("=== SH_FSM BUILDER: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _base_builder() -> ShFsmBuilder:
	var builder := ShFsmBuilder.new()
	builder.add_state(ShFsmStateId.new(&"idle"))
	builder.add_state(ShFsmStateId.new(&"working"))
	builder.add_event(ShFsmEventId.new(&"start"))
	return builder


func _value_keys_and_copying() -> void:
	var builder := _base_builder()
	var guards: Array[StringName] = [&"available", &"has_tool"]
	builder.add_transition(ShFsmTransition.new(&"begin_work",
		ShFsmStateId.new(&"idle"), ShFsmEventId.new(&"start"),
		ShFsmStateId.new(&"working"), guards, &"work"))
	var result := builder.build(ShFsmStateId.new(&"idle"))
	_check(result.definition != null and result.errors.is_empty(),
		"Separately allocated IDs with equal keys compile successfully: %s" % [result.errors])
	if result.definition == null:
		return
	var definition := result.definition
	_check(definition.initial.key == &"idle", "The definition owns a value copy of its initial state")
	_check(definition.has_event(ShFsmEventId.new(&"start")) and not definition.has_event(ShFsmEventId.new(&"stop")),
		"Event membership compares stable keys")
	var found := definition.find_transition(ShFsmStateId.new(&"idle"), ShFsmEventId.new(&"start"))
	_check(found != null and found.target.key == &"working" and found.key == &"begin_work" and found.tag == &"work",
		"Lookup by fresh but value-equal IDs finds the declared edge")
	if found != null:
		_check(found.guards.is_read_only(), "Compiled transition guards cannot be mutated")
	guards.append(&"mutated")
	_check(definition.find_transition(ShFsmStateId.new(&"idle"), ShFsmEventId.new(&"start")).guards
		== [&"available", &"has_tool"], "Mutating constructor input cannot change the compiled definition")
	_check(definition.find_transition(ShFsmStateId.new(&"working"), ShFsmEventId.new(&"start")) == null,
		"A transition only matches its declared source state")
	_check(definition.find_transition(ShFsmStateId.new(&"idle"), ShFsmEventId.new(&"unknown")) == null,
		"A transition only matches its declared event")

	# The compiled definition stays fixed when its source builder grows.
	builder.add_event(ShFsmEventId.new(&"stop"))
	builder.add_transition(ShFsmTransition.new(&"stop_work",
		ShFsmStateId.new(&"working"), ShFsmEventId.new(&"stop"),
		ShFsmStateId.new(&"idle")))
	var later := builder.build(ShFsmStateId.new(&"idle"))
	_check(not definition.has_event(ShFsmEventId.new(&"stop"))
		and definition.find_transition(ShFsmStateId.new(&"working"), ShFsmEventId.new(&"stop")) == null,
		"Later builder declarations cannot change an already compiled definition")
	_check(later.definition != null and later.definition.has_event(ShFsmEventId.new(&"stop")),
		"A subsequent build sees the builder's new declarations")

	_check(result.errors.is_read_only(), "Build diagnostics cannot be mutated by callers")


func _invalid_declarations() -> void:
	var builder := _base_builder()
	builder.add_state(ShFsmStateId.new(&"idle"))
	var duplicate_state := builder.build(ShFsmStateId.new(&"idle"))
	_check(_has_error(duplicate_state, "declared more than once"),
		"Duplicate state keys are rejected by value")

	builder = _base_builder()
	builder.add_event(ShFsmEventId.new(&"start"))
	var duplicate_event := builder.build(ShFsmStateId.new(&"idle"))
	_check(_has_error(duplicate_event, "declared more than once"),
		"Duplicate event keys are rejected by value")

	builder = ShFsmBuilder.new()
	builder.add_state(ShFsmStateId.new(&"   "))
	builder.add_event(ShFsmEventId.new(&""))
	var blanks := builder.build(ShFsmStateId.new(&"   "))
	_check(_has_error(blanks, "blank ID") and _has_error(blanks, "blank"),
		"Whitespace-only states and empty events are invalid")

	builder = _base_builder()
	var undeclared_initial := builder.build(ShFsmStateId.new(&"missing"))
	_check(_has_error(undeclared_initial, "Initial state") and undeclared_initial.definition == null,
		"An initial state must be declared before compilation succeeds")

	builder = _base_builder()
	builder.add_transition(ShFsmTransition.new(&"self", ShFsmStateId.new(&"idle"),
		ShFsmEventId.new(&"start"), ShFsmStateId.new(&"idle")))
	var self_edge := builder.build(ShFsmStateId.new(&"idle"))
	_check(self_edge.errors == ["Transition 'self' is a self-edge."],
		"Self-edges fail with one deterministic diagnostic: %s" % [self_edge.errors])

	builder = _base_builder()
	builder.add_state(ShFsmStateId.new(&"done"))
	builder.add_transition(ShFsmTransition.new(&"unknown_endpoint",
		ShFsmStateId.new(&"unlisted"), ShFsmEventId.new(&"unlisted_event"),
		ShFsmStateId.new(&"done")))
	var undeclared_refs := builder.build(ShFsmStateId.new(&"idle"))
	_check(_has_error(undeclared_refs, "undeclared source") and _has_error(undeclared_refs, "undeclared event"),
		"Transitions cannot reference undeclared states or events")

	builder = _base_builder()
	builder.add_state(ShFsmStateId.new(&"done"))
	builder.add_transition(ShFsmTransition.new(&"missing_refs", null,
		ShFsmEventId.new(&"start"), null))
	var missing_refs := builder.build(ShFsmStateId.new(&"idle"))
	_check(_has_error(missing_refs, "no source") and _has_error(missing_refs, "no target"),
		"Missing transition endpoints are rejected")

	builder = _base_builder()
	builder.add_state(ShFsmStateId.new(&"done"))
	builder.add_transition(ShFsmTransition.new(&"missing_event", ShFsmStateId.new(&"idle"),
		null, ShFsmStateId.new(&"done")))
	var missing_event := builder.build(ShFsmStateId.new(&"idle"))
	_check(_has_error(missing_event, "no event ID"), "A transition must declare an event")

	builder = _base_builder()
	builder.add_state(ShFsmStateId.new(&"done"))
	builder.add_transition(ShFsmTransition.new(&"first", ShFsmStateId.new(&"idle"),
		ShFsmEventId.new(&"start"), ShFsmStateId.new(&"working")))
	builder.add_transition(ShFsmTransition.new(&"second", ShFsmStateId.new(&"idle"),
		ShFsmEventId.new(&"start"), ShFsmStateId.new(&"done")))
	var duplicate_pair := builder.build(ShFsmStateId.new(&"idle"))
	_check(duplicate_pair.errors == ["More than one transition uses source 'idle' and event 'start'."],
		"A source/event pair has at most one edge and diagnostics are stable: %s" % [duplicate_pair.errors])

	builder = _base_builder()
	builder.add_transition(ShFsmTransition.new(&"", ShFsmStateId.new(&"idle"),
		ShFsmEventId.new(&"start"), ShFsmStateId.new(&"working")))
	var blank_transition := builder.build(ShFsmStateId.new(&"idle"))
	_check(_has_error(blank_transition, "blank key"), "Transition keys cannot be blank")

	builder = _base_builder()
	builder.add_transition(ShFsmTransition.new(&"blank_guard", ShFsmStateId.new(&"idle"),
		ShFsmEventId.new(&"start"), ShFsmStateId.new(&"working"), [&" "]))
	var blank_guard := builder.build(ShFsmStateId.new(&"idle"))
	_check(_has_error(blank_guard, "blank guard key"), "Blank guard keys are rejected during build")

	builder = _base_builder()
	builder.add_transition(ShFsmTransition.new(&"same", ShFsmStateId.new(&"idle"),
		ShFsmEventId.new(&"start"), ShFsmStateId.new(&"working")))
	builder.add_transition(ShFsmTransition.new(&"same", ShFsmStateId.new(&"working"),
		ShFsmEventId.new(&"start"), ShFsmStateId.new(&"idle")))
	var duplicate_transition_key := builder.build(ShFsmStateId.new(&"idle"))
	_check(_has_error(duplicate_transition_key, "Transition key 'same'"),
		"Transition keys are unique across source states")

	builder = _base_builder()
	builder.add_transition(null)
	var missing_edge := builder.build(ShFsmStateId.new(&"idle"))
	_check(_has_error(missing_edge, "Transition at index"), "A null transition declaration is rejected")


func _has_error(result: ShFsmBuildResult, fragment: String) -> bool:
	if result.definition != null:
		return false
	for message in result.errors:
		if message.contains(fragment):
			return true
	return false
