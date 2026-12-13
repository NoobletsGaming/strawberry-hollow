extends "res://tests/sandboxed_test.gd"
## SimScheduler: phase order, rates, commands first, last-updated, advance_to.


## Records each step as "<label>@<tick>:<minutes>:<ids>" into a shared log.
class Probe extends SimSystem:
	var log: Array
	var label := ""
	var wanted: Array[StringName] = []
	var in_phase := SimScheduler.Phase.ENVIRONMENT
	var rate := 1
	var seen: Array = []

	func _init(into: Array, text: String, phase_value: int, needed: Array[StringName] = [], every := 1) -> void:
		log = into
		label = text
		in_phase = phase_value as SimScheduler.Phase
		wanted = needed
		rate = every

	func needs() -> Array[StringName]:
		return wanted

	func phase() -> int:
		return in_phase

	func every_ticks() -> int:
		return rate

	func step(world: SimWorld, elapsed_minutes: float, ids: PackedInt64Array) -> void:
		log.append("%s@%d" % [label, world.tick])
		seen.append({"tick": world.tick, "minutes": elapsed_minutes, "ids": Array(ids)})


## Counts a field up on every entity it is given.
class Counter extends SimSystem:
	var rate := 1

	func _init(every := 1) -> void:
		rate = every

	func needs() -> Array[StringName]:
		return [&"count"]

	func every_ticks() -> int:
		return rate

	func step(world: SimWorld, elapsed_minutes: float, ids: PackedInt64Array) -> void:
		for id in ids:
			world.set_field(id, &"count", &"n", world.get_field(id, &"count", &"n", 0) + elapsed_minutes)


## Records the log when applied, so tests can see commands ran before systems.
class Mark extends SimCommand:
	var log: Array

	func _init(into: Array) -> void:
		log = into

	func apply(world: SimWorld) -> void:
		log.append("command@%d" % world.tick)


var _failures: Array[String] = []


func _initialize() -> void:
	_test_order_and_add()
	_test_rates()
	_test_commands_first()
	_test_needs()
	_test_last_updated()
	_test_advance_to()
	_test_time_split()
	if _failures.is_empty():
		print("PASS sim scheduler")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_order_and_add() -> void:
	var log := []
	var scheduler := SimScheduler.new(SimWorld.new())
	var travel := Probe.new(log, "travel", SimScheduler.Phase.TRAVEL)
	var needs1 := Probe.new(log, "needs1", SimScheduler.Phase.NEEDS)
	var env := Probe.new(log, "env", SimScheduler.Phase.ENVIRONMENT)
	var needs2 := Probe.new(log, "needs2", SimScheduler.Phase.NEEDS)
	var plants := Probe.new(log, "plants", SimScheduler.Phase.PLANTS)
	for system in [travel, needs1, env, needs2, plants]:
		_expect(scheduler.add_system(system), "add_system should accept " + system.label)
	_expect(not scheduler.add_system(env), "duplicate add_system returns false")
	_expect(not scheduler.add_system(Probe.new(log, "bad", SimScheduler.Phase.NEEDS, [], 0)),
			"every_ticks 0 is refused")
	_expect(not scheduler.add_system(Probe.new(log, "neg", SimScheduler.Phase.NEEDS, [], -2)),
			"negative every_ticks is refused")
	_expect(scheduler.systems().size() == 5, "five systems added, got %d" % scheduler.systems().size())
	scheduler.step()
	_expect(log == ["env@1", "plants@1", "needs1@1", "needs2@1", "travel@1"],
			"phase order then add order, got %s" % [log])


func _test_rates() -> void:
	var log := []
	var scheduler := SimScheduler.new(SimWorld.new())
	var slow := Probe.new(log, "slow", SimScheduler.Phase.ENVIRONMENT, [], 3)
	var fast := Probe.new(log, "fast", SimScheduler.Phase.PLANTS, [], 1)
	scheduler.add_system(slow)
	scheduler.add_system(fast)
	for i in 9:
		scheduler.step()
	var ticks: Array = slow.seen.map(func(s: Dictionary) -> int: return s["tick"])
	_expect(ticks == [3, 6, 9], "every-3 runs on 3,6,9, got %s" % [ticks])
	for entry: Dictionary in slow.seen:
		_expect(is_equal_approx(entry["minutes"], 3.0 * SimWorld.TICK_MINUTES), "every-3 gets 3 ticks of minutes")
	_expect(fast.seen.size() == 9, "every-1 runs each tick")
	for entry: Dictionary in fast.seen:
		_expect(is_equal_approx(entry["minutes"], 1.0 * SimWorld.TICK_MINUTES), "every-1 gets 1 tick of minutes")


func _test_commands_first() -> void:
	var log := []
	var world := SimWorld.new()
	var scheduler := SimScheduler.new(world)
	scheduler.add_system(Probe.new(log, "env", SimScheduler.Phase.ENVIRONMENT))
	world.submit(Mark.new(log))
	_expect(log.is_empty(), "nothing applied before step")
	scheduler.step()
	_expect(log == ["command@1", "env@1"], "commands apply before systems, got %s" % [log])
	_expect(world.pending_commands() == 0, "queue drained by step")


func _test_needs() -> void:
	var world := SimWorld.new()
	var scheduler := SimScheduler.new(world)
	var a := world.spawn({&"x": {}, &"y": {}})
	var b := world.spawn({&"x": {}})
	var c := world.spawn({&"y": {}, &"x": {}})
	var d := world.spawn({&"y": {}})
	var log := []
	var both := Probe.new(log, "both", SimScheduler.Phase.ENVIRONMENT, [&"x", &"y"])
	var just_y := Probe.new(log, "y", SimScheduler.Phase.PLANTS, [&"y"])
	scheduler.add_system(both)
	scheduler.add_system(just_y)
	scheduler.step()
	_expect(both.seen[0]["ids"] == [a, c], "only entities with all components, got %s" % [both.seen[0]["ids"]])
	_expect(just_y.seen[0]["ids"] == [a, c, d], "single-component query, got %s" % [just_y.seen[0]["ids"]])
	_expect(not both.seen[0]["ids"].has(b), "an entity missing y is left out")


func _test_last_updated() -> void:
	var world := SimWorld.new()
	var scheduler := SimScheduler.new(world)
	var early := world.spawn({&"count": {"n": 0.0}})
	var idle := world.spawn({&"other": {}})
	_expect(world.last_updated(early) == 0 and world.last_updated(idle) == 0, "spawn tick before stepping")
	scheduler.add_system(Counter.new(2))
	scheduler.step()
	_expect(world.last_updated(early) == 0, "tick 1: every-2 system did not run, stays 0")
	scheduler.step()
	_expect(world.last_updated(early) == 2, "tick 2: stepped entity updated to 2, got %d" % world.last_updated(early))
	scheduler.step()
	scheduler.step()
	_expect(world.last_updated(early) == 4, "tick 4: updated to 4")
	_expect(world.last_updated(idle) == 0, "entity no system needs keeps its spawn tick")
	var late := world.spawn({&"count": {"n": 0.0}})
	_expect(world.last_updated(late) == 4, "late spawn gets the current tick")
	_expect(world.last_updated(9999) == -1, "unknown id is -1")
	_expect(world.last_updated(0) == -1, "id 0 is -1")


func _test_advance_to() -> void:
	var world := SimWorld.new(7, 100.0)
	var scheduler := SimScheduler.new(world)
	_expect(scheduler.advance_to(99.5) == 0, "before start runs 0 ticks")
	_expect(scheduler.advance_to(100.0) == 0, "at start runs 0 ticks")
	_expect(scheduler.advance_to(103.9) == 3, "103.9 runs 3 ticks")
	_expect(scheduler.advance_to(103.9) == 0, "repeat runs 0 ticks")
	_expect(scheduler.advance_to(110.0) == 7, "110 runs 7 more")
	_expect(world.tick == 10, "tick is 10, got %d" % world.tick)
	_expect(is_equal_approx(world.minute_of(world.tick), 110.0), "minute_of(tick) == 110")
	_expect(scheduler.advance_to(50.0) == 0 and world.tick == 10, "going backwards does nothing")


func _build_world() -> SimWorld:
	var world := SimWorld.new(42, 30.0)
	for i in 5:
		world.spawn({&"count": {"n": 0.0}, &"tag": {"i": i}})
	world.spawn({&"other": {}})
	return world


func _test_time_split() -> void:
	var one := _build_world()
	var many := _build_world()
	var uneven := _build_world()
	var sched_one := SimScheduler.new(one)
	var sched_many := SimScheduler.new(many)
	var sched_uneven := SimScheduler.new(uneven)
	for scheduler in [sched_one, sched_many, sched_uneven]:
		scheduler.add_system(Counter.new(1))
		scheduler.add_system(Counter.new(3))
	sched_one.advance_to(30.0 + 60.0)
	for i in 60:
		sched_many.advance_to(30.0 + float(i + 1))
	var now := 30.0
	var steps := 0
	while now < 90.0 and steps < 10000:
		now = minf(now + 0.37, 90.0)
		sched_uneven.advance_to(now)
		steps += 1
	_expect(one.tick == 60, "one-shot ran 60 ticks, got %d" % one.tick)
	_expect(many.tick == 60, "60 calls ran 60 ticks, got %d" % many.tick)
	_expect(uneven.tick == 60, "uneven steps ran 60 ticks, got %d" % uneven.tick)
	_expect(one.to_data() == many.to_data(), "one call and 60 calls give identical data")
	_expect(one.to_data() == uneven.to_data(), "one call and uneven steps give identical data")
