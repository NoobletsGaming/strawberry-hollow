extends "res://tests/sandboxed_test.gd"
## The simulation's saved record without files: an exact JSON round trip,
## save-load-continue matching an uninterrupted run, each entity keeping its
## own component set, one-time outcomes across repeated loads, entities set
## aside by a keep-check, and bad data refused.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter test_sim_save

var _failures: Array[String] = []


## Grows `g.v` by a random amount each step, so the generator's state matters.
class Grow extends SimSystem:
	func needs() -> Array[StringName]:
		return [&"g"]

	func step(world: SimWorld, minutes: float, ids: PackedInt64Array) -> void:
		for id in ids:
			var v: float = world.get_field(id, &"g", &"v", 0.0)
			world.set_field(id, &"g", &"v", v + world.rng().randf() * minutes / 3.0)


func _initialize() -> void:
	_test_json_round_trip()
	_test_continue_matches_uninterrupted()
	_test_component_sets()
	_test_once()
	_test_set_aside()
	_test_exact_floats()
	_test_problems()
	if _failures.is_empty():
		print("PASS sim save")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _scheduler(seed_value := 7) -> SimScheduler:
	var scheduler := SimScheduler.new(SimWorld.new(seed_value, 100.0))
	scheduler.add_system(Grow.new())
	return scheduler


func _populate(world: SimWorld) -> void:
	world.spawn({&"g": {&"v": 0.0}, &"tag": {&"name": "first"}})
	world.spawn({&"g": {&"v": 1.0 / 3.0}})
	world.spawn({&"tag": {&"name": "no growth"}})


## As a store writes it: full precision, then parsed back.
func _through_json(data: Dictionary) -> Variant:
	return JSON.parse_string(JSON.stringify(data, "", true, true))


## Load encoded data through JSON, as the store does.
func _load(world: SimWorld, encoded: Dictionary) -> bool:
	return SimSave.decode(world, _through_json(encoded), [], func(_e: Variant, _w: String) -> void: pass,
		[] as Array[Callable])


func _same(a: SimWorld, b: SimWorld) -> bool:
	return JSON.stringify(a.to_data(), "", true, true) == JSON.stringify(b.to_data(), "", true, true)


func _test_json_round_trip() -> void:
	var original := _scheduler()
	_populate(original.world)
	original.advance_to(160.0)
	var saved := SimSave.encode(original.world)
	_expect(saved.rng_state is String and saved.seed is String, "seed and rng_state are saved as strings")
	_expect(int(saved.version) == SimWorld.SAVE_VERSION and SimWorld.SAVE_VERSION == 2, "the format is version 2")
	var copy := _scheduler(0)
	_expect(_load(copy.world, saved), "the world loads from JSON")
	_expect(_same(copy.world, original.world), "a JSON round trip gives the same world, generator included")
	_expect(copy.world.rng().state == original.world.rng().state, "the generator state comes back bit for bit")


func _test_continue_matches_uninterrupted() -> void:
	var straight := _scheduler()
	_populate(straight.world)
	straight.advance_to(400.0)
	var first := _scheduler()
	_populate(first.world)
	first.advance_to(250.0)
	var resumed := _scheduler(0)
	_expect(_load(resumed.world, SimSave.encode(first.world)), "the saved world loads")
	resumed.advance_to(400.0)
	_expect(_same(resumed.world, straight.world),
		"save, load and continue matches an uninterrupted run exactly")


func _test_component_sets() -> void:
	var scheduler := _scheduler()
	var world := scheduler.world
	_populate(world)
	world.add_component(3, &"g", {&"v": 2.0})
	world.remove_component(1, &"tag")
	world.add_component(2, &"late", {&"since": 5})
	var copy := _scheduler(0)
	_load(copy.world, SimSave.encode(world))
	for id in [1, 2, 3]:
		_expect(copy.world.components_of(id) == world.components_of(id),
			"entity %d keeps exactly its components: %s" % [id, copy.world.components_of(id)])


func _test_once() -> void:
	var world := SimWorld.new(1)
	var seeded := 0
	for visit in 10:
		var loaded := SimWorld.new(1)
		if visit > 0:
			_expect(_load(loaded, SimSave.encode(world)), "visit %d loads" % visit)
		else:
			loaded = world
		if loaded.once(&"seed_meadow"):
			seeded += 1
			loaded.spawn({&"tag": {&"name": "meadow"}})
		world = loaded
	_expect(seeded == 1 and world.entity_count() == 1, "a one-time outcome happens once over ten loads (%d)" % seeded)
	_expect(world.has_happened(&"seed_meadow") and not world.has_happened(&"other"), "has_happened reports it")
	_expect(world.to_data().once == ["seed_meadow"], "once keys are saved")


func _test_set_aside() -> void:
	var world := SimWorld.new(3)
	world.spawn({&"kind": {&"name": "rose"}})
	var lily := world.spawn({&"kind": {&"name": "lily"}, &"g": {&"v": 4.0}})
	world.spawn({&"kind": {&"name": "daisy"}})
	var data: Dictionary = _through_json(world.to_data())
	var no_lilies := func(entry: Dictionary) -> String:
		return "no lily here" if str(entry.components.get("kind", {}).get("name", "")) == "lily" else ""
	var aside: Array = []
	var collect := func(entry: Variant, why: String) -> void: aside.append([entry, why])
	var checks: Array[Callable] = [no_lilies]
	var loaded := SimWorld.new()
	_expect(SimSave.decode(loaded, data, [], collect, checks), "decode loads the rest")
	_expect(not loaded.is_alive(lily) and loaded.entity_count() == 2, "the refused entity is not in the world")
	_expect(aside.size() == 1 and int(aside[0][0].id) == lily and aside[0][1] == "no lily here",
		"it is handed to set_aside verbatim, with why")
	_expect(loaded.next_id() > lily, "next_id stays above it")
	var newcomer := loaded.spawn({&"kind": {&"name": "tulip"}})
	_expect(newcomer != lily, "its ID is never reused")
	# A later build that has lilies takes it back.
	var entries: Array = []
	for pair: Array in aside:
		entries.append(pair[0])
	var restored := SimWorld.new()
	var again: Array = []
	var checks_none: Array[Callable] = []
	_expect(SimSave.decode(restored, _through_json(loaded.to_data()), entries,
		func(entry: Variant, why: String) -> void: again.append(entry), checks_none),
		"decode with the earlier set-aside entries")
	_expect(restored.is_alive(lily) and float(restored.get_field(lily, &"g", &"v")) == 4.0 and again.is_empty(),
		"the set-aside entity comes back as it was")
	_expect(restored.is_alive(newcomer) and restored.entity_count() == 4, "and the rest are still there")
	# One that would clash with a live ID stays aside.
	var clash: Array = []
	SimSave.decode(SimWorld.new(), _through_json(restored.to_data()), [entries[0]],
		func(entry: Variant, why: String) -> void: clash.append(why), checks_none)
	_expect(clash.size() == 1 and str(clash[0]).contains("already exists"), "a set-aside entry whose ID is taken stays aside")


func _test_exact_floats() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var tagged := 0
	var wrong := 0
	for i in 5000:
		var v := (rng.randf() - 0.3) * pow(10.0, rng.randi_range(-6, 6))
		var stored: Variant = SimSave.exact(v)
		if stored is String:
			tagged += 1
		if SimSave.number(JSON.parse_string(JSON.stringify([stored], "", true, true))[0]) != v:
			wrong += 1
	_expect(wrong == 0, "every float comes back bit for bit through JSON (%d wrong)" % wrong)
	_expect(tagged > 0 and tagged < 5000, "only floats text cannot carry are tagged (%d of 5000)" % tagged)
	_expect(SimSave.number("f64:zz") == "f64:zz" and SimSave.number(2.5) == 2.5, "number() leaves other values alone")


func _test_problems() -> void:
	var good: Dictionary = _through_json(SimWorld.new(5).to_data())
	_expect(SimSave.problem(good) == "", "a fresh world's data passes")
	var cases := {
		"not a dictionary": [],
		"old version": _with(good, "version", 1),
		"no entities": _with(good, "entities", null),
		"bad seed": _with(good, "rng_state", "twelve"),
		"bad start": _with(good, "start_minute", "noon"),
		"bad once": _with(good, "once", "x"),
		"entity without id": _with(good, "entities", [{"components": {}}]),
		"duplicate entity": _with(good, "entities", [{"id": 1, "components": {}}, {"id": 1, "components": {}}]),
		"row not a dictionary": _with(good, "entities", [{"id": 1, "components": {"g": 3}}]),
	}
	for label: String in cases:
		_expect(SimSave.problem(cases[label]) != "", "problem() refuses " + label)
		_expect(not SimSave.decode(SimWorld.new(), cases[label] if cases[label] is Dictionary else {}, [],
			func(_e: Variant, _w: String) -> void: pass, [] as Array[Callable]), "decode refuses " + label)


func _with(data: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := data.duplicate(true)
	if value == null:
		copy.erase(key)
	else:
		copy[key] = value
	return copy
