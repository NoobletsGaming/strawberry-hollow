extends "res://tests/sandboxed_test.gd"
## The opening refusal is a validated fixture. After that, act through the
## viewport, real physics and WorldClock. Only the game's services write care.
const OPEN := preload("res://levels/act_i/opening.tscn")

var promise := {}
var failures := 0
var scene
var route
var path
var player
var clock
var grove
var rounds
var crew
var owner := ""
var home := ""
var dt := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)
	return ok

func _tap(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame
		scene.advance(dt)

func _run() -> void:
	clock = root.get_node("WorldClock")
	var scratch := OS.get_environment(SANDBOX_ENV)
	var hub := root.get_node("SaveHub")
	var identity := root.get_node("AdventureIdentity")
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(scratch, OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir), scratch)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)), scratch)
			and root.get_node("GameSettings").settings_path_override == "" and clock.save_path == ""
			and identity.is_selected("chibi"), "Local test owner and disposable save scopes"):
		quit(1)
		return
	owner = identity.chibi_id()
	home = identity.home_adventure_id()
	dt = 1.0 / Engine.physics_ticks_per_second
	# Freeze only automatic minute accumulation, including across reloads.
	var ticking: bool = clock.is_processing()
	clock.set_process(false)
	_open()
	var ok: bool = await _visit()
	if is_instance_valid(scene):
		scene.queue_free()
		await scene.tree_exited
	clock.set_process(ticking)
	for i in 5:
		await process_frame
	print("HOLLOW_ERRAND ", "PASS" if ok and failures == 0 else "FAIL", " failures=",failures)
	quit(0 if ok and failures == 0 else 1)

func _open() -> void:
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene

func _home_fixture() -> bool:
	var id := root.get_node("AdventureIdentity")
	var record := {
		"stage": "home", "chibi_id": id.chibi_id(), "home_adventure_id": id.home_adventure_id(),
		"took_dipper": false, "returned_with": 0, "beads": [[1.76,0.6552,0.036],[2.21,0.55,0.026]],
		"gestures": {"climbed": true, "balanced": true, "swung": true, "stood_beside": true, "heard_elders": true},
		"deferred": true, "gathered": 2, "spent": 2, "seams": 2, "helped": true, "delegated": true
	}
	return scene.trip.enabled and scene.trip.read().is_empty() and scene.trip._check(record) == "" \
		and scene.trip._save_world() and scene.trip._store(record)

func _reopen(stage: String) -> bool:
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	clock.load_saved()
	_open()
	route = scene.hollow.route
	var record: Dictionary = scene.trip.read()
	if not _check(scene.phase == &"hollow" and not scene._read_problem and is_instance_valid(route)
			and scene.trip.load_result == SaveLoad.Result.SAVE and record.get("stage") == stage
			and record.chibi_id == owner and record.home_adventure_id == home
			and record.gestures.heard_elders and route.council.heard_elders
			and not record.took_dipper and record.returned_with == 0
			and record.beads.size() == 2 and not scene.hollow.took_dipper, "Same owner, meeting and refusal"):
		return false
	var original := [[1.76,0.6552,0.036],[2.21,0.55,0.026]]
	for i in 2:
		for j in 3:
			if not is_equal_approx(record.beads[i][j],original[i][j]):
				return _check(false, "Live drinking changed the first meeting")
	path = route.traversal
	player = scene.adaptive_actor.player
	await _ticks(20)
	return _check(path.grounded and player._controls_enabled and scene.map_taken
		and route.moss.completed and route.moss.spent == 2, "Playable return to " + stage)

func _bind() -> bool:
	grove = route.day.garden
	rounds = route.day.rounds
	if not _check(route.day.awake and clock.is_counting() and is_instance_valid(grove)
			and grove.sim.enabled and is_instance_valid(rounds) and rounds.service == scene.rounds
			and scene.rounds.enabled, "The restored garden and both helpers share one world"):
		return false
	crew = rounds.neighbours
	return _check(is_instance_valid(crew) and crew.pip == route.guide.pip
		and crew.sorrel == route.council.company.wonder, "The same two neighbours")

func _approach_bed() -> bool:
	for point in [Vector2(27.0,39.62),Vector2(27.0,41.63),Vector2(26.61,42.4)]:
		if not await _to(point.x,point.y):
			return false
	# On a restored first night Pip still comes through the door, says
	# goodnight and leaves. The bed remains a voluntary choice afterwards.
	for tick in 420:
		if route.council.acting.goodnight_done and route.day.armed:
			break
		await _ticks(1)
	if not _check(route.council.acting.goodnight_done, "Pip leaves before the first sleep"):
		return false
	return _check(route.day.armed and route.day.cutaway >= 0.98 and scene.sequence_camera.current,
			"A bedside choice in the open room")

func _step_out() -> bool:
	for point in [Vector2(27.0,41.48), Vector2(27,39.54), Vector2(27,36.7)]:
		if not await _to(point.x,point.y):
			return false
	return _check(scene.gameplay_camera.current and route.day.cutaway < 0.01 and not route.day.armed,
			"Walk out through the doorway and recover the follow camera")

func _to(x: float, d: float) -> bool:
	var start: Vector3 = path.local_feet
	var destination := Vector3(x, 2.2, -d)
	for i in ceili(8.0 / dt):
		await _ticks(1)
		var feet: Vector3 = path.local_feet
		if feet.distance_to(start) > 0.45 or absf(feet.y - 2.20) > 0.12:
			return _check(false, "Lost continuous motion at " + str(feet))
		start = feet
		var motion := destination - feet
		motion.y = 0.0
		if motion.length() < 0.14:
			player.set_touch_move(Vector2.ZERO)
			await _ticks(26)
			return _check(path.grounded and (scene.gameplay_camera.current or (route.day.cutaway > 0.05 and scene.sequence_camera.current)), "Walked to " + str(path.local_feet))
		var direction := motion.normalized().rotated(Vector3.UP, -player._camera_yaw)
		player.set_touch_move(Vector2(direction.x, direction.z) * clampf(motion.length(), 0.26, 0.68))
	player.set_touch_move(Vector2.ZERO)
	return _check(false, "Stalled " + str(path.local_feet) + " on the way to " + str(destination))

func _step(minutes: int) -> bool:
	if minutes < 0:
		return _check(false,"Only advance the game clock")
	if minutes > 0:
		clock.advance_minutes(minutes)
	if not grove.sim.sync():
		return _check(false,grove.sim.problem)
	await _ticks(3)
	return true

func _until(phase: String, offset := 0) -> bool:
	for i in 48:
		if scene.rounds.state().phase == phase:
			if not await _step(offset):
				return false
			return _check(scene.rounds.state().phase == phase, "Observe " + phase)
		if not await _step(1):
			return false
	return _check(false, "Expected " + phase + ", saw " + str(scene.rounds.state()))

func _visible() -> bool:
	for prop in [crew.pip,crew.sorrel,crew.dipper,crew.ewer]:
		if not is_instance_valid(prop) or not prop.is_visible_in_tree() or not prop.global_transform.is_finite():
			return false
	return true


func _visit() -> bool:
	if not _home_fixture() or not await _reopen("home") or not await _approach_bed():
		return false
	_tap(KEY_E)
	scene.advance(4.65)
	scene.advance(6.3)
	await _ticks(24)
	if not _bind() or not await _step_out() or not await _step(9) or not _commission():
		return false
	# First departure +36. The last knot is due at +39, in flight.
	if not await _cross(1, false):
		return false
	var idle: Dictionary = scene.rounds.state()
	if not await _step(idle.next_sip - idle.tick) or not await _cross(2, true):
		return false
	return true

func _commission() -> bool:
	var kit = grove.sim.making
	if not grove.sim.gather() or not kit.learn() or not kit.gather():
		return false
	var ticket: int = kit.lift([0,0,0,0],0,true)
	if not ticket or not kit.deliver(ticket) or not kit.place(0,true) or not kit.delegate():
		return false
	promise = kit._read()
	return _check(promise.cord_paid == 2 and promise.reeds_paid == 0 and promise.due == promise.asked + 30,
		"One shared bay and five promised pieces")

func _sample(low: bool) -> bool:
	var p: Vector3 = crew.pip.position
	var lane := absf(p.x+1.28) < 0.18 and p.y < 3.28 if low else p.x > 0.65 and p.y > 3.55
	return _check(_visible() and path.bridge_ready and crew._skim == low and lane and p.z > -25 and p.z < -19,
		"Crossing low=%s at %s" % [low,p])

func _cross(n: int, low: bool) -> bool:
	if not await _until("travel"):
		return false
	var start: Dictionary = scene.rounds.state()
	if not _check(start.actor == "pip" and start.kind == "web" and start.source == "sorrel"
			and start.request == n and start.due == start.started+20 and crew._skim == low
			and (promise.due < start.started if low else promise.due == start.started+3),
			"Choose once on an ordinary departure") or not await _step(12):
		return false
	await _ticks(24)
	if not _sample(low) or not grove.sim.flush():
		return false
	var spot: Vector3 = crew.pip.position
	var before: Dictionary = scene.rounds.state()
	var minute: float = clock.world_minutes
	var care: int = scene.rounds._id
	if not await _reopen("morning") or not _bind() or not _sample(low):
		return false
	var after: Dictionary = scene.rounds.state()
	if not _check(clock.world_minutes == minute and scene.rounds._id == care
			and grove.sim._record.load_result == SaveLoad.Result.SAVE and grove.sim.making._read() == promise
			and spot.distance_to(crew.pip.position) < 0.12 and after.phase == "travel"
			and after.tick == before.tick and after.started == start.started and after.due == start.due
			and before.water == 1 and before.refills == n and before.delivered == n-1
			and after.actor == "pip" and after.kind == "web" and after.source == "sorrel" and after.refills == n
			and after.request == n and after.water == 1 and after.delivered == n-1,
			"Same paid bridge, midair flask, clock and position"):
		return false
	if not await _step(11) or scene.rounds.state().delivered != n-1 or not await _step(9):
		return false
	await _ticks(24)
	if scene.rounds.state().phase != "return" or not _sample(false) or not await _step(12):
		return false
	var done: Dictionary = scene.rounds.state()
	return _check(done.phase == "idle" and done.request == n and done.sips == n and done.shares == n
		and done.refills == n and done.web_refills == n and done.delivered == n and done.pours == n
		and done.portions == 3 and done.water == 0 and done.gifts == 0 and grove.sim.making._read() == promise,
		"One drink, one refill and one delivery per request")
