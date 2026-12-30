extends "res://tests/sandboxed_test.gd"
## The moss tile is bounded, rooted, sparse at the parcel and reusable.

const VELVET := preload("res://features/hollow/glen/land/velvet.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _inspect(mesh: ArrayMesh) -> int:
	_check(mesh != null and mesh.get_surface_count() == 1, "one batched surface")
	if mesh == null:
		return 0
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var inner := 0
	var outer := 0
	var high := -INF
	var valid := true
	for p: Vector3 in vertices:
		valid = valid and p.is_finite() and absf(p.x) <= 0.5301 and absf(p.z) <= 0.5301
		valid = valid and p.y >= -0.003 and p.y <= 0.0281
		if Vector2(p.x, p.z).length() < 0.15:
			inner += 1
			valid = valid and p.y <= 0.004
		else:
			outer += 1
			high = maxf(high, p.y)
	_check(valid, "vertices remain on the ground within the tile and clear centre")
	_check(inner > 0 and inner < outer * 0.10, "the centre is sparse")
	_check(high >= 0.018, "outer moss rises above the ground")
	return indices.size() / 3 if not indices.is_empty() else vertices.size() / 3

func _run() -> void:
	var a := VELVET.new()
	var b := VELVET.new()
	root.add_child(a)
	root.add_child(b)
	a.setup(173, true)
	b.setup(173, true)
	var first := a.get_child(0) as MeshInstance3D
	var second := b.get_child(0) as MeshInstance3D
	_check(first != null and second != null, "moss is mounted")
	if first == null or second == null:
		a.free()
		b.free()
		quit(1)
		return
	_check(first.mesh == second.mesh, "same seed shares the mesh")
	_check(first.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no shadow pass")
	var fine := _inspect(first.mesh as ArrayMesh)
	a.setup(173, false)
	_check(a.get_child_count() == 1 and a.get_child(0) == first, "setup reuses the instance")
	var coarse := _inspect(first.mesh as ArrayMesh)
	_check(coarse < fine and coarse > 1000 and fine < 75000, "fine and coarse stay within the triangle budget")
	a.setup(174, false)
	_check(first.mesh != second.mesh, "different seeds have separate meshes")
	_check(a.find_children("*", "CollisionObject3D", true, false).is_empty(), "no collision")
	_check(not a.is_processing() and not a.is_physics_processing(), "no frame work")
	a.free()
	b.free()
	print("Velvet checks ", checks, " with ", failures, " failures, ", fine, " fine and ", coarse, " coarse triangles")
	quit(1 if failures else 0)
