extends "res://tests/sandboxed_test.gd"
## Plant moisture, growth and nectar rules and the water command, headless.

const DEF := preload("res://features/ecology/plants/defs/meadow_flower.tres")
const TOLERANCE := 1e-9

var _failures: Array[String] = []


func _initialize() -> void:
	_test_definition()
	_test_grows_to_bloom()
	_test_dry_pauses_and_recovers()
	_test_neglect_never_kills()
	_test_large_step_matches_small()
	_test_rate_matches_every_tick()
	_test_water_command()
	_test_unknown_def_untouched()
	_test_no_nectar_plant()
	_test_save_and_continue()
	_test_deterministic()
	if _failures.is_empty():
		print("PASS plant rules")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _near(a: float, b: float, tolerance := TOLERANCE) -> bool:
	return absf(a - b) <= tolerance


func _world(every := 1) -> SimScheduler:
	var scheduler := SimScheduler.new(SimWorld.new(42))
	_expect(PlantRules.install(scheduler, null, every), "install the plant rules")
	return scheduler


func _plant(world: SimWorld, moisture := -1.0, stage := 0, progress := 0.0) -> int:
	var parts := PlantSpawn.components(DEF)
	if moisture >= 0.0:
		parts[PlantRules.MOISTURE][&"level"] = moisture
	parts[PlantRules.GROWTH] = {&"stage": stage, &"progress": progress}
	return world.spawn(parts)


func _state(world: SimWorld, id: int) -> Dictionary:
	return {
		"moisture": world.get_field(id, &"moisture", &"level"),
		"stage": world.get_field(id, &"growth", &"stage"),
		"progress": world.get_field(id, &"growth", &"progress"),
		"nectar": world.get_field(id, &"nectar", &"amount", 0.0),
	}


## Calls each rule's step directly with one elapsed time, as a distant plant
## would be stepped.
func _step_rules(scheduler: SimScheduler, minutes: float) -> void:
	var world := scheduler.world
	for system in scheduler.systems():
		system.step(world, minutes, world.query(system.needs()))


func _test_definition() -> void:
	_expect(DEF.problem() == "", "the meadow flower definition is usable: %s" % DEF.problem())
	_expect(PlantCatalog.default().find(&"meadow_flower") == DEF, "the default catalogue has it")
	var bad := PlantDef.new()
	bad.id = &"bad"
	bad.stage_minutes = PackedFloat64Array([1.0])
	_expect(bad.problem() != "", "a definition with the wrong number of stage times is refused")
	_expect(DEF.moist_minutes(1.0, 10.0) == 10.0, "a full plant is moist for a short step")
	_expect(_near(DEF.moist_minutes(1.0, 100000.0), 0.75 * 60.0 / DEF.dry_per_hour),
			"moist minutes stop where the level reaches the threshold")
	_expect(DEF.moist_minutes(0.1, 10.0) == 0.0, "a thirsty plant has no moist minutes")


func _test_grows_to_bloom() -> void:
	var scheduler := _world()
	var world := scheduler.world
	var id := _plant(world)
	var order: Array[String] = []
	for system in scheduler.systems():
		order.append(system.get_script().get_global_name())
	_expect(order == ["PlantNectarSystem", "PlantGrowthSystem", "PlantMoistureSystem"], "rule order: %s" % [order])
	_expect(not PlantRules.install(scheduler) and scheduler.systems().size() == 3, "installing twice adds nothing")
	scheduler.advance_to(360.0)
	_expect(world.get_field(id, &"growth", &"stage") == 1, "a moist sprout becomes a bud after 6 hours: %s" % [_state(world, id)])
	# Keep it watered through bloom and while nectar fills.
	var minute := 360.0
	while minute < 2400.0:
		world.submit(WaterPlant.new(id))
		minute += 60.0
		scheduler.advance_to(minute)
	var state := _state(world, id)
	_expect(state.stage == DEF.last_stage() and state.progress == 0.0, "a watered flower blooms and holds: %s" % [state])
	_expect(state.nectar == DEF.nectar_capacity, "nectar fills to capacity and stops: %s" % [state])


func _test_dry_pauses_and_recovers() -> void:
	var scheduler := _world()
	var world := scheduler.world
	var id := _plant(world, 0.3)
	scheduler.advance_to(600.0)
	var dry := _state(world, id)
	_expect(DEF.is_thirsty(dry.moisture), "the plant has dried out: %s" % [dry])
	var expected := DEF.moist_minutes(0.3, 600.0) / DEF.stage_minutes[0]
	_expect(_near(dry.progress, expected), "growth counts only the moist minutes: %s vs %s" % [dry.progress, expected])
	scheduler.advance_to(3000.0)
	var later := _state(world, id)
	_expect(later.progress == dry.progress and later.stage == dry.stage, "a dry plant pauses: %s" % [later])
	world.submit(WaterPlant.new(id, 1.0, "player"))
	scheduler.advance_to(3060.0)
	var watered := _state(world, id)
	_expect(_near(watered.progress, dry.progress + 60.0 / DEF.stage_minutes[0]),
			"after watering it grows on from where it stopped: %s" % [watered])


func _test_neglect_never_kills() -> void:
	var scheduler := _world()
	var world := scheduler.world
	var id := _plant(world, 1.0, DEF.last_stage())
	scheduler.advance_to(30.0 * 1440.0, -1)
	var state := _state(world, id)
	_expect(world.is_alive(id) and world.components_of(id).size() == 4, "30 days of neglect leave the plant whole")
	_expect(state.moisture == 0.0 and state.stage == DEF.last_stage(), "it is dry but still in bloom: %s" % [state])
	_expect(state.nectar > 0.0 and state.nectar <= DEF.nectar_capacity, "it keeps the nectar it made: %s" % [state])


## One long step against many one-minute steps, from several starting points:
## one that goes dry partway through, one that crosses stages, one in bloom.
func _test_large_step_matches_small() -> void:
	var starts := [[1.0, 0, 0.0], [0.4, 0, 0.5], [1.0, 1, 0.9], [0.6, 2, 0.0], [0.1, 1, 0.2]]
	for minutes in [600.0, 61.5, 2000.0]:
		var big := _world()
		var small := _world()
		var ids: Array[int] = []
		for s: Array in starts:
			ids.append(_plant(big.world, s[0], s[1], s[2]))
			_plant(small.world, s[0], s[1], s[2])
		_step_rules(big, minutes)
		var whole := floori(minutes)
		for i in whole:
			_step_rules(small, 1.0)
		if minutes > whole:
			_step_rules(small, minutes - whole)
		for id in ids:
			var a := _state(big.world, id)
			var b := _state(small.world, id)
			_expect(a.stage == b.stage and _near(a.progress, b.progress) and _near(a.moisture, b.moisture),
					"%s min: one step matches many for growth and moisture: %s vs %s" % [minutes, a, b])
			var start_stage: int = starts[ids.find(id)][1]
			if start_stage == DEF.last_stage() or a.stage < DEF.last_stage():
				_expect(_near(a.nectar, b.nectar), "%s min: nectar matches with no bloom crossing: %s vs %s" % [minutes, a, b])
			else:
				_expect(b.nectar - a.nectar <= DEF.nectar_per_hour * minutes / 60.0 + TOLERANCE,
						"%s min: nectar trails by at most one step at bloom: %s vs %s" % [minutes, a, b])


## A scheduler that steps plants every 10 ticks matches one that steps every
## tick, at every tenth tick.
func _test_rate_matches_every_tick() -> void:
	var slow := _world(10)
	var fast := _world(1)
	var a := _plant(slow.world, 0.5, 0, 0.3)
	_plant(fast.world, 0.5, 0, 0.3)
	slow.advance_to(1440.0)
	fast.advance_to(1440.0)
	var x := _state(slow.world, a)
	var y := _state(fast.world, a)
	_expect(x.stage == y.stage and _near(x.progress, y.progress) and _near(x.moisture, y.moisture),
			"every 10 ticks matches every tick: %s vs %s" % [x, y])


func _test_water_command() -> void:
	var scheduler := _world()
	var world := scheduler.world
	var id := _plant(world, 0.2)
	var rock := world.spawn({&"identity": {&"def": &"rock"}})
	_expect(world.submit(WaterPlant.new(999)) == "target is gone", "watering nothing is refused")
	_expect(world.submit(WaterPlant.new(rock)) == "target cannot be watered", "watering a rock is refused")
	_expect(world.submit(WaterPlant.new(id, 0.0)) == "no water", "watering with no water is refused")
	_expect(world.submit(WaterPlant.new(id, 0.5, "fairy")) == "", "watering a plant is accepted")
	_expect(world.get_field(id, &"moisture", &"level") == 0.2, "it waits for the next tick")
	scheduler.step()
	_expect(_near(world.get_field(id, &"moisture", &"level"), 0.7 - DEF.dry_per_hour / 60.0),
			"it applies at the start of the next tick, then dries")
	_expect(world.submit(WaterPlant.new(id, 5.0)) == "", "watering a nearly full plant is accepted")
	scheduler.step()
	_expect(_near(world.get_field(id, &"moisture", &"level"), 1.0 - DEF.dry_per_hour / 60.0), "moisture clamps at full")
	world.take_changes()
	world.submit(WaterPlant.new(id, 1.0, "player"))
	world.despawn(id)
	scheduler.step()
	var refused := world.take_changes().refused
	_expect(refused.size() == 1 and refused[0].actor == "player" and refused[0].command == "water",
			"a target gone by the next tick is refused with who asked: %s" % [refused])


func _test_unknown_def_untouched() -> void:
	var scheduler := _world()
	var world := scheduler.world
	var parts := PlantSpawn.components(DEF)
	parts[PlantRules.IDENTITY] = {&"def": &"from_a_newer_build"}
	var id := world.spawn(parts)
	var before := _state(world, id)
	scheduler.advance_to(1000.0)
	_expect(_state(world, id) == before, "a plant whose definition is unknown is left as it is")


func _test_no_nectar_plant() -> void:
	var mushroom := DEF.duplicate() as PlantDef
	mushroom.id = &"test_mushroom"
	mushroom.nectar_capacity = 0.0
	var catalog := PlantCatalog.default()
	_expect(catalog.add(mushroom), "a second definition joins the catalogue")
	var scheduler := SimScheduler.new(SimWorld.new())
	PlantRules.install(scheduler, catalog)
	var id := scheduler.world.spawn(PlantSpawn.components(mushroom))
	_expect(not scheduler.world.has_component(id, &"nectar"), "a plant with no nectar has no nectar component")
	scheduler.advance_to(400.0)
	_expect(scheduler.world.get_field(id, &"growth", &"stage") == 1, "the same rules grow it")


## Save partway, load into a fresh world, carry on: the same as never stopping.
func _test_save_and_continue() -> void:
	var straight := _world()
	var paused := _world()
	for world in [straight.world, paused.world]:
		_plant(world, 1.0)
		_plant(world, 0.35, 1, 0.5)
		_plant(world, 0.8, 2, 0.0)
	straight.world.despawn(1)
	paused.world.despawn(1)
	straight.advance_to(1500.0)
	paused.advance_to(700.0)
	var resumed := _world()
	_expect(resumed.world.load_data(paused.world.to_data()), "load the saved plants")
	resumed.advance_to(1500.0)
	_expect(JSON.stringify(resumed.world.to_data()) == JSON.stringify(straight.world.to_data()),
			"save, load and carry on matches an uninterrupted run")


func _test_deterministic() -> void:
	var runs: Array[String] = []
	for run in 2:
		var scheduler := _world()
		for i in 20:
			_plant(scheduler.world, 0.2 + 0.04 * i, i % 3, 0.05 * i)
		for hour in 48:
			if hour % 7 == 0:
				scheduler.world.submit(WaterPlant.new(1 + hour % 20, 0.6))
			scheduler.advance_to(60.0 * (hour + 1))
		runs.append(JSON.stringify(scheduler.world.to_data()))
	_expect(runs[0] == runs[1], "two runs from the same start are identical")
