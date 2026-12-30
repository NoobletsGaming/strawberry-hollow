extends "res://tests/sandboxed_test.gd"
## The kick's upper-body balance must leave the sampled shoe chain alone.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const FIELD := preload("res://features/act_opening/field_trail.gd")
const HOME := preload("res://features/act_opening/home_discovery.gd")

class PoseHost extends Node:
	var phase: StringName = &"departed"
	var runner: Node3D
	var home

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		printerr("FAIL: ", label)

func _chain(rig: Skeleton3D) -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for label in ["pelvis", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]:
		poses.append(rig.get_bone_global_pose(rig.find_bone(label)))
	return poses

func _run() -> void:
	var visual := CHIBI.instantiate() as Node3D
	root.add_child(visual)
	var rig := visual.get_node("Armature/Skeleton3D") as Skeleton3D
	var host := PoseHost.new()
	var home := HOME.new()
	var field := FIELD.new()
	host.runner = visual
	host.home = home
	home._rigs[visual] = rig
	field.opening = host
	var bones_ok := true
	for label in ["pelvis", "spine_01", "head", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r", "upperarm_l", "upperarm_r"]:
		bones_ok = bones_ok and rig.find_bone(label) >= 0
	_check(bones_ok, "The real rig has the kick and balance bones")
	if bones_ok:
		var head := rig.find_bone("head")
		for side: String in ["l", "r"]:
			for swing: float in [-.02, -.12, -.40, -.68, -1.4]:
				# First reproduce the original leg-only pose, then compare the
				# complete pose from the field on the identical base skeleton.
				rig.reset_bone_poses()
				home._turn(visual, "thigh_" + side, Vector3.RIGHT, swing)
				home._turn(visual, "calf_" + side, Vector3.RIGHT, -.42 * swing)
				var legs := _chain(rig)
				var head_before := rig.get_bone_global_pose(head).origin
				rig.reset_bone_poses()
				field.ball_motion.swing_side = side
				field.ball_motion.swing_angle = swing
				field.apply_pose(rig)
				var after := _chain(rig)
				var unchanged := true
				for i in legs.size():
					unchanged = unchanged and legs[i].is_equal_approx(after[i])
				_check(unchanged, "Pelvis and both leg chains retain their original contact at %s %.2f" % [side, swing])
				var shift := rig.get_bone_global_pose(head).origin - head_before
				if swing <= -.40:
					var sign_ := 1. if side == "r" else -1.
					_check(shift.x * sign_ < -.015 and shift.length() < .24,
						"Head shifts toward the support side within bounds at %s %.2f (%s)" % [side, swing, shift])
				elif swing == -.02:
					_check(shift.length() < .0001, "No balance before the kick develops")
		# The alternate ball chooses the same balance without changing either
		# ball's motion or ownership. A concurrent hand gesture retains priority.
		rig.reset_bone_poses()
		field.ball_motion.swing_angle = 0.
		field.kickabout.spare.swing_angle = -.68
		field.kickabout.spare.swing_side = "r"
		var rest_head := rig.get_bone_global_pose(head).origin
		field._gesture = &"held"
		field.apply_pose(rig)
		_check(rig.get_bone_global_pose(head).origin.is_equal_approx(rest_head), "A competing gesture suppresses the balance")
		rig.reset_bone_poses()
		field._gesture = &""
		field.apply_pose(rig)
		_check(rig.get_bone_global_pose(head).origin.x < rest_head.x - .015,
			"The practice ball uses the same support-side balance")
	field.free()
	home.free()
	host.free()
	visual.free()
	await process_frame
	print("HOLLOW KICK BALANCE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
