extends RefCounted
## Small closed, coloured forms. Built once per plumage and shared by every bird.
## The clockwise winding matches Godot's front face convention.

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colours := PackedColorArray()
var _indices := PackedInt32Array()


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
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
