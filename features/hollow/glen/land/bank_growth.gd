extends RefCounted
## Small, ground-following plants for the fern bank. All positions are in
## route coordinates and all surfaces are batched with the surrounding turf.

const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")

## The edge sinks into the hillside, even on a steep slope.
static func moss(s: SCULPT, p: Vector2, radius: Vector2, height: float, phase: float, offset := 0.0) -> void:
	var previous := -1
	var sides := 18
	for ring in 6:
		var r := 0.001 + 0.999 * float(ring) / 5.0
		var start := s.moss.count
		for j in sides:
			var a := TAU * float(j) / sides
			var wobble := 1.0 + 0.09 * sin(3.0 * a + phase) + 0.05 * cos(5.0 * a - phase)
			var q := p + Vector2(cos(a), sin(a)) * radius * r * wobble
			var y := GROUND.render_height(q.x, q.y) + offset - 0.035 + height * pow(maxf(0.0, 1.0 - r * r), 0.72)
			s.moss.vertex(Vector3(q.x, y, q.y), Vector2(r, float(j) / sides))
		if previous >= 0:
			for j in sides:
				var n := (j + 1) % sides
				s.moss.quad(previous + j, start + j, start + n, previous + n)
		previous = start

## Three softly rounded, folded hearts. The thin rolled edge turns underneath
## each leaflet, giving it weight when seen from the path.
static func clover(s: SCULPT, at: Vector3, size: float, turn: float, tint: Color) -> void:
	var lean := Vector3(cos(turn), 0.0, sin(turn))
	var joint := at + lean * size * 0.16 + Vector3.UP * size * 0.77
	s.tube(s.herbs, [at, at.lerp(joint, 0.50) - lean * size * 0.08, joint],
		[size * 0.036, size * 0.027, size * 0.018], tint.darkened(0.24), 6, 3)
	for i in 3:
		var a := turn + TAU * float(i) / 3.0
		var slope: float = [0.18, 0.12, -0.16][i]
		var direction := Vector3(cos(a), slope, sin(a)) * size * (0.59 - 0.025 * float(i))
		_heart(s, joint, direction, size * 0.34, size * 0.14, tint.lightened(0.025 * float(i)))

static func _heart(s: SCULPT, root: Vector3, direction: Vector3, width: float, lift: float, tint: Color) -> void:
	var side := Vector3.UP.cross(direction).normalized()
	var count := 20
	var middle := s.foliage.vertex(root + direction * 0.53 + Vector3.UP * lift * 0.86, Vector2(0.0, 0.53), tint)
	var previous := -1
	# The last two rings curl below the rim into the back of the leaf.
	for ring in 5:
		var r: float = [0.34, 0.68, 1.0, 0.98, 0.54][ring]
		var under: float = [0.0, 0.0, 0.0, 0.045, 0.060][ring]
		var start := s.foliage.count
		for j in count:
			var a := TAU * float(j) / count
			var shape_x := pow(absf(sin(a)), 3.0) * signf(sin(a))
			var shape_y := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
			var t := lerpf(0.53, shape_y, r)
			var across := shape_x * r
			var y := lift * sin(clampf(t, 0.0, 1.0) * PI) - absf(across) * width * 0.14 - under * width
			var col := tint.lerp(tint.darkened(0.18), clampf(under * 8.0, 0.0, 1.0))
			s.foliage.vertex(root + direction * t + side * across * width + Vector3.UP * y, Vector2(across, t), col)
		for j in count:
			var n := (j + 1) % count
			if previous < 0:
				s.foliage.tri(middle, start + j, start + n)
			else:
				s.foliage.quad(previous + j, start + j, start + n, previous + n)
		previous = start
	var underside := s.foliage.vertex(root + direction * 0.53 + Vector3.UP * (lift * 0.86 - width * 0.07),
		Vector2(0.0, 0.53), tint.darkened(0.18))
	for j in count:
		s.foliage.tri(underside, previous + (j + 1) % count, previous + j)
