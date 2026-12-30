extends "res://tests/sandboxed_test.gd"
## The acorn frog fits the cap and follows the caller's reversible poses.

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
	var land := Vector3(0.15, 0.0, 1.25)
	var end := Vector3(0.75, 0.04, 1.95)
	frog.setup(land, end)
	var count := frog.get_child_count()
	frog.setup(land, end)
	_check(frog.get_child_count() == count, "Setup reuses the existing artwork")
	var cap: AABB = FROG._cap_mesh.get_aabb()
	_check(cap.size.x > 0.51 and cap.size.x < 0.55 and cap.size.z > 0.51 and cap.size.z < 0.55,
		"The acorn is about 0.52 m wide")
	_check(cap.end.y > 0.21 and cap.end.y < 0.22 and absf(frog.water_mark().y - FROG.WATER_Y) < 0.0001,
		"Water sits just below the rolled rim")
	_check(FROG._body_mesh.get_aabb().size.z + FROG._head_mesh.get_aabb().size.z > 0.30,
		"The frog has a full sculpted body and head")
	frog.pose(0.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)
	_check(frog.frog_frame().origin.distance_to(FROG.HOME) < 0.0002, "The frog starts inside the cup")
	frog.pose(0.3, 0.25, 0.0, 0.0, -1.0, Vector3(1, 0.3, 0.3), 0.3)
	var right := frog.head()
	frog.pose(0.3, 0.75, 0.0, 0.0, -1.0, Vector3(-1, 0.3, 0.3), 0.3)
	_check(frog.head().x < right.x, "The head and body attend to the trickle")
	var highest := -INF
	var box := frog.bounds()
	for i in range(201):
		var u := float(i) / 200.0
		frog.pose(2.0, 0.0, u, 0.0, -1.0, Vector3.INF)
		var frame: Transform3D = frog.frog_frame()
		var p := frame.origin
		highest = maxf(highest, p.y)
		_check(box.has_point(p), "Leap root stays in the advertised bounds")
		for x: float in [-0.14, 0.14]:
			for z: float in [-0.31, 0.13]:
				_check(box.has_point(frame * Vector3(x, 0.09, z)), "Leap silhouette stays in bounds")
	_check(highest > maxf(FROG.HOME.y, land.y) + 0.19, "The leap has a clear ballistic arc")
	_check(frog.frog_frame().origin.distance_to(land - Vector3.UP * 0.020) < 0.0002,
		"The frog lands partly in the water")
	frog.pose(3.0, 0.0, 1.0, 0.5, 0.5, Vector3.INF, -1.0)
	var middle: Transform3D = frog.frog_frame()
	_check(middle.origin.distance_to(land.lerp(end, 0.5) - Vector3.UP * 0.020) > 0.075,
		"Swimming follows a curved path")
	_check(frog._drops[0].visible and frog._hit_rings[0].visible, "Impact produces a splash and rings")
	frog.pose(4.0, 0.0, 1.0, 1.0, 1.0, Vector3.INF, 1.0)
	_check(frog.frog_frame().origin.distance_to(end - Vector3.UP * 0.020) < 0.0002, "Swim ends at the water mark")
	for ring: MeshInstance3D in frog._hit_rings + frog._drip_rings + frog._wake_rings:
		_check(not ring.visible, "Finished water effects vanish")
	for drop: MeshInstance3D in frog._drops:
		_check(not drop.visible, "Finished droplets vanish")
	frog.pose(3.0, 0.0, 1.0, 0.5, 0.5, Vector3.INF, -1.0)
	_check(frog.frog_frame().is_equal_approx(middle), "The swim pose is reversible")
	frog.free()
	if failures == 0:
		print("PASS: Glen rain acorn frog")
	quit(1 if failures else 0)
