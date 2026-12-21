extends SceneTree
## Capture the actual dressed actor in Act I with and without the trial lights.
## Run with the disposable launcher and a rendering window.

const LEVEL := "res://levels/act_i/opening.tscn"
const LIGHTING := preload("res://features/character/chibi_review_lighting.gd")
const SIZE := Vector2i(1280, 720)
const ROOM := Vector3(1.85, 3.1, -1.9)
const FIELD_XZ := Vector2(40, 6.6)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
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
	adapter.call("set_scripted", true)
	actor.visible = true
	actor.rotation = Vector3(0, PI, 0)
	var face := actor.get_node("HeroFace")
	face.set("automatic_blink", false)
	face.call("set_expression", "neutral")
	adapter.call("stage_walk", 0.0, 0.0)
	actor.global_position = ROOM
	var gear: Node = scene.get("gear")
	gear.call("pick", &"trainers")
	gear.call("pick", &"scarf")
	gear.call("advance", 2.0, ROOM)
	var terrain: Object = scene.get_node("Terrain").get("data")
	var ground: float = terrain.call("get_height", Vector3(FIELD_XZ.x, 0, FIELD_XZ.y))
	if not is_finite(ground):
		printerr("No terrain at field mark")
		quit(2)
		return
	var camera := Camera3D.new()
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	scene.add_child(camera)
	camera.make_current()
	for place in ["bedroom", "field"]:
		var mark := ROOM if place == "bedroom" else Vector3(FIELD_XZ.x, ground + 0.04, FIELD_XZ.y)
		actor.global_position = mark
		await physics_frame
		await physics_frame
		var skeleton := adapter.get("rig") as Skeleton3D
		var soles := _sole_points(actor, skeleton)
		var correction := -INF
		for sole in soles:
			if not sole.is_finite():
				continue
			var hit := _floor_hit(scene, sole)
			if not hit.is_empty():
				correction = maxf(correction, (hit.position as Vector3).y - sole.y + 0.002)
		if not is_finite(correction):
			printerr("Could not measure the floor at ", place)
			quit(2)
			return
		actor.global_position.y += correction
		mark.y += correction
		print("PLANT ", place, " correction=", correction, " soles=", _sole_points(actor, skeleton))
		for variant in ["baseline", "key", "reverse"]:
			var rig: Node3D
			var contacts: Node3D
			if variant != "baseline":
				rig = LIGHTING.new()
				scene.add_child(rig)
				rig.call("bind_actor", actor, variant == "reverse")
				contacts = _contact_shadows(scene, actor, skeleton)
			for framing in ["gameplay", "detail"]:
				var offset := Vector3(-0.45, 0.85, 1.25)
				var target := Vector3(0, 0.62, 0) if framing == "gameplay" else Vector3(0, 0.99, 0)
				camera.fov = 65.0 if framing == "gameplay" else 39.0
				camera.look_at_from_position(mark + offset, mark + target, Vector3.UP)
				for _frame in 12:
					await process_frame
				await RenderingServer.frame_post_draw
				var image := root.get_texture().get_image()
				if image.get_size() != SIZE:
					printerr("Unexpected size ", image.get_size())
					quit(2)
					return
				var path := output.path_join("%s_%s_%s.png" % [place, framing, variant])
				if image.save_png(path) != OK:
					quit(2)
					return
				print("CAPTURE ", path)
			if rig != null:
				rig.call("unbind_actor")
				rig.queue_free()
				contacts.queue_free()
				await process_frame
	print("CHIBI_LIGHTING engine=", Engine.get_version_info().string,
		" renderer=", RenderingServer.get_current_rendering_method(),
		" adapter=", RenderingServer.get_video_adapter_name(), " size=", SIZE)
	quit()


func _floor_hit(scene: Node3D, point: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.4, point - Vector3.UP * 0.7)
	return scene.get_world_3d().direct_space_state.intersect_ray(ray)


## Review-only soft contact patches follow the planted feet and the real floor.
func _contact_shadows(scene: Node3D, actor: Node3D, skeleton: Skeleton3D) -> Node3D:
	var group := Node3D.new()
	scene.add_child(group)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0.12, 0.07, 0.04, 0.30),
		Color(0.12, 0.07, 0.04, 0.19), Color(0.12, 0.07, 0.04, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = texture
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for side in ["_l", "_r"]:
		var bone := skeleton.find_bone("foot" + side)
		if bone < 0:
			continue
		var ankle := skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)
		var centre := ankle - actor.global_basis.z.normalized() * 0.045
		var hit := _floor_hit(scene, centre)
		if hit.is_empty():
			continue
		var patch := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.23, 0.37)
		patch.mesh = plane
		patch.material_override = material
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.add_child(patch)
		var normal: Vector3 = hit.normal
		patch.global_basis = Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, actor.global_rotation.y)
		patch.global_position = (hit.position as Vector3) + normal * 0.002
	return group


## Evaluate the imported skinned sole vertices in the held pose.
func _sole_points(actor: Node3D, skeleton: Skeleton3D) -> Array[Vector3]:
	var lowest := [Vector3.INF, Vector3.INF]
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not "everyday soles" in str(mesh.name).to_lower() or mesh.skin == null:
			continue
		var skin := mesh.skin
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var stride := int(bones.size() / vertices.size())
			for i in vertices.size():
				var point := Vector3.ZERO
				var total := 0.0
				for k in stride:
					var bind := bones[i * stride + k]
					var weight := weights[i * stride + k]
					if weight <= 0.0:
						continue
					var bone := skeleton.find_bone(String(skin.get_bind_name(bind)))
					if bone < 0:
						bone = skin.get_bind_bone(bind)
					if bone < 0:
						continue
					point += (skeleton.global_transform * skeleton.get_bone_global_pose(bone)
						* skin.get_bind_pose(bind) * vertices[i]) * weight
					total += weight
				if total <= 0.0:
					continue
				point /= total
				var side := 0 if point.x > actor.global_position.x else 1
				if point.y < (lowest[side] as Vector3).y:
					lowest[side] = point
	return [lowest[0], lowest[1]]
