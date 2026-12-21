extends "res://tests/sandboxed_test.gd"
## SimScheduler.catch_up: exact tick for tick when a rule keeps the default
## stride, few large steps when every rule allows it, the stride falling back
## to exact when rates do not divide it, and the cap skipping time beyond it.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter catch_up

var _failures: Array[String] = []


## Random growth: depends on how many steps run, so it keeps the default stride.
class Grow extends SimSystem:
	func needs() -> Array[StringName]:
		return [&"g"]

	func step(world: SimWorld, minutes: float, ids: PackedInt64Array) -> void:
		for id in ids:
			var v: float = world.get_field(id, &"g", &"v", 0.0)
			world.set_field(id, &"g", &"v", v + world.rng().randf() * minutes)


## Linear: the same over one long step as over many short ones.
class Linear extends SimSystem:
	var every := 1
	var stride := 60

	func _init(rate := 1, max_stride := 60) -> void:
		every = rate
		stride = max_stride

	func needs() -> Array[StringName]:
		return [&"l"]

	func every_ticks() -> int:
		return every

	func catch_up_stride() -> int:
		return stride

	func step(world: SimWorld, minutes: float, ids: PackedInt64Array) -> void:
		for id in ids:
			var v: float = world.get_field(id, &"l", &"v", 0.0)
			world.set_field(id, &"l", &"v", v + 0.5 * minutes)


func _initialize() -> void:
	_test_exact_matches_ticking()
	_test_strided_matches_ticking()
	_test_stride_choice()
	_test_cap()
	_test_nothing_to_do()
	if _failures.is_empty():
		print("PASS sim catch up")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _scheduler(systems: Array) -> SimScheduler:
	var scheduler := SimScheduler.new(SimWorld.new(9, 0.0))
	for system: SimSystem in systems:
		scheduler.add_system(system)
	scheduler.world.spawn({&"g": {&"v": 0.0}, &"l": {&"v": 0.0}})
	scheduler.world.spawn({&"l": {&"v": 10.0}})
	return scheduler


func _text(world: SimWorld) -> String:
	return JSON.stringify(world.to_data(), "", true, true)


func _test_exact_matches_ticking() -> void:
	var ticking := _scheduler([Grow.new(), Linear.new()])
	var away := _scheduler([Grow.new(), Linear.new()])
	ticking.advance_to(30.0)
	away.advance_to(30.0)
	ticking.advance_to(1000.0)
	_expect(away.catch_up_stride() == 1, "a rule with the default stride makes catch-up exact")
	_expect(away.catch_up(1000.0) == 970, "catch_up reports the ticks it ran")
	_expect(_text(away.world) == _text(ticking.world), "exact catch-up equals ticking, generator included")


func _test_strided_matches_ticking() -> void:
	var ticking := _scheduler([Linear.new()])
	var away := _scheduler([Linear.new()])
	ticking.advance_to(1000.5)
	_expect(away.catch_up_stride() == 60, "step-size independent rules stride")
	_expect(away.catch_up(1000.5) == 1000 and away.world.tick == 1000, "16 strides and 40 ticks reach tick 1000")
	for id in [1, 2]:
		var a: float = ticking.world.get_field(id, &"l", &"v")
		var b: float = away.world.get_field(id, &"l", &"v")
		_expect(absf(a - b) < 1e-9, "entity %d matches ticking within rounding (%f vs %f)" % [id, a, b])
	_expect(away.world.last_updated(1) == 1000, "strided steps mark entities updated")


func _test_stride_choice() -> void:
	_expect(_scheduler([Linear.new(1, 60), Linear.new(5, 60)]).catch_up_stride() == 60,
		"a stride every rate divides is used")
	_expect(_scheduler([Linear.new(1, 60), Linear.new(7, 7)]).catch_up_stride() == 7,
		"the smallest stride is used")
	_expect(_scheduler([Linear.new(7, 7), Linear.new(60, 60)]).catch_up_stride() == 1,
		"a stride some rate does not divide falls back to exact")
	# A rule every 5 ticks runs the same total minutes whatever the start.
	var ticking := _scheduler([Linear.new(5, 60)])
	var away := _scheduler([Linear.new(5, 60)])
	ticking.advance_to(3.0)
	away.advance_to(3.0)
	ticking.advance_to(733.0)
	away.catch_up(733.0)
	var a: float = ticking.world.get_field(2, &"l", &"v")
	var b: float = away.world.get_field(2, &"l", &"v")
	_expect(absf(a - b) < 1e-9, "a slower rule gets the same minutes from an unaligned start (%f vs %f)" % [a, b])


func _test_cap() -> void:
	var away := _scheduler([Linear.new()])
	away.advance_to(10.0)
	var ran := away.catch_up(100010.0, 600)
	_expect(ran == 600 and away.world.tick == 610, "the cap limits the ticks caught up (%d)" % ran)
	_expect(is_equal_approx(away.world.minute_of(away.world.tick), 100010.0),
		"time beyond the cap is skipped: the world resumes at the clock's minute")
	_expect(away.advance_to(100010.0) == 0, "nothing is left due afterwards")
	_expect(away.catch_up(100011.0, 600) == 1, "later ticks run as usual")


func _test_nothing_to_do() -> void:
	var away := _scheduler([Grow.new()])
	away.advance_to(50.0)
	_expect(away.catch_up(20.0) == 0 and away.world.tick == 50, "catching up to the past does nothing")
	var empty := SimScheduler.new(SimWorld.new(1, 0.0))
	_expect(empty.catch_up(500.0) == 500 and empty.world.tick == 500, "a world with no rules just advances its tick")
