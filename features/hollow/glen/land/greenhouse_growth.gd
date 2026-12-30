extends RefCounted
## Rolled clover leaflets for the glen. Geometry is batched in the same
## surfaces as the existing roots and herbs. The small and large plants share
## a silhouette, with fewer edge samples on the small plants.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")

static func umbrella(s: SCULPT, at: Vector3, size: float, turn: float, tint: Color) -> void:
	var bend := Vector3(cos(turn), 0.0, sin(turn))
	var joint := at + bend * size * 0.32 + Vector3.UP * size * 1.63
	var arc := at + bend * size * 0.04 + Vector3.UP * size * 0.91
	# The path on the ridge looks directly across these roofs. They are
	# silhouetted against the clearing, at the player's eye height.
	var ridge := at.x > 56.5 and at.x < 70.0 and at.z > -49.0 and at.z < -24.0
	s.tube(s.herbs, [at, arc, joint], [size * 0.045, size * 0.035, size * 0.020],
		tint.darkened(0.28), 10 if ridge else 7, 6 if ridge else 4)
	# More samples around the closest roofs, fewer on the distant slopes.
	var sides := 12
	if ridge:
		sides = 40
	elif at.x < 68.0 and at.z > -49.0 and at.z < -24.0:
		sides = 20 if size >= 2.2 and at.x < 48.5 else 16
	for i in 3:
		var a := turn + TAU * float(i) / 3.0
		var axis := Vector3(cos(a), 0.08 + 0.08 * sin(a * 2.0), sin(a)) * size * 0.88
		_heart(s, joint, axis, size * 0.53, size * 0.16, tint.lightened(0.025 * i), sides)

static func clover(s: SCULPT, at: Vector3, size: float, turn: float, tint: Color) -> void:
	var joint := at + Vector3(0.13 * size * cos(turn), 0.70 * size, 0.13 * size * sin(turn))
	s.tube(s.herbs, [at, at.lerp(joint, 0.56) + Vector3.RIGHT * size * 0.08, joint],
		[size * 0.036, size * 0.026, size * 0.019], tint.darkened(0.24), 5, 2)
	for i in 3:
		var a := turn + TAU * float(i) / 3.0
		var axis := Vector3(cos(a), 0.10 + 0.12 * sin(a * 1.7), sin(a)) * size * 0.58
		_heart(s, joint, axis, size * 0.31, size * 0.13, tint.lightened(0.02 * i), 12)

## A lighter, folded leaf fan for the distant tree crowns. It uses the same
## triangle count as the original fan and is visible from below.
static func spray(s: SCULPT, at: Vector3, size: float, turn: float, tint: Color) -> void:
	for k in 4:
		var a := turn + float(k) * 2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var joint := at + d * size * (0.39 + 0.13 * sin(a * 2.0)) + \
			Vector3.UP * size * (0.19 + 0.23 * cos(a * 1.7))
		s.tube(s.herbs, [at, at.lerp(joint, 0.56) + Vector3.UP * size * 0.08, joint],
			[size * 0.025, size * 0.016, size * 0.008], tint.darkened(0.32), 5, 2)
		for j in 3:
			var b := a + TAU * float(j) / 3.0
			var axis := Vector3(cos(b), 0.15 + 0.25 * sin(b * 1.8 + turn), sin(b))
			axis *= size * (0.53 + 0.09 * sin(b * 2.1))
			_fan_heart(s, joint, axis, size * 0.33, size * 0.10, tint.lightened(0.02 * j))

static func _fan_heart(s: SCULPT, root: Vector3, axis: Vector3, width: float, lift: float, tint: Color) -> void:
	var side := Vector3.UP.cross(axis).normalized()
	var center := s.foliage.vertex(root + axis * 0.53 + Vector3.UP * lift,
		Vector2(0.0, 0.53), Color(tint, 0.98))
	var previous := -1
	for ring in 2:
		var r: float = [0.64, 1.0][ring]
		var start := s.foliage.count
		for j in 12:
			var a := TAU * float(j) / 12.0
			var sn := sin(a)
			var x := sn * sn * sn * r
			var h := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
			var t := lerpf(0.53, h, r)
			var fold := lift * sin(clampf(t, 0.0, 1.0) * PI) - absf(x) * width * 0.19
			s.foliage.vertex(root + axis * t + side * x * width + Vector3.UP * fold,
				Vector2(x, t), Color(tint, 0.98 if ring == 0 else 0.83))
		for j in 12:
			var n := (j + 1) % 12
			if previous < 0:
				s.foliage.tri(center, start + j, start + n)
			else:
				s.foliage.quad(previous + j, start + j, start + n, previous + n)
		previous = start

## Little cupped flowers and paired basal leaves, batched with the stems.
static func flower(s: SCULPT, at: Vector3, size: float, turn: float, tint: Color) -> void:
	var stem := Color("71913c").srgb_to_linear()
	var pollen := Color("e8b34e").srgb_to_linear()
	var forward := Vector3(cos(turn), 0.0, sin(turn))
	var head := at + forward * size * 0.11 + Vector3.UP * size
	s.tube(s.herbs, [at, at.lerp(head, 0.55) + forward * size * 0.07, head],
		[size * 0.042, size * 0.029, size * 0.020], stem, 5, 3)
	for sign_value: float in [-1.0, 1.0]:
		var side := Vector3.UP.cross(forward) * sign_value
		s.leaflet(at.lerp(head, 0.29), side * size * 0.27 + Vector3.UP * size * 0.14,
			size * 0.075, stem)
	for i in 5:
		var a := turn + TAU * float(i) / 5.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3.UP.cross(d)
		var middle := s.herbs.vertex(head + d * size * 0.20 + Vector3.UP * size * 0.045,
			Vector2.ZERO, tint)
		var last := -1
		for ring in 2:
			var r: float = [0.55, 1.0][ring]
			var start := s.herbs.count
			for j in 8:
				var phi := TAU * float(j) / 8.0
				var along := 0.20 + cos(phi) * r * 0.20
				var across := sin(phi) * r * size * 0.125
				var y := size * (0.045 + 0.10 * along * along + 0.025 * r * r)
				var p := head + d * size * along + side * across + Vector3.UP * y
				s.herbs.vertex(p, Vector2.ZERO, tint.lerp(tint.lightened(0.16), along))
			for j in 8:
				var n := (j + 1) % 8
				if last < 0:
					s.herbs.tri(middle, start + j, start + n)
				else:
					s.herbs.quad(last + j, start + j, start + n, last + n)
			last = start
	var center := s.herbs.vertex(head + Vector3.UP * size * 0.105, Vector2.ZERO, pollen)
	var rim := s.herbs.count
	for j in 8:
		var a := TAU * float(j) / 8.0
		s.herbs.vertex(head + Vector3(cos(a), 0.0, sin(a)) * size * 0.09, Vector2.ZERO, pollen)
	for j in 8:
		s.herbs.tri(center, rim + j, rim + (j + 1) % 8)

## Upper rings form the fold, a narrow rim rolls under the edge, and a lower
## fan closes the leaf. Vertex alpha encodes the thin rim and darker underside
## for the opaque leaf shader.
static func _heart(s: SCULPT, root: Vector3, axis: Vector3, width: float, lift: float,
		tint: Color, sides: int) -> void:
	var side := Vector3.UP.cross(axis).normalized()
	var center := s.foliage.vertex(root + axis * 0.53 + Vector3.UP * lift,
		Vector2(0.0, 0.53), Color(tint, 0.98))
	var previous := -1
	var rings := [0.40, 0.76, 1.0, 0.975] if sides < 20 else [0.55, 1.0, 0.975]
	var rolls := [0.0, 0.0, 0.0, 0.045] if sides < 20 else [0.0, 0.0, 0.045]
	var opacities := [0.98, 0.94, 0.83, 0.56] if sides < 20 else [0.98, 0.83, 0.56]
	if sides > 24:
		# Curve through the margin instead of ending both skins on a sharp line.
		rings = [0.38, 0.72, 0.948, 1.0, 0.982, 0.68]
		rolls = [0.0, 0.0, 0.0, 0.019, 0.065, 0.115]
		opacities = [0.98, 0.98, 0.94, 0.83, 0.56, 0.38]
	for ring in rings.size():
		var r: float = rings[ring]
		var roll: float = rolls[ring]
		var opacity: float = opacities[ring]
		var start := s.foliage.count
		for j in sides:
			var a := TAU * float(j) / sides
			var sn := sin(a)
			var x := sn * sn * sn * r
			var h := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
			var t := lerpf(0.53, h, r)
			var fold := lift * sin(clampf(t, 0.0, 1.0) * PI) - absf(x) * width * 0.17
			if sides > 24:
				# A slight asymmetry keeps reflected light moving over the two lobes.
				fold += width * x * (0.027 * t + 0.036 * sin(t * 5.8 + axis.z))
			fold -= roll * width
			var shade := tint.lerp(tint.darkened(0.14), roll * 8.0)
			if sides > 24:
				shade = shade.lerp(shade * Color(1.08, 1.045, 0.9), absf(x) * t)
			s.foliage.vertex(root + axis * t + side * x * width + Vector3.UP * fold,
				Vector2(x, t), Color(shade, opacity))
		for j in sides:
			var n := (j + 1) % sides
			if previous < 0:
				s.foliage.tri(center, start + j, start + n)
			else:
				s.foliage.quad(previous + j, start + j, start + n, previous + n)
		previous = start
	var below := s.foliage.vertex(root + axis * 0.53 + Vector3.UP * (lift * 0.84 - width * 0.095),
		Vector2(0.0, 0.53), Color(tint.darkened(0.16), 0.38))
	for j in sides:
		s.foliage.tri(below, previous + (j + 1) % sides, previous + j)
