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
	_tap(KEY_Q)
	scene.advance(2.5)
	route = story.route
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
	scene = OPENING.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	story = scene.hollow
	player = scene.adaptive_actor.player
	touch = scene.adaptive_actor.hud.chibi_input
	if _from_bank(true):
		await _walk()
		if failures == 0:
			await _right_fork()
	scene.replay()
	_check(scene.phase == &"ride" and story.route == null and not player.has_node("StationInteractor"),
		"Replay releases the standing pose and the carrying rig")
	scene.queue_free()
	for i in 5:
		await process_frame
	print("HOLLOW_MOSS ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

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
			return _check(path.grounded and scene.gameplay_camera.current, "Walked to " + str(path.local_feet))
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
	if not _check(work.armed and work.gathered == 0 and work.nook.stick.visible, "A fallen twig"):
		return
	var twig: Node3D = work.nook.stick
	var found_at := twig.global_position
	_tap(KEY_E)
	_tap(KEY_E)
	if not _reach(&"moss"):
		return
	await _ticks(6)
	_check(work.gathered == 1 and work.spent == 0 and work.nook.stick == twig
		and twig.visible and twig.global_position.distance_to(found_at) > 0.36
		and twig.global_position.distance_to(scene.runner.global_position) < 0.90,
		"One twig leaves the ground and tucks into the hoodie")
	if not await _to(8.91, 32.94):
		return
	_check(twig.global_position.distance_to(found_at) > 1.72
		and twig.global_position.distance_to(scene.runner.global_position) < 0.90,
		"The original fork travels along with Chibi")
	_tap(KEY_E)
	if not _reach(&"carry"):
		return
	_check(work.gathered == 2 and work.spent == 0 and work.bundle.visible and not work.helped, "Chibi lifts the real bundle")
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
	_check(not twig.visible and work.gathered == work.spent, "The twig has become part of the bed")
	_check(work.mouse.position.distance_to(work.nook.PILLOW) < 0.01 and work.seams == 0
		and not work.nook.cover.visible and work.armed, "An awake visitor before the roof")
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
