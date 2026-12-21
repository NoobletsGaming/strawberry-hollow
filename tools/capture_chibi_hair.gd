extends "res://tools/capture_chibi_lighting.gd"
## Matched bedroom hair orbit. Run with the disposable launcher and a window.


func _run() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide --output=/absolute/path and a rendering window.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output.path_join("orbit")) != OK:
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = SIZE
	if change_scene_to_file(LEVEL) != OK:
		quit(1)
		return
	await scene_changed
	var scene := current_scene
	scene.set_process(false)
	scene.set_physics_process(false)
	for layer in scene.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var actor: Node3D = scene.get("runner")
	var adapter: Node = scene.get("adaptive_actor")
	adapter.call("set_scripted", true)
	actor.visible = true
	actor.rotation = Vector3(0, PI, 0)
	actor.global_position = ROOM
	adapter.call("stage_walk", 0.0, 0.0)
	var gear: Node = scene.get("gear")
	gear.call("pick", &"trainers")
	gear.call("pick", &"scarf")
	gear.call("advance", 2.0, ROOM)
	var face := actor.get_node("HeroFace")
	face.set("transition_seconds", 0.0)
	face.set("automatic_blink", false)
	face.set_process(false)
	face.call("set_expression", "neutral")
	face.call("clear_control")
	face.call("advance_face", 0.0)
	await physics_frame
	await physics_frame
	var skeleton := adapter.get("rig") as Skeleton3D
	var correction := -INF
	for sole in _sole_points(actor, skeleton):
		if not sole.is_finite():
			continue
		var hit := _floor_hit(scene, sole)
		if not hit.is_empty():
			correction = maxf(correction, (hit.position as Vector3).y - sole.y + 0.002)
	if not is_finite(correction):
		printerr("Could not measure the bedroom floor")
		quit(2)
		return
	actor.global_position.y += correction
	var mark := actor.global_position
	var lighting := LIGHTING.new()
	scene.add_child(lighting)
	lighting.bind_actor(actor)
	_contact_shadows(scene, actor, skeleton)
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.03
	camera.fov = 55.5
	scene.add_child(camera)
	camera.make_current()
	# Counter the idle stance's downward head pitch for a level gaze.
	var head := skeleton.find_bone("head")
	if head >= 0:
		var rest := skeleton.get_bone_global_rest(head).basis.get_rotation_quaternion()
		var pitch_axis := (rest.inverse() * Vector3.RIGHT).normalized()
		var rotation := skeleton.get_bone_pose_rotation(head)
		skeleton.set_bone_pose_rotation(head, rotation * Quaternion(pitch_axis, -0.10))
	var centre := mark + Vector3(0, 0.96, 0)
	var named := {0: "front", 8: "quarter", 15: "side", 30: "rear"}
	for frame in 60:
		var angle := TAU * float(frame) / 60.0
		var offset := Vector3(-sin(angle) * 0.85, 0.12, cos(angle) * 0.85)
		camera.look_at_from_position(centre + offset, centre, Vector3.UP)
		if frame == 0:
			for _warm in 12:
				await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image.get_size() != SIZE:
			printerr("Unexpected size ", image.get_size())
			quit(2)
			return
		if image.save_png(output.path_join("orbit/frame_%04d.png" % frame)) != OK:
			quit(2)
			return
		if named.has(frame) and image.save_png(output.path_join(named[frame] + ".png")) != OK:
			quit(2)
			return
	print("CHIBI_HAIR frames=60 size=", SIZE,
		" engine=", Engine.get_version_info().string,
		" renderer=", RenderingServer.get_current_rendering_method(),
		" adapter=", RenderingServer.get_video_adapter_name())
	quit()
