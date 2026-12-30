extends "res://tests/sandboxed_test.gd"
## Check the actual combined wing surface. The coverts must grow out of the
## shoulder in rest, wind and rain poses without changing the long primaries.

const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const SHAPES := preload("res://features/hollow/immersion/wren/mesh.gd")
const RUFFLE := preload("res://features/hollow/immersion/shelter/ruffle.gd")
const SHOULDER_VERTS := (SHAPES.WING_ROWS+1)*(SHAPES.WING_SIDES+1)
const ORIGINAL_VERTS := SHOULDER_VERTS + 5*23*9
const PATCH_VERTS := (SHAPES.COVERT_ROWS+1)*(SHAPES.COVERT_COLUMNS+1)
const SHOULDER_INDICES := SHAPES.WING_ROWS*SHAPES.WING_SIDES*6
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


# The original shoulder and five long primaries remain byte-for-byte in
# position. This independent construction catches changes to the drip tip.
func _original(side: float) -> SHAPES:
	var m := SHAPES.new()
	var p: Array = WREN.PALETTES[0]
	var dark := Color(p[0])
	var warm := Color(p[1])
	var shade := Color(p[4])
	var edge := Color(p[5])
	m.feather(Vector3(0, 0.01, -0.065), Vector3(side * -0.01, -0.175, 0.65),
		Vector3(side * 0.026, 0.048, 0.01), Vector3.UP, 0.158, 0.073, warm, edge, dark, 22, 10)
	for j in 5:
		var f := float(j)
		m.feather(Vector3(side * (0.046 - 0.004 * f), 0.005 - 0.038 * f, 0.20 + 0.016 * f),
			Vector3(side * (0.004 - 0.003 * f), -0.105 - 0.027 * f, 0.79 - 0.025 * f),
			Vector3(side * 0.024, 0.006, 0), Vector3.UP, 0.039, 0.012, dark, edge, shade, 22, 8, 3)
	return m


func _nearest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b-a
	var ac := c-a
	var n := ab.cross(ac)
	var n2 := n.length_squared()
	if n2 > 1.0e-20:
		var q := p - n*((p-a).dot(n)/n2)
		var aq := q-a
		var u := aq.cross(ac).dot(n)/n2
		var v := ab.cross(aq).dot(n)/n2
		if u >= 0.0 and v >= 0.0 and u+v <= 1.0:
			return q
	var x := Geometry3D.get_closest_point_to_segment(p, a, b)
	var y := Geometry3D.get_closest_point_to_segment(p, b, c)
	var z := Geometry3D.get_closest_point_to_segment(p, c, a)
	if p.distance_squared_to(y) < p.distance_squared_to(x):
		x = y
	if p.distance_squared_to(z) < p.distance_squared_to(x):
		x = z
	return x


# Signed distance to the actual parent shoulder triangles. Godot's front
# faces are clockwise, so the negative cross product points outwards.
func _gap(p: Vector3, points: PackedVector3Array, indices: PackedInt32Array) -> float:
	var best := INF
	var sign_at := 1.0
	for k in range(0, SHOULDER_INDICES, 3):
		var a := points[indices[k]]
		var b := points[indices[k+1]]
		var c := points[indices[k+2]]
		var q := _nearest(p, a, b, c)
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
			sign_at = 1.0 if (p-q).dot(-(b-a).cross(c-a)) >= 0.0 else -1.0
	return sqrt(best)*sign_at


# Match wing.gdshader. Both the shoulder and coverts undergo this deformation
# before the articulated wing transform is applied.
func _wind(p: Vector3, flight: float, down: float, side: float) -> Vector3:
	var outer := smoothstep(0.02, 0.70, p.z)
	var tip := smoothstep(0.34, 0.80, p.z)
	var expansion := flight*outer*(0.23+1.15*down)
	var lag := side*flight*(2.0*down-1.0)*0.070
	var sweep := flight*(0.016+0.025*(1.0-down))
	var drag := flight*(0.018+0.028*(1.0-down))
	var chord := p.y+0.20*p.z-0.015
	return p + Vector3(tip*tip*lag, chord*expansion+tip*tip*sweep, -tip*tip*drag)


func _project(p: Vector3, eye: Vector3, forward: Vector3, right: Vector3, up: Vector3) -> Vector2:
	var ray := p-eye
	return Vector2(ray.dot(right), ray.dot(up)) * (5.3/maxf(0.001, ray.dot(forward)))


func _outside(p: Vector2, hull: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(p, hull):
		return 0.0
	var distance := INF
	for j in hull.size():
		var a := hull[j]
		var b := hull[(j+1)%hull.size()]
		if a.distance_squared_to(b) > 1.0e-12:
			distance = minf(distance, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return distance


func _surface(bird: WREN, index: int, side: float) -> void:
	var mesh: Mesh = bird._wing_surfaces[index].mesh
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var legacy := _original(side)
	_check(points.size() == ORIGINAL_VERTS + SHAPES.COVERT_COUNT*PATCH_VERTS
		and points.size() < 1864 and indices.size()/3 <= 3096,
		"Seven fitted coverts stay within the old vertex and triangle budget")
	_check(mesh.get_surface_count() == 1 and normals.size() == points.size(),
		"One surface and complete normals per wing")
	var unchanged := true
	for i in ORIGINAL_VERTS:
		unchanged = unchanged and points[i].distance_to(legacy._vertices[i]) < 0.000001
	for i in legacy._indices.size():
		unchanged = unchanged and indices[i] == legacy._indices[i]
	_check(unchanged, "Shoulder, primaries and tip geometry are unchanged")
	var finite := true
	var winding := true
	for i in points.size():
		finite = finite and points[i].is_finite() and normals[i].is_finite() and normals[i].length_squared() > 0.8
	for k in range(legacy._indices.size(), indices.size(), 3):
		var a := indices[k]
		var b := indices[k+1]
		var c := indices[k+2]
		var face := (points[b]-points[a]).cross(points[c]-points[a])
		winding = winding and face.dot(normals[a]+normals[b]+normals[c]) < 1.0e-9
	_check(finite and winding, "Fitted coverts have finite normals and clockwise faces")
	var rims := true
	var raised := true
	var wind_clear := true
	for flight: float in [0.0, 0.45, 1.0]:
		for down: float in [0.0, 1.0]:
			var bent := PackedVector3Array()
			for p in points:
				bent.append(_wind(p, flight, down, side))
			for patch in SHAPES.COVERT_COUNT:
				var first := ORIGINAL_VERTS + patch*PATCH_VERTS
				var stride := SHAPES.COVERT_COLUMNS+1
				var centre := first + (SHAPES.COVERT_ROWS/2)*stride + SHAPES.COVERT_COLUMNS/2
				var gap := _gap(bent[centre], bent, indices)
				wind_clear = wind_clear and gap > 0.001 and gap < 0.021
				if flight == 0.0:
					raised = raised and gap > 0.0045 and gap < 0.0085
					for rim: int in [first+SHAPES.COVERT_COLUMNS/2,
						first+SHAPES.COVERT_ROWS*stride+SHAPES.COVERT_COLUMNS/2,
						first+(SHAPES.COVERT_ROWS/2)*stride,
						first+(SHAPES.COVERT_ROWS/2)*stride+SHAPES.COVERT_COLUMNS]:
						var edge_gap := _gap(points[rim], points, indices)
						rims = rims and edge_gap < -0.0007 and edge_gap > -0.004
	_check(rims and raised, "Every rim is buried and each soft centre rises from its parent")
	_check(wind_clear, "Coverts stay joined through the flight deformation")


func _rain(bird: WREN, index: int, side: int) -> void:
	var gesture := RUFFLE.new()
	var surface: MeshInstance3D = bird._wing_surfaces[index]
	var points: PackedVector3Array = surface.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var outside := 0.0
	var stable := true
	var eye := Vector3(-0.02698, 1.133516, -5.31324)
	var forward := Vector3(-0.449065, -0.129634, 0.884045).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward).normalized()
	bird.position = Vector3(-1.04*side, 0.45 if side == 1 else 0.68, -0.049*side)
	bird.rotation = Vector3(0, -0.67*side, 0)
	for cover: float in [0.0, 0.5, 1.0]:
		for shake: float in [-1.0, 0.0, 1.0]:
			gesture.release()
			bird.pose(0.0, -side*0.31, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
			var feet := bird.soles()
			var bill := bird.beak()
			var tip: Vector3 = gesture.pose(bird, side, cover, shake)
			stable = stable and bird.soles() == feet and bird.beak().is_equal_approx(bill) and tip.is_finite()
			var frame: Transform3D = bird.transform * bird._rig.transform * bird._body.transform * bird._wings[index].transform
			var projected := PackedVector2Array()
			for i in ORIGINAL_VERTS:
				projected.append(_project(frame*points[i], eye, forward, right, up))
			var hull := Geometry2D.convex_hull(projected)
			for i in range(ORIGINAL_VERTS, points.size()):
				var p := _project(frame*points[i], eye, forward, right, up)
				outside = maxf(outside, _outside(p, hull))
	gesture.release()
	_check(stable and outside < 0.020, "Rain poses retain bill and feet and keep the original projected wing outline")


func _run() -> void:
	var bird := WREN.new()
	root.add_child(bird)
	bird.setup(0)
	_surface(bird, 0, -1.0)
	_surface(bird, 1, 1.0)
	_rain(bird, 0, -1)
	_rain(bird, 1, 1)
	var other := WREN.new()
	root.add_child(other)
	other.setup(0)
	_check(other._wing_surfaces[0].mesh == bird._wing_surfaces[0].mesh,
		"Identical birds share the combined wing mesh")
	other.free()
	bird.free()
	print("WREN VANES ", checks, " checks, ", failures, " failures")
	quit(1 if failures else 0)
