extends "res://tests/sandboxed_test.gd"
## A small independent skeleton checks the helper's ownership and landmarks.

const HAND := preload("res://features/hollow/glen/guide_palm.gd")

class TestAdaptive extends Node:
	var rig: Skeleton3D
	var samples := 0
	func stage_walk(_speed: float, _delta: float) -> void:
		samples += 1
		rig.reset_bone_poses()

class TestOpening extends Node:
	var rig := Skeleton3D.new()
	var adaptive_actor := TestAdaptive.new()
	func bone(label: String, parent: String, at: Vector3) -> void:
		var id := rig.add_bone(label)
		if not parent.is_empty():
			rig.set_bone_parent(id, rig.find_bone(parent))
		rig.set_bone_rest(id, Transform3D(Basis.IDENTITY, at))
	func _init() -> void:
		add_child(rig)
		add_child(adaptive_actor)
		adaptive_actor.rig = rig
		bone("pelvis", "", Vector3(0, 0.30, 0))
		bone("spine_01", "pelvis", Vector3(0, 0.08, 0))
		bone("spine_02", "spine_01", Vector3(0, 0.08, 0))
		bone("head", "spine_02", Vector3(0, 0.23, 0))
		bone("upperarm_l", "spine_02", Vector3(0.13, 0.09, 0.027))
		bone("lowerarm_l", "upperarm_l", Vector3(0.15, -0.03, 0))
		bone("hand_l", "lowerarm_l", Vector3(0.13, -0.02, 0))
		rig.reset_bone_poses()
	func player_skeleton() -> Skeleton3D:
		return rig

class TestMeeting extends Node:
	var _face: Node
	func _turn(rig: Skeleton3D, bone_name: String, axis: Vector3, angle: float) -> void:
		var id := rig.find_bone(bone_name)
		if id < 0:
			return
		var rest := rig.get_bone_global_rest(id).basis.orthonormalized().get_rotation_quaternion()
		rig.set_bone_pose_rotation(id, rig.get_bone_pose_rotation(id) * Quaternion((rest.inverse() * axis).normalized(), angle))

class TestRoute extends Node:
	var meeting := TestMeeting.new()
	func _init() -> void:
		add_child(meeting)

class TestGlen extends Node3D:
	var opening := TestOpening.new()
	var route := TestRoute.new()
	func _init() -> void:
		add_child(opening)
		add_child(route)

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var glen := TestGlen.new()
	root.add_child(glen)
	glen.transform = Transform3D(Basis(Vector3.UP, 0.8), Vector3(3, 2, -5))
	var rig := glen.opening.rig
	var before: Array[Transform3D] = []
	for i in range(rig.get_bone_count()):
		before.append(rig.get_bone_pose(i))
	var frame := rig.global_transform
	var hand := HAND.new()
	_check(not hand.begin(), "Setup is required")
	hand.setup(glen)
	_check(hand.begin() and not hand.begin(), "Only one offer may own the pose")
	hand.pose(0.016, 0.0)
	_check(glen.opening.adaptive_actor.samples == 0 and not hand.perch().origin.is_finite(), "Preview does not sample the rig")
	hand.pose(0.016, 1.0)
	var perch := hand.perch()
	_check(perch.origin.is_finite() and hand.eye_point().is_finite(), "The solved hand and eye have world landmarks")
	_check(perch.basis.y.dot(Vector3.UP) > 0.999 and absf(perch.basis.z.y) < 0.0001, "Perch is level")
	var face := hand.eye_point() - perch.origin
	face.y = 0.0
	_check(perch.basis.z.dot(face.normalized()) > 0.999, "Perch faces the actor")
	_check(hand.gap() < 0.06 and rig.global_transform.is_equal_approx(frame), "The hand reaches without moving the actor")
	hand.finish()
	hand.finish()
	for i in range(before.size()):
		_check(rig.get_bone_pose(i).is_equal_approx(before[i]), "Cancellation restores the original pose")
	_check(not hand.active() and not hand.perch().origin.is_finite(), "Finish clears the perch")
	glen.free()
	if failures == 0:
		print("PASS: Guide palm contact and restoration")
	quit(1 if failures else 0)
