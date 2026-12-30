extends "res://tests/sandboxed_test.gd"
## The sewing gesture earns one contact and always returns the real bag.

const STITCH := preload("res://features/hollow/glen/stitch.gd")
const HANDS := preload("res://features/hollow/glen/blooms/stitch_hands.gd")
const BAG := preload("res://features/hollow/glen/blooms/satchel.gd")


class TestOpening extends Node3D:
	var rig := Skeleton3D.new()

	func _init() -> void:
		add_child(rig)
		for bone: String in ["spine_01", "spine_02", "head", "upperarm_l", "lowerarm_l", "hand_l",
				"upperarm_r", "lowerarm_r", "hand_r"]:
			rig.add_bone(bone)
		var spine := rig.find_bone("spine_01")
		var chest := rig.find_bone("spine_02")
		rig.set_bone_rest(spine, Transform3D(Basis.IDENTITY, Vector3(0, 0.42, 0)))
		rig.set_bone_parent(chest, spine)
		rig.set_bone_rest(chest, Transform3D(Basis.IDENTITY, Vector3(0, 0.19, 0)))
		rig.set_bone_parent(rig.find_bone("head"), chest)
		for side: String in ["_l", "_r"]:
			var upper := rig.find_bone("upperarm" + side)
			var lower := rig.find_bone("lowerarm" + side)
			var hand := rig.find_bone("hand" + side)
			var sign_x := 1.0 if side == "_l" else -1.0
			rig.set_bone_parent(upper, chest)
			rig.set_bone_rest(upper, Transform3D(Basis.IDENTITY, Vector3(sign_x * 0.14, 0.08, 0)))
			rig.set_bone_parent(lower, upper)
			rig.set_bone_rest(lower, Transform3D(Basis.IDENTITY, Vector3(sign_x * 0.10, -0.04, 0)))
			rig.set_bone_parent(hand, lower)
			rig.set_bone_rest(hand, Transform3D(Basis.IDENTITY, Vector3(sign_x * 0.10, -0.04, 0)))
		rig.reset_bone_poses()

	func player_skeleton() -> Skeleton3D:
		return rig


class TestMeeting extends Node:
	func _turn(_rig: Skeleton3D, _bone: String, _axis: Vector3, _angle: float) -> void:
		pass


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


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	var glen := TestGlen.new()
	root.add_child(glen)
	var stitch := STITCH.new()
	glen.add_child(stitch)
	stitch.setup(glen)
	var bag := BAG.new()
	_check(bag.attach_to(glen.opening.rig), "The test bag starts attached to the spine")
	var strap := bag.get_node("GrassShoulderStrap") as Node3D
	var strap_rest := strap.transform
	_check(stitch.begin(bag), "Sewing detaches the mounted bag")
	_check(bag.get_parent() == stitch and not stitch.done(), "The gesture owns the bag while sewing")
	var shot: Dictionary = stitch.shot()
	_check((shot.eye as Vector3).is_finite() and (shot.aim as Vector3).is_finite(), "The camera has finite local coordinates")
	_check(not stitch.advance(2.19) and not stitch.advance(0.0), "No upgrade is earned before the last contact")
	_check(stitch.advance(0.02) and not stitch.advance(0.2), "The last stitch is reported only once")
	_check(float(HANDS.stroke_at(HANDS.CONTACT).insert) > 0.99, "The earned contact occurs with the needle in the fabric")
	_check(not stitch.done() and not stitch.advance(10.0) and stitch.done(), "A long frame finishes without a second upgrade")
	stitch.finish()
	_check(bag.get_parent() is BoneAttachment3D and strap.transform.is_equal_approx(strap_rest),
		"Finishing restores the original mount and strap")
	_check(stitch.begin(bag), "The same satchel can be sewn again")
	_check(not stitch.advance(0.50), "A canceled early stitch has not earned an upgrade")
	stitch.finish()
	stitch.finish()
	_check(bag.get_parent() is BoneAttachment3D and strap.visible, "Cancellation and repeated cleanup restore the bag")
	_check(is_zero_approx(HANDS.lift_at(0.0)) and is_zero_approx(HANDS.lift_at(HANDS.TOTAL)),
		"The lift returns to the worn position at both ends")
	glen.free()
	quit(1 if failures else 0)
