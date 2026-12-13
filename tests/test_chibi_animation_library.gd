extends "res://tests/sandboxed_test.gd"

const RUNNER_SCENE: PackedScene = preload("res://features/runner/chibi_runner.tscn")
const LIBRARY_PATH := "res://assets/characters/animations/chibi_ual_library.tres"
const SELECTION_PATH := "res://assets/characters/animations/ual_selection.json"
const MANIFEST_PATH := "res://assets/characters/animations/ual_import_manifest.json"
const LIBRARY_ID: StringName = &"ual"
const ADAPTIVE_LIBRARY_ID: StringName = &"adaptive"
const EXPECTED_ADAPTIVE_ROOTLESS_NAMES := [
	"ClimbLedge", "ClimbLeft", "ClimbRight", "ClimbUp1m", "ClimbUp2m",
	"GetOffWall2m", "SafetyVault",
]
const EXPECTED_RUNTIME_NAMES := [
	"Crawl_Bwd", "Crawl_Enter", "Crawl_Exit", "Crawl_Fwd", "Crawl_Idle", "Crawl_Left", "Crawl_Right",
	"Crouch_Bwd", "Crouch_Bwd_L", "Crouch_Bwd_R", "Crouch_Enter", "Crouch_Exit", "Crouch_Fwd",
	"Crouch_Fwd_L", "Crouch_Fwd_R", "Crouch_Right", "Crouch_Left", "Crouch_Idle",
	"ClimbLedge", "ClimbLedge_RM", "Climb_Down", "Climb_Enter", "Climb_Exit", "Climb_Idle",
	"Climb_Left", "Climb_Left_RM", "Climb_Right", "Climb_Right_RM", "Climb_Up",
	"ClimbUp_1m_RM", "ClimbUp_2m_RM",
	"Dodge_Left", "Dodge_Right", "GroundSit_Enter", "GroundSit_Exit", "GroundSit_Idle",
	"Jump", "Jump_Land", "Jump_Start", "Roll", "Sitting_Enter", "Sitting_Exit", "Sitting_Idle",
	"PickUp_Kneeling", "PickUp_Table", "Swim_Fwd", "Swim_Idle", "Sprint", "Sprint_Enter", "Sprint_Exit",
	"Turn90_L", "Turn90_R", "Walk", "Idle", "Idle_LookAround", "Jog_Bwd", "Jog_Bwd_L", "Jog_Bwd_R",
	"Jog_Fwd", "Jog_Fwd_L", "Jog_Fwd_R", "Jog_Fwd_LeanL", "Jog_Fwd_LeanR", "Jog_Left", "Jog_Right",
	"Sitting_Idle02", "Sitting_Nodding", "Sitting_Talking", "Idle_Torch", "Interact", "Drink", "Dance",
	"Fixing_Kneeling", "Push", "Push_Enter", "Push_Exit", "Walk_Bwd", "Walk_Bwd_L", "Walk_Bwd_R",
	"Walk_Carry", "Walk_Fwd", "Walk_Fwd_L", "Walk_Fwd_R", "Walk_L", "Walk_R", "WallRun_Jump_L",
	"WallRun_Jump_R", "WallRun_L", "WallRun_R", "Turn180_R_RM", "Turn180_L_RM", "Surprise", "Slide",
	"Slide_Enter", "Slide_Exit", "SafetyVault_RM", "LayToIdle", "KipUp", "JogToFlip", "Idle_Lantern",
	"Idle_FoldArms", "Idle_No", "Yes", "IdleToLay", "GetOffWall_2m_RM", "Farm_Harvest", "Farm_PickingTree",
	"Farm_PlantSeed", "Farm_ScatteringSeeds", "Farm_Watering", "Fish_Cast", "Fish_Cast_Idle", "Fish_OH_Idle",
	"Fish_Reel", "Fish_Reel_Failed",
]
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var expected := PackedStringArray(EXPECTED_RUNTIME_NAMES)
	expected.sort()
	_check(expected.size() == 115, "test pins 115 selected runtime slots")
	_check(_is_unique(expected), "the selected runtime slot list has no duplicates")

	var selection: Variant = JSON.parse_string(FileAccess.get_file_as_string(SELECTION_PATH))
	_check(typeof(selection) == TYPE_DICTIONARY, "the checked-in selection manifest loads")
	if typeof(selection) != TYPE_DICTIONARY:
		quit(1)
		return
	var selection_data: Dictionary = selection
	_check(selection_data.get("runtime_library_path", "") == LIBRARY_PATH, "selection manifest points to the shared runtime library")
	_check(selection_data.get("runtime_library_id", "") == String(LIBRARY_ID), "selection manifest uses the canonical ual mount key")
	var manifest_names := PackedStringArray()
	for clip: Variant in selection_data.get("clips", []):
		if clip is Dictionary:
			manifest_names.append(str(clip.get("runtime_name", "")))
	manifest_names.sort()
	_check(manifest_names == expected, "selection manifest contains the exact approved runtime slot set")
	_check(_selection_maps_slide_enter(selection_data), "Slide_Enter records Slide_Start as its exact source clip")
	var import_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	_check(typeof(import_value) == TYPE_DICTIONARY, "the generated import manifest loads")
	if typeof(import_value) != TYPE_DICTIONARY:
		quit(1)
		return
	var import_manifest: Dictionary = import_value
	_check(import_manifest.get("runtime_library_path", "") == LIBRARY_PATH, "import manifest identifies the shared runtime library")
	_check(import_manifest.get("runtime_library_id", "") == String(LIBRARY_ID), "import manifest uses the ual namespace")
	var imported_names := PackedStringArray()
	var import_entries: Dictionary = {}
	var root_motion_paths := PackedStringArray()
	for clip: Variant in import_manifest.get("clips", []):
		if not clip is Dictionary:
			continue
		var runtime_name := str(clip.get("runtime_name", ""))
		imported_names.append(runtime_name)
		import_entries[runtime_name] = clip
		_check(clip.get("runtime_animation_path", "") == "ual/" + runtime_name,
			"%s has its canonical runtime path" % runtime_name)
		if clip.get("motion_mode", "") == "root_motion":
			root_motion_paths.append(str(clip.get("runtime_animation_path", "")))
	imported_names.sort()
	_check(imported_names.size() == 115 and imported_names == expected,
		"import manifest inventories the exact 115 runtime clips")
	_check(root_motion_paths.size() == 11, "manifest identifies all eleven root-motion clips")

	var library := ResourceLoader.load(LIBRARY_PATH) as AnimationLibrary
	_check(library != null, "the retargeted Chibi AnimationLibrary resource loads")
	if library == null:
		quit(1)
		return

	var library_names := _library_names(library)
	library_names.sort()
	_check(library_names.size() == 115, "the runtime library contains exactly 115 entries")
	_check(library_names == expected, "the runtime library contains every selected slot and no extras")
	var authored_loop_modes: Dictionary = {}
	for clip_name in EXPECTED_RUNTIME_NAMES:
		var animation := library.get_animation(StringName(clip_name))
		if animation == null:
			continue
		var loop_mode_name := str(import_entries.get(clip_name, {}).get("loop_mode", ""))
		var expected_loop_mode := Animation.LOOP_LINEAR if loop_mode_name == "loop" else Animation.LOOP_NONE
		_check(loop_mode_name in ["loop", "one_shot"], "%s has a known authored loop mode" % clip_name)
		_check(animation.loop_mode == expected_loop_mode, "%s preserves its authored loop or one-shot mode" % clip_name)
		authored_loop_modes[clip_name] = animation.loop_mode

	var runner := RUNNER_SCENE.instantiate()
	root.add_child(runner)
	await process_frame
	await process_frame

	var player := runner.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skeleton := runner.find_child("Skeleton3D", true, false) as Skeleton3D
	var tree := runner.get_node_or_null("AnimationTree") as AnimationTree
	var animation_root: Node = player.get_node_or_null(player.root_node) if player != null else null
	_check(player != null, "the production runner exposes its mounted AnimationPlayer")
	_check(skeleton != null, "the production runner exposes Chibi's target Skeleton3D")
	_check(tree != null, "the production runner exposes its AnimationTree")
	_check(animation_root != null, "the mounted AnimationPlayer resolves its model-relative animation root")
	if player == null or skeleton == null or tree == null or animation_root == null:
		runner.queue_free()
		quit(1)
		return

	var mounted := player.get_animation_library(LIBRARY_ID)
	_check(mounted != null, "the production runner mounts the UAL library as ual")
	if mounted != null:
		_check(mounted.resource_path == LIBRARY_PATH, "the runtime binding mounts the checked-in Chibi library")
		var mounted_names := _library_names(mounted)
		mounted_names.sort()
		_check(mounted_names == library_names, "mounted library entries match the checked-in resource")
		_check(mounted.get_animation_list().size() == 115, "the mounted ual namespace exposes all 115 entries")
		for clip_name in EXPECTED_RUNTIME_NAMES:
			var mounted_clip := mounted.get_animation(StringName(clip_name))
			if mounted_clip != null and authored_loop_modes.has(clip_name):
				_check(mounted_clip.loop_mode == authored_loop_modes[clip_name],
					"runtime setup preserves %s loop metadata" % clip_name)

	var checked_tracks := 0
	for clip_name in EXPECTED_RUNTIME_NAMES:
		var animation := library.get_animation(StringName(clip_name))
		if animation == null:
			continue
		checked_tracks += _check_animation_tracks(animation, skeleton, animation_root, clip_name)
	_check(checked_tracks > 0, "retargeted clips contain keyed Chibi bone tracks")

	var controller := runner.get_node_or_null("ChibiAnimController") as ChibiAnimController
	_check(controller != null, "the production Chibi animation controller is present")
	if controller != null:
		_check(controller.anim_player == player, "the production controller owns the mounted player")
		_check(player.has_animation("Anim_Chibi_Run"), "the authored run clip remains available as a fallback")
		_check(player.has_animation("Anim_Chibi_Sprint"), "the authored sprint clip remains available")
		_check(player.has_animation("Anim_Chibi_Swim"), "the authored deep-swim clip remains available")
		_check(player.has_animation("Anim_Chibi_SurfaceSwim"), "the authored surface-swim clip remains available")
		_check(player.has_animation("Anim_Chibi_TreadWater"), "the authored tread-water clip remains available")

		var stride_points := _ground_stride_points(tree)
		_check(stride_points.size() == 3, "the live grounded gait keeps Walk, Jog and Sprint points")
		_check(_point_position(stride_points, "ual/Walk_Fwd") == 0.0, "low-speed walk stays at the first stride point")
		_check(_point_position(stride_points, "ual/Jog_Fwd") == 1.0, "forward jog replaces only the run point")
		_check(tree.get(ChibiAnimController.GAIT_PATH + "Strides/Run/current_position") is float,
			"the existing Run stride seek position remains addressable")
		_check(_point_position(stride_points, "Anim_Chibi_Sprint") == 2.0, "the original sprint remains at the top stride point")

		var live_animations := PackedStringArray()
		_collect_animation_names(tree.tree_root, live_animations)
		_check(live_animations.has("ual/Walk_Fwd"), "Walk_Fwd is bound to the existing low-speed gait")
		_check(live_animations.has("ual/Jog_Fwd"), "Jog_Fwd is bound to the existing forward-run gait")
		_check(live_animations.has("Anim_Chibi_Sprint"), "the production Sprint remains in the active gait")
		_check(live_animations.has("Anim_Chibi_Idle"), "the production idle remains in the active gait")
		_check(live_animations.has("Anim_Chibi_Swim"), "the established horizontal deep-swim pose remains active")
		_check(live_animations.has("Anim_Chibi_SurfaceSwim"), "the established surface-swim pose remains active")
		_check(live_animations.has("Anim_Chibi_TreadWater"), "the established tread-water pose remains active")
		_check(live_animations.has("ual/Swim_Fwd"), "Adaptive can blend the fitted forward swim clip")
		_check(live_animations.has("ual/Swim_Idle"), "Adaptive can blend the fitted upright swim idle")
		_check(live_animations.has("ual/Walk_Carry"), "Adaptive can blend the fitted carry walk")
		_check(float(tree.get("parameters/Swim/SwimClipBlend/blend_amount")) == 0.0,
			"the UAL swim branch stays off until Adaptive is enabled")
		_check(live_animations.has("Anim_Chibi_Slide"), "the existing slide state remains active")
		_check(String(tree.root_motion_track).is_empty(), "the runner does not extract animation root motion into CharacterBody3D")
		for root_motion_path in root_motion_paths:
			_check(not live_animations.has(root_motion_path), "%s remains library-only" % root_motion_path)
		for live_name in live_animations:
			_check(not live_name.ends_with("_RM"), "%s stays out of the live animation tree" % live_name)

		var adaptive_library := player.get_animation_library(ADAPTIVE_LIBRARY_ID)
		_check(adaptive_library != null, "the controller mounts rootless Adaptive clip aliases")
		if adaptive_library != null:
			var adaptive_names := _library_names(adaptive_library)
			adaptive_names.sort()
			var expected_adaptive := PackedStringArray(EXPECTED_ADAPTIVE_ROOTLESS_NAMES)
			expected_adaptive.sort()
			_check(adaptive_names == expected_adaptive, "rootless aliases include the fitted RM clips only")
			for clip_name: String in EXPECTED_ADAPTIVE_ROOTLESS_NAMES:
				var rootless_clip := adaptive_library.get_animation(StringName(clip_name))
				_check(rootless_clip != null, "%s rootless alias is mounted" % clip_name)
				if rootless_clip != null:
					_check(not _has_bone_track(rootless_clip, &"root"),
						"%s removes only the root translation and rotation tracks" % clip_name)
					_check_animation_tracks(rootless_clip, skeleton, animation_root, clip_name)

	var playback := tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	_check(playback != null, "the production AnimationTree state machine is active")
	_check(tree.active, "the established animation state machine remains active")
	var root_state_machine := tree.tree_root as AnimationNodeStateMachine
	var starts_in_gait := false
	var gait_transition_is_automatic := false
	if root_state_machine != null:
		for index in root_state_machine.get_transition_count():
			if root_state_machine.get_transition_from(index) == &"Start" \
			and root_state_machine.get_transition_to(index) == &"LocomotionGait":
				starts_in_gait = true
				var transition := root_state_machine.get_transition(index)
				gait_transition_is_automatic = transition != null \
				and transition.advance_mode == AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
		_check(starts_in_gait, "the production state machine still starts in its grounded gait")
	_check(gait_transition_is_automatic, "the grounded gait startup transition remains automatic")

	if controller != null and tree != null:
		controller.set_adaptive_traversal_enabled(true)
		_check(controller.is_adaptive_traversal_enabled(), "Adaptive animation gate enables on request")
		_check(float(tree.get("parameters/Swim/SwimClipBlend/blend_amount")) == 1.0,
			"Adaptive enables the fitted UAL swim branch")
		_check(float(tree.get(ChibiAnimController.GAIT_PATH + "AdaptiveCarryBlend/blend_amount")) == 0.0,
			"the carry branch waits for an eligible carried item")
		_check(controller.get_adaptive_mantle_clip_for_rise(0.25) == &"adaptive/ClimbUp1m",
			"a 0.25 m rise selects the fitted 1 m mantle clip")
		_check(controller.get_adaptive_mantle_clip_for_rise(0.50) == &"adaptive/ClimbUp2m",
			"a 0.50 m rise selects the fitted 2 m mantle clip")
		_check(controller.get_adaptive_mantle_clip_for_rise(0.70) == &"adaptive/ClimbLedge",
			"a taller rise selects the fitted vertical ledge mantle clip")
		controller.set_adaptive_mantle_rise(0.25)
		controller.play_action("MantleUp", 0.40, 0.06)
		var root_sm := tree.tree_root as AnimationNodeStateMachine
		_check(root_sm.has_node("AdaptiveJumpFlight"),
			"the phase-driven Adaptive jump-flight state is available")
		var mantle_tree := root_sm.get_node("MantleUp") as AnimationNodeBlendTree
		var mantle_clip := mantle_tree.get_node("Clip") as AnimationNodeAnimation
		_check(mantle_clip.animation == &"adaptive/ClimbUp1m",
			"the existing mantle action binds the height-matched Adaptive clip")
		_check(controller.play_adaptive_traversal(&"climb_left", 0.40, 0.06, 0.1),
			"the semantic climb-left beat starts on its fitted clip")
		await process_frame
		_check(controller.play_adaptive_traversal(&"climb_right", 0.40, 0.20, 0.1),
			"a quick opposite climb input can replace a beat during its cross-fade")
		await process_frame
		var adaptive_playback := tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
		_check(adaptive_playback.get_current_node() == &"AdaptiveClimbRight",
			"the quick reversal reaches the requested Adaptive climb beat")
		_check(not adaptive_playback.get_fading_from_node().is_empty(),
			"the quick reversal keeps a cross-fade instead of restarting the state machine")
		controller.set_adaptive_traversal_phase(&"climb_right", 0.37)
		var phase_before_interrupt := controller._action_phase
		controller.play_state("LocomotionGait", 0.08, true)
		controller.set_adaptive_traversal_phase(&"climb_right", 0.9)
		_check(is_equal_approx(controller._action_phase, phase_before_interrupt),
			"an interrupted Adaptive phase ignores stale caller updates")
		controller.reset_for_respawn()
		_check(controller.is_adaptive_traversal_enabled(), "ordinary animation reset preserves the course gate")
		_check(controller.current_state == "LocomotionGait", "animation reset returns to the regular gait")
		_check(controller.play_adaptive_traversal(&"jump_flight", 0.0, 0.08, 0.70),
			"the semantic jump-flight beat starts at a caller-selected midair phase")
		_check(controller.current_state == "AdaptiveJumpFlight",
			"jump flight uses the dedicated UAL airborne pose state")
		controller.set_adaptive_traversal_phase(&"jump_flight", 0.82)
		_check(is_equal_approx(controller._action_phase, 0.82),
			"jump flight samples a caller-controlled normalized phase")
		controller.clear_adaptive_traversal("LocomotionGait", 0.08)
		_check(controller.current_state == "LocomotionGait",
			"clearing jump flight returns through the regular gait state")
		_check(controller._active_adaptive_beat.is_empty(),
			"clearing jump flight discards active beat tracking")
		controller.set_adaptive_traversal_enabled(false)
		_check(not controller.is_adaptive_traversal_enabled(), "Adaptive animation gate disables explicitly")

	runner.queue_free()
	await process_frame
	print("Chibi animation library regression: %d selected clips, %d failures" % [EXPECTED_RUNTIME_NAMES.size(), failures])
	quit(0 if failures == 0 else 1)


func _library_names(library: AnimationLibrary) -> PackedStringArray:
	var names := PackedStringArray()
	for name in library.get_animation_list():
		names.append(String(name))
	return names


func _is_unique(names: PackedStringArray) -> bool:
	var seen: Dictionary = {}
	for name in names:
		if seen.has(name):
			return false
		seen[name] = true
	return true


func _selection_maps_slide_enter(selection: Dictionary) -> bool:
	for clip: Variant in selection.get("clips", []):
		if clip is Dictionary and clip.get("runtime_name", "") == "Slide_Enter":
			return clip.get("source_clip", "") == "Slide_Start"
	return false


func _check_animation_tracks(animation: Animation, skeleton: Skeleton3D, animation_root: Node, clip_name: String) -> int:
	var track_count := animation.get_track_count()
	var valid_bone_tracks := 0
	_check(animation.length > 0.0, "%s has a nonzero duration" % clip_name)
	_check(track_count > 0, "%s is not an empty animation" % clip_name)
	for track_index in track_count:
		var key_count := animation.track_get_key_count(track_index)
		var path := animation.track_get_path(track_index)
		_check(key_count > 0, "%s track %d contains keyframes" % [clip_name, track_index])
		_check(not path.is_empty(), "%s track %d has a target path" % [clip_name, track_index])
		for key_index in key_count:
			var key_time := animation.track_get_key_time(track_index, key_index)
			_check(is_finite(key_time) and key_time >= 0.0 and key_time <= animation.length + 0.001,
				"%s track %d key %d has an in-range time" % [clip_name, track_index, key_index])
		if animation.track_get_type(track_index) not in [
			Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D,
		]:
			continue
		var targets_chibi_bone := false
		var track_node_path := NodePath(path.get_concatenated_names())
		var track_node := animation_root.get_node_or_null(track_node_path)
		_check(track_node == skeleton, "%s transform track resolves to Chibi's Skeleton3D" % clip_name)
		for subname_index in path.get_subname_count():
			if skeleton.find_bone(String(path.get_subname(subname_index))) >= 0:
				targets_chibi_bone = true
				break
		_check(targets_chibi_bone, "%s transform track %d targets a Chibi bone" % [clip_name, track_index])
		if targets_chibi_bone:
			valid_bone_tracks += 1
	_check(valid_bone_tracks > 0, "%s retargets at least one Chibi bone" % clip_name)
	return valid_bone_tracks


func _has_bone_track(animation: Animation, bone_name: StringName) -> bool:
	for track_index in animation.get_track_count():
		var path := animation.track_get_path(track_index)
		if path.get_subname_count() > 0 and StringName(path.get_subname(0)) == bone_name:
			return true
	return false


func _ground_stride_points(tree: AnimationTree) -> Dictionary:
	var root_node := tree.tree_root as AnimationNodeStateMachine
	if root_node == null or not root_node.has_node("LocomotionGait"):
		return {}
	var gait := root_node.get_node("LocomotionGait") as AnimationNodeBlendTree
	if gait == null:
		return {}
	var strides := gait.get_node("Strides") as AnimationNodeBlendSpace1D
	if strides == null:
		return {}
	var points: Dictionary = {}
	for index in strides.get_blend_point_count():
		var animation_node := strides.get_blend_point_node(index) as AnimationNodeAnimation
		if animation_node != null:
			points[String(animation_node.animation)] = strides.get_blend_point_position(index)
	return points


func _point_position(points: Dictionary, animation_name: String) -> float:
	if not points.has(animation_name):
		return NAN
	return float(points[animation_name])


func _collect_animation_names(node: AnimationNode, names: PackedStringArray) -> void:
	if node == null:
		return
	if node is AnimationNodeAnimation:
		var animation_name := String((node as AnimationNodeAnimation).animation)
		if not names.has(animation_name):
			names.append(animation_name)
		return
	if node is AnimationNodeBlendTree:
		var blend_tree := node as AnimationNodeBlendTree
		for node_name in blend_tree.get_node_list():
			_collect_animation_names(blend_tree.get_node(node_name), names)
		return
	if node is AnimationNodeStateMachine:
		var state_machine := node as AnimationNodeStateMachine
		for node_name in state_machine.get_node_list():
			_collect_animation_names(state_machine.get_node(node_name), names)
		return
	if node is AnimationNodeBlendSpace1D:
		var blend_space := node as AnimationNodeBlendSpace1D
		for index in blend_space.get_blend_point_count():
			_collect_animation_names(blend_space.get_blend_point_node(index), names)
		return
	if node is AnimationNodeBlendSpace2D:
		var blend_space := node as AnimationNodeBlendSpace2D
		for index in blend_space.get_blend_point_count():
			_collect_animation_names(blend_space.get_blend_point_node(index), names)


func _check(condition: bool, description: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: %s" % description)
