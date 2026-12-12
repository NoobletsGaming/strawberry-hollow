extends SceneTree
## WorldSession through real scene changes: one live session per level, torn
## down on every exit, SaveHub moment routing, and no growth over repeated visits.

const MENU := "res://ui/menu/main_menu.tscn"
const SCENE_TIMEOUT_MSEC := 90000
const SETTLE_FRAMES := 6
## The title screen schedules a berry wiggle 3-5.5 s ahead, and the timer
## outlives a menu left sooner. Wait it out before counting objects, so the
## leak check can compare exactly.
const TITLE_TIMER_WAIT_SEC := 6.0
const LEVELS := [
	{"path": "res://levels/intro_home/intro_home.tscn", "id": &"intro", "sim": true},
	{"path": "res://levels/rooftop_gym/rooftop_parkour_gym.tscn", "id": &"rooftop_gym", "sim": true},
	{"path": "res://levels/first_steps/first_steps_valley.tscn", "id": &"first_steps", "sim": true},
	{"path": "res://levels/nature_obstacle_course/nature_obstacle_course.tscn", "id": &"nature_obstacle_course", "sim": false},
]
const GYM := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const FIRST_STEPS := "res://levels/first_steps/first_steps_valley.tscn"

var _failed := false


func _initialize() -> void:
	ProjectSettings.set_setting("chibi/lan/port", 31000 + OS.get_process_id() % 20000)
	call_deferred("_run")


func _fail(message: String) -> void:
	_failed = true
	printerr("FAIL: " + message)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
	return condition


func _go(path: String) -> bool:
	if change_scene_to_file(path) != OK:
		_fail("could not change to " + path)
		return false
	var deadline := Time.get_ticks_msec() + SCENE_TIMEOUT_MSEC
	while current_scene == null or current_scene.scene_file_path != path:
		if Time.get_ticks_msec() >= deadline:
			_fail("timed out waiting for " + path)
			return false
		await process_frame
	await _settle()
	return true


func _settle() -> void:
	for i in SETTLE_FRAMES:
		await process_frame


func _session_of(scene: Node) -> WorldSession:
	return scene.get(&"world_session") as WorldSession if scene != null else null


func _finish() -> void:
	if _failed:
		printerr("test_world_session_lifecycle: FAIL")
		quit(1)
	else:
		print("PASS test_world_session_lifecycle")
		quit(0)


func _run() -> void:
	if not await _go(MENU):
		_finish()
		return
	if not _check(WorldSession.live_count() == 0, "menu starts with no live session"):
		_finish()
		return
	for level: Dictionary in LEVELS:
		if not await _case_level(level):
			break
	if not _failed:
		await _case_level_to_level()
	if not _failed:
		await _case_save_points()
	if not _failed:
		await _case_leaks()
	_finish()


func _case_level(level: Dictionary) -> bool:
	var path: String = level["path"]
	var id: StringName = level["id"]
	var simulated: bool = level["sim"]
	if not await _go(path):
		return false
	var session := _session_of(current_scene)
	if not _check(session != null and is_instance_valid(session), "%s: world_session valid" % id):
		return false
	_check(WorldSession.live_count() == 1, "%s: live_count 1, got %d" % [id, WorldSession.live_count()])
	_check(session.is_inside_tree(), "%s: session in tree" % id)
	_check(session.is_running(), "%s: session running" % id)
	_check(session.world_id == id, "%s: world_id is %s" % [id, session.world_id])
	var sim := SimService.of(session)
	if simulated:
		_check(sim != null and sim.world != null, "%s: SimService with world" % id)
	else:
		_check(sim == null, "%s: no SimService" % id)
	var saves: Array = []
	var closes := [0]
	session.saving.connect(func(reason: StringName) -> void: saves.append(reason))
	session.closing.connect(func() -> void: closes[0] += 1)
	var session_ref: WeakRef = weakref(session)
	var world_ref: WeakRef = weakref(sim.world) if sim != null and sim.world != null else null
	session = null
	sim = null
	if not await _go(MENU):
		return false
	_check(WorldSession.live_count() == 0, "%s: live_count 0 in menu, got %d" % [id, WorldSession.live_count()])
	_check(session_ref.get_ref() == null, "%s: session weakref dead" % id)
	if simulated:
		_check(world_ref != null and world_ref.get_ref() == null, "%s: SimWorld weakref dead" % id)
	_check(saves == [&"level_exit"], "%s: saved once with level_exit: %s" % [id, saves])
	_check(closes[0] == 1, "%s: closing once, got %d" % [id, closes[0]])
	print("case %s: %s" % ["ok" if not _failed else "FAILED", id])
	return not _failed


func _case_level_to_level() -> void:
	if not await _go(GYM):
		return
	var old_ref: WeakRef = weakref(_session_of(current_scene))
	_check(old_ref.get_ref() != null, "gym session exists")
	if not await _go(FIRST_STEPS):
		return
	_check(WorldSession.live_count() == 1, "level-to-level live_count 1, got %d" % WorldSession.live_count())
	_check(old_ref.get_ref() == null, "old gym session dead after direct switch")
	var fresh := _session_of(current_scene)
	_check(fresh != null and fresh.world_id == &"first_steps", "new level has its own session")
	await _go(MENU)
	print("case %s: level to level" % ["ok" if not _failed else "FAILED"])


func _case_save_points() -> void:
	var points: Node = root.get_node("SaveHub")
	if not await _go(GYM):
		return
	var session := _session_of(current_scene)
	if not _check(session != null, "gym session for save points"):
		return
	var saves: Array = []
	session.saving.connect(func(reason: StringName) -> void: saves.append(reason))
	points.call(&"request_moment", &"background")
	_check(saves == [&"background"], "background reaches session once: %s" % [saves])
	await process_frame
	await process_frame
	points.call(&"request_moment", &"scene_changed")
	_check(saves == [&"background"], "scene_changed does not reach session: %s" % [saves])
	session = null
	await _go(MENU)
	print("case %s: save points" % ["ok" if not _failed else "FAILED"])


func _snapshot() -> Dictionary:
	var points: Node = root.get_node("SaveHub")
	return {
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"connections": points.get_signal_connection_list(&"moment").size(),
		"world_scopes": points.call(&"world_scopes").size(),
		"participants": SaveScope.live_participants(),
	}


## A snapshot taken once the menu's pending timers have fired.
func _quiet_snapshot() -> Dictionary:
	await create_timer(TITLE_TIMER_WAIT_SEC).timeout
	await _settle()
	return _snapshot()


func _case_leaks() -> void:
	var visit2: Dictionary = {}
	var visit10: Dictionary = {}
	for visit in range(1, 11):
		if not await _go(GYM):
			return
		if not await _go(MENU):
			return
		_check(WorldSession.live_count() == 0, "visit %d: live_count 0 in menu" % visit)
		if visit == 2:
			visit2 = await _quiet_snapshot()
		elif visit == 10:
			visit10 = await _quiet_snapshot()
	print("leak visit 2:  ", visit2)
	print("leak visit 10: ", visit10)
	_check(int(visit10["nodes"]) <= int(visit2["nodes"]), "node count grew %s -> %s" % [visit2["nodes"], visit10["nodes"]])
	_check(int(visit10["orphans"]) <= int(visit2["orphans"]), "orphans grew %s -> %s" % [visit2["orphans"], visit10["orphans"]])
	_check(int(visit10["connections"]) <= int(visit2["connections"]), "SaveHub moment connections grew %s -> %s" % [visit2["connections"], visit10["connections"]])
	_check(int(visit10["world_scopes"]) == 0, "world scopes left open in the menu: %s" % visit10["world_scopes"])
	_check(int(visit10["participants"]) <= int(visit2["participants"]), "save participants grew %s -> %s" % [visit2["participants"], visit10["participants"]])
	_check(int(visit10["objects"]) <= int(visit2["objects"]), "object count grew %s -> %s" % [visit2["objects"], visit10["objects"]])
	print("case %s: leaks" % ["ok" if not _failed else "FAILED"])
