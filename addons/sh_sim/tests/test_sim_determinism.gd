extends "res://tests/sandboxed_test.gd"

## The issue's acceptance checks for the simulation core (#7):
## the same seed and steps give identical state twice, and adding `growth` to
## an entity that already exists starts it growing while removing it stops it,
## with nothing else changed. Also prints a rough timing over 10,000 entities.

const ToyGrowth := preload("res://addons/sh_sim/tests/support/toy_growth_system.gd")

var _failures: Array[String] = []


class Plant extends SimCommand:
	var at: Vector2i

	func _init(who: String, cell: Vector2i) -> void:
		actor = who
		at = cell

	func check(world: SimWorld) -> String:
		for id in world.query([&"place"]):
			if world.get_field(id, &"place", &"cell") == at:
				return "Something already grows here"
		return ""

	func apply(world: SimWorld) -> void:
		world.spawn({&"place": {&"cell": at}, &"growth": {&"progress": 0.0}})


func _initialize() -> void:
	_same_seed_same_world()
	_different_seed_differs()
	_growth_comes_and_goes()
	_time_ten_thousand()
	if _failures.is_empty():
		print("PASS sim determinism")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _expect(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)


func _run_story(seed_value: int) -> Dictionary:
	var world := SimWorld.new(seed_value, 1050.0)
	var scheduler := SimScheduler.new(world)
	scheduler.add_system(ToyGrowth.new())
	var stone := world.spawn({&"place": {&"cell": Vector2i(0, 0)}})
	for x in 5:
		world.submit(Plant.new("host", Vector2i(x + 1, 0)))
	_expect(world.submit(Plant.new("host", Vector2i(0, 0))) != "", "Planting on the stone is refused.")
	scheduler.advance_to(1050.0 + 30.0)
	world.add_component(stone, &"growth", {&"progress": 0.0})
	world.submit(Plant.new("guest", Vector2i(9, 9)))
	scheduler.advance_to(1050.0 + 75.5)
	world.despawn(world.query([&"growth"])[2])
	scheduler.advance_to(1050.0 + 120.0)
	world.take_changes()
	return world.to_data()


func _same_seed_same_world() -> void:
	var first := _run_story(42)
	var second := _run_story(42)
	_expect(first == second, "The same seed and steps give identical state twice.")
	_expect(first["tick"] == 120 and first["entities"].size() == 6,
			"The story ran 120 ticks and left six entities (got %s, %s)." % [first["tick"], first["entities"].size()])
	var reloaded := SimWorld.new()
	_expect(reloaded.load_data(first) and reloaded.to_data() == first, "A world reloaded from its data matches it.")


func _different_seed_differs() -> void:
	_expect(_run_story(42) != _run_story(43), "A different seed gives a different world.")


func _growth_comes_and_goes() -> void:
	var world := SimWorld.new(7)
	var scheduler := SimScheduler.new(world)
	scheduler.add_system(ToyGrowth.new())
	var pebble := world.spawn({&"place": {&"cell": Vector2i(2, 3)}})
	var bystander := world.spawn({&"place": {&"cell": Vector2i(4, 4)}, &"growth": {&"progress": 0.5}})
	scheduler.advance_to(10.0)
	_expect(not world.has_component(pebble, &"growth"), "A pebble without growth does not grow.")
	world.take_changes()

	world.add_component(pebble, &"growth", {&"progress": 0.0})
	var added := world.take_changes()
	_expect(added.changed == PackedInt64Array([pebble]) and added.components_changed(pebble) == [&"growth"],
			"Adding growth is listed as a change to that one entity.")
	scheduler.advance_to(20.0)
	var grown: float = world.get_field(pebble, &"growth", &"progress")
	_expect(grown > 0.09, "Once it has growth, the pebble grows (progress %s after 10 minutes)." % grown)
	_expect(world.last_updated(pebble) == 20, "Growing stamps the pebble's last-updated tick.")

	var place_before := world.get_component(pebble, &"place")
	var bystander_before := world.get_component(bystander, &"growth")
	world.take_changes()
	world.remove_component(pebble, &"growth")
	var rng_state := world.rng().state
	scheduler.advance_to(21.0)
	var bystander_rolls := world.rng().state != rng_state
	world.add_component(pebble, &"growth", {&"progress": 0.0})
	world.remove_component(pebble, &"growth")
	scheduler.advance_to(30.0)
	_expect(not world.has_component(pebble, &"growth"), "Removing growth takes it away.")
	_expect(world.get_component(pebble, &"place") == place_before, "Removing growth leaves the pebble's place.")
	_expect(world.components_of(pebble) == [&"place"], "The pebble has only its place left.")
	_expect(world.last_updated(pebble) == 20, "Without growth, no rule steps the pebble any more.")
	_expect(world.is_alive(pebble), "The pebble still exists.")
	_expect(bystander_rolls, "The bystander kept growing (and drawing numbers).")
	_expect(float(world.get_field(bystander, &"growth", &"progress")) > float(bystander_before[&"progress"]),
			"The bystander kept growing.")


func _time_ten_thousand() -> void:
	var world := SimWorld.new(1)
	var scheduler := SimScheduler.new(world)
	scheduler.add_system(ToyGrowth.new())
	var started := Time.get_ticks_usec()
	for i in 10000:
		world.spawn({&"place": {&"cell": Vector2i(i % 100, floori(i / 100.0))}, &"growth": {&"progress": 0.0}})
	var spawned := Time.get_ticks_usec()
	world.take_changes()
	var query_started := Time.get_ticks_usec()
	var found := world.query([&"growth", &"place"])
	var queried := Time.get_ticks_usec()
	scheduler.step()
	var stepped := Time.get_ticks_usec()
	var changes := world.take_changes()
	var taken := Time.get_ticks_usec()
	_expect(found.size() == 10000 and changes.changed.size() == 10000, "Every one of 10,000 entities grew.")
	print("timing (10,000 entities, debug headless): spawn %.1f ms, query of two components %.2f ms, one growth tick %.2f ms, take changes %.2f ms" % [
		(spawned - started) / 1000.0, (queried - query_started) / 1000.0,
		(stepped - queried) / 1000.0, (taken - stepped) / 1000.0])
