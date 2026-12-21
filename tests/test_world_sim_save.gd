extends "res://tests/sandboxed_test.gd"

## The living world survives leaving and coming back. A real `LivingWorld`
## session saves its simulation as the world record `sim` on exit. The next
## visit loads it and catches up on the clock time since, matching a world
## that never stopped. A plant with a missing definition is set aside and
## kept. A one-time outcome stays done. A truncated save falls back to its
## backup.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter world_sim_save

const WORLDS := "user://test_world_sim_save"
const CLOCK_FILE := "user://test_world_sim_save_clock.json"
const DEF := preload("res://features/ecology/plants/defs/meadow_flower.tres")
const WORLD_ID := &"sim_save_meadow"

var _checks := 0
var _failures := 0
var _hub: Node
var _clock: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_hub = root.get_node("SaveHub")
	_hub.worlds_dir = WORLDS
	_clock = root.get_node("WorldClock")
	_clock.save_path = CLOCK_FILE
	_clock.running = false
	_wipe()
	await _visits()
	_wipe()
	print("=== WORLD SIM SAVE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _visits() -> void:
	_clock.world_minutes = 2000.0
	# First visit: plant a meadow once, tick a while, leave.
	var level := _open()
	var sim := SimService.of(level.get_meta(&"session"))
	var record := _record(level)
	_check(record != null and record.host_only and record.load_result == SaveLoad.Result.FRESH,
		"A first visit's world is fresh, and the sim record is host-only")
	var world := sim.world
	_check(world.once(&"seed_meadow"), "The meadow is seeded on the first visit")
	for i in 4:
		var parts := PlantSpawn.components(DEF)
		parts[PlantRules.MOISTURE][&"level"] = 0.3 + 0.2 * i
		world.spawn(parts)
	var lily_parts := PlantSpawn.components(DEF)
	lily_parts[PlantRules.IDENTITY][&"def"] = &"moon_lily"
	var lily := world.spawn(lily_parts)
	_clock.world_minutes = 2090.0
	sim.scheduler.advance_to(_clock.world_minutes)
	var at_exit := SimSave.encode(world)
	await _close(level)
	var adventure_id := String(root.get_node("AdventureIdentity").adventure_id())
	var path := WORLDS.path_join("adventures").path_join(adventure_id).path_join(
		"levels").path_join(String(WORLD_ID)).path_join("sim.json")
	_check(FileAccess.file_exists(path), "Leaving saves the world as %s" % path)
	var envelope: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(envelope is Dictionary and envelope.key == "sim" and not FileAccess.get_file_as_string(path).contains("\n\t"),
		"The record is the compact sh_save envelope for sim")

	# The reference never stopped: the same world, caught up by ticking.
	var reference := SimScheduler.new(SimWorld.new())
	PlantRules.install(reference)
	SimSave.decode(reference.world, JSON.parse_string(JSON.stringify(at_exit, "", true, true)), [],
		func(_e: Variant, _w: String) -> void: pass, [] as Array[Callable])

	# Time passes elsewhere; the second visit loads and catches up.
	_clock.world_minutes = 2090.0 + 600.0
	reference.advance_to(_clock.world_minutes)
	level = _open()
	sim = SimService.of(level.get_meta(&"session"))
	record = _record(level)
	world = sim.world
	_check(record.load_result == SaveLoad.Result.SAVE and record.caught_up == 600,
		"The next visit loads the save and catches up 600 minutes (%d)" % record.caught_up)
	_check(world.tick == reference.world.tick, "It reaches the clock's tick (%d vs %d)" % [world.tick, reference.world.tick])
	_check(not world.once(&"seed_meadow"), "The meadow is not seeded again")
	_check(not world.is_alive(lily) and world.next_id() > lily, "The plant with a missing definition is set aside, its ID kept")
	for id in reference.world.query([PlantRules.IDENTITY]):
		if id == lily:
			continue
		var a := _state(reference.world, id)
		var b := _state(world, id)
		_check(a.stage == b.stage and absf(a.progress - b.progress) < 1e-9 and absf(a.moisture - b.moisture) < 1e-9
			and absf(a.nectar - b.nectar) <= DEF.nectar_per_hour + 1e-9,
			"Plant %d matches a world that never stopped: %s vs %s" % [id, b, a])
	_clock.world_minutes += 30.0
	sim.scheduler.advance_to(_clock.world_minutes)
	await _close(level)
	envelope = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(envelope.set_aside.size() == 1 and int(envelope.set_aside[0].entry.id) == lily
		and str(envelope.set_aside[0].why).contains("moon_lily"), "The set-aside plant is written back with why")

	# A truncated save falls back to the backup (the first visit's world).
	var whole := FileAccess.get_file_as_string(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(whole.substr(0, whole.length() / 2))
	file.close()
	level = _open()
	record = _record(level)
	_check(record.load_result == SaveLoad.Result.BACKUP, "A truncated save falls back to the backup")
	_check(SimService.of(level.get_meta(&"session")).world.tick == floori(_clock.world_minutes - 2000.0),
		"It is caught up to the clock's minute")
	await _close(level)
	_check(_hub.world_scopes().is_empty(), "Every world scope closed")


func _open() -> Node3D:
	var level := Node3D.new()
	level.name = "SimSaveLevel"
	root.add_child(level)
	var session := LivingWorld.open(level, WORLD_ID, null, true)
	level.set_meta(&"session", session)
	return level


func _close(level: Node3D) -> void:
	level.queue_free()
	await process_frame
	await process_frame


func _record(level: Node3D) -> SimRecord:
	var scope := WorldSaveService.of(level.get_meta(&"session")).scope
	for participant in scope.participants():
		if participant is SimRecord:
			return participant
	return null


func _state(world: SimWorld, id: int) -> Dictionary:
	return {
		"moisture": float(world.get_field(id, PlantRules.MOISTURE, &"level")),
		"stage": int(world.get_field(id, PlantRules.GROWTH, &"stage")),
		"progress": float(world.get_field(id, PlantRules.GROWTH, &"progress")),
		"nectar": float(world.get_field(id, PlantRules.NECTAR, &"amount", 0.0)),
	}


func _wipe() -> void:
	_remove_tree(ProjectSettings.globalize_path(WORLDS))
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(CLOCK_FILE + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(CLOCK_FILE + suffix))


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
