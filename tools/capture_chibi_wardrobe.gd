extends "res://tools/capture_chibi_lighting.gd"
## Act I wardrobe review. Captures the playable actor in the bedroom.


func _run() -> void:
	var output := ""
	var drape_check := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		elif arg == "--drape-check":
			drape_check = true
	if not output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide --output=/absolute/path and a rendering window.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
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
	var gear: Node = scene.get("gear")
	adapter.call("set_scripted", true)
	actor.visible = true
	actor.rotation = Vector3(0, PI, 0)
	actor.global_position = ROOM
	adapter.call("stage_walk", 0.0, 0.0)
	gear.call("reset")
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
	# Bone attachments must follow the manually staged skeleton while the
	# playable body is paused by the opening bridge.
	skeleton.process_mode = Node.PROCESS_MODE_ALWAYS
	var gear_pose = gear.get("_pose")
	if gear_pose != null:
		gear_pose.active = false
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
	_place_arms(skeleton)
	skeleton.force_update_all_bone_transforms()
	for _warm in 12:
		await process_frame
	var lighting := LIGHTING.new()
	scene.add_child(lighting)
	lighting.bind_actor(actor)
	_contact_shadows(scene, actor, skeleton)
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.03
	scene.add_child(camera)
	camera.make_current()
	print("WARDROBE default stripe nodes=", _stripe_nodes(actor))
	if not await _shot(camera, mark + Vector3(0, 0.66, 1.15), mark + Vector3(0, 0.62, 0),
			72.0, output.path_join("01-default-front.png")):
		quit(2)
		return
	if not await _shot(camera, mark + Vector3(-0.65, 0.68, 1.05), mark + Vector3(0, 0.63, 0),
			66.0, output.path_join("02-default-quarter.png")):
		quit(2)
		return
	var trainers := bool(gear.call("pick", &"trainers"))
	var scarf := bool(gear.call("pick", &"scarf"))
	gear.call("advance", 2.0, mark)
	if not trainers or not scarf:
		printerr("Could not equip trainers and scarf")
		quit(2)
		return
	await physics_frame
	print("WARDROBE trainers visible=", _visible_parts(gear.get("_trainer_parts")),
		" scarf visible=", _visible_parts(gear.get("_scarf_parts")),
		" stripes=", _stripe_nodes(actor))
	if _visible_parts(gear.get("_trainer_parts")) == 0 or _visible_parts(gear.get("_scarf_parts")) == 0:
		printerr("Gear meshes are not visible")
		quit(2)
		return
	if "--candidate" in OS.get_cmdline_user_args():
		var study := load("res://tools/chibi_wardrobe_candidate.gd") as Script
		if study == null:
			quit(2)
			return
		study.call("apply", actor)
		await physics_frame
	var shots := [
		["03-geared-front.png", Vector3(0, 0.66, 1.15), Vector3(0, 0.62, 0), 72.0],
		["04-geared-quarter-torso.png", Vector3(-0.46, 1.00, 0.80), Vector3(0, 0.88, 0), 52.0],
		["05-geared-rear.png", Vector3(0, 0.66, -1.15), Vector3(0, 0.62, 0), 72.0],
	]
	for shot: Array in shots:
		if not await _shot(camera, mark + (shot[1] as Vector3), mark + (shot[2] as Vector3),
				shot[3], output.path_join(shot[0])):
			quit(2)
			return
	if drape_check:
		if not await _shot(camera, mark + Vector3(1.15, 0.66, 0), mark + Vector3(0, 0.62, 0),
				72.0, output.path_join("profile-rest.png")):
			quit(2)
			return
		if not await _shot(camera, mark + Vector3(-1.15, 0.66, 0), mark + Vector3(0, 0.62, 0),
				72.0, output.path_join("profile-other.png")):
			quit(2)
			return
	var feet: Array[Vector3] = []
	for side in ["_l", "_r"]:
		var foot := skeleton.find_bone("foot" + side)
		if foot < 0:
			printerr("Foot bone missing")
			quit(2)
			return
		feet.append(skeleton.to_global(skeleton.get_bone_global_pose(foot).origin))
	for i in feet.size():
		var side: String = ["_l", "_r"][i]
		var toe := -1
		for bone in skeleton.get_bone_count():
			var name := skeleton.get_bone_name(bone).to_lower()
			if ("toe" in name or "ball" in name) and name.ends_with(side):
				toe = bone
				break
		if toe < 0:
			var foot := skeleton.find_bone("foot" + side)
			var children := skeleton.get_bone_children(foot)
			if not children.is_empty():
				toe = children[0]
		print("WARDROBE foot side=", side, " toe=", skeleton.get_bone_name(toe) if toe >= 0 else "none")
		var forward := Vector3(0, 0, 1)
		if toe >= 0:
			var toe_world := skeleton.to_global(skeleton.get_bone_global_pose(toe).origin)
			forward = toe_world - feet[i]
			forward.y = 0.0
			forward = forward.normalized()
		var lateral := Vector3.UP.cross(forward).normalized()
		if lateral.dot(feet[i] - feet[1 - i]) < 0.0:
			lateral = -lateral
		var target := feet[i] + forward * 0.035 + Vector3.DOWN * 0.025
		if not await _shot(camera, target + lateral * 0.43 + Vector3.UP * 0.10 + forward * 0.035,
				target, 42.0, output.path_join("06-shoe-outside-%d.png" % (i + 1))):
			quit(2)
			return
	# Sample the real walk clip via the same bridge used by Act I.
	var walk_bone := skeleton.find_bone("thigh_l")
	if walk_bone < 0:
		walk_bone = skeleton.find_bone("foot_l")
	var first_rotation := Quaternion.IDENTITY
	var max_rotation_change := 0.0
	for frame in 8:
		adapter.call("stage_walk", 1.6, 0.12)
		skeleton.force_update_all_bone_transforms()
		await physics_frame
		await process_frame
		if walk_bone >= 0:
			var pose := skeleton.get_bone_pose_rotation(walk_bone)
			if frame == 0:
				first_rotation = pose
			max_rotation_change = maxf(max_rotation_change, first_rotation.angle_to(pose))
		var angle := -0.75
		var offset := Vector3(sin(angle) * 1.15, 0.66, cos(angle) * 1.15)
		if not await _shot(camera, mark + offset, mark + Vector3(0, 0.62, 0),
				72.0, output.path_join("walk-%02d.png" % frame)):
			quit(2)
			return
		if drape_check:
			if not await _shot(camera, mark + Vector3(-0.42, 0.66, -1.03), mark + Vector3(0, 0.62, 0),
					72.0, output.path_join("rear-%02d.png" % frame)):
				quit(2)
				return
	print("WARDROBE walk bone=", walk_bone, " max rotation change radians=", max_rotation_change)
	print("WARDROBE visible socks=", _visible_parts(actor.find_children("*sock*", "MeshInstance3D", true, false)))
	print("CHIBI_WARDROBE size=", SIZE, " engine=", Engine.get_version_info().string,
		" renderer=", RenderingServer.get_current_rendering_method(),
		" adapter=", RenderingServer.get_video_adapter_name())
	quit()


func _shot(camera: Camera3D, position: Vector3, target: Vector3, fov: float, path: String) -> bool:
	camera.fov = fov
	camera.look_at_from_position(position, target, Vector3.UP)
	for _warm in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.get_size() != SIZE:
		printerr("Unexpected size ", image.get_size())
		return false
	return image.save_png(path) == OK


func _visible_parts(parts: Array) -> int:
	var count := 0
	for part in parts:
		if is_instance_valid(part) and part is MeshInstance3D and part.is_visible_in_tree() and part.layers != 0:
			count += 1
	return count


func _stripe_nodes(actor: Node3D) -> PackedStringArray:
	var result := PackedStringArray()
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var label := str(node.name)
		if "stripe" in label.to_lower() and node.is_visible_in_tree():
			result.append(label)
	return result

## Aim the staged idle arms down and slightly away from the torso.
func _place_arms(skeleton: Skeleton3D) -> void:
	for side in ["_l", "_r"]:
		var upper := skeleton.find_bone("upperarm" + side)
		var lower := skeleton.find_bone("lowerarm" + side)
		var hand := skeleton.find_bone("hand" + side)
		if upper < 0 or lower < 0 or hand < 0:
			continue
		var upper_world := skeleton.to_global(skeleton.get_bone_global_pose(upper).origin)
		var side_sign := signf(upper_world.x - skeleton.global_position.x)
		_aim_bone(skeleton, upper, lower, Vector3(side_sign * 0.34, -1.0, 0.18))
		_aim_bone(skeleton, lower, hand, Vector3(side_sign * 0.22, -1.0, 0.24))


func _aim_bone(skeleton: Skeleton3D, bone: int, child: int, direction: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	var child_pose := skeleton.get_bone_global_pose(child)
	var current := (child_pose.origin - pose.origin).normalized()
	var desired := (skeleton.global_basis.inverse() * direction).normalized()
	if current.is_zero_approx() or desired.is_zero_approx():
		return
	var delta := Quaternion(current, desired)
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := Quaternion.IDENTITY
	if parent >= 0:
		parent_rotation = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var local := skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, parent_rotation.inverse() * delta * parent_rotation * local)
