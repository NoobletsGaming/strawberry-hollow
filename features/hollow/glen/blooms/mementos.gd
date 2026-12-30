extends RefCounted
## Small watercolour studies for the memories page. Call from Control._draw().
## The paper stays transparent. Coordinates are fitted into a square box.

const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const RIVER := preload("res://features/hollow/glen/blooms/river_mementos.gd")
const PRESSED := preload("res://features/hollow/glen/blooms/pressed.gd")


static func draw_keepsake(paper: Control, code: String, box: Rect2) -> void:
	if paper == null or not box.position.is_finite() or not box.size.is_finite() \
			or box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	if BOOK.valid(code):
		PRESSED.draw(paper, box, code)
		return
	var parts := code.split(":")
	if parts.size() != 2 or not BOOK.valid(parts[1]):
		return
	if parts[0] in RIVER.KINDS:
		var mark := BOOK.gene(parts[1],BOOK.MARKS)
		var shape := BOOK.gene(parts[1],BOOK.SHAPE)
		RIVER.draw(paper,parts[0],box,Painter.DARKS[mark],Painter.LIGHTS[shape])
		return
	if parts[0] not in ["mouse", "wing", "jam", "cloth", "cups"]:
		return
	var scale := minf(box.size.x, box.size.y) / 100.0
	var origin := box.get_center() - Vector2.ONE * 50.0 * scale
	var painter := Painter.new(paper, origin, scale, parts[1])
	match parts[0]:
		"mouse": painter.mouse()
		"wing": painter.wing()
		"jam": painter.jam()
		"cloth": painter.cloth()
		"cups": painter.cups()


class Painter:
	extends RefCounted

	const INK := Color("694634")
	const OLIVE := Color("616442")
	const LEAF_DARK := Color("78834d")
	const LEAF_LIGHT := Color("c5bd72")
	const CREAM := Color("f5d99a")
	const PALE := Color("ffe9af")
	const DARKS := [Color("b84d3d"), Color("aa691d"), Color("74549c"),
		Color("a77f47"), Color("a44873"), Color("438365")]
	const LIGHTS := [Color("f6a484"), Color("f3c66b"), Color("c5a7e0"),
		Color("f6e4bd"), Color("ed9cbf"), Color("a9d2a2")]

	var page: Control
	var origin: Vector2
	var zoom: float
	var line: String
	var dark: Color
	var light: Color

	func _init(paper: Control, at: Vector2, size: float, code: String) -> void:
		page = paper
		origin = at
		zoom = size
		line = code
		var marks := BOOK.gene(code, BOOK.MARKS)
		dark = (DARKS[marks] as Color).lerp(INK, 0.12)
		light = (LIGHTS[marks] as Color).lerp(PALE, 0.13)

	func _at(p: Vector2) -> Vector2:
		return origin + p * zoom

	func _fade(c: Color, amount: float) -> Color:
		return Color(c.r, c.g, c.b, c.a * amount)

	func _points(points: PackedVector2Array) -> PackedVector2Array:
		var result := PackedVector2Array()
		for p in points:
			result.append(_at(p))
		return result

	func _stroke(points: PackedVector2Array, c: Color, width: float, alpha := 1.0) -> void:
		if points.size() >= 2:
			page.draw_polyline(_points(points), _fade(c, alpha), width * zoom, true)

	func _outline(points: PackedVector2Array, c: Color, width: float, alpha := 1.0) -> void:
		var closed := points.duplicate()
		if not closed.is_empty():
			closed.append(closed[0])
		_stroke(closed, c, width, alpha)

	func _wash(points: PackedVector2Array, dark_ink: Color, bright_ink: Color, alpha := 1.0) -> void:
		if points.size() < 3:
			return
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in points:
			lo = lo.min(p)
			hi = hi.max(p)
		var span := (hi - lo).max(Vector2.ONE)
		var colours := PackedColorArray()
		for p in points:
			var v := (p - lo) / span
			var wash := clampf(0.88 - 0.54 * v.y - 0.18 * v.x + 0.025 * sin(p.x * 0.71 + p.y * 0.53), 0.0, 1.0)
			colours.append(_fade(dark_ink.lerp(bright_ink, wash), alpha))
		page.draw_polygon(_points(points), colours)

	func _paint(points: PackedVector2Array, dark_ink: Color, bright_ink: Color, width := 0.88) -> void:
		_wash(points, dark_ink, bright_ink)
		_outline(points, INK, width, 0.78)

	func _oval(center: Vector2, radii: Vector2, turn: float, dark_ink: Color, bright_ink: Color,
			outlined := false, alpha := 1.0) -> void:
		var points := PackedVector2Array()
		for i in 24:
			var a := TAU * i / 24.0
			points.append(center + (Vector2(cos(a), sin(a)) * radii).rotated(turn))
		_wash(points, dark_ink, bright_ink, alpha)
		if outlined:
			_outline(points, INK, 0.80, 0.72 * alpha)

	func _dot(p: Vector2, radius: float, c: Color, alpha := 1.0) -> void:
		page.draw_circle(_at(p), radius * zoom, _fade(c, alpha), true, -1.0, true)

	func _shadow(p: Vector2, radii: Vector2, turn := 0.0) -> void:
		for i in 3:
			var k := 1.0 - i * 0.12
			_oval(p + Vector2(0.4, 0.6) * i, radii * k, turn, INK, INK, false, 0.035 + 0.01 * i)

	func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, count := 14) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in count + 1:
			var t := float(i) / count
			points.append(a * pow(1.0 - t, 3.0) + b * (3.0 * pow(1.0 - t, 2.0) * t)
				+ c * (3.0 * (1.0 - t) * t * t) + d * t * t * t)
		return points

	func _quad(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
		return a * (1.0 - t) * (1.0 - t) + b * (2.0 * (1.0 - t) * t) + c * t * t

	func _move(points: PackedVector2Array, at: Vector2, turn := 0.0, scale := 1.0) -> PackedVector2Array:
		var result := PackedVector2Array()
		for p in points:
			result.append(at + (p * scale).rotated(turn))
		return result

	func _leaf(base: Vector2, control: Vector2, tip: Vector2, width: float,
			dark_ink: Color, bright_ink: Color, veins := true) -> void:
		var spine := PackedVector2Array()
		var edges := [PackedVector2Array(), PackedVector2Array()]
		for i in 19:
			var t := i / 18.0
			var p := _quad(base, control, tip, t)
			var tangent := ((control - base) * (1.0 - t) + (tip - control) * t).normalized()
			var side := Vector2(-tangent.y, tangent.x)
			var w := width * pow(maxf(0.0, sin(PI * t)), 0.64) * (1.0 + 0.045 * sin(24.0 * t))
			spine.append(p)
			edges[0].append(p + side * w)
			edges[1].append(p - side * w * 0.94)
		for half in 2:
			var poly: PackedVector2Array = edges[half].duplicate()
			for i in range(17, 0, -1):
				poly.append(spine[i])
			_wash(poly, dark_ink, bright_ink, 0.98 if half == 0 else 0.86)
			_stroke(edges[half], OLIVE, 0.85, 0.82)
		_stroke(spine, CREAM, 0.82, 0.82)
		if veins:
			for i in range(4, 15, 3):
				var t := i / 18.0
				var tangent := ((control - base) * (1.0 - t) + (tip - control) * t).normalized()
				var side := Vector2(-tangent.y, tangent.x)
				for sign_value in [-1.0, 1.0]:
					var a := spine[i - 1]
					var b: Vector2 = spine[mini(i + 2, 18)] + side * sign_value * width * sin(PI * t) * 0.72
					_stroke(PackedVector2Array([a, a.lerp(b, 0.55) - Vector2(0, 0.6), b]), OLIVE, 0.55, 0.62)

	func mouse() -> void:
		# The parcel rests on a folded leaf, beside a seed and a bitten acorn cup.
		_shadow(Vector2(49, 79), Vector2(40, 7), -0.19)
		_leaf(Vector2(9, 81), Vector2(46, 51), Vector2(87, 20), 20.0, LEAF_DARK, LEAF_LIGHT)
		_stroke(_curve(Vector2(7, 85), Vector2(10, 81), Vector2(14, 78), Vector2(20, 74)), OLIVE, 1.8)
		var at := Vector2(52, 55)
		var turn := -0.22
		var back := _move(PackedVector2Array([Vector2(-20, -9), Vector2(13, -13), Vector2(24, 5), Vector2(-10, 15)]), at, turn)
		_wash(_move(back, Vector2(0.8, 1.7)), INK, INK, 0.18)
		_paint(back, Color("aa7b45"), Color("e9c389"))
		var flap := _move(PackedVector2Array([Vector2(-19, -9), Vector2(13, -13), Vector2(3, 4)]), at, turn)
		_wash(flap, Color("b68a51"), Color("f3d39a"))
		_stroke(flap, Color("947044"), 0.88, 0.9)
		for i in 3:
			var x := -10.0 + i * 5.0
			var dye := [LEAF_LIGHT, light, dark][i] as Color
			_stroke(_move(PackedVector2Array([Vector2(x, -10), Vector2(x + 2, 0), Vector2(x + 1, 12)]), at, turn), dye, 1.1, 0.94)
		var seal := at + Vector2(3, 3).rotated(turn)
		_oval(seal, Vector2(4.8, 3.9), turn, dark, light, true)
		_dot(seal + Vector2(-1, -1), 0.85, PALE, 0.90)
		# The loose ribbed seed and its feathery tuft.
		_shadow(Vector2(28, 68), Vector2(7, 2.2), -0.3)
		_oval(Vector2(27, 64), Vector2(3.7, 7.1), 1.05, Color("805033"), Color("d7aa6b"), true)
		_stroke(_curve(Vector2(22, 65), Vector2(25, 61), Vector2(28, 61), Vector2(32, 62)), CREAM, 0.8, 0.86)
		_stroke(_move(PackedVector2Array([Vector2(-2, -1), Vector2(1, 0), Vector2(2, 3)]), Vector2(27, 64), 0.3), LEAF_LIGHT, 1.3)
		for i in 6:
			var end := Vector2(34 + i * 0.85, 54 + absf(i - 2.0) * 0.75)
			_stroke(_curve(Vector2(32, 62), Vector2(33, 59), end + Vector2(-1, 1), end, 7), CREAM, 0.7, 0.92)
		# A chipped cup, with a chewed twig and small overlapping scales.
		var cap := Vector2(78, 69)
		_shadow(cap + Vector2(2, 6), Vector2(10, 3))
		_stroke(_curve(cap + Vector2(-1, -1), cap + Vector2(-2, -6), cap + Vector2(-3, -10), cap + Vector2(-6, -13)), INK, 2.0)
		_stroke(PackedVector2Array([cap + Vector2(-6, -13), cap + Vector2(-5, -12)]), CREAM, 1.2)
		var cup := _move(PackedVector2Array([Vector2(-9, -1), Vector2(-6, 5), Vector2(-1, 8),
			Vector2(5, 7), Vector2(9, 1), Vector2(7, -2), Vector2(3, -1), Vector2(1, -4), Vector2(-5, -4)]), cap)
		_paint(cup, Color("795333"), Color("bb8d55"))
		for i in 5:
			var p := cap + Vector2(-5 + (i % 3) * 4.5 + (1.5 if i > 2 else 0.0), 0.0 if i < 3 else 3.0)
			_stroke(PackedVector2Array([p + Vector2(-1.6, -0.7), p + Vector2(0, 1.4), p + Vector2(1.6, -0.7)]), INK, 0.7, 0.76)
		_oval(cap + Vector2(-1, -2), Vector2(7.2, 2.7), -0.10, Color("8c633b"), Color("d7ae70"), true)

	func _path(parts: Array) -> PackedVector2Array:
		var result := PackedVector2Array()
		for segment in parts:
			var p: PackedVector2Array = _curve(segment[0], segment[1], segment[2], segment[3], 10)
			for i in range(0 if result.is_empty() else 1, p.size()):
				result.append(p[i])
		if result.size() > 2 and result[0].is_equal_approx(result[result.size() - 1]):
			result.resize(result.size() - 1)
		return result

	func _place_mirrored(points: PackedVector2Array, center: Vector2, turn: float, scale: float, sign_value: float) -> PackedVector2Array:
		var result := PackedVector2Array()
		for p in points:
			result.append(center + (Vector2(p.x * sign_value, p.y) * scale).rotated(turn))
		return result

	func _moth(center: Vector2, turn: float, scale: float) -> void:
		var silver_dark := Color("817889")
		var silver := Color("e6deca")
		var hind := _path([
			[Vector2(1, 0), Vector2(7, -2), Vector2(17, 1), Vector2(16, 6)],
			[Vector2(16, 6), Vector2(16, 10), Vector2(12, 9), Vector2(11, 13)],
			[Vector2(11, 13), Vector2(8, 15), Vector2(5, 9), Vector2(2, 5)],
			[Vector2(2, 5), Vector2(1, 3), Vector2(1, 2), Vector2(1, 0)]])
		var fore := _path([
			[Vector2(1, -2), Vector2(5, -10), Vector2(14, -18), Vector2(21, -15)],
			[Vector2(21, -15), Vector2(24, -12), Vector2(21, -5), Vector2(18, 0)],
			[Vector2(18, 0), Vector2(15, 4), Vector2(8, 4), Vector2(2, 3)],
			[Vector2(2, 3), Vector2(1, 2), Vector2(1, 0), Vector2(1, -2)]])
		for sign_value in [-1.0, 1.0]:
			var h := _place_mirrored(hind, center, turn, scale, sign_value)
			_wash(_move(h, Vector2(0.7, 1.1)), INK, INK, 0.14)
			_paint(h, silver_dark, silver, 0.85)
			var f := _place_mirrored(fore, center, turn, scale, sign_value)
			_paint(f, silver_dark.lerp(dark, 0.12), silver, 0.95)
			# The curved wing veins and crescent marks distinguish the two moths
			# from butterflies, even at the smaller journal size.
			for end in [Vector2(18, -12), Vector2(19, -6), Vector2(15, 0), Vector2(10, 9)]:
				var vein := _curve(Vector2(2, 1), Vector2(6, -3), end + Vector2(-2, 1), end, 8)
				_stroke(_place_mirrored(vein, center, turn, scale, sign_value), silver_dark, 0.65, 0.85)
			var crescent := _curve(Vector2(13, -11), Vector2(9, -10), Vector2(10, -6), Vector2(14, -5), 9)
			_stroke(_place_mirrored(crescent, center, turn, scale, sign_value), INK, 1.6, 0.70)
			_stroke(_place_mirrored(crescent, center + Vector2(-0.25, -0.35), turn, scale, sign_value), PALE, 0.75, 0.92)
			var antenna := _curve(Vector2(1, -6), Vector2(2, -10), Vector2(4, -12), Vector2(6, -12), 8)
			_stroke(_place_mirrored(antenna, center, turn, scale, sign_value), INK, 0.85, 0.90)
		_oval(center, Vector2(2.4, 7.5) * scale, turn, Color("75666c"), Color("c5b49f"), true)
		_oval(center + Vector2(0, -5 * scale).rotated(turn), Vector2(2.9, 2.8) * scale, turn,
			Color("786c72"), Color("e4d4ba"), true)
		for i in 3:
			var p := center + Vector2(0, (1 + i * 1.7) * scale).rotated(turn)
			_stroke(_move(PackedVector2Array([Vector2(-1.4, 0), Vector2(1.4, 0)]), p, turn), CREAM, 0.65, 0.76)

	func wing() -> void:
		var base := Vector2(18, 90)
		var control := Vector2(40, 50)
		var tip := Vector2(79, 13)
		var stem := PackedVector2Array()
		for i in 25:
			stem.append(_quad(base, control, tip, i / 24.0))
		_stroke(_move(stem, Vector2(0.7, 1.0)), INK, 2.5, 0.18)
		_stroke(stem, OLIVE, 1.75, 0.95)
		for i in range(1, 9):
			var t := 0.075 + i * 0.096
			var p := _quad(base, control, tip, t)
			var tangent := ((control - base) * (1.0 - t) + (tip - control) * t).normalized()
			var side := Vector2(-tangent.y, tangent.x)
			var length := 15.0 * sin(PI * t) * (0.85 + 0.15 * t)
			for sign_value in [-1.0, 1.0]:
				var end: Vector2 = p + side * length * sign_value + tangent * length * 0.80
				var bend := p.lerp(end, 0.45) - tangent * 1.8
				_leaf(p, bend, end, 2.8 * sin(PI * t), Color("827ba0"), Color("c9c3b9"), false)
		_leaf(_quad(base, control, tip, 0.88), Vector2(72, 19), tip, 2.5, Color("81799b"), Color("ddd3bb"), false)
		_moth(Vector2(30, 29), -0.38, 0.83)
		_moth(Vector2(72, 65), 0.42, 0.76)

	func _bun(center: Vector2, turn: float, sign_value: float) -> void:
		var crust := Color("a76432")
		var gold := Color("e9b66d")
		var crumb := Color("f0d29a")
		var outer := _path([
			[Vector2(-19, 9), Vector2(-23, 0), Vector2(-17, -15), Vector2(-6, -19)],
			[Vector2(-6, -19), Vector2(3, -23), Vector2(12, -17), Vector2(16, -11)]])
		outer.append_array(PackedVector2Array([Vector2(12, -7), Vector2(15, -3), Vector2(11, 0),
			Vector2(15, 4), Vector2(12, 9)]))
		var bottom := _curve(Vector2(12, 9), Vector2(5, 16), Vector2(-10, 17), Vector2(-19, 9), 12)
		for i in range(1, bottom.size() - 1):
			outer.append(bottom[i])
		var body := _place_mirrored(outer, center, turn, 1.0, sign_value)
		_wash(_move(body, Vector2(1, 2)), INK, INK, 0.18)
		_paint(body, crust, gold, 1.05)
		# The split reveals warm crumb and a thick, uneven seam of berry jam.
		var cut := _path([
			[Vector2(3, -16), Vector2(8, -15), Vector2(13, -13), Vector2(15, -10)],
			[Vector2(15, -10), Vector2(9, -6), Vector2(16, -5), Vector2(12, 0)],
			[Vector2(12, 0), Vector2(11, 3), Vector2(17, 4), Vector2(12, 9)],
			[Vector2(12, 9), Vector2(8, 14), Vector2(2, 14), Vector2(-4, 13)],
			[Vector2(-4, 13), Vector2(0, 6), Vector2(0, -6), Vector2(3, -16)]])
		var cut_at := _place_mirrored(cut, center, turn, 1.0, sign_value)
		_wash(cut_at, Color("bd8952"), crumb)
		_outline(cut_at, crust, 0.75, 0.84)
		var jam_seam := _path([
			[Vector2(6, -10), Vector2(11, -12), Vector2(13, -7), Vector2(10, -3)],
			[Vector2(10, -3), Vector2(14, 0), Vector2(12, 5), Vector2(8, 6)],
			[Vector2(8, 6), Vector2(8, 10), Vector2(3, 10), Vector2(2, 7)],
			[Vector2(2, 7), Vector2(1, 1), Vector2(4, -5), Vector2(6, -10)]])
		var jam_at := _place_mirrored(jam_seam, center, turn, 1.0, sign_value)
		_wash(jam_at, Color("8b3031"), Color("d76a52"))
		_outline(jam_at, Color("913b32"), 0.7, 0.90)
		var shine := _curve(Vector2(5, -5), Vector2(7, -8), Vector2(9, -8), Vector2(10, -7), 7)
		_stroke(_place_mirrored(shine, center, turn, 1.0, sign_value), Color("f3a682"), 1.1, 0.90)
		var scoring := _curve(Vector2(-15, -6), Vector2(-11, -13), Vector2(-6, -14), Vector2(-2, -14), 10)
		_stroke(_place_mirrored(scoring, center, turn, 1.0, sign_value), Color("f4d595"), 1.5, 0.85)
		var crust_line := _curve(Vector2(-18, 9), Vector2(-11, 14), Vector2(-3, 15), Vector2(3, 13), 10)
		_stroke(_place_mirrored(crust_line, center, turn, 1.0, sign_value), crust, 1.1, 0.86)
		for i in 13:
			var p := Vector2(-15 + fmod(i * 6.17, 16.0), -10 + fmod(i * 4.37, 18.0))
			var placed := _place_mirrored(PackedVector2Array([p]), center, turn, 1.0, sign_value)
			_dot(placed[0], 0.55 if i % 3 else 0.85, CREAM, 0.80)

	func jam() -> void:
		_shadow(Vector2(29, 70), Vector2(22, 5), -0.10)
		_shadow(Vector2(70, 70), Vector2(22, 5), 0.10)
		_bun(Vector2(29, 54), -0.13, 1.0)
		_bun(Vector2(71, 54), 0.13, -1.0)
		# Crumbs and a spot of jam between the two halves.
		for i in 7:
			var p := Vector2(45 + fmod(i * 3.7, 10.0), 63 + fmod(i * 4.1, 12.0))
			_oval(p, Vector2(0.9 + (i % 3) * 0.25, 0.72), i * 0.4,
				Color("ad7948"), Color("e3b875"), false)
		_oval(Vector2(51, 71), Vector2(2.2, 1.35), -0.2, Color("94383a"), Color("e27a5e"))

	func _flower_stitch(p: Vector2, turn: float) -> void:
		for i in 5:
			var a := TAU * i / 5.0 + turn
			var petal := p + Vector2(cos(a), sin(a)) * 2.0
			_oval(petal, Vector2(1.65, 0.92), a, CREAM, PALE, false, 0.93)
		_dot(p, 1.0, dark, 0.95)

	func _scarf(path: PackedVector2Array, width: float, shadow_ink: Color, thread: Color,
			fringe_start: bool, fringe_end: bool, flowers: bool) -> void:
		var edges := [PackedVector2Array(), PackedVector2Array()]
		var sides := PackedVector2Array()
		var widths := PackedFloat32Array()
		for i in path.size():
			var t := float(i) / float(path.size() - 1)
			var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
			var side := Vector2(-tangent.y, tangent.x)
			var w := width * (0.92 + 0.08 * sin(PI * t))
			sides.append(side)
			widths.append(w)
			edges[0].append(path[i] + side * w)
			edges[1].append(path[i] - side * w)
		for half in 2:
			var poly: PackedVector2Array = edges[half].duplicate()
			for i in range(path.size() - 2, 0, -1):
				poly.append(path[i])
			_wash(_move(poly, Vector2(0.9, 1.6)), INK, INK, 0.15)
			_wash(poly, shadow_ink, thread, 1.0 if half == 0 else 0.86)
			_stroke(edges[half], INK, 0.95, 0.83)
		# Crossing warp and weft follow the bend of the cloth.
		for i in range(1, path.size() - 1, 2):
			var p := path[i]
			var side := sides[i] * widths[i]
			var skew := (path[i + 1] - path[i - 1]) * 0.18
			_stroke(PackedVector2Array([p - side * 0.88 - skew, p, p + side * 0.88 + skew]),
				CREAM, 0.55, 0.48)
		for fraction in [-0.69, -0.36, 0.36, 0.69]:
			var strand := PackedVector2Array()
			for i in path.size():
				strand.append(path[i] + sides[i] * widths[i] * fraction)
			_stroke(strand, shadow_ink, 0.55, 0.52)
		if flowers:
			for i in range(5, path.size() - 3, 6):
				var tangent := path[i + 1] - path[i - 1]
				_flower_stitch(path[i], tangent.angle())
		for end in 2:
			if (end == 0 and not fringe_start) or (end == 1 and not fringe_end):
				continue
			var i := 0 if end == 0 else path.size() - 1
			var neighbor := 1 if end == 0 else path.size() - 2
			var away := (path[i] - path[neighbor]).normalized()
			for j in 7:
				var p := path[i] + sides[i] * widths[i] * (float(j) / 3.0 - 1.0) * 0.90
				var tip := p + away * (5.0 + 1.5 * sin(j * 2.3)) + sides[i] * sin(j * 1.9) * 1.2
				_stroke(_curve(p, p + away * 2.0, tip - away, tip, 7), shadow_ink, 1.0, 0.88)
				_dot(p, 0.75, CREAM, 0.85)

	func cloth() -> void:
		var textile_dark := dark.lerp(INK, 0.22)
		var textile_light := light.lerp(PALE, 0.12)
		var folded_end := _curve(Vector2(51, 43), Vector2(30, 34), Vector2(21, 55), Vector2(29, 76), 24)
		_scarf(folded_end, 5.8, textile_dark, textile_light, false, true, false)
		var scarf := _curve(Vector2(19, 18), Vector2(84, 10), Vector2(20, 77), Vector2(80, 78), 36)
		_scarf(scarf, 9.1, textile_dark, textile_light, true, true, true)
		# A small folded turn catches light at the centre of the scarf.
		var fold := PackedVector2Array([Vector2(41, 45), Vector2(48, 40), Vector2(55, 43), Vector2(48, 50)])
		_wash(fold, textile_dark, textile_light)
		_stroke(PackedVector2Array([Vector2(41, 45), Vector2(48, 40), Vector2(55, 43)]), INK, 0.9, 0.78)

	func cups() -> void:
		# Cup rings cut through a pair of folded, leaf-green saucers.
		_shadow(Vector2(49,73),Vector2(39,10))
		_oval(Vector2(43,71),Vector2(37,8),-.17,OLIVE,LEAF_LIGHT,true)
		_oval(Vector2(38,70),Vector2(22,4),-.17,LEAF_DARK,PALE,true)
		for i in 2:
			var middle := Vector2(36.0+33.0*i,43.0+14.0*i)
			var w := 1.0 if i == 0 else .81
			var right := 1.0 if i == 1 else -1.0
			var curl := _curve(middle+Vector2(14*right,8)*w,middle+Vector2(38*right,-8)*w,
				middle+Vector2(36*right,30)*w,middle+Vector2(11*right,19)*w)
			_stroke(curl,INK,5*w,.95)
			_stroke(curl,CREAM,3*w,.94)
			var bowl := _curve(middle+Vector2(-20,0)*w,middle+Vector2(-20,37)*w,
				middle+Vector2(20,37)*w,middle+Vector2(20,0)*w)
			_paint(bowl,light if i else Color("bb8951"),PALE)
			_oval(middle,Vector2(20,6.8)*w,0,CREAM,Color("fff2be"),true)
			_oval(middle+Vector2.DOWN*1.2,Vector2(17.4,4.8)*w,0,Color("a54729"),Color("e69836"),true)
			for x in [-1,0,1]:
				_oval(middle+Vector2(7*x,14-1.8*abs(x))*w,Vector2(1.72,3.3)*w,-.6*x,dark,light)
			var steam := _curve(middle-Vector2(2,6),middle+Vector2(-19,-20),middle+Vector2(12,-22),middle-Vector2(2,32))
			_stroke(steam,LEAF_DARK,1.6,.72)
			_stroke(steam,CREAM,.63,.88)
		_dot(Vector2(65,30),3.0,Color("d7963e"))
		_oval(Vector2(71,28),Vector2(5,2.1),-.47,LEAF_DARK,LEAF_LIGHT,true)
		_oval(Vector2(57,30),Vector2(5,2.4),.28,LEAF_DARK,LEAF_LIGHT,true)
