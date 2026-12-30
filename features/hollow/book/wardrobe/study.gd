extends Control
## Ink and coloured pencil studies for things that do not sit on the outfit.
## All coordinates are on a 260 by 132 sheet, independent of book size.

const INK := Color("714c42")
const FAINT := Color("a97d60")
const PAPER := Color("ead0a1")
const GOLD := Color("c49756")
const LEAF := Color("90a674")
const ROSE := Color("c08079")
const BLUE := Color("88a9a5")
var item: StringName = &""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	resized.connect(queue_redraw)

func present(id: StringName) -> void:
	item = id
	accessibility_name = "Pencil study of " + String(id).replace("_", " ")
	queue_redraw()

func _stroke(points: PackedVector2Array, color := INK, width := 1.4) -> void:
	draw_polyline(points, color, width, true)

func _shape(points: PackedVector2Array, fill: Color) -> void:
	draw_colored_polygon(points, fill)
	var edge := points.duplicate()
	edge.append(edge[0])
	_stroke(edge)

func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color := INK, width := 1.4) -> void:
	var points := PackedVector2Array([a])
	for i in range(1, 17):
		points.append(a.bezier_interpolate(b, c, d, i / 16.0))
	_stroke(points, color, width)

func _oval(center: Vector2, radii: Vector2, fill: Color, angle := 0.0) -> void:
	var points := PackedVector2Array()
	for i in 32:
		points.append(center + (Vector2(cos(TAU * i / 32.0), sin(TAU * i / 32.0)) * radii).rotated(angle))
	_shape(points, fill)

func _blade(a: Vector2, d: Vector2, width: float, fill: Color) -> void:
	var axis := d - a
	var side := axis.normalized().orthogonal() * width
	var points := PackedVector2Array([a])
	for i in range(1, 13):
		points.append(a.bezier_interpolate(a + axis * 0.26 + side, a + axis * 0.76 + side, d, i / 12.0))
	for i in range(1, 13):
		points.append(d.bezier_interpolate(a + axis * 0.75 - side, a + axis * 0.23 - side, a, i / 12.0))
	_shape(points, fill)
	_curve(a, a + axis * 0.3, a + axis * 0.7, d, FAINT, 0.9)

func _draw() -> void:
	if size.x < 1 or size.y < 1:
		return
	var scale_factor := minf(size.x / 260.0, size.y / 132.0)
	var origin := (size - Vector2(260, 132) * scale_factor) * 0.5
	draw_set_transform(origin, 0.0, Vector2.ONE * scale_factor)
	_curve(Vector2(23, 119), Vector2(89, 115), Vector2(184, 124), Vector2(239, 117), Color(FAINT, 0.62), 0.9)
	match item:
		&"map": _map()
		&"seeds", &"seed", &"pods": _seeds()
		&"reeds", &"reeds_hand", &"twig": _reeds()
		&"moss": _moss()
		&"dipper": _dipper()
		&"can": _can()
	draw_set_transform(Vector2.ZERO)

func _map() -> void:
	_shape(PackedVector2Array([Vector2(44, 42), Vector2(91, 23), Vector2(135, 34), Vector2(186, 19), Vector2(219, 85), Vector2(170, 105), Vector2(124, 94), Vector2(77, 110)]), PAPER)
	_stroke(PackedVector2Array([Vector2(91, 23), Vector2(124, 94), Vector2(135, 34), Vector2(170, 105), Vector2(186, 19)]), FAINT, 1.0)
	_curve(Vector2(62, 73), Vector2(102, 48), Vector2(137, 80), Vector2(197, 48), LEAF, 2.2)
	_curve(Vector2(79, 87), Vector2(105, 91), Vector2(151, 52), Vector2(189, 69), FAINT, 1.0)
	for i in 7:
		var p := Vector2(99 + i * 11, 69 + 8 * sin(i * 0.9))
		draw_circle(p, 1.1, INK, true, -1, true)
	draw_arc(Vector2(174, 49), 10, 0, TAU, 28, ROSE, 1.7, true)
	_stroke(PackedVector2Array([Vector2(170, 49), Vector2(174, 44), Vector2(178, 49), Vector2(174, 53), Vector2(170, 49)]), INK, 1.1)

func _seeds() -> void:
	for i in 3:
		var x := 77.0 + 42.0 * i
		var y := 66.0 + sin(i * 1.7) * 13.0
		_oval(Vector2(x, y), Vector2(17, 29), GOLD.lerp(ROSE, 0.22 * i), -0.55 + 0.35 * i)
		_curve(Vector2(x - 8, y + 16), Vector2(x + 6, y + 4), Vector2(x + 3, y - 9), Vector2(x + 5, y - 22), INK, 1.0)
		for j in 4:
			_stroke(PackedVector2Array([Vector2(x - 9, y - 9 + j * 6), Vector2(x - 3, y - 5 + j * 6)]), FAINT, 0.8)
	for p in [Vector2(46, 103), Vector2(184, 103), Vector2(201, 97)]:
		_oval(p, Vector2(4, 6), GOLD, -0.4)

func _reeds() -> void:
	for i in 6:
		var a := Vector2(61 + i * 7, 106)
		var b := Vector2(131 + i * 11, 20 + absf(i - 2.5) * 4)
		_curve(a, a + Vector2(28, -24), b + Vector2(-12, 30), b, INK, 2.1)
		_curve(a + Vector2(2, 0), a + Vector2(30, -24), b + Vector2(-10, 30), b, GOLD, 1.2)
		_blade(b + Vector2(-5, 11), b + Vector2(9, -8), 4, LEAF)
	_curve(Vector2(99, 68), Vector2(108, 73), Vector2(125, 79), Vector2(140, 78), ROSE, 2.4)
	_curve(Vector2(99, 72), Vector2(115, 81), Vector2(128, 84), Vector2(139, 81), INK, 1.0)

func _moss() -> void:
	for i in 14:
		var a := Vector2(55 + i * 10, 101 + 3 * sin(i))
		var b := a + Vector2(7 * cos(i * 1.8), -32 - 17 * absf(sin(i * 1.4)))
		_blade(a, b, 7, LEAF.lerp(GOLD, 0.13 * (i % 3)))
	_curve(Vector2(48, 103), Vector2(91, 94), Vector2(177, 105), Vector2(203, 89), INK, 1.4)

func _dipper() -> void:
	_shape(PackedVector2Array([Vector2(52, 38), Vector2(59, 33), Vector2(159, 76), Vector2(153, 86)]), GOLD)
	_curve(Vector2(59, 37), Vector2(87, 48), Vector2(118, 67), Vector2(151, 79), FAINT, 1.0)
	_oval(Vector2(170, 83), Vector2(32, 15), GOLD, 0.15)
	_oval(Vector2(170, 77), Vector2(28, 9), BLUE, 0.15)
	_curve(Vector2(150, 74), Vector2(164, 72), Vector2(178, 78), Vector2(187, 80), PAPER, 1.2)

func _can() -> void:
	draw_arc(Vector2(153, 58), 24, -2.7, 0.6, 32, INK, 3.0, true)
	_shape(PackedVector2Array([Vector2(91, 48), Vector2(151, 48), Vector2(146, 102), Vector2(98, 103)]), BLUE)
	_oval(Vector2(121, 48), Vector2(30, 7), BLUE.lightened(0.15))
	_shape(PackedVector2Array([Vector2(96, 67), Vector2(72, 52), Vector2(57, 37), Vector2(51, 40), Vector2(66, 60), Vector2(95, 82)]), BLUE)
	_oval(Vector2(52, 38), Vector2(5, 11), GOLD, -0.6)
	for i in 6:
		_stroke(PackedVector2Array([Vector2(101 + i * 6, 64), Vector2(103 + i * 6, 94)]), Color(INK, 0.28), 0.8)
