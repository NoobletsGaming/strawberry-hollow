extends "res://tests/sandboxed_test.gd"
## The runnel is a visual interaction. It never changes walking collision.
const PUDDLE := preload("res://features/hollow/glen/land/puddle.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)

func _run() -> void:
	var middle: Vector3 = PUDDLE.centre()
	_check(middle.is_equal_approx(Vector3(35.6, 2.2, -35.4)), "The pool lies on the Sunrise path")
	_check(PUDDLE.contains(middle), "The pool centre accepts a footstep")
	_check(PUDDLE.contains(middle + Vector3(0.75, 0.04, 0)), "The broad pool accepts a footstep")
	var z := -1.22
	var x := 0.20 * sin(z * 2.6) + 0.11 * sin(z * 4.7 + 0.5) + 0.34 * z
	_check(PUDDLE.contains(middle + Vector3(x, 0.04, z)), "The narrow runnel accepts a footstep")
	_check(not PUDDLE.contains(middle + Vector3(1.30, 0, 0)), "Dry ground stays dry")
	_check(not PUDDLE.contains(middle + Vector3(0, 2, 0)), "Airborne positions do not splash")
	_check(not PUDDLE.contains(Vector3.INF), "Invalid positions do not splash")
	var puddle := PUDDLE.new()
	root.add_child(puddle)
	_check(not puddle.splash(middle), "The unmounted pool does not splash")
	puddle.setup()
	var count: int = puddle.get_child_count()
	puddle.setup()
	_check(count > 0 and puddle.get_child_count() == count, "Setup is idempotent")
	_check(puddle.find_children("*", "CollisionObject3D", true, false).is_empty(), "The pool adds no collision")
	_check(not puddle.splash(middle + Vector3(1.3, 0, 0)), "Dry footsteps leave no wave")
	_check(puddle.splash(middle), "A footstep starts a wave")
	puddle.advance(0.3, 8.0, 0)
	var wave: Vector4 = puddle._water.get_shader_parameter("wave0")
	_check(wave.z > 0.0 and wave.z < 1.0 and wave.w > 0.0, "The wave expands and fades")
	var morning: float = puddle._water.get_shader_parameter("morning")
	puddle.advance(2.0, 16.0, 0)
	wave = puddle._water.get_shader_parameter("wave0")
	_check(is_zero_approx(wave.w), "Old waves expire")
	_check(float(puddle._water.get_shader_parameter("morning")) < morning, "The reflection changes through the day")
	puddle.free()
	print("GLEN_PUDDLE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
