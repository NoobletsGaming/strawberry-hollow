extends "res://tests/sandboxed_test.gd"
## The cottage root wall is dressed without moving it or creating collision.
const WALL := preload("res://assets/environment/woodland/forest/twisted_root_wall.glb")
const DRESS := preload("res://features/hollow/trail/scenery/root_wall.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	_check(DisplayServer.get_name() == "headless" and sandbox_problem(
		OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty(), "Disposable test scope")
	if failures:
		quit(1)
		return
	var wall := WALL.instantiate() as Node3D
	DRESS.dress(wall)
	var wood := wall.get_node_or_null("RaisedRootWood") as MeshInstance3D
	var leaves := wall.get_node_or_null("RootFootLeaves") as MeshInstance3D
	_check(wood != null and leaves != null, "The root relief and basal leaves are batched")
	if wood and leaves:
		var extent := wood.get_aabb().size
		_check(extent.x > 1.0 and extent.y > 2.0 and extent.z > 3.0, "Relief covers both faces")
		for mesh: MeshInstance3D in [wood, leaves]:
			var arrays := (mesh.mesh as ArrayMesh).surface_get_arrays(0)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var finite := points.size() == normals.size() and points.size() > 100
			for i in points.size():
				finite = finite and points[i].is_finite() and normals[i].is_finite()
			_check(finite and mesh.mesh.get_surface_count() == 1, "Each batch has finite surface data")
		_check(wall.find_children("*", "CollisionShape3D", true, false).is_empty(),
			"The dressing adds no collision to the walk")
	wall.free()
	print("HOLLOW_ROOTS_WALL ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
