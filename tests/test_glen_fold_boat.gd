extends "res://tests/sandboxed_test.gd"
## The paper, hand marks and repaired seat can be sampled in either direction.

const BOAT := preload("res://features/hollow/glen/rain/fold_boat.gd")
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
	var boat := BOAT.new()
	var other := BOAT.new()
	root.add_child(boat)
	root.add_child(other)
	boat.fold(0.0, "2024", 2, "lilac", 0.0)
	boat.setup()
	other.setup()
	boat.setup()
	_check(boat.get_child_count() == 2, "Setup is idempotent")
	_check(boat._paper.mesh == other._paper.mesh and boat._ink != other._ink,
		"Boats share the paper mesh and keep their own ink")
	_check(boat._paper.mesh.get_blend_shape_count() == 4, "Four folds use five shared paper poses")
	_check(not boat._seat.visible and boat._ink.get_shader_parameter(&"line_shape") == 2
		and boat._ink.get_shader_parameter(&"line_marks") == 4,
		"The chosen line is printed before the boat is folded")
	var box: AABB = boat.bounds()
	var valid := true
	for pose in 5:
		for i in 6:
			valid = valid and box.has_point(BOAT._bottom(i, pose)) and box.has_point(BOAT._rim(i, pose))
	_check(valid, "All paper corners stay inside the local bounds")
	var bow: Vector3 = BOAT._rim(0, 4)
	var stern: Vector3 = BOAT._rim(3, 4)
	var port: Vector3 = BOAT._rim(4, 4)
	var starboard: Vector3 = BOAT._rim(2, 4)
	_check(absf(bow.z - stern.z - 0.59) < 0.001 and absf(starboard.x - port.x - 0.37) < 0.001,
		"The folded skiff is 59 by 37 centimetres")
	var previous := []
	for amount: float in [0.0, 0.13, 0.25, 0.38, 0.5, 0.63, 0.75, 0.88, 1.0]:
		boat.fold(amount, "2024", 2, "lilac", 1.0)
		var weight := 0.0
		for i in 4:
			weight += boat._paper.get_blend_shape_value(i)
		var eyes: Array[Vector3] = boat.bow_moorings()
		valid = valid and weight >= -0.001 and weight <= 1.001 and eyes.size() == 2
		valid = valid and eyes[0].is_finite() and eyes[1].is_finite() and eyes[0].distance_to(eyes[1]) > 0.01
		for stroke in 4:
			var line: Array[Vector3] = boat.crease(stroke)
			valid = valid and line.size() == 2 and line[0].is_finite() and line[1].is_finite()
			valid = valid and line[0].distance_to(line[1]) > 0.01
		previous = eyes
	_check(valid and previous.size() == 2, "Moving eyelets and four hand gestures remain finite")
	_check(boat._seat.visible and boat._ink.get_shader_parameter(&"mend") == 1.0,
		"The repaired fold reveals its wooden leaf seat and golden stitching")
	var seat: Transform3D = boat.seat_pose()
	_check(seat.origin.is_finite() and absf(seat.basis.determinant() - 1.0) < 0.001
		and (seat.basis * Vector3.BACK).dot(Vector3.BACK) > 0.999,
		"The frog has a stable forward-facing seat frame")
	boat.fold(0.38, "2024", 2, "lilac", 0.0)
	var back: Array[Vector3] = boat.bow_moorings()
	boat.fold(1.0, "2024", 2, "lilac", 1.0)
	boat.fold(0.38, "2024", 2, "lilac", 0.0)
	_check(not boat._seat.visible and boat.bow_moorings()[0].distance_to(back[0]) < 0.00001,
		"Unfolding returns the same contacts and removes the seat")
	boat.fold(NAN, "bad", 99, "unknown", INF)
	_check(boat._amount == 0.0 and boat._mark == "0000" and boat._mend == 0.0
		and boat._emblem == 2 and boat._dye == "", "Invalid input falls back to a closed plain sheet")
	var shot: Dictionary = boat.shot()
	var eye: Vector3 = shot.eye
	var aim: Vector3 = shot.aim
	_check(eye.is_finite() and aim.is_finite() and eye != aim and float(shot.fov) > 0.0,
		"The close camera has finite, distinct marks")
	boat.free()
	other.free()
	quit(1 if failures else 0)
