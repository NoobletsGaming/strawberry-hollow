extends RefCounted
## One builder per bed and detail level. Tier holds the common sampling grid.
## Per-stem bend, colour, leaf curl and world positions stay in the bed mesh.
## Sample order and equations mirror sunlit_hollow/art_direction/Botany/Clover.gd.

class Tier:
	const STEPS := [18, 7, 3]
	const SIDES := [12, 6, 3]
	const ROWS := [28, 15, 9]
	const COLS := [40, 18, 10]
	var steps: int
	var sides: int
	var ring_cos := PackedFloat64Array()
	var ring_sin := PackedFloat64Array()
	var leaf := PackedFloat64Array()
	var uv := PackedVector2Array()
	var green := Color("#7fad29").srgb_to_linear()
	var _one := PackedInt32Array()
	var _indices := PackedInt32Array()
	var _plants := 0

	func _init(level: int) -> void:
		steps = STEPS[level]
		sides = SIDES[level]
		for j in sides:
			var angle := j * TAU / sides
			ring_cos.append(cos(angle))
			ring_sin.append(sin(angle))
		for i in steps + 1:
			for j in sides:
				uv.append(Vector2(2.0, float(i) / steps))
			if i > 0:
				_stitch(uv.size() - 2 * sides, sides)
		var rows: int = ROWS[level]
		var cols: int = COLS[level]
		var first := uv.size()
		for k in rows + 1:
			var t := 0.0001 + 0.9998 * float(k) / rows
			var radius := pow(sin(PI * t), 0.51) * (0.43 + 1.06 * t)
			for j in cols:
				var phi := j * TAU / cols
				var x := cos(phi) * radius
				var y := sin(phi) * radius
				var s := t - 0.155 * t * t * exp(-8.8 * x * x)
				var lift := 0.074 * sin(s * PI) + (0.326 - 0.193 * s) * (sqrt(x * x + 0.0036) - 0.06)
				lift -= 0.102 * x * x
				lift += 0.036 * y
				# Keep double precision through the fold calculation. Store
				# only the eight terms independent of this leaflet's curl.
				leaf.append(s)
				leaf.append(x)
				leaf.append(t)
				leaf.append(lift)
				leaf.append(0.148 * pow(s, 3.0) + 0.024 * x * t)
				leaf.append(0.025 * pow(absf(x), 3.0) * s)
				leaf.append(0.15 * (1.0 - t) + 0.085 * maxf(0.0, -y))
				leaf.append(21.0 * s)
				uv.append(Vector2(12.0 + x, s))
			if k > 0:
				_stitch(uv.size() - 2 * cols, cols)
		var heart_uv := uv.slice(first)
		for copy in 2:
			first = uv.size()
			uv.append_array(heart_uv)
			for k in rows:
				_stitch(first + k * cols, cols)

	func _stitch(first: int, columns: int) -> void:
		for j in columns:
			var a := first + j
			var b := first + (j + 1) % columns
			_one.append(a)
			_one.append(a + columns)
			_one.append(b)
			_one.append(b)
			_one.append(a + columns)
			_one.append(b + columns)

	func cover(plants: int) -> void:
		# Extend only on a new largest bed. Each builder calls this once
		# per plant, so the scheduling checkpoint also covers cache growth.
		while _plants < plants:
			var base := uv.size() * _plants
			for index in _one:
				_indices.append(base + index)
			_plants += 1

	func indices(plants: int) -> PackedInt32Array:
		if plants == _plants:
			return _indices
		return _indices.slice(0, _one.size() * plants)

var _tier: Tier
var _vertices := PackedVector3Array()
var _colours := PackedColorArray()
var _uv := PackedVector2Array()
var _heights := PackedVector2Array()
var _one_height := PackedVector2Array()
var _plants := 0
var _cursor := 0

func _init(tier: Tier, count: int) -> void:
	_tier = tier
	_vertices.resize(count * tier.uv.size())
	_colours.resize(_vertices.size())
	_one_height.resize(tier.uv.size())

func add(record: Array) -> void:
	var root: Vector3 = record[0]
	var tip: Vector3 = record[1]
	var leaves: Array = record[4]
	assert(leaves.size() == 3)
	_plants += 1
	_tier.cover(_plants)
	_uv.append_array(_tier.uv)
	_one_height.fill(Vector2(root.y, tip.y))
	_heights.append_array(_one_height)
	_stalk(root, tip, record[2], record[3])
	for blade: Array in leaves:
		_heart(tip, blade[0], blade[1], blade[2])

func _stalk(root: Vector3, tip: Vector3, radius: float, seed_angle: float) -> void:
	var bend := Vector3(0.82, 0, 0.48).rotated(Vector3.UP, 0.82 * sin(seed_angle))
	bend *= 0.036 + 0.012 * cos(seed_angle)
	for i in _tier.steps + 1:
		var t := float(i) / _tier.steps
		var centre := root.lerp(tip, t) + bend * sin(t * PI)
		var n := (tip - root + bend * PI * cos(t * PI)).normalized()
		var side := n.cross(Vector3.FORWARD).normalized()
		var across := n.cross(side)
		for j in _tier.sides:
			var axis := side * _tier.ring_cos[j] + across * _tier.ring_sin[j]
			_vertices[_cursor] = centre + axis * radius * (1.0 - 0.29 * t)
			_colours[_cursor] = _tier.green
			_cursor += 1

func _heart(tip: Vector3, d: Vector3, colour: Color, curl: float) -> void:
	var span := d.length()
	var w := Vector3.UP.cross(d).normalized() * span * 0.698
	var normal := d.cross(w).normalized()
	var grid := _tier.leaf
	for i in range(0, grid.size(), 8):
		var s := grid[i]
		var x := grid[i + 1]
		var h := grid[i + 3] - curl * grid[i + 4]
		h += 0.043 * sin(x * 2.5 + curl) * grid[i + 2] - grid[i + 5]
		h += 0.012 * cos(grid[i + 7] + 2.0 * curl + x) * x * x
		_vertices[_cursor] = tip + d * s + w * x + normal * (span * h)
		_colours[_cursor] = colour.darkened(grid[i + 6]).srgb_to_linear()
		_cursor += 1

func finish() -> ArrayMesh:
	assert(_cursor == _vertices.size() and _plants > 0)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_COLOR] = _colours
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _heights
	arrays[Mesh.ARRAY_INDEX] = _tier.indices(_plants)
	# Keep the original indexed smooth normal generation and upload.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.create_from_arrays(arrays)
	surface.generate_normals()
	return surface.commit()
