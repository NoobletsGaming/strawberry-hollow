extends RefCounted
## The fine roots disappear into the loam just beyond the stem. The patch
## surface covers their tips, so the plant has a visible point of contact.


static func build() -> ArrayMesh:
	var points := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for root in 6:
		var angle := TAU * root / 6.0 + 0.19 * sin(root * 2.3)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3.UP.cross(dir)
		var reach := 0.145 + 0.043 * sin(root * 2.7 + 0.6)
		var start := points.size()
		for row in 10:
			var t := row / 9.0
			var centre := dir * (0.006 + reach * t)
			centre += side * 0.032 * sin(PI * t) * sin(root * 1.7 + 0.5)
			centre.y = 0.006 + 0.022 * sin(PI * t) - 0.037 * t * t
			var radius := 0.014 * pow(1.0 - t, 0.85) + 0.0007
			for col in 8:
				var a := TAU * col / 8.0
				points.append(centre + radius * (side * cos(a) + Vector3.UP * sin(a) * 0.70))
				var tint := Color("72803a").lerp(Color("896142"), smoothstep(0.04, 0.72, t))
				colours.append(tint.srgb_to_linear())
				if row > 0:
					var b := start + (row - 1) * 8 + col
					var c := start + (row - 1) * 8 + (col + 1) % 8
					indices.append_array(PackedInt32Array([b, c, b + 8, b + 8, c, c + 8]))
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for tri in range(0, indices.size(), 3):
		var a := indices[tri]
		var b := indices[tri + 1]
		var c := indices[tri + 2]
		var n := (points[c] - points[a]).cross(points[b] - points[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 0.000000001 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
