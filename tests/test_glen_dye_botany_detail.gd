extends "res://tests/sandboxed_test.gd"
## Geometry budget and cut-frame checks for the detailed river dye plants.

const ART := preload("res://features/hollow/glen/blooms/dye_botany.gd")
const TRIANGLES := {"bilberry": 8504, "marigold": 14776, "lilac": 13576}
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
	var arrays := mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	return floori(float(indices.size()) / 3.0)


func _run() -> void:
	for kind: String in ART.KINDS:
		var pair := ART.assets(kind)
		var rooted := pair.root as Mesh
		var sprig := pair.sprig as Mesh
		_check(rooted != null and sprig != null, kind + " has both meshes")
		if rooted == null or sprig == null:
			continue
		var count := _triangles(rooted) + _triangles(sprig)
		print("DYE BOTANY ", kind, " triangles: ", count)
		_check(count == TRIANGLES[kind], kind + " stays within its authored triangle budget")
		var bounds := rooted.get_aabb().merge(Transform3D(Basis.IDENTITY, ART.CUT) * sprig.get_aabb())
		_check(bounds.position.y < -0.01 and bounds.end.y > 0.42 and bounds.end.y < 0.83
			and bounds.size.x < 0.80 and bounds.size.z < 0.80, kind + " keeps its footprint")
		_check(ART.assets(kind).root == rooted and ART.assets(kind).sprig == sprig,
			kind + " reuses the shared meshes")
	quit(1 if failures else 0)
