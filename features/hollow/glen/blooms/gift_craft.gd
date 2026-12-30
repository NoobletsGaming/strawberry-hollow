extends RefCounted
## Batches for the dormouse's little gift. Dimensions are in metres. The
## seed uses the same upright, ribbed shape as the seed carried by the mouse.

const CRAFT := preload("res://features/hollow/glen/blooms/case_craft.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const DYES := [Color("dc785d"), Color("e4b64f"), Color("a08ad4"),
	Color("f0d59c"), Color("d878a7"), Color("86c8a5")]
const LEAF := Color("75833b")
const LEAF_LIGHT := Color("b5ad5b")
const LEAF_DARK := Color("4e5830")
const VEIN := Color("c6aa65")
const PAPER := Color("d9b47c")
const EDGE := Color("9c7546")
const DOWN := Color("eed398")

static var _cache: Dictionary = {}


static func tint(code: String, locus: int) -> Color:
	return DYES[BOOK.gene(code, locus)] if BOOK.valid(code) else DYES[0]


static func line_tint(code: String) -> Color:
	# Each thread carries the whole line, even when two seeds share their marks.
	return tint(code, BOOK.SHAPE).lerp(tint(code, BOOK.HABIT), 0.24) \
		.lerp(tint(code, BOOK.SCENT), 0.19).lerp(tint(code, BOOK.MARKS), 0.29)


static func _save(key: String, mesh: ArrayMesh) -> ArrayMesh:
	if _cache.size() >= 48:
		_cache.erase(_cache.keys()[0])
	_cache[key] = mesh
	return mesh


static func _leaf_point(t: float, angle: float, flap: bool) -> Vector3:
	var arch := maxf(0.0, sin(PI * t))
	var s := sin(angle)
	var thick := cos(angle)
	var width := (0.001 + pow(arch, 0.56)) * (0.132 if flap else 0.179)
	width *= 0.93 + 0.07 * sin(PI * t * 3.0 + 0.6)
	var curl := (0.003 + 0.004 * arch) * thick
	if flap:
		# Hinge at the narrow end, with a cupped, rounded tip.
		return Vector3(0.34 * t, 0.008 + 0.055 * arch + 0.010 * pow(t, 6.0)
			+ 0.015 * s * s * arch + curl, -width * s)
	return Vector3(0.030 * t * t + 0.013 * sin(PI * t * 2.0) + width * s,
		0.012 + 0.010 * arch + 0.032 * pow(t, 6.0) + 0.042 * s * s * arch + curl,
		-0.21 + 0.42 * t)


static func _leaf_normal(t: float, a: float, flap: bool) -> Vector3:
	var along := _leaf_point(minf(1.0, t + 0.001), a, flap) - _leaf_point(maxf(0.0, t - 0.001), a, flap)
	var across := _leaf_point(t, a + 0.001, flap) - _leaf_point(t, a - 0.001, flap)
	return along.cross(across).normalized()


static func _leaf(c: CRAFT, flap: bool) -> void:
	var previous := -1
	for i in 23:
		var t := float(i) / 22.0
		var first := -1
		for j in 12:
			var a := TAU * j / 12.0
			var p := _leaf_point(t, a, flap)
			var s := absf(sin(a))
			var hue := LEAF_DARK.lerp(LEAF, 0.52 + 0.27 * sin(PI * t))
			hue = hue.lerp(LEAF_LIGHT, 0.20 * s + 0.09 * maxf(0.0, cos(a)))
			if cos(a) < 0.0:
				hue = hue.lerp(Color("a49451"), 0.42)
			var id: int = c.point(p, _leaf_normal(t, a, flap), hue, CRAFT.PAPER)
			if j == 0:
				first = id
		if previous >= 0:
			c.join(previous, first, 12)
		previous = first
	# Midrib, branching veins, and a thin rolled margin.
	var spine := []
	var radii := []
	for i in 19:
		var t := 0.025 + 0.95 * i / 18.0
		spine.append(_leaf_point(t, 0.0, flap) + Vector3.UP * 0.0009)
		radii.append(lerpf(0.0021, 0.00045, t))
	c.tube(spine, radii, VEIN, CRAFT.PAPER, 6)
	for sign in [-1.0, 1.0]:
		var edge := []
		for i in 23:
			edge.append(_leaf_point(float(i) / 22.0, sign * PI * 0.5, flap))
		c.tube(edge, [0.0009], LEAF_LIGHT, CRAFT.PAPER, 5)
		for branch in 5:
			var start := 0.10 + 0.137 * branch
			var vein := []
			var taper := []
			for i in 7:
				var u := float(i) / 6.0
				var t := minf(0.97, start + 0.18 * u)
				var a := asin(sign * 0.91 * sin(u * PI * 0.5))
				vein.append(_leaf_point(t, a, flap) + Vector3.UP * 0.0008)
				taper.append(lerpf(0.0009, 0.00025, u))
			c.tube(vein, taper, LEAF_LIGHT, CRAFT.PAPER, 4)


static func cradle() -> ArrayMesh:
	if _cache.has("cradle"):
		return _cache["cradle"]
	var c := CRAFT.new()
	_leaf(c, false)
	c.tube([Vector3(-0.006, 0.009, -0.253), Vector3(0.0, 0.012, -0.215),
		Vector3(0.006, 0.017, -0.176)], [0.0035, 0.0045, 0.002], LEAF_DARK, CRAFT.PAPER)
	# The flap's folded petiole rests here when the leaf is shut.
	c.tube([Vector3(-0.175, 0.043, -0.074), Vector3(-0.172, 0.046, 0.0),
		Vector3(-0.175, 0.043, 0.074)], [0.004, 0.005, 0.004], VEIN, CRAFT.PAPER, 7)
	return _save("cradle", c.finish())


static func flap() -> ArrayMesh:
	if _cache.has("flap"):
		return _cache["flap"]
	var c := CRAFT.new()
	_leaf(c, true)
	return _save("flap", c.finish())


static func _seed_radius(t: float) -> float:
	return pow(maxf(0.0001, sin(PI * clampf(t, 0.0, 1.0))), 0.70) * (1.18 - 0.32 * t)


static func seed(code: String) -> ArrayMesh:
	var line := code if BOOK.valid(code) else "0000"
	var key := "seed" + line
	if _cache.has(key):
		return _cache[key]
	var c := CRAFT.new()
	var body := Color("805033").lerp(tint(line, BOOK.SHAPE), 0.26)
	var ridge := Color("d7aa6b").lerp(tint(line, BOOK.MARKS), 0.28)
	var previous := -1
	for i in 17:
		var t := float(i) / 16.0
		var r := _seed_radius(t)
		var slope := (_seed_radius(minf(1.0, t + 0.001)) - _seed_radius(maxf(0.0, t - 0.001))) \
			/ (minf(1.0, t + 0.001) - maxf(0.0, t - 0.001))
		var first := -1
		for j in 24:
			var a := TAU * j / 24.0
			var stripe := pow(maxf(cos(6.0 * a + 0.15 * sin(PI * t)), 0.0), 7.0)
			var q := r * (1.0 + 0.025 * stripe)
			var p := Vector3(0.013 * q * cos(a), lerpf(-0.026, 0.026, t), 0.009 * q * sin(a))
			var n := Vector3(cos(a) / 0.013, -slope / 0.052, sin(a) / 0.009).normalized()
			var id: int = c.point(p, n, body.lerp(ridge, 0.14 + 0.70 * stripe), CRAFT.PAPER)
			if j == 0:
				first = id
		if previous >= 0:
			c.join(previous, first, 24)
		previous = first
	# A blade of grass wound around the shell, with two loose, folded ends.
	var last := -1
	var hue := LEAF_LIGHT.lerp(tint(line, BOOK.HABIT), 0.32)
	for i in 21:
		var t := float(i) / 20.0
		var a := TAU * (1.10 * t) + 0.4
		var p := Vector3(0.0155 * cos(a), 0.006 + 0.009 * (t - 0.5), 0.011 * sin(a))
		var w := 0.0027 * (0.25 + 0.75 * sin(PI * t))
		var n := Vector3(cos(a), 0.12, sin(a)).normalized()
		var first: int = c.point(p - Vector3.UP * w, n, hue.darkened(0.12), CRAFT.PAPER)
		c.point(p + Vector3.UP * w, n, hue, CRAFT.PAPER)
		if last >= 0:
			c.triangle(last, last + 1, first)
			c.triangle(first, last + 1, first + 1)
		last = first
	c.tube([Vector3(0.014, 0.009, 0.006), Vector3(0.020, 0.014, 0.008),
		Vector3(0.022, 0.020, 0.004)], [0.0014, 0.0011, 0.0003], hue, CRAFT.PAPER, 5)
	return _save(key, c.finish())


static func down(code: String) -> ArrayMesh:
	var line := code if BOOK.valid(code) else "0000"
	var key := "down" + line
	if _cache.has(key):
		return _cache[key]
	var c := CRAFT.new()
	var hue := DOWN.lerp(tint(line, BOOK.SCENT), 0.13)
	# Curved, tapered filaments grow out of a small tuft at the seed's tip.
	for i in 9:
		var a := TAU * i / 9.0 + 0.24
		var dir := Vector3(cos(a), 0.0, sin(a))
		var length := 0.020 + 0.008 * (0.5 + 0.5 * sin(i * 2.4))
		var path := []
		var taper := []
		for j in 6:
			var t := float(j) / 5.0
			path.append(dir * (0.001 + 0.013 * t * t) + Vector3.UP * length * (t - 0.18 * t * t))
			taper.append(lerpf(0.0010, 0.00015, t))
		c.tube(path, taper, hue.lerp(Color("f9e4b1"), (i % 3) * 0.12), CRAFT.PAPER, 4)
	return _save(key, c.finish())


static func parcel(code: String, lines: Array) -> ArrayMesh:
	var line := code if BOOK.valid(code) else "0000"
	var valid_lines: Array[String] = []
	for candidate in lines:
		if BOOK.valid(candidate):
			valid_lines.append(candidate)
			if valid_lines.size() == 3:
				break
	if valid_lines.is_empty():
		valid_lines.append(line)
	var key := "parcel" + line
	for entry in valid_lines:
		key += "/" + entry
	if _cache.has(key):
		return _cache[key]
	var c := CRAFT.new()
	# Three soft folded sheets. The darker, offset bottom edges show their layers.
	for i in 3:
		var p := Vector3((i - 1) * 0.0014, (i - 1) * 0.0048, (1 - i) * 0.0015)
		var paper := [Color("ad8453"), Color("c49b62"), PAPER][i] as Color
		c.box(p, Vector3(0.139, 0.0045, 0.099), 0.002, paper, CRAFT.PAPER)
	var a := Vector3(-0.066, 0.0084, -0.046)
	var b := Vector3(0.066, 0.0084, -0.046)
	var fold := Vector3(0.004, 0.011, 0.016)
	c.face(a, b, fold, Color("e5c18a"), CRAFT.PAPER)
	c.tube([a, fold, b], [0.00085], EDGE, CRAFT.PAPER, 5)
	# One leaf corner folds back over the paper, with a raised midrib.
	var corner := Vector3(0.066, 0.009, 0.046)
	var leaf_a := Vector3(0.027, 0.012, 0.042)
	var leaf_b := Vector3(0.062, 0.012, 0.010)
	var ridge := Vector3(0.053, 0.015, 0.035)
	c.face(corner, leaf_a, ridge, LEAF, CRAFT.PAPER)
	c.face(leaf_a, leaf_b, ridge, LEAF_LIGHT, CRAFT.PAPER)
	c.face(leaf_b, corner, ridge, LEAF_DARK, CRAFT.PAPER)
	c.tube([corner, ridge, (leaf_a + leaf_b) * 0.5], [0.0008, 0.0007, 0.0003], VEIN, CRAFT.PAPER, 5)
	# Coloured threads carry the known lines. The wax seal repeats the active
	# line's marks without writing a name onto this very small parcel.
	for i in valid_lines.size():
		var x := -0.038 + i * 0.009
		var hue := line_tint(valid_lines[i]).lerp(VEIN, 0.18)
		c.tube([Vector3(x, -0.008, -0.047), Vector3(x, 0.005, -0.050),
			Vector3(x, 0.0105, -0.044), Vector3(x + 0.002, 0.012, 0.010),
			Vector3(x, 0.009, 0.048), Vector3(x, -0.008, 0.049)], [0.0009], hue, CRAFT.PAPER, 5)
	var wax := tint(line, BOOK.MARKS).lerp(Color("975538"), 0.34)
	c.oval(Vector3(0.004, 0.012, 0.013), Vector3(0.012, 0.0035, 0.011), wax, CRAFT.ENAMEL)
	c.star(Vector3(0.004, 0.0155, 0.013), 0.0065, Basis.IDENTITY, VEIN, CRAFT.BRASS)
	return _save(key, c.finish())


static func marker() -> ArrayMesh:
	if _cache.has("marker"):
		return _cache["marker"]
	var c := CRAFT.new()
	# A chipped acorn cup, with a little chewed twig standing in it.
	var radii := [0.008, 0.016, 0.024, 0.031, 0.034, 0.034, 0.028, 0.021, 0.012, 0.003]
	var heights := [0.002, 0.006, 0.013, 0.022, 0.030, 0.034, 0.034, 0.028, 0.019, 0.016]
	var previous := -1
	for row in radii.size():
		var r := float(radii[row])
		var y := float(heights[row])
		var before := maxi(0, row - 1)
		var after := mini(radii.size() - 1, row + 1)
		var dr := float(radii[after]) - float(radii[before])
		var dy := float(heights[after]) - float(heights[before])
		var first := -1
		for j in 32:
			var a := TAU * j / 32.0
			var bite := pow(maxf(0.0, cos(a - 0.75)), 22.0) * smoothstep(0.015, 0.032, y)
			var radius := r * (1.0 - 0.35 * bite)
			var p := Vector3(cos(a) * radius, y - 0.006 * bite, sin(a) * radius)
			var n := Vector3(cos(a) * dy, -dr, sin(a) * dy).normalized()
			var hue := Color("795333").lerp(Color("b58a50"), 0.40 + 0.22 * sin(7.0 * a + row))
			if row >= 5:
				hue = hue.lerp(Color("c8a169"), 0.52)
			var id: int = c.point(p, n, hue, CRAFT.BARK)
			if j == 0:
				first = id
		if previous >= 0:
			c.join(previous, first, 32)
		previous = first
	# Overlapping scales follow the outside of the cup.
	for row in 3:
		var y := 0.009 + row * 0.007
		var r := 0.019 + row * 0.0054
		for j in 10:
			var a := TAU * (j + row * 0.5) / 10.0
			var turn := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 1.20)
			var p := Vector3(sin(a) * r, y, cos(a) * r)
			c.oval(p, Vector3(0.0055, 0.0023, 0.0055),
				Color("9a7145").lerp(Color("b38a52"), (j % 3) * 0.20), CRAFT.BARK, turn)
	c.tube([Vector3(-0.008, 0.018, -0.003), Vector3(-0.012, 0.041, -0.004),
		Vector3(-0.028, 0.061, -0.008)], [0.0038, 0.0035, 0.0027], Color("805633"), CRAFT.WOOD, 7)
	c.oval(Vector3(-0.028, 0.061, -0.008), Vector3(0.003, 0.0015, 0.003), Color("ddbd82"), CRAFT.PAPER)
	return _save("marker", c.finish())


static func keepsake_base(code: String) -> ArrayMesh:
	var line := code if BOOK.valid(code) else "0000"
	var key := "keepsake" + line
	if _cache.has(key):
		return _cache[key]
	var c := CRAFT.new()
	# A low, lined leaf pad for the seed case. The rolled edge and four beads
	# preserve the gift's colours in the same order as the seed line.
	c.oval(Vector3(0, 0.003, 0), Vector3(0.068, 0.005, 0.047), LEAF_DARK, CRAFT.PAPER)
	c.oval(Vector3(0, 0.006, 0), Vector3(0.063, 0.004, 0.042), LEAF, CRAFT.PAPER)
	c.loop(Vector3(0, 0.007, 0), Vector3(0.063, 0, 0), Vector3(0, 0, 0.042),
		0.0013, VEIN, CRAFT.PAPER)
	for i in 4:
		var p := Vector3(-0.035 + i * 0.023, 0.010, -0.032)
		c.oval(p, Vector3(0.0035, 0.002, 0.0035), tint(line, i), CRAFT.ENAMEL)
	return _save(key, c.finish())
