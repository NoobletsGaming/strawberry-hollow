extends "res://tests/sandboxed_test.gd"
## Stage only the original bank. From the invitation on, the same runner
## crosses the real moss, branch and water one physics tick at a time.
const OPENING := preload("res://levels/act_i/opening.tscn")
var failures := 0
var scene
var story
var route
var path
var player
var touch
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

func _slope_clumps() -> Array[MultiMeshInstance3D]:
	# The server-free test renderer reports identity for every MultiMesh
	# transform. Put each clump in its own batch, at its real bank scale.
	var slope := Node3D.new()
	slope.name = "SlipGarden"
	scene.bank._bank_ground.add_child(slope)
	var beds: Array[MultiMeshInstance3D] = []
	var leaf := BoxMesh.new()
	leaf.size = Vector3(0.5,0.16,0.48)
	var seat: Vector3 = scene.meeting._seat
	for offset: Vector3 in [Vector3(0,2.6,-24), Vector3(15.6,2.8,-31.9), Vector3(60,1,-44)]:
		var bed := MultiMeshInstance3D.new()
		slope.add_child(bed)
		bed.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 20.0),seat+offset)
		var source := MultiMesh.new()
		source.mesh = leaf
		source.transform_format = MultiMesh.TRANSFORM_3D
		source.instance_count = 1
		source.set_instance_transform(0,Transform3D.IDENTITY)
		bed.multimesh = source
		beds.append(bed)
	return beds

func _from_bank(help: bool) -> bool:
	scene._on_ride_finished()
	scene._start_bank()
	scene.advance(12.1)
	scene.set_player_position(scene.trail.mini_point(190, 45, 0))
	for i in 1200:
		scene.advance(0.05)
		if story.phase == &"offer" and story.armed:
			break
	if not _check(story.phase == &"offer" and story.armed, "Invitation available after the original line"):
		return false
	if help:
		_tap(KEY_E)
		scene.advance(1.65)
		for i in 3:
			_tap(KEY_E)
			scene.advance(0.64)
	var slope := _slope_clumps()
	var full: Array[MultiMesh] = [slope[0].multimesh,slope[1].multimesh,slope[2].multimesh]
	_tap(KEY_Q)
	scene.advance(2.5)
	route = story.route
	if not _check(full[0].instance_count == 1 and full[1].instance_count == 1
			and slope[0].multimesh.instance_count == 0 and slope[1].multimesh.instance_count == 0
			and slope[2].multimesh == full[2] and full[2].instance_count == 1,
			"Clear only the ride foliage entering the swing and little shelter"):
		return false
	if not _check(is_instance_valid(route) and route.phase == &"map", "Handback and refusal both lead to the map"):
		return false
	path = route.traversal
	_check(story.took_dipper == help and story.returned_with == (3 if help else 0)
		and route.silk.count == story.returned_with, "The real water stays with the spider")
	scene.advance(1.75)
	_check(scene.sequence_camera.current and scene.bank._paper.visible and route.paper._unfold > 0.99
		and scene.meeting._card._root.visible == false, "The original marked map opens between them")
	_check(scene.sequence_camera.is_position_in_frustum(route.paper._focal), "Home is in frame")
	for i in 500:
		scene.advance(0.05)
		if route.phase == &"trail":
			break
	return _check(route.phase == &"trail" and scene.gameplay_camera.current
		and not scene.bank._paper.visible and scene.meeting.phase == &"idle", "Walk from the same seat under player control")

func _walk() -> void:
	# Use the fast path on both visits, one ordinary movement input per physics
	# tick. No story clock jumps, forced camera, retry or relocation on trail.
	var state := &"climb"
	var elapsed := 0.0
	var step := 0
	var jump_ticks := 0
	var just_jumped := false
	var old_d := 0.0
	for tick in 22 * Engine.physics_ticks_per_second:
		await physics_frame
		if failures > 0:
			return
		scene.advance(dt)
		if route.phase == &"tree":
			break
		var d: float = path.distance_along
		var stand: bool = path.grounded
		if route.phase != &"trail" or absf(d - old_d) >= 1.5 or path.misses != 0:
			_check(false, "Problem walking at " + String(state))
			return
		old_d = d
		var prior := state
		var move := Vector2.ZERO
		match state:
			&"climb":
				move = Vector2.UP
				if step < 2 and d >= 3.55 + step * 3.0 and stand:
					step += 1
					jump_ticks = 2
				if d >= 15.90:
					move = Vector2.ZERO
					state = &"wait"
			&"wait":
				if path.vine_free and elapsed >= 0.96:
					state = &"arm"
			&"arm":
				if elapsed >= 0.25 and stand:
					touch.set_touch_grip(true)
					touch.set_touch_grip(false)
					if not _check(path.stations.grip_armed, "tap to arm grip"):
						return
					state = &"grip"
			&"grip":
				move = Vector2.UP
				if not just_jumped and stand and d >= 18.85:
					jump_ticks = 2
					just_jumped = true
				if path.stations.has_active_station():
					state = &"swing"
			&"swing":
				var angle: float = path.stations.swing_angle
				var omega: float = path.stations.swing_angular_velocity
				move = Vector2.UP if omega >= 0.0 else Vector2.DOWN
				if angle >= 0.86 and angle <= 1.18 and omega > 0.55:
					jump_ticks = 2
					state = &"flight"
			&"flight":
				move = Vector2.UP
		if state != prior:
			print("WALK ", prior, " -> ", state, " feet=", path.local_feet, " t=", route.since)
			elapsed = 0.0
		else:
			elapsed += dt
		player.set_touch_move(move)
		player.set_touch_actions(jump_ticks > 0, false)
		jump_ticks = maxi(0, jump_ticks - 1)
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	touch.clear_touch_input()
	_check(route.phase == &"tree" and path.has_swung and path.grounded, "Same journey reaches the Tree")

func _run() -> void:
	dt = 1.0 / Engine.physics_ticks_per_second
	if not _probe_first_character():
		quit(1)
		return
	scene = _probe_open_slot()
	if not _check(scene.trip.enabled and scene.trip.read().is_empty() and scene.phase == &"ride",
			"Selected journey owns a fresh record [%s]" % scene.trip.problem):
		quit(1)
		return
	_refs()
	if _from_bank(true):
		_check(not path.bend_open and route.day.house == null, "No second house can be seen on the way to work")
		await _walk()
		if failures == 0:
			await _right_fork()
		if failures == 0:
			await _welcome()
	if is_instance_valid(scene):
		scene.queue_free()
		await scene.tree_exited
	for i in 5:
		await process_frame
	print("HOLLOW_MORNING ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

func _refs() -> void:
	story = scene.hollow
	player = scene.adaptive_actor.player
	touch = scene.adaptive_actor.hud.chibi_input
	route = story.route
	if is_instance_valid(route):
		path = route.traversal

func _reopen(expected: String) -> bool:
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	var clock := root.get_node("WorldClock")
	clock.load_saved()
	scene = _probe_open_slot()
	_refs()
	if not _check(scene.phase == &"hollow" and is_instance_valid(route) and route.phase == &"tree"
			and scene.trip.read().get("stage") == expected and not scene._read_problem,
			"Reopen %s from disk [%s]" % [expected,scene.trip.problem]):
		return false
	await _ticks(18)
	return _check(path.grounded and path.bend_open and scene.gear.ready_to_leave()
		and scene.map_taken and scene.map_pickup_count == 1 and player._controls_enabled
		and route.moss.completed and route.moss.spent == 2 and route.moss.seams == 2
		and story.returned_with == 3 and route.silk.count == 3 and route.silk.satisfied
		and scene.trip.read().gestures.swung, "Wardrobe, map, remembered dew, crossing and one finished home")

func _approach_bed() -> bool:
	for point in [Vector2(27.0,39.62),Vector2(27.0,41.63),Vector2(26.61,42.4)]:
		if not await _to(point.x,point.y):
			return false
	if not route.day.awake:
		for i in 200:
			if route.day.armed:
				break
			scene.advance(0.05)
		_check(route.council.acting.goodnight_done, "Pip stays until goodnight before offering sleep")
	return _check(route.day.armed and route.day.cutaway >= 0.98 and scene.sequence_camera.current,
			"A bedside choice in the open room")

func _step_out() -> bool:
	for point in [Vector2(27.0,41.48), Vector2(27,39.54), Vector2(27,36.7)]:
		if not await _to(point.x,point.y):
			return false
	return _check(scene.gameplay_camera.current and route.day.cutaway < 0.01 and not route.day.armed,
			"Walk out through the doorway and recover the follow camera")

func _welcome() -> void:
	if not _check(route.day.beat == &"trail" and not path.bend_open and scene.trip.read().get("stage") == "rest",
			"Finished work saved before turning the corner [%s]" % scene.trip.problem):
		return
	for point in [Vector2(11.18,32.56), Vector2(6.23,32.55), Vector2(3.21,32.53)]:
		if not await _to(point.x,point.y):
			return
	for i in 470:
		await _ticks(1)
		if route.council.return_phase == &"return_gather":
			break
		var toward := Vector3.LEFT.rotated(Vector3.UP,-player._camera_yaw)
		player.set_touch_move(Vector2(toward.x,toward.z) * 0.48)
	player.set_touch_move(Vector2.ZERO)
	if not _check(route.council.return_phase == &"return_gather" and not path.bend_open, "Walk back to the Tree before the answer"):
		return
	scene.advance(11.8)
	await _ticks(8)
	if not _check(route.council.return_phase == &"done" and path.bend_open and scene.gameplay_camera.current, "Nell opens the path after the promise"):
		return
	for point in [Vector2(4.48,32.6), Vector2(10.87,32.51), Vector2(14.57,30.75), Vector2(17.85,30.75), Vector2(22.89,31.10)]:
		if not await _to(point.x,point.y):
			return
	if not _check(route.day.beat == &"trail", "Let the player linger before the bend"):
		return
	for tick in 260:
		await _ticks(1)
		if route.day.beat == &"reveal":
			break
		var local := Vector3.RIGHT.rotated(Vector3.UP,-player._camera_yaw)
		player.set_touch_move(Vector2(local.x,local.z) * 0.63)
	player.set_touch_move(Vector2.ZERO)
	if not _check(route.day.beat == &"reveal" and scene.sequence_camera.current
			and not path.retry_enabled, "One reveal on entering the clearing"):
		return
	await _ticks(10)
	scene.advance(6.9)
	if not _check(route.day.beat == &"home" and scene.gameplay_camera.current and path.retry_enabled
			and scene.trip.read().get("stage") == "home", "First return of control with no forced sleep"):
		return
	if not await _to(26.87,32.4) or not await _to(27.0,37.5) or not await _approach_bed():
		return
	var clock := root.get_node("WorldClock")
	var day_before := int(clock.day)
	_tap(KEY_Q)
	await _ticks(45)
	_tap(KEY_E)
	if not _check(route.day.beat == &"home" and not route.day.armed and clock.day == day_before,
			"Stay up means stay up"):
		return
	if not await _step_out() or not await _reopen("home") or not await _approach_bed():
		return
	# Interrupt the wake, rebind twice, and verify the same saved morning.
	scene = await _probe_rebind(scene)
	if not is_instance_valid(scene):
		return
	_refs()
	if not is_instance_valid(route):
		_check(false,"Could not return to room after interrupted save")
		return
	await _ticks(26)
	if not _check(route.day.awake and route.day.beat == &"morning" and clock.is_counting()
			and player._controls_enabled, "Adventure time starts on waking"):
		return
	if not await _step_out() or not await _approach_bed():
		return
	# A later bedtime exercises the entire live performance on the same rig.
	clock.advance_minutes(maxf(0,(int(clock.day) * 1440.0 + 1374.0) - float(clock.world_minutes)))
	var target := (int(clock.day) + 1) * 1440 + 420
	var hero: Node = scene.runner
	_tap(KEY_E)
	_tap(KEY_E)
	if not _check(route.day.beat == &"down" and not player._controls_enabled and not clock.is_counting(),
			"One fresh answer, motor parked, ticking suspended"):
		return
	scene.advance(4.65)
	if not _check(route.day.beat == &"dream" and is_equal_approx(clock.world_minutes,target)
			and scene.trip.read().get("wake_minute") == target, "Exactly the next morning from late bedtime [%s]" % scene.trip.problem):
		return
	scene.advance(6.3)
	if not _check(scene.runner == hero and route.day.beat == &"morning" and clock.is_counting()
			and player._controls_enabled and not route.day.armed and path.retry_enabled, "Waking returns the original runner"):
		return
	await _ticks(32)
	if not await _step_out() or not await _reopen("morning") or not await _step_out():
		return
	if not _check(clock.day == int(target / 1440.0) and scene.trip.read().wake_minute == target,
			"A morning reload never spends another day"):
		return
	scene.replay()
	_check(scene.phase == &"ride" and not scene.trip.enabled and story.route == null and not clock.is_counting(),
		"Replay leaves the original record closed to edits")

func _reach(beat: StringName, within := 8.0) -> bool:
	for i in ceili(within / 0.05):
		if route.moss.beat == beat:
			return true
		scene.advance(0.05)
	return _check(false, "Expected " + str(beat) + ", saw " + str(route.moss.beat))

func _to(x: float, d: float) -> bool:
	var start: Vector3 = path.local_feet
	var destination := Vector3(x, 2.2, -d)
	for i in ceili(8.0 / dt):
		await _ticks(1)
		var feet: Vector3 = path.local_feet
		if feet.distance_to(start) > 0.45 or absf(feet.y - 2.20) > 0.12:
			return _check(false, "Continuous east path at " + str(feet))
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

func _right_fork() -> void:
	await _ticks(22)
	for n in 830:
		scene.advance(0.05)
	if not _check(route.council.armed and not path.east_open, "Errand starts only by invitation"):
		return
	_tap(KEY_E)
	var work = route.moss
	if not _reach(&"twig"):
		return
	_check(path.east_open and work.builder == route.council.company.builder, "Briar leads from the same workroom")
	if not await _to(4.43, 32.52) or not await _to(6.05, 32.44):
		return
	if not _check(work.armed and work.gathered == 0 and work.nook.stick.visible, "A fallen twig [%s %s]" % [route.day.beat, scene.trip.problem]):
		return
	_tap(KEY_E)
	_tap(KEY_E)
	if not _reach(&"moss"):
		return
	await _ticks(6)
	_check(work.gathered == 1 and work.spent == 0 and work.nook.stick.visible
		and work.nook.stick.global_position.distance_to(scene.runner.global_position) < 0.90,
		"Only one twig picked up, still riding on the hoodie")
	if not await _to(8.91, 32.94):
		return
	_tap(KEY_E)
	if not _reach(&"carry"):
		return
	_check(work.gathered == 2 and work.spent == 0 and work.bundle.visible and not work.helped, "Chibi lifts the real bundle [%s]" % scene.trip.problem)
	if not await _to(11.86, 32.49):
		return
	_check(work.bundle.position.distance_to(path.local_feet) < 0.93 and work.bundle.position.y > 2.42,
		"The bundle goes where she walks")
	_tap(KEY_E)
	if not _check(work.beat == &"carry" and work.spent == 0, "She cannot spend at a distance"):
		return
	if not await _to(14.70, 32.30):
		return
	_tap(KEY_E)
	_check(work.spent == 2 and work.beat == &"place", "Just enough to lay the bed")
	if not _reach(&"weave"):
		return
	await _ticks(20)
	_check(work.mouse.position.distance_to(work.nook.PILLOW) < 0.01 and work.seams == 0
		and not work.nook.cover.visible and work.armed, "An awake visitor before the roof [%s]" % scene.trip.problem)
	_tap(KEY_E)
	if not _reach(&"settle"):
		return
	scene.advance(2.66)
	_check(work.seams == 1 and not work.completed and not work.nook.cover.visible
		and work.nook.branch.visible, "It falls asleep before the second seam")
	if not _reach(&"weave") or not await _to(11.64, 32.30):
		return
	_tap(KEY_Q)
	_check(work.spent == 2 and work.seams == 1 and not work.delegated, "A detour leaves the knots alone")
	if not await _to(14.70, 32.30):
		return
	_tap(KEY_Q)
	_tap(KEY_E)
	if not _reach(&"laugh"):
		return
	_check(work.delegated and work.helped and not work.completed, "Briar can take over just the last seam")
	if not _reach(&"rest"):
		return
	await _ticks(27)
	_check(work.seams == 2 and work.spent == 2 and work.nook.cover.visible and work.completed
		and scene.gameplay_camera.current and player._controls_enabled and path.retry_enabled,
		"A finished shelter, one debit and camera returned")


const SLOT_LOOK := preload("res://features/runner/appearance/runner_appearance.gd")
const SLOT_LEVEL := preload("res://levels/act_i/opening.tscn")


func _probe_first_character() -> bool:
	# Repeat the Atlas editor's save, identity selection and preview binding.
	var hub := root.get_node("SaveHub")
	var settings := root.get_node("GameSettings")
	var identity := root.get_node("AdventureIdentity")
	var scratch := OS.get_environment(SANDBOX_ENV)
	var safe: bool = DisplayServer.get_name() == "headless" and sandbox_problem(scratch, OS.get_user_data_dir()).is_empty() \
		and is_inside(ProjectSettings.globalize_path(hub.app.dir), scratch) \
		and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)), scratch) \
		and settings.settings_path_override == "" and root.get_node("WorldClock").save_path == ""
	_check(safe, "Wardrobe and clock use the disposable test folders")
	if not safe:
		return false
	var profile: Dictionary = settings.save_custom_chibi({"name": "Mallow", "base": "jade"}, true)
	var id := String(profile.get("id", ""))
	if id.is_empty() or not identity.select_character(id):
		_check(false, "Create the test Chibi")
		return false
	SLOT_LOOK.session_preset = id
	return true


func _probe_open_slot() -> Node:
	var fresh = SLOT_LEVEL.instantiate()
	fresh.automatic = false
	root.add_child(fresh)
	current_scene = fresh
	return fresh


func _probe_rebind(at_home: Node) -> Node:
	var identity := root.get_node("AdventureIdentity")
	var settings := root.get_node("GameSettings")
	var clock := root.get_node("WorldClock")
	var first := SLOT_LOOK.selected_preset()
	var owner_id := String(identity.chibi_id())
	var home_id := String(identity.home_adventure_id())
	var service := WorldSaveService.of(at_home.world_session)
	if service == null or at_home.trip.scope() != service.scope:
		_check(false, "The checkpoint is mounted in the active world")
		return at_home
	var slot := service.scope
	var record_path := slot.path_of(at_home.trip)
	var owned: bool = slot.authority and at_home.trip.host_only and identity.is_selected(first) \
		and at_home.trip.read().get("stage") == "home" \
		and record_path.replace("\\", "/").ends_with("/adventures/%s/levels/act_i/hollow_journey.json" % home_id) \
		and is_inside(ProjectSettings.globalize_path(record_path), OS.get_environment(SANDBOX_ENV))
	_check(owned, "First Chibi owns the home checkpoint")
	if not owned:
		return at_home
	# Bedtime before 07:00 catches an erroneous same-day advance_to_hour.
	var early := (int(clock.day) + 1) * 1440.0 + 240.0
	clock.advance_minutes(early - clock.world_minutes)
	_check(clock.save(), "Save the early bedtime")
	var wake := early + 1440.0 + 180.0
	var timer: SaveParticipant = clock.get("_participant")
	var deny_finish := func(participant: SaveParticipant, ok: bool) -> void:
		if participant == timer and ok and is_equal_approx(clock.world_minutes, wake):
			slot.authority = false
	timer.scope().written.connect(deny_finish)
	var finished := bool(at_home.trip.sleep_to_morning())
	timer.scope().written.disconnect(deny_finish)
	_check(not finished and not slot.authority, "Interrupt after the clock write and before morning commits")
	var pending: Variant = SaveFile.parse(record_path)
	_check(pending is Dictionary and pending.get("data", {}).get("stage") == "sleep_pending", "Intent is durable")
	at_home.queue_free()
	await at_home.tree_exited
	await process_frame
	_check(slot.is_closed() and clock.load_saved() == SaveLoad.Result.SAVE \
		and is_equal_approx(clock.world_minutes, wake), "Clock reloads independently at next morning")

	if not _probe_first_character():
		return null
	var other := _probe_open_slot()
	var second := WorldSaveService.of(other.world_session)
	_check(identity.chibi_id() != owner_id and identity.home_adventure_id() != home_id \
		and second != null and second.scope.dir != slot.dir and other.trip.read().is_empty() and other.phase == &"ride" \
		and is_equal_approx(clock.world_minutes, 1050.0), "An identical look has its own story and clock")
	other.queue_free()
	await other.tree_exited
	await process_frame
	_check(settings.select_chibi(first) and identity.select_character(first), "Reselect the first Atlas entry")
	SLOT_LOOK.session_preset = first
	var resumed := _probe_open_slot()
	var reopened := WorldSaveService.of(resumed.world_session)
	_check(identity.chibi_id() == owner_id and identity.adventure_id() == home_id \
		and reopened != null and reopened.scope.path_of(resumed.trip) == record_path \
		and resumed.trip.read().get("stage") == "morning", "First home reconciles the interrupted sleep")
	resumed.trip.sleep_to_morning()
	var complete: Variant = SaveFile.parse(record_path)
	_check(complete is Dictionary and complete.get("data", {}).get("stage") == "morning" and is_equal_approx(clock.world_minutes, wake),
		"Morning is durable and a repeated request costs no additional day")
	return resumed
