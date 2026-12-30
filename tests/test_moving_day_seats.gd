extends "res://tests/sandboxed_test.gd"
## The small passenger sits on the rear cushion with room below the roof.

const RIDE := preload("res://features/act_opening/ride.gd")
const ROUTE := preload("res://levels/act_i/ride_route.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var ride := RIDE.new()
	ride.automatic = false
	ride.route_curve = ROUTE.make_curve()
	root.add_child(ride)
	for time: float in [0.0, 3.0, 15.0, 32.0]:
		ride.advance(time - ride.elapsed)
		var rig := ride._chibi.get_meta("rig") as Skeleton3D
		if rig == null:
			_check(false, "The seated passenger has a native skeleton")
			continue
		rig.reset_bone_poses()
		ride.apply_child_pose(rig)
		var local := ride.car_frame.affine_inverse() * rig.global_transform
		var points: Dictionary = {}
		for bone: String in ["pelvis", "head", "foot_l", "foot_r"]:
			var id := rig.find_bone(bone)
			if id >= 0:
				points[bone] = local * rig.get_bone_global_pose(id).origin
		if points.size() != 4:
			_check(false, "The seated passenger has a pelvis, head and feet")
			continue
		var hip: Vector3 = points.pelvis
		var head: Vector3 = points.head
		var left: Vector3 = points.foot_l
		var right: Vector3 = points.foot_r
		print("MOVING DAY SEAT t=", time, " hip=", hip, " head=", head, " feet=", left, " / ", right,
			" rear cushion top=0.86")
		_check(hip.is_finite() and hip.y >= 0.75 and hip.y <= 1.02 and hip.z >= 0.78 and hip.z <= 1.35,
			"The pelvis rests on the rear cushion")
		_check(head.y > hip.y + 0.23 and head.y < 1.68, "The head clears the roof")
		_check(absf(left.y - 0.057 - 0.86) < 0.045 and absf(right.y - 0.057 - 0.86) < 0.045 \
			and left.z >= 0.86 and right.z >= 0.86 and left.z < hip.z and right.z < hip.z,
			"The uneven sock soles rest on the rear cushion")
		if time == 0.0 or time == 32.0:
			for adult in [ride.mother, ride.father]:
				var to_car: Transform3D = ride.car_frame.affine_inverse() * adult.skeleton.global_transform
				var pelvis: Vector3 = to_car * adult._pose("hips").origin
				var foot_l: Vector3 = to_car * adult._pose("footl").origin
				var foot_r: Vector3 = to_car * adult._pose("footr").origin
				print("MOVING DAY ADULT SEAT t=", time, " actor=", adult.actor.name, " hip=", pelvis,
					" feet=", foot_l, " / ", foot_r)
				_check(pelvis.y > 0.84 and pelvis.y < 0.93 and pelvis.z > -0.42 and pelvis.z < 0.16,
					"The " + String(adult.actor.name) + " pelvis rests on the front cushion")
				_check(foot_l.y < 0.40 and foot_r.y < 0.40,
					"The " + String(adult.actor.name) + " feet remain on the floor")
	ride.queue_free()
	await process_frame
	print("MOVING DAY SEATS ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
