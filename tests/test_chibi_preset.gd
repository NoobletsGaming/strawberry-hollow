extends "res://tests/sandboxed_test.gd"

const CHIBI_SCENE := "res://features/character/chibi.tscn"
const PRACTICE_RUN := "res://assets/characters/animations/practice/Run_Fwd.res"
const PLAYGROUND := preload("res://levels/character_playground/character_playground.tscn")
const EPSILON := 0.001
const NATIVE_CLIPS: Dictionary = {
	&"Idle": &"Anim_Chibi_Idle",
	&"Jump_Start": &"Anim_Chibi_JumpStart",
	&"Jump": &"Anim_Chibi_FallLoop",
	&"Jump_Land": &"Anim_Chibi_LandSoft",
	&"Slide": &"Anim_Chibi_Slide",
	&"LandRoll": &"Anim_Chibi_LandRoll",
}
const GAITS: Array[StringName] = [&"Walk", &"Jog", &"Run"]
const DIRECTION_RING: Array[StringName] = [
	&"Fwd", &"FR", &"Right", &"BR", &"Back", &"BL", &"Left", &"FL",
]
const DIRECTIONS: Dictionary = {
	&"Fwd": Vector2(0.0, 1.0),
	&"Back": Vector2(0.0, -1.0),
	&"Left": Vector2(-1.0, 0.0),
	&"Right": Vector2(1.0, 0.0),
	&"FL": Vector2(-0.7071068, 0.7071068),
	&"FR": Vector2(0.7071068, 0.7071068),
	&"BL": Vector2(-0.7071068, -0.7071068),
	&"BR": Vector2(0.7071068, -0.7071068),
}
const DIRECTION_SPACES: Dictionary = {
	&"Walk": &"WalkDirections",
	&"Jog": &"JogDirections",
	&"Run": &"RunDirections",
}
const SWIM_CLIPS: Dictionary = {
	&"Swim_Fwd": &"ual", &"Swim_Idle": &"ual",
	&"SurfaceSwim": &"native", &"TreadWater": &"native",
}
const EXPECTED_LOCAL_CLIP_COUNT := 51 # 24 gait loops, 6 base clips, 8 accents, and 13 optional pose clips (incl. LedgeHang).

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
	_check(
		local_library.get_animation_list().size() == EXPECTED_LOCAL_CLIP_COUNT,
		"preset mounts its base, directional, and transient clips"
	)
	_check(presenter.clip_overrides.is_empty(), "preset keeps its optional clip overrides empty by default")
	for local_name: StringName in SWIM_CLIPS:
		var swim_clip := local_library.get_animation(local_name)
		_check(swim_clip != null, "swim clip %s is mounted" % local_name)
		_check(presenter._clip_sources.get(local_name) == SWIM_CLIPS[local_name], "swim clip %s uses its expected source" % local_name)
		if swim_clip != null:
			_check(swim_clip.loop_mode == Animation.LOOP_LINEAR, "swim clip %s loops" % local_name)
			_check(_root_track_count(swim_clip) == 0, "swim clip %s leaves root movement to the motor" % local_name)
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
		var should_loop := local_name in [&"Idle", &"Jump", &"Slide"]
		_check(
			(local_clip.loop_mode != Animation.LOOP_NONE) == should_loop,
			"local clip %s has the expected loop mode" % local_name
		)
	_check(presenter._clip_sources.get(&"Walk_Fwd") == &"practice", "practice clips override UAL aliases")
	_check(presenter._clip_sources.get(&"Jog_Fwd") == &"ual", "the UAL library supplies a missing forward jog")
	_check(presenter._clip_sources.get(&"Run_Fwd") == &"practice", "the authored forward run takes priority")
	var authored_run := ResourceLoader.load(PRACTICE_RUN) as Animation
	var local_run := local_library.get_animation(&"Run_Fwd")
	_check(authored_run != null and local_run != null, "the authored forward run mounts")
	if authored_run != null and local_run != null:
		_check(local_run != authored_run, "the authored forward run is copied before mounting")
		_check(_animation_matches_source(authored_run, local_run), "the forward run preserves its authored track data")
		_check(local_run.loop_mode == Animation.LOOP_LINEAR, "the authored forward run loops")
		_check(is_equal_approx(local_run.length, 0.4), "the forward run preserves its 400 ms authored cycle")
		_check(_root_track_count(local_run) == 0, "the authored forward run leaves root movement to the motor")
	var ual_library := ResourceLoader.load("res://assets/characters/animations/chibi_ual_library.tres") as AnimationLibrary
	_check(ual_library != null, "the checked-in UAL animation library is available")
	for gait: StringName in GAITS:
		for suffix: StringName in DIRECTIONS:
			var local_name := StringName(String(gait) + "_" + String(suffix))
			_check(local_library.has_animation(local_name), "%s directional clip resolves" % local_name)
	_check(local_library.has_animation(&"Brake_L"), "practice braking actions are mounted")
	_check(local_library.has_animation(&"Push_R"), "practice push actions are mounted")
	_check(local_library.has_animation(&"Plant_L"), "practice foot-plant actions are mounted")
	_check(local_library.has_animation(&"Pivot_Left"), "UAL pivot actions are mounted")
	_check(
		local_library.get_animation(&"Walk_Fwd") != local_library.get_animation(&"Jog_Fwd"),
		"walk and jog use independent local clips"
	)
	await _settle_animation(character, ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	_check(_hands_outside_torso(skeleton), "native idle holds both hands outside the torso")

	var source_run := player.get_animation(&"Anim_Chibi_Run")
	_check(source_run != null, "model exposes its native run clip")
	if source_run == null:
		quit(1)
		return
	var source_run_length := source_run.length
	var default_walk_length := local_library.get_animation(&"Walk_Fwd").length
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
	_check(second_presenter._clip_sources.get(&"Walk_Fwd") == &"custom", "custom override outranks the practice clip")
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
		is_equal_approx(local_library.get_animation(&"Walk_Fwd").length, default_walk_length),
		"custom walk override does not alter the first preset instance"
	)
	_check(
		second_library.get_animation(&"Jog_Fwd") != local_library.get_animation(&"Jog_Fwd"),
		"local animation copies are isolated between preset instances"
	)
	second_character.queue_free()

	var fallback_character := packed.instantiate() as ShCharacter3D
	var fallback_presenter := fallback_character.get_node("AnimationPresenter") as ChibiAnimationPresenter
	fallback_presenter.use_ual_library = false
	fallback_character.set_physics_process(false)
	root.add_child(fallback_character)
	await process_frame
	await process_frame
	var fallback_model := fallback_character.get_node("VisualPivot/ChibiModel") as Node3D
	var fallback_player := fallback_model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var fallback_library := fallback_player.get_animation_library(&"chibi")
	_check(fallback_library != null, "preset loads when the optional UAL library is disabled")
	if fallback_library != null:
		_check(
			fallback_presenter._clip_sources.get(&"Jog_Back") == &"practice",
			"a missing UAL jog direction falls back to the matching walk direction"
		)
		var fallback_walk := fallback_library.get_animation(&"Walk_Back")
		var fallback_jog := fallback_library.get_animation(&"Jog_Back")
		_check(fallback_walk != null and fallback_jog != null, "fallback gait clips remain mounted")
		if fallback_walk != null and fallback_jog != null:
			_check(
				_animation_matches_source(fallback_walk, fallback_jog),
				"the missing jog direction keeps its fallback clip data"
			)
		_check(not fallback_library.has_animation(&"Pivot_Left"), "missing optional UAL pivots are skipped cleanly")
		var fallback_tree := fallback_character.get_node("AnimationTree") as AnimationTree
		var fallback_graph := fallback_tree.tree_root as AnimationNodeStateMachine
		_check(fallback_graph != null and not fallback_graph.has_node(&"Pivot_Left"), "missing pivot clips do not create dead action states")
	fallback_character.queue_free()

	var graph := animation_tree.tree_root as AnimationNodeStateMachine
	_check(graph != null, "preset uses a native state machine animation graph")
	if graph == null:
		quit(1)
		return
	var locomotion := graph.get_node(&"Locomotion") as AnimationNodeBlendTree
	_check(locomotion != null, "grounded locomotion uses a blend tree")
	if locomotion != null:
		for gait: StringName in GAITS:
			_check_direction_space(locomotion, gait)
		var run_space := locomotion.get_node(&"RunDirections") as AnimationNodeBlendSpace2D
		var forward_run_node := _find_direction_node(run_space, &"Run_Fwd")
		_check(
			forward_run_node != null and forward_run_node.play_mode == AnimationNodeAnimation.PLAY_MODE_FORWARD,
			"the authored run plays forward"
		)
		_check(locomotion.get_node(&"Phase") is AnimationNodeTimeSeek, "a shared phase seek keeps gait cycles synchronized")

	_check_stride(character, animation_tree, presenter, skeleton)
	var playback := animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	_check(playback != null, "preset state machine playback is live")
	if playback == null:
		quit(1)
		return
	await _settle_animation(character, ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/IdleBlend/blend_amount")), 0.0), "stationary motion selects idle")
	await _settle_animation(character, _snapshot_for_direction(1.8, Vector2(0.0, 1.0)))
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/WalkJog/blend_amount")), 0.0), "walk speed selects the walk gait")
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/IdleBlend/blend_amount")), 1.0), "walking fades fully out of idle")
	await _settle_animation(character, _snapshot_for_direction(2.5, Vector2(0.0, 1.0)), 60)
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/WalkJog/blend_amount")), 0.5), "intermediate speed blends walk and jog")
	await _settle_animation(character, _snapshot_for_direction(3.2, Vector2(0.0, 1.0)), 60)
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/WalkJog/blend_amount")), 1.0), "jog speed selects the jog gait")
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/JogRun/blend_amount")), 0.0), "jog speed stays below the run blend")
	await _settle_animation(character, _snapshot_for_direction(4.8, Vector2(0.0, 1.0)), 60)
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/JogRun/blend_amount")), 1.0), "run speed selects the run gait")
	character.motion_updated.emit(_snapshot_for_direction(6.0, Vector2(0.0, 1.0)))
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/JogRun/blend_amount")), 1.0), "resolved speed clamps at the run gait")
	_check_continuous_locomotion(character, animation_tree, presenter, playback)
	_check_brake_settle(character, animation_tree, playback)
	_check_cut_accents_and_push(character, presenter, playback)
	await _settle_animation(character, ShCharacterSnapshot.new(true, 2.4, 0.0, Vector3.FORWARD, false, true, false))
	_check(playback.get_current_node() == &"Slide", "active slide snapshot selects the embedded slide")
	await _settle_animation(character, ShCharacterSnapshot.new(true, 1.8, 0.0, Vector3.FORWARD))
	_check(playback.get_current_node() == &"Locomotion", "slide release interrupts the slide pose")
	var takeoff_gait_speed := presenter._gait_speed
	var takeoff_walk_jog := float(animation_tree.get("parameters/Locomotion/WalkJog/blend_amount"))
	character.motion_updated.emit(ShCharacterSnapshot.new(
		false, 3.2, 5.2, Vector3.FORWARD, false, false, false,
		Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, 0.0, 0.0, true
	))
	_check(is_equal_approx(presenter._gait_speed, takeoff_gait_speed), "takeoff retains outgoing gait speed")
	_check(is_equal_approx(float(animation_tree.get("parameters/Locomotion/WalkJog/blend_amount")), takeoff_walk_jog), "takeoff retains outgoing gait blend")
	await _settle_animation(character, ShCharacterSnapshot.new(false, 0.0, 5.5, Vector3.FORWARD))
	_check(playback.get_current_node() == &"JumpStart", "rising motion selects the jump start clip")
	await _settle_animation(character, ShCharacterSnapshot.new(false, 0.0, -0.5, Vector3.FORWARD))
	_check(playback.get_current_node() == &"Fall", "falling motion selects the looped fall clip")
	await _settle_animation(character, ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	_check(playback.get_current_node() == &"Land", "ground contact selects the landing clip")
	await _settle_animation(character, ShCharacterSnapshot.new(true, 4.8, 0.0, Vector3.FORWARD))
	_check(playback.get_current_node() == &"Locomotion", "resolved movement interrupts the landing clip")
	await _settle_animation(character, ShCharacterSnapshot.new(false, 0.0, -0.5, Vector3.FORWARD))
	_check(playback.get_current_node() == &"Fall", "landing timer fixture starts from a fall")
	await _settle_animation(character, ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD, false, false, true))
	_check(playback.get_current_node() == &"LandRoll", "rolling snapshot selects the embedded landing roll")
	await _settle_animation(character, ShCharacterSnapshot.new(true, 4.8, 0.0, Vector3.FORWARD))
	_check(playback.get_current_node() == &"Locomotion", "end of bounded roll returns to resolved movement")
	await _settle_animation(character, ShCharacterSnapshot.new(false, 0.0, -0.5, Vector3.FORWARD))
	_check(playback.get_current_node() == &"Fall", "landing timer fixture starts from a fall")
	await _settle_animation(character, ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	_check(playback.get_current_node() == &"Land", "stationary contact selects soft landing")
	await _settle_animation(character, ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD), 32)
	_check(playback.get_current_node() == &"Locomotion", "stationary landing exits after its short timeout")
	await _settle_animation(character, ShCharacterSnapshot.new(false, 0.0, -0.5, Vector3.FORWARD))
	_check(playback.get_current_node() == &"Fall", "reset fixture starts from a fall")
	await _settle_animation(character, ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD, false, false, true))
	_check(playback.get_current_node() == &"LandRoll", "reset fixture is playing landing roll")
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _settle_animation(character, ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	_check(character.snapshot().was_reset, "motor publishes the reset marker")
	_check(playback.get_current_node() == &"Locomotion", "reset immediately clears the landing roll pose")
	_check(is_zero_approx(presenter._stride_state.phase), "reset clears the synchronized stride phase")
	_check_gait_blends(presenter, animation_tree)
	character.queue_free()
	await process_frame
	await _check_player_lateral_facing()

	print("Chibi preset check complete.")
	quit(1 if _failed else 0)


func _check_gait_blends(presenter: ChibiAnimationPresenter, tree: AnimationTree) -> void:
	const WALK_JOG := "parameters/Locomotion/WalkJog/blend_amount"
	const JOG_RUN := "parameters/Locomotion/JogRun/blend_amount"
	const IDLE := "parameters/Locomotion/IdleBlend/blend_amount"
	presenter._set_locomotion_parameters(1.8)
	for speed: float in [3.2, 4.8, 3.2, 1.8]:
		var previous_walk: float = tree.get(WALK_JOG)
		var previous_run: float = tree.get(JOG_RUN)
		presenter._set_locomotion_parameters(speed, 1.0 / 60.0)
		_check(
			absf(float(tree.get(WALK_JOG)) - previous_walk) < 0.25
				and absf(float(tree.get(JOG_RUN)) - previous_run) < 0.25,
			"gait transition toward %.1f eases on the first tick" % speed
		)
		for _tick in 60:
			presenter._set_locomotion_parameters(speed, 1.0 / 60.0)
		_check(
			absf(presenter._gait_speed - speed) < 0.001,
			"gait presentation settles at %.1f" % speed
		)
	presenter._set_locomotion_parameters(0.0, 1.0 / 60.0)
	_check(is_zero_approx(float(tree.get(IDLE))), "stopping retains the immediate idle path")
	var previous_direction := presenter._display_direction
	presenter._display_direction = Vector2.DOWN
	for speed: float in [1.8, 3.2, 4.8]:
		presenter._set_locomotion_parameters(speed)
		_check(is_zero_approx(presenter._forward_gait_clearance()), "authored gait has no clearance correction")
	presenter._set_locomotion_parameters(2.5)
	_check(is_equal_approx(presenter._forward_gait_clearance(), 0.026), "walk and jog midpoint clearance")
	presenter._set_locomotion_parameters(4.0)
	_check(is_equal_approx(presenter._forward_gait_clearance(), 0.032), "jog and run midpoint clearance")
	presenter._display_direction = Vector2.RIGHT
	_check(is_zero_approx(presenter._forward_gait_clearance()), "side travel has no forward clearance correction")
	presenter._display_direction = previous_direction


func _check_stride(
	character: ShCharacter3D,
	tree: AnimationTree,
	presenter: ChibiAnimationPresenter,
	skeleton: Skeleton3D
) -> void:
	const CYCLE_DISTANCES := [1.35, 1.68, 1.92]
	var previous_mode := tree.callback_mode_process
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	character.reset_to(Transform3D.IDENTITY)
	tree.advance(0.0)
	var left := skeleton.find_bone("ball_l")
	var right := skeleton.find_bone("ball_r")
	_check(left >= 0 and right >= 0, "left and right toe contacts can be sampled")
	var travel_snapshot := ShCharacterSnapshot.new(
		true, 1.8, 0.0, Vector3.FORWARD, false, false, false,
		Vector2(0.0, 0.135), Vector2(0.0, 1.8), Vector2(0.0, 1.0)
	)
	character.motion_updated.emit(travel_snapshot)
	_check(is_equal_approx(presenter._stride_state.phase, 0.1), "resolved travel advances phase by its measured cycle distance")
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	_check(is_equal_approx(presenter._stride_state.phase, 0.1), "idle holds the last grounded stride phase")
	character.motion_updated.emit(ShCharacterSnapshot.new(
		true, 4.8, 0.0, Vector3.FORWARD, false, false, false,
		Vector2(0.0, 0.192), Vector2(0.0, 4.8), Vector2(0.0, 1.0)
	))
	_check(is_equal_approx(presenter._stride_state.phase, 0.2), "the forward run advances one cycle per 1.92 m")

	# Sample the loaded part of each clip's left and right contact.
	for gait_index in CYCLE_DISTANCES.size():
		var speed: float = [1.8, 3.2, 4.8][gait_index]
		var cycle_distance: float = CYCLE_DISTANCES[gait_index]
		var loaded_offset := 3.0 / 32.0 if GAITS[gait_index] == &"Run" else 0.0
		# Let push-off, braking and their crossfades finish before sampling the loop.
		var settled := _snapshot_for_direction(speed, Vector2(0.0, 1.0))
		for tick in 60:
			character.motion_updated.emit(settled)
		for contact: float in [0.0, 0.5]:
			var bone := left if is_zero_approx(contact) else right
			var loaded_phase := contact + loaded_offset
			var before_phase := fposmod(loaded_phase - 1.0 / 32.0, 1.0)
			tree.set("parameters/Locomotion/Phase/seek_request", before_phase)
			tree.advance(0.0)
			var before := _toe_position(skeleton, bone)
			tree.set("parameters/Locomotion/Phase/seek_request", loaded_phase + 1.0 / 32.0)
			tree.advance(0.0)
			var after := _toe_position(skeleton, bone)
			var expected := cycle_distance * 2.0 / 32.0
			var toe_progress := (after - before).dot(-Vector3.FORWARD)
			_check(
				absf(toe_progress - expected) < 0.013,
				"%s %.1f m/s planted toe stays within 13 mm over contact" % [GAITS[gait_index], speed]
			)
			tree.set("parameters/Locomotion/Phase/seek_request", -1.0)
			tree.advance(0.0)

	tree.callback_mode_process = previous_mode
	character.reset_to(Transform3D.IDENTITY)


func _check_continuous_locomotion(
	character: ShCharacter3D,
	tree: AnimationTree,
	presenter: ChibiAnimationPresenter,
	playback: AnimationNodeStateMachinePlayback
) -> void:
	const DIRECTION_SETTLE_TICKS := 64
	const DIRECTION_ROUNDS := 2
	var phase_monotonic := true
	var direction_did_not_snap := true
	var saw_intermediate_direction := false
	var locomotion_kept_playing := true
	var last_total := presenter._stride_state.phase_total

	for gait_index in GAITS.size():
		var gait: StringName = GAITS[gait_index]
		var speed: float = [1.8, 3.2, 4.8][gait_index]
		var parameter_path := "parameters/Locomotion/%s/blend_position" % String(DIRECTION_SPACES[gait])
		# Establish a settled forward heading before testing changes around the ring.
		for _tick in DIRECTION_SETTLE_TICKS:
			character.motion_updated.emit(_moving_snapshot(speed, DIRECTIONS[&"Fwd"]))
			var warm_total: float = presenter._stride_state.phase_total
			phase_monotonic = phase_monotonic and warm_total + EPSILON >= last_total
			last_total = warm_total
			locomotion_kept_playing = locomotion_kept_playing \
				and playback.get_current_node() == &"Locomotion"
		var settled_forward: Vector2 = tree.get(parameter_path)
		_check(
			settled_forward.distance_to(DIRECTIONS[&"Fwd"]) < 0.05,
			"%s forward heading settles before the redirected gait" % gait
		)

		for _round in DIRECTION_ROUNDS:
			for suffix: StringName in DIRECTION_RING:
				var target: Vector2 = DIRECTIONS[suffix]
				var previous_blend: Vector2 = tree.get(parameter_path)
				if previous_blend.is_equal_approx(target):
					continue  # The first ring starts on the warm-up heading.
				character.motion_updated.emit(_moving_snapshot(speed, target))
				var first_blend: Vector2 = tree.get(parameter_path)
				direction_did_not_snap = direction_did_not_snap \
					and first_blend.distance_to(previous_blend) < 0.15 \
					and first_blend.distance_to(target) > 0.15
				var first_total: float = presenter._stride_state.phase_total
				phase_monotonic = phase_monotonic and first_total + EPSILON >= last_total
				last_total = first_total
				if first_blend.distance_to(previous_blend) > 0.01 \
					and first_blend.distance_to(target) > 0.01:
					saw_intermediate_direction = true
				locomotion_kept_playing = locomotion_kept_playing \
					and playback.get_current_node() == &"Locomotion"
				for _tick in range(1, DIRECTION_SETTLE_TICKS):
					character.motion_updated.emit(_moving_snapshot(speed, target))
					var blend: Vector2 = tree.get(parameter_path)
					if blend.distance_to(previous_blend) > 0.01 and blend.distance_to(target) > 0.01:
						saw_intermediate_direction = true
					var total: float = presenter._stride_state.phase_total
					phase_monotonic = phase_monotonic and total + EPSILON >= last_total
					last_total = total
					locomotion_kept_playing = locomotion_kept_playing \
						and playback.get_current_node() == &"Locomotion"
				var settled_blend: Vector2 = tree.get(parameter_path)
				_check(
					settled_blend.distance_to(target) < 0.08,
					"%s %s redirect blends toward its selected direction" % [gait, suffix]
				)

	_check(phase_monotonic, "grounded stride phase stays continuous through repeated redirects")
	_check(
		direction_did_not_snap,
		"direction redirects preserve the displayed heading until support-phase blending starts"
	)
	_check(
		saw_intermediate_direction,
		"redirected direction blends pass through intermediate headings"
	)
	_check(
		locomotion_kept_playing,
		"moving walk, jog, and run redirects stay in Locomotion without Plant or Pivot takeover"
	)
	_check(
		is_equal_approx(
			presenter._stride_state.phase,
			fposmod(presenter._stride_state.phase_total, 1.0)
		),
		"normalized foot phase remains derived from continuous gait time"
	)

	# Turning the body while walking keeps the same local forward stride alive.
	for _tick in DIRECTION_SETTLE_TICKS:
		character.motion_updated.emit(_moving_snapshot(1.8, DIRECTIONS[&"Fwd"]))
	var turn_start_total: float = presenter._stride_state.phase_total
	var cumulative_yaw := 0.0
	var turn_kept_locomotion := true
	const TURN_STEP := 0.09
	for _tick in 14:
		cumulative_yaw += TURN_STEP
		var facing := Vector3.FORWARD.rotated(Vector3.UP, cumulative_yaw)
		character.motion_updated.emit(_moving_snapshot(1.8, DIRECTIONS[&"Fwd"], facing, TURN_STEP))
		turn_kept_locomotion = turn_kept_locomotion \
			and playback.get_current_node() == &"Locomotion"
	_check(cumulative_yaw > deg_to_rad(66.0), "moving walk turn sustains beyond 66 degrees of body rotation")
	_check(turn_kept_locomotion, "a moving walk-speed body turn stays in Locomotion")
	_check(
		presenter._stride_state.phase_total > turn_start_total,
		"walking foot phase keeps advancing while the body turns"
	)

	# A short blocked stop holds contact phase; restart resumes that same gait.
	var stopped_total: float = presenter._stride_state.phase_total
	var stopped_phase: float = presenter._stride_state.phase
	for _tick in 4:
		character.motion_updated.emit(_snapshot_for_direction(0.0, DIRECTIONS[&"Fwd"]))
	_check(
		is_equal_approx(presenter._stride_state.phase_total, stopped_total)
			and is_equal_approx(presenter._stride_state.phase, stopped_phase),
		"blocked stationary ticks hold the current foot contact phase"
	)
	for _tick in 20:
		character.motion_updated.emit(_moving_snapshot(1.8, DIRECTIONS[&"Right"]))
		var total: float = presenter._stride_state.phase_total
		phase_monotonic = phase_monotonic and total + EPSILON >= last_total
		last_total = total
	_check(
		presenter._stride_state.phase_total > stopped_total,
		"quick restart resumes advancing from the held stride phase"
	)
	_check(
		is_equal_approx(
			presenter._stride_state.phase,
			fposmod(presenter._stride_state.phase_total, 1.0)
		),
		"quick restart keeps normalized contact phase aligned"
	)
	_check(playback.get_current_node() == &"Locomotion", "quick restart returns to the moving gait")


func _check_brake_settle(
	character: ShCharacter3D, tree: AnimationTree, playback: AnimationNodeStateMachinePlayback
) -> void:
	const FORWARD := Vector2(0.0, 1.0)
	const BLEND_PATH := "parameters/Locomotion/IdleBlend/blend_amount"
	character.reset_to(Transform3D.IDENTITY)
	for _tick in 20:
		character.motion_updated.emit(_moving_snapshot(1.8, FORWARD))
	character.motion_updated.emit(ShCharacterSnapshot.new(
		true, 1.2, 0.0, Vector3.FORWARD, false, false, false, FORWARD * 1.2 / 60.0, FORWARD * 1.2
	))
	var release_weight := float(tree.get(BLEND_PATH))
	character.motion_updated.emit(ShCharacterSnapshot.new(
		true, 0.6, 0.0, Vector3.FORWARD, false, false, false, FORWARD * 0.6 / 60.0, FORWARD * 0.6
	))
	var settling_weight := float(tree.get(BLEND_PATH))
	_check(
		release_weight > settling_weight and settling_weight > 0.0,
		"release eases the gait toward idle over successive ticks"
	)
	for _tick in 20:
		character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	_check(is_zero_approx(float(tree.get(BLEND_PATH))), "stopped gait settles into idle")

	for _tick in 20:
		character.motion_updated.emit(_moving_snapshot(1.8, FORWARD))
	character.motion_updated.emit(ShCharacterSnapshot.new(
		true, 1.2, 0.0, Vector3.FORWARD, false, false, false, FORWARD * 1.2 / 60.0, FORWARD * 1.2
	))
	character.motion_updated.emit(ShCharacterSnapshot.new(
		true, 0.6, 0.0, Vector3.FORWARD, false, false, false, FORWARD * 0.6 / 60.0, FORWARD * 0.6
	))
	character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
	for _tick in 12:
		character.motion_updated.emit(_moving_snapshot(1.8, FORWARD))
	_check(
		float(tree.get(BLEND_PATH)) > 0.99 and playback.get_current_node() == &"Locomotion",
		"renewed input resumes the gait during brake recovery"
	)


func _check_cut_accents_and_push(
	character: ShCharacter3D,
	presenter: ChibiAnimationPresenter,
	playback: AnimationNodeStateMachinePlayback
) -> void:
	const FORWARD := Vector2(0.0, 1.0)
	const BACKWARD := Vector2(0.0, -1.0)
	const RIGHT := Vector2(1.0, 0.0)
	const SUPPORT_CASES: Array[Dictionary] = [
		{"ticks": 46, "side": &"L"},
		{"ticks": 68, "side": &"R"},
	]
	var phase_monotonic := true
	var last_total: float = presenter._stride_state.phase_total

	for support_case: Dictionary in SUPPORT_CASES:
		var side: StringName = support_case["side"]
		character.reset_to(Transform3D.IDENTITY)
		last_total = presenter._stride_state.phase_total
		for _tick in int(support_case["ticks"]):
			character.motion_updated.emit(_moving_snapshot(1.8, FORWARD))
		var support_value: float = presenter._stride_state.support
		_check(
			(support_value < -0.01 if side == &"L" else support_value > 0.01),
			"cut fixture reaches %s-foot support" % side
		)
		var before_cut: float = presenter._stride_state.phase_total
		var expected_serial: int = presenter.cut_accent_serial + 1
		character.motion_updated.emit(_moving_snapshot(1.8, BACKWARD))
		_check(presenter.cut_accent_serial == expected_serial, "%s cut starts one overlay sequence" % side)
		_check(presenter.cut_accent_side == side, "%s cut selects the planted support foot" % side)
		_check(presenter.cut_accent_stage == &"plant", "%s cut begins with its plant accent" % side)
		_check(playback.get_current_node() == &"Locomotion", "%s cut overlay keeps the gait state active" % side)
		var total: float = presenter._stride_state.phase_total
		phase_monotonic = phase_monotonic and total > before_cut and total + EPSILON >= last_total
		last_total = total

		var max_plant := 0.0
		var max_push := 0.0
		var plant_path := "parameters/Locomotion/CutPlant%sBlend/blend_amount" % side
		var push_path := "parameters/Locomotion/CutPush%sBlend/blend_amount" % side
		# Hold the new direction through Plant, Push, and the end of the overlay.
		for _tick in 8:
			character.motion_updated.emit(_moving_snapshot(1.8, BACKWARD))
			max_plant = maxf(max_plant, float(presenter.animation_tree.get(plant_path)))
			max_push = maxf(max_push, float(presenter.animation_tree.get(push_path)))
			total = presenter._stride_state.phase_total
			phase_monotonic = phase_monotonic and total + EPSILON >= last_total
			last_total = total
			_check(playback.get_current_node() == &"Locomotion", "cut accent never takes over the gait state")
		_check(presenter.cut_accent_stage == &"push", "%s cut blends from plant into push" % side)
		_check(presenter.cut_accent_serial == expected_serial, "held cut input does not retrigger its accent")
		for _tick in 22:
			character.motion_updated.emit(_moving_snapshot(1.8, BACKWARD))
			max_plant = maxf(max_plant, float(presenter.animation_tree.get(plant_path)))
			max_push = maxf(max_push, float(presenter.animation_tree.get(push_path)))
			total = presenter._stride_state.phase_total
			phase_monotonic = phase_monotonic and total + EPSILON >= last_total
			last_total = total
			_check(playback.get_current_node() == &"Locomotion", "sustained cut input keeps Locomotion active")
		_check(max_plant > 0.4 and max_plant < 1.0 and max_push > 0.2 and max_push < 1.0,
			"%s cut layers both poses while retaining the underlying stride" % side)
		_check(is_zero_approx(float(presenter.animation_tree.get(plant_path)))
			and is_zero_approx(float(presenter.animation_tree.get(push_path))),
			"both pose weights return to zero after the cut")
		_check(presenter.cut_accent_stage.is_empty(), "%s cut overlay ends under sustained input" % side)
		_check(presenter.cut_accent_serial == expected_serial, "sustained direction does not repeat the cut overlay")

		# A later sharp redirect after the cooldown starts a fresh cut accent.
		var interrupt_serial: int = presenter.cut_accent_serial + 1
		var before_interrupt: float = presenter._stride_state.phase_total
		character.motion_updated.emit(_moving_snapshot(1.8, RIGHT))
		_check(presenter.cut_accent_serial == interrupt_serial, "a later sharp redirect starts a fresh accent")
		_check(presenter.cut_accent_stage == &"plant", "the new sharp turn interrupts the old cut sequence")
		_check(playback.get_current_node() == &"Locomotion", "a fresh cut still leaves the gait in Locomotion")
		total = presenter._stride_state.phase_total
		phase_monotonic = phase_monotonic and total > before_interrupt and total + EPSILON >= last_total
		last_total = total
		for _tick in 22:
			character.motion_updated.emit(_moving_snapshot(1.8, RIGHT))
			total = presenter._stride_state.phase_total
			phase_monotonic = phase_monotonic and total + EPSILON >= last_total
			last_total = total
		_check(presenter.cut_accent_stage.is_empty(), "interrupted cut accents clear after their short blend")

	# A second redirect at peak plant releases the sampled pose over several
	# ticks, while the new input is accepted immediately.
	for reset_during_release: bool in [false, true]:
		character.reset_to(Transform3D.IDENTITY)
		for _tick in 46:
			character.motion_updated.emit(_moving_snapshot(1.8, FORWARD))
		character.motion_updated.emit(_moving_snapshot(1.8, BACKWARD))
		for _tick in 3:
			character.motion_updated.emit(_moving_snapshot(1.8, BACKWARD))
		var release_side := presenter.cut_accent_side
		var release_path := "parameters/Locomotion/CutPlant%sBlend/blend_amount" % release_side
		var before_release := float(presenter.animation_tree.get(release_path))
		_check(before_release > 0.2, "interrupted cut reaches a visible plant")
		character.motion_updated.emit(_moving_snapshot(1.8, RIGHT))
		_check(presenter.cut_accent_stage.is_empty(), "redirect clears the active cut immediately")
		_check(is_equal_approx(float(presenter.animation_tree.get(release_path)), before_release),
			"redirect retains the outgoing plant on the interruption tick")
		if reset_during_release:
			character.reset_to(Transform3D.IDENTITY)
			_check(is_zero_approx(float(presenter.animation_tree.get(release_path)))
				and presenter._cut_release_weights.is_empty(), "reset clears outgoing cut weights")
		else:
			character.motion_updated.emit(_moving_snapshot(1.8, RIGHT))
			var fading := float(presenter.animation_tree.get(release_path))
			_check(fading > 0.0 and fading < before_release, "outgoing plant fades on the next tick")
			for _tick in 5:
				character.motion_updated.emit(_moving_snapshot(1.8, RIGHT))
			_check(is_zero_approx(float(presenter.animation_tree.get(release_path)))
				and presenter._cut_release_weights.is_empty(), "outgoing plant fully releases")

	_check(phase_monotonic, "cut accents and sustained turns never reset continuous foot phase")
	_check(
		is_equal_approx(
			presenter._stride_state.phase,
			fposmod(presenter._stride_state.phase_total, 1.0)
		),
		"cut and push accents preserve normalized contact phase"
	)

	# Full-body Push is reserved for forward starts after an intent-free rest.
	for support_case: Dictionary in SUPPORT_CASES:
		var side: StringName = support_case["side"]
		character.reset_to(Transform3D.IDENTITY)
		last_total = presenter._stride_state.phase_total
		for _tick in int(support_case["ticks"]):
			character.motion_updated.emit(_moving_snapshot(1.8, FORWARD))
			var total: float = presenter._stride_state.phase_total
			phase_monotonic = phase_monotonic and total + EPSILON >= last_total
			last_total = total
		for _tick in 24:
			character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
			var rest_total: float = presenter._stride_state.phase_total
			phase_monotonic = phase_monotonic and rest_total + EPSILON >= last_total
			last_total = rest_total
		var phase_before_push: float = presenter._stride_state.phase_total
		character.motion_updated.emit(_moving_snapshot(1.8, FORWARD))
		var expected_push := StringName("Push_" + String(side))
		_check(playback.get_current_node() == expected_push, "rested forward start selects %s" % expected_push)
		var total: float = presenter._stride_state.phase_total
		phase_monotonic = phase_monotonic and total > phase_before_push and total + EPSILON >= last_total
		last_total = total
		var push_serial: int = presenter.cut_accent_serial
		var interrupted_total: float = presenter._stride_state.phase_total
		character.motion_updated.emit(_moving_snapshot(1.8, BACKWARD))
		_check(playback.get_current_node() == &"Locomotion", "a sharp turn interrupts full-body %s" % expected_push)
		_check(presenter.cut_accent_stage == &"plant", "the interrupting sharp turn starts its plant overlay")
		_check(presenter.cut_accent_serial == push_serial + 1, "the interrupted Push hands off to one cut accent")
		_check(
			presenter._stride_state.phase_total > interrupted_total
				and presenter._stride_state.phase_total > phase_before_push,
			"interrupted Push keeps advancing the same gait phase"
		)
		total = presenter._stride_state.phase_total
		phase_monotonic = phase_monotonic and total > interrupted_total and total + EPSILON >= last_total
		last_total = total
		for _tick in 24:
			character.motion_updated.emit(_moving_snapshot(1.8, BACKWARD))
			total = presenter._stride_state.phase_total
			phase_monotonic = phase_monotonic and total + EPSILON >= last_total
			last_total = total
			_check(playback.get_current_node() == &"Locomotion", "interrupted Push does not take the gait over again")
		_check(presenter.cut_accent_serial == push_serial + 1, "held post-Push turn does not retrigger its overlay")

	for start_direction: Vector2 in [RIGHT, BACKWARD]:
		character.reset_to(Transform3D.IDENTITY)
		for _tick in 20:
			character.motion_updated.emit(ShCharacterSnapshot.new(true, 0.0, 0.0, Vector3.FORWARD))
		character.motion_updated.emit(_moving_snapshot(1.8, start_direction))
		_check(
			playback.get_current_node() == &"Locomotion",
			"rested lateral and backward starts skip full-body Push"
		)

	_check(phase_monotonic, "push and cut fixtures preserve the prior phase sequence")


func _check_player_lateral_facing() -> void:
	var playground := PLAYGROUND.instantiate()
	var player := playground.get_node("Player") as ChibiPlayer
	player.capture_pointer_on_ready = false
	root.add_child(playground)
	await process_frame
	await physics_frame

	var presenter := player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var tree := presenter.animation_tree
	var pivot := player.chibi.get_node("VisualPivot") as Node3D
	var initial_front := pivot.global_basis.z.normalized()
	var camera_yaw := player.camera_arm.global_rotation.y
	player.set_touch_move(Vector2.RIGHT)
	await physics_frame

	var first_state := player.chibi.snapshot()
	var first_velocity := _world_velocity(player.chibi, first_state)
	var first_front := pivot.global_basis.z.normalized()
	_check(first_velocity.length() > 0.05, "lateral input resolves travel on its first physics tick")
	_check(
		first_front.dot(first_velocity.normalized()) > initial_front.dot(first_velocity.normalized()) + 0.1,
		"the visible body starts turning toward lateral travel immediately"
	)
	for gait: StringName in GAITS:
		var path := "parameters/Locomotion/%s/blend_position" % String(DIRECTION_SPACES[gait])
		var blend_position: Vector2 = tree.get(path)
		_check(
			blend_position.distance_to(DIRECTIONS[&"Fwd"]) < 0.02,
			"wrapper lateral input uses the forward %s gait" % gait
		)

	for _tick in 7:
		await physics_frame
	var settled_state := player.chibi.snapshot()
	var settled_velocity := _world_velocity(player.chibi, settled_state)
	var settled_front := pivot.global_basis.z.normalized()
	_check(
		settled_velocity.length() > 1.0
			and settled_front.dot(settled_velocity.normalized()) >= cos(deg_to_rad(15.0)),
		"the visible body faces resolved lateral travel within eight ticks"
	)
	_check(
		absf(angle_difference(camera_yaw, player.camera_arm.global_rotation.y)) < 0.001,
		"visible travel-facing leaves camera yaw independent"
	)
	player.set_touch_move(Vector2.ZERO)
	playground.queue_free()
	await process_frame


func _world_velocity(character: ShCharacter3D, state: ShCharacterSnapshot) -> Vector3:
	var forward := Vector3(state.facing.x, 0.0, state.facing.z).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	return right * state.local_velocity.x + forward * state.local_velocity.y


func _toe_position(skeleton: Skeleton3D, bone: int) -> Vector3:
	skeleton.force_update_all_bone_transforms()
	return skeleton.to_global(skeleton.get_bone_global_pose(bone).origin)


func _settle_animation(
	character: ShCharacter3D,
	snapshot: ShCharacterSnapshot,
	ticks := 12
) -> void:
	for _tick in ticks:
		character.motion_updated.emit(snapshot)
		await process_frame


func _snapshot_for_direction(speed: float, direction: Vector2) -> ShCharacterSnapshot:
	var normalized := direction.normalized()
	return ShCharacterSnapshot.new(
		true, speed, 0.0, Vector3.FORWARD, false, false, false,
		Vector2.ZERO, normalized * speed, normalized
	)


func _moving_snapshot(
	speed: float,
	direction: Vector2,
	facing: Vector3 = Vector3.FORWARD,
	yaw_delta: float = 0.0
) -> ShCharacterSnapshot:
	var normalized := direction.normalized()
	var local_velocity := normalized * speed
	var local_travel := normalized * speed / 60.0
	return ShCharacterSnapshot.new(
		true, speed, 0.0, facing, false, false, false,
		local_travel, local_velocity, normalized, yaw_delta
	)


func _find_direction_node(
	space: AnimationNodeBlendSpace2D,
	local_name: StringName
) -> AnimationNodeAnimation:
	if space == null:
		return null
	var expected := StringName("chibi/" + String(local_name))
	for index in space.get_blend_point_count():
		var clip := space.get_blend_point_node(index) as AnimationNodeAnimation
		if clip != null and clip.animation == expected:
			return clip
	return null


func _check_direction_space(graph: AnimationNodeBlendTree, gait: StringName) -> void:
	var space_name: StringName = DIRECTION_SPACES[gait]
	var space := graph.get_node(space_name) as AnimationNodeBlendSpace2D
	_check(space != null, "%s uses an eight-point direction blend" % gait)
	if space == null:
		return
	_check(space.get_blend_point_count() == DIRECTIONS.size(), "%s covers all eight directions" % gait)
	for suffix: StringName in DIRECTIONS:
		var local_name := StringName(String(gait) + "_" + String(suffix))
		var expected := StringName("chibi/" + String(local_name))
		var found := false
		for index in space.get_blend_point_count():
			var clip := space.get_blend_point_node(index) as AnimationNodeAnimation
			if clip == null or clip.animation != expected:
				continue
			found = true
			_check(
				space.get_blend_point_position(index).is_equal_approx(DIRECTIONS[suffix]),
				"%s uses the expected directional cone" % local_name
			)
			break
		_check(found, "%s is connected to its directional blend" % local_name)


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
