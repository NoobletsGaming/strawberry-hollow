extends Control
## Small, original pen studies drawn directly on the leaf of the journal.
## Coordinates are in the same 300 by 108 plate for both book sizes.

const PEN := Color("704b43")
const FAINT := Color("a7795e")
const LEAF := Color("9aab71")
const LEAF_LIGHT := Color("c4c68d")
const ROSE := Color("d99a8f")
const GOLD := Color("dfb56a")
const WATER := Color("86aeb1")
const PAPER := Color("efd3a7")

var subject := "sprig"
var _draw_pressing := Callable()
var _pressing := ""

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	resized.connect(queue_redraw)

static func kind_for(words: String) -> String:
	var key := words.to_lower()
	if "into the net" in key or "football" in key:
		return "football"
	if "web" in key or "spider" in key or "dew" in key:
		return "web"
	if "bridge" in key or "hazel" in key or "plank" in key:
		return "bridge"
	if "flower" in key or "bloom" in key or "petal" in key or "garden" in key:
		return "flower"
	if "pip" in key or "briar" in key or "friend" in key or "beside" in key:
		return "friends"
	if "home" in key or "house" in key or "room" in key or "moving" in key:
		return "home"
	if "beetle" in key or "bug" in key or "creature" in key:
		return "beetle"
	return "sprig"

func set_pressing(title: String, code: String, draw_pressing: Callable) -> void:
	_draw_pressing=draw_pressing
	_pressing=code
	accessibility_name=title
	queue_redraw()

func set_subject(words: String) -> void:
	_draw_pressing=Callable()
	_pressing=""
	subject = kind_for(words)
	accessibility_name = "Ink study of " + subject
	queue_redraw()

func _draw() -> void:
	if size.x < 1 or size.y < 1:
		return
	if _draw_pressing.is_valid() and not _pressing.is_empty():
		var edge:=minf(minf(size.x,size.y),256.)
		var extent:=Vector2.ONE*edge
		_draw_pressing.call(self,_pressing,Rect2((size-extent)*.5,extent))
		return
	draw_set_transform(Vector2.ZERO, 0.0, size / Vector2(300, 108))
	# A lightly brushed ground and a few marks along its edge.
	_curve(Vector2(23, 92), Vector2(75, 88), Vector2(216, 96), Vector2(280, 90), FAINT, 0.9)
	for i in 15:
		var x := 33.0 + i * 16.1
		_stroke(Vector2(x, 94 + sin(i * 1.8) * 1.4), Vector2(x + 5, 93 + sin(i) * 1.4), Color(FAINT, 0.62), 0.8)
	match subject:
		"football": _football()
		"web": _web()
		"bridge": _bridge()
		"flower": _flower()
		"friends": _friends()
		"home": _home()
		"beetle": _beetle()
		_: _sprig()
	draw_set_transform(Vector2.ZERO)

func _stroke(a: Vector2, b: Vector2, hue := PEN, width := 1.4) -> void:
	draw_line(a, b, hue, width, true)

func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, hue := PEN, width := 1.4) -> void:
	var pts := PackedVector2Array([a])
	for i in range(1, 13):
		pts.append(a.bezier_interpolate(b, c, d, i / 12.0))
	draw_polyline(pts, hue, width, true)

func _ellipse(center: Vector2, radii: Vector2, fill: Color, edge := PEN) -> void:
	var pts := PackedVector2Array()
	for i in 32:
		var angle := TAU * i / 32.0
		pts.append(center + Vector2(cos(angle), sin(angle)) * radii)
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, edge, 1.25, true)

func _leaf(a: Vector2, b: Vector2, breadth: float, fill := LEAF) -> void:
	var axis := b - a
	var side := axis.normalized().orthogonal() * breadth
	var pts := PackedVector2Array([a])
	for i in range(1, 13):
		pts.append(a.bezier_interpolate(a + axis * 0.20 + side, a + axis * 0.72 + side * 1.15, b, i / 12.0))
	for i in range(1, 13):
		pts.append(b.bezier_interpolate(a + axis * 0.74 - side * 0.93, a + axis * 0.22 - side, a, i / 12.0))
	draw_colored_polygon(pts, Color(fill, 0.66))
	draw_polyline(pts, PEN, 1.45, true)
	_curve(a, a + axis * 0.33 + side * 0.10, a + axis * 0.71 + side * 0.08, b, PEN, 1.05)
	for i in range(2, 7):
		var t := i / 8.0
		var mid := a + axis * t
		var reach := sin(t * PI) * 0.72
		_stroke(mid, mid + axis * 0.12 + side * reach, Color(PEN, 0.67), 0.7)
		_stroke(mid, mid + axis * 0.10 - side * reach, Color(PEN, 0.58), 0.7)

func _sprig() -> void:
	_curve(Vector2(94, 94), Vector2(129, 74), Vector2(161, 47), Vector2(201, 17))
	_curve(Vector2(96, 96), Vector2(136, 73), Vector2(167, 41), Vector2(203, 18), FAINT, 0.75)
	_leaf(Vector2(121, 79), Vector2(79, 44), 15, LEAF_LIGHT)
	_leaf(Vector2(139, 63), Vector2(137, 25), 12)
	_leaf(Vector2(155, 50), Vector2(200, 60), 15, LEAF_LIGHT)
	_leaf(Vector2(172, 37), Vector2(173, 12), 9)
	_leaf(Vector2(187, 26), Vector2(221, 20), 9)
	_leaf(Vector2(105, 87), Vector2(67, 77), 10)

func _web() -> void:
	var hub := Vector2(153, 53)
	var rim := PackedVector2Array([Vector2(72, 23), Vector2(114, 13), Vector2(163, 10),
		Vector2(210, 19), Vector2(231, 47), Vector2(217, 77), Vector2(179, 91),
		Vector2(131, 91), Vector2(88, 75), Vector2(69, 49)])
	for point in rim:
		_stroke(hub, point, PEN, 1.15)
	for ring in range(1, 7):
		var amount := ring / 6.0
		for i in rim.size():
			var a := hub.lerp(rim[i], amount)
			var b := hub.lerp(rim[(i + 1) % rim.size()], amount)
			var middle := a.lerp(b, 0.5).lerp(hub, 0.09)
			_curve(a, a.lerp(middle, 0.8), b.lerp(middle, 0.8), b, Color(PEN, 0.84), 0.9)
	for i in [1, 3, 4, 7, 8]:
		var bead := hub.lerp(rim[i], 0.72)
		_ellipse(bead, Vector2(2.5, 3.7), Color(WATER, 0.77))
		_stroke(bead + Vector2(-0.8, -1.6), bead + Vector2(0.2, -2.2), PAPER, 0.8)

func _bridge() -> void:
	_curve(Vector2(47, 84), Vector2(103, 31), Vector2(191, 22), Vector2(254, 78), PEN, 2.0)
	_curve(Vector2(43, 91), Vector2(100, 42), Vector2(190, 31), Vector2(251, 87), PEN, 1.9)
	_curve(Vector2(46, 94), Vector2(102, 48), Vector2(186, 37), Vector2(250, 91), FAINT, 1.0)
	for i in 13:
		var t := i / 12.0
		var upper := Vector2(48, 80).bezier_interpolate(Vector2(101, 32), Vector2(192, 24), Vector2(252, 76), t)
		_stroke(upper, upper + Vector2(-5, 8), PEN, 1.25)
		_stroke(upper + Vector2(-3, 2), upper + Vector2(-1, 4), FAINT, 0.8)
	for x in [65, 230]:
		_stroke(Vector2(x, 87), Vector2(x - 2, 44), PEN, 2.1)
		_stroke(Vector2(x + 4, 86), Vector2(x + 2, 45), PEN, 1.5)
		_stroke(Vector2(x - 5, 51), Vector2(x + 5, 56), FAINT, 2.0)
		_stroke(Vector2(x - 5, 56), Vector2(x + 5, 51), PEN, 1.0)
	_curve(Vector2(63, 45), Vector2(106, 3), Vector2(184, 3), Vector2(229, 45), PEN, 1.2)
	for i in range(1, 8):
		var x := 80.0 + i * 17
		var y := 16.0 + pow((x - 150.0) / 70.0, 2) * 22
		_stroke(Vector2(x, y), Vector2(x - 3, y + 18), FAINT, 0.8)

func _flower() -> void:
	_curve(Vector2(135, 94), Vector2(148, 72), Vector2(151, 56), Vector2(158, 40), PEN, 1.8)
	_leaf(Vector2(146, 77), Vector2(112, 62), 9)
	_leaf(Vector2(150, 68), Vector2(187, 55), 10, LEAF_LIGHT)
	var center := Vector2(159, 35)
	for i in 5:
		var angle := TAU * i / 5.0 - PI * 0.5
		var axis := Vector2(cos(angle), sin(angle))
		var side := axis.orthogonal()
		var tip := center + axis * 23
		var pts := PackedVector2Array([center])
		for j in range(1, 10):
			pts.append(center.bezier_interpolate(center + axis * 14 + side * 13, tip + side * 8, tip, j / 9.0))
		for j in range(1, 10):
			pts.append(tip.bezier_interpolate(tip - side * 8, center + axis * 10 - side * 13, center, j / 9.0))
		draw_colored_polygon(pts, Color(ROSE, 0.75))
		draw_polyline(pts, PEN, 1.25, true)
		_stroke(center + axis * 6, center + axis * 15, Color(PEN, 0.65), 0.75)
	_ellipse(center, Vector2(5.6, 5.0), GOLD)
	for i in 5:
		var angle := TAU * i / 5.0
		draw_circle(center + Vector2(cos(angle), sin(angle)) * 2.8, 0.7, PEN)

func _friends() -> void:
	# Chibi's round goggles and scarf face Pip's leaf wings over a shared leaf.
	# The figures lean towards the same point on the page.
	_leaf(Vector2(195, 61), Vector2(225, 26), 9, WATER)
	_leaf(Vector2(196, 63), Vector2(231, 52), 8, LEAF_LIGHT)
	# Chibi's coat, rolled hem and sleeve.
	draw_colored_polygon(PackedVector2Array([Vector2(104, 54), Vector2(124, 53), Vector2(130, 65),
		Vector2(128, 84), Vector2(101, 85), Vector2(97, 72)]), Color(LEAF_LIGHT, 0.72))
	_curve(Vector2(106, 54), Vector2(97, 61), Vector2(99, 75), Vector2(100, 85), PEN, 1.7)
	_curve(Vector2(125, 54), Vector2(131, 65), Vector2(128, 75), Vector2(128, 84), PEN, 1.6)
	_curve(Vector2(99, 82), Vector2(108, 85), Vector2(120, 85), Vector2(129, 82), PEN, 1.4)
	for i in 7:
		var x := 103.0 + i * 3.5
		_stroke(Vector2(x, 82), Vector2(x + 0.5, 85), FAINT, 0.7)
	# A coral scarf curls across the collar.
	draw_colored_polygon(PackedVector2Array([Vector2(101, 53), Vector2(126, 51), Vector2(129, 56),
		Vector2(119, 63), Vector2(105, 60)]), Color(ROSE, 0.88))
	_curve(Vector2(101, 53), Vector2(106, 62), Vector2(119, 65), Vector2(129, 56), PEN, 1.25)
	_curve(Vector2(107, 57), Vector2(112, 62), Vector2(118, 60), Vector2(123, 57), FAINT, 0.8)
	# Hair behind a smaller, warm face and a fringe that falls across it.
	_ellipse(Vector2(113, 35), Vector2(17, 19), Color(ROSE, 0.68))
	_ellipse(Vector2(118, 39), Vector2(12, 15), Color(PAPER, 0.96))
	_curve(Vector2(102, 35), Vector2(104, 23), Vector2(115, 23), Vector2(119, 26), PEN, 1.5)
	_curve(Vector2(108, 32), Vector2(114, 35), Vector2(119, 27), Vector2(126, 31), PEN, 1.3)
	_curve(Vector2(104, 37), Vector2(101, 43), Vector2(102, 48), Vector2(109, 50), PEN, 1.0)
	_curve(Vector2(109, 21), Vector2(105, 15), Vector2(112, 12), Vector2(116, 15), PEN, 1.2)
	_leaf(Vector2(115, 19), Vector2(121, 10), 3, LEAF)
	_ellipse(Vector2(110, 26), Vector2(4.1, 3.3), Color(WATER, 0.78))
	_ellipse(Vector2(120, 25), Vector2(4.1, 3.3), Color(WATER, 0.78))
	_stroke(Vector2(114, 26), Vector2(116, 26), PEN, 1.0)
	draw_circle(Vector2(124, 39), 1.3, PEN, true, -1, true)
	_curve(Vector2(122, 45), Vector2(125, 47), Vector2(127, 46), Vector2(128, 44), PEN, 1.0)
	# Pip's leaf-shaped tunic and layered skirt.
	draw_colored_polygon(PackedVector2Array([Vector2(171, 53), Vector2(188, 52), Vector2(195, 66),
		Vector2(201, 79), Vector2(187, 85), Vector2(170, 82), Vector2(163, 77), Vector2(170, 65)]), Color(GOLD, 0.66))
	_curve(Vector2(171, 53), Vector2(171, 64), Vector2(168, 72), Vector2(163, 77), PEN, 1.6)
	_curve(Vector2(188, 53), Vector2(191, 66), Vector2(197, 72), Vector2(201, 79), PEN, 1.6)
	_curve(Vector2(163, 77), Vector2(172, 87), Vector2(190, 86), Vector2(201, 79), PEN, 1.5)
	for i in 4:
		var x := 172.0 + i * 6
		_curve(Vector2(x, 69), Vector2(x - 2, 75), Vector2(x - 1, 79), Vector2(x + 1, 81), FAINT, 0.8)
	_ellipse(Vector2(181, 35), Vector2(15, 18), Color(LEAF, 0.73))
	_ellipse(Vector2(177, 39), Vector2(11, 14), Color(PAPER, 0.96))
	_curve(Vector2(166, 34), Vector2(172, 23), Vector2(186, 24), Vector2(192, 32), PEN, 1.4)
	_curve(Vector2(169, 31), Vector2(173, 34), Vector2(178, 27), Vector2(183, 28), PEN, 1.2)
	_curve(Vector2(187, 31), Vector2(194, 39), Vector2(192, 46), Vector2(188, 50), PEN, 1.1)
	_leaf(Vector2(189, 26), Vector2(198, 17), 3.5, LEAF_LIGHT)
	draw_circle(Vector2(171, 39), 1.3, PEN, true, -1, true)
	_curve(Vector2(169, 45), Vector2(171, 47), Vector2(173, 47), Vector2(175, 45), PEN, 1.0)
	# Sleeves, hands and the little leaf between them.
	_curve(Vector2(122, 60), Vector2(128, 63), Vector2(135, 68), Vector2(143, 64), PEN, 2.0)
	_curve(Vector2(123, 64), Vector2(130, 69), Vector2(136, 71), Vector2(143, 66), FAINT, 1.0)
	_curve(Vector2(171, 58), Vector2(163, 63), Vector2(157, 66), Vector2(150, 63), PEN, 1.8)
	_curve(Vector2(169, 62), Vector2(163, 68), Vector2(157, 68), Vector2(151, 65), FAINT, 1.0)
	_ellipse(Vector2(144, 64), Vector2(2.8, 1.8), Color(PAPER, 0.96))
	_ellipse(Vector2(149, 63), Vector2(2.8, 1.8), Color(PAPER, 0.96))
	_leaf(Vector2(146, 62), Vector2(159, 51), 4, LEAF_LIGHT)
	_curve(Vector2(97, 87), Vector2(127, 89), Vector2(178, 88), Vector2(202, 85), PEN, 1.25)

func _home() -> void:
	_stroke(Vector2(100, 53), Vector2(100, 89), PEN, 1.8)
	_stroke(Vector2(100, 89), Vector2(194, 89), PEN, 1.8)
	_stroke(Vector2(194, 89), Vector2(194, 51), PEN, 1.8)
	_curve(Vector2(87, 53), Vector2(111, 30), Vector2(127, 21), Vector2(147, 13), PEN, 2.2)
	_curve(Vector2(147, 13), Vector2(166, 21), Vector2(190, 38), Vector2(205, 54), PEN, 2.2)
	_curve(Vector2(88, 56), Vector2(117, 40), Vector2(174, 41), Vector2(204, 56), PEN, 1.6)
	for i in range(1, 9):
		var x := 100.0 + i * 11
		_stroke(Vector2(x, 46), Vector2(x - 4, 40 - sin(i * 0.35) * 13), FAINT, 0.8)
	_curve(Vector2(139, 89), Vector2(138, 63), Vector2(157, 63), Vector2(157, 89), PEN, 1.6)
	_ellipse(Vector2(153, 79), Vector2(1.2, 1.2), GOLD)
	_ellipse(Vector2(114, 68), Vector2(6, 7), GOLD)
	_stroke(Vector2(108, 68), Vector2(120, 68), PEN, 0.85)
	_stroke(Vector2(114, 61), Vector2(114, 75), PEN, 0.85)

func _beetle() -> void:
	for direction in [-1.0, 1.0]:
		for i in 3:
			var y := 39.0 + i * 16
			var a := Vector2(150 + direction * 11, y)
			var b := Vector2(150 + direction * (28 + i * 3), y - 7 + i * 4)
			var c := Vector2(150 + direction * (38 + i * 4), y + 3 + i * 5)
			_stroke(a, b, PEN, 1.6)
			_stroke(b, c, PEN, 1.4)
	_ellipse(Vector2(150, 62), Vector2(18, 25), Color(LEAF, 0.8))
	_stroke(Vector2(150, 38), Vector2(150, 86), PEN, 1.4)
	_ellipse(Vector2(150, 37), Vector2(13, 10), GOLD)
	for direction in [-1.0, 1.0]:
		_curve(Vector2(150 + direction * 6, 30), Vector2(150 + direction * 9, 21), Vector2(150 + direction * 14, 19), Vector2(150 + direction * 19, 18), PEN, 1.2)
		for i in range(1, 6):
			var y := 40.0 + i * 6
			_stroke(Vector2(150 + direction * 3, y), Vector2(150 + direction * (12 + sin(i * 0.5) * 2), y + 2), FAINT, 0.75)

# A five-sided leather patch comes into view as the ball spins past the
# post. The grass is pressed flat where it came through.
func _football() -> void:
	var cord:=Color(FAINT,.66)
	for i in 6:
		var u:=i*.20
		_curve(Vector2(168+72*u,23),Vector2(166+83*u,49),Vector2(172+82*u,55),Vector2(171+84*u,88),cord,1.)
	for i in 5:
		var u:=i*.20
		_curve(Vector2(168+2*u,32+57*u),Vector2(193,36+59*u),Vector2(222,35+58*u),Vector2(243+13*u,32+57*u),cord,1.)
	_curve(Vector2(154,86),Vector2(153,62),Vector2(156,29),Vector2(155,20),PEN,3.2)
	_curve(Vector2(155,20),Vector2(180,19),Vector2(222,21),Vector2(241,20),PEN,2.9)
	_curve(Vector2(241,21),Vector2(243,41),Vector2(253,69),Vector2(256,87),PEN,1.6)
	_curve(Vector2(43,55),Vector2(63,50),Vector2(77,52),Vector2(83,54),FAINT,1.1)
	_stroke(Vector2(61,61),Vector2(77,60),PEN)
	_stroke(Vector2(78,41),Vector2(94,43),FAINT)
	_ellipse(Vector2(124,88),Vector2(41,4),Color(FAINT,.28),Color(FAINT,.55))
	var c:=Vector2(120,55)
	_ellipse(c,Vector2(33,33),Color("ffefca"))
	var centre:=PackedVector2Array()
	for i in 5:
		var a:=i*TAU*.2-1.85
		var aim:=Vector2.from_angle(a)
		var crosswise:=aim.orthogonal()
		var joint:=c+aim*24.
		centre.append(c+aim*12.)
		_stroke(c+aim*12.,joint)
		var wing:=PackedVector2Array([joint,c+aim*29.+crosswise*9.,c+aim*31.+crosswise*8.,c+aim*32.7,c+aim*31.-crosswise*8.,c+aim*29.-crosswise*9.])
		draw_colored_polygon(wing,PEN)
	draw_colored_polygon(centre,PEN)
	for i in 3:
		var offset:=float(i)*1.95
		_curve(Vector2(99,73+offset),Vector2(108,80+offset),Vector2(121,83+offset),Vector2(129,81+offset),cord,.8)
	for i in 5:
		var x:=61.+i*38.2
		_leaf(Vector2(x,90),Vector2(x-6,84-i%2*4),1.8,LEAF)
		_leaf(Vector2(x,90),Vector2(x+5,80+i%3),1.6,LEAF_LIGHT)
