extends RefCounted
## A replacement clump using the same root-to-tip UVs as the default grass.


static func make_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for leaf in 4:
		var angle := TAU * float(leaf) / 4.0 + 0.32
		var outward := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-outward.z, 0, outward.x)
		var height := 0.25 + 0.045 * float(leaf % 3)
		var middle := outward * 0.12 + Vector3.UP * height * 0.66
		var upper := outward * 0.21 + Vector3.UP * height * 0.92
		var start := vertices.size()
		vertices.append_array(PackedVector3Array([
			Vector3.ZERO, middle - side * 0.075, middle + Vector3.UP * 0.018,
			middle + side * 0.075, upper - side * 0.044,
			upper + side * 0.044, outward * 0.27 + Vector3.UP * height,
		]))
		for _vertex in 7:
			normals.append(Vector3.UP)
		uvs.append_array(PackedVector2Array([
			Vector2(0.5, 0), Vector2(0, 0.55), Vector2(0.5, 0.6),
			Vector2(1, 0.55), Vector2(0, 0.85), Vector2(1, 0.85), Vector2(0.5, 1),
		]))
		indices.append_array(PackedInt32Array([
			start, start + 1, start + 2, start, start + 2, start + 3,
			start + 1, start + 4, start + 2, start + 2, start + 4, start + 5,
			start + 2, start + 5, start + 3, start + 4, start + 6, start + 5,
		]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
