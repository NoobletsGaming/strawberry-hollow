extends "res://tests/sandboxed_test.gd"
## The distant crown uses the same three finite meshes wherever the Tree is
## revisited. Check the geometry on the CPU without opening the level or a save.
const HEART := preload("res://features/hollow/trail/scenery/heartwood.gd")
const LEAF := preload("res://features/hollow/trail/scenery/crown.gdshader")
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
	var heart := HEART.new()
	var paint := ShaderMaterial.new()
	paint.shader = LEAF
	for variant in 3:
		var spray := heart._leaf_spray(variant, paint)
		var arrays := spray.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		_check(spray.get_surface_count() == 1 and points.size() == normals.size(),
			"Each spray is one shaded surface")
		_check(indices.size() > 0 and indices.size() < 22500,
			"Each instanced spray stays under the triangle budget")
		_check(spray.get_aabb().size.x > 0.8 and spray.get_aabb().size.z > 0.5,
			"Leaves spread in three dimensions")
		var finite := true
		for i in points.size():
			finite = finite and points[i].is_finite() and normals[i].is_finite()
		_check(finite, "Every leaf and blossom has a finite normal")
		spray = null
	heart._wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	heart._high_forks()
	var forks := heart._wood.commit()
	_check(forks != null and forks.get_surface_count() == 1 and forks.get_aabb().size.x > 18.0,
		"The upper forks reach out on both sides of the bole")
	heart.free()
	print("HOLLOW_ROOTS_CANOPY ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
