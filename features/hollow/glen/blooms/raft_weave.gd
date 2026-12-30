extends RefCounted
## Split willow, flax and a little folded cotton. All of this is baked into
## the hull's single surface. The pot seats remain on the hull during transfer.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const SKIN := 0.50
const INSIDE := 0.44
const CUT_FACE := 0.54
const EDGE := 0.56
const RAIL := 0.60
const FIBRE := 0.68
const CLOTH := 0.718

const WILLOW := Color("987644")
const SAGE := Color("738052")
const PITH := Color("b89b66")
const BARK := Color("665035")
const FLAX := Color("a78a54")
const STRAW := Color("c0a16c")
const PINK := Color("b96661")
const PINK_LIGHT := Color("d68d7e")
const PINK_SHADE := Color("84494a")

const ARC_A := 0.75 * PI
const ARC_B := 2.25 * PI

## The same surface is used by the few beads on the outer reeds. The split
## tips curve up, flare a little, then narrow to a rounded, oblique cut.
static func reed_point(t: float, a: float, x: float, seed: float, inner: bool) -> Vector3:
	var end := pow(absf(2.0 * t - 1.0), 4.0)
	var cut := pow(absf(2.0 * t - 1.0), 12.0)
	var half := 0.885 + 0.034 * sin(seed * 2.7)
	var centre := Vector3(
		x * (1.0 + 0.011 * end) + 0.0025 * sin(PI * t) * sin(seed + TAU * t),
		0.006 + (0.043 + 0.005 * sin(seed)) * end + 0.0025 * sin(PI * t) * sin(seed + TAU * t),
		lerpf(-half, half, t) + cut * (0.009 * cos(a + seed * 0.23) + 0.0035 * sin(2.0 * a + seed)))
	var taper := (1.0 - 0.12 * cut) * (0.985 + 0.018 * sin(seed * 1.7 + TAU * t))
	var rx := 0.068 * taper * (0.79 if inner else 1.0)
	var ry := 0.055 * taper * (0.76 if inner else 1.0)
	# Slightly curled lips, with the upper opening turned toward the trough.
	var lip := pow(absf(2.0 * clampf((a - ARC_A) / (ARC_B - ARC_A), 0.0, 1.0) - 1.0), 12.0)
	return centre + Vector3(rx * cos(a) * (1.0 - 0.055 * lip), ry * sin(a) + 0.0018 * lip, 0.0)


static func reed_normal(t: float, a: float, x: float, seed: float, inner: bool) -> Vector3:
	var dt := reed_point(minf(1.0, t + 0.001), a, x, seed, inner) \
		- reed_point(maxf(0.0, t - 0.001), a, x, seed, inner)
	var da := reed_point(t, a + 0.001, x, seed, inner) - reed_point(t, a - 0.001, x, seed, inner)
	var n := da.cross(dt).normalized()
	return -n if inner else n


static func _stalk(c: C, stalk: int) -> void:
	const ROWS := 24
	const ARC := 14
	var x := lerpf(-0.432, 0.432, float(stalk) / 6.0)
	var seed := float(stalk) * 1.71
	var skin := WILLOW.lerp(SAGE, 0.16 + 0.43 * (0.5 + 0.5 * sin(seed * 1.3)))
	for inner: bool in [false, true]:
		var previous := -1
		for i in ROWS + 1:
			var t := float(i) / ROWS
			var row := -1
			for j in ARC + 1:
				var a := lerpf(ARC_A, ARC_B, float(j) / ARC)
				var dye := skin.lerp(PITH, 0.08 + 0.10 * pow(absf(2.0 * t - 1.0), 3.0))
				if inner:
					dye = dye.lerp(BARK, 0.20).lerp(PITH, 0.12)
				var id: int = c.point(reed_point(t, a, x, seed, inner), reed_normal(t, a, x, seed, inner),
					dye, INSIDE if inner else SKIN)
				if j == 0:
					row = id
			if previous >= 0:
				for j in ARC:
					if inner:
						c.triangle(previous + j, previous + j + 1, row + j)
						c.triangle(previous + j + 1, row + j + 1, row + j)
					else:
						c.triangle(previous + j, row + j, previous + j + 1)
						c.triangle(previous + j + 1, row + j, row + j + 1)
			previous = row
	# The cut is a rounded crescent, not an open, paper-thin edge.
	for t: float in [0.0, 1.0]:
		var sign_z := -1.0 if t == 0.0 else 1.0
		var previous := -1
		for band in 5:
			var f := float(band) / 4.0
			var row := -1
			for j in ARC + 1:
				var a := lerpf(ARC_A, ARC_B, float(j) / ARC)
				var p := reed_point(t, a, x, seed, false).lerp(reed_point(t, a, x, seed, true), f)
				p.z += sign_z * 0.0028 * sin(PI * f)
				var n := (Vector3(0, 0, sign_z) + Vector3(cos(a), sin(a), 0) * (0.42 - 0.84 * f)).normalized()
				var id: int = c.point(p, n, PITH.lerp(BARK, 0.10 + 0.12 * sin(PI * f)), CUT_FACE)
				if j == 0:
					row = id
			if previous >= 0:
				for j in ARC:
					if sign_z > 0.0:
						c.triangle(previous + j, row + j, previous + j + 1)
						c.triangle(previous + j + 1, row + j, row + j + 1)
					else:
						c.triangle(previous + j, previous + j + 1, row + j)
						c.triangle(previous + j + 1, row + j + 1, row + j)
			previous = row
		var cut_fibre: Array = []
		for j in 17:
			var a := lerpf(ARC_A + 0.08, ARC_B - 0.08, float(j) / 16.0)
			var p := reed_point(t, a, x, seed, false).lerp(reed_point(t, a, x, seed, true), 0.52)
			cut_fibre.append(p + Vector3(0, 0, sign_z * 0.0027))
		c.tube(cut_fibre, [0.0012], BARK.lerp(PITH, 0.52), CUT_FACE, 5)
	# Two rounded lips and a few longitudinal strands preserve the split form.
	for a: float in [ARC_A, ARC_B]:
		var lip: Array = []
		for i in 25:
			var t := float(i) / 24.0
			lip.append(reed_point(t, a, x, seed, false).lerp(reed_point(t, a, x, seed, true), 0.42))
		c.tube(lip, [0.0030], skin.lerp(PITH, 0.28), EDGE, 6)
	for j in 2:
		var strand: Array = []
		for i in 19:
			var t := lerpf(0.035, 0.965, float(i) / 18.0)
			var a := lerpf(ARC_A + 0.16, ARC_B - 0.16, 0.26 + 0.42 * j) + 0.025 * sin(TAU * t + seed)
			strand.append(reed_point(t, a, x, seed, false) + reed_normal(t, a, x, seed, false) * 0.0004)
		c.tube(strand, [0.0012], skin.lerp(PITH if j == 0 else BARK, 0.26), SKIN, 5)
	# A growth node follows the curved skin instead of repeating as straight rings.
	var nodes := 1 if stalk % 3 != 0 else 2
	for k in nodes:
		var t0 := (0.24 if k == 0 else 0.74) + 0.052 * sin(seed + float(k) * 2.1)
		var node: Array = []
		var seam: Array = []
		for j in 15:
			var a := lerpf(ARC_A + 0.02, ARC_B - 0.02, float(j) / 14.0)
			var t := t0 + 0.007 * sin(a + seed)
			node.append(reed_point(t, a, x, seed, false))
			seam.append(reed_point(t + 0.004, a, x, seed, false))
		c.tube(node, [0.0032], skin.lerp(BARK, 0.28), EDGE, 6)
		c.tube(seam, [0.0012], skin.lerp(PITH, 0.30), EDGE, 5)


static func _rail_point(t: float, z: float) -> Vector3:
	return Vector3(lerpf(-0.52, 0.52, t),
		0.062 + 0.0023 * sin(TAU * t + z * 4.0),
		z + 0.008 * sin(PI * t) * sin(TAU * t + z * 5.0))


static func _rail(c: C, z: float) -> void:
	var path: Array = []
	var radii: Array = []
	for i in 29:
		var t := float(i) / 28.0
		path.append(_rail_point(t, z))
		radii.append(0.0085 * (0.78 + 0.22 * sin(PI * t)))
	c.tube(path, radii, WILLOW.lerp(BARK, 0.25), RAIL, 8)
	# A pair of fibres winds around the rail. The strands stay physically
	# separated, and the low-contrast colour keeps them from reading as wire.
	for strand in 2:
		var winding: Array = []
		for i in 73:
			var t := float(i) / 72.0
			var a := TAU * 9.0 * t + float(strand) * PI
			var r := 0.0095 * (0.78 + 0.22 * sin(PI * t)) + 0.0018
			winding.append(_rail_point(t, z) + Vector3(0, r * cos(a), r * sin(a)))
		c.tube(winding, [0.0028], FLAX if strand == 0 else SAGE.lerp(FLAX, 0.55), FIBRE, 5)


static func _lashing(c: C, x: float, z: float, seed: float) -> void:
	var path: Array = []
	for i in 25:
		var t := float(i) / 24.0
		var a := PI * 0.5 + TAU * 1.7 * t
		path.append(Vector3(x + 0.071 * cos(a) + 0.008 * (t - 0.5),
			0.006 + 0.075 * sin(a), z + 0.027 * cos(a) + 0.010 * (t - 0.5)))
	c.tube(path, [0.0035], FLAX.lerp(SAGE, 0.18 + 0.10 * sin(seed)), FIBRE, 5)


## A double-sided textile strip with a raised middle and rounded selvedges.
static func _cloth(c: C, path: Array, across: Vector3, width: float, notch := false) -> void:
	var left: Array = []
	var right: Array = []
	var axes: Array[Vector3] = []
	var normals: Array[Vector3] = []
	for i in path.size():
		var tangent: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
		var axis := across.slide(tangent).normalized()
		if axis.length_squared() < 0.1:
			axis = Vector3.UP.slide(tangent).normalized()
		axes.append(axis)
		normals.append(axis.cross(tangent).normalized())
	for underside: bool in [false, true]:
		var previous := -1
		for i in path.size():
			var t := float(i) / float(path.size() - 1)
			var row := -1
			for j in 5:
				var u := float(j) * 0.5 - 1.0
				var taper := 1.0 - 0.16 * smoothstep(0.75, 1.0, t) if notch else 1.0
				var p: Vector3 = path[i] + axes[i] * (u * width * taper)
				p += normals[i] * (0.0018 * (1.0 - u * u) + (-0.0012 if underside else 0.0012))
				if notch:
					var tangent: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
					p -= tangent * (0.006 * smoothstep(0.83, 1.0, t) * (1.0 - absf(u)))
				var dye := PINK.lerp(PINK_LIGHT, 0.08 + 0.12 * absf(u))
				if underside:
					dye = dye.lerp(PINK_SHADE, 0.20)
				var id: int = c.point(p, -normals[i] if underside else normals[i], dye, CLOTH)
				if j == 0:
					row = id
					if not underside:
						left.append(p)
				elif j == 4 and not underside:
					right.append(p)
			if previous >= 0:
				for j in 4:
					if underside:
						c.triangle(previous + j, previous + j + 1, row + j)
						c.triangle(previous + j + 1, row + j + 1, row + j)
					else:
						c.triangle(previous + j, row + j, previous + j + 1)
						c.triangle(previous + j + 1, row + j, row + j + 1)
			previous = row
	c.tube(left, [0.0014], PINK.lerp(PINK_LIGHT, 0.32), CLOTH, 5)
	c.tube(right, [0.0014], PINK.lerp(PINK_LIGHT, 0.32), CLOTH, 5)


static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, count: int) -> Array:
	var points := []
	for i in count + 1:
		points.append(a.bezier_interpolate(b, c, d, float(i) / count))
	return points


static func _tie(c: C, side: float, z: float) -> void:
	var x := side * 0.432
	var wrap: Array = []
	for i in 37:
		var t := float(i) / 36.0
		var a := PI * 0.5 + TAU * 2.0 * t
		wrap.append(Vector3(x + side * lerpf(-0.019, 0.019, t), 0.014 + 0.070 * sin(a), z + 0.048 * cos(a)))
	_cloth(c, wrap, Vector3.RIGHT, 0.010)
	var knot := Vector3(x + side * 0.019, 0.087, z)
	c.oval(knot, Vector3(0.014, 0.008, 0.014), PINK.lerp(PINK_SHADE, 0.18), CLOTH)
	for dir: float in [-1.0, 1.0]:
		var loop := _curve(knot, knot + Vector3(side * 0.004, 0.006, dir * 0.036),
			knot + Vector3(-side * 0.008, -0.014, dir * 0.041), knot + Vector3(0, -0.004, dir * 0.004), 14)
		_cloth(c, loop, Vector3.RIGHT, 0.0065)
		var tail := _curve(knot + Vector3(side * 0.005, -0.002, dir * 0.004),
			knot + Vector3(side * 0.027, -0.009, dir * 0.018),
			knot + Vector3(side * 0.056, -0.035, dir * 0.035),
			knot + Vector3(side * 0.077, -0.057, dir * 0.042), 13)
		_cloth(c, tail, Vector3.BACK, 0.008, true)
		# A few diagonal stitches, tucked into the folded tail.
		for j in 3:
			var k := 5 + j * 2
			var p: Vector3 = tail[k]
			c.tube([p + Vector3(0, 0.002, -0.003), p + Vector3(side * 0.002, 0.0025, 0.003)],
				[0.0009], PINK_LIGHT, FIBRE, 5)


static func _seat(c: C, z: float) -> void:
	# The base of each pot is at Y=.095. A low woven pad meets it there.
	for side: float in [-1.0, 1.0]:
		var strut := _curve(Vector3(-0.17, 0.056, z + side * 0.053),
			Vector3(-0.10, 0.081, z + side * 0.053), Vector3(0.10, 0.081, z + side * 0.053),
			Vector3(0.17, 0.056, z + side * 0.053), 12)
		c.tube(strut, [0.007], WILLOW.lerp(SAGE, 0.25), RAIL, 7)
	for strand in 2:
		var ring: Array = []
		for i in 65:
			var a := TAU * float(i) / 64.0
			var twist := a * 12.0 + float(strand) * PI
			var r := 0.101 + 0.0025 * cos(twist)
			ring.append(Vector3(r * cos(a), 0.090 + 0.0025 * sin(twist), z + r * sin(a)))
		c.tube(ring, [0.0032], FLAX if strand == 0 else SAGE.lerp(FLAX, 0.45), FIBRE, 5)
	var lip: Array = []
	for i in 49:
		var a := TAU * float(i) / 48.0
		lip.append(Vector3(0.119 * cos(a), 0.109 + 0.0012 * sin(a * 4.0), z + 0.119 * sin(a)))
	c.tube(lip, [0.0030], FLAX.lerp(STRAW, 0.15), FIBRE, 6)
	for j in 6:
		var a := TAU * float(j) / 6.0 + 0.10
		var dir := Vector3(cos(a), 0, sin(a))
		var origin := Vector3(0, 0, z)
		var spoke := _curve(origin + dir * 0.094 + Vector3.UP * 0.087,
			origin + dir * 0.111 + Vector3.UP * 0.090,
			origin + dir * 0.124 + Vector3.UP * 0.103,
			origin + dir * 0.119 + Vector3.UP * 0.110, 6)
		c.tube(spoke, [0.0028], SAGE.lerp(FLAX, 0.60), FIBRE, 5)
	# Underfoot split strands cross in alternating layers. Their tops meet
	# the flat bottom of the earthenware without changing its mount.
	for j in 5:
		var dz := lerpf(-0.070, 0.070, float(j) / 4.0)
		var half := sqrt(0.091 * 0.091 - dz * dz)
		var path: Array = []
		for i in 13:
			var t := float(i) / 12.0
			path.append(Vector3(lerpf(-half, half, t), 0.089 + 0.002 * cos(TAU * 2.0 * t + PI * j), z + dz))
		c.tube(path, [0.0038], FLAX.lerp(STRAW, 0.18 * float(j % 2)), FIBRE, 5)


static func build(c: C) -> void:
	for stalk in 7:
		_stalk(c, stalk)
	for z: float in [-0.56, -0.05, 0.56]:
		_rail(c, z)
		for stalk: int in [0, 3, 6]:
			var x := lerpf(-0.432, 0.432, float(stalk) / 6.0)
			_lashing(c, x, z, float(stalk) + z)
	# Cotton ties on the bow corners make the otherwise similar ends distinct.
	_tie(c, -1.0, 0.56)
	_tie(c, 1.0, 0.56)
	_seat(c, -0.355)
	_seat(c, 0.365)
