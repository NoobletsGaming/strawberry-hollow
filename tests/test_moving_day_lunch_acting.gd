extends "res://tests/sandboxed_test.gd"
## The three attempts have distinct gestures, gaze and a brief response.

const LUNCH := preload("res://features/act_opening/lunch.gd")
const SEATED := preload("res://features/act_opening/seated_chibi.gd")

class StageStub:
	extends Node3D
	var mother := Node3D.new()
	var father := Node3D.new()
	func _init() -> void:
		add_child(mother)
		add_child(father)
	func close_door(_amount: float) -> void:
		pass

class OpeningStub:
	extends Node3D
	var stage := StageStub.new()
	var runner := Node3D.new()
	var sequence_camera := Camera3D.new()
	func _init() -> void:
		add_child(stage)
		add_child(runner)
		add_child(sequence_camera)
	func _disable_runner() -> void:
		pass

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _bone(rig: Skeleton3D, label: String) -> Transform3D:
	return rig.global_transform * rig.get_bone_global_pose(rig.find_bone(label))

func _trace_probe(lunch, rig: Skeleton3D, t: float) -> void:
	lunch.elapsed = t
	lunch._update()
	var target: Vector3 = lunch.to_global(LUNCH.sharing_target(t))
	var upper := rig.get_bone_global_pose(rig.find_bone("upperarm_l"))
	var lower := rig.get_bone_global_pose(rig.find_bone("lowerarm_l"))
	var hand := rig.get_bone_global_pose(rig.find_bone("hand_l"))
	var fingertip := SEATED.finger_tip_local(rig, "l", "index")
	var local_target := rig.to_local(target)
	var paper_point: Vector3 = lunch._panels[1].to_local(target)
	var arm_length := upper.origin.distance_to(lower.origin) + lower.origin.distance_to(hand.origin)
	_check(fingertip.distance_to(local_target) < 0.020, "The fingertip stays on the map at %.2f" % t)
	_check(paper_point.x >= 0.0 and paper_point.x <= 0.099 and absf(paper_point.z) <= 0.105
		and absf(paper_point.y) < 0.015, "The trace stays on the open map at %.2f" % t)
	for x: float in [0.0, 0.297]:
		for z: float in [-0.105, 0.105]:
			var corner: Vector3 = lunch.to_local(lunch._note.to_global(Vector3(x, 0, z)))
			_check(corner.x >= 1.70 and corner.x <= 3.40 and corner.z >= -5.45 and corner.z <= -4.45,
				"The map rests entirely on the tabletop at %.2f" % t)
	print("LUNCH TRACE t=", t, " target_world=", target, " target_local=", local_target,
		" shoulder_local=", upper.origin, " tip_local=", fingertip, " tip_world=", rig.to_global(fingertip),
		" shoulder_target=", upper.origin.distance_to(local_target), " arm_length=", arm_length,
		" target_error=", fingertip.distance_to(local_target), " weight=", LUNCH.sharing_beat(t).strength)

func _run() -> void:
	var opening := OpeningStub.new()
	root.add_child(opening)
	var lunch := LUNCH.new()
	opening.add_child(lunch)
	lunch.start(opening)
	var rig: Skeleton3D = lunch._child_rig
	lunch.elapsed = 6.1
	lunch._update()
	var hip := (_bone(rig, "thigh_l").origin + _bone(rig, "thigh_r").origin) * 0.5
	var knee := (_bone(rig, "calf_l").origin + _bone(rig, "calf_r").origin) * 0.5
	var foot := (_bone(rig, "foot_l").origin + _bone(rig, "foot_r").origin) * 0.5
	print("LUNCH_SEAT hip=", hip, " knee=", knee, " foot=", foot, " seat_top=0.477")
	_check(knee.x > hip.x + 0.07 and foot.y < knee.y and foot.y > 0.0,
		"Chibi's knees project beyond the seat and her feet hang below them")
	lunch.elapsed = 7.9
	lunch._update()
	var resting := _bone(rig, "hand_r").origin
	lunch.elapsed = 9.2
	lunch._update()
	var pointing := _bone(rig, "hand_r").origin
	var window_head := _bone(rig, "head").basis.orthonormalized()
	_check(lunch.attempt_count == 1 and pointing.distance_to(resting) > 0.10,
		"The first attempt points out the window")
	var mum_look := _bone(lunch.mother.skeleton, "head").basis.orthonormalized()
	lunch.elapsed = 9.7
	lunch._update()
	var mum_back := _bone(lunch.mother.skeleton, "head").basis.orthonormalized()
	_check(mum_look.get_rotation_quaternion().angle_to(mum_back.get_rotation_quaternion()) > 0.08,
		"Mum briefly notices Chibi before returning to the plan")
	_trace_probe(lunch, rig, 12.35)
	var trace_start := _bone(rig, "hand_l").origin
	var paper_head := _bone(rig, "head").basis.orthonormalized()
	_trace_probe(lunch, rig, 12.85)
	_trace_probe(lunch, rig, 13.4)
	var trace_end := _bone(rig, "hand_l").origin
	_check(lunch.attempt_count == 2 and trace_start.distance_to(trace_end) > 0.025,
		"The second attempt traces across the paper")
	_check(window_head.get_rotation_quaternion().angle_to(paper_head.get_rotation_quaternion()) > 0.10,
		"Chibi's gaze follows the view and the paper separately")
	lunch.elapsed = 16.5
	lunch._update()
	var quiet_hand := _bone(rig, "hand_l").origin
	lunch.elapsed = 17.8
	lunch._update()
	var lowered := _bone(rig, "hand_l").origin
	_check(lunch.attempt_count == 3 and quiet_hand.distance_to(lowered) > 0.035,
		"The final attempt lowers her hand again")
	_check(LUNCH.sharing_beat(9.2).strength > LUNCH.sharing_beat(12.7).strength
		and LUNCH.sharing_beat(12.7).strength > LUNCH.sharing_beat(16.5).strength,
		"The three attempts grow quieter")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("MOVING_DAY_LUNCH_ACTING ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
