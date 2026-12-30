extends RefCounted
## Small pen and watercolour studies, drawn at the places Chibi has found.
## All studies share a 56-unit plate. The caller supplies their size on paper.

const INK := Color("67483c")
const LIGHT := Color("aa805c")
const LEAF := Color("849653")
const LEAF_LIGHT := Color("b2b878")
const BLUE := Color("78a0a1")
const ROSE := Color("d78f83")
const GOLD := Color("c49753")
const PAPER := Color("efd6ae")
const WOOD := Color("a87549")

var _canvas: CanvasItem
var _opacity := 1.
var _wash := 1.

func paint(canvas: CanvasItem, kind: String, at: Vector2, diameter: float, stage: String) -> void:
	_canvas = canvas
	_opacity = .43 if stage == "outline" else 1.
	_wash = 0. if stage == "outline" else .73
	_canvas.draw_set_transform(at, 0., Vector2.ONE * diameter / 56.)
	match kind:
		"house": _house(false)
		"cottage": _cottage()
		"pitch", "park": _park(kind == "pitch")
		"gate": _gate()
		"bridge": _bridge()
		"root_bridge": _root_bridge()
		"leaf_hat": _leaf_hat()
		"squirrel": _squirrel()
		"ribbons": _press()
		"nursery": _cuttings()
		"catcher": _catcher()
		"still_water": _frog_pond()
		"paper_skiff": _paper_skiff()
		"maple_pair": _maple_pair()
		"landing_far","landing_home": _landing(kind=="landing_home")
		"bilberry","marigold","lilac": _dye_plant(kind)
		"log": _log()
		"web": _web(false)
		"nest": _nest()
		"loom": _loom()
		"creek", "pool": _water(kind == "pool")
		"tree", "glen": _tree(kind == "glen")
		"meadow", "daisy", "tea": _flowers(kind)
		"seeds", "berry": _seeds(kind == "berry")
		"wheel": _wheel()
		"frog": _frog()
		"bee": _bee()
		"snail": _snail()
		"moth", "butterfly": _winged(kind == "moth")
		"pip", "briar", "elder", "friend": _friend(kind)
		_: _leaf_study()
	_canvas.draw_set_transform(Vector2.ZERO)

func _ink(c: Color, amount := 1.) -> Color:
	return Color(c, c.a * _opacity * amount)

func _line(a: Vector2, b: Vector2, color := INK, width := 1.3) -> void:
	_canvas.draw_line(a, b, _ink(color), width, true)

func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2, color := INK, width := 1.3) -> void:
	var points := PackedVector2Array([a])
	for i in range(1, 13):
		points.append(a.bezier_interpolate(b, c, d, i / 12.))
	_canvas.draw_polyline(points, _ink(color), width, true)

func _shape(points: Array, color: Color, edge := INK, width := 1.25) -> void:
	var p := PackedVector2Array(points)
	if _wash > 0.:
		_canvas.draw_colored_polygon(p, _ink(color, _wash))
	p.append(p[0])
	_canvas.draw_polyline(p, _ink(edge), width, true)

func _oval(at: Vector2, radius: Vector2, color: Color, edge := INK) -> void:
	var p := PackedVector2Array()
	for i in 28:
		var a := TAU * i / 28.
		p.append(at + Vector2(cos(a), sin(a)) * radius)
	if _wash > 0.:
		_canvas.draw_colored_polygon(p, _ink(color, _wash))
	p.append(p[0])
	_canvas.draw_polyline(p, _ink(edge), 1.2, true)

func _leaf(a: Vector2, b: Vector2, width: float, color := LEAF) -> void:
	var axis := b - a
	var side := axis.normalized().orthogonal() * width
	var p := PackedVector2Array([a])
	for i in range(1, 9):
		p.append(a.bezier_interpolate(a + axis * .22 + side, b + side * .70, b, i / 8.))
	for i in range(1, 9):
		p.append(b.bezier_interpolate(b - side * .70, a + axis * .22 - side, a, i / 8.))
	if _wash > 0.: _canvas.draw_colored_polygon(p, _ink(color, _wash))
	_canvas.draw_polyline(p, _ink(INK), 1.15, true)
	_line(a, b, LIGHT, .9)
	for i in range(2, 5):
		var q := a + axis * (i / 6.)
		_line(q, q + axis * .12 + side * .55, LIGHT, .7)
		_line(q, q + axis * .12 - side * .55, LIGHT, .7)

func _house(woodland: bool) -> void:
	var wall := Color("dbb88a") if woodland else PAPER
	_shape([Vector2(-19, -3), Vector2(1, -10), Vector2(18, -2), Vector2(18, 20), Vector2(-19, 20)], wall)
	_shape([Vector2(-24, -3), Vector2(-1, -23), Vector2(24, -5), Vector2(20, 0), Vector2(-1, -17), Vector2(-21, 1)], WOOD)
	_line(Vector2(-1, -17), Vector2(-1, -10), LIGHT)
	_shape([Vector2(-12, 20), Vector2(-12, 7), Vector2(-6, 4), Vector2(0, 7), Vector2(0, 20)], LEAF)
	_shape([Vector2(5, 4), Vector2(15, 4), Vector2(15, 13), Vector2(5, 13)], BLUE)
	_line(Vector2(10, 4), Vector2(10, 13))
	_line(Vector2(5, 8), Vector2(15, 8))
	_line(Vector2(-17, 22), Vector2(21, 22), LIGHT, 1.)
	_line(Vector2(-7, 13), Vector2(-5, 13), GOLD, 2.)
	for i in 5:
		_line(Vector2(-18 + i * 4, 2), Vector2(-16 + i * 4, 0), LIGHT, .7)

## The guest room sits under the rounded acorn roof, with its own round
## window. The cap is drawn first so its overlapping scales read clearly.
func _cottage() -> void:
	_shape([Vector2(-16, -1), Vector2(15, -1), Vector2(15, 15), Vector2(10, 20),
		Vector2(-9, 21), Vector2(-16, 16)], Color("dfbc87"))
	for x in [-12., -7., 0., 8., 13.]:
		_curve(Vector2(x, 1), Vector2(x - 1, 7), Vector2(x + 1, 14), Vector2(x, 18), LIGHT, .8)
	_shape([Vector2(-21, 1), Vector2(-20, -6), Vector2(-17, -13), Vector2(-12, -18),
		Vector2(-5, -21), Vector2(2, -22), Vector2(10, -19), Vector2(16, -14),
		Vector2(20, -8), Vector2(22, 0), Vector2(19, 3), Vector2(10, 5),
		Vector2(0, 6), Vector2(-11, 5), Vector2(-19, 3)], WOOD)
	for y in [-12., -6., 0.]:
		var spread := 13. if y < -10. else (18. if y < -3. else 20.)
		for j in range(5):
			var x := lerpf(-spread, spread, (j + .5) / 5.)
			_curve(Vector2(x - spread / 5., y), Vector2(x - spread / 8., y + 3.),
				Vector2(x + spread / 8., y + 3.), Vector2(x + spread / 5., y), LIGHT, .85)
	_curve(Vector2(-3, -22), Vector2(-2, -27), Vector2(2, -27), Vector2(4, -24), INK, 1.5)
	_leaf(Vector2(1, -25), Vector2(10, -27), 2.6)
	_oval(Vector2(7, 11), Vector2(5.8, 5.8), WOOD)
	_oval(Vector2(7, 11), Vector2(4.2, 4.2), BLUE)
	_line(Vector2(7, 7), Vector2(7, 15), INK, .85)
	_line(Vector2(3, 11), Vector2(11, 11), INK, .85)
	_shape([Vector2(-12, 20), Vector2(-12, 12), Vector2(-10, 8), Vector2(-6, 7),
		Vector2(-2, 9), Vector2(-1, 13), Vector2(-1, 20)], LEAF)
	_oval(Vector2(-4, 15), Vector2(1.1, 1.1), GOLD)
	_line(Vector2(-18, 22), Vector2(19, 21), LIGHT, 1.)

## A moss-lined woven bowl under a flower, with a small sleeping dormouse.
func _nest() -> void:
	_shape([Vector2(-22, 5), Vector2(-17, 15), Vector2(-8, 20), Vector2(3, 21),
		Vector2(14, 17), Vector2(21, 7), Vector2(19, 3), Vector2(-19, 1)], WOOD)
	_oval(Vector2(0, 5), Vector2(22, 8), LEAF)
	_oval(Vector2(0, 5), Vector2(15, 5), LEAF_LIGHT)
	for y in [10., 14., 17.]:
		_curve(Vector2(-18 + (y - 10.) * .7, y - 2.), Vector2(-6, y + 3.),
			Vector2(7, y + 4.), Vector2(18 - (y - 10.) * .7, y - 2.), LIGHT, 1.)
	for x in range(-15, 16, 5):
		_line(Vector2(x, 9), Vector2(x + 3, 17 - absf(x) * .10), INK, .75)
	_oval(Vector2(-1, 3), Vector2(8, 3.8), Color("bf9468"))
	_oval(Vector2(-7, 0), Vector2(2.5, 2.5), WOOD)
	_curve(Vector2(-8, 3), Vector2(-7, 4), Vector2(-5, 4), Vector2(-4, 3), INK, .8)
	_curve(Vector2(12, 3), Vector2(17, -4), Vector2(11, -12), Vector2(14, -19), LEAF, 1.4)
	_leaf(Vector2(14, -7), Vector2(5, -13), 3.5)
	_bloom(Vector2(14, -20), 5., ROSE)

func _park(pitch: bool) -> void:
	if pitch:
		_shape([Vector2(-24, 9), Vector2(-8, -17), Vector2(23, -12), Vector2(12, 19)], LEAF_LIGHT)
		_line(Vector2(-17, 0), Vector2(18, 5), LIGHT)
		_oval(Vector2(0, 1), Vector2(5, 3), LEAF_LIGHT)
		_line(Vector2(-13, -12), Vector2(-8, -21))
		_line(Vector2(-8, -21), Vector2(-1, -20))
		_line(Vector2(-1, -20), Vector2(-5, -13))
	else:
		_tree_at(Vector2(-7, 1), .75)
		_line(Vector2(2, 14), Vector2(22, 14))
		_line(Vector2(4, 10), Vector2(20, 10))
		_line(Vector2(6, 10), Vector2(5, 20))
		_line(Vector2(18, 10), Vector2(20, 20))

func _gate() -> void:
	for x in [-20., 20.]:
		_shape([Vector2(x - 3, 20), Vector2(x - 3, -18), Vector2(x + 3, -20), Vector2(x + 3, 20)], WOOD)
	for x in range(-14, 15, 5):
		_line(Vector2(x, 17), Vector2(x, -12 - 5 * (1. - absf(x) / 16.)))
	_curve(Vector2(-17, -8), Vector2(-6, -17), Vector2(6, -17), Vector2(17, -8))
	_line(Vector2(-17, 10), Vector2(17, 10))

func _bridge() -> void:
	_shape([Vector2(-23, 9), Vector2(-13, -3), Vector2(0, -8), Vector2(13, -3), Vector2(23, 9), Vector2(21, 14), Vector2(10, 3), Vector2(0, 0), Vector2(-11, 4), Vector2(-21, 15)], WOOD)
	_curve(Vector2(-22, 0), Vector2(-9, -20), Vector2(9, -20), Vector2(22, 0))
	for i in 9:
		var x := -19. + i * 4.75
		var y := -7. + pow(x / 19., 2.) * 14.
		_line(Vector2(x, y), Vector2(x, y - 8.), LIGHT, 1.)
	_water_lines(Vector2(0, 17), 1.)

func _log() -> void:
	_shape([Vector2(-18, -4), Vector2(15, -18), Vector2(23, -6), Vector2(-10, 14)], WOOD)
	_oval(Vector2(-15, 5), Vector2(8, 11), GOLD)
	_oval(Vector2(-15, 5), Vector2(4.5, 7), WOOD)
	for i in 4:
		_curve(Vector2(-8, -2 + i * 3), Vector2(1, -6 + i * 3), Vector2(10, -11 + i * 3), Vector2(17, -15 + i * 3), LIGHT, .9)
	_leaf(Vector2(5, -10), Vector2(13, -23), 5)

func _web(nest: bool) -> void:
	var hub := Vector2(0, -1)
	var rim := PackedVector2Array()
	for i in 9:
		var a := TAU * i / 9. - .3
		rim.append(Vector2(cos(a) * 23., sin(a) * (16. if nest else 21.)))
		_line(hub, rim[i], LIGHT, 1.)
	for ring in range(1, 6):
		for i in rim.size():
			var a := hub.lerp(rim[i], ring / 5.)
			var b := hub.lerp(rim[(i + 1) % rim.size()], ring / 5.)
			_curve(a, a.lerp(hub, .08), b.lerp(hub, .08), b, INK, .95)
	for i in [1, 4, 6]:
		_oval(hub.lerp(rim[i], .75), Vector2(2, 3), BLUE)

func _water_lines(at: Vector2, scale_: float) -> void:
	for i in 3:
		var y := at.y + i * 3. * scale_
		_curve(Vector2(at.x - 18. * scale_, y), Vector2(at.x - 7. * scale_, y - 3. * scale_), Vector2(at.x + 5. * scale_, y + 2. * scale_), Vector2(at.x + 17. * scale_, y - 1. * scale_), BLUE, 1.2)

func _water(pool: bool) -> void:
	if pool:
		_oval(Vector2(0, 4), Vector2(24, 15), BLUE)
		_water_lines(Vector2(0, 2), .83)
		_leaf(Vector2(11, -4), Vector2(22, -15), 5)
	else:
		_shape([Vector2(-24, -12), Vector2(-9, -15), Vector2(1, -7), Vector2(13, -6), Vector2(24, -12), Vector2(24, 4), Vector2(10, 11), Vector2(-1, 8), Vector2(-12, 0), Vector2(-24, 4)], BLUE)
		_water_lines(Vector2(0, -3), .76)

func _tree_at(at: Vector2, factor: float) -> void:
	_shape([at + Vector2(-4, 19) * factor, at + Vector2(-2, -6) * factor,
		at + Vector2(3, -9) * factor, at + Vector2(4, 15) * factor,
		at + Vector2(9, 20) * factor, at + Vector2(0, 18) * factor, at + Vector2(-8, 21) * factor], WOOD)
	for canopy in [[-11., -7., 10., 10.], [10., -8., 12., 10.], [0., -15., 12., 10.], [-1., -6., 13., 9.]]:
		_oval(at + Vector2(canopy[0], canopy[1]) * factor, Vector2(canopy[2], canopy[3]) * factor, LEAF_LIGHT if canopy[1] < -10 else LEAF)
	for i in 5:
		_line(at + Vector2(-11 + i * 5, -8 + sin(i) * 3) * factor,
			at + Vector2(-8 + i * 5, -11 + sin(i) * 3) * factor, LIGHT, .8)

func _tree(group: bool) -> void:
	if group:
		_tree_at(Vector2(-12, 1), .54)
		_tree_at(Vector2(12, 0), .57)
	_tree_at(Vector2(0, 0), .92)

func _bloom(at: Vector2, r: float, hue: Color) -> void:
	for i in 5:
		var a := TAU * i / 5. - PI * .5
		_oval(at + Vector2(cos(a), sin(a)) * r * .61, Vector2.ONE * r * .43, hue, LIGHT)
	_oval(at, Vector2.ONE * r * .25, GOLD)

func _flowers(kind: String) -> void:
	var count := 1 if kind == "daisy" else 3
	for i in count:
		var x := (i - (count - 1) * .5) * 13.
		var top := Vector2(x + sin(i * 2.) * 3., -12. + absf(x) * .32)
		_curve(Vector2(x - 2, 20), Vector2(x + 3, 8), top + Vector2(-2, 7), top, INK, 1.4)
		_leaf(Vector2(x, 11), Vector2(x - 8, 3), 3.)
		_bloom(top, 8. if count == 1 else 5.5, PAPER if kind == "daisy" else ROSE)
	_line(Vector2(-19, 22), Vector2(19, 21), LIGHT, .9)

func _seeds(berry: bool) -> void:
	_curve(Vector2(-13, 21), Vector2(-9, 4), Vector2(4, -5), Vector2(12, -20))
	for i in 4:
		var at := Vector2(-8 + i * 5, 10 - i * 8)
		_leaf(at, at + Vector2(-10 if i % 2 else 10, -8), 4.)
		if berry: _oval(at + Vector2(3, 4), Vector2(4.5, 4.5), ROSE)
		else: _oval(at + Vector2(-2, -3), Vector2(2.5, 4.5), GOLD)

func _wheel() -> void:
	_oval(Vector2.ZERO, Vector2(21, 21), WOOD)
	_oval(Vector2.ZERO, Vector2(16, 16), PAPER)
	for i in 8:
		var a := TAU * i / 8.
		_line(Vector2.ZERO, Vector2(cos(a), sin(a)) * 17.)
	_oval(Vector2.ZERO, Vector2(4, 4), GOLD)

func _frog() -> void:
	_oval(Vector2(0, 8), Vector2(18, 10), LEAF)
	_oval(Vector2(-9, 4), Vector2(8, 8), LEAF_LIGHT)
	_oval(Vector2(9, 4), Vector2(8, 8), LEAF_LIGHT)
	for x in [-9., 9.]:
		_oval(Vector2(x, -7), Vector2(5, 5), LEAF_LIGHT)
		_oval(Vector2(x, -7), Vector2(1.8, 2.5), INK)
	_curve(Vector2(-8, 5), Vector2(-3, 9), Vector2(3, 9), Vector2(8, 5))

func _bee() -> void:
	_oval(Vector2(-6, -12), Vector2(8, 5), BLUE)
	_oval(Vector2(5, -13), Vector2(8, 5), BLUE)
	_oval(Vector2(0, 3), Vector2(17, 10), GOLD)
	for x in [-8., 0., 8.]:
		_curve(Vector2(x, -5), Vector2(x - 3, -1), Vector2(x - 3, 6), Vector2(x, 11), INK, 2.4)
	_oval(Vector2(16, 1), Vector2(6, 7), WOOD)
	_line(Vector2(18, -4), Vector2(22, -10))
	_line(Vector2(14, -5), Vector2(16, -11))
	for x in [-7., 2., 10.]:
		_line(Vector2(x, 11), Vector2(x - 3, 17), LIGHT)
	_oval(Vector2(18, 0), Vector2(1.4, 1.8), INK)

func _snail() -> void:
	_shape([Vector2(-23, 15), Vector2(-14, 9), Vector2(5, 9), Vector2(13, 3),
		Vector2(18, 4), Vector2(21, 12), Vector2(18, 17), Vector2(-19, 18)], LEAF_LIGHT)
	_oval(Vector2(-4, 0), Vector2(15, 15), WOOD)
	var spiral := PackedVector2Array()
	for i in 55:
		var t := i / 54.
		var a := t * TAU * 2.1
		spiral.append(Vector2(-4, 0) + Vector2(cos(a), sin(a)) * (11. * (1. - t) + 1.))
	_canvas.draw_polyline(spiral, _ink(INK), 1.3, true)
	for x in [14., 20.]:
		_line(Vector2(16, 5), Vector2(x + 2, -4), INK, 1.2)
		_oval(Vector2(x + 2, -5), Vector2(1.8, 1.8), INK)

func _winged(moth: bool) -> void:
	var hue := GOLD if moth else ROSE
	for side in [-1., 1.]:
		var root := Vector2(0, 0)
		var upper := Vector2(side * 23., -19. if moth else -22.)
		var lower := Vector2(side * 19., 14.)
		_leaf(root, upper, 9. if moth else 10., hue)
		_leaf(root + Vector2(0, 4), lower, 7., LEAF_LIGHT if moth else GOLD)
		_oval(Vector2(side * 13., -10.), Vector2(3., 3.), PAPER)
		_curve(Vector2(0, -9), Vector2(side * 2., -15), Vector2(side * 6., -17), Vector2(side * 8., -18))
	_oval(Vector2(0, 2), Vector2(3.2, 12), WOOD)

func _friend(kind: String) -> void:
	var hair := LEAF if kind == "pip" else (GOLD if kind == "elder" else WOOD)
	if kind == "pip":
		_leaf(Vector2(2, 4), Vector2(24, -12), 6., BLUE)
		_leaf(Vector2(4, 7), Vector2(22, 4), 5., LEAF_LIGHT)
	_shape([Vector2(-15, 22), Vector2(-11, 9), Vector2(8, 8), Vector2(16, 22)], LEAF)
	_oval(Vector2(-2, -5), Vector2(14, 16), hair)
	_oval(Vector2(0, -2), Vector2(10, 12), PAPER)
	_curve(Vector2(-10, -8), Vector2(-6, -16), Vector2(1, -10), Vector2(9, -13), INK, 1.4)
	_line(Vector2(3, -2), Vector2(4, -2), INK, 2.)
	_curve(Vector2(1, 3), Vector2(3, 5), Vector2(5, 5), Vector2(7, 3), LIGHT, .9)
	if kind == "briar" or kind == "elder":
		_line(Vector2(-6, -3), Vector2(6, -3), INK, .9)
		_oval(Vector2(-5, -3), Vector2(4, 3), BLUE)
		_oval(Vector2(5, -3), Vector2(4, 3), BLUE)

func _leaf_study() -> void:
	_curve(Vector2(-14, 21), Vector2(-8, 8), Vector2(6, -6), Vector2(16, -20))
	_leaf(Vector2(-8, 10), Vector2(-18, -1), 5.)
	_leaf(Vector2(-2, 3), Vector2(12, -1), 5., LEAF_LIGHT)
	_leaf(Vector2(4, -6), Vector2(2, -19), 4.)
	_leaf(Vector2(10, -14), Vector2(21, -22), 4., LEAF_LIGHT)

func _loom() -> void:
	for x in [-16.,16.]:
		_line(Vector2(x,-20),Vector2(x,21),INK,5.2)
		_line(Vector2(x,-18),Vector2(x,19),WOOD,3.)
	for y in [-14.,12.]:
		_line(Vector2(-21,y),Vector2(21,y),INK,4.)
		_line(Vector2(-21,y),Vector2(21,y),GOLD,2.)
	for i in range(-4,5):
		_line(Vector2(i*3,-14),Vector2(i*3,13),LIGHT,.95)
	for i in range(4):
		var p := Vector2(-13,9-3*i)
		_line(p,p+Vector2(26,0),ROSE if i%2==0 else GOLD,2.9)
		for j in range(i%2,9,2):
			var post := p+Vector2(1+3*j,0)
			_line(post-Vector2(0,1.5),post+Vector2(0,1.5),PAPER,1.4)
	_shape([Vector2(-8,-6),Vector2(6,-10),Vector2(16,-7),Vector2(5,-4)],ROSE)
	_curve(Vector2(5,-6),Vector2(23,-12),Vector2(32,9),Vector2(16,6),INK,1.)
	_leaf(Vector2(-16,-17),Vector2(-26,-25),4.,LEAF)
	_leaf(Vector2(-15,-17),Vector2(-10,-26),3.,LEAF_LIGHT)


func _root_bridge() -> void:
	for strand in 3:
		var dy := strand * 2.5
		_curve(Vector2(-23,8+dy),Vector2(-12, -15+dy),Vector2(16, -13+dy),Vector2(23, 8+dy),INK,3.)
		_curve(Vector2(-23,8+dy),Vector2(-12, -15+dy),Vector2(16, -13+dy),Vector2(23, 8+dy),LEAF if strand!=1 else GOLD,1.8)
	_leaf(Vector2(-8,-7),Vector2(-23,-18),5.,LEAF)
	_leaf(Vector2(5,-4),Vector2(16,-20),5.,LEAF_LIGHT)
	_bloom(Vector2(0,-15),5.6,ROSE)
	_water_lines(Vector2(0,17),1.)


func _leaf_hat() -> void:
	_oval(Vector2(0,8), Vector2(14,12), PAPER)
	for x in [-5.,5.]:
		_oval(Vector2(x,8), Vector2(1.4,1.8), INK)
	_curve(Vector2(-3,14),Vector2(0,16),Vector2(2,15),Vector2(3,13))
	_shape([Vector2(-23,4),Vector2(-10,-12),Vector2(2,-16),Vector2(12,-10),Vector2(23,2),Vector2(5,1),Vector2(-2,-1)],LEAF_LIGHT)
	_curve(Vector2(2,-16),Vector2(2,-22),Vector2(7,-23),Vector2(10,-22),INK,1.5)
	_curve(Vector2(2,-16),Vector2(2,-12),Vector2(-2,-7),Vector2(-2,-1),LEAF,2.)
	_bloom(Vector2(-12,-6),4.,GOLD)


func _squirrel() -> void:
	var chestnut := Color("ac5333")
	var red := Color("dc8650")
	# The tail curls back over itself and finishes behind the ears.
	_oval(Vector2(-11,-5),Vector2(12,17),red)
	_curve(Vector2(-7,-14),Vector2(-23,-14),Vector2(-19,6),Vector2(-7,9),PAPER,3.4)
	_curve(Vector2(-12,-6),Vector2(-10,-12),Vector2(-22,-13),Vector2(-19,-3),chestnut,1.5)
	_oval(Vector2(1,7),Vector2(12,12),chestnut)
	_oval(Vector2(6,9),Vector2(6,9),PAPER)
	_oval(Vector2(-2,17),Vector2(8,3),red)
	_shape([Vector2(2,-9),Vector2(1,-22),Vector2(11,-12)],red)
	_shape([Vector2(10,-12),Vector2(15,-21),Vector2(16,-8)],red)
	_oval(Vector2(10,-5),Vector2(10,9),red)
	_oval(Vector2(17,-2),Vector2(6,4),PAPER)
	_oval(Vector2(22,-4),Vector2(1.9,1.5),INK)
	_oval(Vector2(12,-8),Vector2(2.3,2.8),INK)
	_oval(Vector2(12.7,-8.7),Vector2.ONE*.86,PAPER,PAPER)
	_oval(Vector2(16,10),Vector2(4.9,5.7),GOLD)
	_oval(Vector2(16,6),Vector2(5.7,2.1),WOOD)
	_oval(Vector2(11,10),Vector2(3.1,2.4),red)


func _press() -> void:
	# Use the same order as the three little washing lines at the press.
	for i in 2:
		var x := -18.+36.*i
		_line(Vector2(x,17),Vector2(x,-18),INK,4.)
		_line(Vector2(x-1,17),Vector2(x-1,-17),LIGHT,1.3)
	_shape([Vector2(-23,-13),Vector2(-14,-22),Vector2(16,-22),Vector2(23,-13)],GOLD)
	_line(Vector2(-23,-13),Vector2(23,-13),INK,1.8)
	for j in 3:
		var start := Vector2(-10+j*10,-12)
		var hue:Color=[Color("485a9e"),Color("cb702f"),Color("ab88c4")][j]
		var long := 16. if j==2 else (21. if j==1 else 13.)
		_shape([start+Vector2(-3,0),start+Vector2(3,0),start+Vector2(5,long),start+Vector2(1,long-2),start+Vector2(-2,long+1)],hue)
		_line(start,start+Vector2(1,3),PAPER,1.)
	_oval(Vector2(1,15),Vector2(14,4),PAPER)
	_curve(Vector2(-12,15),Vector2(-11,24),Vector2(12,24),Vector2(14,15),INK,2.)


func _dye_plant(kind:String) -> void:
	_curve(Vector2(-4,22),Vector2(4,9),Vector2(-4,-6),Vector2(4,-14),LEAF,2.8)
	_leaf(Vector2(-1,16),Vector2(-21,1),7)
	_leaf(Vector2(-1,15),Vector2(19,3),6,LEAF_LIGHT)
	if kind=="marigold":
		_bloom(Vector2(1,-8),15.,Color("df7b2a"))
		_bloom(Vector2(1,-8),8.,Color("f5ac36"))
	elif kind=="bilberry":
		_leaf(Vector2(0,-6),Vector2(20,-19),6)
		for at: Vector2 in [Vector2(-9,-11),Vector2(7,-7),Vector2(-3,-1)]:
			_oval(at,Vector2.ONE*7,Color("485a9e"))
			_oval(at-Vector2(2.1,2.3),Vector2.ONE*1.26,Color("b9c6ee"),BLUE)
			_line(at+Vector2(-2,3),at+Vector2(2,3),INK,1.6)
	else:
		for p:Vector2 in [Vector2(-10,-3),Vector2(-1,-10),Vector2(9,-17),Vector2(4,1),Vector2(11,-8)]:
			_bloom(p,7.,Color("ab88c4"))



func _clay_pot(p:Vector2, s:float) -> void:
	_shape([p+Vector2(-9,-4)*s,p+Vector2(9,-4)*s,p+Vector2(6,9)*s,
		p+Vector2(0,10)*s,p+Vector2(-6,9)*s],Color("c87651"))
	_oval(p+Vector2.UP*4*s,Vector2(10,3.4)*s,Color("dc9360"))
	_oval(p+Vector2.UP*4*s,Vector2(7.85,1.68)*s,INK)
	_curve(p+Vector2(-6,0)*s,p+Vector2(-5,3)*s,p+Vector2(5,3)*s,p+Vector2(6,0)*s,PAPER,1.15)
	_line(p+Vector2(-5,2)*s,p+Vector2(-4,6)*s,PAPER,1.05)
	_leaf(p+Vector2.UP*4*s,p+Vector2(-9,-15)*s,4.1*s)
	_leaf(p+Vector2.UP*4*s,p+Vector2(8,-19)*s,4.65*s,LEAF_LIGHT)


func _cuttings() -> void:
	_curve(Vector2(-24,16),Vector2(-12,20),Vector2(16,12),Vector2(24,17),BLUE,1.8)
	_clay_pot(Vector2(-10,3),1.11)
	_clay_pot(Vector2(10,7),.87)
	_oval(Vector2(-1,-18),Vector2(5.3,5.1),ROSE)
	_oval(Vector2(-2,-17),Vector2(1.9,1.9),GOLD)
	_curve(Vector2(-6,21),Vector2(-1,19),Vector2(9,23),Vector2(18,20),BLUE,1.22)


func _landing(home:bool) -> void:
	var sign_x:=1. if home else -1.
	var knot:=Vector2(5.*sign_x,6.)
	var rail:=Vector2(5.*sign_x,-20.)
	_line(knot,rail,INK,2.5)
	_shape([rail,Vector2(20.*sign_x,-15.),Vector2(5.*sign_x,-10.)],GOLD if home else ROSE)
	_curve(Vector2(-24,16),Vector2(-14,12),Vector2(8,21),Vector2(24,14),BLUE,1.84)
	_curve(Vector2(-18,20),Vector2(-3,17),Vector2(5,24),Vector2(14,19),BLUE,1.1)
	var p:=PackedVector2Array()
	for j in 17:
		var t:=float(j)/16.
		p.append(Vector2(-22,0).bezier_interpolate(Vector2(-14,20),Vector2(15,19),Vector2(22,0),t))
	p.append_array(PackedVector2Array([Vector2(12,4),Vector2(1,5),Vector2(-11,4)]))
	_shape(Array(p),LEAF_LIGHT)
	_curve(Vector2(-19,5),Vector2(-8,12),Vector2(8,11),Vector2(19,5),LEAF,1.4)
	for i in [-8,-5,7,10]:
		_line(Vector2(i,5),Vector2(i-2,12),INK,1.)
	if not home:
		_clay_pot(Vector2(7,-3),.714)
	else:
		_leaf(Vector2(-8,4),Vector2(-17,-11),5.)
		_leaf(Vector2(-9,4),Vector2(-4,-9),3.,LEAF_LIGHT)

func _catcher() -> void:
	_curve(Vector2(15,20),Vector2(5,17),Vector2(8,4),Vector2(0,-4),INK,2.6)
	_leaf(Vector2(10,14),Vector2(21,6),4.8,LEAF_LIGHT)
	_oval(Vector2(-2,-2),Vector2(21,9),LEAF)
	_curve(Vector2(-22,-1),Vector2(-7,6),Vector2(3,0),Vector2(18,-3),LEAF_LIGHT,1.7)
	_curve(Vector2(-6,-1),Vector2(-2,-1),Vector2(-1,-.5),Vector2(4,-4),INK,1.)
	_shape([Vector2(-2,-23),Vector2(-8,-12),Vector2(-7,-8),Vector2(-3,-5),Vector2(2,-6),Vector2(5,-11)],BLUE)
	_line(Vector2(-4,-12),Vector2(-3,-15),PAPER,2.1)
	_oval(Vector2(-18,15),Vector2(2.4,3.2),BLUE)

func _frog_pond() -> void:
	_oval(Vector2(0,7),Vector2(22.4,11.3),BLUE)
	_curve(Vector2(-16,9),Vector2(-12,13),Vector2(8,14),Vector2(16,8),PAPER,1.8)
	_oval(Vector2(0,3),Vector2(12,4),LEAF_LIGHT)
	_oval(Vector2(-.2,-2.4),Vector2(10.8,8.2),LEAF)
	for x:float in [-6.,6.]:
		_oval(Vector2(x,-9),Vector2(4.5,5.1),LEAF_LIGHT)
		_oval(Vector2(x-.4,-9.9),Vector2(1.52,1.7),INK)
	_curve(Vector2(-5,-2),Vector2(-3,1),Vector2(3,1),Vector2(5,-2),INK,1.)
	_leaf(Vector2(18,3),Vector2(23,-12),2.5,LEAF_LIGHT)

func _paper_skiff() -> void:
	_curve(Vector2(-24,15),Vector2(-8,10),Vector2(4,20),Vector2(23,12),BLUE,2.2)
	_curve(Vector2(-13,20),Vector2(-9,19),Vector2(3,21),Vector2(13,18),LIGHT,1.2)
	_shape([Vector2(-14,3),Vector2(1,-15),Vector2(14,3)],PAPER)
	_shape([Vector2(-22,-5),Vector2(13,10),Vector2(-11,10)],ROSE)
	_shape([Vector2(-11,10),Vector2(23,-6),Vector2(12,10)],GOLD)
	_line(Vector2(0,-12),Vector2(0,1),LIGHT,1.)
	_line(Vector2(-18,0),Vector2(-11,5),PAPER,1.6)

## Chibi can mark the leaves by daylight. The drawing gives away nothing
## about who might come back when the light changes.
func _maple_pair() -> void:
	_curve(Vector2(-7,3),Vector2(-5,10),Vector2(-4,16),Vector2(4,22),INK,1.6)
	_curve(Vector2(11,7),Vector2(6,13),Vector2(-1,12),Vector2(-8,20),INK,1.4)
	_maple(Vector2(-8,4),-.45,1.02,Color("cf8260"))
	_maple(Vector2(9,8),.58,.77,Color("ddad58"))

func _maple(base: Vector2, turn: float, size: float, wash: Color) -> void:
	var pose := Transform2D(turn, base).scaled_local(Vector2.ONE * size)
	var rim := []
	for point: Vector2 in [Vector2(-1,0),Vector2(-10,2),Vector2(-9,-2),
			Vector2(-17,-8),Vector2(-13,-9),Vector2(-15,-15),Vector2(-6,-11),
			Vector2(-8,-21),Vector2(-4,-19),Vector2(0,-28),Vector2(4,-19),
			Vector2(7,-21),Vector2(6,-10),Vector2(15,-15),Vector2(13,-9),
			Vector2(17,-7),Vector2(9,-2),Vector2(10,2),Vector2(1,0)]:
		rim.append(pose * point)
	_shape(rim,wash,INK,1.4)
	if _wash > .0:
		_canvas.draw_colored_polygon(PackedVector2Array([pose * Vector2(0,-2),
			pose * Vector2(-3,-15),pose * Vector2(0,-23)]),_ink(PAPER,.44))
	_curve(base,pose * Vector2(.7,-7),pose * Vector2(-1,-13),pose * Vector2(0,-21),INK,1.12)
	for sign_x in [-1.,1.]:
		_line(pose * Vector2(0,-3),pose * Vector2(sign_x*11,-10),INK,1.08)
