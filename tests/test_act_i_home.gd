extends "res://tests/sandboxed_test.gd"
## Walk the playable runner through the house, then exercise the lunch and replay.

const OPENING := "res://levels/act_i/opening.tscn"
const UPSTAIRS := [
	Vector3(3, 0, -1.4), Vector3(2, 0, -2), Vector3(0, 0, -5.5),
	Vector3(-4.35, 0, -6.20), Vector3(-4.25, 0, -7.15), Vector3(-3.7, 0, -7.15),
	Vector3(0.55, 3, -7.15), Vector3(1.7, 3, -6.9),
	Vector3(1.65, 3, -3.9), Vector3(1.65, 3, -3.15), Vector3(1.65, 3, -1.6)
]
const WINDOW := Vector3(4.2, 3, -2)
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _step(scene: Node, seconds: float) -> void:
	var remaining := seconds
	while remaining > 0.00001:
		var step := minf(remaining, 0.05)
		scene.call("advance", step)
		remaining -= step


func _phase(scene: Node) -> StringName:
	return StringName(scene.get("phase"))


func _run() -> void:
	var scene: Node = (load(OPENING) as PackedScene).instantiate()
	scene.set("automatic", false)
	root.add_child(scene)
	current_scene = scene
	_step(scene, 57.2)
	_check(_phase(scene) == &"wait", "Arrival permits exploration")
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	scene.call("request_photo_join")
	_step(scene, 20.0)
	_check(_phase(scene) == &"inside", "Doorway hands control to the runner")
	if _phase(scene) != &"inside":
		quit(1)
		return
	var home: Node = scene.get_node("Home")
	var runner: CharacterBody3D = scene.get("runner")
	_check(not bool(home.get("window_seen")), "Window is optional on entry")
	_check(not bool(home.get("revealed")), "Box starts closed")
	scene.call("request_home_box")
	_check(_phase(scene) == &"inside", "Box cannot be opened from the doorway")
	for _frame in 8:
		await physics_frame
	# The runner owns movement. Increase the tick rate with time scale so
	# collision integration retains its normal step size.
	Engine.physics_ticks_per_second = 360
	Engine.max_physics_steps_per_frame = 16
	Engine.time_scale = 6.0
	var player: ChibiPlayer = scene.get("adaptive_actor").get("player")
	_check(player != null and player.chibi == runner, "Adaptive actor owns the playable body")
	player.orient_camera_to(Transform3D.IDENTITY)
	var reached := await _walk(scene, runner, UPSTAIRS)
	_check(reached, "Walk from hall to bedroom in socks")
	if reached:
		_check(not bool(home.get("window_seen")), "Direct route skips the window")
		scene.call("request_home_box")
		_check(_phase(scene) == &"box", "Nearby box starts the discovery")
		_step(scene, 6.0)
		_check(bool(home.get("revealed")) and int(home.get("box_open_count")) == 1,
			"Box opens once and reveals its contents")
		_check(bool(home.get("return_called")), "Lunch call follows the discovery")
		var reverse: Array = UPSTAIRS.duplicate()
		reverse.reverse()
		# Continue down the stairs to the dining chair.
		reverse.append(Vector3(3.56, 0, -4.23))
		var returned := await _walk(scene, runner, reverse, true)
		if returned:
			scene.call("request_interaction", &"lunch")
		_check(returned and _phase(scene) == &"lunch", "Returning downstairs can start lunch")
		if _phase(scene) == &"lunch":
			var lunch: Node = scene.get_node_or_null("Lunch")
			if lunch != null:
				_step(scene, 18.0)
				_check(int(lunch.get("attempt_count")) == 3, "Three attempts to join the conversation")
				_step(scene, 12.0)
				_check(bool(lunch.get("note_on_door")), "Trifold and return note stay on the door")
				_step(scene, 6.0)
			else:
				_check(false, "Lunch stage is present")
			_check(_phase(scene) == &"home_complete", "Lunch restores control")
			_check(runner.process_mode != Node.PROCESS_MODE_DISABLED, "Runner is active after lunch")
			var squeak: Node = scene.get_node("BedroomDoorSqueak")
			_check(not bool(squeak.get("played")), "Door stays quiet immediately after goodbye")
			scene.call("set_player_position", Vector3(1.65, 3.1, -3.15))
			_step(scene, 14.0)
			_check(not bool(squeak.get("played")), "Direct upstairs route skips the squeak")
			scene.call("set_player_position", Vector3(2.55, 0.1, -4.95))
			runner.velocity = Vector3(1, 0, 0)
			_step(scene, 14.0)
			_check(not bool(squeak.get("played")), "Moving downstairs does not count as lingering")
			runner.velocity = Vector3.ZERO
			_step(scene, 11.5)
			_check(not bool(squeak.get("played")), "Door stays quiet just before the idle threshold")
			_step(scene, 0.6)
			_check(bool(squeak.get("played")), "Lingering downstairs triggers the door once")
			var quiet_time: float = squeak.get("quiet_time")
			_step(scene, 5.0)
			_check(is_equal_approx(float(squeak.get("quiet_time")), quiet_time), "Door cue does not repeat")
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	scene.call("replay")
	_check(_phase(scene) == &"ride", "Replay returns to the ride")
	_check(not bool(scene.get_node("BedroomDoorSqueak").get("played")), "Replay resets the door cue")
	_step(scene, 57.2)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	scene.call("request_photo_join")
	_step(scene, 20.0)
	_check(_phase(scene) == &"inside" and not bool(home.get("revealed"))
		and not bool(home.get("window_seen")) and int(home.get("box_open_count")) == 0,
		"Replay resets discovery and optional observation")
	scene.call("set_player_position", WINDOW + Vector3.UP * 0.1)
	scene.call("request_interaction", &"look_window")
	player = scene.get("adaptive_actor").get("player")
	player.orient_camera_to(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3.ZERO))
	player.look_by(Vector2(0, -40))
	for _frame in 24:
		await process_frame
	_step(scene, 0.3)
	_check(bool(home.get("window_seen")), "Window observation works on the replay detour")
	scene.call("set_player_position", Vector3(1.65, 3.1, -1.68))
	scene.call("request_home_box")
	_step(scene, 6.0)
	_check(bool(home.get("revealed")) and int(home.get("box_open_count")) == 1,
		"Window detour can also open the box once")
	scene.call("set_player_position", Vector3(3.56, 0.1, -4.23))
	scene.call("request_interaction", &"lunch")
	_step(scene, 0.2)
	_check(_phase(scene) == &"lunch", "Detour reaches lunch")
	_step(scene, 35.0)
	_check(_phase(scene) == &"home_complete", "Replay completes and restores control")
	var pending_squeak: Node = scene.get_node("BedroomDoorSqueak")
	_check(not bool(pending_squeak.get("played")) and float(pending_squeak.get("quiet_time")) > 0.0,
		"Post-lunch quiet time can be pending")
	scene.call("replay")
	_check(not bool(pending_squeak.get("played")) and is_zero_approx(float(pending_squeak.get("quiet_time"))),
		"Replay cancels the pending door cue")
	scene.queue_free()
	for _frame in 3:
		await process_frame
	print("ACT_I_HOME ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)


func _walk(scene: Node, runner: CharacterBody3D, route: Array, stop_at_lunch := false) -> bool:
	var controls: Node = scene.get("adaptive_actor").get("player")
	var next := 1
	var ticks := 0
	var last_progress := runner.global_position
	var mark_tick := 0
	while next < route.size() and ticks < 12000:
		if stop_at_lunch and _phase(scene) == &"lunch":
			controls.call("set_touch_move", Vector2.ZERO)
			return true
		var pos := runner.global_position
		var target: Vector3 = route[next]
		var delta := Vector2(target.x - pos.x, target.z - pos.z)
		if delta.length() < 0.20:
			if absf(pos.y - target.y) > 0.65:
				print("HOME_WALK wrong floor at ", pos, " target=", target)
				return false
			next += 1
			continue
		controls.call("set_touch_move", delta.normalized() * minf(1.0, 0.9 / 4.8))
		await physics_frame
		scene.call("advance", 1.0 / 60.0)
		ticks += 1
		if ticks - mark_tick >= 180:
			if runner.global_position.distance_to(last_progress) < 0.03:
				print("HOME_WALK stalled at ", runner.global_position, " target=", target)
				break
			last_progress = runner.global_position
			mark_tick = ticks
	controls.call("set_touch_move", Vector2.ZERO)
	print("HOME_WALK next=", next, " position=", runner.global_position, " ticks=", ticks)
	return next == route.size()
