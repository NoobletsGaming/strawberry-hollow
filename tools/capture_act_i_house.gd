extends SceneTree
## Render repeatable house views through the disposable launcher.
## Pass --output=/absolute/path. Desktop and phone are landscape simulations.

const LEVEL := "res://levels/act_i/act_i.tscn"
const SIZES := {"desktop": Vector2i(1600, 900), "phone": Vector2i(844, 390)}
# Eye, aim and horizontal field at the reference aspect.
const SHOTS := {
	"01_photo": [Vector3(0, 0.65, 8.5), Vector3(0, 0.65 + 8.5 * tan(deg_to_rad(15)), 0), 80.0, 1.5],
	"07_original_photo": [Vector3(0, 1.1, 7), Vector3(0, 1.1 + 7 * tan(deg_to_rad(15)), 0), 80.0, 1.5],
	"02_porch": [Vector3(3, 1.05, 1.1), Vector3(2, 1.05, -2), 70.0, 1.5],
	"03_stair": [Vector3(-3.7, 1.05, -7.15), Vector3(0.55, 4.05, -7.15), 70.0, 1.5],
	"04_landing": [Vector3(0.85, 4.05, -7.15), Vector3(-3.7, 0.8, -7.15), 70.0, 1.5],
	"05_room": [Vector3(1.35, 4.05, -0.65), Vector3(3.1, 3.5, -2.75), 80.0, 1.5],
	"06_window": [Vector3(4.2, 4.25, -2), Vector3(4.2 + cos(deg_to_rad(3)), 4.25, -2 + sin(deg_to_rad(3))), 56.0, 1.5],
	"08_oblique": [Vector3(12, 2, 9), Vector3(0, 3, -3), 75.0, 1.5],
	"09_approach": [Vector3(3, 1.05, 5), Vector3(3, 1.05, -1), 70.0, 1.5],
	"10_landing_entry": [Vector3(1.4, 4.05, -6.9), Vector3(1.5, 4.05, -3.55), 70.0, 1.5],
	"11_lounge": [Vector3(0, 1.05, -0.65), Vector3(-0.5, 0.7, -5), 85.0, 1.5],
	"12_bed": [Vector3(4.35, 4.05, -0.45), Vector3(3.1, 3.5, -2.75), 80.0, 1.5]
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide an absolute output path and a rendering window")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	if change_scene_to_file(LEVEL) != OK:
		quit(1)
		return
	await scene_changed
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	current_scene.add_child(cam)
	cam.make_current()
	var family := _make_family()
	current_scene.add_child(family)
	var house := current_scene.get_node("Survey/House") as Node3D
	var casement := house.get_node_or_null("EastCasement") as Node3D
	var curtain := house.get_node_or_null("EastCurtain") as Node3D
	# The first checkpoint reviews the shell before the casement treatment.
	for checkpoint in [1, 2]:
		if casement != null:
			casement.visible = checkpoint == 2
		if curtain != null:
			curtain.visible = checkpoint == 2
		for size_name: String in SIZES:
			root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
			root.size = SIZES[size_name]
			for i in 12:
				await process_frame
			for shot: String in SHOTS:
				if checkpoint == 2 and shot not in ["05_room", "06_window", "08_oblique", "12_bed"]:
					continue
				family.visible = shot in ["01_photo", "07_original_photo"]
				family.position = Vector3(0, 0, 2) if shot == "07_original_photo" else Vector3(0, -0.45, 3.5)
				var mark: Array = SHOTS[shot]
				cam.look_at_from_position(mark[0], mark[1], Vector3.UP)
				# Preserve the reference frame vertically on wider displays.
				cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(float(mark[2]) * 0.5)) / float(mark[3])))
				for i in 6:
					await process_frame
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				if image.get_size() != SIZES[size_name]:
					printerr("Unexpected viewport ", image.get_size())
					quit(2)
					return
				var path := output.path_join("cp%d_%s_%s.png" % [checkpoint, shot, size_name])
				if image.save_png(path) != OK:
					printerr("Cannot save ", path)
					quit(2)
					return
				print("CAPTURE ", path)
	print("HOUSE_CAPTURE renderer=", RenderingServer.get_current_rendering_method(),
		" adapter=", RenderingServer.get_video_adapter_name(), " engine=", Engine.get_version_info().string)
	quit()


# Simple scale proxies used only in the photo comparison.
func _make_family() -> Node3D:
	var group := Node3D.new()
	for i in 3:
		var x := float(i - 1)
		var height := 1.05 if i == 1 else 1.65
		var color: Color = [Color("668796"), Color("e9b653"), Color("a07771")][i]
		var body := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.18 if i == 1 else 0.22
		capsule.height = height * 0.76
		body.mesh = capsule
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		body.material_override = mat
		body.position = Vector3(x, height * 0.38, 0)
		group.add_child(body)
		var head := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = height * 0.13
		sphere.height = height * 0.26
		head.mesh = sphere
		var skin := StandardMaterial3D.new()
		skin.albedo_color = Color("d8a887")
		head.material_override = skin
		head.position = Vector3(x, height * 0.87, 0)
		group.add_child(head)
	return group
