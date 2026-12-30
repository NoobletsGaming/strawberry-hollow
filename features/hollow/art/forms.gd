extends RefCounted
## Small volumes, fused into one indexed surface per finish. Distances are in
## the artist's local space. In the lower wood one unit is five centimetres.
## Supply pigment in sRGB, keep the normals smooth all the way round the lip.

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colours := PackedColorArray()
var coords := PackedVector2Array()
var triangles := PackedInt32Array()

func put(p: Vector3, n: Vector3, color: Color, uv := Vector2.ZERO) -> void:
	vertices.append(p)
	normals.append(n)
	colours.append(color)
	coords.append(uv)

func connect_strip(start: int, steps: int, winding := false) -> void:
	for j in steps:
		var a := start+j
		var b := a+steps+1
		if winding:
			triangles.append(a)
			triangles.append(a+1)
			triangles.append(b)
			triangles.append(b)
			triangles.append(a+1)
			triangles.append(b+1)
		else:
			triangles.append(a)
			triangles.append(b)
			triangles.append(a+1)
			triangles.append(b)
			triangles.append(b+1)
			triangles.append(a+1)

func oval(centre: Vector3, radii: Vector3, tone: Color, axes := Basis.IDENTITY,
		around := 18, steps := 11, taper := 0.0, shade := 0.10) -> void:
	var ink := tone.srgb_to_linear()
	for j in steps+1:
		var f := float(j)/steps
		var angle := (f-0.5)*PI
		var width := cos(angle)
		var y := sin(angle)
		var k := 1.0 - y*taper
		var tint := ink.lerp(ink.darkened(shade),1.0-f)
		for i in around+1:
			var s := float(i)/around
			var ray := Vector3(cos(TAU*s),0,sin(TAU*s))
			var pos := ray*width*k + Vector3.UP*y
			var n := (ray*width + Vector3.UP*(y*k+taper*width*width))/radii
			put(centre+axes*(pos*radii), (axes*n).normalized(),tint, Vector2(s,f))
		if j > 0:
			connect_strip(vertices.size() - 2*(around+1),around,true)

func capsule(a: Vector3, b: Vector3, radius: float, tone: Color,
		roundness := 0.62, taper := 0.0, segments := 12) -> void:
	if a.distance_squared_to(b) < 0.0000000001:
		return
	var basis := Basis(Quaternion(Vector3.UP,a.direction_to(b)))
	oval((a+b)*0.5,Vector3(radius,0.5*a.distance_to(b)+radius*roundness,radius),
		tone,basis,segments,8,taper)

func twig(points: PackedVector3Array, radii: PackedFloat32Array, tone: Color, sides := 10,
		flute := 0.0, grain := 0.0) -> void:
	var x := Vector3.RIGHT
	var shade := tone.srgb_to_linear()
	var arc := 0.0
	for i in points.size():
		var first := maxi(0,i-1)
		var last := mini(i+1, points.size()-1)
		var tangent := points[first].direction_to(points[last])
		if absf(x.dot(tangent)) > 0.985:
			x = Vector3.UP if absf(tangent.y) < 0.95 else Vector3.BACK
		x = x.slide(tangent).normalized()
		var z := x.cross(tangent).normalized()
		arc += points[i].distance_to(points[first])
		var slope := (radii[last]-radii[first])/maxf(0.00001,points[last].distance_to(points[first]))
		for k in sides+1:
			var u := float(k)/sides
			var a := TAU*u
			var n := x*cos(a)+z*sin(a)
			var bump := sin(a*5.0+arc*2.0)*0.64 + sin(a*7.0-arc*0.4)*0.36
			var tint := shade.lerp(shade.darkened(grain),(1.0-bump)*0.5)
			put(points[i]+radii[i]*n*(1.0+flute*bump),(n-tangent*slope).normalized(),tint,Vector2(u,arc))
		if i > 0:
			connect_strip(vertices.size()-2*(sides+1),sides,true)

func path(start: Vector3, mid: Vector3, end: Vector3, r0: float, r1: float,
		tone: Color, steps := 8, sides := 8, flute := 0.0) -> void:
	var pts := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in steps+1:
		var s := float(i)/steps
		pts.append(start.lerp(mid,s).lerp(mid.lerp(end,s),s))
		widths.append(lerpf(r0,r1,s))
	twig(pts,widths,tone,sides,flute,flute*1.5)

func mesh(mat: Material = null) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_INDEX] = triangles
	var result := ArrayMesh.new()
	if not vertices.is_empty():
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		if mat:
			result.surface_set_material(0,mat)
	return result

func finish(parent: Node3D, label: String, mat: Material = null, shadows := true) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	var pigment := mat
	if not pigment:
		var plain := StandardMaterial3D.new()
		plain.vertex_color_use_as_albedo = true
		plain.roughness = 0.77
		pigment = plain
	item.mesh = mesh(pigment)
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item
