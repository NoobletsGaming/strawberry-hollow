extends "res://tests/sandboxed_test.gd"

## The world scope joined to a world session through `WorldSaveService`: a
## record registered in it loads at once, saves at SaveHub moments and on
## level exit, and is released with the session; a guest session writes no
## host-only record; ten visits leave nothing behind; the room in the intro
## world is the `building` record of that world.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter world_save_scope

const WORLDS := "user://test_world_save_scope"
const INTRO := "res://levels/intro_home/intro_home.tscn"

var _checks := 0
var _failures := 0
var _hub: Node


## A world record: a counter, host-only like the room and the simulation.
class Counter extends SaveParticipant:
	var count := 0
	var loaded_from: SaveLoad.Result = SaveLoad.Result.FRESH

	func _init() -> void:
		key = &"counter"
		host_only = true

	func _save_data() -> Dictionary:
		return {"count": count}

	func _load_data(data: Variant, loaded: SaveLoad) -> void:
		loaded_from = loaded.result
		count = int(data.count) if data != null else 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_hub = root.get_node("SaveHub")
	_hub.worlds_dir = WORLDS
	_wipe()
	await _record_lives_with_the_session()
	await _guest_writes_nothing()
	await _visits_leave_nothing()
	await _intro_room_is_a_world_record()
	_wipe()
	print("=== WORLD SAVE SCOPE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## A bare session like `LivingWorld.open` makes, without a level or a clock.
func _open(world_id: StringName, role := WorldSession.Role.LOCAL) -> WorldSession:
	var session := WorldSession.new()
	session.world_id = world_id
	session.role = role
	session.add_service(WorldSaveService.new(_hub))
	root.add_child(session)
	session.start()
	return session


func _record_lives_with_the_session() -> void:
	var session := _open(&"meadow")
	var service := WorldSaveService.of(session)
	_check(service != null and service.scope != null and service.scope.dir == WORLDS.path_join("meadow"),
		"The session's world scope is at <worlds>/<world_id>")
	_check(_hub.world_scopes().has(service.scope), "The hub lists the open world scope")
	var counter := Counter.new()
	_check(service.scope.register(counter) and counter.loaded_from == SaveLoad.Result.FRESH, "A fresh world loads fresh")
	counter.count = 3
	await process_frame
	_hub.request_moment(&"interval")
	var path: String = service.scope.path_of(counter)
	_check(_saved_count(path) == 3, "A SaveHub moment writes the world's records")
	await process_frame
	counter.count = 4
	_hub.request_moment(&"scene_changed")
	_check(_saved_count(path) == 3, "scene_changed does not reach the world (it arrives after the level is gone)")
	counter.count = 5
	session.queue_free()
	await process_frame
	await process_frame
	_check(_saved_count(path) == 5, "Leaving the tree saves the world (level_exit)")
	_check(counter.scope() == null and _hub.world_scopes().is_empty(), "The record and the scope are released")
	var reopened := _open(&"meadow")
	var again := Counter.new()
	WorldSaveService.of(reopened).scope.register(again)
	_check(again.loaded_from == SaveLoad.Result.SAVE and again.count == 5, "The next visit loads it back")
	reopened.queue_free()
	await process_frame


func _guest_writes_nothing() -> void:
	var guest := _open(&"meadow", WorldSession.Role.GUEST)
	var counter := Counter.new()
	var scope: SaveScope = WorldSaveService.of(guest).scope
	scope.register(counter)
	_check(not scope.authority and counter.loaded_from == SaveLoad.Result.NO_AUTHORITY and counter.count == 0,
		"A guest's world scope has no authority and reads no host-only record")
	var path := scope.path_of(counter)
	var before := FileAccess.get_file_as_string(path)
	counter.count = 99
	await process_frame
	_hub.request_moment(&"close")
	guest.queue_free()
	await process_frame
	_check(FileAccess.get_file_as_string(path) == before, "A guest session writes nothing to the host's world")
	var host := _open(&"meadow", WorldSession.Role.GUEST)
	var host_scope: SaveScope = WorldSaveService.of(host).scope
	host.role = WorldSession.Role.HOST
	_check(host_scope.authority, "Becoming the host gives the scope authority")
	host.queue_free()
	await process_frame


func _visits_leave_nothing() -> void:
	var participants := SaveScope.live_participants()
	var connections: int = _hub.get_signal_connection_list(&"moment").size()
	for visit in 10:
		var session := _open(&"visits")
		var counter := Counter.new()
		WorldSaveService.of(session).scope.register(counter)
		counter.count += 1
		session.queue_free()
		await process_frame
	_check(SaveScope.live_participants() == participants, "Ten visits leave the participant count flat")
	_check(_hub.get_signal_connection_list(&"moment").size() == connections, "Ten visits leave no moment connections")
	_check(_hub.world_scopes().is_empty() and WorldSession.live_count() == 0, "Ten visits leave no open scope or session")


func _intro_room_is_a_world_record() -> void:
	var participants := SaveScope.live_participants()
	var level := (load(INTRO) as PackedScene).instantiate()
	root.add_child(level)
	current_scene = level
	for _frame in 5:
		await process_frame
	var record: BuildRecord = level.get("record")
	var session: WorldSession = level.get("world_session")
	_check(record != null and record.key == &"building" and record.host_only
		and record.scope() == WorldSaveService.of(session).scope
		and record.scope().path_of(record) == WORLDS.path_join("adventures").path_join(
			root.get_node("AdventureIdentity").adventure_id()).path_join("levels/intro/building.json"),
		"The intro room is the building record of the intro world")
	var layout: BuildLayout = level.get("layout")
	var item := layout.item(layout.ids()[0])
	item.at += Vector2(0.01, 0.0)
	layout.commit(item)
	_check(FileAccess.file_exists(record.scope().path_of(record)), "A change saves the room at once")
	current_scene = null
	level.free()
	await process_frame
	_check(SaveScope.live_participants() == participants and _hub.world_scopes().is_empty(),
		"Leaving the room releases its record and closes its world scope")


func _saved_count(path: String) -> int:
	var envelope: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return int(envelope.data.count) if envelope is Dictionary else -1


func _wipe() -> void:
	_remove_tree(ProjectSettings.globalize_path(WORLDS))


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
