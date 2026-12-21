extends "res://tests/sandboxed_test.gd"
## Exercise optional quiet performances without locking the playable body.

const QUIET := preload("res://features/act_opening/quiet_house.gd")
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
	var owner := Node3D.new()
	root.add_child(owner)
	var quiet := QUIET.new()
	owner.add_child(quiet)
	quiet.setup(owner)
	_check(quiet.has_node("DisconnectedTelevisionCord"), "Unplugged cord remains visible")
	_check(not quiet.use_remote(QUIET.REMOTE), "Remote is unavailable before the quiet phase")
	quiet.advance(1.0, false, QUIET.BEDROOM, false)
	_check(is_zero_approx(quiet.idle_time), "No idle before the family goodbye")
	quiet.advance(10.0, true, Vector3.ZERO, false)
	_check(is_zero_approx(quiet.seated_weight), "Standing elsewhere never seats the player")
	quiet.advance(0.1, true, QUIET.REMOTE, false)
	_check(quiet.can_use_remote(Vector3(-3.18, 0, -4.72)), "Original sofa-end approach can use the remote")
	_check(not quiet.use_remote(QUIET.BEDROOM), "Remote cannot be picked up across the house")
	_check(quiet.use_remote(QUIET.REMOTE), "Remote is optional and available nearby")
	_check(not quiet.use_remote(QUIET.REMOTE), "Remote cannot be duplicated")
	quiet.advance(1.0, true, QUIET.REMOTE, false)
	_check(quiet.remote_stage == &"aim", "First attempt points at the television")
	quiet.advance(1.0, true, QUIET.REMOTE, false)
	_check(quiet.remote_stage == &"aim_again", "Second attempt follows")
	quiet.advance(1.3, true, QUIET.REMOTE, false)
	_check(quiet.remote_stage == &"shake", "Remote shakes at the reflection")
	quiet.advance(1.0, true, QUIET.REMOTE, false)
	_check(quiet.remote_stage == &"put_back", "Remote returns to the sofa")
	quiet.advance(0.6, true, QUIET.REMOTE, false)
	_check(quiet.remote_stage == &"rest" and quiet.get_node("Remote").position.is_equal_approx(QUIET.REMOTE_REST),
		"Remote finishes at its original position")
	_check(quiet.use_remote(QUIET.REMOTE), "Remote can be tried again")
	quiet.advance(0.1, true, QUIET.REMOTE, true)
	_check(quiet.remote_stage == &"rest", "Movement immediately puts the remote back")
	for wait in [2.0, 4.0, 6.5, 8.0]:
		quiet.advance(wait, true, QUIET.BEDROOM, false)
		_check(quiet.idle_time > 0.0, "Bedroom idle advances at " + str(wait))
		quiet.advance(0.01, true, QUIET.BEDROOM, true)
		_check(is_zero_approx(quiet.idle_time) and is_zero_approx(quiet.seated_weight),
			"Movement cancels at " + str(wait))
	quiet.advance(8.0, true, QUIET.BEDROOM, false)
	_check(is_equal_approx(quiet.seated_weight, 1.0), "Stillness reaches the seated pose")
	var rig := Skeleton3D.new()
	owner.add_child(rig)
	var pelvis := rig.add_bone("pelvis")
	var spine := rig.add_bone("spine_01")
	var thigh := rig.add_bone("thigh_l")
	rig.set_bone_parent(spine, pelvis)
	rig.set_bone_parent(thigh, pelvis)
	var before := rig.get_bone_pose_rotation(thigh)
	quiet.apply_pose(rig)
	_check(not rig.get_bone_pose_rotation(thigh).is_equal_approx(before), "Seated clip changes the leg pose")
	quiet.cancel_idle()
	var seated := rig.get_bone_pose_rotation(thigh)
	quiet.apply_pose(rig)
	_check(rig.get_bone_pose_rotation(thigh).is_equal_approx(seated), "Cancelled pose stops overriding locomotion")
	quiet.advance(8.0, true, QUIET.BEDROOM, false)
	quiet.reset()
	_check(is_zero_approx(quiet.idle_time) and quiet.remote_stage == &"rest", "Replay clears quiet state")
	owner.queue_free()
	await process_frame
	print("ACT_I_QUIET ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
