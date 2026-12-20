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
	var expect_adaptive := OS.get_cmdline_user_args().has("--adaptive-destinations")
	_check(bool(scene.get("use_adaptive")) == expect_adaptive, "Requested actor route is selected")
	root.add_child(scene)
	current_scene = scene
	_step(scene, 57.2)
	_check(_phase(scene) == &"wait", "Arrival permits exploration")
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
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
	if bool(scene.get("use_adaptive")):
		var player: ChibiPlayer = scene.get("adaptive_actor").get("player")
		player.orient_camera_to(Transform3D.IDENTITY)
	else:
		runner.get("camera_ctrl").set("yaw", 0.0)
		runner.get("chibi_input").call("set_touch_mode", true)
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
		# Continue down the stairs to the dining trigger.
		reverse.append(Vector3(2.55, 0, -4.95))
		var returned := await _walk(scene, runner, reverse, true)
		_check(returned and _phase(scene) == &"lunch", "Returning downstairs starts lunch")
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
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 8
	scene.call("replay")
	_check(_phase(scene) == &"ride", "Replay returns to the ride")
	_step(scene, 57.2)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	_step(scene, 20.0)
	_check(_phase(scene) == &"inside" and not bool(home.get("revealed"))
		and not bool(home.get("window_seen")) and int(home.get("box_open_count")) == 0,
		"Replay resets discovery and optional observation")
	scene.call("set_player_position", WINDOW + Vector3.UP * 0.1)
	if bool(scene.get("use_adaptive")):
		var player: ChibiPlayer = scene.get("adaptive_actor").get("player")
		player.orient_camera_to(Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3.ZERO))
		player.look_by(Vector2(0, -40))
	else:
		var camera_ctrl: Node = runner.get("camera_ctrl")
		camera_ctrl.set("yaw", -PI / 2.0)
		camera_ctrl.set("pitch", 0.0)
		camera_ctrl.call("reset_after_teleport", true)
	for _frame in 24:
		await process_frame
	_step(scene, 0.3)
	_check(bool(home.get("window_seen")), "Window observation works on the replay detour")
	scene.call("set_player_position", Vector3(1.65, 3.1, -1.68))
	scene.call("request_home_box")
	_step(scene, 6.0)
	_check(bool(home.get("revealed")) and int(home.get("box_open_count")) == 1,
		"Window detour can also open the box once")
	scene.call("set_player_position", Vector3(3, 0.1, -1))
	_step(scene, 0.2)
	_check(_phase(scene) == &"lunch", "Detour reaches lunch")
	_step(scene, 35.0)
	_check(_phase(scene) == &"home_complete", "Replay completes and restores control")
	scene.queue_free()
	for _frame in 3:
		await process_frame
	print("ACT_I_HOME ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)


func _walk(scene: Node, runner: CharacterBody3D, route: Array, stop_at_lunch := false) -> bool:
	var adaptive := bool(scene.get("use_adaptive"))
	var controls: Node
	if adaptive:
		controls = scene.get("adaptive_actor").get("hud").chibi_input
	else:
		controls = runner.get("chibi_input")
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
		var speed := 4.8
		if not adaptive:
			var config: Resource = runner.get("config")
			speed = lerpf(float(config.get("base_run_speed")), float(config.get("max_flow_speed")),
				float(runner.get("flow_level")))
		controls.call("set_touch_move", delta.normalized() * minf(1.0, 0.9 / speed))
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
