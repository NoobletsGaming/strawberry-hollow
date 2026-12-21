extends "res://tools/capture_chibi_expression.gd"
## Matched wall-frame measurements. Run via launch.gd with a rendering window.

const FACE_D3 := preload("res://tools/chibi_expression_face_d3.gd")
const WARM := 60
const MEASURE := 180
const ORDER := ["D3", "E", "cached_D3", "E", "D3", "cached_D3", "D3", "E", "cached_D3"]

# D3's bounds are identical for a given set of mouth weights. Prepare the
# neutral and smile bounds once so neither variant reads meshes in the loop.
class CachedD3 extends "res://tools/chibi_expression_face_d3.gd":
	var base_bounds: AABB
	var happy_bounds: AABB
	var smile := 0.0

	func bind(actor: Node3D) -> void:
		super.bind(actor)
		base_bounds = super._posed_mouth_bounds()
		var index := mouth.find_blend_shape_by_name("StudySmile")
		if index >= 0:
			mouth.set_blend_shape_value(index, 1.0)
			happy_bounds = super._posed_mouth_bounds()
			mouth.set_blend_shape_value(index, 0.0)
		else:
			happy_bounds = base_bounds

	func apply(curiosity: float, delight: float) -> void:
		smile = delight
		super.apply(curiosity, delight)

	func _posed_mouth_bounds() -> AABB:
		return AABB(base_bounds.position.lerp(happy_bounds.position, smile),
			base_bounds.size.lerp(happy_bounds.size, smile))


func _run() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	if not output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide an absolute CSV path and a rendering window")
		quit(1)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = SIZE
	var rows := PackedStringArray()
	rows.append("block,variant,frame,pose_frame,wall_ms")
	for block in ORDER.size():
		if change_scene_to_file(LEVEL) != OK:
			quit(2)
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
		if ORDER[block] != "E":
			face.call("set_visual_details_enabled", false)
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
			quit(2)
			return
		actor.global_position.y += correction
		var mark := actor.global_position
		var facial
		match ORDER[block]:
			"E": pass
			"cached_D3": facial = CachedD3.new()
			_: facial = FACE_D3.new()
		if facial != null:
			facial.bind(actor)
		var tuft := TUFT.new()
		tuft.bind_skeleton(skeleton)
		if tuft.get_chain_size() != 7:
			quit(2)
			return
		var modifier := TuftReview.new()
		modifier.controller = tuft
		skeleton.add_child(modifier)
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
		camera.fov = 65.0
		camera.look_at_from_position(mark + Vector3(-0.45, 0.85, 1.25),
			mark + Vector3(0, 0.62, 0), Vector3.UP)
		tuft.reset()
		tuft._next_flick = 10.0
		var last_mood := "neutral"
		await process_frame
		for frame in WARM + MEASURE:
			var start := Time.get_ticks_usec()
			var pose := STUDY.sample(float(frame % STUDY.FRAME_COUNT) / STUDY.FPS)
			var phase := frame % STUDY.FRAME_COUNT
			var mood := "neutral"
			if phase >= 19 and phase < 32:
				mood = "curious"
			elif phase >= 32 and phase < 39:
				mood = "surprised"
			elif phase >= 39 and phase < 53:
				mood = "happy"
			if mood != last_mood:
				tuft.set_emotion(mood)
				last_mood = mood
			tuft.set_attention_target(target if mood == "curious" else null)
			tuft.update(1.0 / STUDY.FPS)
			for channel in STUDY.CHANNELS:
				face.call("set_control", channel, pose[channel])
			if ORDER[block] == "E":
				face.call("set_visual_expression_weights", 0.0, pose.delight, pose.inspect)
			face.call("advance_face", 0.0)
			if ORDER[block] != "E":
				facial.apply(float(pose.inspect), float(pose.delight))
			skeleton.set_bone_pose_position(head, head_position + forward_local * (0.009 * float(pose.inspect)))
			skeleton.set_bone_pose_rotation(head, head_base * Quaternion(yaw_axis, pose.head_yaw)
				* Quaternion(tilt_axis, pose.head_tilt) * Quaternion(pitch_axis, pose.head_pitch))
			await process_frame
			var elapsed := (Time.get_ticks_usec() - start) / 1000.0
			if frame >= WARM:
				rows.append("%d,%s,%d,%d,%.3f" % [block, ORDER[block], frame - WARM, phase, elapsed])
		print("BENCH block=", block, " variant=", ORDER[block], " samples=", MEASURE)
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string("\n".join(rows) + "\n")
	file.close()
	print("BENCH engine=", Engine.get_version_info().string,
		" renderer=", RenderingServer.get_current_rendering_method(),
		" adapter=", RenderingServer.get_video_adapter_name(), " size=", SIZE)
	quit()
