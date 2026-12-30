extends RefCounted
## Batched, local-space gatherable meshes. Only a private seeded generator is
## used, so a new patch never changes the world's random sequence.

const CRAFT := preload("res://features/hollow/glen/blooms/case_craft.gd")
const SURFACE := preload("res://features/hollow/glen/blooms/gather.gdshader")
const KINDS := ["moss", "bark", "leaves"]
const SOIL := Color("695039")
const EARTH := Color("92704a")
const MOSS_DARK := Color("566843")
const MOSS := Color("83936c")
const SILVER := Color("bec6a0")
const BARK_DARK := Color("63452e")
const BARK := Color("87613d")
const WOOD := Color("bb915a")
const LEAF_DARK := Color("527238")
const LEAF := Color("829944")
const LEAF_LIGHT := Color("b4bd65")
const VEIN := Color("c6bb76")

static var _material: ShaderMaterial
static var _patches: Dictionary = {}
static var _bundles: Dictionary = {}


static func valid_kind(kind: String) -> bool:
	return kind in KINDS


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SURFACE
	return _material


static func _mound(c: CRAFT, center: Vector3, radius: Vector3, low: Color, high: Color,
		kind: float, phase: float) -> void:
	var previous := -1
	for row in 6:
		var r := maxf(0.0001, float(row) / 5.0)
		var h := sqrt(maxf(0.0, 1.0 - r * r))
		var first := -1
		for j in 16:
			var a := TAU * j / 16.0
			var wobble := 1.0 + 0.075 * sin(a * 5.0 + phase) + 0.045 * sin(a * 9.0 - phase)
			var p := center + Vector3(cos(a) * radius.x * r * wobble,
				radius.y * h * (0.94 + 0.06 * sin(a * 3.0 + phase) * r), sin(a) * radius.z * r * wobble)
			var n := Vector3(cos(a) * r / radius.x, h / radius.y, sin(a) * r / radius.z).normalized()
			var dye := low.lerp(high, clampf(0.12 + 0.67 * h + 0.08 * r * sin(5.0 * a + phase), 0.0, 1.0))
			var id: int = c.point(p, n, dye, kind)
			if j == 0:
				first = id
		if previous >= 0:
			c.join(first, previous, 16)
		previous = first


static func _ground(c: CRAFT, phase: float) -> void:
	_mound(c, Vector3(0, -0.006, 0), Vector3(0.285, 0.026, 0.225), SOIL, EARTH, CRAFT.WOOD, phase)
	for i in 7:
		var a := TAU * i / 7.0 + phase
		var p := Vector3(cos(a) * 0.245, 0.005, sin(a) * 0.186)
		_mound(c, p, Vector3(0.034, 0.015, 0.026), SOIL, EARTH, CRAFT.WOOD, a)


static func _scar(c: CRAFT, kind: String, phase: float) -> void:
	# Loose clods form a low crescent around a dark, turned patch.
	_mound(c, Vector3(0.015, 0.013, 0.0), Vector3(0.17, 0.012, 0.13),
		Color("513b2b"), SOIL, CRAFT.WOOD, phase)
	for i in 8:
		var a := -0.40 + i * 0.43 + phase * 0.10
		var p := Vector3(cos(a) * 0.165, 0.017, sin(a) * 0.124)
		_mound(c, p, Vector3(0.038, 0.017 + 0.007 * sin(i), 0.028), SOIL, EARTH, CRAFT.WOOD, a)
	for i in 6:
		var a := TAU * i / 6.0 + phase
		var end := Vector3(cos(a) * 0.13, 0.025, sin(a) * 0.095)
		var root := Vector3(cos(a) * 0.025, 0.029, sin(a) * 0.019)
		var hue := BARK_DARK if kind == "bark" else Color("b29157")
		c.tube([root, root.lerp(end, 0.42) + Vector3.UP * 0.009, end],
			[0.0030, 0.0021, 0.0005], hue, CRAFT.WOOD, 5)


static func _axis(base: Vector3, tip: Vector3, face: Vector3) -> Array:
	var dir := (tip - base).normalized()
	var side := face.cross(dir).normalized()
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT.slide(dir).normalized()
	return [dir.cross(side).normalized(), side]


static func _blade_point(base: Vector3, tip: Vector3, up: Vector3, side: Vector3,
		width: float, arch: float, bend: float, t: float, a: float) -> Vector3:
	var arc := maxf(0.0, sin(PI * t))
	var w := width * (0.003 + pow(arc, 0.67)) * (1.0 + 0.052 * sin(8.0 * PI * t + bend * 40.0) * arc)
	var s := sin(a)
	return base.lerp(tip, t) + up * arch * arc + side * bend * arc * t + side * w * s \
		+ up * (-0.22 * w * s * s + (0.0005 + 0.045 * w) * cos(a))


static func _blade(c: CRAFT, base: Vector3, tip: Vector3, face: Vector3, width: float, arch: float,
		bend: float, low: Color, high: Color, veins: bool) -> void:
	var axes := _axis(base, tip, face)
	var up: Vector3 = axes[0]
	var side: Vector3 = axes[1]
	var previous := -1
	for row in 14:
		var t := float(row) / 13.0
		var first := -1
		for j in 8:
			var a := TAU * j / 8.0
			var p := _blade_point(base, tip, up, side, width, arch, bend, t, a)
			var along := _blade_point(base, tip, up, side, width, arch, bend, minf(1.0, t + 0.001), a) \
				- _blade_point(base, tip, up, side, width, arch, bend, maxf(0.0, t - 0.001), a)
			var across := _blade_point(base, tip, up, side, width, arch, bend, t, a + 0.001) \
				- _blade_point(base, tip, up, side, width, arch, bend, t, a - 0.001)
			var normal := along.cross(across).normalized()
			var value := clampf(0.23 + 0.40 * t + 0.16 * cos(a) + 0.07 * sin(t * PI), 0.0, 1.0)
			var id: int = c.point(p, normal, low.lerp(high, value), CRAFT.PAPER)
			if j == 0:
				first = id
		if previous >= 0:
			c.join(previous, first, 8)
		previous = first
	var spine := []
	var taper := []
	for i in 11:
		var t := 0.025 + 0.94 * i / 10.0
		spine.append(_blade_point(base, tip, up, side, width, arch, bend, t, 0.0) + up * 0.0005)
		taper.append(lerpf(0.0016, 0.00035, t))
	c.tube(spine, taper, VEIN.lerp(high, 0.22), CRAFT.PAPER, 5)
	if veins:
		for branch in 4:
			var start := 0.16 + branch * 0.16
			for sign_value in [-1.0, 1.0]:
				var path := []
				for j in 5:
					var u := float(j) / 4.0
					var t := start + 0.15 * u
					var a := asin(sign_value * 0.83 * sin(PI * u * 0.5))
					path.append(_blade_point(base, tip, up, side, width, arch, bend, t, a) + up * 0.0004)
				c.tube(path, [0.00075, 0.00065, 0.00055, 0.0004, 0.0002],
					VEIN.lerp(low, 0.28), CRAFT.PAPER, 4)


static func _sprig(c: CRAFT, base: Vector3, direction: Vector3, hue: Color) -> void:
	var top := base + direction
	c.tube([base, base.lerp(top, 0.55) + Vector3.UP * 0.0015, top],
		[0.0011, 0.0008, 0.0003], MOSS, CRAFT.ENAMEL, 4)
	for i in 3:
		var a := TAU * i / 3.0 + direction.x * 80.0
		var start := base.lerp(top, 0.30 + i * 0.19)
		var tip := start + Vector3(cos(a) * 0.005, 0.006, sin(a) * 0.005)
		var side := Vector3(-sin(a), 0.0, cos(a)) * 0.0019
		var mid := start.lerp(tip, 0.54) + Vector3.UP * 0.0009
		c.face(start, mid - side, mid, MOSS, CRAFT.ENAMEL)
		c.face(mid - side, tip, mid, hue, CRAFT.ENAMEL)
		c.face(start, mid, mid + side, hue, CRAFT.ENAMEL)
		c.face(mid, tip, mid + side, hue, CRAFT.ENAMEL)


static func _moss(c: CRAFT, rng: RandomNumberGenerator, partial: bool) -> void:
	var count := 3 if partial else 9
	for i in count:
		var a := i * 2.39996 + rng.randf_range(-0.15, 0.15)
		var reach := sqrt((i + 0.5) / float(count))
		var p := Vector3(cos(a) * 0.205 * reach, 0.014, sin(a) * 0.153 * reach)
		var r := Vector3(rng.randf_range(0.066, 0.097), rng.randf_range(0.041, 0.067),
			rng.randf_range(0.059, 0.085))
		if partial:
			p.x *= 0.55
			p.z *= 0.55
			r *= 0.66
		_mound(c, p, r, MOSS_DARK, SILVER, CRAFT.ENAMEL, a)
		for j in (3 if partial else 7):
			var b := rng.randf_range(0.0, TAU)
			var q := rng.randf_range(0.10, 0.72)
			var start := p + Vector3(cos(b) * r.x * q, r.y * sqrt(1.0 - q * q) * 0.94, sin(b) * r.z * q)
			var dir := Vector3(cos(b) * 0.004, rng.randf_range(0.013, 0.022), sin(b) * 0.004)
			_sprig(c, start, dir, SILVER.lerp(LEAF_LIGHT, rng.randf_range(0.0, 0.22)))


static func _bark_point(t: float, s: float, length: float, width: float, height: float,
		phase: float, bottom: bool) -> Vector3:
	var end := pow(absf(2.0 * t - 1.0), 8.0)
	var x := (t - 0.5) * length + length * 0.024 * sin(s * 13.0 + phase) * end
	var edge := 0.72 + 0.28 * sin(PI * t) + 0.045 * sin(t * 24.0 + phase)
	var z := s * width * 0.5 * edge + 0.012 * sin(PI * t)
	var y := height * (1.0 - 0.78 * s * s) * (0.78 + 0.22 * sin(PI * t))
	y += 0.010 * pow(absf(2.0 * t - 1.0), 3.0) + 0.0024 * sin(18.0 * t + 3.0 * s + phase)
	return Vector3(x, y - (0.009 if bottom else 0.0), z)


static func _bark(c: CRAFT, center: Vector3, turn: float, length: float, width: float,
		height: float, phase: float) -> void:
	var basis := Basis(Vector3.UP, turn)
	var sheets: Array[PackedInt32Array] = []
	for bottom in [false, true]:
		var ids := PackedInt32Array()
		for row in 19:
			var t := float(row) / 18.0
			for j in 9:
				var s := float(j) / 4.0 - 1.0
				var p := _bark_point(t, s, length, width, height, phase, bottom)
				var along := _bark_point(minf(1.0, t + 0.001), s, length, width, height, phase, bottom) \
					- _bark_point(maxf(0.0, t - 0.001), s, length, width, height, phase, bottom)
				var across := _bark_point(t, s + 0.001, length, width, height, phase, bottom) \
					- _bark_point(t, s - 0.001, length, width, height, phase, bottom)
				var normal := across.cross(along).normalized() * (-1.0 if bottom else 1.0)
				var grain := clampf(0.43 + 0.22 * sin(s * 19.0 + 0.7 * sin(t * 7.0 + phase))
					+ 0.13 * sin(s * 38.0 + t * 2.0), 0.0, 1.0)
				var hue := BARK_DARK.lerp(WOOD, grain * (0.62 if bottom else 1.0))
				ids.append(c.point(center + basis * p, basis * normal, hue, CRAFT.WOOD if bottom else CRAFT.BARK))
				if row > 0 and j > 0:
					var k := row * 9 + j
					var a := ids[k - 10]
					var b := ids[k - 9]
					var d := ids[k - 1]
					var e := ids[k]
					if bottom:
						c.triangle(a, d, b)
						c.triangle(b, d, e)
					else:
						c.triangle(a, b, d)
						c.triangle(b, e, d)
		sheets.append(ids)
	# Broken edges expose a warmer inner layer.
	for edge in 4:
		var count := 19 if edge < 2 else 9
		for i in count - 1:
			var a := (i * 9 + (0 if edge == 0 else 8)) if edge < 2 else ((0 if edge == 2 else 18) * 9 + i)
			var b := ((i + 1) * 9 + (0 if edge == 0 else 8)) if edge < 2 else ((0 if edge == 2 else 18) * 9 + i + 1)
			c.triangle(sheets[0][a], sheets[1][a], sheets[0][b])
			c.triangle(sheets[0][b], sheets[1][a], sheets[1][b])
	# Thin splits run with the grain. Small pale lichens sit on the upper bark.
	for j in 5:
		var s := -0.76 + j * 0.37
		var path := []
		for i in 11:
			var t := 0.07 + 0.86 * i / 10.0
			var p := _bark_point(t, s + 0.024 * sin(t * 9.0 + j), length, width, height, phase, false)
			path.append(center + basis * p + Vector3.UP * 0.0007)
		c.tube(path, [0.00115], BARK_DARK, CRAFT.BARK, 4)
	for i in 3:
		var p := _bark_point(0.25 + i * 0.21, -0.33 + 0.29 * i, length, width, height, phase, false)
		_mound(c, center + basis * p, Vector3(0.014, 0.0035, 0.012), MOSS, SILVER, CRAFT.ENAMEL, phase + i)


static func _rooted_leaves(c: CRAFT, rng: RandomNumberGenerator, partial: bool) -> void:
	var count := 4 if partial else 8
	for i in count:
		var a := i * 2.39996 + 0.19
		var dir := Vector3(cos(a), 0.0, sin(a))
		var size := (0.53 if partial else 1.0) * rng.randf_range(0.88, 1.10)
		var root := Vector3(0, 0.017, 0)
		var base := root + dir * 0.060 * size + Vector3.UP * 0.085 * size
		var tip := root + dir * (0.25 + 0.018 * sin(i * 1.7)) * size + Vector3.UP * (0.22 + 0.045 * cos(a)) * size
		c.tube([root, root.lerp(base, 0.55) + Vector3.UP * 0.008, base],
			[0.0045 * size, 0.0037 * size, 0.0022 * size], LEAF_DARK.lerp(LEAF, 0.4), CRAFT.PAPER, 6)
		_blade(c, base, tip, Vector3.UP, 0.066 * size, 0.020 * size, 0.009 * sin(a),
			LEAF_DARK, LEAF_LIGHT.lerp(LEAF, (i % 3) * 0.12), true)


static func patch(kind: String, variant: int) -> Dictionary:
	if not valid_kind(kind):
		return {}
	var key := kind + ":" + str(variant)
	if _patches.has(key):
		return _patches[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = variant ^ (0x51c7 + KINDS.find(kind) * 1031)
	var phase := rng.randf_range(0.0, TAU)
	var ground := CRAFT.new()
	_ground(ground, phase)
	var scar := CRAFT.new()
	_scar(scar, kind, phase)
	var full := CRAFT.new()
	var young := CRAFT.new()
	match kind:
		"moss":
			_moss(full, rng, false)
			_moss(young, rng, true)
		"bark":
			_bark(full, Vector3(0.0, 0.020, -0.015), -0.14, 0.48, 0.22, 0.052, phase)
			_bark(full, Vector3(0.035, 0.036, 0.094), 0.24, 0.31, 0.12, 0.030, phase + 2.0)
			# Regrowth here is a smaller fallen flake with new lichen.
			_bark(young, Vector3(0.0, 0.018, 0.0), 0.12, 0.19, 0.11, 0.027, phase + 1.0)
		"leaves":
			_rooted_leaves(full, rng, false)
			_rooted_leaves(young, rng, true)
	var result := {"ground": ground.finish(), "scar": scar.finish(),
		"full": full.finish(), "young": young.finish()}
	if _patches.size() >= 24:
		_patches.erase(_patches.keys()[0])
	_patches[key] = result
	return result


static func _leaf_bundle(c: CRAFT) -> void:
	# Long willow leaves and two rounded ones. A little light slips between
	# the curling tips, even when they hide everything but Chibi's boots.
	var tips: Array[Vector3] = [Vector3(-.48, .35, .11), Vector3(-.442, .68, .20),
		Vector3(-.29, .848, .19), Vector3(-.064, .897, .275), Vector3(.18, .88, .11),
		Vector3(.38, .64, .17), Vector3(.49, .42, .27), Vector3(-.34, .24, .34),
		Vector3(.29, .33, .39),Vector3(-.075,.55,.41)]
	for i in tips.size():
		var tip := tips[i]
		var base := Vector3(tip.x*.13,-.068+.017*(i%4),.018+i*.003)
		var cut := Vector3((i-4)*.007,-.237+.035*sin(i*2.3),.012+i*.004)
		c.tube([cut,cut.lerp(base,.55)+Vector3(.0,.0,.008),base],
			[.0055,.0052,.0042], LEAF_DARK.lerp(LEAF, .46), CRAFT.PAPER, 6)
		var width := .122+.021*sin(i*1.8)+(.032 if i >= 7 else .0)
		var face := Vector3(.61*signf(tip.x)*absf(sin(i)),.0,1.0)
		var tip_hue := LEAF_LIGHT.lerp(LEAF,(i%3)*.20)
		if i in [0,2,6]:
			tip_hue = Color("e9af54") if i == 2 else Color("c5c15c")
		var hue := LEAF_DARK.lerp(Color("397745"),.15+.59*absf(sin(i*1.13)))
		_blade(c,base,tip,face,width,.044+.031*absf(cos(i*1.59)),.058*sin(i*2.1),hue,tip_hue,true)
	# A tied grass cord follows the palm contacts. The knot is visible to a
	# friend walking towards the player and in the close-up of the lift.
	var gold := Color("dcaa5e")
	for i in 3:
		c.loop(Vector3(0,-.067+i*.009,.03),Vector3(.072,0,0),Vector3(0,0,.046),
			.0043,gold.lerp(Color("aa693e"),.28*i),CRAFT.PAPER)
	var knot := Vector3(.006,-.056,.084)
	c.oval(knot,Vector3(.017,.014,.011),Color("e0bb6b"),CRAFT.PAPER)
	for side in [-1.0,1.0]:
		var loop := []
		for j in 17:
			var t := TAU*j/16.0
			loop.append(knot+Vector3(side*.035*(1.0-cos(t)),.018*sin(t)-.013*cos(t)+.013,.008*sin(t)))
		c.tube(loop,[.0032],gold,CRAFT.PAPER,5)
		c.tube([knot,knot+Vector3(side*.034,-.042,.021),knot+Vector3(side*.061,-.082,.035)],
			[.004,.003,.0016],gold,CRAFT.PAPER,5)


static func bundle(kind: String) -> ArrayMesh:
	if not valid_kind(kind):
		return null
	if _bundles.has(kind):
		return _bundles[kind]
	var c := CRAFT.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1049
	match kind:
		"moss":
			_moss(c, rng, false)
			# Exposed little root fibres make this an uprooted clump.
			for i in 7:
				var a := TAU * i / 7.0
				c.tube([Vector3(cos(a) * 0.07, 0.02, sin(a) * 0.05),
					Vector3(cos(a) * 0.11, 0.006, sin(a) * 0.09),
					Vector3(cos(a) * 0.15, 0.004, sin(a) * 0.12)],
					[0.0022, 0.0014, 0.0004], EARTH, CRAFT.WOOD, 4)
		"bark":
			_bark(c, Vector3(0, 0.015, 0), -0.16, 0.39, 0.17, 0.048, 1.3)
			_bark(c, Vector3(0.01, 0.035, 0.05), 0.18, 0.27, 0.10, 0.025, 2.2)
		"leaves":
			_leaf_bundle(c)
	var mesh := c.finish()
	_bundles[kind] = mesh
	return mesh
