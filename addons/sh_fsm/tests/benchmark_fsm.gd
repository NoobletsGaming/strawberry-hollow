extends SceneTree
## Warm median microbenchmark for explicit time advance and event dispatch.
## Run with: godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_fsm/tests/benchmark_fsm.gd

const HISTORY_CAPACITIES: Array[int] = [0, 64]
const TRIALS := 9
const WARMUP_ITERATIONS := 10000
const MEASURED_ITERATIONS := 50000
const ADVANCE_DELTA_SECONDS := 0.001

var _failures := 0
var _events: Array[ShFsmEvent] = []
var _definition: ShFsmDefinition


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var build := _build_definition()
	if not _expect(build.definition != null, "benchmark definition builds: %s" % [build.errors]):
		quit(1)
		return
	_definition = build.definition
	_events = [
		ShFsmEvent.new(ShFsmEventId.new(&"to_b")),
		ShFsmEvent.new(ShFsmEventId.new(&"to_a")),
	]

	var version := Engine.get_version_info()
	print("SH_FSM benchmark (no performance threshold)")
	print("engine=%s" % version.get("string", "unknown"))
	print("clock=Time.get_ticks_usec; units=median microseconds/op and ops/second")
	print("trials=%d warmup_iterations=%d measured_iterations=%d" % [
		TRIALS, WARMUP_ITERATIONS, MEASURED_ITERATIONS
	])
	print("history_capacities=%s advance_delta_seconds=%.3f" % [HISTORY_CAPACITIES, ADVANCE_DELTA_SECONDS])
	print("dispatch_events=2 prebuilt alternating; guards=none")
	print("operation\thistory_capacity\tmedian_us_per_op\tmedian_ops_per_second")

	for capacity in HISTORY_CAPACITIES:
		var advance_samples := _measure_trials(capacity, false)
		var dispatch_samples := _measure_trials(capacity, true)
		if advance_samples.is_empty() or dispatch_samples.is_empty():
			quit(1)
			return
		_print_measurement("advance", capacity, _median(advance_samples))
		_print_measurement("dispatch", capacity, _median(dispatch_samples))
	quit(1 if _failures > 0 else 0)


func _build_definition() -> ShFsmBuildResult:
	var builder := ShFsmBuilder.new()
	builder.add_state(ShFsmStateId.new(&"a"))
	builder.add_state(ShFsmStateId.new(&"b"))
	builder.add_event(ShFsmEventId.new(&"to_b"))
	builder.add_event(ShFsmEventId.new(&"to_a"))
	builder.add_transition(ShFsmTransition.new(
		&"a_to_b", ShFsmStateId.new(&"a"), ShFsmEventId.new(&"to_b"), ShFsmStateId.new(&"b")
	))
	builder.add_transition(ShFsmTransition.new(
		&"b_to_a", ShFsmStateId.new(&"b"), ShFsmEventId.new(&"to_a"), ShFsmStateId.new(&"a")
	))
	return builder.build(ShFsmStateId.new(&"a"))


func _measure_trials(capacity: int, dispatch: bool) -> Array[float]:
	var samples: Array[float] = []
	for trial in TRIALS:
		var machine := ShFsmMachine.new(_definition, ShFsmHooks.new(), capacity)
		if not _expect(machine.start().accepted, "trial %d starts" % trial):
			return []
		if dispatch:
			var warm_result: ShFsmResult
			for index in WARMUP_ITERATIONS:
				warm_result = machine.send(_events[index % 2])
			if not _expect(warm_result != null and warm_result.accepted, "dispatch warmup succeeds"):
				return []
		else:
			var warm_code := ShFsmResult.Code.INVALID_INPUT
			for _index in WARMUP_ITERATIONS:
				warm_code = machine.advance(ADVANCE_DELTA_SECONDS)
			if not _expect(warm_code == ShFsmResult.Code.ACCEPTED, "advance warmup succeeds"):
				return []

		var started_at := Time.get_ticks_usec()
		var last_result: ShFsmResult
		var last_code := ShFsmResult.Code.INVALID_INPUT
		if dispatch:
			for index in MEASURED_ITERATIONS:
				last_result = machine.send(_events[index % 2])
		else:
			for _index in MEASURED_ITERATIONS:
				last_code = machine.advance(ADVANCE_DELTA_SECONDS)
		var elapsed_microseconds := float(Time.get_ticks_usec() - started_at)
		samples.append(elapsed_microseconds / MEASURED_ITERATIONS)

		if dispatch:
			if not _expect(last_result != null and last_result.accepted, "measured dispatch succeeds"):
				return []
			_expect(machine.snapshot().revision == 1 + WARMUP_ITERATIONS + MEASURED_ITERATIONS,
				"every prebuilt alternating dispatch committed")
			var records := machine.history()
			if capacity == 0:
				_expect(records.is_empty(), "disabled history stays empty")
			else:
				_expect(records.size() == capacity, "enabled history is bounded at its capacity")
				if records.size() == capacity:
					_expect(records[0].transition == &"a_to_b" and records[-1].transition == &"b_to_a",
						"bounded history remains oldest-first")
		else:
			if not _expect(last_code == ShFsmResult.Code.ACCEPTED, "measured advance succeeds"):
				return []
			var expected_elapsed := ADVANCE_DELTA_SECONDS * (WARMUP_ITERATIONS + MEASURED_ITERATIONS)
			_expect(is_equal_approx(machine.elapsed_seconds(), expected_elapsed),
				"advance accumulated every finite time delta")
	return samples


func _median(samples: Array[float]) -> float:
	samples.sort()
	return samples[samples.size() / 2]


func _print_measurement(operation: String, capacity: int, median_microseconds: float) -> void:
	var operations_per_second := 1000000.0 / median_microseconds if median_microseconds > 0.0 else 0.0
	print("%s\t%d\t%.6f\t%.2f" % [operation, capacity, median_microseconds, operations_per_second])


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition
