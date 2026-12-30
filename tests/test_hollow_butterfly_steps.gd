extends "res://tests/sandboxed_test.gd"
## Alternate feet during both turns and roll over the planted rear toe.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const GESTURE := preload("res://features/character/finishes/butterfly_pose.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok: print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var chibi := CHIBI.instantiate() as Node3D
	root.add_child(chibi)
	var rig := chibi.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		_check(false, "Native skeleton exists")
		chibi.free()
		quit(1)
		return
	for turn: float in [-PI / 2., .95]:
		rig.reset_bone_poses()
		var first := "_r" if turn < 0. else "_l"
		var second := "_l" if turn < 0. else "_r"
		var first_foot := rig.find_bone("foot" + first)
		var second_foot := rig.find_bone("foot" + second)
		if mini(first_foot, second_foot) < 0:
			_check(false, "Native feet exist")
			continue
		var start_first := _toe(rig, first_foot)
		var start_second := _toe(rig, second_foot)
		var initial_ankle := rig.get_bone_global_pose(rig.find_bone("foot_r")).origin
		for time: float in [.22, .55, 2.83, 3.055, 2.65]:
			rig.reset_bone_poses()
			GESTURE.apply(rig, time, rig.global_transform * Vector3(0., .9, .55), turn)
			var root_phase := smoothstep(.04, .81, time) - smoothstep(2.68, 3.19, time)
			var root_rotation := Basis(Vector3.UP, turn * root_phase)
			var first_toe := root_rotation * _toe(rig, first_foot)
			var second_toe := root_rotation * _toe(rig, second_foot)
			if is_equal_approx(time, .22):
				_check(second_toe.distance_to(start_second) < .018 and first_toe.y > start_first.y + .020,
					"The first foot lifts while the second stays planted on entry")
			elif is_equal_approx(time, .55):
				var planted := Basis(Vector3.UP, turn) * start_first
				_check(first_toe.distance_to(planted) < .018 and second_toe.y > start_second.y + .020,
					"The second foot follows the turn after the first lands")
			elif is_equal_approx(time, 2.83):
				var planted := Basis(Vector3.UP, turn) * start_first
				var heel := 1. - smoothstep(2.72, 3.06, time)
				if first == "_r":
					planted += root_rotation * (Vector3.UP * .024 - Vector3.BACK * .135) * heel
				print("BUTTERFLY RETURN turn=", turn, " first=", first, " toe_error=", first_toe.distance_to(planted),
					" second_lift=", second_toe.y - start_second.y, " first_toe=", first_toe, " target=", planted,
					" second_toe=", second_toe, " second_start=", start_second)
				_check(first_toe.distance_to(planted) < .018 and second_toe.y > start_second.y + .020,
					"The return begins with the second foot")
			elif is_equal_approx(time, 3.055):
				_check(second_toe.distance_to(start_second) < .018 and first_toe.y > start_first.y + .020,
					"The first foot finishes the return")
			else:
				var front := first_toe if first == "_l" else second_toe
				var rear := second_toe if first == "_l" else first_toe
				var front_start := start_first if first == "_l" else start_second
				var rear_start := start_second if first == "_l" else start_first
				var delta := Basis(Vector3.UP, -turn) * (rear - Basis(Vector3.UP, turn) * rear_start)
				var rear_foot := rig.find_bone("foot_r")
				var ankle := rig.get_bone_global_pose(rear_foot).origin
				_check(front.distance_to(Basis(Vector3.UP, turn) * front_start) < .018 \
					and delta.z < -.085 and delta.y > .012 and ankle.y > initial_ankle.y + .025,
					"The front foot stays down as the rear foot draws back and rises")
	chibi.free()
	await process_frame
	print("HOLLOW BUTTERFLY STEPS ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _toe(rig: Skeleton3D, foot: int) -> Vector3:
	var rest := rig.get_bone_global_rest(foot)
	var local := rest.affine_inverse() * Vector3(rest.origin.x, 0., POSE.SOLE_TOE_Z)
	return rig.get_bone_global_pose(foot) * local
