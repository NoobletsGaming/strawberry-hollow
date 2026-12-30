extends RefCounted
## A shallow bark nursery, drawn in metres. +Z is the accessible front rim.
## The low notch in the front lets the root threads show below the moss.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const BARK := 0.0
const MOSS := 0.25
const ROOT := 0.50
const TWINE := 0.75
const WATER_Y := 0.102
const BROWN := Color("6b452f")
const BARK_LIGHT := Color("996740")
const DARK := Color("493326")
const WILLOW := Color("805a35")
const CORD := Color("a4814e")
const GREEN := Color("587b43")
const LIME := Color("8da354")
const DEEP := Color("36543a")
const EARTH := Color("60412e")
const ROOT_TINT := Color("b58c5c")
const PLANT_SCALE := 0.32


static func centre(index: int) -> Vector3:
	var x: float = [-0.57, 0.0, 0.57][clampi(index, 0, 2)]
	var z := -0.09 if index == 1 else 0.015
	return Vector3(x, 0.149, z)


static func _contour(a: float, radius: float, y: float) -> Vector3:
	var wave := 1.0 + 0.018 * sin(5.0 * a + 0.4) + 0.009 * cos(9.0 * a)
	var x := 1.07 * cos(a) * radius * wave
	var z := (0.48 * sin(a) * wave - 0.075 * pow(sin(a), 2.0)) * radius
	return Vector3(x, y, z)


static func _lip(a: float) -> float:
	var x := 1.07 * cos(a)
	var notch := exp(-pow(absf(x) / 0.24, 4.0)) * smoothstep(0.55, 0.94, sin(a))
	return 0.190 + 0.008 * sin(a * 3.0 + 0.8) + 0.004 * cos(a * 7.0) - 0.071 * notch


static func _shell_point(a: float, row: int) -> Vector3:
	var lip := _lip(a)
	var radii := [0.78, 0.94, 1.00, 1.01, 0.98, 0.92, 0.87, 0.83]
	var heights := [0.004, 0.029, 0.068, lip - 0.018, lip, lip - 0.007, lip - 0.036, 0.075]
	return _contour(a, radii[row], heights[row])


static func _shell(c: C) -> void:
	const SIDES := 72
	const ROWS := 8
	var previous := -1
	for row in ROWS:
		var first := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var p := _shell_point(a, row)
			var around := _shell_point(a + 0.002, row) - _shell_point(a - 0.002, row)
			var up := _shell_point(a, mini(ROWS - 1, row + 1)) - _shell_point(a, maxi(0, row - 1))
			var normal := -around.cross(up).normalized()
			var dye := BROWN.lerp(BARK_LIGHT, 0.19 + 0.15 * sin(a * 4.0 + row * 0.42))
			if row >= 4 and row <= 6:
				dye = dye.lerp(BARK_LIGHT, 0.38)
			var id: int = c.point(p, normal, dye, BARK)
			if j == 0:
				first = id
		if previous >= 0:
			for j in SIDES:
				var k := (j + 1) % SIDES
				c.triangle(previous + j, previous + k, first + j)
				c.triangle(previous + k, first + k, first + j)
		previous = first
	# Small, broken bark ridges follow the curve of the dish.
	for i in 45:
		var a := TAU * fposmod(float(i) * 0.6180339, 1.0)
		var span := 0.11 + 0.22 * fposmod(float(i) * 0.4142, 1.0)
		var h := 0.035 + 0.072 * fposmod(float(i) * 0.732, 1.0)
		var ridge := []
		for k in 7:
			var t := float(k) / 6.0
			ridge.append(_contour(a + span * (t - 0.5), 1.003, h + 0.003 * sin(PI * t)))
		c.tube(ridge, [0.001, 0.003, 0.004, 0.004, 0.003, 0.002, 0.001],
			BARK_LIGHT.lerp(BROWN, 0.34 + 0.32 * fposmod(float(i) * 0.37, 1.0)), BARK, 5)


static func _pad_point(at: Vector3, radius: Vector2, height: float, phase: float,
		thumb: bool, a: float, r: float) -> Vector3:
	var uneven := 1.0 + r * (0.082 * sin(a * 3.0 + phase) + 0.048 * cos(a * 7.0 - phase))
	var dome := sqrt(maxf(0.0, 1.0 - r * r))
	var dent := 0.55 * exp(-pow(r / 0.36, 2.0)) if thumb else 0.0
	var y := height * dome * (1.0 - dent)
	# Keep the planted centre fixed while breaking up the broad moss surface.
	y += height * 0.075 * pow(sin(PI * r), 2.0) * (sin(5.0 * a + phase) + 0.5 * cos(9.0 * a - phase))
	return at + Vector3(cos(a) * radius.x * r * uneven, y, sin(a) * radius.y * r * uneven)

static func _moss_knob(c: C, at: Vector3, size: Vector3, tint: Color) -> void:
	const SIDES := 8
	for i in 4:
		var v := PI * 0.5 * float(i) / 3.0
		var first := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var q := Vector3(cos(a) * maxf(0.001, cos(v)), sin(v), sin(a) * maxf(0.001, cos(v)))
			var n := Vector3(q.x / size.x, q.y / size.y, q.z / size.z).normalized()
			var id: int = c.point(at + q * size, n, tint.lerp(LIME, 0.13 * sin(v)), MOSS)
			if j == 0:
				first = id
		if i > 0:
			c.join(first - SIDES, first, SIDES)


static func _tuft(c: C, at: Vector3, phase: float) -> void:
	for blade in 4:
		var a := phase + float(blade) * 2.39996
		var along := Vector3(cos(a), 0, sin(a))
		var across := Vector3(-sin(a), 0, cos(a))
		var length := 0.018 + 0.012 * (0.5 + 0.5 * sin(phase * 2.0 + blade * 1.7))
		var previous := -1
		for j in 4:
			var t := float(j) / 3.0
			var center := at + along * (length * 0.62 * t * t) + Vector3.UP * length * t
			var row := -1
			for k in 3:
				var u := float(k - 1)
				var width := 0.0055 * (0.05 + sin(PI * t))
				var p := center + across * u * width + along * (0.002 * (1.0 - u * u) * sin(PI * t))
				var n := (along * 0.58 + Vector3.UP * 0.82 + across * u * 0.25).normalized()
				var id: int = c.point(p, n, GREEN.lerp(LIME, 0.25 + 0.40 * t), MOSS)
				if k == 0:
					row = id
			if previous >= 0:
				for k in 2:
					c.triangle(previous + k, previous + k + 1, row + k)
					c.triangle(previous + k + 1, row + k + 1, row + k)
			previous = row


static func _pad(c: C, at: Vector3, radius: Vector2, height: float, phase: float, thumb: bool) -> void:
	const SIDES := 32
	const ROWS := 10
	var previous := -1
	for row in ROWS + 1:
		var r := float(row) / ROWS
		var first := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var p := _pad_point(at, radius, height, phase, thumb, a, r)
			var radial := _pad_point(at, radius, height, phase, thumb, a, minf(1.0, r + 0.002)) \
				- _pad_point(at, radius, height, phase, thumb, a, maxf(0.0, r - 0.002))
			var tangent := _pad_point(at, radius, height, phase, thumb, a + 0.002, r) \
				- _pad_point(at, radius, height, phase, thumb, a - 0.002, r)
			var n := -radial.cross(tangent).normalized() if r > 0.001 else Vector3.UP
			var dye := GREEN.lerp(LIME, 0.14 + 0.12 * sin(a * 3.0 + phase) + 0.10 * (1.0 - r))
			if thumb:
				dye = EARTH.lerp(DEEP, smoothstep(0.18, 0.47, r)).lerp(dye, smoothstep(0.31, 0.64, r))
			var id: int = c.point(p, n, dye, MOSS)
			if j == 0:
				first = id
		if previous >= 0:
			for j in SIDES:
				var k := (j + 1) % SIDES
				c.triangle(previous + j, first + j, previous + k)
				c.triangle(previous + k, first + j, first + k)
		previous = first
	for j in (18 if thumb else 6):
		var a := phase + float(j) * 2.39996
		var r := 0.48 + 0.42 * fposmod(float(j) * 0.618034 + phase * 0.1, 1.0)
		_tuft(c, _pad_point(at, radius, height, phase, thumb, a, r), a)
	# Low, overlapping cushions soften the outline between the taller shoots.
	for j in (8 if thumb else 3):
		var a := phase + float(j) * 2.39996
		var p := _pad_point(at, radius, height, phase, thumb, a, 0.70 + 0.23 * fposmod(float(j) * 0.4142, 1.0))
		var s := 0.65 + 0.35 * fposmod(float(j) * 0.618, 1.0)
		_moss_knob(c, p - Vector3.UP * 0.003, Vector3(0.026, 0.014, 0.022) * s,
			GREEN.lerp(DEEP, 0.15 + 0.20 * s))

static func _water_leaf(c: C, at: Vector3, angle: float, size: float) -> void:
	var dir := Vector3(cos(angle), 0.0, sin(angle))
	var side := Vector3(-dir.z, 0.0, dir.x)
	var previous := -1
	var rib := []
	for i in 6:
		var t := float(i) / 5.0
		var arch := sin(PI * t)
		var center := at + dir * (size * t) + Vector3.UP * (0.0025 * arch)
		rib.append(center + Vector3.UP * 0.0004)
		var first := -1
		for j in 3:
			var u := float(j - 1)
			var p := center + side * u * size * 0.37 * maxf(0.004, arch)
			p.y -= 0.0014 * u * u * arch
			var id: int = c.point(p, (Vector3.UP + side * u * 0.28).normalized(),
				GREEN.lerp(LIME, 0.16 + 0.16 * t), MOSS)
			if j == 0:
				first = id
		if previous >= 0:
			for j in 2:
				c.triangle(previous + j, first + j, previous + j + 1)
				c.triangle(previous + j + 1, first + j, first + j + 1)
		previous = first
	c.tube(rib, [0.00065], GREEN.lerp(LIME, 0.46), MOSS, 4)


static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, count := 12) -> Array:
	var path := []
	for i in count + 1:
		path.append(a.bezier_interpolate(b, c, d, float(i) / count))
	return path


static func _hoops(c: C) -> void:
	var main := []
	for i in 25:
		var t := float(i) / 24.0
		main.append(Vector3(lerpf(-0.88, 0.88, t), 0.15 + 0.35 * pow(maxf(0.0, sin(PI * t)), 0.80),
			-0.25 - 0.10 * sin(PI * t)))
	c.tube(main, [0.018], WILLOW, BARK, 8)
	for side: float in [-1.0, 1.0]:
		var end := []
		for i in 17:
			var t := float(i) / 16.0
			end.append(Vector3(side * (0.88 + 0.018 * sin(PI * t)), 0.15 + 0.15 * sin(PI * t),
				lerpf(-0.25, 0.24, t)))
		c.tube(end, [0.014], WILLOW.lerp(BARK_LIGHT, 0.25), BARK, 7)
		for z: float in [-0.25, 0.24]:
			var joint := Vector3(side * 0.88, 0.164, z)
			for k in 3:
				c.loop(joint + Vector3.UP * (float(k) - 1.0) * 0.009,
					Vector3.RIGHT * 0.031, Vector3.BACK * 0.027, 0.0045, CORD, TWINE)
			c.tube(_curve(joint + Vector3(0.014, 0.006, 0), joint + Vector3(0.05, 0.026, 0.012),
				joint + Vector3(0.04, 0.03, 0.04), joint + Vector3(0.012, 0.003, 0.025), 8),
				[0.004], CORD, TWINE, 5)
			c.tube(_curve(joint + Vector3(0, 0.006, 0.012), joint + Vector3(-0.016, 0.016, 0.038),
				joint + Vector3(-0.02, -0.01, 0.043), joint + Vector3(-0.01, -0.033, 0.048), 8),
				[0.004], CORD.lerp(BARK_LIGHT, 0.20), TWINE, 5)


static func body() -> ArrayMesh:
	var c := C.new()
	_shell(c)
	_hoops(c)
	# Moss follows the bark lip, leaving the front notch open to the water.
	for i in 24:
		var a := TAU * float(i) / 24.0
		var p := _contour(a, 0.965, _lip(a) - 0.017)
		if sin(a) > 0.65 and absf(p.x) < 0.28:
			continue
		var scale := 0.85 + 0.22 * sin(float(i) * 2.41)
		_pad(c, p, Vector2(0.125 * scale, 0.085 * scale), 0.038 * scale, a, false)
	# Small paired floating leaves gather against the sheltered back lip.
	for i in 7:
		var a := PI + PI * (float(i) + 0.5) / 7.0
		var at := _contour(a, 0.69 + 0.035 * sin(float(i) * 2.4), WATER_Y + 0.002)
		for j in 2:
			_water_leaf(c, at, a + float(j) * 2.2, 0.024 + 0.008 * sin(float(i) + j))
	return c.finish()


static func thumb(index: int) -> ArrayMesh:
	var c := C.new()
	var at := centre(index)
	at.y = 0.103
	_pad(c, at, Vector2(0.253, 0.230), 0.095, 1.7 + index * 2.3, true)
	return c.finish()


static func roots(index: int) -> ArrayMesh:
	var c := C.new()
	# These thin roots run down from each thumbprint into the shallow water.
	for i in 13:
		var a := TAU * float(i) / 13.0 + float(index) * 0.38
		var spread := 0.16 + 0.13 * fposmod(float(i) * 0.618, 1.0)
		var x := cos(a) * spread
		var z := sin(a) * spread + 0.065
		var path := _curve(Vector3(cos(a) * 0.025, 0.008, sin(a) * 0.025),
			Vector3(x * 0.44, 0.008, z * 0.37), Vector3(x * 0.83, -0.045, z * 0.83),
			Vector3(x, -0.073 - 0.012 * sin(a * 3.0), z), 9)
		c.tube(path, [0.006, 0.006, 0.0055, 0.005, 0.0045, 0.004, 0.003, 0.0025, 0.0015, 0.0008],
			ROOT_TINT.lerp(BARK_LIGHT, 0.25 + 0.24 * fposmod(float(i) * 0.37, 1.0)), ROOT, 5)
		if i % 2 == 0:
			var fork := _curve(path[4], Vector3(x * 0.70 + 0.024, -0.035, z * 0.65),
				Vector3(x + 0.034, -0.052, z * 0.90), Vector3(x + 0.047, -0.078, z * 1.03), 6)
			c.tube(fork, [0.003, 0.003, 0.0025, 0.002, 0.0018, 0.0012, 0.0006], ROOT_TINT, ROOT, 5)
	if index == 1:
		# Let each root turn under the shallow water before the near lip.
		# Their different lengths leave room for the smaller side branches.
		for j in 5:
			var x := (float(j) - 2.0) * .048
			var span := .367 + .055 * fposmod(float(j)*.618 + .2, 1.0)
			var strand := _curve(Vector3(x * .25, -.020, .012), Vector3(x * .65, .002, .24),
				Vector3(x * 1.28 + .031*sin(float(j)*3.4), -.024, span-.040),
				Vector3(x * 1.18 - .018*cos(float(j)*1.7), -.068, span), 14)
			if j % 2 == 0:
				var rootlet := _curve(strand[8], strand[9]+Vector3(.014,-.003,0),
					strand[11]+Vector3(.031,-.010,0),strand[12]+Vector3(.045,-.015,-.013),6)
				c.tube(rootlet,[.002,.002,.0018,.0015,.0013,.0009,.0004],ROOT_TINT,ROOT,5)
			c.tube(strand, [0.0045, 0.0045, 0.004, 0.004, 0.0035, 0.0035, 0.003,
				0.003, 0.0025, 0.0025, 0.002, 0.0018, 0.0014, 0.001, 0.0007], ROOT_TINT, ROOT, 5)
	return c.finish()


static func water() -> ArrayMesh:
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	out.set_normal(Vector3.UP)
	out.add_vertex(Vector3(0, WATER_Y, -0.065))
	const SIDES := 72
	for j in SIDES:
		var a := TAU * float(j) / SIDES
		out.set_normal(Vector3.UP)
		out.add_vertex(_contour(a, 0.85, WATER_Y))
	for j in SIDES:
		out.add_index(0)
		out.add_index(j + 1)
		out.add_index((j + 1) % SIDES + 1)
	return out.commit()
