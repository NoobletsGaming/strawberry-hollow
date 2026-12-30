extends RefCounted
## A small clover rosette for the edge of a bed. Each leaflet has a folded
## midrib, a shallow notch and a rounded underside.

var _points := PackedVector3Array()
var _uv := PackedVector2Array()
var _info := PackedVector2Array()
var _indices := PackedInt32Array()


func build() -> ArrayMesh:
	for leaf in 3:
		var angle := TAU * leaf / 3.0 + 0.19
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3.UP.cross(outward)
		var tip := outward * 0.042 + Vector3.UP * (0.158 + 0.017 * sin(angle))
		_stem(tip)
		for row in 9:
			var t := row / 8.0
			var arch := maxf(0.0, sin(PI * t))
			var width := 0.077 * (0.012 + pow(arch, 0.66) * 0.52)
			for col in 8:
				var a := TAU * col / 8.0
				var s := sin(a)
				var notch := 0.12 * pow(t, 5.0) * (1.0 - smoothstep(0.0, 0.57, absf(s)))
				var rise := 0.077 * (0.19 * arch - 0.08 * s * s * arch + 0.036 * cos(a))
				var p := tip + outward * 0.077 * (t - notch) + side * width * s + Vector3.UP * rise
				_point(p, s, t, 1.0, 0.46 + 0.54 * t)
			_row(row, 8)
	var normals := PackedVector3Array()
	normals.resize(_points.size())
	for i in range(0, _indices.size(), 3):
		var a := _indices[i]
		var b := _indices[i + 1]
		var c := _indices[i + 2]
		var n := (_points[c] - _points[a]).cross(_points[b] - _points[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 0.000000001 else Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _info
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _stem(tip: Vector3) -> void:
	for row in 7:
		var t := row / 6.0
		var p := tip * t + Vector3(0.015 * sin(PI * t), 0.0, 0.0)
		for col in 6:
			var a := TAU * col / 6.0
			_point(p + Vector3(cos(a), 0.0, sin(a)) * 0.0045, col / 6.0, t, 0.0, 0.46 * t)
		_row(row, 6)


func _point(p: Vector3, u: float, t: float, part: float, flex: float) -> void:
	_points.append(p)
	_uv.append(Vector2(u, t))
	_info.append(Vector2(part, flex))


func _row(row: int, sides: int) -> void:
	if row == 0:
		return
	var start := _points.size() - sides * 2
	for j in sides:
		var a := start + j
		var b := start + (j + 1) % sides
		_indices.append_array(PackedInt32Array([a, b, a + sides, a + sides, b, b + sides]))
