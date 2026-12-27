extends RefCounted
## A single set of vertices from first shoot to meadow flower. One surface,
## with a shared index buffer, pigment and markings across all six shapes.
## Heights are relative to the enlarged clearing. The front petal faces +Z.

const SHAPES := [&"FirstLeaves", &"Stretch", &"ClosedBud", &"FirstColour", &"Open"]
const HEIGHT := [0.078, 0.190, 0.453, 0.591, 0.668, 0.713]
const HOOK := [0.039, 0.023, 0.034, 0.013, 0.003, 0.0]
const ANGLE := [1.14, 0.32, 0.19, 0.21, 0.47, 0.83]
const LEAF_LENGTH := [0.056, 0.148, 0.222, 0.255, 0.270, 0.276]
const LEAF_ANGLE := [0.43, 0.82, 1.14, 1.26, 1.34, 1.39]
const BUD := [0.088, 0.104, 0.157, 0.88, 1.0, 1.0]
const SEPALS := [0.025, 0.031, 0.045, 0.167, 0.151, 0.113]
const PARTING := [0.25, 0.62, 0.47, 0.74, 0.38]
const STEM_STEPS := 14
const PINK := Color("ffacb7")
const EDGE := Color("ffe9de")

var _points := PackedVector3Array()
var _indices := PackedInt32Array()
var _uv := PackedVector2Array()
var _info := PackedVector2Array()
var _colours := PackedColorArray()
var _pose := 0
var _tip := Vector3.ZERO
var _face := Vector3.UP
var _low := Vector3.BACK
var _right := Vector3.RIGHT
var _size := 0.0

static func spine(key: int, t: float) -> Vector3:
	var h: float = HEIGHT[key]
	var hook: float = HOOK[key]
	var curve := 0.115 * t - 0.08 * sin(PI * t)
	return Vector3(h * curve + hook * t * t * t,
		lerpf(-0.012, h, t) + hook * sin(PI * t) * t * t,
		0.048 * h * sin(t * 2.24) - hook * t * t)

func build() -> ArrayMesh:
	var plant := ArrayMesh.new()
	plant.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for label: StringName in SHAPES:
		plant.add_blend_shape(label)
	var base := []
	var morphs: Array[Array] = []
	_colours.clear()
	_info.clear()
	_uv.clear()
	_indices.clear()
	for key in 6:
		_pose = key
		_points = PackedVector3Array()
		_tip = spine(key, 1.0)
		var angle: float = ANGLE[key]
		_face = Vector3(-0.119, cos(angle), sin(angle)).normalized()
		_right = Vector3.RIGHT.slide(_face).normalized()
		_low = _right.cross(_face)
		_size = BUD[key]
		_stem()
		_leaf(0)
		_leaf(1)
		for i in 5:
			_sepal(i)
			_petal(i)
		_heart()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_NORMAL] = _normals()
		if key == 0:
			arrays[Mesh.ARRAY_INDEX] = _indices
			arrays[Mesh.ARRAY_COLOR] = _colours
			arrays[Mesh.ARRAY_TEX_UV] = _uv
			arrays[Mesh.ARRAY_TEX_UV2] = _info
			base = arrays
		else:
			assert(_points.size() == _uv.size())
			morphs.append(arrays)
	plant.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base, morphs)
	# Enclose the mature head even while the base pose is still a shoot.
	plant.custom_aabb = AABB(Vector3(-0.93, -0.08, -0.93), Vector3(1.86, 1.14, 1.86))
	return plant

func _point(at: Vector3, u: float, t: float, colour: Color, part: float, flex := 1.0) -> void:
	_points.append(at)
	if _pose == 0:
		_uv.append(Vector2(u, t))
		_info.append(Vector2(part, flex))
		_colours.append(colour.srgb_to_linear())

func _row(row: int, ribs: int, closed := true) -> void:
	if _pose != 0 or row == 0:
		return
	var start := _points.size() - 2 * ribs
	for j in range(ribs if closed else ribs - 1):
		var a := start + j
		var b := start + (j + 1) % ribs
		_indices.append_array(PackedInt32Array([a, b, a + ribs, a + ribs, b, b + ribs]))

func _normals() -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(_points.size())
	for tri in range(0, _indices.size(), 3):
		var a := _indices[tri]
		var b := _indices[tri + 1]
		var c := _indices[tri + 2]
		var n := (_points[c] - _points[a]).cross(_points[b] - _points[a])
		result[a] += n
		result[b] += n
		result[c] += n
	for j in result.size():
		result[j] = result[j].normalized() if result[j].length_squared() > 0.0 else _face
	return result

func _stem() -> void:
	var across := Vector3.RIGHT
	for i in STEM_STEPS + 1:
		var u := float(i) / STEM_STEPS
		var p := spine(_pose, u)
		var axis := (spine(_pose, u + 0.001) - spine(_pose, u - 0.001)).normalized()
		var front := across.cross(axis).normalized()
		across = axis.cross(front)
		var r := 0.011 - (0.006 - 0.002 * _size) * u
		for j in 8:
			var a := TAU * j / 8.0
			var d := cos(a) * across + sin(a) * front
			_point(p + d * r, j / 8.0, u, Color("506825").lerp(Color("abc746"), u), 0, smoothstep(0.0, 0.93, u))
		_row(i, 8)

func _leaf(index: int) -> void:
	# Attach to an exact stem ring. The brush and bow weights match there
	# so a leaf can never come unstitched from its stem.
	var joint := (4.0 if index == 0 else 7.0) / STEM_STEPS
	var flex := smoothstep(0.0, 0.93, joint)
	var base := spine(_pose, joint)
	var length: float = LEAF_LENGTH[_pose] * (1.0 if index == 0 else 0.81)
	var angle: float = LEAF_ANGLE[_pose] - 0.105 * index
	# Keep the upper blade clear of the stem's first hook.
	if _pose == 0 and index == 1:
		angle += 0.57
	var direction := Vector3(-0.92, 0.0, 0.392) if index == 0 else Vector3(0.84, 0, -0.543)
	var side := Vector3.UP.cross(direction)
	# The two folded leaves show their outside faces first. As they open,
	# let each blade untwist around its own midrib without moving the joint.
	var curl := 0.92 if _pose == 0 else (0.28 if _pose == 1 else 0.0)
	var roll := curl * (1.0 if index == 0 else 0.43)
	for row in 10:
		var t := row / 9.0
		var arch := maxf(0.0, sin(PI * t))
		var bend := angle + 0.33 * t * t
		var reach := direction * sin(bend) + Vector3.UP * cos(bend)
		var normal := Vector3.UP * sin(bend) - direction * cos(bend)
		var twist := roll * (1.0 - 0.54 * smoothstep(0.18,0.90,t)) if index == 0 else roll
		var across := side * cos(twist) + normal * sin(twist)
		var crease := normal * cos(twist) - side * sin(twist)
		var width := length * ((0.279 + 0.060 * curl) * pow(arch, 0.70) + 0.009)
		for j in 7:
			var s := (j - 3.0) / 3.0
			var ridge := length * (0.111 - 0.054 * absf(s)) * arch
			var p := base + length * t * reach + across * s * width + crease * ridge
			var colour := Color("476a28").lerp(Color("bbcf4a"), 0.31 + 0.24 * (1.0 - absf(s)) + 0.26 * t)
			_point(p, s, t, colour, 1, flex + 0.09 * t)
		_row(row, 7, false)

func _sepal(index: int) -> void:
	var length: float = SEPALS[_pose]
	var angle := TAU * (index + 0.5) / 5.0
	var outward := _low * cos(angle) + _right * sin(angle)
	var side := _face.cross(outward)
	var opening := 0.0 if _pose < 4 else 0.72 if _pose == 4 else 1.0
	for i in 7:
		var t := i / 6.0
		var arch := maxf(0.0, sin(PI * t))
		var rise := length * lerpf(t, -0.11 * t, opening)
		var spread := lerpf(0.081 + 0.362 * arch, 0.11 + 0.91 * t, opening)
		for j in 5:
			var s := (j - 2.0) * 0.5
			var bulge := length * (spread - 0.101 * s * s * arch)
			var w := length * (0.012 + 0.30 * pow(arch, 0.70))
			var p := _tip + _face * (rise - 0.008) + outward * bulge + side * s * w
			_point(p, s, t, Color("506d26").lerp(Color("b5c942"), t), 2)
		_row(i, 5, false)

func _petal(index: int) -> void:
	# Same five petals throughout. Their folded backs face the light in the
	# bud. Each rolls out at its own angle before the last freckled lip tips.
	var a := index * TAU / 5.0 + 0.034 * sin(3.1 * index)
	var radial := _low * cos(a) + _right * sin(a)
	var side := _face.cross(radial)
	var open: float = 0.0 if _pose < 4 else PARTING[index] if _pose == 4 else 1.0
	var length := _size * (0.199 + 0.009 * sin(2.8 * index + 1.3))
	for i in 11:
		var t := i / 10.0
		var dome := maxf(0.0, sin(PI * t))
		var arch := pow(dome, 0.66)
		# The heart-shaped fold belongs to the broad blade. Ease it away
		# before its depth exceeds the width of the last ring.
		var lip := smoothstep(0.80, 1.0, t)
		var roll := 0.50 * smoothstep(0.55, 1.0, t)
		for j in 12:
			var angle := TAU * j / 12.0
			var s := sin(angle)
			var roundness := cos(angle)
			var heart := 0.056 * pow(t, 4.0) * (1.0 - smoothstep(0.0, 0.53, absf(s)))
			var w := (0.009 + arch * lerpf(0.211, 0.413, open)) * s
			var wrap := 0.05 + 0.234 * dome - 0.067 * arch * s * s + 0.019 * index * dome
			var reach := 0.074 + t * 0.966 - lerpf(heart + 0.02 * s * s * t, 0.007, lip)
			var cup := (0.163 + 0.069 * sin(index * 1.7)) * t * t + 0.151 * s * s * dome
			if index == 0:
				cup -= 0.126 * pow(t, 5.0)
			var depth := (0.009 + 0.026 * arch) * roundness
			var run := lerpf(wrap - depth, reach, open)
			if index == 0 and _pose == 4:
				# Let the freckled lip begin its turn before it tips down.
				# The last stretch used to double back during the blend.
				run += 0.30 * (t - 0.96) * smoothstep(0.30, 0.85, t)
			var folded := 0.736 * t - lerpf(heart, 0.004, lip) - depth * roll
			var lift := lerpf(folded, cup + depth, open)
			var p := _tip + length * (radial * run + side * w + _face * lift)
			var dye := Color("d45472").lerp(PINK, smoothstep(0.0, 0.63, t))
			dye = dye.lerp(EDGE, 0.33 * absf(s) + 0.42 * smoothstep(0.55, 1.0, t))
			_point(p, s, t, dye, 4 if index == 0 else 3)
		_row(i, 12)
	if _pose == 0:
		# Seal the now planar tip from the side rim. Reuse all twelve
		# vertices, UVs and colours in the shared morph index buffer.
		var rim := _points.size() - 12
		for j in range(1, 11):
			_indices.append_array(PackedInt32Array([rim + 3, rim + (3 + j) % 12, rim + (4 + j) % 12]))

func _heart() -> void:
	_button(0.0, 0.0, 0.015, Vector3(0.054, 0.032, 0.054), "d67e14", "ffc43e", 12, 5)
	for i in 10:
		var a := TAU * i / 10.0
		_button(cos(a) * 0.034, sin(a) * 0.034, 0.039 + 0.003 * sin(2.61 * i),
			Vector3(0.009, 0.012, 0.009), "e88a1a", "ffe979", 5, 3)

func _button(x: float, z: float, h: float, size: Vector3, low: String, high: String, ribs: int, rows: int) -> void:
	var p := _tip + _size * (_right * x + _low * z + _face * h)
	for i in rows + 1:
		var t := float(i) / rows
		var r := maxf(0.013, sin(PI * t))
		for j in ribs:
			var a := TAU * j / ribs
			var offset := _right * (size.x * cos(a) * r) + _low * (size.z * sin(a) * r)
			offset -= _face * size.y * cos(PI * t)
			_point(p + _size * offset, float(j) / ribs, t, Color(low).lerp(Color(high), t), 5)
		_row(i, ribs)
