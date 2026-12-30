extends RefCounted
## The nursery floats on a cupped leaf or a bundle of split reeds. Everything
## is batched in metres, with +Z toward the bow and +Y above the waterline.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const WEAVE := preload("res://features/hollow/glen/blooms/raft_weave.gd")
const LEAF := 0.0
const VEIN := 0.25
const REED := 0.50
const POT := 0.75
const DROP := 1.0
const REED_INNER := 0.44
const REED_RIM := 0.56
const CROSS := 0.60
const CORD := 0.68
const SOIL := 0.84
const HALF_LENGTH := 0.92
const HALF_WIDTH := 0.51
const POT_SCALE := 0.50
const GREEN := Color("527b48")
const LIGHT := Color("9eae62")
const DEEP := Color("31553b")
const VEINS := Color("9da65d")
const STRAW := Color("96733f")
const CUT := Color("b39459")
const BARK := Color("59432f")
const BIND := Color("997847")
const CLAY := Color("854932")


static func mount(pots: int, index: int) -> Transform3D:
	var z := 0.055 if pots == 1 else (-0.355 if index == 0 else 0.365)
	var y := 0.200 if pots == 1 else 0.260
	return Transform3D(Basis.from_scale(Vector3.ONE * POT_SCALE), Vector3(0, y, z))


static func perch() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, 0.20), Vector3(0.26, 0.205, -0.71))

# A cupped leaf is woven over the twig. Its central landing patch is level at
# perch().origin.y, allowing all six feet to settle without piercing the twig.
static func _landing_half(t: float) -> float:
	return 0.058 * pow(maxf(0.00001, sin(PI * t)), 0.58)

static func _landing_axis(t: float) -> float:
	return 0.002 * sin(PI * t) * sin(TAU * t)

static func _landing_height(x: float, z: float) -> float:
	var t := clampf((z + 0.064) / 0.174, 0.0, 1.0)
	var edge := absf(x - _landing_axis(t))
	return 0.0055 * smoothstep(0.032, 0.055, edge) + \
		0.005 * smoothstep(0.078, 0.110, z) + 0.005 * (1.0 - smoothstep(-0.064, -0.034, z))

## In the perch frame, with the top surface at Y=0 beneath the guide's feet.
static func _landing_point(u: float, t: float, underside := false) -> Vector3:
	var x := _landing_axis(t) + u * _landing_half(t)
	var z := lerpf(-0.064, 0.110, t)
	return Vector3(x, _landing_height(x, z) - (0.0025 if underside else 0.0), z)

static func _landing_normal(u: float, t: float, underside: bool) -> Vector3:
	var du := _landing_point(minf(1.0, u + 0.001), t) - _landing_point(maxf(-1.0, u - 0.001), t)
	var dt := _landing_point(u, minf(1.0, t + 0.001)) - _landing_point(u, maxf(0.0, t - 0.001))
	var n := dt.cross(du).normalized()
	return -n if underside else n

static func _landing_leaf(c: C) -> void:
	const ROWS := 28
	const COLS := 14
	var frame := perch()
	for underside: bool in [false, true]:
		var previous := -1
		for i in range(ROWS + 1):
			var t := float(i) / ROWS
			var row := -1
			for j in range(COLS + 1):
				var u := 2.0 * float(j) / COLS - 1.0
				var dye := GREEN.lerp(LIGHT, 0.12 + 0.20 * absf(u) + 0.07 * sin(PI * t * 3.0))
				if underside:
					dye = dye.lerp(DEEP, 0.40)
				var id: int = c.point(frame * _landing_point(u, t, underside),
					frame.basis * _landing_normal(u, t, underside), dye, LEAF)
				if j == 0:
					row = id
			if previous >= 0:
				for j in range(COLS):
					if underside:
						c.triangle(previous + j, row + j, previous + j + 1)
						c.triangle(previous + j + 1, row + j, row + j + 1)
					else:
						c.triangle(previous + j, previous + j + 1, row + j)
						c.triangle(previous + j + 1, row + j + 1, row + j)
			previous = row
	# A rolled lip closes the thin cut edge, and the small midrib sits below
	# the landing surface. Side veins remain low beneath the guide's feet.
	for side: float in [-1.0, 1.0]:
		var rim: Array[Vector3] = []
		for i in range(ROWS + 1):
			rim.append(frame * (_landing_point(side, float(i) / ROWS) + Vector3.DOWN * 0.0012))
		c.tube(rim, [0.0015], GREEN.lerp(LIGHT, 0.40), VEIN, 6)
		for j in range(7):
			var vein: Array[Vector3] = []
			for i in range(9):
				var f := float(i) / 8.0
				var t := minf(0.99, 0.10 + float(j) * 0.107 + 0.09 * sin(f * PI * 0.5))
				vein.append(frame * (_landing_point(side * f * 0.94, t) + Vector3.UP * 0.00018))
			c.tube(vein, [0.00040], GREEN.lerp(VEINS, 0.55), VEIN, 5)
	var rib: Array[Vector3] = []
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		rib.append(frame * (_landing_point(0.0, t) + Vector3.DOWN * 0.0040))
	c.tube(rib, [0.0019], GREEN.lerp(VEINS, 0.64), VEIN, 7)
	# Two flax turns bind the underside midrib to the lowered twig.
	for side: float in [-1.0, 1.0]:
		c.loop(frame * Vector3(side * 0.014, -0.009, 0.0),
			frame.basis * Vector3.UP * 0.007, frame.basis * Vector3.BACK * 0.018,
			0.0013, BIND, REED)


static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n := 10) -> Array:
	var points := []
	for i in n + 1:
		points.append(a.bezier_interpolate(b, c, d, float(i) / n))
	return points


static func _leaf_pos(t: float, u: float, underside := false) -> Vector3:
	var arch := pow(maxf(0.0, sin(PI * t)), 0.68)
	var width := HALF_WIDTH * (0.001 + arch) * (0.98 + 0.02 * sin(3.0 * PI * t))
	var x := width * u + 0.018 * sin(PI * t)
	var z := lerpf(-HALF_LENGTH, HALF_LENGTH, t)
	var y := 0.012 + 0.081 * pow(2.0 * t - 1.0, 4.0)
	y += 0.110 * pow(absf(u), 2.7) * arch + 0.012 * pow(1.0 - absf(u), 4.0) * arch
	if underside:
		y -= 0.010 + 0.008 * arch * (1.0 - absf(u))
	return Vector3(x, y, z)


static func _leaf_normal(t: float, u: float, underside: bool) -> Vector3:
	var dt := _leaf_pos(minf(1.0, t + 0.002), u, underside) - _leaf_pos(maxf(0.0, t - 0.002), u, underside)
	var du := _leaf_pos(t, minf(1.0, u + 0.002), underside) - _leaf_pos(t, maxf(-1.0, u - 0.002), underside)
	var n := dt.cross(du).normalized()
	return -n if underside else n


static func _leaf(c: C) -> void:
	const ROWS := 36
	const COLS := 16
	for underside: bool in [false, true]:
		var previous := -1
		for i in ROWS + 1:
			var t := float(i) / ROWS
			var row := -1
			for j in COLS + 1:
				var u := float(j) / COLS * 2.0 - 1.0
				var dye := GREEN.lerp(LIGHT, 0.08 + 0.19 * absf(u) + 0.10 * sin(t * PI * 3.0))
				if underside:
					dye = dye.lerp(DEEP, 0.35)
				var id: int = c.point(_leaf_pos(t, u, underside), _leaf_normal(t, u, underside), dye, LEAF)
				if j == 0:
					row = id
			if previous >= 0:
				for j in COLS:
					if not underside:
						c.triangle(previous + j, previous + j + 1, row + j)
						c.triangle(previous + j + 1, row + j + 1, row + j)
					else:
						c.triangle(previous + j, row + j, previous + j + 1)
						c.triangle(previous + j + 1, row + j, row + j + 1)
			previous = row
	# Rounded rolled margins and a strong midrib make the hull read as a leaf.
	for side: float in [-1.0, 1.0]:
		var rim := []
		for i in 33:
			var t := float(i) / 32.0
			rim.append(_leaf_pos(t, side) - Vector3.UP * 0.004)
		c.tube(rim, [0.007], GREEN.lerp(LIGHT, 0.43), VEIN, 7)
	var mid := []
	for i in 35:
		mid.append(_leaf_pos(float(i) / 34.0, 0.0) + Vector3.UP * 0.002)
	c.tube(mid, [0.0055], VEINS, VEIN, 7)
	for side: float in [-1.0, 1.0]:
		for k in 9:
			var start := 0.09 + float(k) * 0.089
			var path := []
			for j in 9:
				var f := float(j) / 8.0
				var t := minf(0.98, start + 0.10 * sin(f * PI * 0.5))
				path.append(_leaf_pos(t, side * (0.04 + 0.92 * f)) + Vector3.UP * 0.0015)
			c.tube(path, [0.0035], GREEN.lerp(VEINS, 0.68), VEIN, 5)
	# A pliant petiole curls up at the stern.
	c.tube(_curve(Vector3(0, 0.077, -0.86), Vector3(-0.01, 0.14, -0.95),
		Vector3(-0.04, 0.15, -0.98), Vector3(-0.055, 0.12, -1.00), 9),
		[0.011], GREEN.lerp(BARK, 0.28), VEIN, 8)


# Kept as the public sampling seam for droplets and close-up contacts.
static func _reed_point(t: float, a: float, x: float, seed: float, inner: bool) -> Vector3:
	return WEAVE.reed_point(t, a, x, seed, inner)


static func _reeds(c: C) -> void:
	WEAVE.build(c)


const POT_RADII := [0.198, 0.205, 0.218, 0.235, 0.276, 0.302, 0.314, 0.317,
	0.325, 0.339, 0.348, 0.351, 0.347, 0.338, 0.321, 0.309, 0.305]
const POT_HEIGHTS := [0.000, 0.004, 0.011, 0.032, 0.091, 0.130, 0.148, 0.154,
	0.160, 0.164, 0.170, 0.176, 0.183, 0.188, 0.190, 0.186, 0.163]

static func _pot_point(row: int, a: float) -> Vector3:
	var wave := 1.0 + 0.006 * sin(a * 5.0 + 0.7) + 0.003 * sin(a * 9.0)
	var r: float = float(POT_RADII[row]) * wave
	return Vector3(r * cos(a), float(POT_HEIGHTS[row]) + 0.0008 * sin(a * 3.0), r * sin(a))

static func _earth(r: float, a: float) -> Vector3:
	var x := 0.305 * r * cos(a)
	var z := 0.305 * r * sin(a)
	var relief := (0.0024 * sin(43.0 * x + 1.4) * cos(37.0 * z)
		+ 0.0016 * cos(81.0 * x - 31.0 * z)) * sin(PI * r)
	return Vector3(x, 0.162 + 0.003 * (1.0 - r * r) + relief, z)

static func _crumb(c: C, at: Vector3, size: Vector3, dye: Color) -> void:
	const SIDES := 7
	for i in 4:
		var v := PI * 0.5 * float(i) / 3.0
		var start := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var q := Vector3(cos(a) * maxf(0.001, cos(v)), sin(v), sin(a) * maxf(0.001, cos(v)))
			var normal := Vector3(q.x / size.x, q.y / size.y, q.z / size.z).normalized()
			var id: int = c.point(at + q * size, normal, dye, SOIL)
			if j == 0:
				start = id
		if i > 0:
			c.join(start - SIDES, start, SIDES)

static func _soil_shoot(c: C, at: Vector3, a: float) -> void:
	for k in 3:
		var dir := Vector3(cos(a + k * 2.1), 0.0, sin(a + k * 2.1))
		var side := Vector3(-dir.z, 0.0, dir.x)
		var previous := -1
		for i in 5:
			var t := float(i) / 4.0
			var center := at + dir * (0.018 * t * t) + Vector3.UP * (0.025 * t)
			var first := -1
			for j in 3:
				var u := float(j - 1)
				var p := center + side * u * (0.0001 + 0.004 * sin(PI * t))
				p += dir * (0.002 * (1.0 - u * u) * sin(PI * t))
				var id: int = c.point(p, (Vector3.UP + dir * 0.6 + side * u * 0.3).normalized(),
					GREEN.lerp(LIGHT, 0.18 + 0.26 * t), LEAF)
				if j == 0:
					first = id
			if previous >= 0:
				for j in 2:
					c.triangle(previous + j, first + j, previous + j + 1)
					c.triangle(previous + j + 1, first + j, first + j + 1)
			previous = first

static func _pot(c: C, at: Vector3) -> void:
	# A rounded earthenware rim, coir binding and a shallow, uneven soil bed.
	const SIDES := 36
	var previous := -1
	for i in POT_RADII.size():
		var row := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var around := _pot_point(i, a + 0.001) - _pot_point(i, a - 0.001)
			var rise := _pot_point(mini(i + 1, POT_RADII.size() - 1), a) - _pot_point(maxi(i - 1, 0), a)
			var normal := rise.cross(around).normalized()
			var dye := CLAY.lerp(BARK, 0.12 + 0.07 * sin(a * 3.0 + float(i) * 0.17))
			if i >= 9 and i <= 14:
				dye = dye.lerp(Color("bd7953"), 0.18)
			if i >= 15:
				dye = dye.lerp(BARK, 0.22)
			var id: int = c.point(at + _pot_point(i, a), normal, dye, POT)
			if j == 0:
				row = id
		if previous >= 0:
			c.join(previous, row, SIDES)
		previous = row
	# Two soft strands wind around the shoulder. Their subdued colour leaves
	# the clay lip readable and avoids bright, ruler-straight bands.
	for strand in 2:
		var braid := []
		for j in 65:
			var a := TAU * float(j) / 64.0
			var turn := 16.0 * a + float(strand) * PI
			var r := 0.318 + 0.0028 * cos(turn)
			braid.append(at + Vector3(r * cos(a), 0.151 + 0.0030 * sin(turn), r * sin(a)))
		c.tube(braid, [0.0028], BIND.lerp(CLAY, 0.32 + 0.15 * strand), CORD, 4)
	c.loop(at + Vector3.UP * 0.031, Vector3.RIGHT * 0.235, Vector3.BACK * 0.235,
		0.0034, BIND.lerp(CLAY, 0.48), CORD)
	# Concentric rings carry actual relief and normals through the centre.
	previous = -1
	for i in 7:
		var r := float(i) / 6.0
		var row := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var p := _earth(r, a)
			var da := _earth(r, a + 0.002) - _earth(r, a - 0.002)
			var dr := _earth(minf(1.0, r + 0.002), a) - _earth(maxf(0.0, r - 0.002), a)
			var normal := -dr.cross(da).normalized() if i > 0 else Vector3.UP
			var dye := Color("65452e").lerp(Color("805535"), 0.25 + 0.16 * sin(4.0 * a + r * 7.0))
			var id: int = c.point(at + p, normal, dye, SOIL)
			if j == 0:
				row = id
		if previous >= 0:
			for j in SIDES:
				var k := (j + 1) % SIDES
				c.triangle(previous + j, row + j, previous + k)
				c.triangle(previous + k, row + j, row + k)
		previous = row
	for j in 15:
		var a := TAU * fposmod(float(j) * 0.618034, 1.0)
		var r := 0.25 + 0.68 * fposmod(float(j) * 0.4142 + 0.17, 1.0)
		var p := at + _earth(r, a)
		var s := 0.006 + 0.005 * fposmod(float(j) * 0.732, 1.0)
		_crumb(c, p, Vector3(s, s * 0.35, s * 0.77), Color("765234").lerp(BARK, 0.24))
	for j in 5:
		var a := TAU * (float(j) / 5.0 + 0.11)
		_soil_shoot(c, at + _earth(0.82 + 0.04 * sin(a * 3.0), a), a)
	for a: float in [0.65, 3.62]:
		var p := at + _earth(0.78, a) + Vector3.UP * 0.001
		c.oval(p, Vector3(0.006, 0.003, 0.008), Color("829e88"), DROP)


static func _sprig(c: C, base: Vector3, tip: Vector3, across: Vector3) -> void:
	var previous := -1
	var rib := []
	for i in 9:
		var t := float(i) / 8.0
		var arch := sin(PI * t)
		var center := base.lerp(tip, t) + Vector3.UP * (0.025 * arch)
		rib.append(center + Vector3.UP * 0.001)
		var row := -1
		for j in 5:
			var u := float(j - 2) * 0.5
			var p := center + across * u * (0.01 + arch) - Vector3.UP * 0.009 * u * u * arch
			var id: int = c.point(p, Vector3.UP, GREEN.lerp(LIGHT, 0.25 + 0.2 * t), LEAF)
			if j == 0:
				row = id
		if previous >= 0:
			for j in 4:
				c.triangle(previous + j, previous + j + 1, row + j)
				c.triangle(previous + j + 1, row + j + 1, row + j)
		previous = row
	c.tube(rib, [0.0025], VEINS, VEIN, 5)


static func _perch(c: C) -> void:
	var base := Vector3(0.17, 0.035, -0.68)
	# The twig is below the leaf's contact plane, so the toes rest on the
	# leaf rather than intersecting the wood at the centre of the perch.
	var top := perch().origin + Vector3.DOWN * 0.015
	c.tube(_curve(base, Vector3(0.20, 0.10, -0.69), Vector3(0.23, 0.17, -0.73), top, 10),
		[0.019, 0.018, 0.017, 0.015, 0.014, 0.013, 0.012, 0.011, 0.010, 0.009, 0.008], BARK, REED, 8)
	c.tube(_curve(top + Vector3(-0.095, -0.012, 0.006), top + Vector3(-0.04, 0.006, 0),
		top + Vector3(0.05, 0.003, 0), top + Vector3(0.095, -0.008, -0.004)),
		[0.009], BARK.lerp(CUT, 0.32), REED, 7)
	for z: float in [-0.024, 0.024]:
		c.loop(top + Vector3(0, -0.003, z), Vector3.RIGHT * 0.024, Vector3.UP * 0.011,
			0.0028, BIND, REED)
	_landing_leaf(c)
	_sprig(c, base + Vector3(0, 0.026, 0), Vector3(0.31, 0.13, -0.82), Vector3(0.018, 0, 0.020))
	_sprig(c, base + Vector3(0.016, 0.045, -0.01), Vector3(0.12, 0.15, -0.82), Vector3(0.019, 0, -0.011))


## A transferable pot, centred on its base. Index is reserved for mounting.
static func pot_mesh(_index: int) -> ArrayMesh:
	var c := C.new()
	_pot(c, Vector3.ZERO)
	return c.finish()

## The default preserves the complete static hull API. The mobile raft uses
## separate pot instances so a single pot can be hidden during transfer.
static func hull(pots: int, include_pots := true) -> ArrayMesh:
	var c := C.new()
	if pots == 1:
		_leaf(c)
	else:
		_reeds(c)
	if include_pots:
		for i in clampi(pots, 1, 2):
			var m := mount(pots, i)
			var base := m.origin - Vector3.UP * 0.165
			_pot(c, base)
	_perch(c)
	# A few wet beads sit in the leaf veins or between split reed lips.
	for i in 5:
		var t := lerpf(0.14, 0.86, float(i) / 4.0)
		var side := 1.0 if i % 2 == 0 else -1.0
		var bead: Vector3
		if pots == 1:
			bead = _leaf_pos(t, side * 0.78)
		else:
			var stalk := 6 if side > 0.0 else 0
			var a := 2.25 * PI if side > 0.0 else 0.75 * PI
			bead = _reed_point(t, a, side * 0.432, float(stalk) * 1.71, false)
		c.oval(bead + Vector3.UP * 0.003, Vector3(0.012, 0.007, 0.017), Color("a6c6a4"), DROP)
	return c.finish()


static func _ribbon(out: SurfaceTool, path: Array, width: float, alpha: float, first: int) -> int:
	for i in path.size():
		var tangent: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
		var side := Vector3.UP.cross(tangent).normalized()
		var t := float(i) / (path.size() - 1)
		var taper := pow(maxf(0.0, sin(PI * t)), 0.58)
		for j in 2:
			out.set_normal(Vector3.UP)
			out.set_uv(Vector2(t, float(j)))
			out.set_color(Color(1, 1, 1, alpha * taper))
			out.add_vertex(path[i] + side * width * (float(j) * 2.0 - 1.0))
		if i:
			var k := first + (i - 1) * 2
			for id: int in [k, k + 1, k + 2, k + 1, k + 3, k + 2]:
				out.add_index(id)
	return first + path.size() * 2


static func wake(reaction := false) -> ArrayMesh:
	var out := SurfaceTool.new()
	out.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := 0
	if reaction:
		var ring := []
		for j in 65:
			var a := TAU * float(j) / 64.0
			ring.append(Vector3(0.57 * cos(a), 0, 1.00 * sin(a)))
		first = _ribbon(out, ring, 0.013, 0.34, first)
	else:
		# Broken, soft reflections trace the displaced water beside the hull.
		for side: float in [-1.0, 1.0]:
			for band in 2:
				var path := []
				for j in 29:
					var t := float(j) / 28.0
					var a := lerpf(-1.21 + 0.18 * band, 1.12 - 0.13 * band, t)
					path.append(Vector3(side * (0.57 + 0.065 * band) * cos(a), 0,
						(1.00 + 0.035 * band) * sin(a)))
				first = _ribbon(out, path, 0.010 - 0.002 * band, 0.25 - 0.10 * band, first)
			var tail := _curve(Vector3(side * 0.15, 0, -0.91), Vector3(side * 0.32, 0, -1.03),
				Vector3(side * 0.47, 0, -1.17), Vector3(side * 0.56, 0, -1.32), 20)
			first = _ribbon(out, tail, 0.010, 0.19, first)
	return out.commit()
