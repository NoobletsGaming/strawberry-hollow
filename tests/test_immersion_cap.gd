extends "res://tests/sandboxed_test.gd"
## The empty shell, offcut and knot share one static surface. Water is placed
## separately by the caller at local y = 0.

const CUP := preload("res://features/hollow/immersion/winter/cup.gd")
const HEDGE := preload("res://features/hollow/immersion/verge/hedgerow.gd")
const WOVEN := preload("res://features/hollow/workshop/woven.gd")
var _failures := 0


func _expect(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)


func _radius_at_plane(a: Vector3, b: Vector3) -> float:
	var p := Vector2(a.x,a.z)
	var d := Vector2(b.x,b.z) - p
	var t := clampf(-p.dot(d)/maxf(d.length_squared(),0.0000000001),0.0,1.0)
	return (p + d*t).length()


func _check_shell() -> void:
	var g := CUP.CupMesh.new()
	CUP._shell(g)
	var edges := {}
	var winding := true
	var minimum := INF
	var crossings := 0
	for i in range(0,g.indices.size(),3):
		var a: int = g.indices[i]
		var b: int = g.indices[i+1]
		var c: int = g.indices[i+2]
		var face: Vector3 = (g.points[b]-g.points[a]).cross(g.points[c]-g.points[a])
		winding = winding and face.dot(g.normals[a]+g.normals[b]+g.normals[c]) <= 0.00000001
		var cuts := PackedVector3Array()
		for edge: Vector2i in [Vector2i(a,b),Vector2i(b,c),Vector2i(c,a)]:
			edges[edge] = int(edges.get(edge,0))+1
			var p: Vector3 = g.points[edge.x]
			var q: Vector3 = g.points[edge.y]
			if (p.y < 0.0) != (q.y < 0.0):
				cuts.append(p.lerp(q,-p.y/(q.y-p.y)))
		if cuts.size() == 2:
			minimum = minf(minimum,_radius_at_plane(cuts[0],cuts[1]))
			crossings += 1
	var sealed := true
	for edge: Vector2i in edges:
		sealed = sealed and edges[edge] == 1 and edges.get(Vector2i(edge.y,edge.x),0) == 1
	_expect(winding and sealed, "the shell is closed with outward normals")
	_expect(crossings >= CUP.SIDES and minimum >= 0.1275 and minimum <= 0.1315,
		"the water touches the inner wall and leaves the drinking area clear")


func _floor_at(r: float) -> float:
	var inner := [Vector2(0,-.085),Vector2(.038,-.082),Vector2(.069,-.073),
		Vector2(.094,-.058),Vector2(.111,-.041),Vector2(.123,-.023),Vector2(.130,0)]
	for i in inner.size()-1:
		var a: Vector2 = inner[i]
		var b: Vector2 = inner[i+1]
		if r <= b.x:
			return lerpf(a.y,b.y,(r-a.x)/(b.x-a.x))
	return 0.0


func _check_cloth() -> void:
	var twig := HEDGE.new()
	var nearest := INF
	var wood_y := 0.0
	for i in 257:
		var p: Vector3 = twig._twig_point(CUP.WATER.x,PI*float(i)/256.0)
		if absf(p.z-CUP.WATER.z) < nearest:
			nearest = absf(p.z-CUP.WATER.z)
			wood_y = p.y
	var penetration: float = wood_y - (CUP.WATER.y + CUP.PROFILE[0].y)
	_expect(nearest < 0.002 and penetration > 0.005 and penetration < 0.04,
		"the heel beds into the sloping twig")
	var g := CUP.CupMesh.new()
	CUP._cloth(g,twig,0)
	var under_floor := true
	for p: Vector3 in g.points:
		var r := Vector2(p.x,p.z).length()
		under_floor = under_floor and p.y < 0.0
		if r < 0.127:
			under_floor = under_floor and p.y <= _floor_at(r)-0.001
	_expect(under_floor, "the offcut remains below the inner floor")
	var steps: int = 2*CUP.STRANDS + 1
	var weft_start: int = CUP.STRANDS*steps*3
	var crossings := 0
	var alternating := true
	for warp in CUP.STRANDS:
		for weft in CUP.STRANDS:
			var wi := (warp*steps+2*weft+1)*3+1
			var fi := weft_start+(weft*steps+2*warp+1)*3+1
			var p: Vector3 = g.points[wi]
			var q: Vector3 = g.points[fi]
			if Vector2(p.x,p.z).length() < 0.16:
				continue # The compressed centre is concealed by the cup.
			var u := 2.0*(float(warp)+0.5)/CUP.STRANDS-1.0
			var v := (float(weft)+0.5)/CUP.STRANDS
			var uv: Vector2 = CUP._cloth_coords(u,v)
			var n: Vector3 = CUP._wood_normal(twig,uv.x,uv.y)
			var signed := (p-q).dot(n) * (1.0 if (warp+weft)%2 == 0 else -1.0)
			alternating = alternating and signed > 0.007
			crossings += 1
	_expect(crossings > 15 and alternating, "warp and weft alternate above the twig")
	twig.free()


func _initialize() -> void:
	_check_shell()
	_check_cloth()
	var cup := CUP.new()
	root.add_child(cup)
	var first: Mesh
	for dye in WOVEN.DYES:
		var code := WOVEN.design(3,dye)
		cup.setup(code)
		var shared: Mesh = cup.mesh
		_expect(cup.cloth == code and shared != null and shared.get_surface_count() == 1,
			"each acorn dye uses one surface and retains its code")
		var arrays := shared.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		_expect(indices.size()/3 < 4500 and indices.size()/3 > 4000, "static geometry stays within budget")
		var valid := true
		for n in normals:
			valid = valid and n.is_finite() and absf(n.length()-1.0) < 0.0001
		_expect(valid and cup.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"normals are finite and the cup does not cast shadows")
		cup.setup(code)
		_expect(cup.mesh == shared, "repeated setup reuses the mesh")
		if dye == 0:
			first = shared
		else:
			_expect(shared != first, "different dyes have distinct cached colours")
	cup.setup(-1)
	_expect(cup.cloth == -1 and cup.mesh == first, "invalid codes safely use the first dye")
	cup.free()
	print("test_immersion_cap failures=", _failures)
	quit(1 if _failures else 0)
