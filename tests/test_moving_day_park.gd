extends "res://tests/sandboxed_test.gd"
## The field and its painted lines follow the same grade as the loose ball.

const PITCH := preload("res://levels/act_i/sunlit_hollow/pitch.gd")
const PARK := preload("res://levels/act_i/sunlit_hollow/park.gd")

class SlopedGrade:
	extends RefCounted
	func height(x: float, z: float) -> float:
		return 0.015 * x - 0.008 * z

class FlatGrade:
	extends RefCounted
	func height(_x: float, _z: float) -> float:
		return 0.0

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var park := PARK.new()
	for p: Vector3 in [Vector3(10, 0, 8), Vector3(62, 0, 7)]:
		var placement := Transform3D(Basis(Vector3.UP, 0.7).scaled(Vector3.ONE * 1.6), p)
		var low: Transform3D = park.low_verge(placement)
		_check(low.origin == p and low.basis.y.length() * 1.12 <= 0.411,
			"Near-path shrubs stay below the camera")
	var high := Transform3D(Basis.IDENTITY, Vector3(32, 0, 13))
	_check(park.low_verge(high).is_equal_approx(high), "The back of the verge keeps its height")
	park.free()
	var grade := SlopedGrade.new()
	var pitch := PITCH.new()
	pitch._grade = Callable(grade, "height")
	var field := pitch._graded_turf()
	var arrays := field.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var follows := points.size() > 1000
	for point: Vector3 in points:
		var expected := grade.height(point.x + 42.0, point.z - 17.0) + 0.016
		if absf(point.y - expected) > 0.0001:
			follows = false
			break
	_check(follows, "The painted turf follows the surveyed slope")
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var smooth_slope := normals.size() == points.size()
	for normal: Vector3 in normals:
		if normal.y < 0.99:
			smooth_slope = false
			break
	_check(smooth_slope, "Turf normals stay smooth across the slope")
	for variant in 3:
		var tuft := pitch._grass_tuft(variant)
		_check(tuft.get_surface_count() == 1 and tuft.get_aabb().size.y < 0.08
			and tuft.get_aabb().size.y > 0.025, "Mown grass stays short above the turf")
		var clover := pitch._field_clover_mesh(variant)
		_check(clover.get_surface_count() == 1 and clover.get_aabb().size.y < 0.08
			and clover.get_aabb().size.y > 0.035, "Clover stays below the mowing height")
	_check(pitch._field_painted(42.0, -8.0) and pitch._field_painted(46.0, -17.0)
		and not pitch._field_painted(34.0, -7.0), "Flowers leave the field markings clear")
	# Sweep a child-sized capsule across the opening and across the rail.
	var flat := FlatGrade.new()
	pitch._grade = Callable(flat, "height")
	pitch.root = Node3D.new()
	root.add_child(pitch.root)
	pitch.build_rail()
	await physics_frame
	await physics_frame
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.18
	capsule.height = 1.1
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = capsule
	sweep.motion = Vector3(0, 0, -4.0)
	var space := pitch.root.get_world_3d().direct_space_state
	sweep.transform = Transform3D(Basis.IDENTITY, Vector3(42, 0.56, 4.5))
	_check(space.cast_motion(sweep)[0] > 0.99, "The field entrance is wide enough to walk through")
	sweep.transform = Transform3D(Basis.IDENTITY, Vector3(35, 0.56, 4.5))
	_check(space.cast_motion(sweep)[0] < 0.8, "The timber stops a walk outside the entrance")
	pitch.root.queue_free()
	print("MOVING_DAY_PARK ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
