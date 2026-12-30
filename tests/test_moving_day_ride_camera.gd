extends "res://tests/sandboxed_test.gd"
## The tracking lens stays clear of the car and follows a continuous path.

const RIDE := preload("res://features/act_opening/ride.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var ride := RIDE.new()
	# The opening shot is deliberately inside the passenger compartment. Check
	# the registered lens and the child-height landmarks before the street track.
	for tick in 101:
		var time := RIDE.CABIN_CUT * float(tick) / 100.0
		var lens := RIDE.cabin_lens(time)
		var eye: Vector3 = lens[0]
		var focus: Vector3 = lens[1]
		var fov: float = lens[2]
		# The front seatback ends at z=0.185 and the window pillar at z=0.34.
		# Stay inboard and behind both so neither obscures the child's hands.
		_check(eye.x > 0.42 and eye.x < 0.60 and eye.y > 1.38 and eye.y < 1.50 and eye.z > 0.20 and eye.z < 0.32,
			"The opening lens clears the front seatback and window pillar")
		_check(fov >= 88.0 and fov <= 94.0, "The cabin view includes Chibi's lap")
		var frame := Basis.looking_at(focus - eye, Vector3.UP).inverse()
		var half_height := tan(deg_to_rad(fov * 0.5))
		for landmark: Vector3 in [Vector3(0.48, 1.72, 1.075), Vector3(0.59, 0.92, 0.98)]:
			var projected := frame * (landmark - eye)
			_check(projected.z < 0.0 and absf(projected.y / -projected.z) < half_height \
				and absf(projected.x / -projected.z) < half_height * 16.0 / 9.0,
				"Chibi's face and socks fit vertically in the opening shot")
	var source: ArrayMesh = preload("res://levels/act_i/sunlit_hollow/motorcar.gd").new().load_model()
	var shell: ArrayMesh = preload("res://features/act_opening/cabin_shell.gd").build(source)
	_check(shell.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() < source.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size(),
		"The story shell opens the deck without modifying the exterior source")
	for surface: int in [1, 2, 3, 7]:
		_check(shell.surface_get_arrays(surface)[Mesh.ARRAY_INDEX] == source.surface_get_arrays(surface)[Mesh.ARRAY_INDEX],
			"Exterior surface %d is unchanged" % surface)
	_check(is_equal_approx(RIDE.shot_cover(RIDE.CABIN_CUT), 1.0), "The cut is fully covered")
	_check(is_zero_approx(RIDE.shot_cover(0.0)) and is_zero_approx(RIDE.shot_cover(RIDE.CABIN_CUT + 0.3)),
		"The transition leaves both shots clear")
	var marks: Array = RIDE.CAMERA_MARKS
	for i in range(marks.size() - 1):
		for tick in 101:
			var t := float(tick) / 100.0
			var eye: Vector3 = ride._camera_point(i, 1, t)
			var focus: Vector3 = ride._camera_point(i, 2, t)
			# A conservative envelope around the roof, body and windows.
			var hits_body := absf(eye.x) < 1.10 and absf(eye.z) < 2.25 and eye.y < 2.15
			_check(not hits_body, "Lens clears the car on segment %d" % i)
			_check(eye.distance_to(focus) > 1.5, "Lens retains a usable focus distance")
		if i > 0:
			var before: Vector3 = ride._camera_point(i - 1, 1, 1.0)
			var after: Vector3 = ride._camera_point(i, 1, 0.0)
			_check(before.is_equal_approx(after), "Camera joins at mark %d" % i)
			var dt_before: float = marks[i][0] - marks[i - 1][0]
			var dt_after: float = marks[i + 1][0] - marks[i][0]
			var velocity_before: Vector3 = (before - ride._camera_point(i - 1, 1, 0.999)) / (dt_before * 0.001)
			var velocity_after: Vector3 = (ride._camera_point(i, 1, 0.001) - after) / (dt_after * 0.001)
			_check(velocity_before.distance_to(velocity_after) < 0.04, "Camera velocity joins at mark %d" % i)
	ride.free()
	print("MOVING_DAY_RIDE_CAMERA ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
