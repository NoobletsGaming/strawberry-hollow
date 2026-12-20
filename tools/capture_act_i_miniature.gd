extends SceneTree
## Matched disposable framing studies. Run through tools/launch.gd.

const SIZES := {"desktop": Vector2i(1440,900), "phone": Vector2i(844,390)}
# East, north, height in centimetres relative to the landing.
const SHOTS := {
	"01_root_contact": [Vector3(35,-130,75),Vector3(-79,-8,36),true],
	"02_landing_reverse": [Vector3(-3,-1,3.75),Vector3(-120,0,58),false],
	"03_leaf_approach": [Vector3(55,20,3.75),Vector3(110,43,7),false],
	"04_bank_through_grass": [Vector3(115,45,3.75),Vector3(-120,0,58),false],
	"05_canopy_entry": [Vector3(185,45,3.75),Vector3(220,55,5),false],
	"06_meeting": [Vector3(226,32,6.5),Vector3(226,55,4.0),false],
	"07_seated_detail": [Vector3(226,41,4.8),Vector3(226,55,4.0),false],
	"08_reverse": [Vector3(210,39,3.75),Vector3(-120,0,58),false],
}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide absolute output and a rendering window.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	if change_scene_to_file("res://levels/act_i/act_i.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var study := current_scene.get_node("MiniatureStudy") as Node3D
	var camera := Camera3D.new()
	camera.near = 0.001
	camera.far = 700
	camera.fov = 62
	current_scene.add_child(camera)
	camera.make_current()
	for size_name: String in SIZES:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
		root.size = SIZES[size_name]
		for shot: String in SHOTS:
			var spec: Array = SHOTS[shot]
			study.get_node("HumanContact").visible = spec[2]
			study.get_node("LandingChibi").visible = not spec[2]
			var origin: Vector3 = spec[0]
			var target: Vector3 = spec[1]
			camera.look_at_from_position(study.to_global(Vector3(origin.x,origin.z,-origin.y)*0.01),
				study.to_global(Vector3(target.x,target.z,-target.y)*0.01), Vector3.UP)
			for _i in 10:
				await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			if img.get_size() != SIZES[size_name]:
				printerr("Unexpected viewport ",img.get_size())
				quit(2)
				return
			var path := output.path_join(shot+"_"+size_name+".png")
			if img.save_png(path) != OK:
				quit(2)
				return
			print("CAPTURE ",path)
	print("Renderer ",RenderingServer.get_current_rendering_method()," / ",RenderingServer.get_video_adapter_name())
	quit()
