extends "res://tests/sandboxed_test.gd"
## The page hold uses the native hand frames and leaves the supporting hand fixed.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const PAGE := preload("res://features/character/finishes/bank_page_pose.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")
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
	visual.rotation.y = PI
	root.add_child(visual)
	var rig := visual.get_node("Armature/Skeleton3D") as Skeleton3D
	if rig == null:
		_check(false, "The native skeleton is present")
		visual.free()
		quit(1)
		return
	var left := rig.find_bone("hand_l")
	var right := rig.find_bone("hand_r")
	if left < 0 or right < 0:
		_check(false, "The native hands are present")
		visual.free()
		quit(1)
		return
	var page := Transform3D(Basis.IDENTITY, rig.global_transform * Vector3(0., .50, .20))
	var left_offset := POSE.station_palm_offset(rig, &"hand_l")
	var right_offset := POSE.station_palm_offset(rig, &"hand_r")
	rig.reset_bone_poses()
	var before := rig.get_bone_pose_rotation(right)
	var index_rest := _digit_in_palm(rig, right, right_offset, "index")
	var ring_rest := _digit_in_palm(rig, right, right_offset, "ring")
	PAGE.apply(rig, page, 0., 1.)
	_check(rig.get_bone_pose_rotation(right).is_equal_approx(before), "A released page leaves the hands untouched")
	PAGE.apply(rig, page, 1., 0.)
	var left_grip := rig.get_bone_global_pose(left) * left_offset
	var right_grip := rig.get_bone_global_pose(right) * right_offset
	var up := rig.global_basis.inverse() * page.basis.y
	_check(left_grip.basis.y.normalized().dot(up.normalized()) > .97
		and right_grip.basis.y.normalized().dot(up.normalized()) > .97,
		"Both palms face the underside of the page")
	rig.reset_bone_poses()
	PAGE.apply(rig, page, 1., 1.)
	var left_trace := rig.get_bone_global_pose(left) * left_offset
	var right_trace := rig.get_bone_global_pose(right) * right_offset
	_check(left_grip.origin.distance_to(left_trace.origin) < .001,
		"The supporting hand stays on the edge during tracing")
	_check(right_grip.origin.distance_to(right_trace.origin) > .02
		and right_trace.basis.y.normalized().dot(up.normalized()) < -.97,
		"The tracing hand moves across the page and turns toward the paper")
	_check(_digit_in_palm(rig, right, right_offset, "index").distance_to(index_rest) < .001,
		"The tracing index remains extended")
	_check(_digit_in_palm(rig, right, right_offset, "ring").y < ring_rest.y - .003,
		"The ring finger folds into the palm during tracing")
	visual.free()
	await process_frame
	print("HOLLOW BANK PAGE ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _digit_in_palm(rig: Skeleton3D, hand: int, offset: Transform3D, digit: String) -> Vector3:
	var tip := rig.find_bone("hand_r_%s_03" % digit)
	if tip < 0: return Vector3.INF
	var palm := rig.get_bone_global_pose(hand) * offset
	return palm.affine_inverse() * rig.get_bone_global_pose(tip).origin
