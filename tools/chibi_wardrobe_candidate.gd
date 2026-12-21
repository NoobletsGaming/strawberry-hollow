extends RefCounted
## Preview the existing scarf wrap and tails over the equipped hoodie.
## Vertex positions stay in the imported bind space and retain all skin data.

const CELL := 0.025


static func apply(actor: Node3D) -> void:
	var meshes := actor.find_children("*", "MeshInstance3D", true, false)
	var hood_grid := {}
	for node in meshes:
		var part := node as MeshInstance3D
		var label := str(part.name)
		if not part.is_visible_in_tree() or not (label.begins_with("Body_V5 upper hoodie shell")
				or label.begins_with("Group Hoodie | quiet mint")):
			continue
		_add_hood_triangles(hood_grid, part)
	hood_grid["samples"] = {}
	for node in meshes:
		var part := node as MeshInstance3D
		var label := str(part.name).to_lower()
		if not part.is_visible_in_tree():
			continue
		if label == "scarf collar" or label == "scarf | outfit":
			_refine(part, hood_grid, "scarf")
		elif label.begins_with("body_v5 upper hoodie shell") or label.begins_with("group hoodie | quiet mint2"):
			_refine(part, hood_grid, "hood")


static func _add_hood_triangles(grid: Dictionary, part: MeshInstance3D) -> void:
	if part.mesh == null:
		return
	for surface in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(surface)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for j in range(0, idx.size(), 3):
			var a := v[idx[j]]
			var b := v[idx[j + 1]]
			var c := v[idx[j + 2]]
			if minf(a.z, minf(b.z, c.z)) > -0.025:
				continue
			var x0 := floori(minf(a.x, minf(b.x, c.x)) / CELL)
			var x1 := floori(maxf(a.x, maxf(b.x, c.x)) / CELL)
			var y0 := floori(minf(a.y, minf(b.y, c.y)) / CELL)
			var y1 := floori(maxf(a.y, maxf(b.y, c.y)) / CELL)
			for x in range(x0, x1 + 1):
				for y in range(y0, y1 + 1):
					var key := Vector2i(x, y)
					if not grid.has(key):
						grid[key] = []
					grid[key].append([a, b, c])


static func _rear_surface(grid: Dictionary, p: Vector3) -> float:
	var key := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	var z := INF
	if not grid.has(key):
		return z
	var point := Vector2(p.x, p.y)
	for tri in grid[key]:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var u := Vector2(b.x - a.x, b.y - a.y)
		var v := Vector2(c.x - a.x, c.y - a.y)
		var w := point - Vector2(a.x, a.y)
		var denom := u.cross(v)
		if absf(denom) < 0.00000001:
			continue
		var s := w.cross(v) / denom
		var t := u.cross(w) / denom
		if s >= 0.0 and t >= 0.0 and s + t <= 1.0:
			z = minf(z, a.z + s * (b.z - a.z) + t * (c.z - a.z))
	return z


static func _surface_sample(grid: Dictionary, key: Vector2i) -> Vector2:
	var cache: Dictionary = grid["samples"]
	if cache.has(key):
		return cache[key]
	var total := 0.0
	var count := 0.0
	for x in range(-1, 2):
		for y in range(-1, 2):
			var z := _rear_surface(grid, Vector3((key.x + x) * 0.006, (key.y + y) * 0.006, 0))
			if is_finite(z):
				total += z
				count += 1.0
	var sample := Vector2(total / 9.0, count / 9.0)
	cache[key] = sample
	return sample


static func _soft_rear_surface(grid: Dictionary, p: Vector3) -> Vector2:
	# Interpolate cached neighbourhood samples across the hood edge.
	var uv := Vector2(p.x, p.y) / 0.006
	var key := Vector2i(floori(uv.x), floori(uv.y))
	var f := uv - Vector2(key)
	var a := _surface_sample(grid, key).lerp(_surface_sample(grid, key + Vector2i.RIGHT), f.x)
	var b := _surface_sample(grid, key + Vector2i.DOWN).lerp(
		_surface_sample(grid, key + Vector2i.ONE), f.x)
	var sample := a.lerp(b, f.y)
	if sample.y <= 0.0001:
		return Vector2(INF, 0.0)
	return Vector2(sample.x / sample.y, sample.y)


static func _folds(p: Vector3) -> Vector3:
	# Broad unequal folds across the front roll. X and Y are bind coordinates.
	var front := smoothstep(0.015, 0.095, p.z)
	var wrap := smoothstep(0.54, 0.58, p.y) * (1.0 - smoothstep(0.70, 0.75, p.y))
	var a := exp(-pow((p.x + 0.052 + 0.42 * (p.y - 0.60)) / 0.038, 2.0))
	var b := exp(-pow((p.x - 0.078 - 0.30 * (p.y - 0.62)) / 0.049, 2.0))
	var valley := exp(-pow((p.x - 0.012 + 0.36 * (p.y - 0.61)) / 0.022, 2.0))
	return Vector3((a + 0.82 * b) * front * wrap, valley * front * wrap, wrap)


## Split the scarf's triangles twice, interpolating UVs and skin weights.
## Shared edge midpoints keep the cloth and its embroidered surfaces together.
static func _subdivide(arrays: Array) -> Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		return arrays
	var out := arrays.duplicate()
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT, Mesh.ARRAY_COLOR,
			Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		if out[slot] != null:
			out[slot] = Array(out[slot])
	var edges := {}
	var next := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var ab := _midpoint(out, edges, a, b, vertices.size())
		var bc := _midpoint(out, edges, b, c, vertices.size())
		var ca := _midpoint(out, edges, c, a, vertices.size())
		next.append_array(PackedInt32Array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]))
	out[Mesh.ARRAY_INDEX] = next
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		if out[slot] != null:
			out[slot] = PackedVector3Array(out[slot])
	for slot in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if out[slot] != null:
			out[slot] = PackedVector2Array(out[slot])
	if out[Mesh.ARRAY_COLOR] != null:
		out[Mesh.ARRAY_COLOR] = PackedColorArray(out[Mesh.ARRAY_COLOR])
	if out[Mesh.ARRAY_BONES] != null:
		out[Mesh.ARRAY_BONES] = PackedInt32Array(out[Mesh.ARRAY_BONES])
	for slot in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_WEIGHTS]:
		if out[slot] != null:
			out[slot] = PackedFloat32Array(out[slot])
	return out


static func _midpoint(arrays: Array, edges: Dictionary, a: int, b: int, _original_count: int) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if edges.has(key):
		return edges[key]
	var vertices: Array = arrays[Mesh.ARRAY_VERTEX]
	var index := vertices.size()
	vertices.append((vertices[a] + vertices[b]) * 0.5)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	for slot in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if arrays[slot] == null:
			continue
		var data = arrays[slot]
		var value = (data[a] + data[b]) * 0.5
		if slot == Mesh.ARRAY_NORMAL:
			value = value.normalized()
		data.append(value)
		arrays[slot] = data
	if arrays[Mesh.ARRAY_TANGENT] != null:
		var tangents: Array = arrays[Mesh.ARRAY_TANGENT]
		var ta := Vector3(tangents[4*a], tangents[4*a+1], tangents[4*a+2])
		var tb := Vector3(tangents[4*b], tangents[4*b+1], tangents[4*b+2])
		var t := (ta + tb).normalized()
		tangents.append_array([t.x, t.y, t.z, tangents[4*a+3]])
		arrays[Mesh.ARRAY_TANGENT] = tangents
	if arrays[Mesh.ARRAY_BONES] != null and arrays[Mesh.ARRAY_WEIGHTS] != null:
		var bones: Array = arrays[Mesh.ARRAY_BONES]
		var weights: Array = arrays[Mesh.ARRAY_WEIGHTS]
		var count := weights.size() / index
		var merged := {}
		for j in count:
			for vertex in [a, b]:
				var bone := int(bones[vertex * count + j])
				merged[bone] = float(merged.get(bone, 0.0)) + weights[vertex * count + j] * 0.5
		var ranked := merged.keys()
		ranked.sort_custom(func(x, y): return merged[x] > merged[y])
		var total := 0.0
		for j in mini(count, ranked.size()):
			total += float(merged[ranked[j]])
		for j in count:
			bones.append(int(ranked[j]) if j < ranked.size() else 0)
			weights.append(float(merged[ranked[j]]) / maxf(total, 0.00001) if j < ranked.size() else 0.0)
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	edges[key] = index
	return index


static func _shape_point(p: Vector3, grid: Dictionary, kind: String) -> Vector3:
	var q := p
	if kind == "hood":
		# Lower and draw in only the collar of the hoodie, leaving its body,
		# pouch and sleeves alone. The scarf covers the compressed rim.
		var rim := smoothstep(0.49, 0.595, p.y) * (1.0 - smoothstep(0.70, 0.75, p.y))
		q.x *= 1.0 - 0.12 * rim
		q.z -= signf(p.z) * 0.019 * rim
		q.y -= 0.028 * rim
		return q
	# The equipped outfit contains the wrap as well as the tail. Expand its
	# existing cross section continuously around the neck.
	var wrap := smoothstep(0.55, 0.625, p.y) * (1.0 - smoothstep(0.71, 0.76, p.y))
	var radial := Vector3(p.x, 0.0, p.z + 0.035)
	var radius := radial.length()
	if radius > 0.001:
		radial /= radius
		var centre_radius := 1.0 / sqrt(pow(radial.x / 0.153, 2.0)
			+ pow(radial.z / 0.180, 2.0))
		q += radial * clampf((radius - centre_radius) * 0.16, -0.005, 0.005) * wrap
		var shoulder := smoothstep(0.075, 0.155, absf(p.x)) * wrap
		q += radial * (0.010 * wrap + 0.004 * shoulder)
		q.y += 0.012 * shoulder
		var cy := 0.656 + 0.020 * smoothstep(0.02, 0.20, -p.z)
		q.y += clampf((p.y - cy) * 0.18, -0.007, 0.007) * wrap
	var front := smoothstep(0.01, 0.10, p.z)
	var front_centre := 0.590 + 0.075 * smoothstep(0.03, 0.17, absf(p.x))
	var roll := exp(-pow((p.y - front_centre) / 0.036, 2.0))
	q.z += front * (0.010 * wrap + 0.014 * roll * smoothstep(0.52, 0.56, p.y))
	var folds := _folds(p)
	q.z += 0.013 * folds.x - 0.007 * folds.y
	q.y += 0.003 * folds.x - 0.002 * folds.y
	# Keep the rear drape outside the hood, blending into the free tail.
	var rear := smoothstep(0.015, 0.075, -q.z)
	var high := smoothstep(0.42, 0.51, q.y) * (1.0 - smoothstep(0.71, 0.76, q.y))
	if rear > 0.0 and high > 0.0:
		var surface := _soft_rear_surface(grid, q)
		var clearance := 0.014
		if is_finite(surface.x):
			clearance = maxf(clearance, clampf(q.z - surface.x + 0.010, 0.0, 0.040)
				* smoothstep(0.0, 0.55, surface.y))
		q.z -= clearance * rear * high
	return q


static func _adjust_normals(vertices: PackedVector3Array, moved: PackedVector3Array,
		normals: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var changes := PackedVector3Array()
	var counts := PackedFloat32Array()
	changes.resize(vertices.size())
	counts.resize(vertices.size())
	for j in range(0, indices.size(), 3):
		var a := indices[j]
		var b := indices[j + 1]
		var c := indices[j + 2]
		var before := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		var after := (moved[b] - moved[a]).cross(moved[c] - moved[a])
		if before.length_squared() < 0.000000000001 or after.length_squared() < 0.000000000001:
			continue
		var delta := after.normalized() - before.normalized()
		if before.dot(normals[a] + normals[b] + normals[c]) < 0.0:
			delta = -delta
		for i in [a, b, c]:
			changes[i] += delta
			counts[i] += 1.0
	var result := normals.duplicate()
	for i in result.size():
		if counts[i] > 0.0:
			result[i] = (normals[i] + changes[i] / counts[i]).normalized()
	return result


static func _refine(part: MeshInstance3D, grid: Dictionary, kind: String) -> void:
	var source := part.mesh as ArrayMesh
	if source == null:
		return
	var result := ArrayMesh.new()
	result.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count():
		result.add_blend_shape(source.get_blend_shape_name(i))
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if kind == "scarf" and source.get_blend_shape_count() == 0 and source.surface_get_primitive_type(surface) == Mesh.PRIMITIVE_TRIANGLES:
			arrays = _subdivide(_subdivide(arrays))
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var moved := vertices.duplicate()
		for i in vertices.size():
			moved[i] = _shape_point(vertices[i], grid, kind)
		var shapes: Array = source.surface_get_blend_shape_arrays(surface)
		if source.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
			for j in shapes.size():
				var shape: Array = shapes[j].duplicate()
				if shape[Mesh.ARRAY_VERTEX] != null:
					var target: PackedVector3Array = shape[Mesh.ARRAY_VERTEX].duplicate()
					for i in target.size():
						target[i] += moved[i] - vertices[i]
					shape[Mesh.ARRAY_VERTEX] = target
				shapes[j] = shape
		if arrays[Mesh.ARRAY_NORMAL] != null and arrays[Mesh.ARRAY_INDEX] != null:
			arrays[Mesh.ARRAY_NORMAL] = _adjust_normals(vertices, moved,
				arrays[Mesh.ARRAY_NORMAL], arrays[Mesh.ARRAY_INDEX])
		if kind == "scarf":
			# Gentle shading across the roll gives the existing cloth volume
			# even in the soft, low-contrast bedroom lighting.
			var tint := PackedColorArray()
			tint.resize(vertices.size())
			for i in vertices.size():
				var p := vertices[i]
				var front_centre := 0.590 + 0.075 * smoothstep(0.03, 0.17, absf(p.x))
				var centre := lerpf(front_centre, 0.676, smoothstep(0.0, 0.15, -p.z))
				var d := absf(p.y - centre) / 0.043
				var wrap := smoothstep(0.54, 0.60, p.y) * (1.0 - smoothstep(0.71, 0.76, p.y))
				var folds := _folds(p)
				var shade := 1.0 - 0.30 * smoothstep(0.38, 1.35, d) * wrap
				shade *= 1.0 + 0.15 * folds.x - 0.34 * folds.y
				# Soft contact under the wrap fades down the free tail.
				shade *= 1.0 - 0.10 * smoothstep(0.49, 0.54, p.y) * (1.0 - smoothstep(0.55, 0.60, p.y))
				tint[i] = Color(shade, shade, shade, 1.0)
			arrays[Mesh.ARRAY_COLOR] = tint
		arrays[Mesh.ARRAY_VERTEX] = moved
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, shapes)
		result.surface_set_material(surface, source.surface_get_material(surface))
	var weights: Array[float] = []
	for i in part.get_blend_shape_count():
		weights.append(part.get_blend_shape_value(i))
	part.mesh = result
	if kind == "scarf" and part.material_override is StandardMaterial3D:
		var material := part.material_override.duplicate() as StandardMaterial3D
		material.vertex_color_use_as_albedo = true
		part.material_override = material
	for i in weights.size():
		part.set_blend_shape_value(i, weights[i])
