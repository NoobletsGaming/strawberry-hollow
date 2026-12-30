extends "res://tests/sandboxed_test.gd"
## The summer fruit's eight-vertex achenes sit within their actual seed cups.
## The existing rain-fruit suite also checks the complete skin and stalks.

const UNDER := preload("res://features/hollow/immersion/underfoot/understory.gd")
var _failures := 0


func _expect(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)


func _seed(layer: UNDER, site: int, cell: Vector2i, uv: Vector2) -> void:
	var col := float(cell.x) + uv.x
	var row := float(cell.y) + uv.y
	var skin: Vector3 = layer._berry_point(Vector3.ZERO, site, col, row)
	var normal: Vector3 = layer._berry_normal(Vector3.ZERO, site, col, row)
	var inset := skin - normal*UNDER.DIMPLE_DEPTH
	var g := UNDER.Geometry.new()
	layer._pip(g, inset + normal*0.00055, normal, Vector3.ZERO, site, cell.x, cell.y)
	_expect(g.vertices.size() == 8 and g.indices.size() == 36, "one closed seed, twelve triangles")
	var up := Vector3.UP.slide(normal).normalized()
	var side := up.cross(normal).normalized()
	var low := INF
	var high := -INF
	var min_up := INF
	var max_up := -INF
	var min_side := INF
	var max_side := -INF
	for i in g.vertices.size():
		var p: Vector3 = g.vertices[i]
		var n: Vector3 = g.normals[i]
		var h := (p - inset).dot(normal)
		low = minf(low, h)
		high = maxf(high, h)
		min_up = minf(min_up, p.dot(up))
		max_up = maxf(max_up, p.dot(up))
		min_side = minf(min_side, p.dot(side))
		max_side = maxf(max_side, p.dot(side))
		_expect(p.is_finite() and n.is_finite() and absf(n.length() - 1.0) < 0.0001,
			"seed positions and normals are finite")
	var aspect := (max_up - min_up) / maxf(max_side - min_side, 0.000001)
	_expect(aspect > 1.7 and aspect < 3.5, "the seed has a softly elongated profile")
	_expect(low < -0.0001 and high > 0.0018 and high - UNDER.DIMPLE_DEPTH < -0.0015,
		"the seed crosses its cup but remains below the outer skin")
	var edges := {}
	var winding := true
	for i in range(0, g.indices.size(), 3):
		var a: int = g.indices[i]
		var b: int = g.indices[i + 1]
		var c: int = g.indices[i + 2]
		var face: Vector3 = (g.vertices[b] - g.vertices[a]).cross(g.vertices[c] - g.vertices[a])
		winding = winding and face.dot(g.normals[a] + g.normals[b] + g.normals[c]) <= 0.00000001
		for edge: Vector2i in [Vector2i(a, b), Vector2i(b, c), Vector2i(c, a)]:
			edges[edge] = int(edges.get(edge, 0)) + 1
	_expect(winding, "seed winding agrees with its outward normals")
	var sealed := true
	for edge: Vector2i in edges:
		sealed = sealed and edges[edge] == 1 and edges.get(Vector2i(edge.y, edge.x), 0) == 1
	_expect(sealed, "every seed edge has a single matching reverse edge")


func _lift(layer: UNDER, site: int, a: float, leaf: int, t: float, u: float) -> float:
	var p: Vector3 = layer._sepal_point(Vector3.ZERO, site, a, leaf, t, u)
	return p.y - layer._crown_y(site, Vector2(p.x, p.z))


func _initialize() -> void:
	var layer := UNDER.new()
	for site in UNDER.FRUIT.size():
		var cells: Dictionary = layer._pip_cells(site)
		_expect(cells.size() == UNDER.PIPS_PER_BERRY, "all seed beds survive")
		for cell: Vector2i in cells:
			_seed(layer, site, cell, cells[cell])
		for leaf in 5:
			var a := 1.79*site + TAU*float(leaf)/5.0
			var middle := _lift(layer, site, a, leaf, 3.0/7.0, 0.0)
			var middle_edges := 0.5*(_lift(layer, site, a, leaf, 3.0/7.0, -1.0) \
				+ _lift(layer, site, a, leaf, 3.0/7.0, 1.0))
			var tip := _lift(layer, site, a, leaf, 6.0/7.0, 0.0)
			var tip_edges := 0.5*(_lift(layer, site, a, leaf, 6.0/7.0, -1.0) \
				+ _lift(layer, site, a, leaf, 6.0/7.0, 1.0))
			_expect(middle_edges < middle - 0.0007, "the sepal shoulder has a raised midrib")
			_expect(tip_edges > tip + 0.0003, "the outer sepal margins turn up")
	layer.free()
	print("test_immersion_pips failures=", _failures)
	quit(1 if _failures else 0)
