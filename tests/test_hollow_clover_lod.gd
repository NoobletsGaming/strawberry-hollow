extends "res://tests/sandboxed_test.gd"
## Test the actual SurfaceTool topology as well as the closed-ring sampler.
## The guarded visual pass must still check distance transitions and shadows.

const LOD := preload("res://levels/act_i/layout/first_clover/clover_lod.gd")
const WOOD := preload("res://levels/act_i/layout/first_clover/woodland.gd")
var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)


func _valid(indices: PackedInt32Array, start: int, stop: int) -> bool:
	if indices.size() % 3 != 0:
		return false
	for index: int in indices:
		if index < start or index >= stop:
			return false
	return true


func _check_remapped_grid() -> void:
	var rows := 3
	var sides := 6
	var original := LOD.grid(0, rows, sides, 1, 1)
	var points := PackedVector3Array()
	points.resize((rows + 1) * sides)
	for row in rows + 1:
		for side in sides:
			var a := float(side) * TAU / float(sides)
			points[row * sides + side] = Vector3(cos(a), row, sin(a))
	var shuffled := points.duplicate()
	var remapped := original.duplicate()
	for i in points.size():
		shuffled[points.size() - 1 - i] = points[i]
	for i in original.size():
		remapped[i] = points.size() - 1 - original[i]
	var part := LOD.block(0, 0, rows, sides, 2, 2, 3, 3)
	_check(LOD._matches(shuffled, remapped, part, points.size()), "reordered vertex IDs are accepted")
	var sparse := LOD._remap(remapped, 0, part.mid)
	var expected := LOD.grid(0, rows, sides, 2, 2)
	var correct := sparse.size() == expected.size()
	for i in sparse.size():
		correct = correct and sparse[i] == points.size() - 1 - expected[i]
	_check(correct, "sparse indices follow the reordered triangle corners")
	var expanded := PackedVector3Array()
	var identity := PackedInt32Array()
	for v in original:
		expanded.append(points[v])
		identity.append(identity.size())
	_check(LOD._matches(expanded, identity, part, points.size()), "split normal seams are accepted")


func _run() -> void:
	# Check both the exact original winding and sparse rings, including a
	# row count that is not divisible by the stride.
	var full_grid := LOD.grid(11, 15, 22, 1, 1)
	var mid_grid := LOD.grid(11, 15, 22, 2, 2)
	var far_grid := LOD.grid(11, 15, 22, 3, 2)
	_check(full_grid.size() == 15 * 22 * 6, "full grid triangle count")
	_check(mid_grid.size() == 8 * 12 * 6 and far_grid.size() == 5 * 12 * 6, "sparse ring counts")
	_check(mid_grid.has(11 + 11) and far_grid.has(11 + 11), "opposite lip remains on the ring")
	_check(_valid(full_grid, 11, 11 + 16 * 22) and _valid(mid_grid, 11, 11 + 16 * 22)
		and _valid(far_grid, 11, 11 + 16 * 22), "all indices stay in the source grid")
	_check(full_grid[0] == 11 and full_grid[1] == 33 and full_grid[2] == 12, "original winding")
	_check(full_grid[21 * 6 + 2] == 11, "closed ring seam")
	_check_remapped_grid()

	for detail: bool in [false, true]:
		var wood := WOOD.new()
		wood._start(1.0, 0.68)
		# Include two clovers and their untouched hub seeds in one stream.
		wood._clover(Vector3.ZERO, Vector3(0, 5, 0), 2.0, 0.7, detail)
		wood._clover(Vector3(5, 0, 0), Vector3(5, 6, 0), 1.8, 1.3, detail)
		wood.st.generate_normals()
		var full: ArrayMesh = wood.st.commit()
		var source := full.surface_get_arrays(0)
		var parts: Array = wood._clover_parts
		var direct := LOD.make(wood.st.commit_to_arrays(), parts, wood.count)
		_check(direct != null, "runtime path builds LODs without a second full upload")
		var attached := LOD.attach(full, parts, wood.count)
		_check(not parts.is_empty(), "clover registered its source blocks")
		_check(attached != full, "valid SurfaceTool topology accepts LODs")
		if attached != full:
			var arrays := attached.surface_get_arrays(0)
			for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR,
					Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
				_check(arrays[channel] != null and arrays[channel].size() == source[channel].size(),
					"full source channel length unchanged %d" % channel)
			_check(arrays[Mesh.ARRAY_VERTEX] == source[Mesh.ARRAY_VERTEX]
				and arrays[Mesh.ARRAY_INDEX] == source[Mesh.ARRAY_INDEX], "full positions and indices unchanged")
			_check(attached.get_aabb().position.is_equal_approx(full.get_aabb().position)
				and attached.get_aabb().size.is_equal_approx(full.get_aabb().size), "bounds unchanged")
		for part: Dictionary in parts:
			var high_size := int(part.end) - int(part.start)
			_check(part.mid.size() < high_size and part.far.size() <= part.mid.size(), "ordered reduction")
			var limit := int(part.rows) * int(part.sides) * 6
			_check(_valid(part.mid, 0, limit) and _valid(part.far, 0, limit),
				"reduced blocks reference only their original triangle corners")
		var invalid: Array = parts.duplicate(true)
		invalid[0].start = -1
		_check(LOD.attach(full, invalid, wood.count) == full, "invalid topology falls back to full mesh")
		_check(LOD.attach(full, parts, 0) == full, "invalid source vertex count falls back")
		wood.free()
	print("Hollow clover LOD checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
