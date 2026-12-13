extends "res://tests/sandboxed_test.gd"
## The plant rules caught up after time away match ticking through it: growth
## and moisture within rounding, nectar within one stride's worth at bloom.
## Also the keep-check that sets aside plants with a missing definition.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter plant_catch_up

const DEF := preload("res://features/ecology/plants/defs/meadow_flower.tres")
const TOLERANCE := 1e-9

var _failures: Array[String] = []


func _initialize() -> void:
	_test_matches_ticking()
	_test_stride()
	_test_keep_check()
	if _failures.is_empty():
		print("PASS plant catch up")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _meadow() -> SimScheduler:
	var scheduler := SimScheduler.new(SimWorld.new(42, 0.0))
	PlantRules.install(scheduler)
	var world := scheduler.world
	for setup: Array in [[1.0, 0, 0.0], [0.3, 1, 0.5], [0.9, 1, 0.95], [0.6, 2, 0.0], [0.1, 0, 0.2]]:
		var parts := PlantSpawn.components(DEF)
		parts[PlantRules.MOISTURE][&"level"] = setup[0]
		parts[PlantRules.GROWTH] = {&"stage": setup[1], &"progress": setup[2]}
		world.spawn(parts)
	return scheduler


func _test_matches_ticking() -> void:
	var ticking := _meadow()
	var away := _meadow()
	for scheduler: SimScheduler in [ticking, away]:
		scheduler.advance_to(45.0)
		scheduler.world.submit(WaterPlant.new(2, 0.5, "test"))
		scheduler.advance_to(50.0)
	ticking.advance_to(3050.0)
	_expect(away.catch_up(3050.0) == 3000, "catch-up runs the 3,000 minutes away")
	var nectar_slack := DEF.nectar_per_hour / 60.0 * PlantRules.CATCH_UP_STRIDE + TOLERANCE
	for id in ticking.world.query([PlantRules.IDENTITY]):
		var a := _state(ticking.world, id)
		var b := _state(away.world, id)
		_expect(a.stage == b.stage, "plant %d reaches the same stage (%d vs %d)" % [id, a.stage, b.stage])
		_expect(absf(a.progress - b.progress) <= TOLERANCE, "plant %d progress matches (%f vs %f)" % [id, a.progress, b.progress])
		_expect(absf(a.moisture - b.moisture) <= TOLERANCE, "plant %d moisture matches (%f vs %f)" % [id, a.moisture, b.moisture])
		_expect(absf(a.nectar - b.nectar) <= nectar_slack,
			"plant %d nectar within one stride at bloom (%f vs %f)" % [id, a.nectar, b.nectar])


func _test_stride() -> void:
	_expect(_meadow().catch_up_stride() == PlantRules.CATCH_UP_STRIDE, "the plant rules catch up a game hour at a time")
	_expect(PlantRules.stride_for(7) == 56 and PlantRules.stride_for(1) == 60 and PlantRules.stride_for(90) == 90,
		"the stride is a multiple of the rate")


func _test_keep_check() -> void:
	var check := PlantRules.keep_check(PlantCatalog.default())
	var known := {"id": 1, "components": {"identity": {"def": String(DEF.id)}}}
	var unknown := {"id": 2, "components": {"identity": {"def": "moon_lily"}}}
	var other := {"id": 3, "components": {"stone": {"size": 2}}}
	_expect(check.call(known) == "", "a plant with a known definition is kept")
	_expect(str(check.call(unknown)).contains("moon_lily"), "a plant with a missing definition is set aside, saying which")
	_expect(check.call(other) == "", "an entity that is not a plant is kept")


func _state(world: SimWorld, id: int) -> Dictionary:
	return {
		"moisture": float(world.get_field(id, PlantRules.MOISTURE, &"level")),
		"stage": int(world.get_field(id, PlantRules.GROWTH, &"stage")),
		"progress": float(world.get_field(id, PlantRules.GROWTH, &"progress")),
		"nectar": float(world.get_field(id, PlantRules.NECTAR, &"amount", 0.0)),
	}
