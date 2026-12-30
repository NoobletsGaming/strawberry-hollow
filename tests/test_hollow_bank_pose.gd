extends "res://tests/sandboxed_test.gd"
## Check the bank accents on the actual imported Chibi skeleton.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const POSE := preload("res://features/character/finishes/bank_tumble_pose.gd")
const CHIBI_POSE := preload("res://features/character/chibi_pose_preset.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	if ok: print("PASS: ", description)
	else:
		failures += 1
		printerr("FAIL: ", description)

func _run() -> void:
	var visual := VISUAL.instantiate() as Node3D
	root.add_child(visual)
	var rig := visual.get_node("Armature/Skeleton3D") as Skeleton3D
	if rig == null:
		_check(false, "The native skeleton is present")
		visual.free()
		quit(1)
		return
	var right_knee := rig.find_bone("calf_r")
	var left_foot := rig.find_bone("foot_l")
	var right_thigh := rig.find_bone("thigh_r")
	var right_hand := rig.find_bone("hand_r")
	if mini(mini(right_knee, left_foot), mini(right_thigh, right_hand)) < 0:
		_check(false, "The native contact and limb bones are present")
		visual.free()
		quit(1)
		return
	rig.reset_bone_poses()
	var knee_rest := rig.get_bone_pose_rotation(right_knee)
	var hand_rest := rig.get_bone_pose_rotation(right_hand)
	POSE.apply(rig, .88, 20.)
	_check(not rig.get_bone_pose_rotation(right_knee).is_equal_approx(knee_rest),
		"The trailing knee bends during the slide")
	rig.reset_bone_poses()
	var left_before := rig.get_bone_global_pose(left_foot).origin
	var thigh_before := rig.get_bone_pose_rotation(right_thigh)
	POSE.apply(rig, 3.43, 20.)
	var left_after := rig.get_bone_global_pose(left_foot)
	var sole := left_after * CHIBI_POSE._sole_offset_for_bone(rig, &"foot_l")
	var uphill := Vector3(-1., 1. / 3., 0.).normalized()
	var facing := (rig.global_basis * sole.basis.z).normalized()
	_check(left_after.origin.is_equal_approx(left_before)
		and not rig.get_bone_pose_rotation(right_thigh).is_equal_approx(thigh_before),
		"The right shoe trails while the left ankle stays in place")
	_check(facing.dot(uphill) > .999, "The planted sole faces up the slope")
	rig.reset_bone_poses()
	POSE.apply(rig, 2.49, 20.)
	_check(rig.get_bone_pose_rotation(right_hand).is_equal_approx(hand_rest),
		"The root-grip hand stays free of the tumble accent")
	rig.reset_bone_poses()
	POSE.apply(rig, 4.05, 4.)
	var hand_a := rig.get_bone_global_pose(right_hand).origin
	rig.reset_bone_poses()
	POSE.apply(rig, 4.27, 2.)
	var hand_b := rig.get_bone_global_pose(right_hand).origin
	_check(hand_a.distance_to(hand_b) > .01, "The airborne hand sweeps through an intermediate pose")
	rig.reset_bone_poses()
	POSE.apply(rig, 5.27, 1.)
	_check(rig.get_bone_pose_rotation(right_hand).is_equal_approx(hand_rest)
		and rig.get_bone_pose_rotation(right_knee).is_equal_approx(knee_rest),
		"The original landing pose resumes after the accent")
	visual.free()
	await process_frame
	print("HOLLOW BANK POSE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
