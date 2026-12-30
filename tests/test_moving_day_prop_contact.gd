extends "res://tests/sandboxed_test.gd"
## Measure the palms against the moving shoes, scarf and goggles.

const OPEN := preload("res://levels/act_i/opening.tscn")
const PALM := preload("res://features/character/chibi_pose_preset.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _palm(rig: Skeleton3D, side: String) -> Vector3:
	var hand := rig.find_bone("hand" + side)
	return rig.global_transform * rig.get_bone_global_pose(hand) * PALM.station_palm_offset(rig, StringName("hand" + side)).origin

func _measure(rig: Skeleton3D, side: String, target: Vector3, label: String) -> void:
	var error := _palm(rig, side).distance_to(target)
	var shoulder := rig.find_bone("upperarm" + side)
	var elbow := rig.find_bone("lowerarm" + side)
	var wrist := rig.find_bone("hand" + side)
	var root := rig.global_transform * rig.get_bone_global_pose(shoulder).origin
	var bend := rig.global_transform * rig.get_bone_global_pose(elbow).origin
	var hand := rig.global_transform * rig.get_bone_global_pose(wrist).origin
	print("MOVING_DAY_PROP_CONTACT ", label, " ", side, " error=", error,
		" shoulder=", root, " elbow=", bend, " wrist=", hand, " palm=", _palm(rig, side), " target=", target)
	if error > 0.08:
		failures += 1
		push_error("FAIL: " + label + " is outside the palm, error=" + str(error))

func _sample(gear, rig: Skeleton3D, time: float) -> void:
	gear.advance_prepare(time - gear.prepare_time)
	rig.reset_bone_poses()
	gear.apply_pose(rig)

func _run() -> void:
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	opening.home.restore_discovered()
	opening._change_phase(&"home_complete")
	opening.set_player_position(Vector3(1.65, 3.10, -1.68))
	var gear = opening.gear
	var rig: Skeleton3D = opening.player_skeleton()
	gear.begin_prepare(opening.player_position())
	_sample(gear, rig, 0.95)
	_measure(rig, "_r", gear._moving_trainers[0].global_position + Vector3.UP * 0.055, "first trainer")
	_sample(gear, rig, 1.90)
	_measure(rig, "_r", gear._moving_trainers[1].global_position + Vector3.UP * 0.055, "second trainer")
	_sample(gear, rig, 3.20)
	_measure(rig, "_l", gear._moving_scarf.global_transform * Vector3(-0.115, 0.015, 0), "scarf")
	_sample(gear, rig, 4.55)
	for side: String in ["_l", "_r"]:
		var x := -0.09 if side == "_l" else 0.09
		_measure(rig, side, gear._goggles.global_transform * Vector3(x, 0, 0), "goggles")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("MOVING_DAY_PROP_CONTACT ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
