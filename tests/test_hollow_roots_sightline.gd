extends "res://tests/sandboxed_test.gd"
## Only tall plants whose actual bounds cross the courtyard move. This test
## uses synthetic bounds and never opens a scene or a save.
const PLANTS := preload("res://features/hollow/trail/scenery/planting.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + detail)
	else:
		print("PASS: ", detail)

func _run() -> void:
	_check(DisplayServer.get_name() == "headless" and sandbox_problem(
		OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty(), "Disposable test scope")
	if failures:
		quit(1)
		return
	var bed := Transform3D(Basis.from_scale(Vector3.ONE * 20.0), Vector3(0,0.02,0))
	var shape := AABB(Vector3(-0.12,0.13,-0.10), Vector3(0.24,0.30,0.20))
	var near := Transform3D(Basis.IDENTITY, Vector3(-0.48,0,-1.65))
	var moved := PLANTS.court_site(near, shape, bed, 7)
	var bounds := (bed * moved) * shape
	_check(moved.origin.x < near.origin.x and bounds.end.x <= -8.64,
		"An overhanging crown moves beyond the courtyard")
	_check(is_equal_approx(moved.origin.y,near.origin.y) and is_equal_approx(moved.origin.z,near.origin.z)
		and moved.basis.is_equal_approx(near.basis), "The plant keeps its height, depth and orientation")
	_check(moved.is_equal_approx(PLANTS.court_site(near, shape, bed, 7)), "The relocation is repeatable")
	var far := Transform3D(Basis.IDENTITY, Vector3(-0.48,0,-0.8))
	var east := Transform3D(Basis.IDENTITY, Vector3(0.48,0,-1.65))
	_check(far.is_equal_approx(PLANTS.court_site(far,shape,bed,7))
		and east.is_equal_approx(PLANTS.court_site(east,shape,bed,7)), "Unrelated plants stay put")
	var rush := Transform3D(Basis(Vector3.UP, .34), Vector3(.53, -.025, -1.933))
	var rear := PLANTS.loom_site(rush, shape, bed, 2)
	var overhang := (bed * rear) * shape
	_check(overhang.end.z < -38.83 and rear.basis.is_equal_approx(rush.basis)
		and Vector2(rear.origin.x, rear.origin.y).is_equal_approx(Vector2(rush.origin.x, rush.origin.y)),
		"The whole rush stays behind the workshop orbit with its roots in the bed")
	_check(PLANTS.loom_site(rear, shape, bed, 2).is_equal_approx(rear)
		and PLANTS.loom_site(east, shape, bed, 2).is_equal_approx(east)
		and PLANTS.loom_site(near, shape, bed, 2).is_equal_approx(near),
		"Plants well outside the rear edge stay in place")
	print("HOLLOW_ROOTS_SIGHTLINE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
