extends Control
## The woodland compass is painted in a 560 by 86 plate. The caller supplies
## the target bearing relative to the camera and, when available, its heading
## clockwise from north. Angles are in radians. No world queries happen here.

const FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const PLATE := Vector2(560, 86)
const LIMIT := 70.0 * PI / 180.0
const LEFT := 76.0
const RIGHT := 484.0
const DIRECTIONS := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const SHADOW := Color("48302b")
const BARK := Color("695034")
const VINE := Color("a0a04f")
const LIGHT := Color("d1c375")
const LEAF := Color("788e48")
const LEAF_LIGHT := Color("a7ac59")
const PETAL := Color("db8290")
const PETAL_LIGHT := Color("f0a697")
const GOLD := Color("e9b84c")
const CREAM := Color("fff0bd")
const RING := Color("b38742")

var _bearing := 0.0
var _heading := NAN
var _nearby := false
var _arrived := false
var _urgent := false
var _title := ""
var _remaining := ""
var _pulse := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_process(false)
	resized.connect(queue_redraw)

## `nearby` means Chibi is inside the search area. `arrived` means she has
## reached the destination. Both hold the icon still at the centre of the vine.
func orient(bearing: float, nearby: bool, arrived: bool, title: String, urgent: bool,
		remaining: String, heading: float = NAN) -> void:
	var angle := wrapf(bearing, -PI, PI) if is_finite(bearing) else 0.0
	var direction := wrapf(heading, -PI, PI) if is_finite(heading) else _heading
	var changed := angle != _bearing or nearby != _nearby or arrived != _arrived \
		or urgent != _urgent or title != _title or remaining != _remaining \
		or (is_finite(direction) and (not is_finite(_heading) or direction != _heading))
	_bearing = angle
	_heading = direction
	_nearby = nearby
	_arrived = arrived
	_urgent = urgent
	_title = title
	_remaining = remaining
	if changed:
		accessibility_name = "Woodland compass" if title.is_empty() else "Compass to " + title
		accessibility_description = _description()
		set_process(nearby or arrived)
		queue_redraw()

## Heading can also be supplied separately when the target has not changed.
func set_heading(heading: float) -> void:
	if is_finite(heading):
		_heading = wrapf(heading, -PI, PI)
		queue_redraw()

func _description() -> String:
	var parts := PackedStringArray()
	if _arrived:
		parts.append("Destination reached.")
	elif _nearby:
		parts.append("Inside the search area.")
	else:
		parts.append("Direction %d degrees from the camera." % roundi(rad_to_deg(_bearing)))
	if _urgent:
		parts.append("This thought is urgent.")
	if not _remaining.is_empty():
		parts.append(_remaining)
	return " ".join(parts)

func _process(delta: float) -> void:
	_pulse = fmod(_pulse + delta * 1.65, TAU)
	queue_redraw()

func _marker_x() -> float:
	if _nearby or _arrived:
		return PLATE.x * 0.5
	return lerpf(LEFT, RIGHT, (clampf(_bearing / LIMIT, -1.0, 1.0) + 1.0) * 0.5)

func _vine_y(x: float) -> float:
	var t := (x - PLATE.x * 0.5) / (PLATE.x * 0.5)
	return 50.0 + 19.0 * t * t

func _draw() -> void:
	if size.x < 1 or size.y < 1:
		return
	var scale_factor := minf(size.x / PLATE.x, size.y / PLATE.y)
	var offset := (size - PLATE * scale_factor) * 0.5
	draw_set_transform(offset, 0.0, Vector2.ONE * scale_factor)
	_vine()
	_ties_and_leaves()
	_ticks()
	_player_pointer()
	_target()
	draw_set_transform(Vector2.ZERO)

func _vine() -> void:
	var stem := PackedVector2Array()
	var shadow := PackedVector2Array()
	var shine := PackedVector2Array()
	var twine := PackedVector2Array()
	for i in 65:
		var x := lerpf(29.0, 531.0, i / 64.0)
		var y := _vine_y(x)
		stem.append(Vector2(x, y))
		shadow.append(Vector2(x, y + 2.2))
		shine.append(Vector2(x, y - 1.1))
		twine.append(Vector2(x, y + 1.4 + sin(i * 0.94) * 1.6))
	draw_polyline(shadow, Color(SHADOW, 0.87), 6.2, true)
	draw_polyline(stem, BARK, 5.0, true)
	draw_polyline(stem, VINE, 3.2, true)
	draw_polyline(shine, Color(LIGHT, 0.83), 1.0, true)
	draw_polyline(twine, Color(BARK, 0.86), 0.85, true)

func _ticks() -> void:
	if is_finite(_heading):
		for j in 24:
			var angle := wrapf(j * TAU / 24.0 - _heading, -PI, PI)
			if absf(angle) > LIMIT:
				continue
			var x := lerpf(LEFT, RIGHT, (angle / LIMIT + 1.0) * 0.5)
			var cardinal := j % 3 == 0
			_tick(x, cardinal)
			if cardinal:
				_direction_label(x, DIRECTIONS[floori(j / 3.0) % 8])
	else:
		# Relative ticks remain useful before a camera heading is available.
		for i in range(-4, 5):
			var angle := i * PI / 12.0
			var x := lerpf(LEFT, RIGHT, (angle / LIMIT + 1.0) * 0.5)
			_tick(x, i == 0)

func _tick(x: float, major: bool) -> void:
	var y := _vine_y(x)
	var length := 13.0 if major else 8.0
	draw_line(Vector2(x + 1, y - 3), Vector2(x + 1, y - length - 2), SHADOW, 3.0, true)
	draw_line(Vector2(x, y - 3), Vector2(x, y - length - 2), CREAM, 1.6, true)

func _direction_label(x: float, text: String) -> void:
	var origin := Vector2(x - 31, _vine_y(x) - 22)
	draw_string_outline(FONT, origin + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_CENTER, 62, 24, 3, SHADOW)
	draw_string(FONT, origin, text, HORIZONTAL_ALIGNMENT_CENTER, 62, 24, CREAM)

func _player_pointer() -> void:
	var p := Vector2(PLATE.x * 0.5, 69)
	var triangle := PackedVector2Array([p + Vector2(-7, -5), p + Vector2(7, -5), p + Vector2(0, 7)])
	draw_colored_polygon(triangle, SHADOW)
	var inner := PackedVector2Array([p + Vector2(-5, -3), p + Vector2(5, -3), p + Vector2(0, 5)])
	draw_colored_polygon(inner, CREAM)
	draw_line(p + Vector2(-3, -2), p + Vector2(3, -2), LIGHT, 1.0, true)

func _ties_and_leaves() -> void:
	for side in [-1.0, 1.0]:
		var base := Vector2(PLATE.x * 0.5 + side * 218, 63)
		var tip := Vector2(PLATE.x * 0.5 + side * 255, 45)
		_curve(base, base + Vector2(side * 15, -1), tip + Vector2(-side * 10, 6), tip, BARK, 2.6)
		_leaf(base + Vector2(side * 2, -1), base + Vector2(side * 14, -19), 5.5, LEAF_LIGHT)
		_leaf(base + Vector2(side * 10, -3), base + Vector2(side * 29, -5), 5.0, LEAF)
		_leaf(base + Vector2(side * 16, -9), base + Vector2(side * 26, -25), 5.0, LEAF_LIGHT)
		_leaf(base + Vector2(side * 22, -9), base + Vector2(side * 37, -3), 4.2, LEAF)
		_bud(tip + Vector2(side * 2, -2))
		# A pair of crossing strands and a small loop wrap the vine near each end.
		var knot := Vector2(PLATE.x * 0.5 + side * 192, _vine_y(PLATE.x * 0.5 + side * 192))
		draw_arc(knot + Vector2(-side * 2, 0), 4.1, 0.0, TAU, 20, BARK, 2.7, true)
		draw_arc(knot + Vector2(-side * 2, 0), 4.0, 0.0, TAU, 20, LIGHT, 1.1, true)
		draw_line(knot + Vector2(-4, -5), knot + Vector2(4, 5), BARK, 2.5, true)
		draw_line(knot + Vector2(-4, -5), knot + Vector2(4, 5), LIGHT, 1.1, true)

func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, hue: Color, width: float) -> void:
	var points := PackedVector2Array([a])
	for i in range(1, 11):
		points.append(a.bezier_interpolate(b, c, d, i / 10.0))
	draw_polyline(points, hue, width, true)

func _leaf(a: Vector2, b: Vector2, width: float, tint: Color) -> void:
	var axis := b - a
	var normal := axis.normalized().orthogonal() * width
	var points := PackedVector2Array([a])
	for i in range(1, 9):
		points.append(a.bezier_interpolate(a + axis * 0.22 + normal, a + axis * 0.72 + normal, b, i / 8.0))
	for i in range(1, 9):
		points.append(b.bezier_interpolate(a + axis * 0.73 - normal, a + axis * 0.2 - normal, a, i / 8.0))
	draw_colored_polygon(points, tint)
	draw_polyline(points, BARK, 1.2, true)
	draw_line(a, b, Color(LIGHT, 0.86), 1.0, true)
	for i in range(2, 6):
		var t := i / 7.0
		var p := a + axis * t
		var spread := normal * sin(t * PI) * 0.65
		draw_line(p, p + axis * 0.12 + spread, Color(LIGHT, 0.54), 0.7, true)
		draw_line(p, p + axis * 0.11 - spread, Color(BARK, 0.52), 0.7, true)

func _oval(center: Vector2, axis: Vector2, width: float, hue: Color) -> void:
	var normal := axis.normalized().orthogonal() * width
	var points := PackedVector2Array()
	for i in 18:
		var a := TAU * i / 18.0
		points.append(center + axis * cos(a) + normal * sin(a))
	draw_colored_polygon(points, hue)
	points.append(points[0])
	draw_polyline(points, BARK, 0.85, true)

func _bud(center: Vector2) -> void:
	for i in 5:
		var a := TAU * i / 5.0 - PI * 0.5
		var axis := Vector2(cos(a), sin(a))
		_oval(center + axis * 3.6, axis * 3.4, 2.2, PETAL_LIGHT if i % 2 == 0 else PETAL)
	draw_circle(center, 2.2, GOLD, true, -1, true)

func _target() -> void:
	var x := _marker_x()
	var center := Vector2(x, _vine_y(x) - 2)
	if _nearby or _arrived:
		# Soft concentric washes reserve gold for the search area and arrival.
		var breath := (sin(_pulse) + 1.0) * 0.5
		for i in range(8, 0, -1):
			var radius := 21.0 + i * 1.9 + breath * 1.2
			var alpha := (0.025 + (8 - i) * 0.011) * (0.85 + breath * 0.15)
			draw_circle(center, radius, Color(GOLD, alpha), true, -1, true)
		draw_arc(center, 21.0, 0.0, TAU, 48, Color(GOLD, 0.95), 2.6, true)
		for i in 12:
			var a := TAU * i / 12.0
			draw_circle(center + Vector2(cos(a), sin(a)) * 24, 0.9, Color(CREAM, 0.85), true, -1, true)
	draw_circle(center + Vector2(0, 2), 18.5, Color(SHADOW, 0.82), true, -1, true)
	draw_circle(center, 18.0, BARK, true, -1, true)
	draw_circle(center, 16.5, Color("6b4933"), true, -1, true)
	draw_arc(center, 17.5, 0, TAU, 40, GOLD if (_nearby or _arrived) else RING, 1.7, true)
	_icon(center)
	if not (_nearby or _arrived) and absf(_bearing) > LIMIT:
		var d := -1.0 if _bearing < 0 else 1.0
		var p := center + Vector2(d * 22, 0)
		draw_polyline(PackedVector2Array([p + Vector2(-d * 3, -4), p + Vector2(d * 2, 0), p + Vector2(-d * 3, 4)]), CREAM, 1.8, true)
	if _urgent:
		var berry := center + Vector2(13, -13)
		draw_circle(berry, 3.7, SHADOW, true, -1, true)
		draw_circle(berry, 2.8, PETAL, true, -1, true)
		draw_line(berry + Vector2(-1, -1), berry + Vector2(1, -1), CREAM, 0.9, true)

func _icon(c: Vector2) -> void:
	var words := (_title + " " + _remaining).to_lower()
	var hue := CREAM
	if "web" in words or "dew" in words or "spider" in words:
		for i in 8:
			var a := TAU * i / 8.0
			var d := Vector2(cos(a), sin(a))
			draw_line(c, c + d * 11, hue, 1.0, true)
		for r in [4.0, 8.0]:
			draw_arc(c, r, 0, TAU, 16, hue, 0.9, true)
		draw_circle(c + Vector2(6, -7), 1.7, Color("9dc8cb"), true, -1, true)
	elif "bridge" in words or "hazel" in words or "plank" in words or "tie" in words:
		_curve(c + Vector2(-12, 5), c + Vector2(-5, -5), c + Vector2(5, -5), c + Vector2(12, 5), hue, 2.0)
		_curve(c + Vector2(-12, 9), c + Vector2(-5, -1), c + Vector2(5, -1), c + Vector2(12, 9), hue, 1.4)
		for i in range(-2, 3):
			var x := i * 4.0
			var y := x * x * 0.045
			draw_line(c + Vector2(x, y - 3), c + Vector2(x - 1, y + 2), hue, 1.2, true)
	elif "flower" in words or "bloom" in words or "petal" in words:
		for i in 5:
			var a := TAU * i / 5.0 - PI * 0.5
			var d := Vector2(cos(a), sin(a))
			draw_circle(c + d * 6.5, 3.9, PETAL_LIGHT, true, -1, true)
		draw_circle(c, 3.3, GOLD, true, -1, true)
	elif "pip" in words or "briar" in words or "friend" in words:
		for x in [-5.0, 5.0]:
			draw_circle(c + Vector2(x, -4), 3.8, hue, true, -1, true)
			_curve(c + Vector2(x - 4, 7), c + Vector2(x - 4, 0), c + Vector2(x + 4, 0), c + Vector2(x + 4, 7), hue, 2.0)
	elif "home" in words or "house" in words or "room" in words:
		draw_polyline(PackedVector2Array([c + Vector2(-11, 0), c + Vector2(0, -10), c + Vector2(11, 0), c + Vector2(8, 0), c + Vector2(8, 9), c + Vector2(-8, 9), c + Vector2(-8, 0)]), hue, 1.6, true)
		draw_arc(c + Vector2(0, 5), 3, PI, TAU, 12, hue, 1.3, true)
	else:
		# A small leaf marks a thought without a more specific subject.
		_leaf(c + Vector2(-8, 9), c + Vector2(8, -10), 5.0, LEAF_LIGHT)
