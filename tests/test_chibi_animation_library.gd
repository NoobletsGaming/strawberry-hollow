extends "res://tests/sandboxed_test.gd"

const RUNNER_SCENE: PackedScene = preload("res://features/character/chibi.tscn")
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

	var presenter := runner.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter
	_check(presenter != null and presenter.pose_receiver != null, "The production presenter owns its pose receiver")
	var source := presenter._ual_library if presenter != null else null
	_check(source != null, "The production presenter loads the UAL source library")
	if source != null:
		_check(source.resource_path == LIBRARY_PATH, "The source is the checked-in Chibi library")
		var source_names := _library_names(source)
		source_names.sort()
		_check(source_names == library_names, "The source library entries match the checked-in resource")
		for clip_name in EXPECTED_RUNTIME_NAMES:
			var source_clip := source.get_animation(StringName(clip_name))
			if source_clip != null and authored_loop_modes.has(clip_name):
				_check(source_clip.loop_mode == authored_loop_modes[clip_name],
					"Source preserves %s loop metadata" % clip_name)

	var checked_tracks := 0
	for clip_name in EXPECTED_RUNTIME_NAMES:
		var animation := library.get_animation(StringName(clip_name))
		if animation == null:
			continue
		checked_tracks += _check_animation_tracks(animation, skeleton, animation_root, clip_name)
	_check(checked_tracks > 0, "retargeted clips contain keyed Chibi bone tracks")

	_check(tree.active and tree.root_motion_track.is_empty(), "The animation tree is active without extracting root motion")
	var playback := tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	_check(playback != null, "The production animation state machine is active")
	var local_library := player.get_animation_library(&"chibi")
	_check(local_library != null, "The presenter mounts its character animation library")
	if local_library != null:
		for clip: StringName in [&"Idle", &"Walk_Fwd", &"Jog_Fwd", &"Run_Fwd", &"Swim_Fwd",
				&"Swim_Idle", &"Jump", &"Slide", &"LandRoll", &"LedgeHang"]:
			_check(local_library.has_animation(clip), "The live library supplies %s" % clip)
	var live_animations := PackedStringArray()
	_collect_animation_names(tree.tree_root, live_animations)
	for clip: String in ["chibi/Idle", "chibi/Walk_Fwd", "chibi/Jog_Fwd", "chibi/Run_Fwd"]:
		_check(live_animations.has(clip), "%s is bound to the production gait" % clip)
	for clip in live_animations:
		_check(not clip.ends_with("_RM"), "%s does not move the character root" % clip)
	var root_machine := tree.tree_root as AnimationNodeStateMachine
	_check(root_machine != null and root_machine.has_node("Locomotion"), "The production graph contains locomotion")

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
