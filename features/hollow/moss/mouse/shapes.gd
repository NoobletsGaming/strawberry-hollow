extends RefCounted
## Profiles are in metres in the rest pose. Each row sets the height,
## horizontal and depth radii, and the offset towards the nose.
const HEAD := [
	Vector4(0.162, 0.001, 0.001, -0.026),
	Vector4(0.148, 0.093, 0.077, -0.026),
	Vector4(0.112, 0.167, 0.133, -0.023),
	Vector4(0.065, 0.198, 0.162, -0.016),
	Vector4(0.025, 0.211, 0.171, -0.011),
	Vector4(-0.004, 0.225, 0.174, -0.005),
	Vector4(-0.044, 0.242, 0.175, 0.003),
	Vector4(-0.076, 0.236, 0.167, 0.006),
	Vector4(-0.115, 0.184, 0.135, 0.011),
	Vector4(-0.141, 0.105, 0.083, 0.009),
	Vector4(-0.152, 0.001, 0.001, 0.003),
]
const BODY := [
	Vector4(0.358, 0.001, 0.001, -0.03),
	Vector4(0.315, 0.169, 0.134, -0.035),
	Vector4(0.247, 0.237, 0.178, -0.041),
	Vector4(0.156, 0.268, 0.206, -0.046),
	Vector4(0.073, 0.233, 0.183, -0.037),
	Vector4(0.020, 0.15, 0.117, -0.025),
	Vector4(0.000, 0.001, 0.001, -0.023),
]
const NOSE := [
	Vector4(0.014, 0.0001, 0.0001, 0.000),
	Vector4(0.009, 0.017, 0.011, 0.001),
	Vector4(0.000, 0.020, 0.014, 0.002),
	Vector4(-0.012, 0.010, 0.008, 0.001),
	Vector4(-0.016, 0.0001, 0.0001, 0.000),
]
const SEED := [
	Vector4(0.038, 0.0001, 0.0001, 0.000),
	Vector4(0.026, 0.010, 0.009, 0.002),
	Vector4(0.004, 0.022, 0.017, 0.000),
	Vector4(-0.018, 0.018, 0.014, 0.001),
	Vector4(-0.028, 0.0001, 0.0001, 0.003),
]
# A cup turns into a rolled rim, then rounds over into the back of the ear.
# The last component sets the reflection of warm light inside the bowl.
const EAR := [
	Vector4(0.0001, 0.0001, 0.005, 1.0),
	Vector4(0.033, 0.034, 0.008, 1.0),
	Vector4(0.051, 0.050, 0.023, 0.86),
	Vector4(0.060, 0.059, 0.034, 0.5),
	Vector4(0.071, 0.070, 0.037, 0.12),
	Vector4(0.081, 0.079, 0.026, 0.0),
	Vector4(0.083, 0.082, 0.011, 0.0),
	Vector4(0.074, 0.073, -0.017, 0.0),
	Vector4(0.048, 0.049, -0.033, 0.0),
	Vector4(0.0001, 0.0001, -0.043, 0.0),
]
var _tool := SurfaceTool.new()
var _face: Array[Vector4]

func _init() -> void:
	_face = _smooth(HEAD, 3)

func _smooth(points: Array, steps: int) -> Array[Vector4]:
	var rows: Array[Vector4] = []
	for i in points.size() - 1:
		var a: Vector4 = points[maxi(i - 1, 0)]
		var b: Vector4 = points[i]
		var c: Vector4 = points[i + 1]
		var d: Vector4 = points[mini(i + 2, points.size() - 1)]
		for j in steps:
			rows.append(b.cubic_interpolate(c, a, d, float(j) / steps))
	rows.append(points.back())
	return rows

func _begin() -> void:
	_tool.clear()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

func _stitch(row: int, ribs: int, reverse := false) -> void:
	if row == 0:
		return
	for i in ribs:
		var a := row * ribs + i
		var b := row * ribs + (i + 1) % ribs
		if reverse:
			var swap := a
			a = b
			b = swap
		for k: int in [a - ribs, b - ribs, b, a - ribs, b, a]:
			_tool.add_index(k)

func _end() -> ArrayMesh:
	_tool.generate_normals()
	return _tool.commit()

func _snout(x: float, y: float) -> float:
	var bridge := Vector2(x / 0.081, (y + 0.047) / 0.052)
	var cheek := Vector2((absf(x) - 0.101) / 0.071, (y + 0.061) / 0.044)
	return 0.034 * exp(-bridge.length_squared()) + 0.017 * exp(-cheek.length_squared())

func cheek(x: float, y: float) -> Vector3:
	# Sample the same surface as the head. The lids, muzzle seam and
	# whisker roots rest on the cheek even at three-quarter angles.
	for i in range(1, _face.size()):
		var upper := _face[i - 1]
		var lower := _face[i]
		if y <= upper.x and y >= lower.x:
			var line := upper.lerp(lower, inverse_lerp(upper.x, lower.x, y))
			var c := sqrt(maxf(0.0, 1.0 - x * x / (line.y * line.y)))
			return Vector3(x, y, line.w + line.z * c + _snout(x, y))
	return Vector3(x, y, 0.0)

func head() -> ArrayMesh:
	return _shape(_face, 56, true)

func body() -> ArrayMesh:
	return _shape(_smooth(BODY, 3), 36)

func nose() -> ArrayMesh:
	return _shape(_smooth(NOSE, 2), 20)

func seed() -> ArrayMesh:
	return _shape(_smooth(SEED, 2), 16)

func _shape(rows: Array[Vector4], ribs: int, is_face := false) -> ArrayMesh:
	_begin()
	for i in rows.size():
		var line := rows[i]
		for j in ribs:
			var u := float(j) / ribs
			var p := Vector3(sin(TAU * u) * line.y, line.x, cos(TAU * u) * line.z + line.w)
			if is_face and p.z > 0.0:
				p.z += _snout(p.x, p.y) * smoothstep(0.0, 0.052, p.z)
			_tool.set_uv(Vector2(u, float(i) / (rows.size() - 1)))
			_tool.add_vertex(p)
		_stitch(i, ribs)
	return _end()

func ear() -> ArrayMesh:
	_begin()
	const N := 32
	for i in EAR.size():
		var rim: Vector4 = EAR[i]
		for j in N:
			var u := float(j) / N
			var x := sin(u * TAU)
			var y := cos(u * TAU)
			_tool.set_color(Color(rim.w, 0.0, 0.0))
			_tool.set_uv(Vector2(u, float(i) / (EAR.size() - 1)))
			_tool.add_vertex(Vector3(x * rim.x * (1.0 + 0.11 * y), y * rim.y, rim.z))
		_stitch(i, N, true)
	return _end()

func curl(points: Array, ribs := 8, steps := 3) -> ArrayMesh:
	# Parallel transport prevents a twist as the tail rounds the hip.
	_begin()
	var path := _smooth(points, steps)
	var crosswise := Vector3.UP
	for i in path.size():
		var p := path[i]
		var d := path[mini(path.size() - 1, i + 1)] - path[maxi(0, i - 1)]
		var tangent := Vector3(d.x, d.y, d.z).normalized()
		if absf(tangent.dot(crosswise)) > 0.999:
			crosswise = Vector3.RIGHT if absf(tangent.x) < 0.9 else Vector3.BACK
		var second := tangent.cross(crosswise).normalized()
		crosswise = second.cross(tangent)
		for j in ribs:
			var u := float(j) / ribs
			var radial := cos(TAU * u) * crosswise + sin(TAU * u) * second
			_tool.set_uv(Vector2(u, float(i) / (path.size() - 1)))
			_tool.add_vertex(Vector3(p.x, p.y, p.z) + radial * p.w)
		_stitch(i, ribs, true)
	return _end()
