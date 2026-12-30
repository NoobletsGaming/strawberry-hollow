extends "res://tests/sandboxed_test.gd"
## The shelter's overlapping leaflets have real cupped surfaces and two
## rounded lobes beyond the centre notch. No route or save is opened here.
const LOOM := preload("res://features/hollow/moss/loom.gd")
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
	_check(DisplayServer.get_name() == "headless" and sandbox_problem(
		OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty(), "Disposable test scope")
	if failures:
		quit(1)
		return
	var loom := LOOM.new()
	var root_point := Vector3.ZERO
	var tip := Vector3.BACK
	var span := Vector3.RIGHT*0.32
	var rise := Vector3.UP*0.15
	var normal := (tip-root_point).cross(span).normalized()
	var left := loom._heart_point(root_point,tip,span,rise,normal,0.91,-1.0)
	var right := loom._heart_point(root_point,tip,span,rise,normal,0.91,1.0)
	var centre := loom._heart_point(root_point,tip,span,rise,normal,1.0,0.0)
	_check(left.z > centre.z and right.z > centre.z and left.x < 0.0 and right.x > 0.0,
		"Both lobes extend past the centre notch")
	var bowl := loom._heart_point(root_point,tip,span,rise,normal,0.5,0.0)
	var edge := loom._heart_point(root_point,tip,span,rise,normal,0.5,1.0)
	_check(bowl.y > edge.y, "The blade curves down from the midrib")
	var host := Node3D.new()
	loom.heart_leaf(root_point,tip,span,rise,"829c45")
	var leaf := loom.piece(host,"Leaf")
	var mesh := leaf.mesh as ArrayMesh
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var finite := points.size() == normals.size() and points.size() > 100
	for i in points.size():
		finite = finite and points[i].is_finite() and normals[i].is_finite()
	_check(mesh.get_surface_count() == 1 and finite, "Blade and veins share one finite surface")
	host.free()
	print("HOLLOW_ROOTS_LEAF_SHELTER ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
