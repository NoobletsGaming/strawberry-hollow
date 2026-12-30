extends "res://tests/sandboxed_test.gd"
## Story follow-through is bounded, affects only the native scarf tips, and
## settles back to the untouched pose when the character stops.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const FOLLOW := preload("res://features/character/finishes/story_scarf_follow.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok: print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var visual := CHIBI.instantiate() as Node3D
	root.add_child(visual)
	var rig := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		visual.free()
		quit(1)
		return
	var follow := FOLLOW.new()
	var moving := ShCharacterSnapshot.new(true, 5., 0., Vector3.FORWARD, false, false, false,
		Vector2.ZERO, Vector2(1., 5.), Vector2.ZERO, .04)
	var still := ShCharacterSnapshot.new(true)
	var reset := ShCharacterSnapshot.new(true, 0., 0., Vector3.FORWARD, true)
	var tip := rig.find_bone("scarf_05")
	var short_tip := rig.find_bone("scarf_b_03")
	var root_bone := rig.find_bone("scarf_01")
	var head := rig.find_bone("head")
	_check(mini(mini(tip, short_tip), mini(root_bone, head)) >= 0, "Native scarf chains and head exist")
	if failures == 0:
		rig.reset_bone_poses()
		var original_tip := rig.get_bone_pose_rotation(tip)
		var original_short := rig.get_bone_pose_rotation(short_tip)
		var original_root := rig.get_bone_pose_rotation(root_bone)
		var original_head := rig.get_bone_pose_rotation(head)
		for i in 90:
			rig.reset_bone_poses()
			follow.step(rig, moving, Basis.IDENTITY, 1. / 60.)
		var tip_change := original_tip.angle_to(rig.get_bone_pose_rotation(tip))
		var short_change := original_short.angle_to(rig.get_bone_pose_rotation(short_tip))
		_check(tip_change > .0005 and short_change > .0005 and tip_change < .10 and short_change < .10,
			"Both scarf tips follow travel with a small rotation")
		_check(original_root.is_equal_approx(rig.get_bone_pose_rotation(root_bone)) \
			and original_head.is_equal_approx(rig.get_bone_pose_rotation(head)), "Collar and head remain untouched")
		for i in 240:
			rig.reset_bone_poses()
			follow.step(rig, still, Basis.IDENTITY, 1. / 60.)
		_check(original_tip.angle_to(rig.get_bone_pose_rotation(tip)) < .0005, "Follow-through settles at rest")
		follow.step(rig, moving, Basis.IDENTITY, 1. / 60.)
		rig.reset_bone_poses()
		follow.step(rig, reset, Basis.IDENTITY, 1. / 60.)
		_check(original_tip.is_equal_approx(rig.get_bone_pose_rotation(tip)), "Reset leaves the native pose untouched")
	follow.free()
	visual.free()
	await process_frame
	print("HOLLOW SCARF FOLLOW ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
