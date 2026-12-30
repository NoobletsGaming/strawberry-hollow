extends "res://tests/sandboxed_test.gd"
## The rain leaf's visual spring and all local contact frames agree.

const LEAF := preload("res://features/hollow/glen/rain/tipping_leaf.gd")
const BOWL := preload("res://features/hollow/glen/rain/well_bowl.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

## Signed horizontal distance outside the bowl's outer profile at this height.
func _bowl_clearance(p: Vector3) -> float:
	var radius := Vector2(p.x, p.z).length()
	if p.y < 0.0 or p.y > 0.214 or radius > 0.43:
		return INF
	var a := atan2(p.x, p.z)
	var last := BOWL._body_point(4.0, a)
	for i in range(1, 33):
		var next := BOWL._body_point(lerpf(4.0, 20.0, float(i) / 32.0), a)
		if p.y >= last.y and p.y <= next.y and next.y > last.y:
			var t := (p.y - last.y) / (next.y - last.y)
			var edge := last.lerp(next, t)
			return radius - Vector2(edge.x, edge.z).length()
		last = next
	return INF

func _check_refill(leaf: LEAF) -> void:
	leaf.present(1.0, 0.0, 1, 1.0)
	for i in 10:
		leaf.advance(0.5, 12.0)
	var water: Vector3 = leaf.fill_point()
	_check(water.distance_to(Vector3(0.58525, 0.68232, -0.59963)) < 0.002,
		"The articulated basin settles at bowl height")
	_check(leaf.seated_world().is_equal_approx(leaf.to_global(water)),
		"The world-space water mark follows the mounted leaf")
	var stance: Transform3D = leaf.seat_stance()
	var frame: Transform3D = leaf.pour_pose()
	var bowl := BOWL.new()
	var spout: Vector3 = frame * bowl.spout()
	var grip: Vector3 = frame * bowl.grip_pose().origin
	_check(spout.distance_to(leaf.pour_point() + Vector3.UP * 0.12) < 0.001,
		"The suggested bowl spout sits over the receiving slope")
	_check(grip.y < 0.88 and Vector2(grip.x, grip.z).distance_to(Vector2(stance.origin.x, stance.origin.z)) < 0.25,
		"The bowl handle is close to the supported stance")
	_check(absf(frame.basis.determinant() - 1.0) < 0.001 and leaf.pour_tilt() < 0.0,
		"The bowl frame is a proper rotation with a downward spout")
	var inverse := frame.affine_inverse()
	var clearance := INF
	for i in 101:
		for j in 61:
			var p: Vector3 = leaf._deform(LEAF._blade_point(float(i) / 100.0, float(j) / 30.0 - 1.0, false))
			clearance = minf(clearance, _bowl_clearance(inverse * p))
	_check(clearance > 0.015, "The bowl clears the leaf margin at full dip")
	bowl.free()

	# The supported approach clears both the blade and the stem at all loads.
	var blade_gap := INF
	var stem_gap := INF
	var determinant := INF
	for k in 5:
		leaf._seat = float(k) / 4.0
		for s in 5:
			var foot := Vector3(0.69, 0, 0.66).lerp(Vector3(1.10, 0, 0.35), float(s) / 4.0)
			for i in 21:
				var p: Vector3 = leaf._deform(LEAF._stem_point(float(i) / 20.0))
				stem_gap = minf(stem_gap, Vector2(p.x - foot.x, p.z - foot.z).length())
				for j in 9:
					var q: Vector3 = leaf._deform(LEAF._blade_point(float(i) / 20.0, float(j) / 4.0 - 1.0, false))
					blade_gap = minf(blade_gap, Vector2(q.x - foot.x, q.z - foot.z).length())
		var at: Vector3 = leaf._legacy_deform(LEAF._stem_point(0.68))
		var origin: Vector3 = leaf._dip(at)
		var dx: Vector3 = (leaf._dip(at + Vector3.RIGHT * 0.001) - origin) / 0.001
		var dy: Vector3 = (leaf._dip(at + Vector3.UP * 0.001) - origin) / 0.001
		var dz: Vector3 = (leaf._dip(at + Vector3.BACK * 0.001) - origin) / 0.001
		determinant = minf(determinant, dx.dot(dy.cross(dz)))
	_check(stem_gap > 0.50 and blade_gap > 0.55, "The supported walk clears the living plant")
	_check(determinant > 0.7, "The spring deformation does not fold the stem")
	leaf._seat = 1.0
	leaf.present(1.0, 0.0, 1, 0.0)
	for i in 10:
		leaf.advance(0.5, 12.0)
	_check(leaf.fill_point().distance_to(LEAF.WATER_CENTRE) < 0.002, "The leaf springs back after filling")
	leaf.present(1.0, 0.0, 1, NAN)
	_check(leaf._seat_target == 0.0, "An invalid seat request is ignored")

func _run() -> void:
	var leaf := LEAF.new()
	var other := LEAF.new()
	root.add_child(leaf)
	root.add_child(other)
	# Calling present before setup is safe and retained.
	leaf.present(0.6, 0.0, 1)
	leaf.setup()
	other.setup()
	leaf.setup()
	_check(leaf.get_child_count() == 6 and other.get_child_count() == 6,
		"Setup is idempotent and creates the leaf, basin and four beads")
	var a := leaf.get_child(0) as MeshInstance3D
	var b := other.get_child(0) as MeshInstance3D
	_check(a.mesh == b.mesh and a.material_override != b.material_override,
		"Leaves share geometry with independent spring materials")
	_check(leaf._pool.visible and not other._pool.visible,
		"Each basin has its own fill")
	var rest: Vector3 = leaf.tip()
	_check(rest.distance_to(Vector3(0, 1.17, -0.92)) < 0.002,
		"The resting tip sits above the far side of the root")
	var stance: Transform3D = leaf.stance()
	_check(stance.origin.is_finite() and (stance.basis * Vector3.FORWARD).dot(Vector3.FORWARD) > 0.999,
		"The dry stance faces negative Z")
	leaf.present(1.0, 1.0, 2)
	leaf.advance(0.08, 12.0)
	var moving: Vector3 = leaf.tip()
	_check(moving.distance_to(rest) > 0.01 and moving.y > 0.90,
		"The leaf leans gradually under a load")
	for i in 8:
		leaf.advance(0.5, 12.0)
	var tipped: Vector3 = leaf.tip()
	_check(tipped.is_finite() and tipped.y > 0.84 and tipped.y < 0.90
		and tipped.z < -1.08 and tipped.z > -1.16,
		"The loaded tip clears the ground and points downstream")
	var grip: Transform3D = leaf.grip_pose()
	_check(grip.origin.is_finite() and absf(grip.basis.determinant() - 1.0) < 0.001
		and grip.origin.distance_to(stance.origin) < 0.85,
		"The two-palm frame is reachable and unmirrored")
	_check(leaf._surface.get_shader_parameter(&"bend") == leaf._bend
		and leaf._surface.get_shader_parameter(&"season") == 2,
		"The visible bend and season use the current pose")
	_check(not other._pool.visible and other.tip().distance_to(rest) < 0.002,
		"One leaf does not move or fill another")
	leaf.present(0.0, 0.0, 0)
	for i in 10:
		leaf.advance(0.5, 9.0)
	_check(leaf.tip().distance_to(rest) < 0.002 and not leaf._pool.visible,
		"The stem springs back and the empty basin hides")
	leaf.present(NAN, INF, 99)
	var before: Vector3 = leaf.tip()
	leaf.advance(INF, NAN)
	_check(leaf.tip().is_finite() and leaf.tip().distance_to(before) < 0.00001
		and leaf._fill == 0.0 and leaf._target == 0.0 and leaf._season == 3,
		"Non-finite inputs cannot corrupt the pose")
	var shot: Dictionary = leaf.shot()
	var eye: Vector3 = shot.eye
	var aim: Vector3 = shot.aim
	_check(eye.is_finite() and aim.is_finite() and eye != aim and float(shot.fov) > 0.0,
		"The close camera has finite distinct marks")
	leaf.position = Vector3(2, 3, -4)
	_check_refill(leaf)
	leaf.free()
	other.free()
	quit(1 if failures else 0)
