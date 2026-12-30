extends "res://tests/sandboxed_test.gd"
## The cloth is one supported winding, a folded cinch and two loose ends.
## The existing arch tests cover high-water clearance and the triangle budget.

const ARCH := preload("res://features/hollow/glen/rain/root_arch.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		if failures < 8:
			printerr("FAIL: " + detail)

func _nearest(point: Vector3, points: Array[Vector3]) -> float:
	var distance := INF
	for p: Vector3 in points:
		distance = minf(distance, point.distance_to(p))
	return distance

func _run() -> void:
	var arch := ARCH.new()
	root.add_child(arch)
	arch.setup()
	var triangles := 0
	for side: int in [ARCH.LEFT, ARCH.RIGHT]:
		var item := arch.get_node("WestRoot" if side < 0 else "EastRoot") as MeshInstance3D
		var arrays := item.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var kinds: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		triangles += int(indices.size()/3.0)
		var winding: Array[Vector3] = []
		var fold: Array[Vector3] = []
		var starts: Array[Vector3] = []
		for i in vertices.size():
			if absf(kinds[i].x-8.0) < 0.01:
				winding.append(vertices[i])
			elif absf(kinds[i].x-8.3) < 0.01:
				fold.append(vertices[i])
			elif absf(kinds[i].x-5.0) < 0.01 and uv[i].y < 0.0001:
				starts.append(vertices[i])
		_check(winding.size() > 500 and fold.size() > 60 and starts.size() >= 24,
			"Two ends, winding and folded cinch are present")
		if winding.is_empty() or fold.is_empty() or starts.size() < 24:
			continue
		var join := INF
		for p: Vector3 in fold:
			join = minf(join, _nearest(p, winding))
		_check(join < 0.018, "The cinch touches the winding")
		for start in [0, 12]:
			var tip_join := INF
			for i in range(start, start+12):
				tip_join = minf(tip_join, _nearest(starts[i], fold))
			_check(tip_join < 0.018, "Each loose end meets the cinch")
	_check(triangles < 30000, "Both roots remain within the existing budget")
	arch.free()
	print("Rain tie checks, failures ", failures, " triangles ", triangles)
	quit(1 if failures else 0)
