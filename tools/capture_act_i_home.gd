extends SceneTree
## Capture the playable 3C sequence with matched desktop and landscape phone views.
## Run through tools/launch.gd with -- --script res://tools/capture_act_i_home.gd
## -- --output=/absolute/path. A rendering window is required.

const OPENING := "res://levels/act_i/opening.tscn"
const SIZES := {"desktop": Vector2i(1600, 900), "phone": Vector2i(844, 390)}
var output := ""


func _initialize() -> void:
	call_deferred("_run")


func _step(scene: Node, seconds: float) -> void:
	var remaining := seconds
	while remaining > 0.00001:
		var step := minf(remaining, 0.05)
		scene.call("advance", step)
		remaining -= step


func _save(size_name: String, shot: String) -> bool:
	for _frame in 6:
		await process_frame
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	if image == null or image.get_size() != SIZES[size_name]:
		printerr("Unexpected capture size ", image.get_size() if image != null else Vector2i.ZERO)
		return false
	var path := output.path_join("%s_%s.png" % [shot, size_name])
	if image.save_png(path) != OK:
		printerr("Cannot save ", path)
		return false
	print("CAPTURE ", path)
	return true


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide --output=/absolute/path and run with a rendering window.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	for size_name: String in SIZES:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = SIZES[size_name]
		for _frame in 12:
			await process_frame
		var scene: Node3D = (load(OPENING) as PackedScene).instantiate()
		scene.set("automatic", false)
		root.add_child(scene)
		current_scene = scene
		_step(scene, 57.2)
		scene.call("request_enter")
		_step(scene, 1.5)
		scene.call("request_enter")
		_step(scene, 1.5)
		scene.call("request_enter")
		_step(scene, 20)
		if StringName(scene.get("phase")) != &"inside":
			printerr("Could not enter house")
			quit(2)
			return
		# Fixed child-height views preserve the same vertical lens across sizes.
		scene.set_process(false)
		var cam := Camera3D.new()
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		scene.add_child(cam)
		cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(40.0)) / 1.5))
		scene.call("set_player_position", Vector3(1.65, 3.1, -1.6))
		cam.look_at_from_position(Vector3(1.35, 4.05, -0.65), Vector3(3.1, 3.5, -2.75), Vector3.UP)
		cam.make_current()
		if not await _save(size_name, "01_bedroom"):
			quit(2)
			return
		scene.call("set_player_position", Vector3(4.2, 3.1, -2))
		_step(scene, 0.3)
		cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(28.0)) / 1.5))
		cam.look_at_from_position(Vector3(4.2, 4.25, -2),
			Vector3(4.2 + cos(deg_to_rad(3)), 4.25, -2 + sin(deg_to_rad(3))), Vector3.UP)
		cam.make_current()
		if not await _save(size_name, "02_window"):
			quit(2)
			return
		cam.queue_free()
		scene.set_process(true)
		await process_frame
		# Use the actual follow camera for the optional window observation.
		scene.call("set_player_position", Vector3(4.2, 3.1, -2))
		var runner: Node = scene.get("runner")
		var camera_ctrl: Node = runner.get("camera_ctrl")
		camera_ctrl.set("yaw", -PI / 2.0)
		camera_ctrl.set("pitch", 0.0)
		camera_ctrl.call("reset_after_teleport", true)
		for _frame in 24:
			await process_frame
		_step(scene, 0.3)
		if not await _save(size_name, "02b_window_player"):
			quit(2)
			return
		scene.call("set_player_position", Vector3(1.65, 3.0, -1.68))
		scene.call("request_home_box")
		if StringName(scene.get("phase")) != &"box":
			printerr("Could not open box phase=", scene.get("phase"),
				" position=", (scene.get("runner") as Node3D).global_position)
			quit(2)
			return
		_step(scene, 1.5)
		if not await _save(size_name, "03_box_opening"):
			quit(2)
			return
		_step(scene, 1.7)
		if not await _save(size_name, "04_box_reveal"):
			quit(2)
			return
		_step(scene, 2.15)
		if StringName(scene.get("phase")) != &"inside":
			printerr("Box did not finish")
			quit(2)
			return
		scene.call("set_player_position", Vector3(3, 0.1, -1))
		_step(scene, 0.2)
		if StringName(scene.get("phase")) != &"lunch":
			printerr("Could not start lunch")
			quit(2)
			return
		var marks := [[2.0, "05_lunch_arrival"], [6.7, "06_first_attempt"],
			[4.0, "07_second_attempt"], [4.0, "08_third_attempt"],
			[6.5, "09_trifold"], [6.3, "10_note"], [1.2, "11_goodbye"]]
		for mark: Array in marks:
			_step(scene, float(mark[0]))
			if not await _save(size_name, str(mark[1])):
				quit(2)
				return
		_step(scene, 3.0)
		if not await _save(size_name, "12_handoff"):
			quit(2)
			return
		scene.queue_free()
		await process_frame
	print("ACT_I_HOME_CAPTURE engine=", Engine.get_version_info().string, " renderer=",
		RenderingServer.get_current_rendering_method(), " adapter=", RenderingServer.get_video_adapter_name())
	quit()
