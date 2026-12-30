extends "res://tests/sandboxed_test.gd"
## The repaired toy rests in the seated child's palms and returns to the bed.

const OPEN := preload("res://levels/act_i/opening.tscn")
const PALM := preload("res://features/character/chibi_pose_preset.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	opening.home.restore_discovered()
	opening._change_phase(&"home_complete")
	opening.set_player_position(Vector3(3.05, 3.0, -1.55))
	var quiet = opening.quiet
	quiet.advance(0.01, true, opening.player_position(), false)
	_check(quiet.sit_with_toy(opening.player_position()), "The child can sit with the toy")
	quiet.advance(2.3, true, opening.player_position(), false)
	var rig: Skeleton3D = opening.player_skeleton()
	rig.reset_bone_poses()
	quiet.apply_pose(rig)
	for side: String in ["_l", "_r"]:
		var hand := rig.find_bone("hand" + side)
		var palm := rig.global_transform * rig.get_bone_global_pose(hand) * PALM.station_palm_offset(rig, StringName("hand" + side)).origin
		var grip: Vector3 = opening.home.toy.global_transform * Vector3(-0.105 if side == "_l" else 0.105, 0.075, -0.025)
		var error := palm.distance_to(grip)
		var shoulder := rig.find_bone("upperarm" + side)
		var elbow := rig.find_bone("lowerarm" + side)
		var shoulder_at := rig.global_transform * rig.get_bone_global_pose(shoulder).origin
		var elbow_at := rig.global_transform * rig.get_bone_global_pose(elbow).origin
		print("MOVING_DAY_TOY_CONTACT ", side, " error=", error, " palm=", palm, " target=", grip,
			" shoulder=", shoulder_at, " forearm=", elbow_at, " actor=", opening.runner.global_transform)
		_check(error < 0.045, "The " + side + " palm cups the toy, error=" + str(error))
	quiet.cancel_idle()
	_check(opening.home.toy.global_position.distance_to(opening.home.TOY_BED) < 0.001, "The toy returns to the bed")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("MOVING_DAY_TOY_CONTACT ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
