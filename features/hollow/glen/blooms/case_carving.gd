extends RefCounted
## Bent timber and the cloth-lined wells for the seed case. Pieces are
## combined into two meshes so the carved detail stays inexpensive to draw.

const CRAFT := preload("res://features/hollow/glen/blooms/case_craft.gd")
const WOOD_DARK := Color("704b32")
const WOOD_LIGHT := Color("b27c50")
const LINEN := Color("59684a")
const THREAD := Color("a78b57")

static func _outline(hx: float, hz: float, radius: float, centre: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	var signs := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for corner in 4:
		var sign: Vector2 = signs[corner]
		var c := Vector2(sign.x * (hx - radius), sign.y * (hz - radius))
		for i in 7:
			var a := (float(corner) + float(i) / 6.0) * PI * 0.5
			points.append(centre + c + Vector2(cos(a), sin(a)) * radius)
		var next := (corner + 1) % 4
		var next_sign: Vector2 = signs[next]
		var next_c := Vector2(next_sign.x * (hx - radius), next_sign.y * (hz - radius))
		var angle := float(next) * PI * 0.5
		var a: Vector2 = points[points.size() - 1]
		var b := centre + next_c + Vector2(cos(angle), sin(angle)) * radius
		for i in range(1, 8):
			points.append(a.lerp(b, float(i) / 8.0))
	return points

static func _wood(p: Vector2, y: float, accent: float) -> Color:
	var grain := 0.50 + 0.17 * sin(p.x * 17.0 + p.y * 23.0 + y * 11.0)
	grain += 0.10 * sin(p.x * 52.0 - p.y * 19.0 + y * 41.0)
	return WOOD_DARK.lerp(WOOD_LIGHT, clampf(grain + accent, 0.0, 1.0))

static func _profile(c: CRAFT, rows: Array, centre: Vector2) -> void:
	var last := -1
	for row in rows:
		# Each row is height, half-width, half-depth, corner radius, normal Y,
		# and the amount of warm edge colour.
		var outline := _outline(row[1], row[2], row[3], centre)
		var first := -1
		for i in outline.size():
			var p := outline[i]
			var tangent := (outline[(i + 1) % outline.size()] - outline[posmod(i - 1, outline.size())]).normalized()
			var outward := Vector2(tangent.y, -tangent.x)
			if row.size() > 6:
				outward *= float(row[6])
			var n := Vector3(outward.x, row[4], outward.y).normalized()
			var id: int = c.point(Vector3(p.x, row[0], p.y), n, _wood(p, row[0], row[5]), CRAFT.WOOD)
			if i == 0:
				first = id
		if last >= 0:
			c.join(last, first, outline.size())
		last = first

static func _cap(c: CRAFT, hx: float, hz: float, radius: float, centre: Vector2,
			 y: float, crown: float, colour: Color, kind: float, normal_y: float) -> void:
	var last := -1
	for row in 7:
		var t := maxf(0.001, float(row) / 6.0)
		var outline := _outline(hx * t, hz * t, radius * t, centre)
		var first := -1
		for i in outline.size():
			var p := outline[i]
			var height := y + crown * (1.0 - t * t)
			var dye := colour.lerp(Color("b39761"), 0.025 + 0.023 * sin(p.x * 73.0 + p.y * 41.0))
			var id: int = c.point(Vector3(p.x, height, p.y), Vector3.UP * normal_y, dye, kind)
			if i == 0:
				first = id
		if last >= 0:
			for i in outline.size():
				var j := (i + 1) % outline.size()
				if normal_y > 0.0:
					c.triangle(last + i, first + i, last + j)
					c.triangle(first + i, first + j, last + j)
				else:
					c.triangle(last + i, last + j, first + i)
					c.triangle(first + i, last + j, first + j)
		last = first

static func _trim(c: CRAFT, hx: float, hz: float, radius: float, centre: Vector2,
			y: float, thickness: float, colour: Color, kind: float) -> void:
	var outline := _outline(hx, hz, radius, centre)
	var path: Array[Vector3] = []
	for p in outline:
		path.append(Vector3(p.x, y, p.y))
	path.append(path[0])
	c.tube(path, [thickness], colour, kind, 6)

static func tray(c: CRAFT) -> void:
	var centre := Vector2.ZERO
	# Rounded, slightly bowed end grain at the foot of the case.
	_profile(c, [
		[0.374, 0.411, 0.267, 0.049, -0.7, -0.09],
		[0.383, 0.431, 0.285, 0.060, -0.3, -0.01],
		[0.407, 0.441, 0.292, 0.070, 0.0, 0.02],
		[0.455, 0.437, 0.288, 0.064, 0.0, 0.01],
		[0.481, 0.426, 0.279, 0.058, 0.6, 0.06]], centre)
	_cap(c, 0.426, 0.279, 0.058, centre, 0.482, 0.002, LINEN, CRAFT.PAPER, 1.0)
	# A continuous rim, with a rounded upper lip and a curved inner wall.
	_profile(c, [
		[0.474, 0.430, 0.282, 0.060, 0.0, -0.01],
		[0.498, 0.438, 0.288, 0.065, 0.0, 0.02],
		[0.563, 0.436, 0.286, 0.063, 0.0, 0.06],
		[0.587, 0.430, 0.280, 0.060, 0.7, 0.12],
		[0.596, 0.419, 0.270, 0.053, 2.0, 0.13],
		[0.590, 0.404, 0.254, 0.042, 0.8, 0.06],
		[0.568, 0.400, 0.251, 0.039, 0.0, -0.03, -1.0],
		[0.502, 0.399, 0.250, 0.038, 0.0, -0.09, -1.0]], centre)
	_cap(c, 0.400, 0.251, 0.038, centre, 0.502, 0.001, LINEN, CRAFT.PAPER, 1.0)
	_trim(c, 0.439, 0.290, 0.067, centre, 0.416, 0.0035, THREAD, CRAFT.BRASS)
	_trim(c, 0.411, 0.260, 0.047, centre, 0.590, 0.0025, THREAD, CRAFT.BRASS)
	# The soft lining is tucked diagonally at each corner.
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var a := Vector3(x * 0.393, 0.505, z * 0.217)
			var b := Vector3(x * 0.363, 0.506, z * 0.246)
			var tip := Vector3(x * 0.355, 0.506, z * 0.211)
			c.face(a, b, tip, Color("747a51"), CRAFT.PAPER)
			c.tube([a, tip, b], [0.0014], Color("a28b56"), CRAFT.PAPER, 5)
	for x: float in [-0.129, 0.129]:
		_divider(c, x)
	for x: float in [-0.379, 0.379]:
		c.oval(Vector3(x, 0.547, 0.282), Vector3(0.010, 0.010, 0.005), THREAD, CRAFT.BRASS)

static func _divider(c: CRAFT, x: float) -> void:
	var top: Array[Vector3] = []
	for i in 13:
		var t := float(i) / 12.0
		var z := lerpf(-0.244, 0.244, t)
		var xx := x + 0.002 * sin(PI * t)
		var y := 0.554 + 0.004 * sin(PI * t)
		top.append(Vector3(xx, y, z))
		if i == 0:
			continue
		var a: Vector3 = top[i - 1]
		var b: Vector3 = top[i]
		for sign_value in [-1.0, 1.0]:
			var u := Vector3(sign_value * 0.006, 0.0, 0.0)
			var lo_a := Vector3(a.x, 0.504, a.z) + u * 1.15
			var lo_b := Vector3(b.x, 0.504, b.z) + u * 1.15
			c.face(lo_a, lo_b, b + u, WOOD_DARK, CRAFT.WOOD)
			c.face(lo_a, b + u, a + u, WOOD_DARK, CRAFT.WOOD)
	c.tube(top, [0.008], Color("956642"), CRAFT.WOOD, 7)

static func lid(c: CRAFT) -> void:
	var centre := Vector2(0.0, 0.286)
	# The outer board bows by a few millimetres. The hinge and badge locations
	# remain the same as on the original case.
	_profile(c, [
		[-0.008, 0.427, 0.272, 0.054, -0.8, 0.03],
		[0.000, 0.438, 0.283, 0.061, -0.3, 0.08],
		[0.021, 0.444, 0.288, 0.068, 0.0, 0.01],
		[0.051, 0.441, 0.286, 0.066, 0.1, 0.01],
		[0.065, 0.428, 0.275, 0.058, 1.2, 0.10]], centre)
	_cap(c, 0.428, 0.275, 0.058, centre, 0.065, 0.006, Color("95623d"), CRAFT.WOOD, 1.0)
	_cap(c, 0.402, 0.248, 0.044, centre, -0.010, -0.002, LINEN, CRAFT.PAPER, -1.0)
	_trim(c, 0.407, 0.254, 0.049, centre, -0.011, 0.0035, THREAD, CRAFT.BRASS)
	_trim(c, 0.436, 0.282, 0.063, centre, 0.047, 0.0028, THREAD, CRAFT.BRASS)
	# Small turned-in corner folds and hand stitching on the lining.
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var corner := centre + Vector2(x * 0.385, z * 0.231)
			var a := Vector3(corner.x, -0.014, corner.y)
			var b := a + Vector3(-x * 0.034, 0.0, 0.0)
			var tip := a + Vector3(0.0, 0.0, -z * 0.033)
			c.face(a, b, tip, Color("737850"), CRAFT.PAPER)
			c.tube([b, tip], [0.0015], THREAD, CRAFT.PAPER, 5)
	for x in range(-15, 16):
		for z: float in [0.047, 0.525]:
			var xx := x * 0.023
			c.tube([Vector3(xx - 0.0035, -0.014, z), Vector3(xx + 0.0035, -0.014, z)],
				[0.0011], THREAD, CRAFT.PAPER, 4)
