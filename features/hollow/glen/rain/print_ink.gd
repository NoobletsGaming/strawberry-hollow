extends RefCounted
## A pair of pressed flowers across a little creek. Draw from Control._draw().
## The 100-unit study has no backing, type, or dependence on scene state.

const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const DARKS := [Color("b84d3d"), Color("aa691d"), Color("74549c"),
	Color("a77f47"), Color("a44873"), Color("438365")]
const LIGHTS := [Color("f6a484"), Color("f3c66b"), Color("c5a7e0"),
	Color("f6e4bd"), Color("ed9cbf"), Color("a9d2a2")]
const MIN_SIDE := 24.0

static func parse(code: String) -> Dictionary:
	var parts := code.split(":")
	if parts.size() != 4 or parts[0] != "rain" or parts[1] != "garden" \
			or not BOOK.valid(parts[2]) or not BOOK.valid(parts[3]):
		return {}
	return {"left":parts[2], "right":parts[3]}

static func square(box: Rect2) -> Rect2:
	if not box.position.is_finite() or not box.size.is_finite() or not box.end.is_finite() \
			or box.size.x < MIN_SIDE or box.size.y < MIN_SIDE:
		return Rect2()
	var side := minf(box.size.x, box.size.y)
	var fitted := Rect2(box.position + (box.size - Vector2.ONE * side) * 0.5, Vector2.ONE * side)
	return fitted if fitted.position.is_finite() and fitted.end.is_finite() else Rect2()

static func draw_keepsake(paper: Control, code: String, box: Rect2) -> void:
	var info := parse(code)
	var area := square(box)
	if not is_instance_valid(paper) or info.is_empty() or not area.has_area():
		return
	var painter := Painter.new(paper, area.position, area.size.x / 100.0, info)
	painter.draw_study()

class Painter:
	extends RefCounted

	const INK := Color("694634")
	const OLIVE := Color("616442")
	const LEAF := Color("78834d")
	const LEAF_LIGHT := Color("c5bd72")
	const CREAM := Color("f6dca4")
	const PALE := Color("ffe9af")
	const HONEY := Color("d5a05b")
	const WATER := Color("668a79")
	const WATER_LIGHT := Color("b8d1aa")

	var page: Control
	var origin: Vector2
	var zoom: float
	var lines: Array
	# Local-space bounds can be inspected without a renderer.
	var tracking := false
	var bounds := Rect2()
	var has_ink := false

	func _init(p: Control, at: Vector2, scale: float, info: Dictionary) -> void:
		page = p
		origin = at
		zoom = scale
		lines = [info.left, info.right]

	func _at(p: Vector2) -> Vector2:
		return origin + p * zoom

	func _record(points: PackedVector2Array, padding := 0.0) -> void:
		if not tracking or points.is_empty():
			return
		var b := Rect2(points[0], Vector2.ZERO)
		for p in points:
			b = b.expand(p)
		b = b.grow(padding)
		bounds = bounds.merge(b) if has_ink else b
		has_ink = true

	func _points(points: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in points:
			out.append(_at(p))
		return out

	func _line(points: PackedVector2Array, color: Color, width: float, alpha := 1.0) -> void:
		if points.size() < 2:
			return
		_record(points, width * 0.5)
		if page != null:
			var c := color
			c.a *= alpha
			page.draw_polyline(_points(points), c, width * zoom, true)

	func _wash(points: PackedVector2Array, colors: PackedColorArray, alpha := 1.0) -> void:
		if points.size() < 3 or points.size() != colors.size():
			return
		_record(points)
		if page != null:
			var faded := PackedColorArray()
			for c in colors:
				faded.append(Color(c.r, c.g, c.b, c.a * alpha))
			page.draw_polygon(_points(points), faded)

	func _flat(points: PackedVector2Array, color: Color, alpha := 1.0) -> void:
		var colors := PackedColorArray()
		for p in points:
			colors.append(color)
		_wash(points, colors, alpha)

	func _dot(p: Vector2, radius: float, color: Color, alpha := 1.0) -> void:
		_record(PackedVector2Array([p - Vector2.ONE * radius, p + Vector2.ONE * radius]))
		if page != null:
			var c := color
			c.a *= alpha
			page.draw_circle(_at(p), radius * zoom, c, true, -1.0, true)

	func _quad(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
		return a * ((1.0 - t) * (1.0 - t)) + b * (2.0 * t * (1.0 - t)) + c * (t * t)

	func _arc(a: Vector2, b: Vector2, c: Vector2, d: Vector2, n := 10) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in range(n + 1):
			points.append(a.bezier_interpolate(b, c, d, float(i) / n))
		return points

	func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color, width: float, alpha := 1.0) -> void:
		_line(_arc(a, b, c, d), color, width, alpha)

	func _path(segments: Array) -> PackedVector2Array:
		var out := PackedVector2Array([segments[0]])
		for i in range(1, segments.size(), 3):
			var arc := _arc(out[-1], segments[i], segments[i + 1], segments[i + 2], 7)
			for j in range(1, arc.size()):
				out.append(arc[j])
		if out.size() > 2 and out[0].is_equal_approx(out[-1]):
			out.resize(out.size() - 1)
		return out

	func _graded(points: PackedVector2Array, dark: Color, light: Color, alpha: float) -> void:
		var colors := PackedColorArray()
		for p in points:
			var t := clampf(0.72 - 0.0045 * (p.y - 45.0) + 0.04 * sin(p.x * 0.23), 0.0, 1.0)
			colors.append(dark.lerp(light, t))
		_wash(points, colors, alpha)

	func _banks() -> void:
		# The creek winds between two irregular, translucent banks. Leave space
		# around their ends so the study fades into the unpainted page.
		var water := _path([Vector2(47,10), Vector2(58,18), Vector2(58,26), Vector2(53,35),
			Vector2(48,44), Vector2(59,52), Vector2(55,64), Vector2(51,75), Vector2(42,82), Vector2(51,92),
			Vector2(44,90), Vector2(40,86), Vector2(42,78), Vector2(47,67), Vector2(49,61), Vector2(47,53),
			Vector2(43,44), Vector2(49,34), Vector2(50,27), Vector2(52,20), Vector2(49,15), Vector2(47,10)])
		_graded(water, WATER, WATER_LIGHT, 0.47)
		var left := _path([Vector2(7,59), Vector2(16,50), Vector2(29,51), Vector2(39,45),
			Vector2(44,43), Vector2(46,46), Vector2(46,50), Vector2(44,56), Vector2(40,61), Vector2(42,67),
			Vector2(46,75), Vector2(44,80), Vector2(40,84), Vector2(29,89), Vector2(16,87), Vector2(8,81),
			Vector2(11,74), Vector2(5,67), Vector2(7,59)])
		var right := _path([Vector2(58,46), Vector2(62,39), Vector2(75,43), Vector2(87,46),
			Vector2(96,49), Vector2(97,58), Vector2(94,64), Vector2(97,75), Vector2(93,80), Vector2(85,83),
			Vector2(73,87), Vector2(60,83), Vector2(57,77), Vector2(58,67), Vector2(62,58), Vector2(58,46)])
		_graded(left, OLIVE, LEAF_LIGHT, 0.36)
		_graded(right, OLIVE, LEAF_LIGHT, 0.36)
		_curve(Vector2(11,77), Vector2(24,82), Vector2(34,81), Vector2(41,75), OLIVE, 1.05, 0.67)
		_curve(Vector2(60,73), Vector2(72,80), Vector2(84,79), Vector2(92,74), OLIVE, 1.05, 0.67)
		# Broken reflections, with a few wider honey flecks near the banks.
		for i in range(5):
			var p := Vector2(50.0 + 3.2 * sin(i * 1.9), 26.0 + i * 12.5)
			_curve(p + Vector2(-2.6,0.7), p + Vector2(-1.0,-0.2), p + Vector2(1.0,1.4), p + Vector2(2.7,0.4), WATER, 1.05, 0.68)
		for p: Vector2 in [Vector2(47,47), Vector2(55,58), Vector2(46,72), Vector2(51,84)]:
			_curve(p + Vector2(-1.6,0.4), p + Vector2(-0.7,-0.8), p + Vector2(0.7,-0.8), p + Vector2(1.8,0.2), HONEY, 1.35, 0.85)
			_dot(p + Vector2(0.2,-0.8), 0.75, PALE, 0.94)
		# Two small stones catch the same light as the moving water.
		_oval(Vector2(43,65), Vector2(3.2,1.8), -0.3, INK, CREAM, 0.82)
		_oval(Vector2(59,55), Vector2(2.8,1.5), 0.3, OLIVE, LEAF_LIGHT, 0.80)

	func _oval(center: Vector2, radius: Vector2, turn: float, dark: Color, light: Color, alpha := 1.0) -> void:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in range(16):
			var a := TAU * i / 16.0
			points.append(center + (Vector2(cos(a), sin(a)) * radius).rotated(turn))
			colors.append(dark.lerp(light, 0.53 - 0.33 * sin(a)))
		_wash(points, colors, alpha)
		var rim := points.duplicate()
		rim.append(points[0])
		_line(rim, INK, 0.76, 0.64 * alpha)

	func _stem(a: Vector2, b: Vector2, c: Vector2, d: Vector2, width := 1.65) -> void:
		var points := _arc(a, b, c, d, 13)
		_line(points, OLIVE, width + 0.85, 0.88)
		_line(points, LEAF_LIGHT, width, 0.91)
		_line(points, CREAM, 0.43, 0.60)

	func _side(base: Vector2, bend: Vector2, tip: Vector2, t: float) -> Vector2:
		var tangent := ((bend - base) * (1.0 - t) + (tip - bend) * t).normalized()
		return Vector2(-tangent.y, tangent.x)

	func _blade(base: Vector2, bend: Vector2, tip: Vector2, width: float, dark: Color, light: Color,
			pattern := 0, leaf := false) -> void:
		var center := PackedVector2Array()
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i in range(11):
			var t := i / 10.0
			var p := _quad(base, bend, tip, t)
			var n := _side(base, bend, tip, t)
			var w := width * pow(maxf(0.0, sin(PI * t)), 0.72)
			if i == 0 or i == 10:
				w = 0.0
			center.append(p)
			left.append(p + n * w)
			right.append(p - n * w * 0.92)
		# Each half shares the midrib, with a darker lower edge.
		for side in range(2):
			var edge: PackedVector2Array = left if side == 0 else right
			var poly := PackedVector2Array()
			var colors := PackedColorArray()
			for i in range(11):
				poly.append(edge[i])
				colors.append(dark.lerp(light, 0.25 + 0.46 * i / 10.0 + (0.10 if side == 0 else 0.0)))
			for i in range(9, 0, -1):
				poly.append(center[i])
				colors.append(dark.lerp(light, 0.62 + 0.27 * i / 10.0))
			_wash(poly, colors, 0.96)
		_line(left, OLIVE if leaf else INK, 0.83, 0.76)
		_line(right, OLIVE if leaf else INK, 0.83, 0.76)
		if leaf:
			_line(center, CREAM, 0.72, 0.76)
			for i in [4, 7]:
				_line(PackedVector2Array([left[i + 1], center[i - 1], right[i + 1]]), OLIVE, 0.61, 0.53)
		elif pattern == 1:
			for i in [4, 6, 8]:
				var p := center[i].lerp(left[i] if i != 6 else right[i], 0.48)
				_dot(p, 0.90, dark, 0.96)
				_dot(p + Vector2(-0.32,-0.4), 0.38, PALE, 0.78)
		elif pattern == 2:
			_line(PackedVector2Array([center[2], center[4], center[6], center[8]]), dark, 1.10, 0.83)
		elif pattern == 3:
			_line(PackedVector2Array([left[8], center[9], right[8]]), dark, 1.23, 0.84)

	func _cup(root: Vector2, dark: Color, light: Color, pattern: int, tall: bool) -> void:
		var spread := [-12.0,-7.0,-2.0,4.0,9.0,13.0]
		var rise := [-10.0,-16.0,-19.0,-19.0,-15.0,-9.0] if tall else [-6.0,-12.0,-15.0,-14.0,-11.0,-5.0]
		for i in range(6):
			var tip := root + Vector2(spread[i], rise[i])
			var base := root + Vector2((i - 2) * 0.5, 0.0)
			_blade(base, base.lerp(tip, 0.53) + Vector2(0,2.2), tip, 3.5, dark, light, pattern)
		_oval(root + Vector2(0,-4.4), Vector2(4.0,1.7), 0.0, dark, CREAM)
		_dot(root + Vector2(-1.4,-5.1), 0.83, PALE)
		_dot(root + Vector2(1.3,-5.0), 0.68, HONEY)
		for i in range(3):
			var tip := root + Vector2((i - 1) * 6.0, -5.0 - (1.5 if i != 1 else 0.0))
			_blade(root, root.lerp(tip, 0.53) + Vector2(0,1.5), tip, 2.6, dark, light, pattern)

	func _tube(root: Vector2, direction: Vector2, length: float, width: float, dark: Color,
			light: Color, pattern: int, lantern: bool) -> void:
		var axis := direction.normalized()
		var n := Vector2(-axis.y, axis.x)
		var a := PackedVector2Array()
		var b := PackedVector2Array()
		var spine := PackedVector2Array()
		for i in range(13):
			var t := i / 12.0
			var w := width * (0.13 + 0.78 * pow(maxf(0.0, sin(PI * t * (0.95 if lantern else 0.76))), 0.68))
			var p := root + axis * length * t + n * sin(PI * t) * 1.8
			spine.append(p)
			a.append(p + n * w)
			b.append(p - n * w)
		for side in range(2):
			var edge: PackedVector2Array = a if side == 0 else b
			var poly := PackedVector2Array()
			var colors := PackedColorArray()
			for i in range(13):
				poly.append(edge[i])
				colors.append(dark.lerp(light, 0.31 + i * 0.029))
			for i in range(12, -1, -1):
				poly.append(spine[i])
				colors.append(dark.lerp(light, 0.78 if side == 0 else 0.66))
			_wash(poly, colors)
		_line(a, INK, 0.96, 0.81)
		_line(b, INK, 0.96, 0.81)
		_line(spine, light, 0.70, 0.75)
		if pattern == 1:
			for i in [3, 5, 7, 9]:
				var p := spine[i].lerp(a[i] if i % 4 == 3 else b[i], 0.64)
				_dot(p, 1.02, dark, 0.95)
				_dot(p + Vector2(-0.28,-0.42), 0.43, PALE, 0.76)
		elif pattern == 2:
			for edge: PackedVector2Array in [a,b]:
				var stripe := PackedVector2Array()
				for i in range(2, 11):
					stripe.append(spine[i].lerp(edge[i], 0.54))
				_line(stripe, dark, 0.92, 0.79)
		var mouth := root + axis * length
		if not lantern:
			_oval(mouth, Vector2(width * 0.83, 2.2), atan2(n.y, n.x), dark, light)
			_dot(mouth + n * 1.8, 0.86, PALE)
			_dot(mouth - n * 1.5, 0.72, CREAM)
		if pattern == 3:
			_curve(mouth + n * width * 0.76 - axis * 1.6, mouth + n * 2.0 - axis * 0.5,
				mouth - n * 2.0 - axis * 0.5, mouth - n * width * 0.76 - axis * 1.6, dark, 1.05, 0.86)

	func _star(root: Vector2, dark: Color, light: Color, pattern: int, turn: float) -> void:
		for i in range(10):
			var angle := TAU * i / 10.0 + turn
			var ray := Vector2(cos(angle) * 13.5, sin(angle) * 10.7)
			var tip := root + ray * (0.96 + 0.05 * sin(i * 2.4))
			var base := root + ray * 0.19
			_blade(base, base.lerp(tip, 0.57) + Vector2(0.0,-1.0), tip, 2.1, dark, light, pattern)
		_oval(root, Vector2(4.6,2.8), -0.12, INK, HONEY)
		for p: Vector2 in [Vector2(-2,-0.7), Vector2(0.1,0.8), Vector2(2,-0.9)]:
			_dot(root + p, 0.74, PALE)

	func _flower(code: String, root: Vector2, lean: float) -> void:
		var shape := BOOK.gene(code, BOOK.SHAPE)
		var habit := BOOK.gene(code, BOOK.HABIT)
		var marks := BOOK.gene(code, BOOK.MARKS)
		var pattern: int = BOOK.PATTERNS[marks]
		var dark: Color = (DARKS[marks] as Color).lerp(INK, 0.12)
		var light: Color = (LIGHTS[marks] as Color).lerp(PALE, 0.12)
		match shape:
			0, 5:
				_cup(root, dark, light, pattern, shape == 5)
			1:
				_tube(root, Vector2(lean * 0.16,1.0), 15.5, 7.0, dark, light, pattern, false)
			2:
				_tube(root, Vector2(0.52 + lean * 0.10,0.86), 16.5, 6.8, dark, light, pattern, true)
				_dot(root + Vector2(5.0,10.0), 1.03, PALE, 0.94)
			3:
				_tube(root, Vector2(0.08 + lean * 0.08,1.0), 18.0, 6.2, dark, light.lerp(PALE, 0.27), pattern, false)
			4:
				_star(root, dark, light, pattern, 0.08 * habit)

	func _plant(code: String, right: bool) -> void:
		var habit := BOOK.gene(code, BOOK.HABIT)
		var scent := BOOK.gene(code, BOOK.SCENT)
		var sign_x := -1.0 if right else 1.0
		var base := Vector2(75,76) if right else Vector2(25,77)
		var lean := (float(habit) - 2.5) * 0.42
		var crown := base + Vector2((2.0 + lean) * sign_x, -47.0 if right else -43.0)
		_stem(base, base + Vector2(-4.0 * sign_x,-17.0), crown + Vector2(-5.0 * sign_x,5.0), crown)
		# Alternating leaves follow the stem and curl toward the open bank.
		var leaves := [Vector2(-15,-13), Vector2(13,-12), Vector2(-10,-16)]
		for i in range(3):
			var start := base + Vector2(-1.0 * sign_x,-6.0 - i * 8.0)
			var delta: Vector2 = leaves[i]
			var tip := start + Vector2(delta.x * sign_x, delta.y)
			_blade(start, start.lerp(tip, 0.55) + Vector2(0,-3.0), tip, 4.1 if i == 0 else 3.6,
				LEAF, LEAF_LIGHT, 0, true)
		# One tucked bud, attached by a finer branch.
		var bud := base + Vector2((9.5 + 0.5 * sin(scent)) * sign_x,-26.0)
		_stem(base + Vector2(0,-13), base + Vector2(5.0 * sign_x,-19), bud + Vector2(-2.0 * sign_x,2), bud, 0.88)
		var marks := BOOK.gene(code, BOOK.MARKS)
		_blade(bud + Vector2(0,1), bud + Vector2(1.0 * sign_x,-3.4), bud + Vector2(2.0 * sign_x,-5.5),
			2.0, DARKS[marks], LIGHTS[marks], BOOK.PATTERNS[marks])
		_flower(code, crown, lean * sign_x)
		for i in range(3):
			var p := base + Vector2((i - 1) * 3.0, 2.0 + sin(i * 2.0))
			_curve(p, p + Vector2(0.8,-0.4), p + Vector2(1.7,-0.3), p + Vector2(2.4,-0.6), INK, 0.60, 0.38)

	func draw_study() -> void:
		_banks()
		_plant(lines[0], false)
		_plant(lines[1], true)
