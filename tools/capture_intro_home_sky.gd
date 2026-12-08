extends SceneTree

## Fixed-camera captures of the bedroom and garden at chosen hours, with a
## mushroom lamp on the desk, for reviewing the shared sky and night lamp.
## Needs a rendering window (not --headless). Run with a temporary HOME so the
## room's save is not touched:
##
## HOME=/tmp/chibi-capture godot --path . --script res://tools/capture_intro_home_sky.gd -- --output=/abs/dir [--hours=12,18.5,0]

const INTRO_SCENE := "res://levels/intro_home/intro_home.tscn"
const LAMP_SCENE := "res://features/building/items/mushroom_lamp/mushroom_lamp.tscn"
## Desk centre from intro_home.gd DESK_AT, on its 0.7 m top.
const LAMP_AT := Vector3(1.15, 0.7, -4.1)
const VIEWS := {
	"room": [Vector3(2.55, 1.85, -0.45), Vector3(-0.6, 0.85, -3.7)],
	"garden": [Vector3(2.6, 1.3, 5.4), Vector3(-0.8, 2.2, -2.0)],
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var output := ""
	var hours: Array[float] = [12.0, 18.5, 0.0]
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
		elif argument.begins_with("--hours="):
			hours.clear()
			for part in argument.trim_prefix("--hours=").split(","):
				hours.append(float(part))
	if output.is_empty() or DisplayServer.get_name() == "headless":
		printerr("Give --output=<absolute dir> and run with a window (not --headless).")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 720)
	change_scene_to_file(INTRO_SCENE)
	for _frame in 20:
		await process_frame
	var home := current_scene
	var sky := home.get_node(^"WorldSky") as WorldSky
	var lamp := (load(LAMP_SCENE) as PackedScene).instantiate() as Node3D
	lamp.position = LAMP_AT
	home.add_child(lamp)
	var lights: Array[SkyLinkedLight] = []
	for node in home.find_children("*", "Light3D", true, false):
		if node is SkyLinkedLight:
			node.ease_seconds = 0.0
			lights.append(node)
	var camera := Camera3D.new()
	camera.fov = 68.0
	home.add_child(camera)
	camera.make_current()
	for hour in hours:
		sky.begin_preview(hour, 0.5)
		for _frame in 4:
			await process_frame
		for view: String in VIEWS:
			var place: Array = VIEWS[view]
			camera.look_at_from_position(place[0], place[1], Vector3.UP)
			for _frame in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			var path := output.path_join("intro_home_%s_%s.png" % [view, _label(hour)])
			root.get_texture().get_image().save_png(path)
			print("CAPTURE ", path, " lamp=", "%.2f" % lights[-1].level() if not lights.is_empty() else "-")
	print("Renderer: ", RenderingServer.get_current_rendering_method(), " on ", RenderingServer.get_video_adapter_name(), " at ", root.size)
	quit(0)


func _label(hour: float) -> String:
	return "%02d%02d" % [int(hour), int(round(fposmod(hour, 1.0) * 60.0))]
