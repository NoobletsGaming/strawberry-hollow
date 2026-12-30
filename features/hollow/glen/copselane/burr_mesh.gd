extends RefCounted
## Small indexed surfaces for the hedgehog. Colours are supplied in linear space.

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colours := PackedColorArray()
var uvs := PackedVector2Array()
var surface_tags := PackedVector2Array()
var indices := PackedInt32Array()

func _vertex(p: Vector3, n: Vector3, tint: Color, uv: Vector2, surface := 0.0) -> void:
	vertices.append(p)
	normals.append(n)
	colours.append(tint)
	uvs.append(uv)
	surface_tags.append(Vector2(surface, 0.0))

## Longitudinal rows, circumferential columns. Godot uses clockwise faces.
func patch(points: PackedVector3Array, tints: PackedColorArray, rows: int, cols: int, wrapped := false, reverse := false,
		normal_hints := PackedVector3Array(), soften := 0.0, surface := 0.0) -> void:
	var first := vertices.size()
	for i in rows:
		for j in cols:
			var before := maxi(0, j - 1)
			var after := mini(cols - 1, j + 1)
			if wrapped and (j == 0 or j == cols - 1):
				before = cols - 2
				after = 1
			var du := points[mini(rows - 1, i + 1) * cols + j] - points[maxi(0, i - 1) * cols + j]
			var dv := points[i * cols + after] - points[i * cols + before]
			var n := dv.cross(du).normalized()
			if reverse:
				n = -n
			if n.length_squared() < 0.5:
				n = Vector3.UP
			# A shallow quill sits in a common coat. Blend its lighting normal
			# toward the underlying body without changing its outline or bounds.
			if normal_hints.size() == points.size():
				n = n.lerp(normal_hints[i * cols + j], soften).normalized()
			_vertex(points[i * cols + j], n, tints[i * cols + j],
				Vector2(float(i) / float(rows - 1), float(j) / float(cols - 1)), surface)
	for i in rows - 1:
		for j in cols - 1:
			var a := first + i * cols + j
			if reverse:
				indices.append_array(PackedInt32Array([a, a + 1, a + cols, a + 1, a + cols + 1, a + cols]))
			else:
				indices.append_array(PackedInt32Array([a, a + cols, a + 1, a + 1, a + cols, a + cols + 1]))

## An oval with analytic normals, useful for the little connected paw volumes.
func oval(centre: Vector3, radii: Vector3, low: Color, high: Color, rings: int, sides: int, frame := Basis.IDENTITY) -> void:
	var first := vertices.size()
	for i in rings + 1:
		var t := float(i) / float(rings)
		var a := PI * t
		for j in sides + 1:
			var v := float(j) / float(sides)
			var b := TAU * v
			var unit := Vector3(sin(a) * cos(b), sin(a) * sin(b), -cos(a))
			var p := centre + frame * (unit * radii)
			var n := (frame * Vector3(unit.x / radii.x, unit.y / radii.y, unit.z / radii.z)).normalized()
			var tint := low.lerp(high, smoothstep(-0.85, 0.85, unit.y))
			_vertex(p, n, tint, Vector2(t, v))
	for i in rings:
		for j in sides:
			var k := first + i * (sides + 1) + j
			indices.append_array(PackedInt32Array([k, k + sides + 1, k + 1, k + 1, k + sides + 1, k + sides + 2]))

## Fine tapered curves for the muzzle. The ends tuck into the coat.
func tube(path: PackedVector3Array, radii: PackedFloat32Array, tint: Color, sides: int) -> void:
	var first := vertices.size()
	for i in path.size():
		var axis := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var ref := Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.90 else Vector3.RIGHT
		var across := axis.cross(ref).normalized()
		var up := axis.cross(across).normalized()
		for j in sides:
			var a := TAU * float(j) / float(sides)
			var n := across * cos(a) + up * sin(a)
			_vertex(path[i] + n * radii[i], n, tint, Vector2(float(i) / float(path.size() - 1), float(j) / float(sides)))
	for i in path.size() - 1:
		for j in sides:
			var a := first + i * sides + j
			var b := first + i * sides + (j + 1) % sides
			indices.append_array(PackedInt32Array([a, a + sides, b, b, a + sides, b + sides]))

func finish() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = surface_tags
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
