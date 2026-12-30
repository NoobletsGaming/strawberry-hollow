extends RefCounted
## Smooth the native cuff in its existing UV parameterization. The fitted
## surface retains every UV, index and skin weight. A poor fit leaves the
## original cuff untouched so the adventure can safely fall back.

const TURNS := 5.

static func fit(source: ArrayMesh) -> ArrayMesh:
	if source.get_surface_count() == 0 or source.get_blend_shape_count() != 0: return null
	var first := source.surface_get_arrays(0)
	if not first[Mesh.ARRAY_VERTEX] is PackedVector3Array or not first[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
		return null
	var vertices: PackedVector3Array = first[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = first[Mesh.ARRAY_TEX_UV]
	if vertices.size() != uv.size() or vertices.size() < 24: return null
	var low := INF
	var high := -INF
	for p: Vector2 in uv:
		low = minf(low, p.x)
		high = maxf(high, p.x)
	if absf((high - low) - TURNS) > .08: return null
	var coeff := _coefficients(vertices, uv)
	if coeff.size() != 6: return null
	var error := 0.
	for i in vertices.size():
		var angle := TAU * uv[i].x / TURNS
		error += _position(coeff, uv[i].y, angle).distance_squared_to(vertices[i])
	error = sqrt(error / float(vertices.size()))
	if error > .012: return null
	var frame := Basis(coeff[1], coeff[2], coeff[3])
	if absf(frame.determinant()) < .0000001: return null
	var inverse := frame.inverse()
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: return null
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals := PackedVector3Array()
		if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array: normals = arrays[Mesh.ARRAY_NORMAL]
		var tex := PackedVector2Array()
		if arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array: tex = arrays[Mesh.ARRAY_TEX_UV]
		var tangents := PackedFloat32Array()
		var has_tangents: bool = arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array and arrays[Mesh.ARRAY_TANGENT].size() == points.size() * 4
		for i in points.size():
			var v: float
			var angle: float
			var offset := 0.
			if surface == 0:
				v = tex[i].y
				angle = TAU * tex[i].x / TURNS
			else:
				# Project the lining and rolled edges onto the same tube. Retain
				# their depth so the inside edge keeps its original thickness.
				var guess := inverse * (points[i] - coeff[0])
				v = clampf(guess.x, -.12, 1.12)
				angle = atan2(guess.z, guess.y)
				for iteration in 3:
					var p := _position(coeff, v, angle)
					var dv := _dv(coeff, angle)
					var da := _da(coeff, v, angle)
					var delta := points[i] - p
					var det := dv.length_squared() * da.length_squared() - pow(dv.dot(da), 2.)
					if absf(det) < .00000001: break
					v = clampf(v + (delta.dot(dv) * da.length_squared() - delta.dot(da) * dv.dot(da)) / det, -.12, 1.12)
					angle += (delta.dot(da) * dv.length_squared() - delta.dot(dv) * dv.dot(da)) / det
			var p := _position(coeff, v, angle)
			var da := _da(coeff, v, angle)
			var dv := _dv(coeff, angle)
			var normal := da.cross(dv).normalized()
			if normal.is_zero_approx(): return null
			var old_normal := normals[i] if normals.size() == points.size() else normal
			if normal.dot(old_normal) < 0.: normal = -normal
			if surface != 0:
				var depth := (points[i] - p).dot(normal)
				p += normal * depth
				# The native lining may be a cap, whose normal is along the tube.
				if absf(old_normal.dot(normal)) < .65: normal = old_normal.normalized()
			points[i] = p
			if normals.size() == points.size(): normals[i] = normal
			if has_tangents:
				var tangent := (da - normal * normal.dot(da)).normalized()
				if tangent.is_zero_approx(): tangent = dv.normalized()
				var sign := 1. if normal.cross(tangent).dot(dv) >= 0. else -1.
				tangents.append_array(PackedFloat32Array([tangent.x, tangent.y, tangent.z, sign]))
		arrays[Mesh.ARRAY_VERTEX] = points
		if normals.size() == points.size(): arrays[Mesh.ARRAY_NORMAL] = normals
		if has_tangents: arrays[Mesh.ARRAY_TANGENT] = tangents
		var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, flags)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	for meta in source.get_meta_list(): result.set_meta(meta, source.get_meta(meta))
	result.set_meta("rounded_cuff", error)
	return result

## Least squares fit of a tapered elliptical tube to the native UV rings.
static func _coefficients(vertices: PackedVector3Array, uv: PackedVector2Array) -> Array[Vector3]:
	var rows: Array[PackedFloat64Array] = []
	var rhs: Array[Vector3] = []
	for i in 6:
		var row := PackedFloat64Array()
		row.resize(6)
		rows.append(row)
		rhs.append(Vector3.ZERO)
	for i in vertices.size():
		var v := uv[i].y
		var angle := TAU * uv[i].x / TURNS
		var c := cos(angle)
		var s := sin(angle)
		var f := PackedFloat64Array([1., v, c, s, v * c, v * s])
		for a in 6:
			rhs[a] += vertices[i] * f[a]
			for b in 6: rows[a][b] += f[a] * f[b]
	for col in 6:
		var pivot := col
		for row in range(col + 1, 6):
			if absf(rows[row][col]) > absf(rows[pivot][col]): pivot = row
		if absf(rows[pivot][col]) < .0000001: return []
		if pivot != col:
			var swap_row := rows[col]
			rows[col] = rows[pivot]
			rows[pivot] = swap_row
			var swap_rhs := rhs[col]
			rhs[col] = rhs[pivot]
			rhs[pivot] = swap_rhs
		var scale := rows[col][col]
		for j in range(col, 6): rows[col][j] /= scale
		rhs[col] /= scale
		for row in 6:
			if row == col: continue
			var factor := rows[row][col]
			for j in range(col, 6): rows[row][j] -= factor * rows[col][j]
			rhs[row] -= rhs[col] * factor
	return rhs

static func _position(c: Array[Vector3], v: float, a: float) -> Vector3:
	return c[0] + c[1] * v + (c[2] + c[4] * v) * cos(a) + (c[3] + c[5] * v) * sin(a)

static func _dv(c: Array[Vector3], a: float) -> Vector3:
	return c[1] + c[4] * cos(a) + c[5] * sin(a)

static func _da(c: Array[Vector3], v: float, a: float) -> Vector3:
	return -(c[2] + c[4] * v) * sin(a) + (c[3] + c[5] * v) * cos(a)
