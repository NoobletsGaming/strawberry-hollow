extends RefCounted
## Index-only levels for the closed clover skins. Every level uses the original
## vertices, normals, pigment, UVs and wind weights. The full mesh stays the
## default and a failed topology check leaves it untouched.

# ArrayMesh interprets these as local-space errors. Its screen-space selection
# accounts for the twenty-fold bank transform and the viewport's LOD threshold.
const MID_ERROR := 0.0015
const FAR_ERROR := 0.006
static var _streams: Dictionary = {}


static func _samples(last: int, step: int, closed: bool) -> PackedInt32Array:
	var result := PackedInt32Array()
	for i in range(0, last if closed else last + 1, step):
		result.append(i)
	if not closed and result[-1] != last:
		result.append(last)
	# Keep both opposite lips on even rings. The 22-sided leaves otherwise
	# lose their second outer edge when sampling every other vertex.
	if closed and last % 2 == 0 and not result.has(last >> 1):
		result.append(last >> 1)
		result.sort()
	return result


static func grid(base: int, rows: int, sides: int, row_step: int, side_step: int) -> PackedInt32Array:
	# Rows include both endpoints; each ring is closed. Sample existing vertices
	# so the silhouette, curvature and shader coordinates agree at every level.
	var rr := _samples(rows, row_step, false)
	var ss := _samples(sides, side_step, true)
	var result := PackedInt32Array()
	for i in range(rr.size() - 1):
		for j in ss.size():
			var a := base + rr[i] * sides + ss[j]
			var b := base + rr[i] * sides + ss[(j + 1) % ss.size()]
			var c := base + rr[i + 1] * sides + ss[j]
			var d := base + rr[i + 1] * sides + ss[(j + 1) % ss.size()]
			result.append_array(PackedInt32Array([a, c, b, b, c, d]))
	return result


static func _stream(rows: int, sides: int, row_step: int, side_step: int) -> PackedInt32Array:
	# Map each sparse grid vertex to a corner in the original triangle stream.
	# generate_normals() may reorder or merge the vertices, so their original
	# numeric IDs cannot be used after the SurfaceTool commit.
	var key := Vector4i(rows, sides, row_step, side_step)
	if _streams.has(key):
		return _streams[key]
	var grid_indices := grid(0, rows, sides, row_step, side_step)
	var offsets := PackedInt32Array()
	offsets.resize(grid_indices.size())
	for i in grid_indices.size():
		var vertex := grid_indices[i]
		var row := floori(float(vertex) / float(sides))
		var side := vertex % sides
		# In each quad the first corner is a, and the second is c in
		# [a,c,b,b,c,d]. The final row only appears as c or d.
		offsets[i] = (mini(row, rows - 1) * sides + side) * 6 + (1 if row == rows else 0)
	_streams[key] = offsets
	return offsets


static func block(start: int, base: int, rows: int, sides: int,
		mid_row: int, mid_side: int, far_row: int, far_side: int) -> Dictionary:
	return {
		"start": start, "end": start + rows * sides * 6,
		"base": base, "rows": rows, "sides": sides,
		"mid": _stream(rows, sides, mid_row, mid_side),
		"far": _stream(rows, sides, far_row, far_side) if far_row > 0 else PackedInt32Array(),
	}


static func _same(vertices: PackedVector3Array, indices: PackedInt32Array, a: int, b: int) -> bool:
	if a < 0 or b < 0 or a >= indices.size() or b >= indices.size():
		return false
	var ia := indices[a]
	var ib := indices[b]
	if ia < 0 or ib < 0 or ia >= vertices.size() or ib >= vertices.size():
		return false
	return ia == ib or vertices[ia].is_equal_approx(vertices[ib])


static func _matches(vertices: PackedVector3Array, indices: PackedInt32Array, part: Dictionary,
		vertex_count: int) -> bool:
	var start: int = part.start
	var end: int = part.end
	var base: int = part.base
	var sides: int = part.sides
	var rows: int = part.rows
	if rows < 1 or sides < 3 or base < 0 or base + (rows + 1) * sides > vertex_count \
			or start < 0 or end > indices.size() or end - start != rows * sides * 6:
		return false
	# Verify the quad pattern, closed seam and row connection at several
	# locations. Equal positions also allow vertices split by a normal seam.
	for row: int in [0, (rows - 1) >> 1, rows - 1]:
		for side: int in [0, sides >> 1, sides - 1]:
			var at := start + (row * sides + side) * 6
			var next := start + (row * sides + (side + 1) % sides) * 6
			if not _same(vertices, indices, at + 1, at + 4) \
					or not _same(vertices, indices, at + 2, at + 3) \
					or not _same(vertices, indices, at + 2, next) \
					or not _same(vertices, indices, at + 5, next + 1):
				return false
			if row < rows - 1:
				var below := at + sides * 6
				if not _same(vertices, indices, at + 1, below) \
						or not _same(vertices, indices, at + 5, below + 2):
					return false
	return true


static func _remap(indices: PackedInt32Array, start: int, offsets: PackedInt32Array) -> PackedInt32Array:
	var result := PackedInt32Array()
	result.resize(offsets.size())
	for i in offsets.size():
		result[i] = indices[start + offsets[i]]
	return result


static func make(arrays: Array, parts: Array, vertex_count: int) -> ArrayMesh:
	if parts.is_empty() or arrays.size() != Mesh.ARRAY_MAX:
		return null
	if arrays[Mesh.ARRAY_VERTEX] == null or vertex_count <= 0:
		return null
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.is_empty():
		return null
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] == null:
		# An unindexed SurfaceTool output already follows triangle-corner order.
		indices.resize(vertices.size())
		for i in indices.size():
			indices[i] = i
		arrays = arrays.duplicate()
		arrays[Mesh.ARRAY_INDEX] = indices
	else:
		indices = arrays[Mesh.ARRAY_INDEX]
	var cursor := 0
	var mid := PackedInt32Array()
	var far := PackedInt32Array()
	for part: Dictionary in parts:
		if int(part.start) < cursor or not _matches(vertices, indices, part, vertex_count):
			return null
		mid.append_array(indices.slice(cursor, int(part.start)))
		far.append_array(indices.slice(cursor, int(part.start)))
		mid.append_array(_remap(indices, int(part.start), part.mid))
		far.append_array(_remap(indices, int(part.start), part.far))
		cursor = int(part.end)
	mid.append_array(indices.slice(cursor))
	far.append_array(indices.slice(cursor))
	if mid.size() >= indices.size() or far.size() >= mid.size() or far.is_empty():
		return null
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {MID_ERROR: mid, FAR_ERROR: far})
	if result.get_surface_count() != 1:
		return null
	return result


static func attach(full: ArrayMesh, parts: Array, vertex_count: int) -> ArrayMesh:
	# Useful when starting from an already committed mesh. Runtime generation
	# uses make() directly to avoid uploading the full mesh twice.
	if parts.is_empty() or full.get_surface_count() != 1:
		return full
	var result := make(full.surface_get_arrays(0), parts, vertex_count)
	if not result:
		return full
	result.surface_set_material(0, full.surface_get_material(0))
	return result
