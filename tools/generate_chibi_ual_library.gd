extends SceneTree

## Retargets selected UAL source clips onto the shared Rooftop Chibi skeleton.
## The source packs remain external. Run with --source-root <animations-folder>.

const SELECTION_PATH := "res://assets/characters/animations/ual_selection.json"
const MANIFEST_PATH := "res://assets/characters/animations/ual_import_manifest.json"
const OUTPUT_DIR := "res://assets/characters/animations"
const CLIP_DIR := "res://assets/characters/animations/clips"
const LIBRARY_PATH := "res://assets/characters/animations/chibi_ual_library.tres"
const TARGET_SCENE := "res://features/character/chibi_visual.tscn"
const TARGET_SKELETON_PATH := "Armature/Skeleton3D"
const TARGET_ANIMATION_ROOT := ".."
const EXPECTED_CLIPS := 115
const GENERATOR_VERSION := 2
const SOURCE_LICENSE := "CC0-1.0"
const SOURCE_PUBLISHER := "Quaternius"

const SOURCE_TO_TARGET := {
	"Root": "root",
	"Hips": "pelvis",
	"Chest": "spine_01",
	"UpperChest": "spine_02",
	"Neck": "neck_01",
	"Head": "head",
	"LeftShoulder": "clavicle_l",
	"LeftUpperArm": "upperarm_l",
	"LeftLowerArm": "lowerarm_l",
	"LeftHand": "hand_l",
	"RightShoulder": "clavicle_r",
	"RightUpperArm": "upperarm_r",
	"RightLowerArm": "lowerarm_r",
	"RightHand": "hand_r",
	"LeftUpperLeg": "thigh_l",
	"LeftLowerLeg": "calf_l",
	"LeftFoot": "foot_l",
	"LeftToes": "ball_l",
	"RightUpperLeg": "thigh_r",
	"RightLowerLeg": "calf_r",
	"RightFoot": "foot_r",
	"RightToes": "ball_r",
}

const SOURCE_PARENTS := {
	"Root": "",
	"Hips": "Root",
	"Chest": "Hips",
	"UpperChest": "Chest",
	"Neck": "UpperChest",
	"Head": "Neck",
	"LeftShoulder": "UpperChest",
	"LeftUpperArm": "LeftShoulder",
	"LeftLowerArm": "LeftUpperArm",
	"LeftHand": "LeftLowerArm",
	"RightShoulder": "UpperChest",
	"RightUpperArm": "RightShoulder",
	"RightLowerArm": "RightUpperArm",
	"RightHand": "RightLowerArm",
	"LeftUpperLeg": "Hips",
	"LeftLowerLeg": "LeftUpperLeg",
	"LeftFoot": "LeftLowerLeg",
	"LeftToes": "LeftFoot",
	"RightUpperLeg": "Hips",
	"RightLowerLeg": "RightUpperLeg",
	"RightFoot": "RightLowerLeg",
	"RightToes": "RightFoot",
}

var _source_root := ""
var _target_root: Node
var _target_skeleton: Skeleton3D
var _facing := Quaternion.IDENTITY
var _facing_basis := Basis.IDENTITY
var _target_toe_direction := Vector3.ZERO
var _facing_alignment_radians := 0.0
var _translation_scales: Dictionary = {}
var _target_rest_rotations: Dictionary = {}
var _target_rest_positions: Dictionary = {}
var _target_parent_rotations: Dictionary = {}
var _source_rest_positions_by_bundle: Dictionary = {}
var _source_rest_rotations_by_bundle: Dictionary = {}
var _source_global_rotations_by_bundle: Dictionary = {}


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.has("--verify"):
		_verify_generated_library()
		return
	_source_root = _argument_value(arguments, "--source-root")
	if _source_root.is_empty():
		_fail("Pass --source-root <folder containing UAL1_Source and UAL2_Source>.")
		return
	_generate_library()


func _argument_value(arguments: PackedStringArray, name: String) -> String:
	for index in arguments.size() - 1:
		if arguments[index] == name:
			return arguments[index + 1]
	return ""


func _fail(message: String) -> void:
	push_error(message)
	quit(1)


func _generate_library() -> void:
	var existing_library_text := FileAccess.get_file_as_string(LIBRARY_PATH) \
		if FileAccess.file_exists(LIBRARY_PATH) else ""
	var selection_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(SELECTION_PATH))
	if not selection_value is Dictionary:
		_fail("Could not read animation selection JSON: " + SELECTION_PATH)
		return
	var selection: Dictionary = selection_value
	var clips: Array = selection.get("clips", [])
	if clips.size() != EXPECTED_CLIPS:
		_fail("Selection must contain exactly %d clips; found %d." % [EXPECTED_CLIPS, clips.size()])
		return
	if not _load_target_rig(selection):
		return

	var source_tposes: Dictionary = {}
	var source_pack_metadata: Dictionary = {}
	for bundle_value in selection.get("source_packs", {}).keys():
		var bundle := String(bundle_value)
		var tpose_name := String(selection.source_packs[bundle].get("t_pose", ""))
		var tpose_path := _source_root.path_join(bundle).path_join(tpose_name)
		var tpose := ResourceLoader.load(tpose_path) as Animation
		if tpose == null or tpose.get_track_count() == 0:
			_fail("Could not load non-empty T-pose %s." % tpose_path)
			return
		source_tposes[bundle] = tpose
		source_pack_metadata[bundle] = {
			"license": SOURCE_LICENSE,
			"publisher": SOURCE_PUBLISHER,
			"t_pose_file": bundle.path_join(tpose_name),
			"t_pose_sha256": _sha256_file(tpose_path),
		}
		if not _cache_source_rest(tpose, bundle):
			return

	var output_directory := ProjectSettings.globalize_path(CLIP_DIR)
	var directory_error := DirAccess.make_dir_recursive_absolute(output_directory)
	if directory_error != OK:
		_fail("Could not create animation output directory: %s" % output_directory)
		return

	var library := AnimationLibrary.new()
	var clip_metadata: Array[Dictionary] = []
	var skipped_source_bones: Dictionary = {}
	var skipped_track_types: Dictionary = {}
	var seen_runtime_names: Dictionary = {}
	for entry_value in clips:
		if not entry_value is Dictionary:
			_fail("Animation selection contains an invalid entry.")
			return
		var entry: Dictionary = entry_value
		var runtime_name := String(entry.get("runtime_name", ""))
		var source_bundle := String(entry.get("source_bundle", ""))
		var source_clip := String(entry.get("source_clip", ""))
		if runtime_name.is_empty() or seen_runtime_names.has(runtime_name):
			_fail("Runtime clip names must be present and unique: %s" % runtime_name)
			return
		seen_runtime_names[runtime_name] = true
		if not source_tposes.has(source_bundle):
			_fail("Clip %s references an unknown source bundle: %s" % [runtime_name, source_bundle])
			return
		var source_path := _source_root.path_join(source_bundle).path_join(source_clip + ".tres")
		var source_animation := ResourceLoader.load(source_path) as Animation
		if source_animation == null or source_animation.get_track_count() == 0:
			_fail("Could not load non-empty source clip %s." % source_path)
			return
		var source_hash := _sha256_file(source_path)
		var clip_translation_scale := float(_translation_scales.get(source_bundle, 0.0))
		if clip_translation_scale <= 0.0:
			_fail("No source-to-Chibi translation scale was measured for %s." % source_bundle)
			return
		var processed := _retarget_animation(source_animation, source_bundle, runtime_name, clip_translation_scale)
		if processed.is_empty():
			return
		var animation: Animation = processed.animation
		for bone_name in processed.unmapped_source_bones:
			skipped_source_bones[bone_name] = true
		for track_type in processed.unmapped_track_types:
			skipped_track_types[String(track_type)] = true
		var clip_path := CLIP_DIR.path_join(runtime_name + ".res")
		var save_error := ResourceSaver.save(animation, clip_path)
		if save_error != OK:
			_fail("Could not save retargeted clip %s (error %d)." % [clip_path, save_error])
			return
		var saved_animation := ResourceLoader.load(clip_path, "Animation", ResourceLoader.CACHE_MODE_IGNORE) as Animation
		if saved_animation == null or saved_animation.get_track_count() == 0:
			_fail("Saved clip could not be reloaded: %s" % clip_path)
			return
		var add_error := library.add_animation(runtime_name, saved_animation)
		if add_error != OK:
			_fail("Could not register %s in the AnimationLibrary (error %d)." % [runtime_name, add_error])
			return
		var motion: Dictionary = _root_motion_summary(source_animation)
		clip_metadata.append({
			"runtime_name": runtime_name,
			"runtime_animation_path": String(selection.get("runtime_library_id", "ual")) + "/" + runtime_name,
			"source_bundle": source_bundle,
			"source_clip": source_clip,
			"source_file": source_bundle.path_join(source_clip + ".tres"),
			"source_sha256": source_hash,
			"output_resource": clip_path,
			"duration_seconds": snappedf(animation.length, 0.000001),
			"loop_mode": _loop_mode_name(animation.loop_mode),
			"motion_mode": "root_motion" if bool(motion.has_root_motion) else "in_place",
			"root_translation_range_source_m": motion.translation_range,
			"root_translation_range_chibi_m": snappedf(float(motion.translation_range) * clip_translation_scale, 0.000001),
			"root_rotation_range_radians": motion.rotation_range_radians,
			"translation_retarget_scale": snappedf(clip_translation_scale, 0.000001),
			"source_track_count": source_animation.get_track_count(),
			"runtime_track_count": animation.get_track_count(),
			"mapped_source_bones": processed.mapped_source_bones,
			"unmapped_source_bones": processed.unmapped_source_bones,
		})
		print("Retargeted %s <- %s/%s (%d tracks)." % [runtime_name, source_bundle, source_clip, animation.get_track_count()])

	var library_error := ResourceSaver.save(library, LIBRARY_PATH)
	if library_error != OK:
		_fail("Could not save AnimationLibrary (error %d)." % library_error)
		return
	if not _preserve_animation_library_resource_ids(LIBRARY_PATH, existing_library_text):
		return
	var manifest := {
		"schema_version": 1,
		"generator_version": GENERATOR_VERSION,
		"runtime_library_path": LIBRARY_PATH,
		"runtime_library_id": String(selection.get("runtime_library_id", "ual")),
		"runtime_animation_root": TARGET_ANIMATION_ROOT,
		"target_scene": TARGET_SCENE,
		"target_skeleton_path": TARGET_SKELETON_PATH,
		"target_bones": _target_bone_names(),
		"source_coordinate_unit": "metres (Godot 3D units)",
		"target_toe_direction_skeleton_space": [_target_toe_direction.x, _target_toe_direction.y, _target_toe_direction.z],
		"facing_alignment_radians": snappedf(_facing_alignment_radians, 0.000001),
		"target_pelvis_rest_height_m": snappedf(_target_skeleton.get_bone_global_rest(_target_skeleton.find_bone("pelvis")).origin.y, 0.000001),
		"translation_retarget_scale_by_source_bundle": _translation_scales,
		"translation_scale_basis": "target pelvis rest height divided by source Hips T-pose height for that pack",
		"rotation_retarget": "T-pose-relative quaternion delta conjugated through source and Chibi rest axes",
		"root_motion_policy": "Root bone tracks are retained in the AnimationLibrary. They never drive CharacterBody3D translation or facing.",
		"omission_policy": "Source-only finger joints and helper leaf bones are omitted because Chibi's rig has no matching bones. The source scale tracks occur on static helper thumb leaves and are omitted with those bones; unsupported tracks on mapped bones fail generation.",
		"source_license": SOURCE_LICENSE,
		"source_publisher": SOURCE_PUBLISHER,
		"source_packs": source_pack_metadata,
		"source_to_target_bones": SOURCE_TO_TARGET,
		"unmapped_source_bones_omitted": _sorted_dictionary_keys(skipped_source_bones),
		"unmapped_track_types_omitted": _sorted_dictionary_keys(skipped_track_types),
		"clips": clip_metadata,
	}
	var manifest_file := FileAccess.open(MANIFEST_PATH, FileAccess.WRITE)
	if manifest_file == null:
		_fail("Could not write import manifest: " + MANIFEST_PATH)
		return
	manifest_file.store_string(JSON.stringify(manifest, "  ") + "\n")
	manifest_file.close()
	_target_root.free()
	print("Generated %d clips at %s (library ID: %s)." % [clip_metadata.size(), LIBRARY_PATH, manifest.runtime_library_id])
	quit()


func _preserve_animation_library_resource_ids(library_path: String, existing_text: String) -> bool:
	if existing_text.is_empty():
		return true
	var generated_text := FileAccess.get_file_as_string(library_path)
	if generated_text.is_empty():
		_fail("Could not read generated AnimationLibrary: " + library_path)
		return false
	var external_resource_pattern := RegEx.new()
	if external_resource_pattern.compile(
		"\\[ext_resource type=\"Animation\" path=\"([^\"]+)\" id=\"([^\"]+)\"\\]"
	) != OK:
		_fail("Could not compile AnimationLibrary resource ID pattern.")
		return false
	var existing_ids: Dictionary = {}
	var next_id := 0
	for match_value in external_resource_pattern.search_all(existing_text):
		var resource_path := match_value.get_string(1)
		var resource_id := match_value.get_string(2)
		existing_ids[resource_path] = resource_id
		next_id = maxi(next_id, resource_id.get_slice("_", 0).to_int())
	var replacements: Dictionary = {}
	for match_value in external_resource_pattern.search_all(generated_text):
		var resource_path := match_value.get_string(1)
		var generated_id := match_value.get_string(2)
		var preserved_id := String(existing_ids.get(resource_path, ""))
		if preserved_id.is_empty():
			next_id += 1
			preserved_id = "%d_%04x" % [next_id, resource_path.hash() & 0xffff]
		replacements[generated_id] = preserved_id
	for generated_id: String in replacements:
		var preserved_id := String(replacements[generated_id])
		generated_text = generated_text.replace(
			"id=\"%s\"" % generated_id, "id=\"%s\"" % preserved_id
		)
		generated_text = generated_text.replace(
			"ExtResource(\"%s\")" % generated_id,
			"ExtResource(\"%s\")" % preserved_id
		)
	var output := FileAccess.open(library_path, FileAccess.WRITE)
	if output == null:
		_fail("Could not preserve AnimationLibrary resource IDs: " + library_path)
		return false
	output.store_string(generated_text)
	output.close()
	return true


func _load_target_rig(selection: Dictionary) -> bool:
	if String(selection.get("target_scene", "")) != TARGET_SCENE:
		_fail("Selection target does not match the shared Chibi visual.")
		return false
	var packed := ResourceLoader.load(TARGET_SCENE) as PackedScene
	if packed == null:
		_fail("Could not load target scene: " + TARGET_SCENE)
		return false
	_target_root = packed.instantiate()
	var target_path := String(selection.get("target_skeleton_path", TARGET_SKELETON_PATH))
	_target_skeleton = _target_root.get_node_or_null(target_path) as Skeleton3D
	if _target_skeleton == null:
		_fail("Target skeleton is missing at %s in %s." % [target_path, TARGET_SCENE])
		return false
	var player := _target_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player == null or player.root_node != NodePath(TARGET_ANIMATION_ROOT):
		_fail("Target AnimationPlayer root does not match the expected model-relative path.")
		return false
	var left_foot := _target_skeleton.find_bone("foot_l")
	var left_toes := _target_skeleton.find_bone("ball_l")
	var pelvis := _target_skeleton.find_bone("pelvis")
	if left_foot < 0 or left_toes < 0 or pelvis < 0:
		_fail("Target rig is missing a foot, toe, or pelvis bone required for retargeting.")
		return false
	var foot_position := _target_skeleton.get_bone_global_rest(left_foot).origin
	var toe_position := _target_skeleton.get_bone_global_rest(left_toes).origin
	var toe_direction := (toe_position - foot_position).slide(Vector3.UP).normalized()
	if toe_direction.is_zero_approx():
		_fail("Could not determine Chibi's forward axis from foot/toe rests.")
		return false
	var facing_angle := Vector3.BACK.signed_angle_to(toe_direction, Vector3.UP)
	_target_toe_direction = toe_direction
	_facing_alignment_radians = facing_angle
	_facing_basis = Basis(Vector3.UP, facing_angle)
	_facing = _facing_basis.get_rotation_quaternion()
	if absf(_target_skeleton.get_bone_global_rest(pelvis).origin.y) <= 0.0001:
		_fail("Chibi pelvis rest height is zero; cannot measure retarget scale.")
		return false
	for source_bone in SOURCE_TO_TARGET:
		var target_index := _target_skeleton.find_bone(SOURCE_TO_TARGET[source_bone])
		if target_index < 0:
			_fail("Target rig is missing mapped bone %s." % SOURCE_TO_TARGET[source_bone])
			return false
		var target_rest := _target_skeleton.get_bone_rest(target_index)
		_target_rest_rotations[source_bone] = target_rest.basis.orthonormalized().get_rotation_quaternion()
		_target_rest_positions[source_bone] = target_rest.origin
		var target_parent := _target_skeleton.get_bone_parent(target_index)
		_target_parent_rotations[source_bone] = Quaternion.IDENTITY if target_parent < 0 else _target_skeleton.get_bone_global_rest(target_parent).basis.orthonormalized().get_rotation_quaternion()
	return true


func _cache_source_rest(tpose: Animation, source_bundle: String) -> bool:
	var source_rest_positions: Dictionary = {}
	var source_rest_rotations: Dictionary = {}
	for source_bone in SOURCE_TO_TARGET:
		var rotation_track := _find_source_track(tpose, source_bone, Animation.TYPE_ROTATION_3D)
		if rotation_track < 0 or tpose.track_get_key_count(rotation_track) == 0:
			_fail("Source T-pose is missing rotation for mapped bone %s." % source_bone)
			return false
		source_rest_rotations[source_bone] = tpose.track_get_key_value(rotation_track, 0)
		var position_track := _find_source_track(tpose, source_bone, Animation.TYPE_POSITION_3D)
		source_rest_positions[source_bone] = Vector3.ZERO if position_track < 0 or tpose.track_get_key_count(position_track) == 0 else tpose.track_get_key_value(position_track, 0)
	var hips_position: Vector3 = source_rest_positions.get("Hips", Vector3.ZERO)
	if absf(hips_position.y) <= 0.0001:
		_fail("Source T-pose %s has zero Hips height; cannot retarget translations." % source_bundle)
		return false
	var pelvis := _target_skeleton.find_bone("pelvis")
	var pelvis_height := _target_skeleton.get_bone_global_rest(pelvis).origin.y
	if absf(pelvis_height) <= 0.0001:
		_fail("Chibi pelvis rest height is zero; cannot retarget translations.")
		return false
	_translation_scales[source_bundle] = pelvis_height / hips_position.y
	_source_rest_positions_by_bundle[source_bundle] = source_rest_positions
	_source_rest_rotations_by_bundle[source_bundle] = source_rest_rotations
	var source_global_rotations: Dictionary = {}
	_source_global_rotations_by_bundle[source_bundle] = source_global_rotations
	for source_bone in SOURCE_TO_TARGET:
		_source_global_rotation(source_bone, source_bundle)
	return true


func _source_global_rotation(source_bone: String, source_bundle: String) -> Quaternion:
	var source_global_rotations: Dictionary = _source_global_rotations_by_bundle.get(source_bundle, {})
	if source_global_rotations.has(source_bone):
		return source_global_rotations[source_bone]
	var source_rest_rotations: Dictionary = _source_rest_rotations_by_bundle.get(source_bundle, {})
	var rest_rotation: Quaternion = source_rest_rotations.get(source_bone, Quaternion.IDENTITY)
	var parent := String(SOURCE_PARENTS.get(source_bone, ""))
	var global_rotation := rest_rotation if parent.is_empty() else _source_global_rotation(parent, source_bundle) * rest_rotation
	source_global_rotations[source_bone] = global_rotation.normalized()
	return source_global_rotations[source_bone]


func _retarget_animation(source: Animation, source_bundle: String, runtime_name: String, translation_scale: float) -> Dictionary:
	var animation := source.duplicate(true) as Animation
	if animation == null:
		_fail("Could not duplicate source animation %s." % runtime_name)
		return {}
	var mapped_bones: Dictionary = {}
	var unmapped_bones: Dictionary = {}
	var unmapped_types: Dictionary = {}
	for index in range(animation.get_track_count() - 1, -1, -1):
		var source_path := animation.track_get_path(index)
		if source_path.get_subname_count() == 0:
			_fail("Clip %s has a non-bone track at %s." % [runtime_name, source_path])
			return {}
		var source_bone := String(source_path.get_subname(0))
		if not SOURCE_TO_TARGET.has(source_bone):
			unmapped_bones[source_bone] = true
			unmapped_types[str(animation.track_get_type(index))] = true
			animation.remove_track(index)
			continue
		var track_type := animation.track_get_type(index)
		if track_type not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D]:
			_fail("Clip %s has unsupported %s data on mapped bone %s." % [runtime_name, track_type, source_bone])
			return {}
		var target_bone: String = SOURCE_TO_TARGET[source_bone]
		var target_index := _target_skeleton.find_bone(target_bone)
		var target_path := NodePath(TARGET_SKELETON_PATH + ":" + target_bone)
		animation.track_set_path(index, target_path)
		mapped_bones[source_bone] = true
		if track_type == Animation.TYPE_ROTATION_3D:
			var source_rest_rotations: Dictionary = _source_rest_rotations_by_bundle.get(source_bundle, {})
			var source_rest: Quaternion = source_rest_rotations.get(source_bone, Quaternion.IDENTITY)
			var source_global: Quaternion = _source_global_rotation(source_bone, source_bundle)
			var target_global := _target_skeleton.get_bone_global_rest(target_index).basis.orthonormalized().get_rotation_quaternion()
			var target_local_rest: Quaternion = _target_rest_rotations[source_bone]
			var axis_alignment := target_global.inverse() * _facing * source_global
			var source_rest_inverse := source_rest.inverse()
			for key_index in animation.track_get_key_count(index):
				var source_rotation: Quaternion = animation.track_get_key_value(index, key_index)
				var relative_rotation := source_rest_inverse * source_rotation
				var target_rotation := target_local_rest * axis_alignment * relative_rotation * axis_alignment.inverse()
				animation.track_set_key_value(index, key_index, target_rotation.normalized())
		elif track_type == Animation.TYPE_POSITION_3D:
			var source_rest_positions: Dictionary = _source_rest_positions_by_bundle.get(source_bundle, {})
			var source_rest_position: Vector3 = source_rest_positions.get(source_bone, Vector3.ZERO)
			var source_parent := String(SOURCE_PARENTS.get(source_bone, ""))
			var source_parent_global := Quaternion.IDENTITY if source_parent.is_empty() else _source_global_rotation(source_parent, source_bundle)
			var target_parent_rotation: Quaternion = _target_parent_rotations[source_bone]
			var target_rest_position: Vector3 = _target_rest_positions[source_bone]
			for key_index in animation.track_get_key_count(index):
				var source_position: Vector3 = animation.track_get_key_value(index, key_index)
				var relative_position := source_position - source_rest_position
				var target_delta := target_parent_rotation.inverse() * _facing * source_parent_global * relative_position * translation_scale
				animation.track_set_key_value(index, key_index, target_rest_position + target_delta)
	animation.resource_name = runtime_name
	return {
		"animation": animation,
		"mapped_source_bones": _sorted_dictionary_keys(mapped_bones),
		"unmapped_source_bones": _sorted_dictionary_keys(unmapped_bones),
		"unmapped_track_types": _sorted_dictionary_keys(unmapped_types),
	}


func _find_source_track(animation: Animation, bone: String, track_type: Animation.TrackType) -> int:
	return animation.find_track(NodePath("%GeneralSkeleton:" + bone), track_type)


func _root_motion_summary(animation: Animation) -> Dictionary:
	var translation_range := 0.0
	var rotation_range := 0.0
	var root_position_track := _find_source_track(animation, "Root", Animation.TYPE_POSITION_3D)
	var root_rotation_track := _find_source_track(animation, "Root", Animation.TYPE_ROTATION_3D)
	if root_position_track >= 0 and animation.track_get_key_count(root_position_track) > 1:
		var first_position: Vector3 = animation.track_get_key_value(root_position_track, 0)
		for key_index in animation.track_get_key_count(root_position_track):
			translation_range = maxf(translation_range, first_position.distance_to(animation.track_get_key_value(root_position_track, key_index)))
	if root_rotation_track >= 0 and animation.track_get_key_count(root_rotation_track) > 1:
		var first_rotation: Quaternion = animation.track_get_key_value(root_rotation_track, 0)
		for key_index in animation.track_get_key_count(root_rotation_track):
			var rotation: Quaternion = animation.track_get_key_value(root_rotation_track, key_index)
			var dot := clampf(absf(first_rotation.normalized().dot(rotation.normalized())), 0.0, 1.0)
			rotation_range = maxf(rotation_range, 2.0 * acos(dot))
	return {
		"has_root_motion": translation_range > 0.001 or rotation_range > 0.01,
		"translation_range": snappedf(translation_range, 0.000001),
		"rotation_range_radians": snappedf(rotation_range, 0.000001),
	}


func _loop_mode_name(loop_mode: Animation.LoopMode) -> String:
	match loop_mode:
		Animation.LOOP_LINEAR:
			return "loop"
		Animation.LOOP_PINGPONG:
			return "ping_pong"
		_:
			return "one_shot"


func _target_bone_names() -> Array[String]:
	var result: Array[String] = []
	for index in _target_skeleton.get_bone_count():
		result.append(String(_target_skeleton.get_bone_name(index)))
	result.sort()
	return result


func _sorted_dictionary_keys(values: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for value in values.keys():
		result.append(String(value))
	result.sort()
	return result


func _sha256_file(path: String) -> String:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return ""
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	context.update(bytes)
	return context.finish().hex_encode()


func _verify_generated_library() -> void:
	var selection: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SELECTION_PATH))
	var manifest_value: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not manifest_value is Dictionary:
		_fail("Import manifest is missing or invalid: " + MANIFEST_PATH)
		return
	var manifest: Dictionary = manifest_value
	var library := ResourceLoader.load(LIBRARY_PATH) as AnimationLibrary
	if library == null:
		_fail("Could not load AnimationLibrary: " + LIBRARY_PATH)
		return
	var clips: Array = selection.get("clips", [])
	if clips.size() != EXPECTED_CLIPS or library.get_animation_list().size() != EXPECTED_CLIPS:
		_fail("Expected %d selected and registered animations; found %d/%d." % [
			EXPECTED_CLIPS, clips.size(), library.get_animation_list().size()
		])
		return
	var packed := ResourceLoader.load(TARGET_SCENE) as PackedScene
	if packed == null:
		_fail("Could not load Chibi target scene during verification.")
		return
	var rig := packed.instantiate()
	var skeleton := rig.get_node_or_null(TARGET_SKELETON_PATH) as Skeleton3D
	if skeleton == null:
		_fail("Could not resolve Chibi target skeleton during verification.")
		return
	var expected_names: Dictionary = {}
	for entry in clips:
		expected_names[String(entry.runtime_name)] = true
	var errors: Array[String] = []
	var total_tracks := 0
	for runtime_name in library.get_animation_list():
		var name := String(runtime_name)
		if not expected_names.has(name):
			errors.append("Unexpected runtime name: " + name)
		var animation := library.get_animation(runtime_name)
		if animation == null or animation.get_track_count() == 0:
			errors.append("Missing or empty animation: " + name)
			continue
		total_tracks += animation.get_track_count()
		for index in animation.get_track_count():
			var path := animation.track_get_path(index)
			if path.get_subname_count() != 1 or String(path).get_slice(":", 0) != TARGET_SKELETON_PATH:
				errors.append("Non-skeleton track in %s: %s" % [name, path])
				continue
			var bone := String(path.get_subname(0))
			if skeleton.find_bone(bone) < 0:
				errors.append("Unknown Chibi bone in %s: %s" % [name, bone])
		if not expected_names.has(name):
			continue
		if animation.resource_name != name:
			errors.append("Resource name mismatch for " + name)
	var manifest_clips: Array = manifest.get("clips", [])
	if manifest_clips.size() != EXPECTED_CLIPS:
		errors.append("Import manifest must enumerate exactly %d clips." % EXPECTED_CLIPS)
	if not manifest.get("root_motion_policy", "").contains("never drive CharacterBody3D"):
		errors.append("Import manifest does not state the root-motion authority boundary.")
	rig.free()
	if not errors.is_empty():
		for error in errors:
			push_error(error)
		quit(1)
		return
	print("Verified %d Chibi animations, %d target bone tracks, stable `ual/<name>` names, and manifest root-motion policy." % [
		EXPECTED_CLIPS, total_tracks
	])
	quit()
