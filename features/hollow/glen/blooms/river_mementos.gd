extends RefCounted
## Six small ink and watercolour studies. Draw from Control._draw(). The canvas
## is transparent and fitted to a square, with no text, border or paper asset.

const KINDS := ["timber", "living", "cress", "hazel", "scarf", "raft"]
const PRIMARY := Color("b96983")
const SECONDARY := Color("d6a64e")

static func draw(paper: Control, kind: String, box: Rect2, primary := PRIMARY,
		secondary := SECONDARY, alpha := 1.0) -> void:
	if paper == null or kind not in KINDS or not box.position.is_finite() or not box.size.is_finite() \
			or box.size.x <= 0.0 or box.size.y <= 0.0 or not is_finite(alpha) or alpha <= 0.0:
		return
	var size := minf(box.size.x, box.size.y)
	var origin := box.get_center() - Vector2.ONE * size * 0.5
	var artist := Painter.new(paper, origin, size / 100.0, primary, secondary, minf(1.0, alpha))
	match kind:
		"timber": artist.bridge(false)
		"living": artist.bridge(true)
		"cress": artist.cress()
		"hazel": artist.hazel()
		"scarf": artist.scarf()
		"raft": artist.raft()


class Painter:
	extends RefCounted

	const INK := Color("694634")
	const OLIVE := Color("616442")
	const MOSS := Color("78834d")
	const LEAF := Color("b6b56a")
	const CREAM := Color("f5d99a")
	const PALE := Color("ffe9af")
	const RUSSET := Color("ae572f")
	const ORANGE := Color("ed9451")
	const WOOD := Color("895b36")
	const HONEY := Color("d5a05b")

	var page: Control
	var origin: Vector2
	var zoom: float
	var opacity: float
	var first: Color
	var second: Color

	func _init(p: Control, at: Vector2, scale: float, a: Color, b: Color, strength: float) -> void:
		page = p
		origin = at
		zoom = scale
		opacity = strength
		first = a
		second = b

	func _colour(c: Color, a := 1.0) -> Color:
		return Color(c.r, c.g, c.b, c.a * opacity * a)

	func _points(points: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in points:
			out.append(origin + p * zoom)
		return out

	func _p(points: Array) -> PackedVector2Array:
		return PackedVector2Array(points)

	func _line(points: PackedVector2Array, c: Color, width := 0.85, a := 1.0) -> void:
		if points.size() >= 2:
			page.draw_polyline(_points(points), _colour(c, a), width * zoom, true)

	func _edge(points: PackedVector2Array, c: Color, width := 0.85, a := 0.78) -> void:
		var closed := points.duplicate()
		if closed.size() > 2:
			closed.append(closed[0])
			_line(closed, c, width, a)

	func _wash(points: PackedVector2Array, dark: Color, light: Color, a := 1.0) -> void:
		if points.size() < 3:
			return
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in points:
			lo = lo.min(p)
			hi = hi.max(p)
		var span := (hi - lo).max(Vector2.ONE)
		var colors := PackedColorArray()
		for p in points:
			var t := (p - lo) / span
			var lightness := clampf(0.92 - t.y * 0.51 - t.x * 0.19 + sin(p.x * 0.8 + p.y * 0.4) * 0.018, 0.0, 1.0)
			colors.append(_colour(dark.lerp(light, lightness), a))
		page.draw_polygon(_points(points), colors)

	func _paint(points: PackedVector2Array, dark: Color, light: Color, width := 0.88) -> void:
		_wash(points, dark, light)
		_edge(points, INK, width)

	func _oval(at: Vector2, radius: Vector2, angle: float, dark: Color, light: Color, edge := false, a := 1.0) -> void:
		var points := PackedVector2Array()
		for i in 22:
			var t := TAU * float(i) / 22.0
			points.append(at + (Vector2(cos(t), sin(t)) * radius).rotated(angle))
		_wash(points, dark, light, a)
		if edge:
			_edge(points, INK, 0.85, 0.74 * a)

	func _shadow(at: Vector2, radius: Vector2, angle := 0.0) -> void:
		for i in 3:
			_oval(at + Vector2(i * 0.5, i * 0.6), radius * (1.0 - 0.13 * i), angle, INK, INK, false, 0.035)

	func _dot(p: Vector2, r: float, c: Color, a := 1.0) -> void:
		page.draw_circle(origin + p * zoom, r * zoom, _colour(c, a), true, -1.0, true)

	func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, count := 14) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in count + 1:
			var t := float(i) / count
			var s := 1.0 - t
			out.append(a * s * s * s + b * 3.0 * s * s * t + c * 3.0 * s * t * t + d * t * t * t)
		return out

	func _chain(segments: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for s in segments:
			var arc := _curve(s[0], s[1], s[2], s[3], 9)
			for j in range(0 if out.is_empty() else 1, arc.size()):
				out.append(arc[j])
		if out.size() > 2 and out[0].is_equal_approx(out[out.size() - 1]):
			out.resize(out.size() - 1)
		return out

	func _quad(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
		return a * (1.0 - t) * (1.0 - t) + b * 2.0 * t * (1.0 - t) + c * t * t

	func _leaf(a: Vector2, bend: Vector2, tip: Vector2, width: float, dark := MOSS, light := LEAF) -> void:
		var spine := PackedVector2Array()
		var sides := [PackedVector2Array(), PackedVector2Array()]
		for i in 17:
			var t := float(i) / 16.0
			var p := _quad(a, bend, tip, t)
			var tangent := ((bend - a) * (1.0 - t) + (tip - bend) * t).normalized()
			var side := Vector2(-tangent.y, tangent.x)
			var w := width * pow(maxf(0.0, sin(PI * t)), 0.70) * (1.0 + 0.045 * sin(27.0 * t))
			spine.append(p)
			sides[0].append(p + side * w)
			sides[1].append(p - side * w * 0.94)
		for half in 2:
			var outline: PackedVector2Array = sides[half].duplicate()
			for i in range(15, 0, -1):
				outline.append(spine[i])
			_wash(outline, dark, light, 1.0 if half == 0 else 0.88)
			_line(sides[half], OLIVE, 0.9, 0.76)
		_line(spine, CREAM, 0.8, 0.90)
		for i in [4, 7, 10, 13]:
			for half in 2:
				var side: PackedVector2Array = sides[half]
				_line(_curve(spine[i - 1], spine[i].lerp(side[i + 2], 0.5), side[i + 2], side[i + 2], 6), OLIVE, 0.62, 0.64)

	func _flower(p: Vector2, size: float, turn := 0.0) -> void:
		for i in 5:
			var a := turn + TAU * i / 5.0
			var v := Vector2(cos(a), sin(a))
			_oval(p + v * size * 0.63, Vector2(size * 0.63, size * 0.38), a,
				first.lerp(INK, 0.25), first.lerp(PALE, 0.58), true)
		_oval(p, Vector2.ONE * size * 0.38, 0.0, WOOD, second, true)
		_dot(p - Vector2.ONE * size * 0.10, size * 0.12, PALE)

	func _bridge_at(t: float, side: float) -> Vector2:
		var near := Vector2(12, 77).lerp(Vector2(34, 93), side)
		var far := Vector2(77, 24).lerp(Vector2(94, 33), side)
		return near.lerp(far, t) - Vector2.DOWN * (4.5 * sin(PI * t))

	func _chibi(at: Vector2, scale: float) -> void:
		# Round cheek, pointed ears and the large curled russet tail read in silhouette.
		var z := scale
		var tail := _chain([
			[at + Vector2(-10, -12)*z, at + Vector2(-32, -10)*z, at + Vector2(-34, -33)*z, at + Vector2(-23, -35)*z],
			[at + Vector2(-23, -35)*z, at + Vector2(-13, -38)*z, at + Vector2(-12, -29)*z, at + Vector2(-17, -26)*z],
			[at + Vector2(-17, -26)*z, at + Vector2(-23, -22)*z, at + Vector2(-17, -17)*z, at + Vector2(-10, -12)*z]])
		_paint(tail, RUSSET, ORANGE)
		_line(_curve(at + Vector2(-28,-23)*z, at + Vector2(-29,-32)*z, at + Vector2(-23,-34)*z, at + Vector2(-19,-31)*z), CREAM, 0.8, 0.65)
		_oval(at + Vector2(-4,-13)*z, Vector2(10,13)*z, -0.40, RUSSET, ORANGE, true)
		_oval(at + Vector2(-11,-2)*z, Vector2(7,3.5)*z, -0.14, RUSSET, ORANGE, true)
		_oval(at + Vector2(7,-1)*z, Vector2(6,3.2)*z, 0.22, RUSSET, ORANGE, true)
		var ear := _p([at + Vector2(-1,-28)*z, at + Vector2(0,-41)*z, at + Vector2(7,-30)*z])
		_paint(ear, RUSSET, ORANGE)
		_paint(_p([at + Vector2(8,-29)*z, at + Vector2(12,-39)*z, at + Vector2(16,-28)*z]), RUSSET, ORANGE)
		_oval(at + Vector2(5,-24)*z, Vector2(13,11)*z, -0.18, RUSSET, ORANGE, true)
		_oval(at + Vector2(13,-20)*z, Vector2(7,4.7)*z, -0.05, HONEY, PALE, true)
		_oval(at + Vector2(9,-25)*z, Vector2(3.3,4.3)*z, -0.10, INK, Color("4d2c21"), true)
		_dot(at + Vector2(8,-26.5)*z, 0.95*z, PALE)
		_dot(at + Vector2(19,-21)*z, 1.7*z, INK)
		for i in 2:
			_line(_p([at + Vector2(16,-19)*z, at + Vector2(23,-17+i*2)*z]), INK, 0.60, 0.66)
		_oval(at + Vector2(1,-13)*z, Vector2(4.5,5.8)*z, -0.55, RUSSET, ORANGE, true)

	func bridge(living: bool) -> void:
		_shadow(Vector2(50,69), Vector2(41,8), -0.63)
		# Loose wash and broken ripples under the crossing.
		for i in 7:
			var p := Vector2(14 + i * 11.0, 82 - i * 7.4)
			_line(_curve(p, p + Vector2(4,2), p + Vector2(8,2), p + Vector2(12,0), 8), Color("668a79"), 0.9, 0.67)
		for side in [0.03, 0.97]:
			var rail := PackedVector2Array()
			for j in 21:
				rail.append(_bridge_at(j / 20.0, side) + Vector2(0, 3.0))
			_line(rail, OLIVE if living else INK, 4.0, 0.88)
			_line(rail, LEAF if living else HONEY, 2.3, 0.93)
		if living:
			for j in range(13, -1, -1):
				var t := (j + 0.35) / 14.0
				var a := _bridge_at(t, 0.48)
				var end := _bridge_at(minf(1.0, t + 0.08), 0.02 if j % 2 == 0 else 0.98)
				_leaf(a, a.lerp(end, 0.54) + Vector2(-2,-2), end, 3.0 + (1.0 - t) * 1.7)
			for j in 4:
				var t := 0.12 + j * 0.22
				_flower(_bridge_at(t, 0.04 if j % 2 else 0.95) + Vector2.UP * 2.0, 3.0, j * 0.4)
		else:
			for j in range(13, -1, -1):
				var t := float(j) / 14.0
				var q := float(j + 1) / 14.0 - 0.009
				var board := _p([_bridge_at(t, 0), _bridge_at(t, 1), _bridge_at(q, 1), _bridge_at(q, 0)])
				_paint(board, WOOD, HONEY.lerp(CREAM, 0.16 * (j % 3)), 0.68)
				var a := _bridge_at(lerpf(t, q, 0.55), 0.17)
				var b := _bridge_at(lerpf(t, q, 0.63), 0.79)
				_line(_curve(a, a.lerp(b, 0.4) + Vector2(0,0.4), a.lerp(b, 0.7), b, 7), INK, 0.55, 0.51)
				for side in [0.07, 0.93]:
					var at := _bridge_at(lerpf(t, q, 0.5), side)
					_line(_p([at + Vector2(-1.2,1.2), at + Vector2(1.1,-1.0)]), CREAM, 0.9, 0.88)
		_chibi(_bridge_at(0.53, 0.52) + Vector2(0, 5), 0.78)

	func cress() -> void:
		_shadow(Vector2(46, 73), Vector2(35, 7), -0.12)
		# Cress's broad, cupped brim, with the curled tip pointing into the light.
		var brim := _chain([
			[Vector2(7,56), Vector2(18,47), Vector2(28,43), Vector2(45,43)],
			[Vector2(45,43), Vector2(59,43), Vector2(68,38), Vector2(76,35)],
			[Vector2(76,35), Vector2(74,48), Vector2(59,65), Vector2(37,69)],
			[Vector2(37,69), Vector2(22,72), Vector2(12,65), Vector2(7,56)]])
		_paint(brim, OLIVE, LEAF, 1.05)
		_line(_curve(Vector2(9,57), Vector2(30,65), Vector2(55,53), Vector2(74,38)), CREAM, 1.4, 0.88)
		for i in 5:
			var p := Vector2(20 + i * 9, 59 - i * 3.2)
			_line(_curve(p, p + Vector2(0,-3), p + Vector2(-3,-7), p + Vector2(-6,-9), 7), OLIVE, 0.8, 0.73)
			_line(_curve(p, p + Vector2(3,2), p + Vector2(4,5), p + Vector2(5,6), 7), OLIVE, 0.7, 0.66)
		_oval(Vector2(40,48), Vector2(17,8), -0.18, OLIVE, MOSS, true)
		_leaf(Vector2(30,51), Vector2(30,37), Vector2(46,27), 6.0)
		_leaf(Vector2(47,50), Vector2(48,36), Vector2(38,29), 5.7)
		_line(_curve(Vector2(42,31), Vector2(44,24), Vector2(50,23), Vector2(53,25), 9), WOOD, 1.5, 0.85)
		# The seed fork has two separated tines and a warm, worn handle.
		var shaft := _curve(Vector2(45,86), Vector2(54,71), Vector2(69,50), Vector2(79,34))
		_line(shaft, INK, 5.0, 0.92)
		_line(shaft, HONEY, 3.2, 0.98)
		_line(shaft, CREAM, 0.8, 0.78)
		for end: Vector2 in [Vector2(76,20), Vector2(94,29)]:
			var fork := _curve(Vector2(79,35), Vector2(87,35), end + Vector2(1,6), end, 10)
			_line(fork, INK, 3.1, 0.91)
			_line(fork, HONEY, 1.7, 0.96)
		_oval(Vector2(84,25), Vector2(3.5,5.2), 0.39, WOOD, HONEY, true)
		_line(_curve(Vector2(83,28), Vector2(84,25), Vector2(85,22), Vector2(86,21), 7), CREAM, 0.8, 0.90)

	func hazel() -> void:
		_shadow(Vector2(49,77), Vector2(37,6), -0.19)
		# A folded leaf cradles a silk-tied paper parcel. The tucked bun peeks out.
		_leaf(Vector2(8,78), Vector2(45,61), Vector2(86,21), 18.5)
		_line(_curve(Vector2(8,80), Vector2(14,78), Vector2(19,74), Vector2(23,71), 8), OLIVE, 1.8, 0.92)
		var bun := _chain([
			[Vector2(48,48), Vector2(51,37), Vector2(65,34), Vector2(74,41)],
			[Vector2(74,41), Vector2(81,44), Vector2(82,50), Vector2(78,54)],
			[Vector2(78,54), Vector2(68,60), Vector2(52,60), Vector2(48,48)]])
		_paint(bun, WOOD, HONEY.lerp(CREAM, 0.23), 0.95)
		_line(_curve(Vector2(54,44), Vector2(59,40), Vector2(65,39), Vector2(70,40), 9), CREAM, 1.5, 0.87)
		_line(_curve(Vector2(58,48), Vector2(64,44), Vector2(70,45), Vector2(75,46), 9), CREAM, 1.1, 0.84)
		_oval(Vector2(75,51), Vector2(5,2.6), -0.15, Color("8f302c"), Color("d76a52"), true)
		var paper := _p([Vector2(23,51), Vector2(56,40), Vector2(72,59), Vector2(40,73)])
		_paint(paper, Color("a9753f"), Color("efd09a"), 1.05)
		_paint(_p([Vector2(23,51), Vector2(43,58), Vector2(40,73)]), Color("a77542"), Color("dca96b"), 0.8)
		_line(_p([Vector2(24,51), Vector2(45,60), Vector2(56,41)]), WOOD, 0.85, 0.81)
		var ribbon := first.lerp(INK, 0.17)
		_line(_curve(Vector2(36,47), Vector2(42,52), Vector2(48,60), Vector2(52,68)), ribbon, 2.7, 0.96)
		_line(_curve(Vector2(30,60), Vector2(41,56), Vector2(52,52), Vector2(64,49)), ribbon, 2.6, 0.96)
		for end: Vector2 in [Vector2(43,49), Vector2(53,48)]:
			_line(_curve(Vector2(46,56), end + Vector2(-2,-3), end + Vector2(3,-1), Vector2(46,56), 10), ribbon, 1.35, 0.94)
		_oval(Vector2(46,56), Vector2(2.8,2), -0.2, WOOD, CREAM, true)
		_leaf(Vector2(58,68), Vector2(71,69), Vector2(87,54), 6.8, OLIVE, LEAF)

	func _ribbon(path: PackedVector2Array, width: float, dark: Color, bright: Color, start_fringe: bool) -> void:
		var sides := [PackedVector2Array(), PackedVector2Array()]
		var normals := PackedVector2Array()
		for i in path.size():
			var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
			var n := Vector2(-tangent.y, tangent.x)
			normals.append(n)
			var w := width * (0.94 + 0.06 * sin(PI * i / float(path.size() - 1)))
			sides[0].append(path[i] + n * w)
			sides[1].append(path[i] - n * w)
		for half in 2:
			var poly: PackedVector2Array = sides[half].duplicate()
			for i in range(path.size() - 2, 0, -1):
				poly.append(path[i])
			_wash(poly, dark, bright, 0.98 if half == 0 else 0.88)
			_line(sides[half], INK, 0.9, 0.84)
		for i in range(1, path.size() - 1, 2):
			var n := normals[i] * width * 0.90
			_line(_p([path[i] - n, path[i] + Vector2(0.4,-0.4), path[i] + n]), CREAM, 0.55, 0.62)
		for fraction in [-0.70, -0.35, 0.35, 0.70]:
			var thread := PackedVector2Array()
			for i in path.size():
				thread.append(path[i] + normals[i] * width * fraction)
			_line(thread, dark, 0.53, 0.62)
		var ends: Array = [0, path.size() - 1] if start_fringe else [path.size() - 1]
		for i in ends:
			var near := 1 if i == 0 else path.size() - 2
			var away := (path[i] - path[near]).normalized()
			for j in 7:
				var p := path[i] + normals[i] * width * (j / 3.0 - 1.0) * 0.86
				var tip := p + away * (5.0 + 1.3 * sin(j * 2.1)) + normals[i] * 0.8 * sin(j * 1.7)
				_line(_curve(p, p + away * 2.0, tip - away, tip, 6), dark, 1.0, 0.93)

	func scarf() -> void:
		_shadow(Vector2(49,73), Vector2(39,8), 0.08)
		var dark := first.lerp(INK, 0.28)
		var light := first.lerp(PALE, 0.31)
		var under := _curve(Vector2(47,43), Vector2(26,39), Vector2(18,57), Vector2(28,77), 25)
		_ribbon(under, 6.0, second.lerp(INK,0.25), second.lerp(PALE,0.30), false)
		var main := _curve(Vector2(19,20), Vector2(79,11), Vector2(22,76), Vector2(81,78), 37)
		_ribbon(main, 8.8, dark, light, true)
		for i in [5, 11, 17, 24, 31]:
			var p := main[i]
			for j in 5:
				var a := TAU * j / 5.0
				_oval(p + Vector2(cos(a), sin(a)) * 1.7, Vector2(1.4,0.8), a, second, PALE)
			_dot(p, 0.8, dark)
		_paint(_p([Vector2(39,45), Vector2(47,40), Vector2(55,43), Vector2(47,50)]), dark, light, 0.8)

	func raft() -> void:
		_shadow(Vector2(48,71), Vector2(38,10), -0.29)
		for i in 6:
			var p := Vector2(13 + (i % 3) * 23, 71 + floori(i / 3.0) * 10 - (i % 3) * 3)
			_line(_curve(p, p + Vector2(4,3), p + Vector2(9,2), p + Vector2(14,0), 8), Color("638b80"), 1.0, 0.75)
		var hull := _chain([
			[Vector2(7,68), Vector2(17,64), Vector2(22,50), Vector2(39,48)],
			[Vector2(39,48), Vector2(61,46), Vector2(78,39), Vector2(93,34)],
			[Vector2(93,34), Vector2(86,55), Vector2(68,74), Vector2(44,78)],
			[Vector2(44,78), Vector2(28,80), Vector2(16,75), Vector2(7,68)]])
		_paint(hull, OLIVE, LEAF, 1.05)
		_line(_curve(Vector2(8,69), Vector2(36,70), Vector2(69,58), Vector2(92,35)), CREAM, 1.25, 0.91)
		for i in 6:
			var p := Vector2(20 + i * 10, 68 - i * 3.5)
			_line(_curve(p, p + Vector2(2,-3), p + Vector2(3,-7), p + Vector2(4,-11), 7), OLIVE, 0.8, 0.77)
			_line(_curve(p, p + Vector2(4,2), p + Vector2(6,3), p + Vector2(9,3), 7), OLIVE, 0.7, 0.69)
		for i in 3:
			var p := Vector2(30 + i * 17, 69 - i * 6)
			_line(_p([p, p + Vector2(3,-5)]), HONEY, 1.8, 0.92)
		var pot := _chain([
			[Vector2(39,41), Vector2(40,48), Vector2(43,55), Vector2(48,56)],
			[Vector2(48,56), Vector2(53,58), Vector2(60,55), Vector2(61,51)],
			[Vector2(61,51), Vector2(63,46), Vector2(63,43), Vector2(64,40)],
			[Vector2(64,40), Vector2(56,36), Vector2(46,38), Vector2(39,41)]])
		_paint(pot, Color("955337"), Color("d79d68"), 0.95)
		_oval(Vector2(51,40), Vector2(12,4.4), -0.08, WOOD, HONEY, true)
		_line(_curve(Vector2(51,39), Vector2(48,31), Vector2(55,26), Vector2(56,22)), OLIVE, 2.2, 0.94)
		_leaf(Vector2(50,35), Vector2(43,28), Vector2(37,30), 4.3)
		_leaf(Vector2(52,32), Vector2(62,25), Vector2(68,26), 4.0)
		_flower(Vector2(56,21), 7.0, -0.12)
