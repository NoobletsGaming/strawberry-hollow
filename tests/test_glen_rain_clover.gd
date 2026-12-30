extends "res://tests/sandboxed_test.gd"
## The tall clover has a closed rolled edge, stays at its root and remains
## economical enough to instance across the eastern groves.

const CROWN := preload("res://features/hollow/glen/land/rain_canopy_clover.gd")
const OLD := preload("res://features/hollow/glen/land/greenhouse_growth.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures < 12:
			push_error("FAIL: " + label)

func _count(mesh: ArrayMesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	return int((indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()) / 3)

func _run() -> void:
	var tint := Color("819d36").srgb_to_linear()
	var leaf_mat := CROWN.material()
	leaf_mat.set_shader_parameter("season_tint", Vector3(0.9, 1.0, 0.85))
	_check(leaf_mat.shader != null, "Dedicated leaf shader is available")
	_check(leaf_mat.get_shader_parameter("season_tint") == Vector3(0.9, 1.0, 0.85),
		"The host can apply its seasonal tint")
	var old := SCULPT.new()
	OLD.umbrella(old, Vector3.ZERO, 1.0, 0.2, tint)
	var basic := StandardMaterial3D.new()
	var old_count := _count(old.foliage.finish(basic)) + _count(old.herbs.finish(basic))
	var root_at := Vector3(3.0, 2.0, -4.0)
	var s := SCULPT.new()
	CROWN.append(s, root_at, 1.0, 0.2, tint)
	var leaves := s.foliage.finish(leaf_mat)
	var stems := s.herbs.finish(basic)
	var count := _count(leaves) + _count(stems)
	_check(count <= 950 and count < old_count * 3.1, "Prototype stays within the instance budget")
	var bounds := leaves.get_aabb().merge(stems.get_aabb())
	_check(bounds.position.is_finite() and bounds.size.is_finite(), "Bounds are finite")
	_check(bounds.position.y >= root_at.y - 0.08 and bounds.end.y < root_at.y + 2.15,
		"The crown remains rooted at its original height")
	_check(bounds.size.x < 2.7 and bounds.size.z < 2.7, "The canopy keeps the old clearance")
	for mesh: ArrayMesh in [leaves, stems]:
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		_check(vertices.size() == normals.size(), "Each vertex has a normal")
		var finite := true
		for p: Vector3 in vertices:
			finite = finite and p.is_finite()
		for n: Vector3 in normals:
			finite = finite and n.is_finite()
		_check(finite, "Positions and normals are finite")
	var colors: PackedColorArray = leaves.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var top := false
	var underside := false
	for c: Color in colors:
		top = top or c.a > 0.95
		underside = underside or c.a < 0.30
	_check(top and underside, "The two skins have distinct light response")
	var large := SCULPT.new()
	CROWN.append(large, root_at, 2.0, 0.2, tint)
	var larger_bounds := large.foliage.finish(leaf_mat).get_aabb().merge(large.herbs.finish(basic).get_aabb())
	_check(larger_bounds.size.is_equal_approx(bounds.size * 2.0), "Scaling preserves the canopy shape")
	print("Rain clover checks ", checks, " failures ", failures, " triangles ", old_count, " -> ", count)
	quit(1 if failures else 0)
