extends "res://tests/sandboxed_test.gd"
## Supplemental mat stays on the split-reed hull and beneath the pot bases.

const MAT := preload("res://features/hollow/glen/blooms/reed_weave.gd")
const HULL := preload("res://features/hollow/glen/blooms/raft_craft.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var mat := MAT.new()
	mat.present(2)
	root.add_child(mat)
	mat.setup()
	var art := mat.get_node("WovenNurseryMat") as MeshInstance3D
	_check(art.visible and art.transform.is_equal_approx(Transform3D.IDENTITY), "The wide mat mounts at hull identity")
	mat.setup()
	_check(mat.get_child_count() == 1 and art.mesh.get_surface_count() == 1, "One shared surface and draw")
	var arrays: Array = art.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	_check(indices.size() < 30000 * 3, "Supplement stays below thirty thousand triangles")
	var safe := true
	var nearest := [INF, INF]
	for p: Vector3 in vertices:
		if not p.is_finite() or absf(p.x) > 0.52 or absf(p.z) > 0.95 or p.y < -0.076 or p.y > 0.135:
			safe = false
		for j in 2:
			var base: Vector3 = HULL.mount(2, j).origin - Vector3.UP * 0.165
			var target := Vector3(0.122, 0.126, base.z)
			nearest[j] = minf(nearest[j], p.distance_to(target))
	_check(safe, "The mat and cut lips stay within the hull envelope")
	_check(nearest[0] < 0.008 and nearest[1] < 0.008, "Both low collars meet the existing pot bases")
	mat.present(1)
	_check(not art.visible, "The cupped leaf remains clear")
	mat.present(2)
	_check(art.visible, "The split reeds retain the mat after a pot transfer")
	mat.present(0)
	_check(not art.visible, "An empty hull has no visible mat")
	mat.free()
	if failures == 0:
		print("PASS: Glen reed mat bounds, collars and visibility")
	quit(1 if failures else 0)
