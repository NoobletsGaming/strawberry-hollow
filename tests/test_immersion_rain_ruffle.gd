extends "res://tests/sandboxed_test.gd"
## The shelter is an additive shoulder gesture on the existing wren rig.

const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const RUFFLE := preload("res://features/hollow/immersion/shelter/ruffle.gd")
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
	var bird := WREN.new()
	root.add_child(bird)
	bird.setup(0)
	bird.pose(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	var gesture := RUFFLE.new()
	var left: Node3D = bird._wings[0]
	var right: Node3D = bird._wings[1]
	var left_rest := left.basis
	var right_rest := right.basis
	var shoulder := right.position
	var soles: PackedVector3Array = bird.soles()
	var body: Transform3D = bird._body.transform
	var rest: Vector3 = gesture.pose(bird, 1, 0.0, 1.0)
	var tip: Vector3 = gesture.pose(bird, 1, 1.0, 0.0)
	var raised := right.basis
	_check(tip.y > rest.y + 0.10 and tip.x > rest.x + 0.07, "The selected primary lifts and moves outward")
	_check(right.position.is_equal_approx(shoulder) and left.basis.is_equal_approx(left_rest),
		"The shoulder stays attached and the opposite wing stays folded")
	_check(bird.soles() == soles and bird._body.transform.is_equal_approx(body), "The body and feet stay planted")
	var expected: Vector3 = bird._rig.transform * (bird._body.transform *
		(right.transform * Vector3(0.004, -0.105, 0.790)))
	_check(tip.is_equal_approx(expected), "The returned point follows the primary in bird coordinates")
	var repeated: Vector3 = gesture.pose(bird, 1, 1.0, 0.0)
	_check(repeated.is_equal_approx(tip) and right.basis.is_equal_approx(raised), "Repeated calls do not accumulate rotation")
	var flick_a: Vector3 = gesture.pose(bird, 1, 1.0, -1.0)
	var flick_b: Vector3 = gesture.pose(bird, 1, 1.0, 1.0)
	_check(flick_a.distance_to(flick_b) > 0.04, "The signed flick moves the tip through a small arc")
	var other_tip: Vector3 = gesture.pose(bird, -1, 1.0, 0.0)
	_check(right.basis.is_equal_approx(right_rest) and other_tip.x < 0.0 and
			absf(other_tip.x + tip.x) < 0.002 and absf(other_tip.y - tip.y) < 0.002,
		"Changing sides restores the first wing and mirrors the gesture")
	var wing_mesh := (bird._wing_surfaces[0] as MeshInstance3D).mesh
	var vertices: PackedVector3Array = wing_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var clear := true
	for vertex in vertices:
		var in_body: Vector3 = left.transform * vertex
		clear = clear and in_body.x < -0.12
	_check(clear, "Raised feathers remain on their own side of the body")
	gesture.release()
	_check(left.basis.is_equal_approx(left_rest) and right.basis.is_equal_approx(right_rest), "Release restores the folded wings")
	gesture.pose(bird, 1, 1.0, 0.0)
	bird.pose(1.0, 0.0, 0.0, 0.0, 1.0, PI * 0.5, 0.0, 0.0, 0.0)
	var flight_basis := right.basis
	gesture.release()
	_check(right.basis.is_equal_approx(flight_basis), "Release never overwrites a newer flight pose")
	gesture.pose(bird, 1, 1.0, 0.0)
	_check(right.basis.is_equal_approx(flight_basis), "The gesture yields to flight")
	bird.pose(2.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	var peck_basis := right.basis
	gesture.pose(bird, 1, 1.0, 0.0)
	_check(right.basis.is_equal_approx(peck_basis), "The gesture yields to a ground peck")
	bird.pose(3.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
	var turned_basis := right.basis
	gesture.pose(bird, 1, 1.0, 0.0)
	_check(right.basis.is_equal_approx(turned_basis), "The gesture yields when the head turns toward the shoulder")
	_check(not gesture.pose(bird, 0, 1.0, 0.0).is_finite() and
			not gesture.pose(bird, 1, NAN, 0.0).is_finite(), "Invalid inputs return no drip point")
	gesture.release()

	bird.free()
	await process_frame
	quit(1 if failures else 0)
