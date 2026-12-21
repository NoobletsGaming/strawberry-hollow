extends "res://tools/capture_chibi_lighting.gd"
## Matched E/F expression captures. Run through tools/launch.gd with a window.

const TUFT := preload("res://features/character/chibi_tuft.gd")
const STUDY := preload("res://tools/chibi_expression_study.gd")


class TuftReview extends SkeletonModifier3D:
	var controller
	var max_delta := 0.0

	func _process_modification() -> void:
		var skeleton := get_skeleton()
		if skeleton == null or controller == null:
			return
		var bone := skeleton.find_bone("ahoge_01")
		if bone < 0:
			return
		var before := skeleton.get_bone_pose_rotation(bone)
		controller.apply_pose(skeleton, 0.0, 0.0)
		var after := skeleton.get_bone_pose_rotation(bone)
		max_delta = maxf(max_delta, before.angle_to(after))


func _run() -> void:
	var output := ""
	var use_e := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--face-e":
			use_e = true
		elif arg == "--face-f":
			use_e = false
		elif arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide --output=/absolute/path and a rendering window.")
		quit(1)
		return
	for folder in ["gameplay", "detail", "stills"]:
		if DirAccess.make_dir_recursive_absolute(output.path_join(folder)) != OK:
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
		printerr("Could not measure the floor")
		quit(2)
		return
	actor.global_position.y += correction
	var mark := actor.global_position
	var tuft := TUFT.new()
	tuft.bind_skeleton(skeleton)
	if tuft.get_chain_size() != 7:
		printerr("Expected seven tuft bones")
		quit(2)
		return
	var tuft_review := TuftReview.new()
	tuft_review.controller = tuft
	skeleton.add_child(tuft_review)
	var target := Node3D.new()
	scene.add_child(target)
	target.global_position = mark + Vector3(0.6, 1.16, 1.3)
	var lighting := LIGHTING.new()
	scene.add_child(lighting)
	lighting.bind_actor(actor)
	_contact_shadows(scene, actor, skeleton)
	var head := skeleton.find_bone("head")
	if head < 0:
		quit(2)
		return
	var head_base := skeleton.get_bone_pose_rotation(head)
	var head_position := skeleton.get_bone_pose_position(head)
	var parent := skeleton.get_bone_parent(head)
	var forward_local := Vector3.BACK
	if parent >= 0:
		forward_local = skeleton.get_bone_global_rest(parent).basis.inverse() * Vector3.BACK
	var rest := skeleton.get_bone_global_rest(head).basis.get_rotation_quaternion()
	var yaw_axis := (rest.inverse() * Vector3.UP).normalized()
	var tilt_axis := (rest.inverse() * Vector3.FORWARD).normalized()
	var pitch_axis := (rest.inverse() * Vector3.RIGHT).normalized()
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	scene.add_child(camera)
	camera.make_current()
	var log_file := FileAccess.open(output.path_join("timeline.csv"), FileAccess.WRITE)
	var tuft_log := FileAccess.open(output.path_join("tuft.csv"), FileAccess.WRITE)
	if log_file == null or tuft_log == null:
		quit(2)
		return
	tuft_log.store_line("frame,mood,collision_weight,root_roll,tip_roll")
	log_file.store_line("frame,seconds,LookLeft,BrowUpL,BrowUpR,Surprise,Happy,BlinkL,BlinkR,head_yaw,head_tilt")
	for framing: String in ["gameplay", "detail"]:
		var detail := framing == "detail"
		camera.fov = 39.0 if detail else 65.0
		camera.look_at_from_position(mark + Vector3(-0.45, 0.85, 1.25),
			mark + (Vector3(0, 0.99, 0) if detail else Vector3(0, 0.62, 0)), Vector3.UP)
		for _frame in 12:
			await process_frame
		tuft.reset()
		tuft._next_flick = 10.0
		tuft.set_attention_target(null)
		var last_mood := "neutral"
		for frame in STUDY.FRAME_COUNT:
			await process_frame
			var seconds := float(frame) / STUDY.FPS
			var pose := STUDY.sample(seconds)
			var mood := "neutral"
			if frame >= 19 and frame < 32:
				mood = "curious"
			elif frame >= 32 and frame < 39:
				mood = "surprised"
			elif frame >= 39 and frame < 53:
				mood = "happy"
			if mood != last_mood:
				tuft.set_emotion(mood)
				last_mood = mood
			tuft.set_attention_target(target if mood == "curious" else null)
			tuft.update(1.0 / STUDY.FPS)
			for channel in STUDY.CHANNELS:
				if not face.call("set_control", channel, pose[channel]):
					printerr("Rejected control ", channel)
					quit(2)
					return
			face.call("set_visual_expression_weights", 0.0 if use_e else pose.inspect, pose.delight, pose.inspect if use_e else pose.realize)
			face.call("advance_face", 0.0)
			skeleton.set_bone_pose_position(head, head_position + forward_local * (0.009 * float(pose.inspect)))
			skeleton.set_bone_pose_rotation(head, head_base * Quaternion(yaw_axis, pose.head_yaw)
				* Quaternion(tilt_axis, pose.head_tilt) * Quaternion(pitch_axis, pose.head_pitch))
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if image.get_size() != SIZE:
				printerr("Unexpected size ", image.get_size())
				quit(2)
				return
			var path := output.path_join(framing).path_join("frame_%04d.png" % frame)
			if image.save_png(path) != OK:
				quit(2)
				return
			if framing == "gameplay":
				var rolls: PackedFloat32Array = tuft.get_rolls_degrees()
				tuft_log.store_line("%d,%s,%.6f,%.6f,%.6f" % [frame, last_mood,
					tuft.get_collision_weight(), rolls[0], rolls[6]])
				log_file.store_line("%d,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f" % [
					frame, seconds, pose.LookLeft, pose.BrowUpL, pose.BrowUpR, pose.Surprise,
					pose.Happy, pose.BlinkL, pose.BlinkR, pose.head_yaw, pose.head_tilt])
			var stills := {0: "neutral", 17: "notice", 27: "curious", 35: "realization", 44: "delight", 54: "settling", 59: "return"}
			if stills.has(frame):
				var still := output.path_join("stills").path_join("%s_%s.png" % [framing, stills[frame]])
				if image.save_png(still) != OK:
					quit(2)
					return
		print("SEQUENCE ", framing, " frames=", STUDY.FRAME_COUNT, " fps=", STUDY.FPS)
	log_file.close()
	tuft_log.close()
	if tuft_review.max_delta < 0.001:
		printerr("Tuft modifier did not move the rig")
		quit(2)
		return
	print("CHIBI_EXPRESSION engine=", Engine.get_version_info().string,
		" renderer=", RenderingServer.get_current_rendering_method(),
		" adapter=", RenderingServer.get_video_adapter_name(), " size=", SIZE)
	quit()
