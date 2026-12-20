extends SceneTree
## Capture the Act I survey from repeatable child-height lenses.
##
## Godot 4.8, from the project root, with a rendering window
## godot --headless --path . --script res://tools/launch.gd -- -- --script res://tools/capture_act_i_route.gd -- --output=/absolute/dir
## Coordinates below use the Volume III survey frame, east, north, height.
## FOV values are horizontal, in degrees.

const LEVEL := "res://levels/act_i/act_i.tscn"
const SIZES := {"desktop": Vector2i(1600, 900), "phone": Vector2i(844, 390)}
# Each entry is a lens centre, a point to look towards, and horizontal FOV.
const SHOTS := {
	"01_road_right_window": [Vector3(-85, 50, 1.05), Vector3(-77, -21, 0), 65.0],
	"02_gate_approach": [Vector3(-60, 9, 1.05), Vector3(-60, -3, 1.3), 65.0],
	"03_arrival": [Vector3(0, -7, 1.1), Vector3(0, 0, 3.0), 80.0],
	"04_house": [Vector3(-3, -12, 1.1), Vector3(3, 0, 2.6), 75.0],
	"05_ball": [Vector3(38, -6, 1.05), Vector3(42, -0.5, 0.2), 68.0],
	"06_invitation": [Vector3(63, -7, 1.1), Vector3(68, 0, 2.5), 70.0],
	"07_reverse_home": [Vector3(65, -5, 1.1), Vector3(5, 2, 4.25), 70.0],
	"08_trail_entrance": [Vector3(84, -5, 1.15), Vector3(101, -5, 1.2), 65.0],
	"09_log_approach": [Vector3(109, -1, 1.15), Vector3(115, 2, 0.65), 65.0],
	"10_bank_approach": [Vector3(207, 78.4, 1.15), Vector3(215.8, 79, -1.42), 70.0],
	"12_invitation_canopy_trial": [Vector3(60, -7, 1.1), Vector3(68, -1.5, 2.6), 96.0],
	"13_log_volume_iii": [Vector3(113, 0, 1.15), Vector3(115, 2, 0.55), 65.0],
	"14_bank_contact": [Vector3(214.2, 78.2, 0.15), Vector3(215.8, 79, -1.42), 80.0],
}
# Woodland marks use survey east and north. Eye height follows the loaded
# terrain so the same marks remain usable after a sculpt. Pitch is upward.
const WOODLAND_SHOTS := {
	"15_bend_south": [Vector2(122, 15), Vector2(145, 23), 4.0, 70.0],
	"16_bend_north": [Vector2(161, 49), Vector2(184, 66), 4.0, 70.0],
	"17_south_edge": [Vector2(132, 22), Vector2(135, -20), 2.0, 75.0],
	"18_landing_east": [Vector2(217, 79), Vector2(250, 79), 3.0, 75.0],
	"19_woodland_reverse": [Vector2(198, 77), Vector2(176, 53), 4.0, 70.0],
}


func _initialize() -> void:
	call_deferred("_run")


func _survey(p: Vector3) -> Vector3:
	return Vector3(p.x, p.z, -p.y)


func _run() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide --output=/absolute/dir and use a rendering window.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		printerr("Cannot create output directory: ", output)
		quit(1)
		return
	if change_scene_to_file(LEVEL) != OK:
		printerr("Cannot load Act I.")
		quit(1)
		return
	await scene_changed
	var camera := Camera3D.new()
	camera.name = "RouteCaptureCamera"
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	current_scene.add_child(camera)
	camera.make_current()
	# Capture the authored window lens separately from the survey marks.
	for size_name: String in SIZES:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = SIZES[size_name]
		for _frame in 12:
			await process_frame
		for shot: String in SHOTS:
			var mark: Array = SHOTS[shot]
			camera.look_at_from_position(_survey(mark[0]), _survey(mark[1]), Vector3.UP)
			camera.fov = mark[2]
			# Preserve the vertical field of the 80-degree, 3:2 family photo.
			if shot in ["03_arrival", "04_house"]:
				var aspect: float = float(SIZES[size_name].x) / SIZES[size_name].y
				camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(40.0)) * aspect / 1.5))
			if not await _save(output, size_name, shot):
				quit(2)
				return
		var terrain_data: Object = current_scene.get_node("Terrain").get("data")
		for shot: String in WOODLAND_SHOTS:
			var mark: Array = WOODLAND_SHOTS[shot]
			var eye: Vector2 = mark[0]
			var aim: Vector2 = mark[1]
			var ground: float = terrain_data.call("get_height", Vector3(eye.x, 0, -eye.y))
			if not is_finite(ground):
				printerr("Missing terrain at woodland mark ", eye)
				quit(2)
				return
			var origin := Vector3(eye.x, ground + 1.05, -eye.y)
			var direction := Vector3(aim.x - eye.x, 0, eye.y - aim.y).normalized()
			direction.y = tan(deg_to_rad(float(mark[2])))
			camera.look_at_from_position(origin, origin + direction, Vector3.UP)
			camera.fov = mark[3]
			if not await _save(output, size_name, shot):
				quit(2)
				return
		var window := current_scene.get_node("WindowReview") as Camera3D
		camera.global_transform = window.global_transform
		camera.fov = window.fov
		if not await _save(output, size_name, "11_bedroom_window"):
			quit(2)
			return
	print("Route capture: ", RenderingServer.get_current_rendering_method(),
		" / ", RenderingServer.get_video_adapter_name())
	quit()


func _save(output: String, size_name: String, shot: String) -> bool:
	for _frame in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.get_size() != SIZES[size_name]:
		printerr("Unexpected image size ", image.get_size(), " for ", size_name)
		return false
	var path := output.path_join("%s_%s.png" % [shot, size_name])
	if image.save_png(path) != OK:
		printerr("Cannot save ", path)
		return false
	print("CAPTURE ", path)
	return true
