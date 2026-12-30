extends RefCounted
## A small watercolour of the nursery ferry. Draw from Control._draw(). The
## transparent square has no lettering, frame, textures or saved art state.

const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const DYES := {"none": Color("b88653"), "bilberry": Color("485a9e"),
	"marigold": Color("cb702f"), "lilac": Color("ab88c4")}
const DARKS := [Color("b84d3d"), Color("aa691d"), Color("74549c"),
	Color("a77f47"), Color("a44873"), Color("438365")]
const LIGHTS := [Color("f6a484"), Color("f3c66b"), Color("c5a7e0"),
	Color("f6e4bd"), Color("ed9cbf"), Color("a9d2a2")]


## Invalid codes are empty. The four digits use the existing seed-book order.
static func parse(code: String) -> Dictionary:
	var parts := code.split(":")
	if parts.size() != 4 or parts[0] != "ferry" or not BOOK.valid(parts[1]) \
			or parts[2] not in ["0", "1", "2"] or not DYES.has(parts[3]):
		return {}
	return {"seed": parts[1], "emblem": int(parts[2]), "dye": parts[3]}


static func square(box: Rect2) -> Rect2:
	if not box.position.is_finite() or not box.size.is_finite() or box.size.x <= 0.0 or box.size.y <= 0.0:
		return Rect2()
	var side := minf(box.size.x, box.size.y)
	return Rect2(box.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side)


static func draw_keepsake(paper: Control, code: String, box: Rect2) -> void:
	var info := parse(code)
	var area := square(box)
	if paper == null or info.is_empty() or area.size.x <= 0.0:
		return
	var art := Painter.new(paper, area.position, area.size.x / 100.0, info)
	art.draw_ferry()


class Painter:
	extends RefCounted

	const INK := Color("694634")
	const OLIVE := Color("616442")
	const LEAF := Color("78834d")
	const LEAF_LIGHT := Color("c5bd72")
	const CREAM := Color("f5d99a")
	const PALE := Color("ffe9af")
	const WOOD := Color("895b36")
	const HONEY := Color("d5a05b")
	const WATER := Color("668a79")
	const WATER_LIGHT := Color("a9c3a1")

	var page: Control
	var origin: Vector2
	var zoom: float
	var seed: String
	var emblem: int
	var dye: String
	var shape: int
	var marks: int
	var pattern: int
	var petal_dark: Color
	var petal_light: Color
	var flag_colour: Color
	# The same painter can measure its local geometry without a Control.
	var tracking := false
	var bounds := Rect2()
	var has_ink := false

	func _init(p: Control, at: Vector2, scale: float, info: Dictionary) -> void:
		page = p
		origin = at
		zoom = scale
		seed = info.seed
		emblem = info.emblem
		dye = info.dye
		shape = BOOK.gene(seed, BOOK.SHAPE)
		marks = BOOK.gene(seed, BOOK.MARKS)
		pattern = BOOK.PATTERNS[marks]
		petal_dark = DARKS[marks].lerp(INK, 0.12)
		petal_light = LIGHTS[marks].lerp(PALE, 0.13)
		flag_colour = DYES[dye] if dye != "none" else LEAF.lerp(petal_dark, 0.30)

	func _at(p: Vector2) -> Vector2:
		return origin + p * zoom

	func _points(points: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in points:
			out.append(_at(p))
		return out

	func _record(points: PackedVector2Array, padding := 0.0) -> void:
		if not tracking or points.is_empty():
			return
		var b := Rect2(points[0], Vector2.ZERO)
		for p in points:
			b = b.expand(p)
		b = b.grow(padding)
		bounds = bounds.merge(b) if has_ink else b
		has_ink = true

	func _stroke(points: PackedVector2Array, c: Color, width := 0.9, alpha := 1.0) -> void:
		if points.size() < 2:
			return
		_record(points, width * 0.5)
		if page != null:
			page.draw_polyline(_points(points), Color(c.r, c.g, c.b, c.a * alpha), width * zoom, true)

	func _wash(points: PackedVector2Array, low: Color, high: Color, alpha := 1.0) -> void:
		if points.size() < 3:
			return
		_record(points)
		if page == null:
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
			var light := clampf(0.91 - 0.52 * t.y - 0.19 * t.x + 0.022 * sin(p.x * 0.8 + p.y * 0.5), 0.0, 1.0)
			var c := low.lerp(high, light)
			c.a *= alpha
			colors.append(c)
		page.draw_polygon(_points(points), colors)

	func _paint(points: PackedVector2Array, low: Color, high: Color, width := 0.95) -> void:
		_wash(points, low, high)
		var rim := points.duplicate()
		if not rim.is_empty():
			rim.append(rim[0])
		_stroke(rim, INK, width, 0.77)

	func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, count := 12) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in count + 1:
			out.append(a.bezier_interpolate(b, c, d, float(i) / count))
		return out

	func _path(segments: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for s in segments:
			var arc := _curve(s[0], s[1], s[2], s[3], 9)
			for i in range(0 if out.is_empty() else 1, arc.size()):
				out.append(arc[i])
		if out.size() > 2 and out[0].is_equal_approx(out[-1]):
			out.resize(out.size() - 1)
		return out

	func _oval(at: Vector2, radius: Vector2, angle: float, low: Color, high: Color,
			edge := false, alpha := 1.0) -> void:
		var p := PackedVector2Array()
		for i in 20:
			var a := TAU * float(i) / 20.0
			p.append(at + (Vector2(cos(a), sin(a)) * radius).rotated(angle))
		_wash(p, low, high, alpha)
		if edge:
			p.append(p[0])
			_stroke(p, INK, 0.87, alpha * 0.74)

	func _dot(p: Vector2, radius: float, c: Color, alpha := 1.0) -> void:
		_record(PackedVector2Array([p]), radius)
		if page != null:
			page.draw_circle(_at(p), radius * zoom, Color(c.r, c.g, c.b, c.a * alpha), true, -1.0, true)

	func _leaf(a: Vector2, b: Vector2, bend: Vector2, width: float) -> void:
		var side := (b - a).normalized().orthogonal()
		var left := _curve(a, bend + side * width, b + side * width * 0.22, b)
		var right := _curve(a, bend - side * width, b - side * width * 0.22, b)
		var poly := left.duplicate()
		for i in range(right.size() - 2, 0, -1):
			poly.append(right[i])
		_wash(poly, LEAF, LEAF_LIGHT)
		_stroke(left, OLIVE, 0.83, 0.81)
		_stroke(right, OLIVE, 0.83, 0.81)
		_stroke(_curve(a, bend, bend, b), CREAM, 0.72, 0.90)

	func _petal(at: Vector2, direction: Vector2, length: float, width: float, light: Color) -> void:
		var side := direction.orthogonal()
		var tip := at + direction * length
		var p := _path([
			[at, at + direction * length * 0.38 + side * width, tip + side * width * 0.56, tip],
			[tip, tip - side * width * 0.70, at + direction * length * 0.32 - side * width, at]])
		_paint(p, petal_dark, light, 0.83)
		_stroke(_curve(at, at + direction * length * 0.30, tip - direction * length * 0.18, tip), CREAM, 0.56, 0.62)
		if pattern == 1:
			_dot(at + direction * length * 0.64 + side * width * 0.18, 0.62, petal_dark, 0.94)
		elif pattern == 2:
			_stroke(_curve(at + direction * length * 0.19, at + direction * length * 0.35 + side * width * 0.18,
				tip - direction * length * 0.28, tip - direction * length * 0.19), petal_dark, 0.68, 0.85)
		elif pattern == 3:
			_stroke(_curve(tip - direction * 0.8 + side * width * 0.32, tip + side * width * 0.18,
				tip - side * width * 0.18, tip - direction * 0.8 - side * width * 0.32, 7), petal_dark, 0.85, 0.88)

	func _blossom(at: Vector2) -> void:
		# The seed's shape controls the silhouette, while its marks tint the rim.
		if shape == 0 or shape == 3:
			var light := petal_light.lerp(PALE, 0.48) if shape == 3 else petal_light
			for i in 3:
				var a := -PI * 0.5 + (float(i) - 1.0) * 0.66
				var dir := Vector2(cos(a), sin(a))
				_petal(at + Vector2(0, 3), dir, 10.0 if i == 1 else 8.0, 3.7, light)
			# The front petals join into the gently rolled cup.
			var cup := _path([
				[at + Vector2(-9,-1), at + Vector2(-8,5), at + Vector2(-4,9), at + Vector2(0,9)],
				[at + Vector2(0,9), at + Vector2(5,9), at + Vector2(8,4), at + Vector2(9,-1)],
				[at + Vector2(9,-1), at + Vector2(5,2), at + Vector2(1,3), at + Vector2(0,2)],
				[at + Vector2(0,2), at + Vector2(-3,3), at + Vector2(-6,1), at + Vector2(-9,-1)]])
			_paint(cup, petal_dark, light, 0.95)
			_stroke(_curve(at + Vector2(-8,0), at + Vector2(-4,3), at + Vector2(4,4), at + Vector2(8,0)), CREAM, 0.9, 0.9)
			_stroke(_curve(at + Vector2(-3,3), at + Vector2(-2,5), at + Vector2(-1,7), at + Vector2(0,8)), petal_dark, 0.7, 0.75)
			_dot(at + Vector2(0,0), 1.3, HONEY)
			return
		if shape == 1 or shape == 2:
			var w := 8.5 if shape == 1 else 7.0
			var shoulder := 7.8 if shape == 2 else 5.0
			var bell := _path([
				[at + Vector2(0,-8), at + Vector2(-shoulder,-8), at + Vector2(-shoulder,-2), at + Vector2(-w,5)],
				[at + Vector2(-w,5), at + Vector2(-3,8), at + Vector2(4,8), at + Vector2(w,5)],
				[at + Vector2(w,5), at + Vector2(shoulder,-1), at + Vector2(shoulder,-8), at + Vector2(0,-8)]])
			_paint(bell, petal_dark, petal_light)
			_stroke(_curve(at + Vector2(-w,5), at + Vector2(-4,2), at + Vector2(4,2), at + Vector2(w,5)), CREAM, 1.2, 0.88)
			for i in [-1.0, 1.0]:
				_stroke(_curve(at + Vector2(i * 2,-6), at + Vector2(i * 4,-2), at + Vector2(i * 4,2), at + Vector2(i * 5,4)), petal_dark, 0.7, 0.72)
			_dot(at + Vector2(0,5), 1.5, HONEY)
			return
		if shape == 5:
			for tier in 4:
				var y := 6.0 - float(tier) * 4.4
				for j in (3 if tier < 2 else 2):
					var x := (float(j) - (1.0 if tier < 2 else 0.5)) * (4.0 - tier * 0.45)
					_oval(at + Vector2(x, y), Vector2(3.2, 2.7), -0.30, petal_dark, petal_light, true)
			_dot(at + Vector2(0,-9), 1.5, petal_light)
			return
		var count := 10 if shape == 4 else (6 if shape == 3 else 5)
		for i in count:
			var a := -PI * 0.5 + TAU * float(i) / count
			var direction := Vector2(cos(a), sin(a))
			var length := 9.0 if shape == 4 else 8.0
			var width := 2.0 if shape == 4 else 4.3
			_petal(at + direction * 0.9, direction, length, width, petal_light)
		_oval(at, Vector2(2.5, 2.2), 0.0, WOOD, HONEY, true)
		_dot(at + Vector2(-0.6,-0.6), 0.9, PALE)

	func _pennant() -> void:
		# Whipped twig, cloth and its small stitched emblem.
		var peg := _curve(Vector2(27,59), Vector2(28,48), Vector2(25,34), Vector2(26,27))
		_stroke(peg, INK, 2.6, 0.90)
		_stroke(peg, HONEY, 1.4, 0.98)
		_dot(Vector2(26,26), 1.7, HONEY)
		var cloth := _path([
			[Vector2(26,29),Vector2(21,28),Vector2(15,33),Vector2(9,32)],
			[Vector2(9,32),Vector2(11,34),Vector2(13,35),Vector2(14,36)],
			[Vector2(14,36),Vector2(12,38),Vector2(11,40),Vector2(10,41)],
			[Vector2(10,41),Vector2(16,42),Vector2(21,37),Vector2(26,39)],
			[Vector2(26,39),Vector2(26,36),Vector2(26,32),Vector2(26,29)]])
		_paint(cloth, flag_colour.lerp(INK, 0.22), flag_colour.lerp(CREAM, 0.46), 0.95)
		_stroke(_curve(Vector2(12,33),Vector2(17,34),Vector2(21,30),Vector2(25,31)), CREAM, 0.67, 0.84)
		var mark := Vector2(19.5,35.5)
		if emblem == 0:
			for i in 2:
				var p := mark + Vector2(0, -0.9 + i * 1.8)
				_stroke(_curve(p + Vector2(-3,0),p + Vector2(-1,-1.4),p + Vector2(1,1.4),p + Vector2(3,0),6), PALE, 0.75)
		elif emblem == 1:
			_oval(mark + Vector2(0,0.8), Vector2(1.55,2.0), 0.0, INK, HONEY)
			_stroke(_curve(mark + Vector2(-2,-0.3),mark + Vector2(-1,-2.0),mark + Vector2(1,-2.0),mark + Vector2(2,-0.3),6), PALE, 0.8)
		else:
			for i in 5:
				var a := TAU * float(i) / 5.0
				_dot(mark + Vector2(cos(a), sin(a)) * 1.55, 0.85, PALE)
			_dot(mark, 0.75, HONEY)
		for y in [30.5, 38.0]:
			_stroke(PackedVector2Array([Vector2(24.5,y),Vector2(27.5,y + 0.5)]), CREAM, 1.0)

	func _boat() -> void:
		# A bent leaf, seen across its rolled rim. The bow points right.
		var hull := _path([
			[Vector2(9,57),Vector2(23,56),Vector2(45,65),Vector2(70,53)],
			[Vector2(70,53),Vector2(80,49),Vector2(87,45),Vector2(94,39)],
			[Vector2(94,39),Vector2(87,59),Vector2(73,70),Vector2(48,76)],
			[Vector2(48,76),Vector2(31,79),Vector2(16,70),Vector2(9,57)]])
		_paint(hull, OLIVE, LEAF_LIGHT, 1.30)
		var inner := _path([
			[Vector2(11,57),Vector2(28,54),Vector2(44,61),Vector2(65,54)],
			[Vector2(65,54),Vector2(79,50),Vector2(88,45),Vector2(93,40)],
			[Vector2(93,40),Vector2(81,56),Vector2(68,63),Vector2(47,67)],
			[Vector2(47,67),Vector2(30,68),Vector2(17,63),Vector2(11,57)]])
		_wash(inner, LEAF, LEAF_LIGHT, 0.92)
		_stroke(_curve(Vector2(10,57),Vector2(29,54),Vector2(55,71),Vector2(93,40)), CREAM, 1.8, 0.95)
		_stroke(_curve(Vector2(17,66),Vector2(39,79),Vector2(70,68),Vector2(86,51)), OLIVE, 1.3, 0.82)
		for i in 5:
			var p := Vector2(26 + i * 10.0, 68.5 - i * 2.5)
			_stroke(_curve(p, p + Vector2(1,-2), p + Vector2(3,-5), p + Vector2(5,-7), 7), CREAM, 0.77, 0.77)
			_stroke(_curve(p, p + Vector2(-1,2), p + Vector2(1,4), p + Vector2(4,5), 7), OLIVE, 0.66, 0.65)

	func _pot_and_flower() -> void:
		# Woven coir pot and soil, with the living cutting rising out of it.
		var pot := _path([
			[Vector2(42,48),Vector2(45,54),Vector2(44,60),Vector2(48,61)],
			[Vector2(48,61),Vector2(53,63),Vector2(58,61),Vector2(60,59)],
			[Vector2(60,59),Vector2(61,55),Vector2(62,51),Vector2(63,48)],
			[Vector2(63,48),Vector2(55,46),Vector2(48,46),Vector2(42,48)]])
		_paint(pot, WOOD, HONEY, 1.0)
		for y in [53.0, 57.0, 60.0]:
			_stroke(_curve(Vector2(45,y),Vector2(50,y + 1.3),Vector2(57,y + 1.1),Vector2(60,y - 0.4), 8), CREAM, 0.7, 0.65)
		_oval(Vector2(52.5,48), Vector2(10.7,3.4), -0.02, WOOD, HONEY, true)
		_oval(Vector2(52.5,47.7), Vector2(8.6,2.0), -0.02, INK, WOOD)
		var top := Vector2(55, 31)
		var end := top + Vector2(0, -7) if shape in [1, 2, 5] else top
		var stem := _curve(Vector2(52,47),Vector2(48,41),Vector2(56,36),end)
		_stroke(stem, OLIVE, 2.0, 0.92)
		_stroke(stem, LEAF_LIGHT, 0.9, 0.91)
		_leaf(Vector2(51,42),Vector2(42,36),Vector2(45,36),3.0)
		_leaf(Vector2(53,39),Vector2(63,36),Vector2(61,36),3.0)
		_blossom(top)

	func _visitor() -> void:
		# A light damselfly above the bow. Its translucent wings leave the
		# paper showing through, with a fine vein down each blade.
		var at := Vector2(79,25)
		for side: float in [-1.0, 1.0]:
			for k in 2:
				var tip := at + Vector2(-5.0 + float(k) * 8.0, side * (6.5 + float(k) * 0.5))
				var d := tip - at
				_oval(at.lerp(tip, 0.60), Vector2(d.length() * 0.48, 1.55), d.angle(), WATER, PALE, false, 0.65)
				_stroke(_curve(at, at + d * 0.3, tip - d * 0.2, tip, 7), WATER, 0.66, 0.74)
		_stroke(_curve(at + Vector2(-5,2),at + Vector2(-2,1),at + Vector2(2,-1),at + Vector2(4,-1),8), INK, 1.8, 0.90)
		_dot(at + Vector2(4,-1), 1.5, WATER)
		_dot(at + Vector2(4.4,-1.5), 0.55, PALE)

	func draw_ferry() -> void:
		# Broken watercolour reflections sit underneath the curved leaf.
		for i in 3:
			_oval(Vector2(49 + i * 0.6, 77 + i * 0.7), Vector2(34 - i * 3, 4.2 - i * 0.5), -0.08, INK, INK, false, 0.035)
		for i in 5:
			var p := Vector2(13 + i * 15.0, 82 + 2.0 * sin(float(i) * 1.6))
			_stroke(_curve(p, p + Vector2(3,-1.2), p + Vector2(7,1.2), p + Vector2(11,0), 8), WATER, 0.90, 0.72)
		_stroke(_curve(Vector2(34,89),Vector2(39,87),Vector2(45,89),Vector2(49,88)), WATER_LIGHT, 1.1, 0.76)
		_stroke(_curve(Vector2(62,87),Vector2(66,85),Vector2(70,87),Vector2(75,85)), flag_colour, 1.3, 0.54)
		_boat()
		_pennant()
		_pot_and_flower()
		_visitor()
