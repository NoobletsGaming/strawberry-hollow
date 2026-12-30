extends RefCounted
## Tall, sheltering clovers at the eastern edge. Build one prototype in the
## sculpt's coordinates and instance it in the same groves as the old crowns.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const LEAF := preload("res://features/hollow/glen/land/rain_canopy_clover.gdshader")

static func append(s: SCULPT, at: Vector3, size: float, turn: float, tint: Color) -> void:
	var lean := Vector3(cos(turn), 0.0, sin(turn))
	var joint := at + lean * size * 0.32 + Vector3.UP * size * 1.63
	var stem := tint.lerp(Color("476b32").srgb_to_linear(), 0.37)
	# A flexible petiole bows away from the light before turning to the crown.
	s.tube(s.herbs, [at, at - lean * size * 0.11 + Vector3.UP * size * 0.49,
		at + lean * size * 0.035 + Vector3.UP * size * 1.16, joint],
		[size * 0.047, size * 0.039, size * 0.031, size * 0.019], stem, 7, 3, 0.035)
	for k in 3:
		var a := turn + TAU * float(k) / 3.0
		var forward := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3.UP.cross(forward).normalized()
		var length: float = size * [0.86, 0.81, 0.89][k]
		var slope: float = [0.14, 0.025, -0.16][k]
		var axis := (forward + Vector3.UP * slope) * length
		var root := joint + forward * size * 0.055 + Vector3.UP * size * 0.009
		s.tube(s.herbs, [joint - Vector3.UP * size * 0.018,
			joint.lerp(root, 0.52) + Vector3.UP * size * 0.012, root],
			[size * 0.019, size * 0.014, size * 0.009], stem, 5, 1)
		var width := size * (0.49 - float(k) * 0.012)
		var rise := size * (0.115 + float(k) * 0.016)
		var curl := size * (0.07 + float(k) * 0.037)
		var green := tint.lerp(Color("527d3c").srgb_to_linear(), 0.29 + float(k) * 0.045)
		_leaf(s, root, axis, side, width, rise, curl, green, a)

## Fold and raised midrib continue through the two rounded distal lobes.
## Coordinates also drive the painted lateral veins on both skins.
static func _height(t: float, x: float, width: float, rise: float, curl: float, phase: float) -> float:
	var along := clampf(t, 0.0, 1.0)
	var arc := sin(PI * along)
	var roll := smoothstep(0.64, 1.0, along)
	var rib := exp(-absf(x) * 11.0) * width * 0.032 * arc
	return rise * arc * (1.0 - 0.12 * x * x) + rib \
		- width * 0.16 * x * x - curl * roll * roll \
		+ width * x * 0.045 * sin(phase + along * 3.7)

static func _leaf(s: SCULPT, root: Vector3, axis: Vector3, side: Vector3, width: float,
		rise: float, curl: float, tint: Color, phase: float) -> void:
	const SIDES := 24
	var center := s.foliage.vertex(root + axis * 0.53 + Vector3.UP * _height(0.53, 0.0, width, rise, curl, phase),
		Vector2(0.0, 0.53), Color(tint, 1.0))
	var radii: Array[float] = [0.43, 0.76, 1.0, 0.987, 0.61]
	var depths: Array[float] = [0.0, 0.0, 0.0, 0.026, 0.098]
	var skins: Array[float] = [1.0, 1.0, 0.90, 0.65, 0.24]
	var last := -1
	for ring in radii.size():
		var start := s.foliage.count
		var r := radii[ring]
		var depth := depths[ring]
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var sn := sin(a)
			var x := sn * sn * sn * r
			# Slightly unequal lobes avoid a stamped, regular heart.
			var h := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
			h += 0.024 * sin(a) * sin(a + phase)
			var t := lerpf(0.53, h, r)
			var y := _height(t, x, width, rise, curl, phase) - depth * width
			var c := tint.lerp(Color("a1a94f").srgb_to_linear(), absf(x) * 0.065)
			c = c.lerp(Color("486f37").srgb_to_linear(), depth * 2.6)
			s.foliage.vertex(root + axis * t + side * x * width + Vector3.UP * y,
				Vector2(x, t), Color(c, skins[ring]))
		for j in SIDES:
			var n := (j + 1) % SIDES
			if last < 0:
				s.foliage.tri(center, start + j, start + n)
			else:
				s.foliage.quad(last + j, start + j, start + n, last + n)
		last = start
	var back := s.foliage.vertex(root + axis * 0.53 + Vector3.UP * (_height(0.53, 0.0, width, rise, curl, phase) - width * 0.11),
		Vector2(0.0, 0.53), Color(tint.lerp(Color("486f37").srgb_to_linear(), 0.35), 0.20))
	for j in SIDES:
		s.foliage.tri(back, last + (j + 1) % SIDES, last + j)

static func material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = LEAF
	return mat
