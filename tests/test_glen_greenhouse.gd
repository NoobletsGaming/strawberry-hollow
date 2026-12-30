extends "res://tests/sandboxed_test.gd"
## Geometry budget and vertex data for the glen's folded foliage.
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const GREENHOUSE := preload("res://features/hollow/glen/land/greenhouse_growth.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _triangles(mesh: ArrayMesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	return int(float(indices.size()) / 3.0)

func _finite(mesh: ArrayMesh) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for vertex: Vector3 in vertices:
		if not vertex.is_finite():
			return false
	for normal: Vector3 in normals:
		if not normal.is_finite():
			return false
	return not vertices.is_empty() and normals.size() == vertices.size()

func _run() -> void:
	var material := StandardMaterial3D.new()
	var tint := Color("719b39").srgb_to_linear()
	var original := SCULPT.new()
	var folded := SCULPT.new()
	var roof := Vector3(39.05, 2.2, -30.6)
	original.umbrella(roof, 2.3, 0.5, tint)
	GREENHOUSE.umbrella(folded, roof, 2.3, 0.5, tint)
	var old_leaf: ArrayMesh = original.foliage.finish(material)
	var new_leaf: ArrayMesh = folded.foliage.finish(material)
	var old_stem: ArrayMesh = original.herbs.finish(material)
	var new_stem: ArrayMesh = folded.herbs.finish(material)
	_check(_finite(new_leaf) and _finite(new_stem), "Folded clover has finite vertices and normals")
	_check(_triangles(new_leaf) + _triangles(new_stem) <= int(1.05 * (_triangles(old_leaf) + _triangles(old_stem))),
		"Large clover stays within the original triangle budget")
	var colours: PackedColorArray = new_leaf.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var thin := false
	var thick := false
	for colour: Color in colours:
		thin = thin or colour.a < 0.5
		thick = thick or colour.a > 0.9
	_check(thin and thick, "Leaf data distinguishes the rolled underside from the upper skin")
	var fan_old := SCULPT.new()
	var fan_new := SCULPT.new()
	fan_old.spray(Vector3.ZERO, 1.0, 0.6, tint)
	GREENHOUSE.spray(fan_new, Vector3.ZERO, 1.0, 0.6, tint)
	var old_fan: ArrayMesh = fan_old.foliage.finish(material)
	var new_fan: ArrayMesh = fan_new.foliage.finish(material)
	_check(_finite(new_fan) and _triangles(new_fan) == _triangles(old_fan),
		"Tree fans retain the original leaf budget")
	var flowers := SCULPT.new()
	GREENHOUSE.flower(flowers, Vector3.ZERO, 0.3, 1.4, Color("d69caf").srgb_to_linear())
	var flower_mesh: ArrayMesh = flowers.herbs.finish(material)
	_check(_finite(flower_mesh) and flower_mesh.get_aabb().size.y < 0.4,
		"Understory flowers stay low and finite")
	print("GLEN_GREENHOUSE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
