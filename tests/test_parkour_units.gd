extends "res://tests/sandboxed_test.gd"

var _failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		printerr("FAIL ", message)

func _run() -> void:
	_test_two_bone_ik()
	_test_rope_swing_solver()
	_test_running_wind_ribbon()
	print("Parkour unit failures: ", _failed)
	quit(1 if _failed else 0)

func _test_running_wind_ribbon() -> void:
	var anchor := Node3D.new()
	anchor.position = Vector3(-30.0, 0.65, 18.0)
	anchor.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ribbon := WindRibbon.new()
	anchor.add_child(ribbon)
	root.add_child(anchor)
	ribbon.set_process(false)

	var tail_lengths: Array[float] = []
	var head_aligned := true
	for fps: int in [30, 60]:
		ribbon.clear_trail()
		anchor.position = Vector3(-30.0, 0.65, 18.0)
		var delta := 1.0 / fps
		ribbon.set_emitting(true)
		ribbon._process(delta)
		for i in fps:
			anchor.position.z -= 7.8 * delta
			ribbon._process(delta)
			head_aligned = head_aligned and ribbon.to_global(ribbon._head).is_equal_approx(anchor.global_position)
		if not ribbon._points.is_empty():
			tail_lengths.append(ribbon._head.distance_to(ribbon._points.back()))

	_assert_true(head_aligned, "Running wind head stays on the anchor away from world origin")
	_assert_true(tail_lengths.size() == 2 and absf(tail_lengths[0] - tail_lengths[1]) < 0.02,
		"Running wind keeps its trail length at 30 and 60 FPS")
	ribbon.set_emitting(false)
	ribbon._process(0.40)
	_assert_true(ribbon.mesh.get_surface_count() == 0, "Running wind fades out after emission stops")

	ribbon.set_emitting(true)
	ribbon._process(0.02)
	ribbon.clear_trail()
	_assert_true(ribbon.mesh.get_surface_count() == 0 and ribbon._points.is_empty(),
		"Clearing the wind trail removes its mesh and saved world positions")
	anchor.free()


func _test_rope_swing_solver() -> void:
	var angle := 0.0
	var vel := 0.0
	var rope_len := 2.40
	var max_ang := deg_to_rad(56.0)
	var max_seen := 0.0
	for _i in 240:
		var pump := 1.0 if vel >= 0.0 else -1.0
		var r := ParkourSwingSolver.advance(1.0 / 60.0, angle, vel, rope_len, pump, 3.4, max_ang)
		angle = r.x
		vel = r.y
		max_seen = maxf(max_seen, absf(angle))
	_assert_true(is_finite(angle) and is_finite(vel), "ParkourSwingSolver remains finite over 240 pumping steps")
	_assert_true(max_seen > deg_to_rad(15.0) and max_seen < deg_to_rad(86.0), "ParkourSwingSolver builds swing arc (%.1f deg) and stays energy-bounded" % rad_to_deg(max_seen))

func _test_two_bone_ik() -> void:
	var upper := Transform3D(Basis.IDENTITY, Vector3(0.0, 1.0, 0.0))
	var lower := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.7, 0.0))
	var tip := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.4, 0.0))
	var target := Vector3(0.25, 0.65, -0.25)
	var result := ShTwoBoneIK.solve_chain(upper, lower, tip, target, Vector3.BACK)
	var solved: Transform3D = result["tip"]
	_assert_true(solved.origin.distance_to(target) < 0.002, "Two-bone IK reaches a supported target")
	var far := ShTwoBoneIK.solve_chain(upper, lower, tip, Vector3(0.0, 3.0, 0.0), Vector3.BACK, 0.05)
	var clamped: Transform3D = far["tip"]
	_assert_true(clamped.origin.is_finite() and clamped.origin.distance_to(upper.origin) <= 0.66,
		"Two-bone IK clamps an unreachable target")
