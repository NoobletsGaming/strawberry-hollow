extends "res://tests/sandboxed_test.gd"
## Start from the existing legacy home fixture. Only the movement adapter,
## viewport and WorldClock are used after leaving Chibi's pillow.
const JOURNAL := preload("res://tests/test_hollow_journal.gd")
const OPEN := JOURNAL.OPEN
const OUT := JOURNAL.OUT
const BED := JOURNAL.BED
var scene
var clock
var day
var player
var path
var owner := ""
var home := ""
var glen
var dt := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ",detail)
	else:
		push_error("FAIL: "+detail)
	return ok

func _run() -> void:
	if not _check(sandbox_problem(OS.get_environment(SANDBOX_ENV),OS.get_user_data_dir()).is_empty(), "Private home"):
		quit(2)
		return
	clock = root.get_node("WorldClock")
	var identity := root.get_node("AdventureIdentity")
	owner = identity.chibi_id()
	home = identity.home_adventure_id()
	dt = 1.0 / Engine.physics_ticks_per_second
	clock.set_process(false)
	_open()
	var ok := await _visit()
	if is_instance_valid(scene):
		scene.queue_free()
		await scene.tree_exited
	clock.set_process(true)
	for i in 4:
		await process_frame
	print("GLEN WALK ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func _open() -> void:
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene

func _fixture() -> bool:
	var prior := {
		"stage":"home","chibi_id":owner,"home_adventure_id":home,"took_dipper":false,"returned_with":0,
		"beads":[[1.76,.6552,.036],[2.21,.55,.026]],
		"gestures":{"climbed":true,"balanced":true,"swung":true,"stood_beside":true,"heard_elders":true},
		"deferred":true,"gathered":2,"spent":2,"seams":2,"helped":true,"delegated":true
	}
	var trip = scene.trip
	return _check(trip.enabled and trip.read().is_empty() and trip._check(prior) == "" \
		and trip._save_world() and trip._store(prior) and trip.sleep_to_morning(),"A legacy home wakes at dawn")

func _reload() -> bool:
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	clock.load_saved()
	_open()
	if not _check(scene.phase == &"hollow" and scene.trip.read().get("stage") == "morning", "Same adventure at dawn"):
		return false
	day = scene.hollow.route.day
	path = scene.hollow.route.traversal
	player = scene.adaptive_actor.player
	glen = day.glen
	await _wait(.42)
	return _check(is_instance_valid(glen) and day.awake and path.grounded and player._controls_enabled \
		and glen.record.owns() and glen.record.scope() == scene.trip.scope(),"Glen mounted with existing meadow")

func _wait(seconds: float) -> void:
	for i in ceili(seconds / dt):
		await physics_frame
		scene.advance(dt)

func _tap(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func _walk(points: Array) -> bool:
	for point: Vector2 in points:
		var goal := Vector3(point.x,2.2,-point.y)
		var arrived := false
		for i in ceili(5.0 / dt):
			await physics_frame
			scene.advance(dt)
			var step: Vector3 = goal - path.local_feet
			if step.length() < .14:
				arrived = true
				break
			var move := step.normalized().rotated(Vector3.UP,-player._camera_yaw)
			player.set_touch_move(Vector2(move.x,move.z)*clampf(step.length(),.26,.89))
		player.set_touch_move(Vector2.ZERO)
		await _wait(.33)
		if not arrived or not path.grounded:
			return _check(false,"Walk to %s stopped at %s" % [goal,path.local_feet])
	return true

func _choose(action: String, value: Variant = null) -> bool:
	for i in glen.entries.size():
		var pick: Dictionary = glen._current
		if pick.verb == action and (value == null or pick.value == value) and glen.card.armed:
			print("CHOICE ",action," feet=",path.local_feet)
			_tap(KEY_E)
			await _wait(.44)
			if glen.mode in ["tend","sew_pocket","pollen","cross"]:
				for j in 40:
					scene.advance(.10)
					if not glen.busy():
						break
				await _wait(.32)
			return true
		_tap(KEY_Q)
		await _wait(.28)
	return _check(false,"No %s available at %s. Choices %s" % [action,path.local_feet,glen.entries])

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	if not _check(not glen.record.state.seen and glen.pins().is_empty(),"An old save gains no unexplored pins"):
		return false
	if not await _walk(OUT + [Vector2(29.7,35.4),Vector2(33.6,35.4),Vector2(35.14,35.4)]):
		return false
	if not _check(glen.record.state.seen and not glen.pins().is_empty(),"Walk through the new gate"):
		return false
	if not await _walk([Vector2(36.86,37.24)]) or not await _choose("pollen"):
		return false
	if not _check(glen.record.state.brush == "1111","Hum bell pollen on brush"):
		return false
	if not await _walk([Vector2(37.56,34.0)]) or not await _choose("cross",1):
		return false
	if not _check(glen.record.state.lines.has("0100"),"Keep a Bumblecup with its parents"):
		return false
	if not await _walk([Vector2(40.42,34.0)]) or not await _choose("plant","0100"):
		return false
	if not _check(glen.record.state.beds[1].code == "0100" and glen.flush(),"Save this seed on the real clock"):
		return false
	if not await _walk([Vector2(39.0,35.4),Vector2(31.65,35.4),Vector2(28.7,35.4)] + BED):
		return false
	if not _check(day.armed,"Sleep after the walk"):
		return false
	_tap(KEY_E)
	for i in 73:
		scene.advance(.16)
		if day.beat == &"morning":
			break
	await _wait(.44)
	if not _check(day.beat == &"morning" and glen.record.state.beds[1].age == 1080,"The night grows the same seed"):
		return false
	if not await _reload():
		return false
	return _check(glen.record.state.beds[1].code == "0100" and glen.record.state.beds[1].age == 1080 \
		and glen.record.state.lines["0100"].donor == "1111","Reload the flower and its lineage")
