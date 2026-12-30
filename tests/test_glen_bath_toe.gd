extends "res://tests/sandboxed_test.gd"
## The near foot opens above the cup, touches down, and the frog stretches.

const FROG := preload("res://features/hollow/glen/visitors/rain/acorn_frog.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _tip(frog) -> Vector3:
	var foot: Node3D = frog._limbs[0].fore
	return frog.frog_frame() * (foot.transform * Vector3(0.0, 0.0, 0.041))

func _run() -> void:
	var frog := FROG.new()
	root.add_child(frog)
	frog.setup()
	frog.pose(1.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)
	var rest := _tip(frog)
	var rest_frame: Transform3D = frog.frog_frame()
	frog.pose(1.0, 0.38, 0.0, 0.0, -1.0, Vector3.INF)
	var raised := _tip(frog)
	var foot: Node3D = frog._limbs[0].fore
	var raised_foot: Transform3D = foot.transform
	_check(raised.y > FROG.CUP_RIM + 0.025 and raised.y > rest.y + 0.060,
		"The near toes rise visibly above the rim")
	_check(foot.scale.x > 1.6 and frog._toe_drops[0].visible, "The raised toes fan and carry a bead")
	_check(not frog._toe_rings[0].visible, "No ripple before the foot returns")
	frog.pose(1.0, 0.72, 0.0, 0.0, -1.0, Vector3.INF)
	_check(frog._toe_rings[0].visible, "The returning toes make a ripple")
	_check(frog._toe_drops[2].visible, "A small splash follows contact")
	frog.pose(1.0, 0.81, 0.0, 0.0, -1.0, Vector3.INF)
	_check(frog.frog_frame().origin.y > rest_frame.origin.y + 0.005,
		"The frog rises in a brief stretch")
	frog.pose(1.0, 0.38, 0.0, 0.0, -1.0, Vector3.INF)
	_check(foot.transform.is_equal_approx(raised_foot) and _tip(frog).is_equal_approx(raised),
		"Sampling the lift again restores the same contact")
	frog.cup_pose(Transform3D.IDENTITY, false)
	frog.pose(1.0, 0.38, 0.0, 0.0, -1.0, Vector3.INF)
	_check(not frog._toe_drops[0].visible and not frog._toe_rings[0].visible,
		"The cup gesture does not leak into the pool or boat")
	frog.free()
	if failures == 0:
		print("PASS: Glen bath toe gesture")
	quit(1 if failures else 0)
