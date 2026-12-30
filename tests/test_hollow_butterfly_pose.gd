extends "res://tests/sandboxed_test.gd"
## Exercise the gesture on Chibi's actual bones, including the world-space
## butterfly target, the held breath, the point and the return to the base pose.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const GESTURE := preload("res://features/character/finishes/butterfly_pose.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok: print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var chibi := CHIBI.instantiate() as Node3D
	root.add_child(chibi)
	var rigs := chibi.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		_check(false, "Native Chibi skeleton exists")
		chibi.free()
		quit(1)
		return
	var rig := rigs[0] as Skeleton3D
	rig.reset_bone_poses()
	var head := rig.find_bone("head")
	var chest := rig.find_bone("spine_02")
	var right_hand := rig.find_bone("hand_r")
	var left_hand := rig.find_bone("hand_l")
	var right_upper := rig.find_bone("upperarm_r")
	var left_upper := rig.find_bone("upperarm_l")
	if mini(mini(head, chest), mini(mini(right_hand, left_hand), mini(right_upper, left_upper))) < 0:
		_check(false, "Native head and both arm chains exist")
		chibi.free()
		quit(1)
		return
	var head_pos := rig.get_bone_global_pose(head).origin
	var fly_local := head_pos + Vector3(.025, .17, .33)
	var fly_world := rig.global_transform * fly_local
	var initial := _snapshot(rig)
	GESTURE.apply(rig, 0., fly_world)
	GESTURE.apply(rig, 3.20, fly_world)
	_check(_same(rig, initial), "The gesture leaves the base pose unchanged outside its interval")
	GESTURE.apply(rig, 1.30, fly_world)
	var breath_ok := true
	var palms: Array[Vector3] = []
	for side: String in ["_l", "_r"]:
		var hand := rig.find_bone("hand" + side)
		var shoulder := rig.find_bone("upperarm" + side)
		var palm := (rig.get_bone_global_pose(hand) * POSE.station_palm_offset(rig, StringName("hand" + side))).origin
		var sh := rig.get_bone_global_pose(shoulder).origin
		var side_sign := signf(rig.get_bone_global_rest(shoulder).origin.x)
		var index := rig.find_bone("hand" + side + "_index_03")
		palms.append(palm)
		print("BREATH ", side, " palm=", palm, " shoulder=", sh)
		breath_ok = breath_ok and (palm - sh).z > .045 and (palm - head_pos).x * side_sign > .12
		breath_ok = breath_ok and index >= 0
	_check(breath_ok and palms[0].y > palms[1].y + .035 and palms[0].y < head_pos.y + .015,
		"The hands rise in front of the shoulders, staggered clear of the face")
	_check(_unchanged(rig, initial, ["head", "spine_01", "spine_02", "pelvis", "thigh_l", "thigh_r"]),
		"The held breath preserves the head, torso and legs")
	rig.reset_bone_poses()
	var feet: Dictionary = {}
	for side: String in ["_l", "_r"]:
		var foot := rig.find_bone("foot" + side)
		if foot >= 0: feet[side] = _toe(rig, foot)
	var old_facing := _facing(rig, head)
	var upper := rig.find_bone("upperarm_l")
	var lower := rig.find_bone("lowerarm_l")
	var hand := rig.find_bone("hand_l")
	var original_shoulder := rig.get_bone_global_pose(upper).origin
	var upper_length := rig.get_bone_global_pose(upper).origin.distance_to(rig.get_bone_global_pose(lower).origin)
	var lower_length := rig.get_bone_global_pose(lower).origin.distance_to(rig.get_bone_global_pose(hand).origin)
	GESTURE.apply(rig, 2.65, fly_world)
	var index_2 := rig.find_bone("hand_l_index_02")
	var index_3 := rig.find_bone("hand_l_index_03")
	var middle_1 := rig.find_bone("hand_l_middle_01")
	var middle_2 := rig.find_bone("hand_l_middle_02")
	var middle_3 := rig.find_bone("hand_l_middle_03")
	if mini(mini(index_2, index_3), mini(middle_1, mini(middle_2, middle_3))) < 0:
		_check(false, "Native pointing fingers exist")
		chibi.free()
		quit(1)
		return
	var knuckle := rig.get_bone_global_pose(index_2).origin
	var tip := rig.get_bone_global_pose(index_3).origin
	var alignment := (tip - knuckle).normalized().dot((fly_local - knuckle).normalized())
	var m1 := rig.get_bone_global_pose(middle_1).origin
	var m2 := rig.get_bone_global_pose(middle_2).origin
	var m3 := rig.get_bone_global_pose(middle_3).origin
	var curl := (m2 - m1).angle_to(m3 - m2)
	var index_gap := tip.distance_to(fly_local)
	var right_palm := (rig.get_bone_global_pose(right_hand) * POSE.station_palm_offset(rig, &"hand_r")).origin
	var right_shoulder := rig.get_bone_global_pose(right_upper).origin
	var shoulder := rig.get_bone_global_pose(upper).origin
	var elbow := rig.get_bone_global_pose(lower).origin
	var wrist := rig.get_bone_global_pose(hand).origin
	var index_dir := (tip - knuckle).normalized()
	var forearm_dir := (wrist - elbow).normalized()
	var palm_frame := rig.get_bone_global_pose(hand) * POSE.station_palm_offset(rig, &"hand_l")
	var index_base := rig.find_bone("hand_l_index_01")
	var pinky_base := rig.find_bone("hand_l_pinky_01")
	var index_edge := Vector3.ZERO
	if index_base >= 0 and pinky_base >= 0:
		index_edge = (rig.get_bone_global_pose(index_base).origin - rig.get_bone_global_pose(pinky_base).origin).normalized()
	var head_target := (fly_local - rig.get_bone_global_pose(head).origin).normalized()
	print("POINT alignment=", alignment, " tip_gap=", index_gap, " middle_curl=", curl,
		" free_hand_forward=", (right_palm - right_shoulder).z, " forearm_index=", forearm_dir.dot(index_dir),
		" wrist_from_shoulder=", (wrist - shoulder).dot(Vector3.BACK),
		" wrist_from_original=", (wrist - original_shoulder).dot(Vector3.BACK),
		" tip_from_head=", (tip - head_pos).dot(Vector3.BACK))
	_check(alignment > .65 and index_gap < .25, "The extended left index points toward the butterfly")
	_check(index_dir.y > .12 and wrist.y > shoulder.y + .025, "The hand and index rise above the shoulder")
	_check((wrist - original_shoulder).dot(Vector3.BACK) > .16 and (tip - head_pos).dot(Vector3.BACK) > .20,
		"The reaching hand clears the face with a forward diagonal")
	_check(absf(palm_frame.basis.y.dot(Vector3.RIGHT)) > .5, "The pointing palm turns sideways")
	_check(index_edge.dot(Vector3.UP) > .55, "The index sits above the curled fingers in profile")
	_check(forearm_dir.dot(index_dir) > .65, "The wrist and index follow the forearm")
	_check(absf(shoulder.distance_to(elbow) - upper_length) < .002
		and absf(elbow.distance_to(wrist) - lower_length) < .002, "The sleeve and cuff keep their native span")
	_check(_facing(rig, head).dot(head_target) > old_facing.dot(head_target), "The head follows the rising butterfly")
	_check(curl > .38, "The other fingers curl into the palm")
	_check((right_palm - right_shoulder).z < -.04, "The free arm sweeps behind her")
	_check(rig.get_bone_global_pose(right_hand).origin.y < right_shoulder.y - .04,
		"The free hand relaxes down beside the hip")
	var left_foot := rig.find_bone("foot_l")
	var right_foot := rig.find_bone("foot_r")
	var front_planted := feet.has("_l") and _toe(rig, left_foot).distance_to(feet["_l"]) < .018
	var rear_delta: Vector3 = _toe(rig, right_foot) - (feet.get("_r", Vector3.ZERO) as Vector3)
	_check(front_planted and rear_delta.z < -.085 and absf(rear_delta.y - .024) < .025,
		"The front toe stays planted while the rear foot lifts and draws back")
	var shifted := false
	for label: String in ["pelvis", "spine_01", "spine_02"]:
		var bone := rig.find_bone(label)
		if bone >= 0 and not rig.get_bone_pose(bone).is_equal_approx(initial[bone]): shifted = true
	_check(shifted, "The torso and pelvis shift toward the reaching hand")
	var pointed := _snapshot(rig)
	rig.reset_bone_poses()
	chibi.transform = Transform3D(Basis(Vector3.UP, 1.2), Vector3(5., 1., -3.))
	GESTURE.apply(rig, 2.65, rig.global_transform * fly_local)
	_check(_same(rig, pointed), "The point follows the butterfly under a rotated and translated actor")
	chibi.free()
	await process_frame
	print("HOLLOW BUTTERFLY POSE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _snapshot(rig: Skeleton3D) -> Array:
	var poses: Array = []
	for bone in rig.get_bone_count(): poses.append(rig.get_bone_pose(bone))
	return poses

func _facing(rig: Skeleton3D, bone: int) -> Vector3:
	return (rig.get_bone_global_pose(bone).basis.orthonormalized()
		* rig.get_bone_global_rest(bone).basis.orthonormalized().inverse() * Vector3.BACK).normalized()

func _toe(rig: Skeleton3D, foot: int) -> Vector3:
	var rest := rig.get_bone_global_rest(foot)
	var local := rest.affine_inverse() * Vector3(rest.origin.x, 0., POSE.SOLE_TOE_Z)
	return rig.get_bone_global_pose(foot) * local

func _same(rig: Skeleton3D, poses: Array) -> bool:
	for bone in rig.get_bone_count():
		var previous: Transform3D = poses[bone]
		if not rig.get_bone_pose(bone).is_equal_approx(previous): return false
	return true

func _unchanged(rig: Skeleton3D, poses: Array, names: Array) -> bool:
	for label: String in names:
		var bone := rig.find_bone(label)
		if bone < 0:
			printerr("Missing native bone: ", label)
			return false
		if not rig.get_bone_pose(bone).is_equal_approx(poses[bone]):
			printerr("Changed non-arm bone: ", label, " ", rig.get_bone_pose(bone), " was ", poses[bone])
			return false
	return true
