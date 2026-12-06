extends RefCounted
class_name WaterSurfaceMeshBuilder

## Opt-in vertex-wave tessellation is render-only. Physics continues to use
## the authored source triangles held by WaterBody3D and RiverRuntimeSurface3D.
const TARGET_EDGE_LENGTH: float = 0.85
const MAX_REFINEMENT_ITERATIONS: int = 64
const MAX_SUBDIVIDED_TRIANGLES: int = 15000
const WAVE_EDGE_TAPER_DISTANCE: float = 0.75
const EDGE_KEY_PRECISION: float = 10000.0


static func build(triangles: Array[Dictionary], local_basis: Basis, wave_weight: Callable) -> ArrayMesh:
	if triangles.is_empty():
		return null
	var render_triangles := _refine_long_edges(triangles, local_basis)

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for triangle in render_triangles:
		var a: Vector3 = triangle["a"]
		var b: Vector3 = triangle["b"]
		var c: Vector3 = triangle["c"]
		var normal: Vector3 = triangle["normal"]
		for position in [a, b, c]:
			vertices.append(position)
			normals.append(normal)
			uvs.append(Vector2(position.x, position.z))
			var vertex_weight := clampf(float(wave_weight.call(position)), 0.0, 1.0)
			colors.append(Color(vertex_weight, 1.0, 1.0, 1.0))
		var first_vertex := vertices.size() - 3
		indices.append(first_vertex)
		indices.append(first_vertex + 1)
		indices.append(first_vertex + 2)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _refine_long_edges(source_triangles: Array[Dictionary], local_basis: Basis) -> Array[Dictionary]:
	var triangles := source_triangles.duplicate()
	for _iteration in MAX_REFINEMENT_ITERATIONS:
		var split_edges: Dictionary = {}
		for triangle in triangles:
			var a: Vector3 = triangle["a"]
			var b: Vector3 = triangle["b"]
			var c: Vector3 = triangle["c"]
			var edge_lengths := PackedFloat32Array([
				(local_basis * (b - a)).length(),
				(local_basis * (c - b)).length(),
				(local_basis * (a - c)).length(),
			])
			var longest_edge := 0
			if edge_lengths[1] > edge_lengths[longest_edge]:
				longest_edge = 1
			if edge_lengths[2] > edge_lengths[longest_edge]:
				longest_edge = 2
			if edge_lengths[longest_edge] <= TARGET_EDGE_LENGTH:
				continue
			match longest_edge:
				0:
					split_edges[_edge_key(a, b)] = true
				1:
					split_edges[_edge_key(b, c)] = true
				_:
					split_edges[_edge_key(c, a)] = true
		if split_edges.is_empty():
			break

		var next_triangles: Array[Dictionary] = []
		for triangle in triangles:
			var a: Vector3 = triangle["a"]
			var b: Vector3 = triangle["b"]
			var c: Vector3 = triangle["c"]
			var normal: Vector3 = triangle["normal"]
			var split_mask := 0
			if split_edges.has(_edge_key(a, b)):
				split_mask |= 1
			if split_edges.has(_edge_key(b, c)):
				split_mask |= 2
			if split_edges.has(_edge_key(c, a)):
				split_mask |= 4
			_append_split_triangles(next_triangles, split_mask, a, b, c, normal)
			if next_triangles.size() > MAX_SUBDIVIDED_TRIANGLES:
				# Keep the last fully conforming mesh when further refinement would
				# exceed the global render budget.
				return triangles
		triangles = next_triangles
	return triangles


static func _append_split_triangles(output: Array[Dictionary], split_mask: int,
		a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	if split_mask == 0:
		_append_triangle(output, a, b, c, normal)
		return
	var ab := (a + b) * 0.5
	var bc := (b + c) * 0.5
	var ca := (c + a) * 0.5
	match split_mask:
		1:
			_append_triangle(output, a, ab, c, normal)
			_append_triangle(output, ab, b, c, normal)
		2:
			_append_triangle(output, a, b, bc, normal)
			_append_triangle(output, a, bc, c, normal)
		4:
			_append_triangle(output, a, b, ca, normal)
			_append_triangle(output, ca, b, c, normal)
		3:
			_append_triangle(output, a, ab, c, normal)
			_append_triangle(output, ab, b, bc, normal)
			_append_triangle(output, ab, bc, c, normal)
		6:
			_append_triangle(output, a, b, bc, normal)
			_append_triangle(output, a, bc, ca, normal)
			_append_triangle(output, bc, c, ca, normal)
		5:
			_append_triangle(output, a, ab, ca, normal)
			_append_triangle(output, ab, b, c, normal)
			_append_triangle(output, ab, c, ca, normal)
		7:
			_append_triangle(output, a, ab, ca, normal)
			_append_triangle(output, ab, b, bc, normal)
			_append_triangle(output, ca, bc, c, normal)
			_append_triangle(output, ab, bc, ca, normal)


static func _append_triangle(output: Array[Dictionary], a: Vector3, b: Vector3,
		c: Vector3, normal: Vector3) -> void:
	output.append({"a": a, "b": b, "c": c, "normal": normal})


static func _edge_key(a: Vector3, b: Vector3) -> String:
	var key_a := _point_key(a)
	var key_b := _point_key(b)
	return key_a + "|" + key_b if key_a < key_b else key_b + "|" + key_a


static func _point_key(point: Vector3) -> String:
	return "%d,%d,%d" % [roundi(point.x * EDGE_KEY_PRECISION),
		roundi(point.y * EDGE_KEY_PRECISION), roundi(point.z * EDGE_KEY_PRECISION)]
