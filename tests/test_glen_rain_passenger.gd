extends "res://tests/sandboxed_test.gd"
## One full-sized frog can leave its cup, ride, inspect the bank and dive.

const FROG := preload("res://features/hollow/glen/visitors/rain/acorn_frog.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var frog := FROG.new()
	root.add_child(frog)
	var land := Vector3(0.3, 0.02, 1.2)
	var end := Vector3(0.7, 0.0, 1.8)
	frog.setup(land, end)
	var cup := Transform3D(Basis(Vector3.UP, 0.4) * Basis.from_scale(Vector3.ONE * 0.25), Vector3(0, 0.03, -0.21))
	var seat := Transform3D(Basis(Vector3.UP, -0.2), Vector3(0, 0.022, -0.014))
	frog.cup_pose(cup, true)
	frog.ride_pose(seat, 1.0)
	frog.pose(0.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)
	_check(frog.cup_mount().is_equal_approx(cup) and frog._cup.visible, "The small cup has its own frame")
	_check(frog.water_mark().distance_to(cup * Vector3(0, FROG.WATER_Y, 0)) < 0.0001, "Water follows the cup")
	var rider: Transform3D = frog.frog_frame()
	_check(rider.origin.distance_to(seat.origin) < 0.0001 and rider.basis.is_equal_approx(seat.basis),
		"The frog sits at the skiff's body frame")
	_check(rider.basis.get_scale().distance_to(Vector3.ONE) < 0.0001, "Scaling the cup does not shrink the frog")
	var body: AABB = FROG._body_mesh.get_aabb()
	_check(body.size.x > 0.13 and body.size.x < 0.15 and body.size.z > 0.18,
		"The body fits the 0.145 m seat planks at full size")
	frog.cup_pose(cup, false)
	_check(not frog._cup.visible and frog._actor.visible, "Hiding the cup leaves the rider visible")
	var bank := Transform3D(Basis(Vector3.UP, 0.3), Vector3(0.13, 0.01, 0.42))
	frog.inspect(bank, 0.5)
	frog.pose(1.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)
	var half: Transform3D = frog.frog_frame()
	_check(half.origin.y > lerpf(seat.origin.y, bank.origin.y, 0.5) + 0.10, "The inspection hop clears the bank")
	frog.inspect(bank, 1.0)
	frog.pose(1.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)
	_check(frog.leap_mark().distance_to(bank.origin) < 0.0001 and frog.frog_frame().origin.distance_to(bank.origin) < 0.0001,
		"The frog lands on its inspection mark")
	var nose_a: Vector3 = frog.head()
	frog.pose(1.0 + PI / 15.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)
	_check(frog.head().distance_to(nose_a) > 0.001, "A small sniff attends to the bank")
	var box: AABB = frog.bounds()
	frog.pose(2.0, 0.0, 0.5, 0.0, -1.0, Vector3.INF)
	var air: Transform3D = frog.frog_frame()
	_check(air.origin.y > maxf(bank.origin.y, land.y) + 0.14 and box.has_point(air.origin),
		"The leap arcs from the inspection point")
	frog.pose(2.5, 0.0, 1.0, 0.0, 0.35, Vector3.INF)
	_check(frog.frog_frame().origin.distance_to(land - Vector3.UP * 0.020) < 0.0001,
		"The frog lands at the supplied water mark")
	_check(frog._hit_rings[0].visible and frog._drops[0].visible, "Landing makes a splash")
	frog.pose(3.0, 0.0, 1.0, 1.0, -1.0, Vector3.INF)
	_check(frog.frog_frame().origin.distance_to(end - Vector3.UP * 0.020) < 0.0001, "Swimming ends at the supplied mark")
	frog.inspect(bank, 0.5)
	frog.pose(1.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)
	_check(frog.frog_frame().is_equal_approx(half), "Inspection sampling reverses exactly")
	frog.inspect(bank, 0.0)
	frog.ride_pose(seat, 0.0)
	frog.cup_pose(Transform3D.IDENTITY, true)
	frog.pose(0.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)
	_check(frog.frog_frame().origin.distance_to(FROG.HOME) < 0.0001, "Release restores the original cup pose")
	frog.free()
	if failures == 0:
		print("PASS: Glen rain passenger")
	quit(1 if failures else 0)
