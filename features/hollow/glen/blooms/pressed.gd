extends RefCounted
## Ink and watercolour studies for the seed page. Call draw() from a
## CanvasItem's _draw(). The illustration has no background or lettering.

const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const SIZE := Vector2(100.0, 132.0)

static func fit(rectangle: Rect2) -> Rect2:
	if not rectangle.position.is_finite() or not rectangle.size.is_finite() \
			or rectangle.size.x <= 0.0 or rectangle.size.y <= 0.0:
		return Rect2()
	var scale := minf(rectangle.size.x / SIZE.x, rectangle.size.y / SIZE.y)
	var size := SIZE * scale
	return Rect2(rectangle.position + (rectangle.size - size) * 0.5, size)

static func draw(page: CanvasItem, rectangle: Rect2, code: String, alpha := 1.0) -> void:
	if page == null or not BOOK.valid(code) or not is_finite(alpha) or alpha <= 0.0:
		return
	var fitted := fit(rectangle)
	if not fitted.has_area():
		return
	var painter := Painter.new(page, fitted, clampf(alpha, 0.0, 1.0),
		BOOK.gene(code, BOOK.SHAPE), BOOK.gene(code, BOOK.HABIT),
		BOOK.gene(code, BOOK.SCENT), BOOK.gene(code, BOOK.MARKS),
		BOOK.PATTERNS[BOOK.gene(code, BOOK.MARKS)])
	painter.paint()

class Painter:
	extends RefCounted

	const INK := Color("694634")
	const STEM_INK := Color("616442")
	const LEAF_DARK := Color("78834d")
	const LEAF_LIGHT := Color("c5bd72")
	const CREAM := Color("f5d99a")
	const PAPER_LIGHT := Color("ffe9af")
	const DARKS := [Color("b84d3d"), Color("aa691d"), Color("74549c"),
		Color("a77f47"), Color("a44873"), Color("438365")]
	const LIGHTS := [Color("f6a484"), Color("f3c66b"), Color("c5a7e0"),
		Color("f6e4bd"), Color("ed9cbf"), Color("a9d2a2")]

	var page: CanvasItem
	var origin: Vector2
	var zoom: float
	var opacity: float
	var shape: int
	var habit: int
	var scent: int
	var marks: int
	var pattern: int
	var petal_dark: Color
	var petal_light: Color
	var head_pivot := Vector2.ZERO
	var head_turn := 0.0

	func _init(item: CanvasItem, bounds: Rect2, a: float, body: int, opening: int, aroma: int, ink: int, motif: int) -> void:
		page = item
		origin = bounds.position
		zoom = bounds.size.x / 100.0
		opacity = a
		shape = body
		habit = opening
		scent = aroma
		marks = ink
		pattern = motif
		petal_dark = DARKS[ink].lerp(INK, 0.12)
		petal_light = LIGHTS[ink].lerp(PAPER_LIGHT, 0.13)

	func _at(p: Vector2) -> Vector2:
		var posed := head_pivot + (p - head_pivot).rotated(head_turn) if head_turn != 0.0 else p
		return origin + posed * zoom

	func _colour(c: Color, amount := 1.0) -> Color:
		return Color(c.r, c.g, c.b, c.a * opacity * amount)

	func _points(points: PackedVector2Array) -> PackedVector2Array:
		var result := PackedVector2Array()
		for p in points:
			result.append(_at(p))
		return result

	func _line(points: PackedVector2Array, c: Color, width: float, amount := 1.0) -> void:
		if points.size() > 1:
			page.draw_polyline(_points(points), _colour(c, amount), width * zoom, true)

	func _wash(points: PackedVector2Array, colours: PackedColorArray) -> void:
		if points.size() < 3 or colours.size() != points.size():
			return
		var tinted := PackedColorArray()
		for c in colours:
			tinted.append(_colour(c))
		page.draw_polygon(_points(points), tinted)

	func _dot(p: Vector2, radius: float, c: Color, amount := 1.0) -> void:
		page.draw_circle(_at(p), radius * zoom, _colour(c, amount), true, -1.0, true)

	func _quad(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
		return a * (1.0 - t) * (1.0 - t) + b * (2.0 * (1.0 - t) * t) + c * t * t

	func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, count := 24) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in count + 1:
			var t := float(i) / count
			points.append(a * pow(1.0 - t, 3.0) + b * (3.0 * pow(1.0 - t, 2.0) * t)
				+ c * (3.0 * (1.0 - t) * t * t) + d * t * t * t)
		return points

	func _stem(points: PackedVector2Array, width := 2.1) -> void:
		var shadow := PackedVector2Array()
		for p in points:
			shadow.append(p + Vector2(0.85, 1.05))
		_line(shadow, INK, width + 1.2, 0.13)
		_line(points, STEM_INK, width + 0.9, 0.79)
		_line(points, LEAF_DARK.lerp(CREAM, 0.16), width, 0.94)
		_line(points, CREAM, 0.43, 0.60)

	func _axis(base: Vector2, control: Vector2, tip: Vector2, t: float) -> Vector2:
		return _quad(base, control, tip, t)

	func _side(base: Vector2, control: Vector2, tip: Vector2, t: float) -> Vector2:
		var tangent := ((control - base) * (1.0 - t) + (tip - control) * t).normalized()
		return Vector2(-tangent.y, tangent.x)

	func _blade_width(t: float, width: float, phase: float, leaf: bool) -> float:
		var arc := maxf(0.0, sin(PI * pow(clampf(t, 0.0, 1.0), 0.81)))
		var ripple := 1.0 + (0.065 if leaf else 0.027) * sin(t * 25.0 + phase) * arc
		return width * pow(arc, 0.70 if leaf else 0.57) * ripple

	func _blade(base: Vector2, tip: Vector2, control: Vector2, width: float,
			light: Color, dark: Color, phase: float, leaf: bool) -> void:
		# Two softly graded halves make a visible fold. Their outlines share
		# the curved midrib, and the little differences in the margin remain
		# stable for every redraw of the same seed.
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		var centre := PackedVector2Array()
		for i in 19:
			var t := float(i) / 18.0
			var p := _axis(base, control, tip, t)
			var side := _side(base, control, tip, t)
			var width_at := _blade_width(t, width, phase, leaf)
			centre.append(p)
			left.append(p + side * width_at)
			right.append(p - side * width_at * (0.96 + 0.04 * sin(phase)))
		var shadow := PackedVector2Array()
		for p in left:
			shadow.append(p + Vector2(0.7, 1.1))
		for i in range(right.size() - 2, 0, -1):
			shadow.append(right[i] + Vector2(0.7, 1.1))
		var shade := PackedColorArray()
		for p in shadow:
			shade.append(Color(INK.r, INK.g, INK.b, 0.10))
		_wash(shadow, shade)
		for half in 2:
			var edge := left if half == 0 else right
			var poly := PackedVector2Array()
			var dye := PackedColorArray()
			for i in 19:
				var t := float(i) / 18.0
				poly.append(edge[i])
				dye.append(dark.lerp(light, 0.24 + 0.57 * t + (0.09 if half == 0 else 0.0)))
			for i in range(17, 0, -1):
				var t := float(i) / 18.0
				poly.append(centre[i])
				dye.append(dark.lerp(light, 0.53 + 0.37 * t))
			_wash(poly, dye)
		_line(left, INK if not leaf else STEM_INK, 0.88, 0.72)
		_line(right, INK if not leaf else STEM_INK, 0.88, 0.72)
		_line(centre, CREAM if leaf else light.lerp(PAPER_LIGHT, 0.25), 0.79, 0.76)
		if leaf:
			for i in range(4, 15, 3):
				var t := float(i) / 18.0
				var from := _axis(base, control, tip, t - 0.06)
				for side_sign in [-1.0, 1.0]:
					var t2 := minf(0.97, t + 0.13)
					var end := _axis(base, control, tip, t2)
					end += _side(base, control, tip, t2) * _blade_width(t2, width, phase, true) * side_sign * 0.84
					var bend := from.lerp(end, 0.55) + Vector2(0.0, -1.3)
					var vein := PackedVector2Array()
					for j in 7:
						vein.append(_quad(from, bend, end, j / 6.0))
					_line(vein, STEM_INK, 0.62, 0.52)
		else:
			_petal_marks(base, control, tip, width, phase)
		# Short parallel ink strokes in the shaded base suggest a pressed fold.
		for i in 3:
			var t := 0.16 + i * 0.067
			var p := _axis(base, control, tip, t)
			var side := _side(base, control, tip, t)
			var w := _blade_width(t, width, phase, leaf)
			_line(PackedVector2Array([p + side * w * 0.30, p + side * w * 0.74 + Vector2(0.3, -0.8)]),
				STEM_INK if leaf else petal_dark, 0.54, 0.43)

	func _petal_marks(base: Vector2, control: Vector2, tip: Vector2, width: float, phase: float) -> void:
		match pattern:
			1:
				for i in 4:
					var t := 0.48 + i * 0.115
					var p := _axis(base, control, tip, t)
					var side := _side(base, control, tip, t)
					p += side * _blade_width(t, width, phase, false) * (0.42 if i % 2 == 0 else -0.36)
					_dot(p, 0.85 if i < 2 else 0.66, petal_dark, 0.87)
			2:
				for sign_value in [-1.0, 1.0]:
					var stripe := PackedVector2Array()
					for i in 12:
						var t := 0.22 + i * 0.055
						var p := _axis(base, control, tip, t)
						p += _side(base, control, tip, t) * _blade_width(t, width, phase, false) \
							* sign_value * (1.0 - t) * 0.53
						stripe.append(p)
					_line(stripe, petal_dark, 0.70, 0.70)
			3:
				var rim := PackedVector2Array()
				for i in 8:
					var t := 0.77 + i * 0.029
					var p := _axis(base, control, tip, t)
					p += _side(base, control, tip, t) * _blade_width(t, width, phase, false) * 0.34
					rim.append(p)
				_line(rim, petal_dark, 0.94, 0.75)

	func _leaf(base: Vector2, tip: Vector2, control: Vector2, width: float, phase: float) -> void:
		_blade(base, tip, control, width, LEAF_LIGHT, LEAF_DARK, phase, true)

	func _petal(base: Vector2, tip: Vector2, control: Vector2, width: float, phase: float, front := false) -> void:
		var light := petal_light.lerp(PAPER_LIGHT, 0.12 if front else 0.03)
		var dark := petal_dark.lerp(INK, 0.08 if not front else 0.0)
		_blade(base, tip, control, width, light, dark, phase, false)

	func _ellipse(center: Vector2, across: Vector2, down: Vector2, light: Color, dark: Color) -> void:
		var points := PackedVector2Array()
		var colours := PackedColorArray()
		for i in 28:
			var a := TAU * i / 28.0
			points.append(center + across * cos(a) + down * sin(a))
			colours.append(dark.lerp(light, 0.54 - 0.32 * sin(a)))
		_wash(points, colours)
		var border := points.duplicate()
		border.append(points[0])
		_line(border, INK, 0.83, 0.78)

	func _bell(top: Vector2, axis: Vector2, length: float, width: float, phase: float, milk := false) -> void:
		axis = axis.normalized()
		var side := Vector2(-axis.y, axis.x)
		var light := petal_light.lerp(PAPER_LIGHT, 0.48 if milk else 0.10)
		var dark := petal_dark.lerp(INK, 0.10)
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for i in 19:
			var t := i / 18.0
			var w := width * (0.16 + 0.66 * pow(maxf(0.0, sin(PI * t * 0.76)), 0.68) + 0.20 * pow(t, 5.0))
			var p := top + axis * (length * t) + side * (sin(PI * t) * length * 0.07)
			left.append(p + side * w)
			right.append(p - side * w)
		var outline := PackedVector2Array()
		var dyes := PackedColorArray()
		for i in 19:
			outline.append(left[i])
			dyes.append(dark.lerp(light, 0.33 + 0.34 * i / 18.0))
		for i in range(1, 9):
			var s := 1.0 - 2.0 * i / 9.0
			var p := top + axis * (length + 1.8 * cos(s * PI * 3.0 + phase))
			p += side * width * 0.94 * s
			outline.append(p)
			dyes.append(light.lerp(dark, 0.20 + 0.12 * absf(s)))
		for i in range(18, -1, -1):
			outline.append(right[i])
			dyes.append(dark.lerp(light, 0.19 + 0.26 * i / 18.0))
		_wash(outline, dyes)
		outline.append(left[0])
		_line(outline, INK, 1.0, 0.79)
		for rib in [-0.68, -0.24, 0.22, 0.68]:
			var line := PackedVector2Array()
			for i in 15:
				var t := 0.12 + i * 0.058
				var w := width * (0.16 + 0.66 * pow(maxf(0.0, sin(PI * t * 0.76)), 0.68) + 0.20 * pow(t, 5.0))
				line.append(top + axis * length * t + side * (w * rib + sin(PI * t) * length * 0.07))
			_line(line, light if absf(rib) < 0.3 else dark, 0.75, 0.76 if pattern == 2 else 0.24)
		# Marks belong to the inherited rim, even on a joined bell tube.
		if pattern == 1:
			for i in 9:
				var t := 0.28 + floorf(float(i) / 3.0) * 0.20 + 0.025 * sin(i * 2.4 + phase)
				var s := float(i % 3 - 1) * 0.50 + 0.10 * sin(i * 1.8)
				var w := width * (0.16 + 0.66 * pow(maxf(0.0, sin(PI * t * 0.76)), 0.68) + 0.20 * pow(t, 5.0))
				var p := top + axis * length * t + side * (w * s + sin(PI * t) * length * 0.07)
				_dot(p, 1.12, light.lerp(PAPER_LIGHT, 0.3), 0.75)
				_dot(p, 0.78, dark, 0.92)
		elif pattern == 3:
			var rim := PackedVector2Array()
			for i in 13:
				var s := float(i) / 6.0 - 1.0
				rim.append(top + axis * (length - 1.8 + 0.6 * cos(s * PI * 3.0)) + side * width * 0.82 * s)
			_line(rim, dark, 1.12, 0.80)
		var mouth := top + axis * length
		_ellipse(mouth, side * width * 0.77, axis * 2.5, light, dark)
		_dot(mouth + axis * 0.5 + side * 2.0, 0.95, CREAM)
		_dot(mouth + axis * 0.8 - side * 2.2, 0.80, CREAM)

	func _daisy(center: Vector2) -> void:
		for i in 12:
			var a := TAU * i / 12.0 + 0.045 * sin(i * 2.4)
			var ray := Vector2(cos(a) * 31.0, sin(a) * 15.0)
			var base := center + ray * 0.17
			var tip := center + ray * (0.95 + 0.06 * sin(i * 1.7 + habit))
			var control := base.lerp(tip, 0.53) + Vector2(0.5, -2.3)
			_petal(base, tip, control, 3.9, i * 0.8, sin(a) > 0.0)
		_ellipse(center, Vector2(9.4, -1.4), Vector2(1.0, 4.6), CREAM, Color("a86b26"))
		for i in 16:
			var r := sqrt((i + 0.5) / 16.0)
			var a := i * 2.39996
			_dot(center + Vector2(cos(a) * 7.0, sin(a) * 3.0) * r, 0.72,
				Color("9b6329") if i % 3 == 0 else PAPER_LIGHT, 0.88)

	func _cup(base: Vector2, snow: bool) -> void:
		var spread := [-20.0, -14.0, -6.0, 4.0, 14.0, 22.0] if snow \
			else [-29.0, -20.0, -5.0, 10.0, 25.0, 34.0]
		var high := [-27.0, -36.0, -41.0, -41.0, -35.0, -25.0] if snow \
			else [-13.0, -23.0, -26.0, -26.0, -20.0, -10.0]
		for i in 6:
			var tip := base + Vector2(spread[i], high[i])
			var control := base.lerp(tip, 0.56) + Vector2(0.0, 5.0 if snow else 2.0)
			_petal(base + Vector2((i - 2) * 0.7, 0.0), tip, control, 7.5 if snow else 8.0, i * 0.9)
		_ellipse(base + Vector2(0.0, -9.0), Vector2(7.0, 0.0), Vector2(0.0, 2.8), CREAM, petal_dark)
		for i in 5:
			_dot(base + Vector2((i - 2) * 2.7, -10.5 + sin(i * 2.1)), 0.80, PAPER_LIGHT)
		var front_tips := [Vector2(-14.0, -27.0), Vector2(0.0, -24.0), Vector2(15.0, -28.0)] if snow \
			else [Vector2(-20.0, -11.0), Vector2(0.0, -8.0), Vector2(21.0, -12.0)]
		for i in 3:
			var tip := base + (front_tips[i] as Vector2)
			_petal(base + Vector2((i - 1) * 2.0, 0.0), tip,
				base.lerp(tip, 0.5) + Vector2(0.0, 2.8), 7.8, i + 0.7, true)

	func paint() -> void:
		var slant := [-2.0, 1.0, 4.0, -1.0, 1.5, -3.0][habit] as float
		var foot := Vector2(44.0, 123.0)
		var crown := Vector2(54.0 + slant, 54.0)
		if shape == 1:
			_stem(_curve(Vector2(46.0, 57.0), Vector2(43.0, 42.0), Vector2(39.0, 34.0), Vector2(37.0, 40.0), 14), 1.0)
			_bell(Vector2(37.0, 40.0), Vector2(-0.16, 1.0), 14.0, 5.4, 0.4)
		head_pivot = crown
		head_turn = [0.0, 0.28, 0.16, 0.12, -0.12, -0.09][habit]
		match shape:
			1: crown = Vector2(68.0 + slant, 34.0)
			2: crown = Vector2(74.0 + slant, 42.0)
			3: crown = Vector2(64.0 + slant, 30.0)
			4: crown = Vector2(54.0 + slant, 43.0)
			5: crown = Vector2(52.0 + slant, 64.0)
		var b := Vector2(36.0, 88.0)
		var c := Vector2(44.0, 53.0)
		if shape in [1, 2, 3]:
			b = Vector2(34.0 if shape == 2 else 42.0, 71.0)
			c = Vector2(43.0 if shape == 2 else 47.0, 22.0 if shape != 1 else 20.0)
		_stem(_curve(foot, b, c, crown), 2.4)
		# Curving side shoots are placed before their blades.
		var left_base := Vector2(42.0, 99.0)
		var right_base := Vector2(43.5, 87.0)
		_stem(_curve(left_base, Vector2(36.0, 94.0), Vector2(32.0, 93.0), Vector2(27.0, 92.0), 12), 1.1)
		_stem(_curve(right_base, Vector2(53.0, 78.0), Vector2(59.0, 78.0), Vector2(64.0, 77.0), 12), 1.1)
		_leaf(Vector2(28.0, 92.0), Vector2(12.0, 82.0), Vector2(20.0, 85.0), 5.3, 0.5)
		_leaf(Vector2(63.0, 77.0), Vector2(79.0, 67.0), Vector2(71.0, 70.0), 5.8, 1.4)
		_leaf(Vector2(44.0, 111.0), Vector2(68.0, 98.0), Vector2(55.0, 98.0), 7.0, 2.1)
		_leaf(Vector2(42.0, 109.0), Vector2(24.0, 98.0), Vector2(31.0, 101.0), 5.2, 2.8)
		match shape:
			0: _cup(crown, false)
			1: _bell(crown, Vector2(0.23, 1.0), 29.0, 10.5, 0.1)
			2: _bell(crown, Vector2(0.53, 0.86), 29.0, 9.2, 0.8)
			3: _bell(crown, Vector2(0.12, 1.0), 38.0, 10.2, 0.3, true)
			4: _daisy(crown)
			5: _cup(crown, true)
		head_turn = 0.0
		# A small sepalled bud beside the stem varies with the scent.
		var bud := Vector2(71.0 + sin(scent * 1.7) * 3.0, 92.0 - scent * 1.4)
		_stem(_curve(Vector2(44.0, 103.0), Vector2(53.0, 97.0), bud + Vector2(-4.0, 3.0), bud, 12), 0.9)
		_leaf(bud + Vector2(-1.0, 1.0), bud + Vector2(5.0, -6.0), bud + Vector2(1.5, -4.0), 2.3, scent)
		_dot(bud + Vector2(1.0, -2.3), 1.7, petal_light, 0.82)
		# A few faint marks beneath the roots keep the specimen on the paper.
		for i in 5:
			var x := 34.0 + i * 4.5
			_line(PackedVector2Array([Vector2(x, 125.0 + sin(i)), Vector2(x + 3.0, 124.4 + sin(i))]), INK, 0.57, 0.28)
