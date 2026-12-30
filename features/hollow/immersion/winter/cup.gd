extends MeshInstance3D
## An empty acorn cup and a woven offcut. The origin is the water surface,
## relative to the twig. No water or moving parts belong to this mesh.

const WOVEN := preload("res://features/hollow/workshop/woven.gd")
const HEDGE := preload("res://features/hollow/immersion/verge/hedgerow.gd")
const WATER := Vector3(0.55896, 0.754, -0.03418)
const SIDES := 32
const STRANDS := 11
# From the outer heel, over the rolled lip, down to the inner floor.
const PROFILE := [
	Vector2(0.0,-.110), Vector2(.020,-.108), Vector2(.043,-.102),
	Vector2(.068,-.090), Vector2(.092,-.073), Vector2(.114,-.052),
	Vector2(.132,-.029), Vector2(.145,-.010), Vector2(.154,.001),
	Vector2(.157,.006), Vector2(.155,.010), Vector2(.149,.012),
	Vector2(.141,.012), Vector2(.136,.0105), Vector2(.132,.006),
	Vector2(.130,0.0), Vector2(.123,-.023), Vector2(.111,-.041),
	Vector2(.094,-.058), Vector2(.069,-.073), Vector2(.038,-.082), Vector2(0.0,-.085),
]

class CupMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()

	func vertex(p: Vector3, n: Vector3, c: Color) -> int:
		var i := points.size()
		points.append(p)
		normals.append(n.normalized())
		colours.append(c.srgb_to_linear())
		return i

	# Godot uses clockwise front faces. All components supply outward normals.
	func tri(a: int, b: int, c: int) -> void:
		var face := (points[b] - points[a]).cross(points[c] - points[a])
		if face.length_squared() < 1e-18:
			return
		if face.dot(normals[a] + normals[b] + normals[c]) > 0.0:
			indices.append_array(PackedInt32Array([a,c,b]))
		else:
			indices.append_array(PackedInt32Array([a,b,c]))

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a,b,c)
		tri(a,c,d)

	func mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result

static var _meshes: Dictionary = {}
static var _material: StandardMaterial3D
var cloth: int = -1


func setup(code: int) -> void:
	cloth = code
	# The acorn pattern identifies this offcut. Invalid codes use its first dye.
	var dye := WOVEN.dye_of(cloth) if cloth >= 0 and cloth < WOVEN.CODE_COUNT \
		and WOVEN.pattern_of(cloth) == 3 else 0
	if not _meshes.has(dye):
		var twig := HEDGE.new()
		var g := CupMesh.new()
		_shell(g)
		_scales(g)
		_cloth(g, twig, dye)
		_knot(g, twig, dye)
		_fringe(g, twig, dye)
		twig.free()
		_meshes[dye] = g.mesh()
	if not _material:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.88
	mesh = _meshes[dye]
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _shell_point(r: float, y: float, a: float) -> Vector3:
	var wav := 0.65*sin(3.0*a + 0.4) + 0.35*sin(7.0*a - 1.2)
	var fade := minf(r/0.13, 1.0)
	var rr := r + 0.00048*wav*fade
	var yy := y + 0.00035*sin(5.0*a + 0.4)*fade*smoothstep(-0.045, 0.012, y)
	return Vector3(rr*cos(a), yy, rr*sin(a))


static func _shell(g: CupMesh) -> void:
	var rings: Array[PackedInt32Array] = []
	for i in PROFILE.size():
		var shape: Vector2 = PROFILE[i]
		var ring := PackedInt32Array()
		if shape.x == 0.0:
			ring.append(g.vertex(Vector3(0,shape.y,0), Vector3.DOWN if i == 0 else Vector3.UP,
				Color("735036") if i == 0 else Color("bb9059")))
		else:
			for j in SIDES:
				var a := TAU*float(j)/SIDES
				var p := _shell_point(shape.x, shape.y, a)
				var before: Vector2 = PROFILE[maxi(i - 1, 0)]
				var after: Vector2 = PROFILE[mini(i + 1, PROFILE.size() - 1)]
				var along := _shell_point(after.x, after.y, a) - _shell_point(before.x, before.y, a)
				var around := _shell_point(shape.x, shape.y, a + 0.001) - _shell_point(shape.x, shape.y, a - 0.001)
				var n := along.cross(around).normalized()
				var grain := 0.5 + 0.19*sin(9.0*a + shape.y*41.0) + 0.14*sin(15.0*a - shape.y*63.0)
				var c := Color("654730").lerp(Color("926944"), grain)
				if i >= 9 and i <= 13:
					c = Color("947044").lerp(Color("bb9158"), grain)
				elif i > 13:
					c = Color("a77c49").lerp(Color("d6ad70"), 0.35 + 0.45*grain)
				ring.append(g.vertex(p, n, c))
		rings.append(ring)
	for i in rings.size() - 1:
		var a := rings[i]
		var b := rings[i + 1]
		for j in SIDES:
			var k := (j + 1)%SIDES
			if a.size() == 1:
				g.tri(a[0], b[j], b[k])
			elif b.size() == 1:
				g.tri(a[j], b[0], a[k])
			else:
				g.quad(a[j], b[j], b[k], a[k])


static func _outer_radius(y: float) -> float:
	for i in 9:
		var a: Vector2 = PROFILE[i]
		var b: Vector2 = PROFILE[i + 1]
		if y <= b.y:
			return lerpf(a.x, b.x, clampf((y - a.y)/(b.y - a.y), 0.0, 1.0))
	return PROFILE[9].x


static func _scale_point(y: float, a: float, width: float, t: float, u: float) -> Vector3:
	var shape := 0.14 + 0.86*pow(maxf(0.0, sin(PI*pow(t, 0.78))), 0.68)
	var angle := a + width*shape*u
	var yy := y - 0.021*t
	var p := _shell_point(_outer_radius(yy), yy, angle)
	var rise := 0.00045 + 0.0038*sin(PI*t)*(1.0 - u*u) + 0.0012*t
	return p + Vector3(cos(angle), 0, sin(angle))*rise


static func _scales(g: CupMesh) -> void:
	var counts := [8,11,14,16]
	var tops := [-0.068,-0.048,-0.028,-0.007]
	for row in 4:
		var count: int = counts[row]
		for j in count:
			var a := TAU*(float(j) + 0.5*(row%2))/count + 0.19*row
			var y: float = tops[row] + 0.0012*sin(2.7*j + row)
			var width := TAU/count*0.49
			var ids := PackedInt32Array()
			for ti in 5:
				var t := float(ti)/4.0
				for ui in 3:
					var u := float(ui - 1)
					var p := _scale_point(y, a, width, t, u)
					var dt := _scale_point(y,a,width,minf(t+0.0005,1.0),u) \
						- _scale_point(y,a,width,maxf(t-0.0005,0.0),u)
					var du := _scale_point(y,a,width,t,minf(u+0.0005,1.0)) \
						- _scale_point(y,a,width,t,maxf(u-0.0005,-1.0))
					var n := dt.cross(du).normalized()
					if n.dot(Vector3(p.x,0,p.z)) < 0.0:
						n = -n
					var c := Color("795638").lerp(Color("ab8050"), 0.38 + 0.14*sin(j*2.1 + row) + 0.18*t)
					c = c.darkened(0.12*absf(u))
					ids.append(g.vertex(p,n,c))
			for ti in 4:
				for ui in 2:
					var k := ti*3 + ui
					g.quad(ids[k],ids[k+3],ids[k+4],ids[k+1])


static func _wood_normal(twig: HEDGE, x: float, a: float) -> Vector3:
	var dx := twig._twig_point(x+0.0005,a) - twig._twig_point(x-0.0005,a)
	var da := twig._twig_point(x,a+0.0005) - twig._twig_point(x,a-0.0005)
	return dx.cross(da).normalized()


static func _wood(twig: HEDGE, x: float, a: float, lift: float) -> Vector3:
	return twig._twig_point(x,a) + _wood_normal(twig,x,a)*lift - WATER


static func _cloth_coords(u: float, v: float) -> Vector2:
	var x := WATER.x + 0.215*u + 0.004*sin(5.0*v + 2.0*u)*u*u
	var back := 1.0-v
	var a := lerpf(0.92, 3.10, v) + 0.035*sin(5.6*u + 0.6)*pow(v,5.0) \
		+ 0.018*sin(4.0*u)*back*back*back*back
	return Vector2(x,a)


static func _under_cup(p: Vector3) -> Vector3:
	# The offcut is compressed below the inner floor where the heel beds
	# into the twig. Leave a small margin for the scalloped shell surface.
	var r := Vector2(p.x,p.z).length()
	if r >= PROFILE[15].x:
		return p
	for i in range(PROFILE.size()-1,15,-1):
		var a: Vector2 = PROFILE[i]
		var b: Vector2 = PROFILE[i-1]
		if r <= b.x:
			var floor_y := lerpf(a.y,b.y,clampf((r-a.x)/(b.x-a.x),0.0,1.0))
			p.y = minf(p.y,floor_y - 0.002)
			return p
	return p


static func _cloth(g: CupMesh, twig: HEDGE, dye: int) -> void:
	var palette: Array = WOVEN.COLOURS[dye]
	const STEPS := 2*STRANDS
	for warp: bool in [true,false]:
		for strand in STRANDS:
			var ids := PackedInt32Array()
			var tint: Color = palette[0].lerp(palette[2], 0.13 + 0.08*sin(1.7*strand)) if warp \
				else palette[3].lerp(palette[1], 0.18 + 0.07*cos(2.3*strand))
			for step in STEPS + 1:
				var along := float(step)/STEPS
				var lift := 0.0045*cos(PI*(along*STRANDS - 0.5 + strand)) * (1.0 if warp else -1.0)
				for cross_index in 3:
					var side := float(cross_index - 1)
					var across := (float(strand) + 0.5 + 0.43*side)/STRANDS
					var u := 2.0*(across if warp else along) - 1.0
					var v := along if warp else across
					var uv := _cloth_coords(u,v)
					var n := _wood_normal(twig,uv.x,uv.y)
					var lateral := Vector3.RIGHT.slide(n).normalized() if warp else n.cross(Vector3.RIGHT).normalized()
					var p := _under_cup(_wood(twig,uv.x,uv.y,0.0075 + lift + 0.0015*(1.0-side*side)))
					var warp_cell := clampi(floori((across if warp else along)*8.0),0,7)
					var weft_cell := clampi(floori((along if warp else across)*8.0),0,7)
					var pigment := tint
					if WOVEN.acorn(warp_cell,weft_cell):
						pigment = pigment.lerp(palette[1] if not warp else palette[3],0.44 if not warp else 0.18)
					ids.append(g.vertex(p,(n + lateral*(0.32*side)).normalized(),pigment.darkened(0.08*absf(side))))
			for step in STEPS:
				for cross_index in 2:
					var k := step*3 + cross_index
					g.quad(ids[k],ids[k+3],ids[k+4],ids[k+1])


static func _cord(g: CupMesh, path: PackedVector3Array, radii: PackedFloat32Array,
		c: Color, sides: int, closed: bool) -> void:
	var ids := PackedInt32Array()
	for i in path.size():
		var prev := posmod(i-1,path.size()) if closed else maxi(0,i-1)
		var next := (i+1)%path.size() if closed else mini(path.size()-1,i+1)
		var tangent := (path[next]-path[prev]).normalized()
		var u := tangent.cross(Vector3.UP).normalized()
		if u.length_squared() < 0.1:
			u = tangent.cross(Vector3.RIGHT).normalized()
		var v := tangent.cross(u).normalized()
		for j in sides:
			var a := TAU*float(j)/sides
			var n := u*cos(a) + v*sin(a)
			ids.append(g.vertex(path[i] + n*radii[i], n, c))
	for i in (path.size() if closed else path.size()-1):
		var next := (i+1)%path.size()
		for j in sides:
			var k := (j+1)%sides
			g.quad(ids[i*sides+j],ids[next*sides+j],ids[next*sides+k],ids[i*sides+k])


static func _knot(g: CupMesh, twig: HEDGE, dye: int) -> void:
	var palette: Array = WOVEN.COLOURS[dye]
	for loop in 2:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 12:
			var a := TAU*float(i)/12.0
			var x := WATER.x + 0.070 + (0.025 if loop == 0 else 0.013)*cos(a) - 0.004*loop
			var angle := 2.70 + (0.011 if loop == 0 else 0.020)*sin(a)/0.19
			var lift := 0.018 + 0.005*sin(2.0*a) + 0.004*loop
			path.append(_wood(twig,x,angle,lift))
			radii.append(0.0044)
		_cord(g,path,radii,palette[1] if loop == 0 else palette[0],5,true)
	for tail in 2:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 8:
			var t := float(i)/7.0
			var x := WATER.x + 0.070 + (0.040 if tail == 0 else -0.032)*t
			var angle := 2.70 + (0.34 if tail == 0 else 0.26)*t
			path.append(_wood(twig,x,angle,lerpf(0.021,0.009,t)))
			radii.append(lerpf(0.0040,0.0017,t))
		_cord(g,path,radii,palette[0],4,false)


static func _fringe(g: CupMesh, twig: HEDGE, dye: int) -> void:
	var palette: Array = WOVEN.COLOURS[dye]
	for strand in [0,3,6,9]:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 4:
			var t := float(i)/3.0
			var u := 2.0*(float(strand)+0.5)/STRANDS - 1.0 + 0.025*sin(2.1*strand)*t
			var uv := _cloth_coords(u,1.0 + (0.045 + 0.012*sin(strand))*t)
			path.append(_wood(twig,uv.x,uv.y,0.008 - 0.003*t))
			radii.append(lerpf(0.0027,0.0006,t))
		_cord(g,path,radii,palette[0],4,false)
