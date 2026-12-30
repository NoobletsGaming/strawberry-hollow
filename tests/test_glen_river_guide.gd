extends "res://tests/sandboxed_test.gd"
## Geometry and pose contract for the little river damselfly.

const GUIDE := preload("res://features/hollow/glen/visitors/reed/river_guide.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var guide := GUIDE.new()
	root.add_child(guide)
	_check(not guide.face_point().is_finite() and guide.feet().is_empty(), "Unbuilt guide has no landmarks")
	guide.setup()
	var children := guide.get_child_count()
	guide.setup()
	_check(guide.get_child_count() == children, "Setup is idempotent")
	_check(guide._wings.size() == 4 and guide._tail.size() == 8, "Four wings and eight articulated tail segments")
	_check(guide.face_point().is_finite() and guide.face_point().z > 0.11, "Face points forward")
	var feet: Array[Vector3] = guide.feet()
	_check(feet.size() == 6, "Six hooked feet have landmarks")
	for foot: Vector3 in feet:
		_check(absf(foot.y - 0.0008) < 0.0001, "Resting toes contact the rail plane")
	_check(not guide.foot_point(6).is_finite(), "Invalid feet have no landmark")
	for hinge: Node3D in guide._wings:
		_check(hinge.basis.x.dot(Vector3.FORWARD) > 0.97, "Resting wings lie along the abdomen")
		_check(absf(hinge.basis.determinant() - 1.0) < 0.001, "Folded wing frame is orthonormal")
	var base: Vector3 = GUIDE._wing_point(0, 0.0, 0.0)
	var tip: Vector3 = GUIDE._wing_point(0, 0.0, 1.0)
	var rim: Vector3 = GUIDE._wing_point(0, 1.0, 0.5)
	var mid: Vector3 = GUIDE._wing_point(0, 0.0, 0.5)
	_check(absf(tip.distance_to(base) - 0.195) < 0.001, "Forewing has the intended length")
	_check(rim.distance_to(mid) > 0.012, "Membrane has a broad rounded centre")
	guide.act("fly", 1.0, Vector3(0.8, 0.35, 1.0))
	for i in range(50):
		guide.advance(0.04, 15.0)
	_check(guide._fold < 0.01 and guide._air > 0.99, "Flight opens the wings smoothly")
	var left: Node3D = guide._wings[0]
	var right: Node3D = guide._wings[1]
	var span := absf((left.transform * tip).x - (right.transform * tip).x)
	_check(span > 0.33 and span < 0.44, "Open wings span the intended width")
	for i in range(6):
		_check(guide.foot_point(i).y > 0.002, "Flight tucks the feet above the rail")
	guide.act("settle", 1.0)
	for i in range(50):
		guide.advance(0.04, 15.0)
	guide.act("greet", 1.0, Vector3(0.8, 0.35, 1.0))
	for i in range(50):
		guide.advance(0.04, 15.0)
	_check(guide.face_point().x > 0.005, "The face turns toward a nearby friend")
	_check(guide.foot_point(0).y > 0.01 and guide.foot_point(1).y > 0.01, "Forefeet lift for a greeting")
	for i in range(2, 6):
		_check(absf(guide.foot_point(i).y - 0.0008) < 0.0001, "Four feet stay planted during greeting")
	guide.act("rest", 0.0)
	for i in range(50):
		guide.advance(0.04, 15.0)
	for foot: Vector3 in guide.feet():
		_check(foot.is_finite() and absf(foot.y - 0.0008) < 0.0001, "Rest restores the grip")
	guide.free()
	if failures == 0:
		print("PASS: Glen river guide geometry and poses")
	quit(1 if failures else 0)
