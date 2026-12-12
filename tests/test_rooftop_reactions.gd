extends SceneTree

const NATURE_SCENE := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const RUNNER_APPEARANCE := preload("res://features/runner/appearance/runner_appearance.gd")

var player: ParkourController
var failures := 0

func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", description)


func _run() -> void:
	var previous_preset := RUNNER_APPEARANCE.session_preset
	RUNNER_APPEARANCE.session_preset = "chibi"
	var gym = load("res://levels/rooftop_gym/rooftop_parkour_gym.tscn").instantiate()
	root.add_child(gym)
	current_scene = gym
	for i in 8:
		await physics_frame
	player = gym.get_node("ChibiRunner")
	var director := player.expression_director
	var face = director.get_node("ExpressionFace")
	check(face._prepared_transitions.has_all([Vector2i(0, 1), Vector2i(1, 4), Vector2i(4, 1)]),
		"The level loads both giggle blends and the initial idle blend before the first giggle")

	# Start at a repeatable height beside the gym's existing Zone 2 ledge.
	# Movement, collision detection, flail timing and the catch all run normally.
	player.reset_for_respawn(Vector3(-21.95, 13, 3.65))
	player.rotation.y = 0.0
	var sequence: Array[int] = []
	var saw_hang := false
	var visible_fall_cloud := false
	for tick in 155:
		await physics_frame
		var pose := director._automatic_face
		if pose in [11, 14, 9] and (sequence.is_empty() or sequence.back() != pose):
			sequence.append(pose)
		if director._cloud_index >= 0:
			visible_fall_cloud = true
		if pose == 9:
			saw_hang = saw_hang or player.current_state == "LedgeHang"
	check(sequence == [11, 14, 9], "Gasp, sustained squeal, then brave little smile")
	check(saw_hang and not visible_fall_cloud, "Collision-confirmed ledge recovery stays face-only")

	player.reset_for_respawn(Vector3(-21.95, 4.3, 3.65))
	player.rotation.y = 0.0
	var early_catch := false
	var early_squeal := false
	for tick in 85:
		await physics_frame
		early_catch = early_catch or director._automatic_face == 9
		early_squeal = early_squeal or director._automatic_face == 14 or director._cloud_index >= 0
	check(early_catch and not early_squeal, "Earlier catch goes directly from gasp to relief without a cloud")

	player.reset_for_respawn(Vector3(0, 14, 6))
	var authored := director.request_expression(&"playful_wink", 0, 5, &"face")
	var manual_cloud := director.request_expression(&"sad", 0, 0, &"cloud")
	var cloud_held := true
	var glide_settled := false
	var fall_interrupted_wink := false
	for tick in 110:
		if tick in [49, 51]:
			player.chibi_input.set_touch_jump(tick == 49)
		await physics_frame
		cloud_held = cloud_held and director._cloud_index == 18
		fall_interrupted_wink = fall_interrupted_wink or director._face_index == 14
		if player.scarf_glide_phase == &"glide":
			glide_settled = director._automatic_face == 1
	check(fall_interrupted_wink and glide_settled, "Fall interrupts an ordinary cue, scarf deployment resolves the scare")
	check(cloud_held, "Movement leaves explicitly requested clouds under manual control")
	director.release_expression(manual_cloud)
	director.release_expression(authored)

	player.reset_for_respawn(Vector3(0, 0.04, 6))
	for i in 15:
		await physics_frame
	player.chibi_input.set_touch_jump(true)
	await physics_frame
	player.chibi_input.set_touch_jump(false)
	var short_fall_reaction := false
	for i in 72:
		await physics_frame
		short_fall_reaction = short_fall_reaction or director._automatic_face in [11, 14, 9]
	check(not short_fall_reaction, "Ordinary hop has no fear or rescue expression")

	var manual := director.request_expression(&"crying", 0.0, 100)
	for i in 10:
		await physics_frame
	check(director._face_index == 19 and director._cloud_index == 19, "Picker overrides automatic reactions")
	director.release_expression(manual)
	check(director._face_index == director._automatic_face, "Picker releases into current automatic pose")
	player.reset_for_respawn(Vector3(0, 12, 6))
	var saw_squeal := false
	var grounded_after_squeal := false
	var settled_on_ground := false
	var unexpected_rescue := false
	for i in 155:
		await physics_frame
		saw_squeal = saw_squeal or director._automatic_face == 14
		grounded_after_squeal = grounded_after_squeal or (saw_squeal and player.is_on_floor())
		if grounded_after_squeal:
			settled_on_ground = settled_on_ground or director._automatic_face in [0, 1]
		unexpected_rescue = unexpected_rescue or director._automatic_face == 9 or director._cloud_index >= 0
	check(settled_on_ground and not unexpected_rescue, "A long fall onto the roof settles without a rescue smile or cloud")
	_check_idle_blend_meshes(director)
	var rooftop_meshes := _check_sprint_blend(director, "Rooftop")
	for voice in gym.find_children("*", "AudioStreamPlayer3D", true, false):
		voice.stop()
	gym.queue_free()
	await process_frame
	await _check_nature_sprint_blends(rooftop_meshes)
	RUNNER_APPEARANCE.session_preset = previous_preset
	# Fixed-fps runs accelerate game timers, while the audio mixer uses wall time.
	var settle_until := Time.get_ticks_msec() + 350
	while Time.get_ticks_msec() < settle_until:
		await process_frame
	print("Automatic rooftop reactions: ", failures, " failures")
	quit(1 if failures else 0)


func _check_idle_blend_meshes(director: Node) -> void:
	var face = director.get_node("ExpressionFace")
	face.show_pose(1)
	face.blend_to_pose(4, 0.22)
	var giggle_meshes := [face._face.mesh, face._mouth_overlay.mesh, face._brow_overlay.mesh]
	check(face._blend_active and is_equal_approx(face._blend_duration, 0.22),
		"Gentle neutral blends into the giggle expression at its authored speed")
	face._finish_blend()
	face.blend_to_pose(1, 0.32)
	var settle_meshes := [face._face.mesh, face._mouth_overlay.mesh, face._brow_overlay.mesh]
	check(face._blend_active and is_equal_approx(face._blend_duration, 0.32),
		"The giggle eases back to gentle neutral at its authored speed")
	face._finish_blend()
	face.blend_to_pose(4, 0.22)
	check(giggle_meshes == [face._face.mesh, face._mouth_overlay.mesh, face._brow_overlay.mesh],
		"Repeated idle giggles reuse the same face, mouth and brow transition meshes")
	var eye_surface: int = face._eye_surface_indices.front()
	var neutral: Array = face._get_effective_surface_arrays_for_instance(face._face)[eye_surface]
	face._set_transition_weights(0.5)
	var before: Array = face._get_effective_surface_arrays_for_instance(face._face)[eye_surface]
	check(before[Mesh.ARRAY_VERTEX] != neutral[Mesh.ARRAY_VERTEX],
		"The interrupt test samples a moving blend between the endpoints")
	face.blend_to_pose(1, 0.32)
	var after: Array = face._get_effective_surface_arrays_for_instance(face._face)[eye_surface]
	check(face._face.mesh != settle_meshes[0] and before[Mesh.ARRAY_VERTEX] == after[Mesh.ARRAY_VERTEX],
		"An interrupted giggle starts at the displayed eye geometry")
	face._finish_blend()
	face.show_pose(4)
	face.blend_to_pose(1, 0.32)
	check(settle_meshes == [face._face.mesh, face._mouth_overlay.mesh, face._brow_overlay.mesh],
		"Idle returns reuse the same face, mouth and brow transition meshes")


func _check_nature_sprint_blends(rooftop_meshes: Array[ArrayMesh]) -> void:
	var scene := load(NATURE_SCENE) as PackedScene
	check(scene != null, "Nature Obstacle Course loads for the shared face check")
	if scene == null:
		return
	var jade_mouth_mesh: ArrayMesh
	for preset in ["chibi", "jade", "shaun"]:
		RUNNER_APPEARANCE.session_preset = preset
		var nature := scene.instantiate()
		root.add_child(nature)
		current_scene = nature
		await physics_frame
		var runner := nature.get_node("Runner") as ParkourController
		var meshes := _check_sprint_blend(runner.expression_director, "Nature (%s)" % preset)
		if preset == "chibi":
			check(meshes == rooftop_meshes, "Rooftop and Nature use the same baked sprint meshes")
		elif preset == "jade":
			jade_mouth_mesh = meshes[1]
		else:
			check(meshes[1] == jade_mouth_mesh, "Jade and Shaun share the baked mouth mesh")
		for voice in nature.find_children("*", "AudioStreamPlayer3D", true, false):
			voice.stop()
		nature.queue_free()
		await process_frame


func _check_sprint_blend(director: Node, location: String) -> Array[ArrayMesh]:
	director._ensure_face()
	var face = director.get_node("ExpressionFace")
	face.clear_pose()
	face.blend_to_pose(3, 0.25)
	var body_mesh: ArrayMesh = face._face.mesh
	var mouth_mesh: ArrayMesh = face._mouth_overlay.mesh
	check(face._blend_active and face._blend_target_index == 3 and mouth_mesh != null,
		"%s blends from the cleared face to Bright Smile" % location)
	face._blend_elapsed = 0.08
	face._set_transition_weights(face._blend_eased_weight())
	face._update_mouth_transition_weight()
	var before: Array = face._get_effective_surface_arrays_for_instance(face._mouth_overlay)[0]
	face.blend_to_pose(-1, 0.20)
	var after: Array = face._get_effective_surface_arrays_for_instance(face._mouth_overlay)[0]
	check(face._blend_active and face._blend_target_index == -1,
		"%s can clear Bright Smile while the blend is active" % location)
	check(not before.is_empty() and not after.is_empty() and _same_vertices(before[Mesh.ARRAY_VERTEX], after[Mesh.ARRAY_VERTEX]),
		"%s keeps the displayed mouth geometry when Bright Smile is interrupted" % location)
	face._finish_blend()
	check(not face._blend_active and face._pose_index == -1 and not face._mouth_overlay.visible,
		"%s returns to the cleared face after the blend" % location)
	face.blend_to_pose(3, 0.25)
	check(mouth_mesh == face._mouth_overlay.mesh and body_mesh == face._face.mesh,
		"%s reuses the first Bright Smile transition meshes" % location)
	face._finish_blend()
	face.blend_to_pose(-1, 0.25)
	face._blend_elapsed = 0.14
	face._set_transition_weights(face._blend_eased_weight())
	face._update_mouth_transition_weight()
	var clear_mesh: ArrayMesh = face._mouth_overlay.mesh
	before = face._get_effective_surface_arrays_for_instance(face._mouth_overlay)[0]
	face.blend_to_pose(0, 0.20)
	after = face._get_effective_surface_arrays_for_instance(face._mouth_overlay)[0]
	check(face._blend_active and face._blend_target_index == 0 and clear_mesh == face._mouth_overlay.mesh,
		"%s redirects an in-flight clear to explicit Neutral using the same mouth mesh" % location)
	check(not before.is_empty() and not after.is_empty() and _same_vertices(before[Mesh.ARRAY_VERTEX], after[Mesh.ARRAY_VERTEX]),
		"%s keeps the displayed mouth geometry when clear changes to Neutral" % location)
	face._finish_blend()
	check(face._pose_index == 0 and face._mouth_overlay.visible,
		"%s settles on explicit Neutral and keeps the mouth overlay" % location)
	face.show_pose(3)
	var bright: Array = face._get_effective_surface_arrays_for_instance(face._mouth_overlay)[0]
	face.blend_to_pose(-1, 0.25)
	face._blend_elapsed = 0.21
	face._set_transition_weights(face._blend_eased_weight())
	face._update_mouth_transition_weight()
	before = face._get_effective_surface_arrays_for_instance(face._mouth_overlay)[0]
	face.blend_to_pose(3, 0.20)
	after = face._get_effective_surface_arrays_for_instance(face._mouth_overlay)[0]
	check(not before.is_empty() and not after.is_empty() and _same_vertices(before[Mesh.ARRAY_VERTEX], after[Mesh.ARRAY_VERTEX]),
		"%s reverses the late mouth-close phase without a vertex jump" % location)
	face._blend_elapsed = face._blend_duration
	face._set_transition_weights(face._blend_eased_weight())
	face._update_mouth_transition_weight()
	var reversed: Array = face._get_effective_surface_arrays_for_instance(face._mouth_overlay)[0]
	check(not bright.is_empty() and not reversed.is_empty() and _same_vertices(bright[Mesh.ARRAY_VERTEX], reversed[Mesh.ARRAY_VERTEX]),
		"%s returns to the Bright Smile mouth geometry before the reversed blend settles" % location)
	face.clear_pose()
	return [body_mesh, mouth_mesh]


func _same_vertices(first: PackedVector3Array, second: PackedVector3Array) -> bool:
	if first.size() != second.size():
		return false
	for index in first.size():
		if not first[index].is_equal_approx(second[index]):
			return false
	return true
