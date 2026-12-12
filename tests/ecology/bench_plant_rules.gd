extends SceneTree
## Times the plant rules over many flowers. Not a test, so the runner skips
## it. Run it with:
##   godot --headless --path . --script res://tests/ecology/bench_plant_rules.gd [-- --count 10000 --ticks 60]
## It prints the average time per tick for each part: the scheduler's query and
## mark_updated, each rule, taking the change list, and the same three rules
## written against dictionary rows with get_field and set_field.

const DEF := preload("res://features/ecology/plants/defs/meadow_flower.tres")


func _initialize() -> void:
	var count := 10000
	var ticks := 60
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i] == "--count":
			count = int(args[i + 1])
		elif args[i] == "--ticks":
			ticks = int(args[i + 1])
	print("plant rules bench: %d flowers, %d ticks, %s build" % [count, ticks, "debug" if OS.is_debug_build() else "release"])
	_columns(count, ticks)
	_rows(count, ticks)
	quit(0)


func _spawn_all(world: SimWorld, count: int) -> void:
	for i in count:
		var parts := PlantSpawn.components(DEF)
		parts[PlantRules.MOISTURE][&"level"] = 0.3 + 0.7 * float(i % 97) / 96.0
		parts[PlantRules.GROWTH][&"stage"] = i % 3
		world.spawn(parts)
	world.take_changes()


func _columns(count: int, ticks: int) -> void:
	var scheduler := SimScheduler.new(SimWorld.new(1))
	PlantRules.install(scheduler)
	var world := scheduler.world
	_spawn_all(world, count)
	var systems := scheduler.systems()
	var spent := {"query": 0, "mark_updated": 0, "take_changes": 0}
	for system in systems:
		spent[system.get_script().get_global_name()] = 0
	for t in ticks:
		world.tick += 1
		for system in systems:
			var started := Time.get_ticks_usec()
			var ids := world.query(system.needs())
			spent.query += Time.get_ticks_usec() - started
			started = Time.get_ticks_usec()
			system.step(world, 1.0, ids)
			spent[system.get_script().get_global_name()] += Time.get_ticks_usec() - started
			started = Time.get_ticks_usec()
			world.mark_updated(ids)
			spent.mark_updated += Time.get_ticks_usec() - started
		var started := Time.get_ticks_usec()
		world.take_changes()
		spent.take_changes += Time.get_ticks_usec() - started
	var total := 0
	for key: String in spent:
		total += spent[key]
		print("  columns %-20s %8.3f ms/tick" % [key, spent[key] / 1000.0 / ticks])
	print("  columns %-20s %8.3f ms/tick" % ["total", total / 1000.0 / ticks])


## The same rules through get_field and set_field on dictionary rows.
func _rows(count: int, ticks: int) -> void:
	var world := SimWorld.new(1)
	_spawn_all(world, count)
	var catalog := PlantCatalog.default()
	var ids := world.query([PlantRules.IDENTITY, PlantRules.GROWTH, PlantRules.MOISTURE, PlantRules.NECTAR])
	var started := Time.get_ticks_usec()
	for t in ticks:
		for id in ids:
			var def := catalog.find(world.get_field(id, &"identity", &"def"))
			var level: float = world.get_field(id, &"moisture", &"level")
			var moist := def.moist_minutes(level, 1.0)
			if world.get_field(id, &"growth", &"stage") == def.last_stage():
				var amount: float = world.get_field(id, &"nectar", &"amount")
				world.set_field(id, &"nectar", &"amount", minf(def.nectar_capacity, amount + def.nectar_per_hour * moist / 60.0))
		for id in ids:
			var def := catalog.find(world.get_field(id, &"identity", &"def"))
			var stage: int = world.get_field(id, &"growth", &"stage")
			if stage < def.last_stage():
				var progress: float = world.get_field(id, &"growth", &"progress")
				var moist := def.moist_minutes(world.get_field(id, &"moisture", &"level"), 1.0)
				world.set_field(id, &"growth", &"progress", progress + moist / def.stage_minutes[stage])
		for id in ids:
			var def := catalog.find(world.get_field(id, &"identity", &"def"))
			var level: float = world.get_field(id, &"moisture", &"level")
			world.set_field(id, &"moisture", &"level", maxf(0.0, level - def.dry_per_hour / 60.0))
		world.take_changes()
	print("  rows    %-20s %8.3f ms/tick (rules and changes only)" % ["total", (Time.get_ticks_usec() - started) / 1000.0 / ticks])
