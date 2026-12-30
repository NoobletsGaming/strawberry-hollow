extends RefCounted
## Watercolour of the marked skiff and its small visitors. Draw only in
## Control._draw(). The page, timing and saved memory belong to the caller.

const PRESS := preload("res://features/hollow/glen/rain/print_ink.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const DYES := {"none": Color("b88653"), "bilberry": Color("485a9e"),
	"marigold": Color("cb702f"), "lilac": Color("ab88c4")}
const DARKS := [Color("b84d3d"), Color("aa691d"), Color("74549c"),
	Color("a77f47"), Color("a44873"), Color("438365")]

## rain:<side>:<seed line>:<emblem>:<dye>:<watched cup>
static func parse(code: String) -> Dictionary:
	var p := code.split(":")
	if p.size() != 6 or p[0] != "rain" or p[1] not in ["0", "1"] or not BOOK.valid(p[2]) \
			or p[3] not in ["0", "1", "2"] or not DYES.has(p[4]) or p[5] not in ["0", "1"]:
		return {}
	return {"side": int(p[1]), "line": p[2], "emblem": int(p[3]), "dye": p[4], "watched": p[5] == "1"}

static func square(box: Rect2) -> Rect2:
	if not box.position.is_finite() or not box.size.is_finite() or box.size.x <= 0.0 or box.size.y <= 0.0:
		return Rect2()
	var side := minf(box.size.x, box.size.y)
	return Rect2(box.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side)

static func draw_keepsake(paper: Control, code: String, box: Rect2) -> void:
	if code.begins_with("rain:garden:"):
		PRESS.draw_keepsake(paper,code,box)
		return
	var info := parse(code)
	var area := square(box)
	if paper == null or info.is_empty() or area.size.x <= 0.0:
		return
	var painter := Painter.new(paper, area.position, area.size.x / 100.0, info)
	painter.draw_study()

class Painter:
	extends RefCounted

	const INK := Color("694634")
	const CREAM := Color("f6dca4")
	const PALE := Color("ffe9af")
	const WOOD := Color("895b36")
	const HONEY := Color("d5a05b")
	const OLIVE := Color("616442")
	const LEAF := Color("78834d")
	const LEAF_LIGHT := Color("c5bd72")
	const WATER := Color("668a79")
	const WATER_LIGHT := Color("b8d1aa")
	const FROG := Color("68824a")
	const FROG_LIGHT := Color("b7b773")

	var page: Control
	var origin: Vector2
	var zoom: float
	var side: int
	var emblem: int
	var watched: bool
	var flag: Color
	var paper_tint: Color
	# Optional measurement in the 100-unit authoring square.
	var tracking := false
	var bounds := Rect2()
	var has_ink := false

	func _init(p: Control, at: Vector2, scale: float, info: Dictionary) -> void:
		page = p
		origin = at
		zoom = scale
		side = info.side
		emblem = info.emblem
		watched = info.watched
		var marks := BOOK.gene(info.line, BOOK.MARKS)
		paper_tint = (DARKS[marks] as Color).lerp(HONEY, 0.76)
		flag = DYES[info.dye] if info.dye != "none" else LEAF.lerp(DARKS[marks], 0.30)

	func _at(p: Vector2) -> Vector2:
		return origin + p * zoom

	func _points(points: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in points:
			out.append(_at(p))
		return out

	func _record(points: PackedVector2Array, padding: float = 0.0) -> void:
		if not tracking or points.is_empty():
			return
		var b := Rect2(points[0], Vector2.ZERO)
		for p in points:
			b = b.expand(p)
		b = b.grow(padding)
		bounds = bounds.merge(b) if has_ink else b
		has_ink = true

	func _fade(c: Color, alpha: float) -> Color:
		return Color(c.r, c.g, c.b, c.a * alpha)

	func _stroke(points: PackedVector2Array, c: Color, width: float, alpha: float = 1.0) -> void:
		if points.size() < 2:
			return
		_record(points, width * 0.5)
		if page != null:
			page.draw_polyline(_points(points), _fade(c, alpha), width * zoom, true)

	func _wash(points: PackedVector2Array, low: Color, high: Color, alpha: float = 1.0) -> void:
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
			colors.append(_fade(low.lerp(high, light), alpha))
		page.draw_polygon(_points(points), colors)

	func _paint(points: PackedVector2Array, low: Color, high: Color, width: float = 1.0, alpha: float = 1.0) -> void:
		_wash(points, low, high, alpha)
		var rim := points.duplicate()
		if not rim.is_empty():
			rim.append(rim[0])
		_stroke(rim, INK, width, 0.77 * alpha)

	func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, count: int = 10) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in range(count + 1):
			out.append(a.bezier_interpolate(b, c, d, float(i) / float(count)))
		return out

	func _path(points: Array) -> PackedVector2Array:
		var out := PackedVector2Array([points[0]])
		for i in range(1, points.size(), 3):
			var arc := _curve(out[-1], points[i], points[i + 1], points[i + 2], 8)
			for j in range(1, arc.size()):
				out.append(arc[j])
		if out.size() > 2 and out[0].is_equal_approx(out[-1]):
			out.resize(out.size() - 1)
		return out

	func _oval(at: Vector2, radius: Vector2, angle: float, low: Color, high: Color, edge: bool = false, alpha: float = 1.0) -> void:
		var p := PackedVector2Array()
		for i in range(20):
			var a := TAU * float(i) / 20.0
			p.append(at + (Vector2(cos(a), sin(a)) * radius).rotated(angle))
		if edge:
			_paint(p, low, high, 0.80, alpha)
		else:
			_wash(p, low, high, alpha)

	func _dot(at: Vector2, radius: float, color: Color, alpha: float = 1.0) -> void:
		_record(PackedVector2Array([at - Vector2.ONE * radius, at + Vector2.ONE * radius]))
		if page != null:
			page.draw_circle(_at(at), radius * zoom, _fade(color, alpha), true, -1.0, true)

	func _line(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color, width: float, alpha: float = 1.0) -> void:
		_stroke(_curve(a, b, c, d), color, width, alpha)

	func _pool_and_bank() -> void:
		# An uneven pool wash and its two shallow branches leave the paper visible.
		var pool := _path([Vector2(9,40), Vector2(23,31), Vector2(52,33), Vector2(68,37),
			Vector2(83,38), Vector2(96,44), Vector2(96,55), Vector2(97,70), Vector2(93,82), Vector2(80,87),
			Vector2(65,93), Vector2(38,92), Vector2(20,88), Vector2(10,83), Vector2(5,70), Vector2(9,40)])
		_wash(pool, WATER, WATER_LIGHT, 0.32)
		for i in range(5):
			var p := Vector2(12 + i * 15.5, 79 + 1.5 * sin(float(i) * 1.8))
			_line(p, p + Vector2(3,-1.5), p + Vector2(7,1.0), p + Vector2(11,-0.5), WATER, 0.85, 0.72)
		_line(Vector2(22,39), Vector2(29,37), Vector2(33,40), Vector2(40,38), WATER_LIGHT, 1.4, 0.84)
		_line(Vector2(44,36), Vector2(49,35), Vector2(53,37), Vector2(58,36), WATER, 0.80, 0.62)
		var bank := _path([Vector2(8,15), Vector2(15,12), Vector2(20,12), Vector2(25,16),
			Vector2(32,19), Vector2(40,20), Vector2(48,22), Vector2(45,25), Vector2(41,27), Vector2(36,27),
			Vector2(42,29), Vector2(47,29), Vector2(53,27), Vector2(49,32), Vector2(43,34), Vector2(37,33),
			Vector2(29,32), Vector2(25,28), Vector2(21,26), Vector2(17,23), Vector2(12,26), Vector2(8,28)])
		_wash(bank, WOOD, LEAF_LIGHT, 0.66)
		_stroke(bank, OLIVE, 0.95, 0.65)
		_line(Vector2(9,19), Vector2(18,16), Vector2(22,23), Vector2(31,24), WOOD, 1.0, 0.65)
		_line(Vector2(13,23), Vector2(19,19), Vector2(22,26), Vector2(29,28), CREAM, 0.8, 0.78)
		# A cupped leaf spills into two water courses. One catches more light.
		var leaf := _path([Vector2(22,16), Vector2(27,12), Vector2(33,13), Vector2(38,16),
			Vector2(34,20), Vector2(29,22), Vector2(24,20), Vector2(23,19), Vector2(22,18), Vector2(22,16)])
		_paint(leaf, LEAF, LEAF_LIGHT, 0.83, 0.90)
		_line(Vector2(23,17), Vector2(29,16), Vector2(33,18), Vector2(37,16), CREAM, 0.75, 0.90)
		for branch in range(2):
			var end := Vector2(30,39) if branch == 0 else Vector2(49,34)
			var strength := 0.88 if branch == side else 0.45
			_line(Vector2(36,20), Vector2(36,26), end + Vector2(-2,-4), end, WATER, 1.3, strength)
			_dot(end + Vector2(0,1.2), 1.05, WATER_LIGHT, strength)
			_line(end + Vector2(-3,2), end + Vector2(-1,1), end + Vector2(2,3), end + Vector2(4,2), WATER, 0.85, strength)
		# Half-submerged pebbles and the two small water levels on the bank.
		_oval(Vector2(44,30), Vector2(3.3,1.55), -0.18, WOOD, CREAM, true, 0.75)
		_oval(Vector2(52,32), Vector2(2.4,1.1), 0.12, OLIVE, LEAF_LIGHT, true, 0.66)
		_line(Vector2(40,33),Vector2(43,32.6),Vector2(46,33.4),Vector2(48,33), WATER, 0.78, 0.76)
		_line(Vector2(49,36),Vector2(52,35.6),Vector2(56,36.2),Vector2(59,35.4), WATER, 0.78, 0.62)

	func _prints() -> void:
		# Wet pads and the fine toes left on the bank after the little hop.
		for i in range(3):
			var at := Vector2(17 + i * 9.0, 88 - i * 1.9 + (1.6 if i % 2 == 0 else -1.6))
			_oval(at, Vector2(2.1,1.25), -0.32, WATER, WATER_LIGHT, false, 0.72)
			for toe in range(3):
				var p := at + Vector2(2.4 + 0.45 * float(toe), (float(toe) - 1.0) * 1.65)
				_oval(p, Vector2(1.35,0.57), (float(toe) - 1.0) * 0.32, WATER, WATER_LIGHT, false, 0.65)

	func _boat_back() -> void:
		# The angular paper creases sit inside a rounded, rolled rim.
		var inside := _path([Vector2(10,58), Vector2(22,54), Vector2(33,58), Vector2(42,58),
			Vector2(55,56), Vector2(64,51), Vector2(73,48), Vector2(67,56), Vector2(55,65), Vector2(40,69),
			Vector2(27,70), Vector2(16,64), Vector2(10,58)])
		_paint(inside, WOOD, CREAM, 1.20)
		# The folded corners show the warm underside of the sheet.
		_paint(PackedVector2Array([Vector2(11,58),Vector2(24,57),Vector2(28,64)]), WOOD, HONEY, 0.78)
		_stroke(PackedVector2Array([Vector2(11,58),Vector2(28,64),Vector2(40,61)]), CREAM, 0.78, 0.92)
		_paint(PackedVector2Array([Vector2(58,56),Vector2(73,48),Vector2(65,59)]), WOOD, CREAM, 0.82)
		_line(Vector2(11,58), Vector2(27,57), Vector2(41,63), Vector2(72,49), PALE, 1.45, 0.95)
		# A woven seat bridges the folds.
		var seat := PackedVector2Array([Vector2(32,60),Vector2(48,57),Vector2(57,59),Vector2(42,63)])
		_paint(seat, WOOD, HONEY, 0.85)
		for i in range(3):
			var p := Vector2(35 + i * 3.0, 60.5 - i * 0.35)
			_line(p, p + Vector2(2,-0.5), p + Vector2(4,-1), p + Vector2(6,-1.1), CREAM, 0.65, 0.82)

	func _cup() -> void:
		# The familiar acorn cap fits in the bow, its rim still holding water.
		var cup := _path([Vector2(62,52),Vector2(62,56),Vector2(64,58),Vector2(67,58),
			Vector2(70,58),Vector2(71,55),Vector2(72,51),Vector2(69,49),Vector2(64,49),Vector2(62,52)])
		_paint(cup, WOOD, HONEY, 0.80)
		_oval(Vector2(67,51.3), Vector2(5.0,1.9), -0.05, WOOD, CREAM, true)
		_oval(Vector2(67,51.2), Vector2(3.7,1.15), -0.05, WATER, WATER_LIGHT)
		for i in range(3):
			var x := 64.5 + i * 2.1
			_line(Vector2(x,54),Vector2(x + 0.5,55),Vector2(x + 1.0,56),Vector2(x + 1.5,55.8), INK, 0.55, 0.65)

	func _frog() -> void:
		# The head and both eyes turn toward the answering beetle on the water.
		var back := _path([Vector2(34,54),Vector2(34,49),Vector2(40,46),Vector2(46,47),
			Vector2(52,45),Vector2(57,49),Vector2(58,54),Vector2(57,59),Vector2(49,61),Vector2(42,61),
			Vector2(37,61),Vector2(34,58),Vector2(34,54)])
		_paint(back, FROG, FROG_LIGHT, 1.05)
		_oval(Vector2(42,56.2),Vector2(6.1,3.9),-0.35,FROG, FROG_LIGHT,true)
		_line(Vector2(38,58),Vector2(41,57),Vector2(44,58),Vector2(47,57), CREAM, 0.82, 0.84)
		for i in range(7):
			var p := Vector2(38 + float(i % 4) * 2.1, 50.2 + float(i / 4) * 1.6 + 0.65 * sin(float(i) * 2.1))
			_dot(p, 0.60 + 0.12 * float(i % 2), OLIVE, 0.73)
		var head := _path([Vector2(47,50),Vector2(46,46),Vector2(49,43),Vector2(53,44),
			Vector2(57,42),Vector2(60,45),Vector2(63,47),Vector2(65,48),Vector2(63,51),Vector2(60,53),
			Vector2(56,56),Vector2(50,55),Vector2(47,50)])
		_paint(head, FROG, FROG_LIGHT, 1.0)
		var chin := _path([Vector2(50,52),Vector2(54,53),Vector2(60,52),Vector2(63,49),
			Vector2(62,53),Vector2(57,56),Vector2(53,55),Vector2(52,55),Vector2(51,54),Vector2(50,52)])
		_wash(chin, HONEY, CREAM, 0.88)
		_line(Vector2(54,52),Vector2(57,52.5),Vector2(61,51),Vector2(63,49.5), INK, 0.72, 0.85)
		_dot(Vector2(61.3,47.3), 0.68, INK)
		# Far eye first, then the nearer warm iris and its rightward pupil.
		_oval(Vector2(50.3,44.2),Vector2(2.35,2.3),-0.2,FROG,FROG_LIGHT,true)
		_oval(Vector2(51.1,44.0),Vector2(1.22,1.25),0,INK,HONEY)
		_oval(Vector2(55.4,43.9),Vector2(3.5,3.0),-0.15,FROG,FROG_LIGHT,true)
		_oval(Vector2(56.1,44.0),Vector2(2.25,2.00),-0.15,WOOD,HONEY)
		_oval(Vector2(57.0,44.1),Vector2(1.15,1.30),0,INK,Color("473c26"))
		_dot(Vector2(56.6,43.5), 0.57, PALE)
		# Forefoot rests on the seat edge.
		_line(Vector2(49,53),Vector2(49,57),Vector2(53,58),Vector2(55,59), FROG, 2.6, 0.98)
		for i in range(3):
			_line(Vector2(54,59),Vector2(55,59),Vector2(56,59 + i * 0.65),Vector2(57,59 + i * 0.75), OLIVE, 0.65, 0.90)

	func _boat_front() -> void:
		var hull := _path([Vector2(10,58),Vector2(22,62),Vector2(31,65),Vector2(41,65),
			Vector2(54,63),Vector2(64,56),Vector2(73,48),Vector2(70,58),Vector2(62,68),Vector2(50,73),
			Vector2(38,79),Vector2(22,75),Vector2(16,68),Vector2(13,64),Vector2(11,61),Vector2(10,58)])
		_paint(hull, WOOD.lerp(paper_tint, 0.42), CREAM, 1.25)
		_line(Vector2(11,58),Vector2(29,65),Vector2(44,69),Vector2(72,49), PALE, 1.65, 0.94)
		_line(Vector2(17,68),Vector2(29,73),Vector2(42,73),Vector2(51,72), WOOD, 0.90, 0.78)
		_line(Vector2(51,72),Vector2(58,68),Vector2(65,59),Vector2(70,53), WOOD, 0.95, 0.72)
		_stroke(PackedVector2Array([Vector2(16,64),Vector2(27,69),Vector2(34,70),Vector2(41,65)]), WOOD, 0.80, 0.74)
		_stroke(PackedVector2Array([Vector2(41,65),Vector2(50,72),Vector2(59,65),Vector2(65,57)]), CREAM, 0.85, 0.85)
		for stitch in range(4):
			var p := Vector2(52 + stitch * 2.3, 69.0 - stitch * 1.6)
			_line(p + Vector2(-0.65,0.7),p + Vector2(-0.2,0.3),p + Vector2(0.2,-0.3),p + Vector2(0.65,-0.7), WOOD, 0.58, 0.70)
		# The player's small flag repeats the mark used on the ferry.
		_line(Vector2(21,62),Vector2(22,55),Vector2(20,47),Vector2(21,40), WOOD, 1.8)
		_dot(Vector2(21,40), 1.4, HONEY)
		var cloth := _path([Vector2(21,41),Vector2(17,40),Vector2(13,44),Vector2(9,43),
			Vector2(11,45),Vector2(12,46),Vector2(13,47),Vector2(12,49),Vector2(10,50),Vector2(10,51),
			Vector2(14,52),Vector2(18,48),Vector2(21,49),Vector2(22,46),Vector2(22,43),Vector2(21,41)])
		_paint(cloth, flag.lerp(INK, 0.22), flag.lerp(CREAM, 0.46), 0.90)
		var at := Vector2(16.2,46.5)
		if emblem == 0:
			for i in range(2):
				var p := at + Vector2(0, -0.9 + i * 1.8)
				_line(p + Vector2(-2.5,0), p + Vector2(-1,-1), p + Vector2(1,1), p + Vector2(2.5,0), PALE, 0.70)
		elif emblem == 1:
			_oval(at + Vector2(0,0.5),Vector2(1.35,1.7),0,WOOD,HONEY)
			_line(at + Vector2(-1.7,0),at + Vector2(-1,-1.9),at + Vector2(1,-1.9),at + Vector2(1.7,0), PALE, 0.70)
		else:
			for i in range(5):
				var a := TAU * float(i) / 5.0
				_dot(at + Vector2(cos(a),sin(a)) * 1.45, 0.75, PALE)
			_dot(at, 0.65, HONEY)

	func _local(at: Vector2, angle: float, p: Vector2) -> Vector2:
		return at + p.rotated(angle)

	func _beetle(at: Vector2, angle: float, dark: Color, light: Color) -> void:
		# Folded paddle feet and a low, glossy split case. The near eye glances
		# back toward the frog, while the antennae continue to point forward.
		for side_value: float in [-1.0, 1.0]:
			for leg in range(3):
				var x := -3.4 + float(leg) * 3.1
				var a := _local(at, angle, Vector2(x, side_value * 1.7))
				var b := _local(at, angle, Vector2(x - 1.0, side_value * 4.0))
				var c := _local(at, angle, Vector2(x - 3.3, side_value * 5.5))
				_line(a, a.lerp(b,0.7), b, c, INK, 0.95, 0.92)
				if leg > 0:
					_oval(c,Vector2(1.7,0.75),angle - side_value * 0.55,WOOD,CREAM)
		_oval(_local(at,angle,Vector2(-0.8,0)),Vector2(6.4,3.7),angle,dark,light,true)
		_line(_local(at,angle,Vector2(-6.1,0)),_local(at,angle,Vector2(-3,-0.5)),
			_local(at,angle,Vector2(1,-0.5)),_local(at,angle,Vector2(4.5,0)), INK, 0.74, 0.84)
		_line(_local(at,angle,Vector2(-4.8,-1.7)),_local(at,angle,Vector2(-2,-3)),
			_local(at,angle,Vector2(0,-3)),_local(at,angle,Vector2(2,-2)), CREAM, 0.75, 0.88)
		_dot(_local(at,angle,Vector2(-2.8,1.6)), 0.82, HONEY)
		_oval(_local(at,angle,Vector2(4.7,0)),Vector2(2.8,2.8),angle,WOOD,light,true)
		_oval(_local(at,angle,Vector2(4.3,-1.45)),Vector2(1.35,1.30),angle,WOOD,HONEY)
		_oval(_local(at,angle,Vector2(3.9,-1.45)),Vector2(0.88,1.02),angle,INK,Color("473c26"))
		_dot(_local(at,angle,Vector2(3.65,-1.9)), 0.48, PALE)
		for s: float in [-1.0,1.0]:
			_line(_local(at,angle,Vector2(6.1,s * 0.9)),_local(at,angle,Vector2(7.2,s * 1.3)),
				_local(at,angle,Vector2(8.0,s * 2.0)),_local(at,angle,Vector2(8.7,s * 2.2)), INK, 0.68, 0.90)

	func draw_study() -> void:
		_pool_and_bank()
		_prints()
		var first := Vector2(85,50.5)
		var second := Vector2(86,69.0)
		for i in range(2):
			var at := first if i == 0 else second
			var ang := -0.15 if i == 0 else 0.17
			var start := Vector2(72.5,50.5) if i == 0 else Vector2(71,54.0)
			var end := _local(at,ang,Vector2(-5.4,0))
			var rope := _curve(start,start.lerp(end,0.32) + Vector2(0,1.8),start.lerp(end,0.70) + Vector2(0,1.8),end)
			_stroke(rope, INK, 1.15, 0.87)
			_stroke(rope, CREAM, 0.49, 0.85)
			_line(at + Vector2(-7,6),at + Vector2(-3,5),at + Vector2(2,7),at + Vector2(6,6), WATER, 0.85, 0.68)
		_boat_back()
		if watched:
			_cup()
		_frog()
		_boat_front()
		_beetle(first,-0.15,Color("286971"),Color("78b5a0"))
		_beetle(second,0.17,Color("454a87"),Color("95a7c3"))
