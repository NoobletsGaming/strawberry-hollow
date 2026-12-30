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
	await _ticks(8)
	_check(path.grounded and not route.guide.tugged and not path.vine_free, "The far side is still out of reach")
	scene.advance(3.0)
	_check(route.guide.doubled_back and scene.meeting._pip.position.z > -5.0, "Pip comes back to a waiting friend")
	var steps := 0
	var launch := 0
	var max_y := 0.0
	var state := &"climb"
	var time := 0.0
	var jumping := 0
	var grasped := false
	var old_distance := 0.0
	var aim := 0.0
	for tick in 29 * Engine.physics_ticks_per_second:
		await _ticks(1)
		var d: float = path.distance_along
		var y: float = path.local_feet.y
		max_y = maxf(max_y, y)
		if tick % Engine.physics_ticks_per_second == 0:
			print("TRACE ", state, " ", path.local_feet, " grounded=", path.grounded,
				" station=", path.stations.get_movement_mode(), " angle=", path.stations.swing_angle)
		if absf(d - old_distance) > 0.9:
			_check(false, "Continuous walking distance at " + str(d))
			break
		old_distance = d
		var prior := state
		var axis := Vector2.ZERO
		match state:
			&"climb":
				axis = Vector2.UP
				if steps < 2 and path.grounded and d >= 3.55 + 3.0 * steps:
					steps += 1
					jumping = 2
				if d >= 15.95:
					axis = Vector2.ZERO
					state = &"pad"
					_check(steps == 2 and path.has_climbed and max_y >= 2.15, "Two real ledge climbs")
					_check(path.has_balanced, "Chibi balances on the actual branch")
			&"pad":
				if path.vine_free:
					_check(route.guide.tugged and path.swing.enabled, "Pip frees a physical handhold")
					state = &"miss"
			&"miss":
				axis = Vector2.UP if d < 20.6 else Vector2.ZERO
				if y < 0.55 and path.misses > 0:
					state = &"wait"
			&"wait":
				if time > 0.45:
					_check(path.misses == 1 and route.sounds.river_weight > 0.50, "A single creek miss and the sound of water")
					_tap(KEY_R)
					old_distance = path.distance_along
					if not _check(absf(old_distance - 16.15) < 0.10 and path.vine_free, "Local retry keeps the vine loose"):
						break
					state = &"retry"
			&"retry":
				if time > 0.20:
					aim = player._camera_yaw
					_check(not path.stations.grip_armed, "No grip tap before jumping for a reachable vine")
					state = &"grip"
			&"grip":
				axis = Vector2.UP
				if path.grounded and launch == 0 and d >= 18.85:
					launch = 1
					jumping = 2
				if path.stations.has_active_station():
					grasped = true
					_check(absf(angle_difference(aim,player._camera_yaw)) < 0.02, "Jump catches the vine without turning the camera")
					state = &"ride"
			&"ride":
				var angle: float = path.stations.swing_angle
				var velocity: float = path.stations.swing_angular_velocity
				axis = Vector2.UP if velocity >= 0.0 else Vector2.DOWN
				if angle >= 0.86 and angle <= 1.18 and velocity > 0.55:
					_check(absf(angle_difference(aim,player._camera_yaw)) < 0.02, "Release lines up with the same camera heading")
					jumping = 2
					state = &"leap"
			&"leap":
				axis = Vector2.UP
				if path.on_shore:
					_check(grasped and launch == 1 and path.has_swung, "Jump, grip, swing and release land across the stream")
					state = &"arrive"
			&"arrive":
				axis = Vector2.UP
				if route.phase == &"tree":
					break
		if prior != state:
			print("PROGRESS ", state, " ", path.local_feet)
			time = 0.0
		else:
			time += dt
		player.set_touch_move(axis)
		player.set_touch_actions(jumping > 0, false)
		jumping = maxi(0, jumping - 1)
		if time > (8.0 if state == &"climb" else 4.2):
			_check(false, "Stalled during " + str(state) + " near " + str(path.local_feet))
			break
	touch.clear_touch_input()
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	_check(path.has_swung and route.phase == &"tree" and scene.phase == &"hollow"
		and path.distance_along >= 31.0, "Tree reached on foot from the clearing")
	_check(story.took_dipper and story.returned_with == 3 and path.misses == 1, "Retry preserved the earlier choice")

func _run() -> void:
	dt = 1.0 / Engine.physics_ticks_per_second
	scene = OPENING.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	story = scene.hollow
	player = scene.adaptive_actor.player
	touch = scene.adaptive_actor.hud.chibi_input
	if _from_bank(false):
		await _ticks(12)
		_check(path.grounded and scene.gameplay_camera.current, "Refusal is playable with no further request")
	scene.replay()
	_check(story.route == null and scene.phase == &"ride" and player.get_node_or_null("StationInteractor") == null,
		"Replay detaches the old trail and station inputs")
	await process_frame
	if _from_bank(true):
		await _walk()
	scene.replay()
	_check(story.route == null and story.returned_with == 0 and scene.phase == &"ride", "Reset from the Tree")
	scene.queue_free()
	for tick in 4:
		await process_frame
	print("HOLLOW_TRAIL ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
