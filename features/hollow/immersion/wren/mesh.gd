extends RefCounted
## Small closed, coloured forms. Built once per plumage and shared by every bird.
## The clockwise winding matches Godot's front face convention.

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _shut := PackedVector2Array()
var _slopes := PackedVector2Array()
var _colours := PackedColorArray()
var _indices := PackedInt32Array()

const WING_ROWS := 22
const WING_SIDES := 10
const COVERT_ROWS := 10
const COVERT_COLUMNS := 6
const COVERT_COUNT := 7


func _vertex(p: Vector3, n: Vector3, c: Color) -> void:
	_vertices.append(p)
	_normals.append(n.normalized())
	_colours.append(c)


func _join(first: int, rows: int, columns: int, reverse := false) -> void:
	for i in rows:
		for j in columns:
			var a := first + i * (columns + 1) + j
			var b := a + columns + 1
			if reverse:
				_indices.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
			else:
				_indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))


func oval(at: Vector3, radius: Vector3, low: Color, high: Color, sides := 18, rings := 11,
		turn := Basis.IDENTITY) -> void:
	var first := _vertices.size()
	for i in rings + 1:
		var theta := PI * float(i) / float(rings)
		for j in sides + 1:
			var phi := TAU * float(j) / float(sides)
			var d := Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi))
			var p := at + turn * (d * radius)
			var n := turn * Vector3(d.x / radius.x, d.y / radius.y, d.z / radius.z)
			_vertex(p, n, low.lerp(high, smoothstep(-0.68, 0.62, d.y)))
	_join(first, rings, sides)


func feather(start: Vector3, tip: Vector3, arch: Vector3, across: Vector3, width: float,
		thickness: float, root: Color, edge: Color, end: Color, rows := 10, sides := 8, bars := 0) -> void:
	# A convex lens with a bent centreline. The pointed ends stay rounded at scene size.
	var first := _vertices.size()
	var travel := tip - start
	for i in rows + 1:
		var t := float(i) / float(rows)
		var wave := maxf(0.0008, sin(PI * pow(t, 0.83)))
		var tangent := (travel + arch * PI * cos(PI * t)).normalized()
		var span := (across - tangent * across.dot(tangent)).normalized()
		var normal := tangent.cross(span).normalized()
		var w := width * pow(wave, 0.64)
		var h := thickness * pow(wave, 0.72)
		var centre := start.lerp(tip, t) + arch * sin(PI * t)
		for j in sides + 1:
			var a := TAU * float(j) / float(sides)
			var c := cos(a)
			var s := sin(a)
			var colour := root.lerp(end, smoothstep(0.42, 1.0, t))
			colour = colour.lerp(edge, 0.38 * pow(absf(c), 7.0))
			if bars > 0:
				# Soft barring follows the vane, with a slight bend across its width.
				var band := smoothstep(0.23, 0.92, sin(TAU * (t * bars + 0.07 * c * c)))
				colour = colour.lerp(root.darkened(0.32), 0.56 * band * sin(PI * t))
			_vertex(centre + span * (w * c) + normal * (h * s),
				span * (c / w) + normal * (s / h), colour)
	_join(first, rows, sides)


## Sample the *triangles* of the continuous shoulder, rather than an
## idealized ellipse. q runs across the vane from belly to crown. The two
## wings use opposite halves of the same closed feather.
func _shoulder_skin(first: int, t: float, q: float, side: float) -> Array:
	var row := clampf(t, 0.0, 1.0) * WING_ROWS
	var i := mini(floori(row), WING_ROWS - 1)
	var u := row - float(i)
	var angle := acos(clampf(q, -0.98, 0.98))
	if side > 0.0:
		angle = TAU - angle
	var column := angle / TAU * WING_SIDES
	var j := mini(floori(column), WING_SIDES - 1)
	var v := column - float(j)
	var a := first + i * (WING_SIDES + 1) + j
	var b := a + WING_SIDES + 1
	var p: Vector3
	var n: Vector3
	var c: Color
	# Match _join's diagonal and barycentric weights exactly.
	if u + v <= 1.0:
		p = _vertices[a] * (1.0-u-v) + _vertices[b] * u + _vertices[a+1] * v
		n = _normals[a] * (1.0-u-v) + _normals[b] * u + _normals[a+1] * v
		c = _colours[a] * (1.0-u-v) + _colours[b] * u + _colours[a+1] * v
	else:
		p = _vertices[a+1] * (1.0-u) + _vertices[b] * (1.0-v) + _vertices[b+1] * (u+v-1.0)
		n = _normals[a+1] * (1.0-u) + _normals[b] * (1.0-v) + _normals[b+1] * (u+v-1.0)
		c = _colours[a+1] * (1.0-u) + _colours[b] * (1.0-v) + _colours[b+1] * (u+v-1.0)
	return [p, n.normalized(), c]


## Low, rounded patches grow out of the shoulder. Every rim is buried in
## its parent vane, so the visible boundary is a soft intersection rather
## than a hard edge or a floating feather. The same wind bends both meshes.
func _covert(first: int, side: float, start: float, length: float, q: float,
		width: float, tint: Color, shade: Color) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var stride := COVERT_COLUMNS + 1
	for i in COVERT_ROWS + 1:
		var u := float(i) / float(COVERT_ROWS)
		var taper := pow(maxf(0.0004, sin(PI * u)), 0.55)
		for j in COVERT_COLUMNS + 1:
			var v := 2.0 * float(j) / float(COVERT_COLUMNS) - 1.0
			var sample := _shoulder_skin(first, start + length*u, q + 0.026*u + width*taper*v, side)
			var p: Vector3 = sample[0]
			var n: Vector3 = sample[1]
			var c: Color = sample[2]
			var dome := pow(maxf(0.0, sin(PI*u)), 1.20) * pow(maxf(0.0, 1.0-v*v), 1.25)
			points.append(p + n * (-0.0022 + 0.0090*dome))
			normals.append(n)
			c = c.lerp(tint, 0.15*dome)
			c = c.lerp(shade, 0.08*dome*smoothstep(0.60, 0.91, u))
			colours.append(c)
	var offset := _vertices.size()
	for i in COVERT_ROWS + 1:
		for j in COVERT_COLUMNS + 1:
			var k := i*stride + j
			var du := points[mini(i+1, COVERT_ROWS)*stride+j] - points[maxi(i-1, 0)*stride+j]
			var dv := points[i*stride+mini(j+1, COVERT_COLUMNS)] - points[i*stride+maxi(j-1, 0)]
			var normal := du.cross(dv).normalized()
			if normal.dot(normals[k]) < 0.0:
				normal = -normal
			normal = normals[k].lerp(normal, 0.55).normalized()
			_vertex(points[k], normal, colours[k])
	var mid := (COVERT_ROWS / 2) * stride + COVERT_COLUMNS / 2
	var along := points[mid+stride] - points[mid-stride]
	var across := points[mid+1] - points[mid-1]
	var reverse := along.cross(across).dot(normals[mid]) > 0.0
	_join(offset, COVERT_ROWS, COVERT_COLUMNS, reverse)


func coverts(first: int, side: float, warm: Color, edge: Color, shade: Color) -> void:
	var tint := warm.lerp(edge, 0.30)
	# The narrower rear row is staggered between the four shoulder coverts.
	for j in 4:
		var q := -0.70 + float(j)*0.465
		var start := 0.105 + 0.012*float(j % 2)
		_covert(first, side, start, 0.315, q, 0.265, tint, shade)
	for j in 3:
		var q := -0.475 + float(j)*0.475
		var start := 0.345 + 0.010*float(j % 2)
		_covert(first, side, start, 0.305, q, 0.285, tint, shade)


func cord(points: PackedVector3Array, radii: PackedFloat32Array, colour: Color, sides := 7) -> void:
	var first := _vertices.size()
	for i in points.size():
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(0, i - 1)]).normalized()
		var reference := Vector3.UP if absf(tangent.y) < 0.86 else Vector3.RIGHT
		var span := tangent.cross(reference).normalized()
		var normal := tangent.cross(span).normalized()
		for j in sides + 1:
			var angle := TAU * float(j) / float(sides)
			var n := span * cos(angle) + normal * sin(angle)
			_vertex(points[i] + n * radii[mini(i, radii.size() - 1)], n, colour)
	_join(first, points.size() - 1, sides)


# Rest-space fit to the same 48-sided cheek sections used by body().
# X points out through the eye, Z along the lid. The brow rounds back
# more steeply than the throat, hence the short curve above the crease.
static func _cheek(y: float,z: float) -> float:
	var crown := maxf(.0,y+.002)
	var high := maxf(.0,y)
	return .00168 + .3734*y - .0633*z - 2.01*crown*crown \
		- 1.865*z*z + .81*y*z - 15.29*high*high*high


static func _seam(z: float) -> float:
	var u := z/.063
	return -.008+.012*u*u


func closed_lid(side: float, tint: Color) -> void:
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for k in 9:
		var u := float(k)/4.-1.
		var z := .060*u
		var y := _seam(z)
		points.append(Vector3(side*(_cheek(y,z)+.0004),y,z))
		widths.append(.0054*(1.-absf(u*u*u))+.0009)
	cord(points,widths,tint,7)


# A single curved cap with an inset rim. The back of the old whole
# sphere sat in the cheek. Use its triangle budget for the visible
# surface instead. Store each closing position in this mesh's UVs.
const EYE_STEPS := 12
const EYE_AROUND := 20
const EYE_CLOSE := .84375


func cornea(side: float, radii: Vector3) -> void:
	for row in EYE_STEPS+1:
		var angle := (2.*float(row)/EYE_STEPS-1.)*1.525
		for col in EYE_AROUND+1:
			var sweep := (2.*float(col)/EYE_AROUND-1.)*1.54
			var depth := cos(angle)*cos(sweep)
			var u := sin(angle)*cos(sweep)
			var v := sin(sweep)
			var y := radii.y*u
			var z := radii.z*v
			var x := _cheek(y,z)+radii.x*depth-.0057
			var high := maxf(.0,y)
			var dy := .3734-4.02*maxf(.0,y+.002)+.81*z-45.87*high*high
			var dz := -.0633-3.73*z+.81*y
			var normal := Vector3(side*depth,u*radii.x/radii.y-dy*depth,v*radii.x/radii.z-dz*depth)
			_vertex(Vector3(side*x,y,z),normal,Color(.5+.5*sin(angle),depth,.0))
			var end_z := z*EYE_CLOSE
			var end_y := _seam(end_z)+.0055*u
			var end_x := _cheek(end_y,end_z)+.012*depth-.0048
			_shut.append(Vector2(side*end_x,end_y))
			# Store the two slopes in the same scale as the unit normal.
			# The missing X component stays constant along the motion.
			var top := maxf(.0,end_y)
			var brow := .3734-4.02*maxf(.0,end_y+.002)+.81*end_z-45.87*top*top
			var along := -.0633-3.73*end_z+.81*end_y
			var slope := .024*end_z/(.063*.063)
			var vertical := .012*u/.0055
			var corner := .012*v/(radii.z*EYE_CLOSE)-slope*vertical
			_slopes.append(Vector2(vertical-brow*depth,corner-along*depth)/normal.length())
	_join(0,EYE_STEPS,EYE_AROUND,side>.0)


func bill(upper: bool, root: Color, tip: Color) -> void:
	# A wedge with a curved roof and a flat closing surface. The two halves can
	# part at the hinge without exposing the inside of a hollow cone.
	var rows := 12
	var sides := 10
	var first := _vertices.size()
	var sign_y := 1.0 if upper else -1.0
	var length := 0.275 if upper else 0.247
	for i in rows + 1:
		var t := float(i) / float(rows)
		var taper := maxf(0.001, pow(1.0 - t, 0.77))
		var width := (0.074 if upper else 0.068) * taper
		var height := (0.057 if upper else 0.033) * taper
		var centre := Vector3(0, -0.009 * t + 0.005 * sin(PI * t), -length * t)
		for j in sides + 1:
			var a := PI * float(j) / float(sides)
			var p := centre + Vector3(width * cos(a), sign_y * height * sin(a), 0)
			var n := Vector3(cos(a) / width, sign_y * sin(a) / height, -3.0)
			_vertex(p, n, root.lerp(tip, smoothstep(0.30, 1.0, t)))
	_join(first, rows, sides, upper)
	first = _vertices.size()
	for i in rows + 1:
		var t := float(i) / float(rows)
		var width := (0.074 if upper else 0.068) * maxf(0.001, pow(1.0 - t, 0.77))
		var centre := Vector3(0, -0.009 * t + 0.005 * sin(PI * t), -length * t)
		for side in 2:
			var direction := (-1.0 if side == 0 else 1.0) * (1.0 if upper else -1.0)
			_vertex(centre + Vector3(direction * width, 0, 0), Vector3.DOWN if upper else Vector3.UP,
				root.lerp(tip, smoothstep(0.30, 1.0, t)) * Color(0.72, 0.66, 0.62))
	_join(first, rows, 1, true)


func _body_point(section: Vector4, angle: float) -> Vector3:
	var bias := 0.15 * smoothstep(0.04, 0.30, section.x)
	return Vector3(sin(angle) * maxf(0.0005, section.y) * (1.0 - bias * cos(angle)),
		section.x, section.w + cos(angle) * maxf(0.0005, section.z))


func _plumage_colour(p: Vector3, dark: Color, warm: Color, buff: Color, cream: Color, shade: Color) -> Color:
	var colour := warm.lerp(dark, 0.52 * smoothstep(0.22, 0.57, p.y))
	var belly := 1.0 - smoothstep(-0.29, -0.025, p.y)
	var breast := (1.0 - smoothstep(-0.18, 0.27, p.z)) * (1.0 - smoothstep(0.22, 0.43, p.y))
	colour = colour.lerp(buff, maxf(belly * 0.83, breast * 0.95))
	# A broad warm bib fades into the cheeks and belly without a separate patch.
	var throat := (1.0 - smoothstep(-0.48, -0.22, p.z)) * smoothstep(-0.14, 0.08, p.y)
	throat *= 1.0 - smoothstep(0.24, 0.38, p.y)
	colour = colour.lerp(cream, 0.49 * throat)
	var t := clampf((p.z + 0.53) / 0.36, 0.0, 1.0)
	var side := smoothstep(0.085, 0.17, absf(p.x))
	var ends := smoothstep(-0.55, -0.51, p.z) * (1.0 - smoothstep(-0.22, -0.15, p.z))
	var brow_y := 0.445 + 0.018 * sin(PI * t) - 0.024 * t
	var taper := pow(maxf(0.0, sin(PI * t)), 0.8)
	var brow := (1.0 - smoothstep(0.004 + 0.005 * taper, 0.009 + 0.026 * taper, absf(p.y - brow_y))) * side * ends
	colour = colour.lerp(cream, 0.59 * brow * taper)
	var eye_line := (1.0 - smoothstep(0.024, 0.060, absf(p.y - (0.35 - 0.027 * t)))) * side * ends
	colour = colour.lerp(shade, 0.27 * eye_line)
	# A warm patch of down under the eye, following the cheek contour.
	var cheek := Vector2((p.y - .252)/.089,(p.z+.402)/.126).length()
	colour = colour.lerp(Color("dfa070"), .48*side*(1.-smoothstep(.1,1.16,cheek)))
	return colour


func body(profile: Array, dark: Color, warm: Color, buff: Color, cream: Color, shade: Color) -> void:
	# Horizontal sections form a single continuous belly, throat, cheek and crown.
	var sections: Array[Vector4] = []
	const STEPS := 5
	const SIDES := 48
	for i in profile.size() - 1:
		var a: Vector4 = profile[maxi(0, i - 1)]
		var b: Vector4 = profile[i]
		var c: Vector4 = profile[i + 1]
		var d: Vector4 = profile[mini(profile.size() - 1, i + 2)]
		for j in STEPS:
			sections.append(b.cubic_interpolate(c, a, d, float(j) / STEPS))
	sections.append(profile.back())
	var first := _vertices.size()
	for i in sections.size():
		var section := sections[i]
		var below := sections[maxi(0, i - 1)]
		var above := sections[mini(sections.size() - 1, i + 1)]
		for j in SIDES + 1:
			var angle := TAU * float(j) / SIDES
			var p := _body_point(section, angle)
			var along := _body_point(above, angle) - _body_point(below, angle)
			var around := _body_point(section, angle + 0.001) - _body_point(section, angle - 0.001)
			var normal := around.cross(along)
			_vertex(p, normal, _plumage_colour(p, dark, warm, buff, cream, shade))
	_join(first, sections.size() - 1, SIDES)
	_down()


# A sparse, directional fringe grows from the actual triangles of the
# breast and crown. The skin shader lifts only the grazing silhouettes.
func _down() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 720496
	var count := floori(_indices.size()/3.)
	for i in 1760:
		var k := rng.randi_range(0,count-1)*3
		var a := _indices[k]
		var b := _indices[k+1]
		var c := _indices[k+2]
		var u := rng.randf()
		var v := sqrt(rng.randf())
		var root := _vertices[a].lerp(_vertices[b].lerp(_vertices[c],u),v)
		if root.y>.21 and root.y<.39 and root.z<-.37:
			continue
		var n := _normals[a].lerp(_normals[b].lerp(_normals[c],u),v).normalized()
		var across := n.cross(Vector3.UP if absf(n.y)<.8 else Vector3.RIGHT).normalized()
		var half_span := across.rotated(n,rng.randf_range(0.,PI)) * rng.randf_range(.003,.006)
		var sweep := Vector3(rng.randf_range(-.24,.24),-.7,.6).slide(n)
		var base := _colours[a].lerp(_colours[b].lerp(_colours[c],u),v)
		base.a = 0.
		var tip := base.lightened(.064)
		tip.a = rng.randf_range(.34,.72)
		var start := _vertices.size()
		_vertex(root-half_span,n,base)
		_vertex(root+half_span,n,base)
		_vertex(root+sweep*rng.randf_range(.008,.018),n,tip)
		_indices.append_array(PackedInt32Array([start,start+1,start+2,start+1,start,start+2]))


func finish() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colours
	if not _shut.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = _shut
		arrays[Mesh.ARRAY_TEX_UV2] = _slopes
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
