extends "res://tests/sandboxed_test.gd"
## Exercise the contact sampler without a camera, actor or renderer readback.

const EARTH := preload("res://features/hollow/bank/earth_contact.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _height(x: float, _z: float) -> float:
	return maxf(0.0, -x / 3.0 - 0.012)


func _point(x: float, z: float = 0.0) -> Vector3:
	return Vector3(x, maxf(EARTH.FLOOR_Y, _height(x, z)), z)


func _run() -> void:
	var earth := EARTH.new()
	get_root().add_child(earth)
	_check(not earth.mount(Callable()), "Missing height cannot create a surface")
	_check(earth.mount(_height), "The bank surface mounts")
	_check(not earth.mount(_height), "Mounting twice does not duplicate batches")
	_check(earth.get_child_count() == 2, "Scuffs and crumbs use two batches")
	var scuff := earth._trace.mesh.get_faces()
	var level := true
	for i in range(0, scuff.size(), 3):
		# Godot draws clockwise fronts. The camera above the slide must see
		# the lit top, including the narrow corner of the pressed clay.
		var a := scuff[i]
		var face := (scuff[i+2] - a).cross(scuff[i+1] - a)
		level = level and face.y > 0.01 and absf(face.x)+absf(face.z) < 0.00001
	_check(level and scuff.size()==27, "All nine torn edges face the light")
	_check(earth.find_children("*", "CollisionObject3D", true, false).is_empty(), "The finish adds no collisions")
	_check(EARTH.wants_contact(0.4) and EARTH.wants_contact(5.2)
		and not EARTH.wants_contact(3.4) and not EARTH.wants_contact(8.0), "Only slide and landing can disturb soil")
	earth.advance(0.2, Vector3.INF, 20.0)
	_check(earth._stamps == 0, "Missing contact leaves the ground untouched")
	for i in 70:
		var f := float(i) / 69.0
		earth.advance(0.10 + 1.60 * f, _point(lerpf(-6.0, -1.36, f)), 20.0)
	_check(earth._zones == 7 and earth._stamps == 9 and earth._stamps <= EARTH.MAX_STAMPS,
		"The slide leaves three compact, overlapping patches with no connecting dots")
	_check(not earth._flying.is_empty() and earth._flying.size() <= EARTH.MAX_CHIPS, "The slide lifts a few bounded crumbs")
	var count: int = earth._stamps
	earth.advance(3.4, _point(-0.713, 0.095), 20.0)
	_check(earth._stamps == count and earth._flying.is_empty(), "The carving and hand beat remain clear")
	_check(is_equal_approx(earth._surface(0.2, 0.0), EARTH.FLOOR_Y)
		and is_equal_approx(earth._surface(-3.0, 0.0), _height(-3.0, 0.0)), "Both floor surfaces are sampled")
	earth.advance(5.2, _point(0.03), 1.0)
	_check(earth._landing and earth._stamps == count + 3, "The miniature landing leaves one smaller patch")
	earth.advance(10.0, Vector3.INF, 1.0)
	_check(earth._flying.is_empty() and is_equal_approx(float(earth._trace_material.get_shader_parameter(&"elapsed")), 10.0),
		"Crumbs settle and the trace fades before free play")
	earth.advance(0.0)
	_check(earth._stamps == 0 and earth._zones == 0 and not earth._landing and earth._flying.is_empty(),
		"Rewinding clears transient marks")
	earth.free()
	quit(1 if failures else 0)
