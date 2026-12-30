extends RefCounted
## Three rooted dye plants. The detached sprig uses exactly the same cut frame
## as the rooted branch. All surfaces are batched and shared across instances.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const SURFACE := preload("res://features/hollow/glen/blooms/dye_botany.gdshader")
const KINDS := ["bilberry", "marigold", "lilac"]
const CUT := Vector3(0.0, 0.080, 0.065)
const ROOT := Vector3(0.0, -0.025, 0.0)
const BARK := Color("69543a")
const STEM := Color("788742")
const LEAF := Color("63883d")
const LEAF_LIGHT := Color("b3c75d")
const BERRY := Color("485a9e")
const BERRY_DUST := Color("93a4cd")
const ORANGE := Color("c45d24")
const GOLD := Color("f5bd4c")
const VIOLET := Color("a47ac0")
const LILAC_LIGHT := Color("e1c6eb")
const OVAL := 0
const LOBED := 1
const CORDATE := 2

static var _cache: Dictionary = {}
static var _surface: ShaderMaterial


static func valid_kind(kind: String) -> bool:
	return kind in KINDS


static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SURFACE
	return mat


static func _colour(c: Color, tissue: float) -> Color:
	var linear := c.srgb_to_linear()
	return Color(linear.r, linear.g, linear.b, tissue)


static func _stem(s: SCULPT, path: Array, widths: Array, tint: Color) -> void:
	s.tube(s.herbs, path, widths, _colour(tint, 1.0), 6, 3, 0.045)


## Sample the same Catmull-Rom path used by sculpt.tube. Leaves and forks
## attach to the curved branch rather than to a straight chord through it.
static func _along(path: Array, t: float) -> Vector3:
	var q := clampf(t, 0.0, 1.0) * float(path.size() - 1)
	var i := mini(int(q), path.size() - 2)
	var a: Vector3 = path[i]
	var b: Vector3 = path[i + 1]
	var before: Vector3 = path[maxi(0, i - 1)]
	var after: Vector3 = path[mini(path.size() - 1, i + 2)]
	return a.cubic_interpolate(b, before, after, q - float(i))


static func _outward(tip: Vector3) -> Vector3:
	var d := Vector3(tip.x, 0.0, tip.z).normalized()
	return d if d.length_squared() > 0.1 else Vector3.BACK


static func _arch(base: Vector3, tip: Vector3, outward: Vector3) -> Array:
	# The bend crosses the branch's radial direction, so its curve remains
	# visible from the path. The ends and the cut frame stay fixed.
	var d := outward.normalized()
	var sideways := Vector3.UP.cross(d).normalized()
	var towards_centre := -1.0 if tip.x > base.x else 1.0
	var bow := sideways * 0.042 + Vector3.RIGHT * towards_centre * 0.062 + d * 0.019
	return [base, base.lerp(tip, 0.28) + bow + Vector3.UP * 0.014,
		base.lerp(tip, 0.67) + bow * 0.65 + Vector3.UP * 0.012, tip]


## A plump folded leaflet, with a raised midrib and a closed underside.
## Broad cordate leaves face some of the light from the path. Marigold's
## finely cut leaflets have gently scalloped margins instead.
static func _leaf(s: SCULPT, root: Vector3, reach: Vector3, width: float, tint: Color,
		shape := OVAL) -> void:
	var axis := reach.normalized()
	var up := (Vector3.UP * 0.62 + Vector3.BACK * 0.92).slide(axis).normalized()
	if up.length_squared() < 0.1:
		up = Vector3.RIGHT.slide(axis).normalized()
	var side := axis.cross(up).normalized()
	var xs: Array = [-1.0, -0.48, 0.0, 0.48, 1.0, 0.0]
	var ys: Array = [0.0, 0.08, 0.23, 0.08, 0.0, -0.14]
	var last := -1
	for row in 7:
		var t := float(row) / 6.0
		var profile := sin(PI * pow(t, 0.70 if shape == CORDATE else 1.0))
		var w := width * (0.012 + pow(maxf(0.0, profile), 0.72))
		if shape == LOBED:
			w *= 0.80 + 0.20 * cos(t * PI * 6.0)
		var centre := root + reach * t + up * width * 0.38 * sin(PI * t)
		var start: int = s.herbs.count
		for k in 6:
			var x: float = xs[k]
			var p := centre + side * x * w + up * float(ys[k]) * w
			var c := tint.lerp(LEAF_LIGHT, 0.10 * t + (0.11 if k == 2 else 0.0))
			s.herbs.vertex(p, Vector2(x, t), _colour(c, 0.75))
		if last >= 0:
			for k in 6:
				var n := (k + 1) % 6
				s.herbs.quad(last + k, last + n, start + n, start + k)
		last = start


static func _berry(s: SCULPT, centre: Vector3, radius: float, phase: float) -> void:
	var last := -1
	var ripe := BERRY.lerp(Color("705b96"), 0.18 * (0.5 + 0.5 * sin(phase * 2.1)))
	for row in 7:
		var t := float(row) / 6.0
		var a := PI * t
		var r := radius * maxf(0.012, sin(a)) * (0.93 + 0.10 * t)
		var start: int = s.herbs.count
		for k in 10:
			var u := TAU * float(k) / 10.0
			var p := centre + Vector3(cos(u) * r, -cos(a) * radius * 0.91, sin(u) * r)
			var dust := clampf(0.16 + 0.48 * t + 0.10 * sin(u * 3.0 + phase), 0.0, 1.0)
			s.herbs.vertex(p, Vector2(float(k) / 10.0, t), _colour(ripe.lerp(BERRY_DUST, dust), 0.25))
		if last >= 0:
			for k in 10:
				var n := (k + 1) % 10
				s.herbs.quad(last + k, last + n, start + n, start + k)
		last = start
	# A dark inset and five raised calyx lobes identify the fruit at close range.
	var crown := centre + Vector3.UP * radius * 0.86
	var middle: int = s.herbs.vertex(crown, Vector2.ZERO, _colour(Color("35406d"), 0.25))
	var rim: int = s.herbs.count
	for k in 10:
		var a := phase + TAU * float(k) / 10.0
		var r := radius * (0.54 if k % 2 == 0 else 0.23)
		var y := radius * (0.20 if k % 2 == 0 else 0.04)
		s.herbs.vertex(crown + Vector3(cos(a) * r, y, sin(a) * r), Vector2.ZERO,
			_colour(Color("7086ae"), 0.25))
	for k in 10:
		s.herbs.tri(middle, rim + k, rim + (k + 1) % 10)


static func _bilberry(s: SCULPT, base: Vector3, tip: Vector3, phase: float) -> void:
	var outward := _outward(tip - base)
	var side := Vector3.UP.cross(outward).normalized()
	var path := _arch(base, tip, outward)
	_stem(s, path, [0.013, 0.010, 0.006, 0.0038], BARK.lerp(STEM, 0.38))
	# Alternating, overlapping leaves run up the whole crooked branch.
	for j in 5:
		var t := 0.11 + float(j) * 0.155
		var root := _along(path, t)
		var sign_value := -1.0 if j % 2 == 0 else 1.0
		var reach := side * sign_value * (0.061 + 0.010 * sin(phase + j)) \
			+ outward * 0.032 + Vector3.UP * 0.021 + Vector3.BACK * 0.006
		_leaf(s, root, reach, 0.034, LEAF.lerp(LEAF_LIGHT, 0.035 * float(j)))
	var fork_root := _along(path, 0.50)
	var fork_tip := tip + side * (0.060 if sin(phase) > 0.0 else -0.060) - Vector3.UP * 0.060
	var fork: Array = [fork_root, fork_root.lerp(fork_tip, 0.54) + outward * 0.012, fork_tip]
	_stem(s, fork, [0.005, 0.0032, 0.0017], STEM)
	for j in 2:
		var root := _along(fork, 0.32 + 0.30 * float(j))
		var reach := side * (0.051 if j == 0 else -0.051) + outward * 0.029 + Vector3.UP * 0.018
		_leaf(s, root, reach, 0.025, LEAF)
	for group in 2:
		var attach: Vector3 = tip if group == 0 else fork_tip
		for j in 2:
			var a := phase + float(j) * 2.25 + float(group) * 0.7
			var at := attach + side * cos(a) * 0.018 + outward * sin(a) * 0.012 - Vector3.UP * 0.010
			_stem(s, [attach, at + Vector3.UP * 0.006], [0.0025, 0.0016], STEM)
			_berry(s, at, 0.019 + 0.002 * cos(a), a)


## Rounded, fluted petals with a thick turned edge, not flat radial cards.
static func _ray(s: SCULPT, root: Vector3, radial: Vector3, face: Vector3,
		length: float, width: float, lift: float, phase: float) -> void:
	var side := face.cross(radial).normalized()
	var last := -1
	var widths: Array = [0.055, 0.68, 1.0, 0.92, 0.20]
	for row in 5:
		var t := float(row) / 4.0
		var w: float = width * float(widths[row])
		var centre := root + radial * length * t + face * (lift * t * t + length * 0.10 * sin(PI * t))
		centre += side * width * 0.10 * sin(phase + t * 3.0) * t
		var start: int = s.herbs.count
		for k in 6:
			var a := TAU * float(k) / 6.0
			var x := cos(a)
			var lip := 0.20 * sin(a) + 0.16 * pow(absf(x), 3.0)
			var p := centre + side * x * w + face * lip * w
			var c := ORANGE.lerp(GOLD, 0.12 + 0.76 * t)
			s.herbs.vertex(p, Vector2(x, t), _colour(c, 0.50))
		if last >= 0:
			for k in 6:
				var n := (k + 1) % 6
				s.herbs.quad(last + k, last + n, start + n, start + k)
		last = start


static func _oval(s: SCULPT, centre: Vector3, radii: Vector3, tint: Color, tissue: float) -> void:
	var last := -1
	for row in 6:
		var phi := 0.005 + (PI - 0.010) * float(row) / 5.0
		var start: int = s.herbs.count
		for j in 10:
			var a := TAU * float(j) / 10.0
			var p := Vector3(cos(a) * sin(phi), cos(phi), sin(a) * sin(phi)) * radii
			s.herbs.vertex(centre + p, Vector2(float(j) / 10.0, float(row) / 5.0), _colour(tint, tissue))
		if last >= 0:
			for j in 10:
				var n := (j + 1) % 10
				s.herbs.quad(last + j, last + n, start + n, start + j)
		last = start


static func _marigold_head(s: SCULPT, at: Vector3, face: Vector3, phase: float) -> void:
	var side := face.cross(Vector3.RIGHT).normalized()
	var across := face.cross(side).normalized()
	_oval(s, at - face * 0.011, Vector3(0.026, 0.017, 0.026), LEAF, 0.75)
	for tier in 3:
		var count: int = [12, 9, 6][tier]
		var length: float = [0.070, 0.052, 0.033][tier]
		for j in count:
			var a := phase + TAU * float(j) / count + float(tier) * 0.37
			var d := side * cos(a) + across * sin(a)
			var root := at + face * (0.006 * tier) + d * 0.004
			_ray(s, root, d, face, length * (0.97 + 0.07 * sin(a * 3.0)),
				0.012 + 0.001 * (2 - tier), 0.012 + float(tier) * 0.010, a)


## A compound leaf with three pairs of deeply cut leaflets and a terminal tip.
static func _pinnate(s: SCULPT, root: Vector3, reach: Vector3, phase: float, short := false) -> void:
	# Leaflets spread in a slightly upright plane, where their cut edges can
	# be seen from the path as well as from above.
	var side := reach.normalized().cross(Vector3.UP * 0.62 + Vector3.BACK * 0.78).normalized()
	if side.length_squared() < 0.1:
		side = Vector3.UP.cross(reach).normalized()
	var path: Array = [root, root + reach * 0.54 + Vector3.UP * 0.010, root + reach]
	_stem(s, path, [0.0028, 0.0018, 0.0007], STEM)
	var pairs := 2 if short else 3
	for pair in pairs:
		var t := 0.24 + float(pair) * (0.31 if short else 0.22)
		var at := _along(path, t)
		for sign_value: float in [-1.0, 1.0]:
			var leaf := side * sign_value * (0.051 - 0.005 * pair) + reach.normalized() * 0.024 \
				+ Vector3.UP * (0.008 + 0.002 * sin(phase + pair))
			_leaf(s, at, leaf, 0.0175 - 0.001 * pair, LEAF.lerp(LEAF_LIGHT, 0.10), LOBED)
	_leaf(s, _along(path, 0.86), reach.normalized() * 0.049, 0.016, LEAF, LOBED)


static func _marigold(s: SCULPT, base: Vector3, tip: Vector3, phase: float) -> void:
	var outward := _outward(tip - base)
	var path := _arch(base, tip, outward * 0.65)
	_stem(s, path, [0.013, 0.010, 0.006, 0.004], STEM)
	var fan_side := Vector3.RIGHT.rotated(Vector3.UP, 0.45 * sin(phase + 0.6))
	for j in 2:
		var root := _along(path, 0.17 + 0.26 * float(j))
		var sign_value := -1.0 if j == 0 else 1.0
		var reach := fan_side * sign_value * 0.125 + outward * 0.035 + Vector3.UP * 0.043
		_pinnate(s, root, reach, phase + float(j))
	_marigold_head(s, tip, (Vector3.UP + Vector3.BACK * 0.52 + outward * 0.25).normalized(), phase)


## A little four-lobed tube. A turned lip closes the rounded corolla.
static func _floret(s: SCULPT, at: Vector3, face: Vector3, radius: float, phase: float, tint: Color) -> void:
	var side := face.cross(Vector3.RIGHT).normalized()
	if side.length_squared() < 0.1:
		side = face.cross(Vector3.BACK).normalized()
	var across := face.cross(side).normalized()
	var last := -1
	var radii: Array = [0.20, 0.60, 1.0, 0.94]
	var heights: Array = [-0.58, -0.03, 0.20, 0.12]
	for row in 4:
		var t := float(row) / 3.0
		var start: int = s.herbs.count
		for j in 12:
			var a := phase + TAU * float(j) / 12.0
			var lobe := 0.78 + 0.22 * cos(4.0 * (a - phase))
			var r: float = radius * float(radii[row]) * lerpf(1.0, lobe, t)
			var p := at + (side * cos(a) + across * sin(a)) * r + face * radius * float(heights[row])
			var c := tint.lerp(LILAC_LIGHT, t * 0.40)
			s.herbs.vertex(p, Vector2(float(j) / 12.0, t), _colour(c, 0.50))
		if last >= 0:
			for j in 12:
				var n := (j + 1) % 12
				s.herbs.quad(last + j, last + n, start + n, start + j)
		last = start
	var middle: int = s.herbs.vertex(at - face * radius * 0.26, Vector2.ZERO, _colour(Color("d2a86c"), 0.50))
	var rim: int = s.herbs.count
	for j in 5:
		var a := TAU * float(j) / 5.0
		s.herbs.vertex(at + (side * cos(a) + across * sin(a)) * radius * 0.22, Vector2.ZERO,
			_colour(Color("ddba80"), 0.50))
	for j in 5:
		s.herbs.tri(middle, rim + j, rim + (j + 1) % 5)


static func _lilac(s: SCULPT, base: Vector3, tip: Vector3, phase: float) -> void:
	var outward := _outward(tip - base)
	var path := _arch(base, tip, outward)
	_stem(s, path, [0.015, 0.011, 0.007, 0.0028], BARK)
	# The lowest pair opens toward the path. Successive pairs turn a little,
	# making the broad heart faces visible around the woody stems.
	for pair in 3:
		var root := _along(path, 0.10 + float(pair) * 0.17)
		var leaf_side := Vector3.RIGHT.rotated(Vector3.UP, 0.55 * sin(phase + float(pair) * 1.4))
		for sign_value: float in [-1.0, 1.0]:
			var reach := leaf_side * sign_value * (0.108 - 0.009 * pair) + outward * 0.035 \
				+ Vector3.UP * (0.019 + 0.006 * pair)
			_leaf(s, root, reach, 0.047 - 0.003 * pair, LEAF.lerp(LEAF_LIGHT, 0.08 + 0.035 * pair), CORDATE)
	# A softly coloured core sits behind, and joins, the overlapping florets.
	_oval(s, tip - Vector3.UP * 0.084, Vector3(0.032, 0.076, 0.032), VIOLET, 0.50)
	var counts: Array = [6, 6, 5, 4, 2, 1]
	for tier in 6:
		var t := float(tier) / 5.0
		var stem_at := tip - Vector3.UP * (0.160 * (1.0 - t))
		var count: int = counts[tier]
		for j in count:
			var a := phase + TAU * float(j) / count + float(tier) * 1.37
			var d := Vector3(cos(a), 0.0, sin(a))
			var radius := 0.040 * pow(1.0 - t, 0.65) + 0.006
			var at := stem_at + d * radius + Vector3.UP * (0.003 * sin(a * 2.0))
			# Short side stems support the outer lower tiers.
			if j == 0 and tier < 4:
				_stem(s, [stem_at, at], [0.0020, 0.0011], STEM)
			var face := (d * 0.80 + Vector3.UP * 0.50 + Vector3.BACK * 0.22).normalized()
			_floret(s, at, face, 0.018 + 0.003 * (1.0 - t), a, VIOLET.lerp(LILAC_LIGHT, t * 0.12))


static func _ground(s: SCULPT, phase: float) -> void:
	var last := -1
	for row in 5:
		var r := maxf(0.001, float(row) / 4.0)
		var start: int = s.herbs.count
		for j in 16:
			var a := TAU * float(j) / 16.0
			var wobble := 1.0 + 0.15 * sin(a * 3.0 + phase) + 0.08 * sin(a * 5.0)
			var p := Vector3(cos(a) * 0.15 * r * wobble, -0.026 + 0.039 * (1.0 - r * r),
				sin(a) * 0.13 * r * wobble)
			var c := Color("535836").lerp(Color("80864a"), (1.0 - r) * 0.62)
			s.herbs.vertex(p, Vector2(r, a), _colour(c, 0.0))
		if last >= 0:
			for j in 16:
				var n := (j + 1) % 16
				s.herbs.quad(last + j, start + j, start + n, last + n)
		last = start


static func _branch(s: SCULPT, kind: String, base: Vector3, tip: Vector3, phase: float) -> void:
	match kind:
		"bilberry": _bilberry(s, base, tip, phase)
		"marigold": _marigold(s, base, tip, phase)
		"lilac": _lilac(s, base, tip, phase)


## The picked branch is in cut space. The rooted mesh retains its short stump.
static func assets(kind: String) -> Dictionary:
	if not valid_kind(kind):
		return {}
	if _cache.has(kind):
		return _cache[kind]
	if _surface == null:
		_surface = material()
	var rooted := SCULPT.new()
	_ground(rooted, float(KINDS.find(kind)) * 1.7)
	_stem(rooted, [ROOT, ROOT.lerp(CUT, 0.55) + Vector3.UP * 0.012, CUT],
		[0.017, 0.014, 0.010], BARK)
	if kind == "marigold":
		# Small basal fans grow above the root collar and fill the bare space
		# below the flowering stems. Their tips stay within the existing crown.
		for j in 3:
			var a := 0.36 + TAU * float(j) / 3.0
			var d := Vector3(cos(a), 0.0, sin(a))
			_pinnate(rooted, d * 0.008 + Vector3.UP * 0.005,
				d * 0.135 + Vector3.UP * (0.080 + 0.012 * sin(a)), a, true)
	else:
		for j in 3:
			var a := 0.58 + TAU * float(j) / 3.0
			var d := Vector3(cos(a), 0.0, sin(a))
			var shape := CORDATE if kind == "lilac" else OVAL
			_leaf(rooted, d * 0.007 + Vector3.UP * 0.004,
				d * 0.091 + Vector3.UP * (0.050 + 0.008 * sin(a)),
				0.036 if kind == "lilac" else 0.027, LEAF, shape)
	var tips: Array = []
	var picked_tip := Vector3.ZERO
	match kind:
		"bilberry":
			tips = [Vector3(-0.21, 0.44, -0.10), Vector3(0.12, 0.55, -0.14),
				Vector3(-0.12, 0.52, -0.04), Vector3(0.22, 0.39, -0.04), Vector3(-0.20, 0.36, 0.10)]
			picked_tip = Vector3(0.065, 0.49, 0.22)
		"marigold":
			tips = [Vector3(-0.19, 0.42, -0.09), Vector3(0.14, 0.50, -0.12),
				Vector3(-0.07, 0.55, -0.08), Vector3(0.20, 0.35, 0.08)]
			picked_tip = Vector3(-0.045, 0.46, 0.20)
		"lilac":
			tips = [Vector3(-0.18, 0.57, -0.06), Vector3(0.15, 0.65, -0.11),
				Vector3(-0.035, 0.72, -0.14), Vector3(0.21, 0.53, 0.04)]
			picked_tip = Vector3(-0.055, 0.65, 0.19)
	for j in tips.size():
		var base := ROOT + Vector3(0.014 * cos(float(j) * 2.4), 0.0, 0.012 * sin(float(j) * 2.4))
		_branch(rooted, kind, base, tips[j], float(j) * 1.73)
	var picked := SCULPT.new()
	_branch(picked, kind, Vector3.ZERO, picked_tip - CUT, 1.12)
	var result := {"root": rooted.herbs.finish(_surface), "sprig": picked.herbs.finish(_surface)}
	_cache[kind] = result
	return result
