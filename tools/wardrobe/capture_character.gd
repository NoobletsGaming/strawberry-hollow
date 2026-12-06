extends RefCounted
## Capture with verify_fit.gd and -- --jade-preview at a fixed 60 fps.
## Sample every third rendered tick for a 20 fps clip.

const REVIEW_LAYER := 1
const POSES := [&"open_smile", &"tiny_pout", &"little_gasp"]

class ReviewWind extends RunnerWindField3D:
	var velocity := Vector3.ZERO

	func contains_point(_position: Vector3) -> bool:
		return velocity.length_squared() > 0.0001

	func flow_velocity_at(_position: Vector3) -> Vector3:
		return velocity

	func get_flow_direction() -> Vector3:
		return velocity.normalized()

	func get_reference_speed() -> float:
		return 5.0


func capture(tree: SceneTree, level: Node3D, player: ParkourController, model: Node3D, character: String) -> int:
	var folder := OS.get_temp_dir().path_join("chibi_wardrobe").path_join(character.to_lower() + "_review")
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return 1
	player.reset_for_respawn(Vector3(-21.95, 13.0, 3.65))
	var saw_fall := false
	var returned_to_rest := false
	for tick in 270:
		await tree.physics_frame
		if player.expression_director._face._pose_index in [11, 14]:
			saw_fall = true
		var recovered := player.is_on_floor() or player.current_state == "LedgeHang"
		if saw_fall and recovered and player.expression_director._face._pose_index in [-1, 0, 1]:
			returned_to_rest = true
			break
	if not returned_to_rest:
		push_error("The rooftop fall and recovery did not complete on " + character + ".")
		return 1
	player.reset_for_respawn(Vector3(4.0, 0.06, 21.0))
	for tick in 45:
		await tree.physics_frame
	for layer in level.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	for mesh in level.find_children("*", "GeometryInstance3D", true, false):
		mesh.layers = REVIEW_LAYER if model.is_ancestor_of(mesh) else 2
	for light in level.find_children("*", "Light3D", true, false):
		light.hide()
	var dive_attachment := model.find_child("DiveGearAttachment", true, false) as Node3D
	if dive_attachment:
		dive_attachment.hide()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.88
	camera.cull_mask = REVIEW_LAYER
	var studio := Environment.new()
	studio.background_mode = Environment.BG_COLOR
	studio.background_color = Color("#d2d8cc")
	studio.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	studio.ambient_light_color = Color.WHITE
	studio.ambient_light_energy = 0.58
	camera.environment = studio
	level.add_child(camera)
	var center := model.global_position + Vector3.UP * 0.76
	var forward := (model.global_basis * Vector3.BACK).slide(Vector3.UP).normalized()
	var side := forward.cross(Vector3.UP).normalized()
	var key := DirectionalLight3D.new()
	level.add_child(key)
	key.light_cull_mask = REVIEW_LAYER
	key.light_energy = 0.85
	key.light_color = Color("#fff4e4")
	key.global_position = center + forward * 2.0 + side * 1.2 + Vector3.UP * 1.7
	key.look_at(center)
	var rim := DirectionalLight3D.new()
	level.add_child(rim)
	rim.light_cull_mask = REVIEW_LAYER
	rim.light_color = Color("#e2eeff")
	rim.light_energy = 0.42
	rim.global_position = center - forward * 1.2 - side + Vector3.UP
	rim.look_at(center)
	camera.global_position = center + forward * 2.4 + Vector3.UP * 0.04
	camera.look_at(center)
	camera.make_current()
	var face = player.expression_director._face
	if face == null or not face._setup_complete:
		push_error("The wardrobe face did not bind on the playable runner.")
		return 1
	for id in POSES:
		var handle: int = player.expression_director.request_expression(id, 0.0, 100, &"face")
		for tick in 8:
			await tree.process_frame
		await RenderingServer.frame_post_draw
		if handle < 0 or face._pose_index != player.expression_director.IDS.find(id):
			push_error("Failed to display " + character + "'s expression " + str(id))
			return 1
		if tree.root.get_texture().get_image().save_png(folder.path_join(str(id) + ".png")) != OK:
			return 1
		player.expression_director.release_expression(handle)
	var field := ReviewWind.new()
	level.add_child(field)
	player.wind_field = field
	# Hold the underlying idle pose so all five seconds can be compared directly.
	var animation_tree := player.get_node("AnimationTree") as AnimationTree
	animation_tree.active = false
	player.set_physics_process(false)
	var wind_pose: int = player.expression_director.request_expression(&"open_smile", 0.0, 100, &"face")
	if character == "Shaun":
		var full_body_center := model.global_position + Vector3.UP * 0.56
		camera.size = 1.31
		var directions := [forward, side, -forward]
		var views := ["front", "profile", "back"]
		for index in directions.size():
			camera.global_position = full_body_center + directions[index] * 2.4
			camera.look_at(full_body_center)
			await tree.process_frame
			await RenderingServer.frame_post_draw
			if tree.root.get_texture().get_image().save_png(folder.path_join(views[index] + ".png")) != OK:
				return 1
		camera.size = 0.78
	var hair := model.find_child(character + " | Hair |*", true, false) as MeshInstance3D
	if hair == null or hair.get_blend_shape_count() == 0:
		push_error("The long hair has no wind shapes.")
		return 1
	var peak := 0.0
	var ending := 0.0
	camera.global_position = center + forward * 2.2 + side * (1.05 if character == "Shaun" else 0.55)
	camera.look_at(center)
	# Let the idle pose settle before recording a still–gust–still sequence.
	for tick in 30:
		await tree.process_frame
	for tick in 300:
		var seconds := tick / 60.0
		var envelope := smoothstep(0.65, 1.2, seconds) * (1.0 - smoothstep(2.8, 3.45, seconds))
		field.velocity = side * envelope * (3.0 + 0.85 * sin(seconds * 5.0))
		player._sample_wind_field()
		await tree.process_frame
		ending = 0
		for shape_index in hair.get_blend_shape_count():
			ending = maxf(ending, absf(hair.get_blend_shape_value(shape_index)))
		peak = maxf(peak, ending)
		if tick % 3 == 0:
			await RenderingServer.frame_post_draw
			if tree.root.get_texture().get_image().save_png(folder.path_join("wind_%03d.png" % floori(tick / 3.0))) != OK:
				return 1
	if peak < 0.08 or ending > peak * 0.10:
		push_error("Hair failed to move with the gust or settle after it: %f peak, %f final." % [peak, ending])
		return 1
	print("Wind response, peak and settled shape weights: ", peak, ", ", ending)
	player.expression_director.release_expression(wind_pose)
	animation_tree.active = true
	player.set_physics_process(true)
	player.wind_field = null
	print("Verified rooftop fall reaction and recovery. Saved three expressions and 100 wind frames to ", folder)
	return 0
