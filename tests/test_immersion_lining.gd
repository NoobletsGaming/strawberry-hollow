extends "res://tests/sandboxed_test.gd"
## The seasonal cradle is scenery. It should remain small, deterministic and
## independent of player state, with one mesh for the cup and one for the wisp.

const LINING := preload("res://features/hollow/immersion/nesting/lining.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _triangles(mesh: Mesh) -> int:
	var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	return int(float(indices.size()) / 3.0)


func _run() -> void:
	var cradle := LINING.new()
	root.add_child(cradle)
	# A calendar may arrive before setup when a saved day is restored.
	cradle.season(0, 16)
	cradle.setup()
	var nest := cradle.get_node("MossCradle") as MeshInstance3D
	var wisp := cradle.get_node("CarriedGrass") as MeshInstance3D
	var full := nest.mesh
	_check(nest != null and wisp != null and not wisp.visible, "The cradle and hidden wisp are ready")
	_check(cradle.get_child_count() == 2, "Only two draw instances are created")
	cradle.setup()
	_check(cradle.get_child_count() == 2, "Setup is idempotent")
	_check(nest.mesh.get_aabb().grow(0.02).has_point(cradle.target()), "The target rests inside the cup")
	_check(_triangles(nest.mesh) + _triangles(wisp.mesh) <= 8000, "The complete prop stays under the triangle budget")
	var arrays := nest.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var valid := points.size() == normals.size() and points.size() > 0
	for i in points.size():
		valid = valid and points[i].is_finite() and normals[i].is_finite() and normals[i].length_squared() > 0.8
	_check(valid, "The cradle has finite vertices and unit normals")
	cradle.season(0, 20)
	_check(nest.mesh == full, "Days in the same stage reuse the mesh")
	cradle.season(0, 0)
	var starter := nest.mesh
	cradle.season(0, 5)
	var twig := nest.mesh
	cradle.season(0, 10)
	var moss := nest.mesh
	_check(starter != twig and twig != moss and moss != full, "Spring develops in four distinct stages")
	cradle.season(1, 6)
	var summer := nest.mesh
	cradle.season(2, 7)
	var autumn := nest.mesh
	cradle.season(2, 19)
	var late := nest.mesh
	cradle.season(3, 4)
	_check(summer != full and autumn != summer and late != autumn and nest.mesh != late,
		"Summer, autumn and winter have their own appearance")
	_check(_triangles(nest.mesh) + _triangles(wisp.mesh) <= 8000, "Winter remains within budget")
	cradle.carry(Vector3(0.2, 0.7, -0.3), Vector3(0, 0, 2), 1.0)
	_check(wisp.visible and wisp.position.is_equal_approx(Vector3(0.2, 0.7, -0.3)), "The wisp follows the bill tip")
	_check(wisp.basis.x.normalized().is_equal_approx(Vector3.BACK), "The strand follows the supplied axis")
	cradle.carry(Vector3.ZERO, Vector3.ZERO, 0.0)
	_check(not wisp.visible, "Zero amount hides the strand")
	cradle.carry(Vector3.INF, Vector3.RIGHT, 1.0)
	_check(not wisp.visible, "Invalid positions cannot corrupt the prop")
	cradle.carry(Vector3.ZERO, Vector3.ZERO, 1.0)
	_check(wisp.visible and wisp.basis.x.normalized().is_equal_approx(Vector3.RIGHT), "A zero axis has a safe default")
	cradle.free()
	await process_frame
	quit(1 if failures else 0)
