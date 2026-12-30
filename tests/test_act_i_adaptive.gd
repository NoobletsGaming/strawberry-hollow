extends "res://tests/sandboxed_test.gd"
## Exercise the reversible Adaptive opening using the actual player and camera.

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
		var delta := minf(remaining, 0.05)
		scene.call("advance", delta)
		remaining -= delta

func _run() -> void:
	var scene: Node = (load("res://levels/act_i/opening.tscn") as PackedScene).instantiate()
	scene.set("automatic", false)
	root.add_child(scene)
	current_scene = scene
	var actor: Node = scene.get("adaptive_actor")
	if actor == null:
		_check(false, "Adaptive actor was created")
		quit(1)
		return
	var player: ChibiPlayer = actor.get("player")
	var body: ShCharacter3D = scene.get("runner")
	_check(body == player.chibi and actor.get("rig") != null, "Adaptive body and skeleton are present")
	_check(body.process_mode == Node.PROCESS_MODE_DISABLED, "Ride holds player control")
	_step(scene, 57.2)
	_check(scene.get("phase") == &"wait", "Arrival hands off to exploration")
	_check(body.process_mode != Node.PROCESS_MODE_DISABLED and root.get_camera_3d() == player.camera, "Playable camera and body take control")
	var hud: TouchControlsHUD = actor.get("hud")
	_check(hud.visible and not hud.is_gameplay_input_suppressed(), "Shared HUD is enabled during exploration")
	hud.set_menu_open(true)
	_check(paused and hud.menu_open, "Journal pauses the opening")
	hud.set_menu_open(false)
	_check(not paused and not hud.menu_open, "Journal resumes exploration")
	_check(body.is_visible_in_tree(), "Adaptive character is visible during exploration")
	if OS.get_cmdline_user_args().has("--mobile-menu"):
		_check(hud.touch_visible, "Shared touch controls are available in landscape mode")
	var before := body.global_position
	hud.chibi_input.set_touch_move(Vector2(1, 0))
	for _frame in 30:
		await physics_frame
	hud.chibi_input.set_touch_move(Vector2.ZERO)
	_check(body.global_position.distance_to(before) > 0.1, "Adaptive movement responds to touch")
	for _i in 3:
		scene.call("request_enter")
		_step(scene, 1.5)
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	scene.call("request_photo_join")
	_step(scene, 20)
	_check(scene.get("phase") == &"inside" and root.get_camera_3d() == player.camera, "Doorway restores the adaptive camera")
	scene.call("set_player_position", Vector3(1.65, 3.1, -1.68))
	scene.call("request_home_box")
	_check(scene.get("phase") == &"box" and body.process_mode == Node.PROCESS_MODE_DISABLED, "Box takes control for the performance")
	_step(scene, 6)
	var home: Node = scene.get("home")
	_check(bool(home.get("revealed")) and bool(home.get("return_called")), "Discovery completes once")
	_check(body.process_mode != Node.PROCESS_MODE_DISABLED, "Discovery restores control")
	scene.call("set_player_position", Vector3(3.56, 0.12, -4.23))
	scene.call("request_interaction", &"lunch")
	_step(scene, 0.2)
	_check(scene.get("phase") == &"lunch", "Return starts lunch")
	_step(scene, 33)
	_check(scene.get("phase") == &"home_complete" and root.get_camera_3d() == player.camera, "Lunch restores player and camera")
	hud.set_menu_open(true)
	scene.call("replay")
	_check(not paused and not hud.menu_open and not hud.visible, "Replay closes the journal and suppresses the HUD")
	_check(scene.get("phase") == &"ride" and not bool(home.get("revealed")), "Replay resets the story")
	scene.free()
	await process_frame
	quit(1 if failures else 0)
