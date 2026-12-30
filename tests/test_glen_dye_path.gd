extends "res://tests/sandboxed_test.gd"
## Ground contact and cost of the three quiet dye-plant approaches.

const PATH := preload("res://features/hollow/glen/land/dye_path.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const WOOD := preload("res://features/hollow/glen/land/woodland_clearing.gd")
const SITES := {"bilberry": Vector2(74.52, -37.72), "marigold": Vector2(86.40, -35.35),
	"lilac": Vector2(88.68, -41.94)}

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _triangles(mesh: Mesh) -> int:
	var result := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		result += (indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	return result

func _run() -> void:
	_check(_tile_check(), "ground tiles match the Reach")
	var path := PATH.new()
	root.add_child(path)
	# Interpolate at the new edge of the active belt and its outer margin.
	_check(float(PATH.TILES[-1]) > MAP.RAIN_X_MAX, "support extends past both pools")
	for x in [110.0,110.4,111.2,112.4,116.0,118.0]:
		for z in [-48.0,-48.0+23.0*27.0/55.0,-25.0]:
			var v := Vector2(x,z)
			_check(absf(path._ground(v)-MAP.turf_height(v))<.002,"Last tile vertex at "+str(v))
	path.setup({"bilberry": Vector2(INF, 0), "marigold": "invalid"})
	_check(path.get_child_count() == 0, "invalid positions do not mount geometry")
	path.setup(SITES)
	var count := path.get_child_count()
	path.setup(SITES)
	_check(count == 3 and path.get_child_count() == count, "setup batches once")
	for kind: String in PATH.KINDS:
		var p: Vector2 = SITES[kind]
		var q := PATH.nearest_dirt(p)
		_check(q.is_finite() and p.distance_to(q) >= 0.95 and p.distance_to(q) < 1.35,
			"plant sits near the path edge")
		_check(MAP.contains(MAP.position_on(p), true, false, false), "plant is on the reachable bank")
		_check(absf(path._ground(p) - MAP.turf_height(p)) < 0.035, "sample follows the rendered turf")
		_check(path._sites[kind] == p, "plant root remains unchanged")
	var draws := 0
	var triangles := 0
	for node: Node in path.find_children("*", "MeshInstance3D", true, false):
		if node is MeshInstance3D:
			draws += node.mesh.get_surface_count()
			triangles += _triangles(node.mesh)
			_check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no shadow pass")
			var vertices: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for i in range(0, vertices.size(), 31):
				_check(vertices[i].is_finite(), "all sampled vertices are finite")
	_check(draws == 3 and triangles < 6000, "three small batched surfaces")
	_check(path.find_children("*", "CollisionObject3D", true, false).is_empty(), "no collision")
	_check(not path.is_processing() and not path.is_physics_processing(), "no frame work")
	path.free()
	print("Dye path checks ", checks, " with ", failures, " failures, ", draws, " surfaces and ", triangles, " triangles")
	quit(1 if failures else 0)

func _tile_check() -> bool:
	return WOOD.X_TILES == PATH.TILES and WOOD.Z_TILES[1] == -48.0 and WOOD.Z_TILES[2] == -25.0
