extends "res://tests/sandboxed_test.gd"

const CHIBI_SCENE := "res://features/character/chibi.tscn"
const EPSILON := 0.001
const NATIVE_CLIPS: Dictionary = {
	&"Idle": &"Anim_Chibi_Idle",
	&"Walk_Fwd": &"Anim_Chibi_Run",
	&"Jog_Fwd": &"Anim_Chibi_Run",
	&"Jump_Start": &"Anim_Chibi_JumpStart",
	&"Jump": &"Anim_Chibi_FallLoop",
	&"Jump_Land": &"Anim_Chibi_LandSoft",
	&"Slide": &"Anim_Chibi_Slide",
	&"LandRoll": &"Anim_Chibi_LandRoll",
}

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := ResourceLoader.load(CHIBI_SCENE) as PackedScene
	_check(packed != null, "preset scene loads")
	if packed == null:
		quit(1)
		return
	var character := packed.instantiate() as ShCharacter3D
	_check(character != null, "preset root is ShCharacter3D")
	if character == null:
		quit(1)
		return
	root.add_child(character)
	character.set_physics_process(false)
	await process_frame
	await process_frame

	var animation_tree := character.get_node_or_null("AnimationTree") as AnimationTree
	var pivot := character.get_node_or_null("VisualPivot") as Node3D
	var model := character.get_node_or_null("VisualPivot/ChibiModel") as Node3D
	_check(animation_tree != null and animation_tree.active, "native AnimationTree is active")
	_check(pivot != null and model != null, "model is mounted beneath the visual pivot")
	if animation_tree == null or pivot == null or model == null:
		quit(1)
		return

	_check(character.position.is_equal_approx(Vector3.ZERO), "character origin starts at the feet")
	_check(is_equal_approx(pivot.position.y, 0.0), "visual pivot keeps the model foot origin")
	_check(
		absf(wrapf(pivot.rotation.y - PI, -PI, PI)) <= EPSILON,
		"visual pivot aligns the imported model's +Z front with motor forward -Z"
	)
	_check(_visible_forward_matches_motor(model, character), "model front faces motor forward -Z")

	var skeleton := model.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	_check(skeleton != null, "imported Chibi skeleton path is stable")
	if skeleton != null:
		_check(_has_foot_bones(skeleton), "imported rig retains foot and toe bones")
	_check(_has_materials(model), "imported meshes retain their GLB materials")
	_check(_model_bottom_is_at_origin(model), "model geometry reaches the foot origin")

	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_check(player != null, "imported model exposes an AnimationPlayer")
	if player == null:
		quit(1)
		return
	_check(player.root_node == NodePath(".."), "AnimationPlayer resolves tracks from the model root")
	_check(animation_tree.anim_player == animation_tree.get_path_to(player), "AnimationTree targets the imported model player")

	var presenter := character.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter
	_check(presenter != null, "preset exposes its animation presenter")
	if presenter == null:
		quit(1)
		return
	var local_library := player.get_animation_library(&"chibi")
	_check(local_library != null, "preset mounts its local animation library")
	if local_library == null:
		quit(1)
		return
	_check(local_library.get_animation_list().size() == NATIVE_CLIPS.size(), "preset mounts all eight local clips")
	_check(presenter.clip_overrides.is_empty(), "preset keeps its optional clip overrides empty by default")
	for local_name: StringName in NATIVE_CLIPS:
		var native_name: StringName = NATIVE_CLIPS[local_name]
		var native_clip := player.get_animation(native_name)
		var local_clip := local_library.get_animation(local_name)
		_check(native_clip != null, "model has native clip %s" % native_name)
		_check(local_clip != null, "local clip %s exists" % local_name)
		if native_clip == null or local_clip == null:
			continue
		_check(local_clip != native_clip, "local clip %s is copied before mounting" % local_name)
		_check(
			is_equal_approx(local_clip.length, native_clip.length),
			"local clip %s keeps native timing at its configured rate" % local_name
		)
		_check(
			_animation_matches_source(native_clip, local_clip),
			"local clip %s preserves native tracks and key data" % local_name
		)
		_check(_root_track_count(local_clip) == 0, "local clip %s strips root bone tracks" % local_name)
		var should_loop := local_name in [&"Idle", &"Walk_Fwd", &"Jog_Fwd", &"Jump", &"Slide"]
		_check(
			(local_clip.loop_mode != Animation.LOOP_NONE) == should_loop,
			"local clip %s has the expected loop mode" % local_name
		)
	_check(
		is_equal_approx(
			local_library.get_animation(&"Walk_Fwd").length,
			local_library.get_animation(&"Jog_Fwd").length
		),
		"walk and jog share a cycle duration"
	)
	_check(
		local_library.get_animation(&"Walk_Fwd") != local_library.get_animation(&"Jog_Fwd"),
		"walk and jog use independent local copies of the native run clip"
	)
	await _settle_animation()
	_check(_hands_outside_torso(skeleton), "native idle holds both hands outside the torso")

	var source_run := player.get_animation(&"Anim_Chibi_Run")
	_check(source_run != null, "model exposes its native run clip")
	if source_run == null:
		quit(1)
		return
	var source_run_length := source_run.length
	var custom_walk_override := source_run.duplicate(true) as Animation
	custom_walk_override.length = source_run.length * 1.25
	var second_character := packed.instantiate() as ShCharacter3D
	var second_presenter := second_character.get_node("AnimationPresenter") as ChibiAnimationPresenter
	second_presenter.clip_overrides = {&"Walk_Fwd": custom_walk_override}
	root.add_child(second_character)
	second_character.set_physics_process(false)
	await create_timer(0.08).timeout
	var second_model := second_character.get_node("VisualPivot/ChibiModel") as Node3D
	var second_player := second_model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var second_library := second_player.get_animation_library(&"chibi")
	_check(
		second_library != local_library,
		"each Chibi instance owns its filtered animation library"
	)
	_check(
		second_presenter.clip_overrides.get(&"Walk_Fwd") == custom_walk_override,
		"second preset accepts a local walk override"
	)
	var second_walk := second_library.get_animation(&"Walk_Fwd")
	_check(second_walk != custom_walk_override, "local override is copied before mounting")
	_check(
		is_equal_approx(second_walk.length, custom_walk_override.length),
		"custom walk override keeps its authored timing"
	)
	_check(
		_animation_matches_source(custom_walk_override, second_walk),
		"custom walk override keeps its authored tracks and key data"
	)
	_check(_root_track_count(second_walk) == 0, "custom walk override strips root bone tracks")
	_check(is_equal_approx(source_run.length, source_run_length), "custom walk override leaves the native source unchanged")
	_check(
		is_equal_approx(local_library.get_animation(&"Walk_Fwd").length, source_run_length),
		"custom walk override does not alter the first preset instance"
	)
	_check(
		second_library.get_animation(&"Jog_Fwd") != local_library.get_animation(&"Jog_Fwd"),
		"local animation copies are isolated between preset instances"
	)
	second_character.queue_free()

	var graph := animation_tree.tree_root as AnimationNodeStateMachine
	_check(graph != null, "preset uses a native state machine animation graph")
	if graph == null:
		quit(1)
		return
	var locomotion := graph.get_node(&"Locomotion") as AnimationNodeBlendSpace1D
	_check(locomotion != null and locomotion.get_blend_point_count() == 3, "locomotion has idle, walk, and jog points")
	if locomotion != null and locomotion.get_blend_point_count() == 3:
		_check(locomotion.get_blend_point_name(0) == &"Idle", "idle blend point is explicitly named")
		_check(locomotion.get_blend_point_name(1) == &"Walk", "walk blend point is explicitly named")
		_check(locomotion.get_blend_point_name(2) == &"Jog", "jog blend point is explicitly named")

	_check_stride(character, animation_tree, skeleton)
	var playback := animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	_check(playback != null, "preset state machine playback is live")
	if playback == null:
		quit(1)
		return
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	await _settle_animation()
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 1.8, 0.0, Vector3.FORWARD))
	await _settle_animation()
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/blend_position")), 1.8), "resolved walk speed drives the blend space")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 6.0, 0.0, Vector3.FORWARD))
	await _settle_animation()
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/blend_position")), 4.8), "resolved jog speed is clamped to the blend range")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 2.4, 0.0, Vector3.FORWARD, false, true, false))
	await _settle_animation()
	_check(playback.get_current_node() == &"Slide", "active slide snapshot selects the embedded slide")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 1.8, 0.0, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"Locomotion", "slide release interrupts the slide pose")
	character.motion_updated.emit(ShCharacterSnapshot.new(false, 0.0, 5.5, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"JumpStart", "rising motion selects the jump start clip")
	character.motion_updated.emit(ShCharacterSnapshot.new(false, 0.0, -0.5, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"Fall", "falling motion selects the looped fall clip")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"Land", "ground contact selects the landing clip")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 4.8, 0.0, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"Locomotion", "resolved movement interrupts the landing clip")
	character.motion_updated.emit(ShCharacterSnapshot.new(false, 0.0, -0.5, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"Fall", "landing timer fixture starts from a fall")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD, false, false, true))
	await _settle_animation()
	_check(playback.get_current_node() == &"LandRoll", "rolling snapshot selects the embedded landing roll")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 4.8, 0.0, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"Locomotion", "end of bounded roll returns to resolved movement")
	character.motion_updated.emit(ShCharacterSnapshot.new(false, 0.0, -0.5, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"Fall", "landing timer fixture starts from a fall")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"Land", "stationary contact selects soft landing")
	await create_timer(0.52).timeout
	_check(playback.get_current_node() == &"Locomotion", "stationary landing exits after its short timeout")
	character.motion_updated.emit(ShCharacterSnapshot.new(false, 0.0, -0.5, Vector3.FORWARD))
	await _settle_animation()
	_check(playback.get_current_node() == &"Fall", "reset fixture starts from a fall")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD, false, false, true))
	await _settle_animation()
	_check(playback.get_current_node() == &"LandRoll", "reset fixture is playing landing roll")
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _settle_animation()
	_check(character.snapshot().was_reset, "motor publishes the reset marker")
	_check(playback.get_current_node() == &"Locomotion", "reset immediately clears the landing roll pose")

	print("Chibi preset check complete.")
	quit(1 if _failed else 0)


func _check_stride(character: ShCharacter3D, tree: AnimationTree, skeleton: Skeleton3D) -> void:
	const STRIDE_METRES := 1.52448
	var previous_mode := tree.callback_mode_process
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	character.reset_to(Transform3D.IDENTITY)
	tree.advance(0.0)
	var left := skeleton.find_bone("ball_l")
	var right := skeleton.find_bone("ball_r")
	# Sample the actual blended poses at +/- 1/32 cycle around each contact.
	for speed: float in [1.8, 3.3, 4.8]:
		character.motion_updated.emit(ShCharacterSnapshot.new(true, speed, 0.0, Vector3.FORWARD))
		var step := STRIDE_METRES / (32.0 * speed)
		tree.advance(step * 15.0)
		var before_right := _toe_z(skeleton, right)
		tree.advance(step * 2.0)
		var right_drift := _toe_z(skeleton, right) - before_right - speed * step * 2.0
		tree.advance(step * 14.0)
		var before_left := _toe_z(skeleton, left)
		tree.advance(step * 2.0)
		var left_drift := _toe_z(skeleton, left) - before_left - speed * step * 2.0
		_check(absf(left_drift) < 0.013 and absf(right_drift) < 0.013,
			"planted toes stay within 13 mm longitudinal drift at %.1f m/s" % speed)
		tree.advance(step * 31.0)

	var phase := 0.0
	for speed: float in [1.8, 3.3, 4.8, 0.0, 1.8]:
		character.motion_updated.emit(ShCharacterSnapshot.new(true, speed, 0.0, Vector3.FORWARD))
		tree.advance(0.05)
		phase += 0.05 * speed / STRIDE_METRES
		for gait in ["Walk", "Jog"]:
			var path := "parameters/Locomotion/%s/Run/" % gait
			var position := float(tree.get(path + "current_position"))
			var length := float(tree.get(path + "current_length"))
			_check(absf(position - phase * length) < EPSILON, "%s keeps phase at %.1f m/s" % [gait, speed])
	tree.callback_mode_process = previous_mode
	character.reset_to(Transform3D.IDENTITY)


func _toe_z(skeleton: Skeleton3D, bone: int) -> float:
	return skeleton.to_global(skeleton.get_bone_global_pose(bone).origin).z


func _settle_animation() -> void:
	await create_timer(0.16).timeout


func _hands_outside_torso(skeleton: Skeleton3D) -> bool:
	if skeleton == null:
		return false
	var chest_index := skeleton.find_bone("spine_02")
	var left_arm_index := skeleton.find_bone("upperarm_l")
	var right_arm_index := skeleton.find_bone("upperarm_r")
	var left_hand_index := skeleton.find_bone("hand_l")
	var right_hand_index := skeleton.find_bone("hand_r")
	if chest_index < 0 or left_arm_index < 0 or right_arm_index < 0 \
		or left_hand_index < 0 or right_hand_index < 0:
		return false
	skeleton.force_update_all_bone_transforms()
	var chest_x := skeleton.get_bone_global_pose(chest_index).origin.x
	var left_arm_x := skeleton.get_bone_global_pose(left_arm_index).origin.x
	var right_arm_x := skeleton.get_bone_global_pose(right_arm_index).origin.x
	var left_hand_x := skeleton.get_bone_global_pose(left_hand_index).origin.x
	var right_hand_x := skeleton.get_bone_global_pose(right_hand_index).origin.x
	return absf(left_hand_x - chest_x) > absf(left_arm_x - chest_x) + 0.02 \
		and absf(right_hand_x - chest_x) > absf(right_arm_x - chest_x) + 0.02


func _animation_matches_source(source: Animation, local: Animation) -> bool:
	var local_track_index := 0
	for source_track_index in source.get_track_count():
		if _is_root_bone_track(source, source_track_index):
			continue
		if local_track_index >= local.get_track_count():
			return false
		if source.track_get_path(source_track_index) != local.track_get_path(local_track_index):
			return false
		if source.track_get_type(source_track_index) != local.track_get_type(local_track_index):
			return false
		if source.track_get_interpolation_type(source_track_index) != local.track_get_interpolation_type(local_track_index):
			return false
		if source.track_get_key_count(source_track_index) != local.track_get_key_count(local_track_index):
			return false
		for key_index in source.track_get_key_count(source_track_index):
			if not is_equal_approx(
				local.track_get_key_time(local_track_index, key_index),
				source.track_get_key_time(source_track_index, key_index)
			):
				return false
			if local.track_get_key_value(local_track_index, key_index) != source.track_get_key_value(source_track_index, key_index):
				return false
		local_track_index += 1
	return local_track_index == local.get_track_count()


func _is_root_bone_track(animation: Animation, track_index: int) -> bool:
	var path := animation.track_get_path(track_index)
	return path.get_name_count() >= 2 and path.get_subname_count() > 0 \
		and path.get_name(path.get_name_count() - 1) == "Skeleton3D" \
		and path.get_subname(0) == "root"


func _visible_forward_matches_motor(model: Node3D, character: Node3D) -> bool:
	var skeleton := model.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	if skeleton == null:
		return false
	var foot_index := skeleton.find_bone("foot_l")
	var toe_index := skeleton.find_bone("ball_l")
	if foot_index < 0 or toe_index < 0:
		return false
	var foot := skeleton.get_bone_global_rest(foot_index).origin
	var toe := skeleton.get_bone_global_rest(toe_index).origin
	var skeleton_forward := (toe - foot).slide(Vector3.UP).normalized()
	var world_forward := skeleton.global_basis * skeleton_forward
	return world_forward.dot(Vector3.FORWARD) > 0.95 \
		and (-character.global_basis.z).dot(Vector3.FORWARD) > 0.95


func _has_foot_bones(skeleton: Skeleton3D) -> bool:
	return skeleton.find_bone("foot_l") >= 0 and skeleton.find_bone("ball_l") >= 0 \
		and skeleton.find_bone("foot_r") >= 0 and skeleton.find_bone("ball_r") >= 0


func _has_materials(model: Node3D) -> bool:
	var material_count := 0
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			if mesh_instance.get_active_material(surface) != null:
				material_count += 1
	return material_count > 0


func _model_bottom_is_at_origin(model: Node3D) -> bool:
	var lowest_y := INF
	var model_inverse := model.global_transform.affine_inverse()
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var bounds := mesh_instance.get_aabb()
		var to_model := model_inverse * mesh_instance.global_transform
		for x in [bounds.position.x, bounds.position.x + bounds.size.x]:
			for y in [bounds.position.y, bounds.position.y + bounds.size.y]:
				for z in [bounds.position.z, bounds.position.z + bounds.size.z]:
					lowest_y = minf(lowest_y, (to_model * Vector3(x, y, z)).y)
	return is_finite(lowest_y) and absf(lowest_y) <= 0.12


func _root_track_count(clip: Animation) -> int:
	var count := 0
	for track_index in clip.get_track_count():
		var path := clip.track_get_path(track_index)
		if path.get_name_count() >= 2 and path.get_subname_count() > 0 \
			and path.get_name(path.get_name_count() - 1) == "Skeleton3D" \
			and path.get_subname(0) == "root":
			count += 1
	return count


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failed = true
	push_error("Chibi preset: " + message)
