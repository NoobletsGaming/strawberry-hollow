extends SceneTree
## Run through tools/launch.gd with a rendering window.
## -- --script res://tools/capture_act_i_opening.gd -- --output=/absolute/dir
const OPENING := "res://levels/act_i/opening.tscn"
const SIZES := {"desktop": Vector2i(1600, 900), "phone": Vector2i(844, 390)}
var output := ""


func _initialize() -> void:
	call_deferred("_run")


func _step(scene: Node, seconds: float) -> void:
	var remaining := seconds
	while remaining > 0.00001:
		var delta := minf(remaining, 0.05)
		scene.call("advance", delta)
		remaining -= delta


func _new_opening() -> Node:
	var scene: Node = (load(OPENING) as PackedScene).instantiate()
	scene.set("automatic", false)
	root.add_child(scene)
	current_scene = scene
	return scene


func _save(size_name: String, shot: String) -> bool:
	for _frame in 3:
		await process_frame
	# Also draw when the window is occluded or the app is in the background.
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	if image.get_size() != SIZES[size_name]:
		printerr("Unexpected capture size ", image.get_size())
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
		printerr("Provide --output=/absolute/dir and a rendering window.")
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
		var scene := _new_opening()
		_step(scene, 0.1)
		if not await _save(size_name, "01_ride_seat"):
			quit(2)
			return
		_step(scene, 8.9)
		if not await _save(size_name, "01b_ride_title"):
			quit(2)
			return
		_step(scene, 6.0)
		if not await _save(size_name, "02_ride_leaf"):
			quit(2)
			return
		scene.call("look_by", Vector2(0.0, -0.50))
		if not await _save(size_name, "04_ride_socked_feet"):
			quit(2)
			return
		scene.call("look_by", Vector2(-0.46, 0.73))
		if not await _save(size_name, "05_ride_front"):
			quit(2)
			return
		scene.call("look_by", Vector2(0.46, -0.23))
		_step(scene, 11.0)
		scene.call("look_by", Vector2(0.58, 0.28))
		if not await _save(size_name, "03_ride_lake_right"):
			quit(2)
			return
		scene.call("look_by", Vector2(-0.58, -0.28))
		_step(scene, 16.0)
		# At 42s the truck is ahead on the eastbound street. The car turns
		# into the bay shortly afterwards, putting it behind the window.
		scene.call("look_by", Vector2(-1.17, 0.20))
		if not await _save(size_name, "06_ride_truck"):
			quit(2)
			return
		_step(scene, 15.1)
		if not await _save(size_name, "07_arrival"):
			quit(2)
			return
		scene.call("set_player_position", (scene.get_script().get_script_constant_map()["CALL_CENTER"] as Vector3) + Vector3(6, 0.2, 0))
		_step(scene, 0.2)
		if not await _save(size_name, "08_boundary_call"):
			quit(2)
			return
		scene.call("set_player_position", (scene.get_script().get_script_constant_map()["CALL_CENTER"] as Vector3) + Vector3.UP * 0.2)
		_step(scene, 0.2)
		scene.call("request_enter")
		_step(scene, 0.65)
		if not await _save(size_name, "09_first_request"):
			quit(2)
			return
		_step(scene, 0.85)
		scene.call("request_enter")
		_step(scene, 0.65)
		if not await _save(size_name, "10_second_request"):
			quit(2)
			return
		_step(scene, 0.85)
		scene.call("request_enter")
		_step(scene, 3.1)
		if not await _save(size_name, "11_family_photo"):
			quit(2)
			return
		_step(scene, 3.9)
		if not await _save(size_name, "12_handshake"):
			quit(2)
			return
		_step(scene, 4.5)
		if not await _save(size_name, "13_departure"):
			quit(2)
			return
		_step(scene, 3.1)
		if not await _save(size_name, "14_dash"):
			quit(2)
			return
		_step(scene, 8.0)
		if not await _save(size_name, "15_inside"):
			quit(2)
			return
		scene.queue_free()
		await process_frame
	print("Opening captures: ", RenderingServer.get_current_rendering_method(), " / ",
		RenderingServer.get_video_adapter_name())
	quit()
