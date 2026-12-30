extends RefCounted
## Low woodland growth in the glen. All pieces join the existing sculpt
## surfaces, so the field gets detail without additional nodes or draw calls.

const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const GROWTH := preload("res://features/hollow/glen/land/bank_growth.gd")

const BEDS := [Vector2(37.5, -33.0), Vector2(40.5, -33.0), Vector2(43.5, -33.0),
	Vector2(37.5, -37.8), Vector2(40.5, -37.8), Vector2(43.5, -37.8)]
const MARKS := [Vector2(35.5, -32.1), Vector2(36.0, -39.8), Vector2(46.2, -35.4),
	Vector2(42.0, -40.8), Vector2(42.0, -30.0),Vector2(37.86,-41.74),Vector2(46.43,-30.78),
	Vector2(47.45,-33.28),Vector2(35.45,-37.72),Vector2(39.12,-30.29)]

## Leave the walk, planting circles and interaction positions clear.
static func _clear(p: Vector2, reach: float) -> bool:
	if p.x < 34.55 + reach or p.x > 48.45 - reach or p.y < -42.95 + reach or p.y > -29.05 - reach:
		return false
	if absf(p.y + 35.4) < 1.04 + reach:
		return false
	for bed: Vector2 in BEDS:
		if p.distance_to(bed) < 1.15 + reach:
			return false
	for mark: Vector2 in MARKS:
		if p.distance_to(mark) < 0.87 + reach:
			return false
	return true

static func _at(p: Vector2, lift := 0.0) -> Vector3:
	return Vector3(p.x, GROUND.render_height(p.x, p.y) + lift, p.y)

## A light, folded three-leaf plant for the smaller patches.
static func _clover(s: SCULPT, root: Vector3, size: float, turn: float, tint: Color) -> void:
	var lean := Vector3(cos(turn), 0.0, sin(turn))
	var joint := root + lean * size * 0.16 + Vector3.UP * size * 0.72
	s.tube(s.herbs, [root, root.lerp(joint, 0.52) - lean * size * 0.07, joint],
		[size * 0.035, size * 0.025, size * 0.015], tint.darkened(0.25), 5, 2)
	for j in 3:
		var a := turn + TAU * float(j) / 3.0
		var dir := Vector3(cos(a), 0.10 * sin(a * 1.7), sin(a)) * size * 0.59
		s.heart(joint, dir, size * 0.33, size * 0.13, tint.lightened(float(j) * 0.018), 12)

static func build(s: SCULPT) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 719253
	var shade := Color("64852e").srgb_to_linear()
	var clover := Color("8fab38").srgb_to_linear()
	var young := Color("b2c557").srgb_to_linear()
	# Alternating sizes keep the islands in small groups rather than a border.
	# The narrow pieces between beds are deliberately much lower.
	var patches: Array[Vector2] = [
		Vector2(35.3, -30.0), Vector2(37.5, -30.15), Vector2(39.6, -30.1),
		Vector2(43.7, -29.95), Vector2(45.8, -30.15), Vector2(47.55, -31.1),
		Vector2(35.25, -41.85), Vector2(37.65, -41.7), Vector2(39.6, -41.9),
		Vector2(42.5, -42.15), Vector2(44.75, -41.8), Vector2(47.3, -41.0),
		Vector2(39.0, -32.6), Vector2(42.0, -32.6), Vector2(45.0, -32.6),
		Vector2(39.0, -38.2), Vector2(42.0, -38.2), Vector2(45.0, -38.2),
	]
	for i in patches.size():
		var p := patches[i]
		var narrow := i >= 12
		var radius := Vector2(0.29, 0.40) if narrow else Vector2(rng.randf_range(0.43, 0.64), rng.randf_range(0.32, 0.44))
		var height := rng.randf_range(0.09, 0.15) if narrow else rng.randf_range(0.14, 0.23)
		if not _clear(p, maxf(radius.x, radius.y)):
			continue
		GROWTH.moss(s, p, radius, height, float(i) * 2.1)
		# Shoots emerge from the cushion, with their darker bases below its rim.
		for j in 7:
			var a := float(j) * 2.39996 + float(i)
			var r := rng.randf_range(0.08, 0.77)
			var q := p + Vector2(cos(a), sin(a)) * radius * r
			var lift := maxf(0.0, height * pow(1.0 - r * r, 0.72) - 0.035)
			s.tuft(_at(q, lift - 0.015), rng.randf_range(0.065, 0.145), a,
				shade.lerp(young, rng.randf_range(0.27, 0.72)))
		for j in 2:
			var a := float(i) * 1.7 + float(j) * 2.5
			var q := p + Vector2(cos(a), sin(a)) * (0.10 if narrow else 0.17)
			var size := rng.randf_range(0.26, 0.37) if narrow else rng.randf_range(0.36, 0.54)
			if _clear(q, size * 0.35):
				_clover(s, _at(q, height * 0.55 - 0.025), size, a, clover.lerp(young, rng.randf_range(0.0, 0.42)))
		# A few families of mushrooms, set on the outer side of the pads.
		if not narrow and i % 2 == 0:
			for j in 3:
				var a := float(i) + float(j) * 1.3
				var q := p + Vector2(cos(a), sin(a)) * (0.20 + 0.11 * float(j))
				var size: float = [0.27, 0.17, 0.21][j]
				if _clear(q, size * 0.35):
					s.mushroom(_at(q, 0.015), size, a)
	# Short fans follow the sheltered sides of the beds. A few rounded leaves
	# lie flat beneath them, keeping the ground readable at walking height.
	for bed: Vector2 in BEDS:
		var inward := -1.0 if bed.y > -35.4 else 1.0
		for side: float in [-1.0, 1.0]:
			var centre := bed + Vector2(side * 0.75, inward * 1.17)
			for j in 6:
				var a := float(j) * 2.39996 + bed.x
				var q := centre + Vector2(cos(a), sin(a)) * (0.035 + 0.033 * float(j))
				if _clear(q, 0.055):
					s.tuft(_at(q, -0.01), rng.randf_range(0.07, 0.14), a, shade.lerp(young, rng.randf_range(0.15, 0.56)))
			if _clear(centre, 0.12):
				var root := _at(centre, 0.008)
				var direction := Vector3(side * 0.13, 0.035, inward * 0.08)
				s.leaflet(root, direction, 0.035, clover)
				s.leaflet(root, -direction + Vector3.UP * 0.06, 0.027, shade.lerp(clover, 0.6))
	_trunk_growth(s, shade, clover, young)
	# Arched, pointed leaves stand between the tree roots and the short moss.
	# These clumps sit outside the playable field and the garden entrance.
	var rosettes: Array[Vector2] = [Vector2(34.7, -28.2), Vector2(38.1, -28.0),
		Vector2(35.6, -44.2), Vector2(39.0, -44.4), Vector2(48.6, -28.8), Vector2(50.5, -29.2)]
	for i in rosettes.size():
		_rosette(s, _at(rosettes[i], -0.018), 0.43 + 0.09 * sin(float(i) * 2.3),
			float(i) * 2.39996, shade.lerp(young, 0.48))

## A fan of folded leaves. UVs follow the midrib for the shared leaf shader.
static func _rosette(s: SCULPT, at: Vector3, size: float, turn: float, tint: Color) -> void:
	for j in 7:
		var a := turn + float(j) * 2.39996
		var forward := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3.UP.cross(forward)
		var reach := size * (0.77 + 0.23 * sin(a * 1.8))
		var previous := -1
		for k in 6:
			var t := float(k) / 5.0
			var width := reach * 0.20 * pow(maxf(0.001, sin(t * PI)), 0.75)
			var centre := at + forward * reach * (0.12 * t + 0.88 * t * t) + \
				Vector3.UP * reach * (1.55 * t - 0.77 * t * t)
			var start := s.foliage.count
			s.foliage.vertex(centre - side * width - Vector3.UP * width * 0.24, Vector2(-1.0, t), tint)
			s.foliage.vertex(centre + Vector3.UP * width * 0.18, Vector2(0.0, t), tint.lightened(0.07))
			s.foliage.vertex(centre + side * width - Vector3.UP * width * 0.24, Vector2(1.0, t), tint)
			if previous >= 0:
				s.foliage.quad(previous, start, start + 1, previous + 1)
				s.foliage.quad(previous + 1, start + 1, start + 2, previous + 2)
			previous = start

## Small runners rise from the turf and cling to the near sides of the trees.
static func _trunk_growth(s: SCULPT, shade: Color, green: Color, young: Color) -> void:
	var trees: Array[Vector4] = [Vector4(36.5, -26.9, 0.91, -1.57),
		Vector4(37.2, -45.5, 1.13, 1.57), Vector4(49.9, -27.7, 1.08, -2.05)]
	for tree: Vector4 in trees:
		for side in 2:
			var base_angle := tree.w + (float(side) - 0.5) * 0.82
			var points: Array[Vector3] = []
			for j in 5:
				var t := float(j) / 4.0
				var a := base_angle + 0.23 * sin(t * 3.8 + float(side))
				var radius := tree.z * (1.48 - 0.14 * t)
				var p := Vector2(tree.x + cos(a) * radius, tree.y + sin(a) * radius)
				var at := _at(p, t * 0.98 - 0.035)
				points.append(at)
				if j > 0:
					_clover(s, at, 0.26 + 0.08 * sin(float(j) * 1.7 + base_angle), a + float(j),
						green.lerp(young, 0.16 + 0.12 * sin(a)))
			s.tube(s.herbs, points, [0.024, 0.020, 0.016, 0.012, 0.006], shade, 5, 3)
