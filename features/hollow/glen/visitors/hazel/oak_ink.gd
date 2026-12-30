extends RefCounted
## Watercolour study of Hazel's woven keepsake. Draw from Control._draw().
## All artwork is contained in a centred 100-unit square.

const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const DARKS := [Color("b84d3d"),Color("aa691d"),Color("74549c"),
	Color("a77f47"),Color("a44873"),Color("438365")]
const LIGHTS := [Color("f6a484"),Color("f3c66b"),Color("c5a7e0"),
	Color("f6e4bd"),Color("ed9cbf"),Color("a9d2a2")]

static func square(box: Rect2) -> Rect2:
	if not box.position.is_finite() or not box.size.is_finite() or box.size.x<=0.0 or box.size.y<=0.0:
		return Rect2()
	var side := minf(box.size.x,box.size.y)
	return Rect2(box.get_center()-Vector2.ONE*side*0.5,Vector2.ONE*side)

static func valid_code(code: String) -> bool:
	var parts := code.split(":")
	return parts.size()==2 and parts[0]=="hazel" and BOOK.valid(parts[1])

static func draw_keepsake(paper: Control, code: String, box: Rect2) -> void:
	var area := square(box)
	if paper==null or area.size.x<=0.0 or not valid_code(code):
		return
	var line := code.get_slice(":",1)
	var mark := BOOK.gene(line,BOOK.MARKS)
	var painter := Painter.new(paper,area.position,area.size.x/100.0,
		(DARKS[mark] as Color).lerp(Color("694634"),0.12),
		(LIGHTS[mark] as Color).lerp(Color("ffe9af"),0.13))
	painter.draw_study()

class Painter:
	extends RefCounted
	const INK := Color("694634")
	const GOLD := Color("d7a85e")
	const CREAM := Color("f6dca4")
	const OLIVE := Color("656e45")
	const LEAF := Color("829052")
	const LEAF_LIGHT := Color("c3bc76")
	const FUR := Color("a75c35")
	const FUR_LIGHT := Color("e3a15a")
	var page: Control
	var origin: Vector2
	var zoom: float
	var dark: Color
	var light: Color
	# Optional local-space bounds used by the geometry test.
	var tracking := false
	var ink_bounds := Rect2()
	var has_ink := false

	func _init(paper: Control, at: Vector2, scale: float, dye: Color, highlight: Color) -> void:
		page=paper
		origin=at
		zoom=scale
		dark=dye
		light=highlight

	func _at(p: Vector2) -> Vector2:
		return origin+p*zoom

	func _fade(c: Color, alpha: float) -> Color:
		return Color(c.r,c.g,c.b,c.a*alpha)

	func _points(points: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		for p in points:
			out.append(_at(p))
		return out

	func _record(points: PackedVector2Array, padding := 0.0) -> void:
		if not tracking or points.is_empty():
			return
		var bounds := Rect2(points[0],Vector2.ZERO)
		for p in points:
			bounds = bounds.expand(p)
		bounds = bounds.grow(padding)
		ink_bounds = ink_bounds.merge(bounds) if has_ink else bounds
		has_ink = true

	# Cubic runs keep the edges of the wash soft and hand-drawn.
	func _path(points: Array) -> PackedVector2Array:
		var out := PackedVector2Array([points[0]])
		for i in range(1,points.size(),3):
			var a := out[-1]
			var b: Vector2 = points[i]
			var c: Vector2 = points[i+1]
			var d: Vector2 = points[i+2]
			for j in range(1,9):
				out.append(a.bezier_interpolate(b,c,d,float(j)/8.0))
		if out.size()>2 and out[0].is_equal_approx(out[-1]):
			out.resize(out.size()-1)
		return out

	func _stroke(points: PackedVector2Array, c: Color, width: float, alpha := 1.0) -> void:
		if points.size()>1:
			_record(points,width*0.5)
			if page!=null:
				page.draw_polyline(_points(points),_fade(c,alpha),width*zoom,true)

	func _wash(points: PackedVector2Array, lo: Color, hi: Color, alpha := 1.0) -> void:
		if points.size()<3:
			return
		_record(points)
		if page==null:
			return
		var low := Vector2(INF,INF)
		var high := Vector2(-INF,-INF)
		for p in points:
			low=low.min(p)
			high=high.max(p)
		var span := (high-low).max(Vector2.ONE)
		var colors := PackedColorArray()
		for p in points:
			var q := (p-low)/span
			var blend := clampf(0.94-0.51*q.y-0.20*q.x+0.018*sin(p.x*0.73+p.y*0.51),0.0,1.0)
			colors.append(_fade(lo.lerp(hi,blend),alpha))
		page.draw_polygon(_points(points),colors)

	func _paint(points: PackedVector2Array, lo: Color, hi: Color, edge := 1.25, alpha := 1.0) -> void:
		_wash(points,lo,hi,alpha)
		var rim := points.duplicate()
		rim.append(rim[0])
		_stroke(rim,INK,edge,0.70*alpha)

	func _oval(at: Vector2, radius: Vector2, turn: float, lo: Color, hi: Color, alpha := 1.0) -> void:
		var points := PackedVector2Array()
		for i in range(20):
			var a := TAU*float(i)/20.0
			points.append(at+(Vector2(cos(a),sin(a))*radius).rotated(turn))
		_wash(points,lo,hi,alpha)

	func _dot(at: Vector2, radius: float, c: Color, alpha := 1.0) -> void:
		_record(PackedVector2Array([at-Vector2.ONE*radius,at+Vector2.ONE*radius]))
		if page!=null:
			page.draw_circle(_at(at),radius*zoom,_fade(c,alpha),true,-1.0,true)

	func _hazel() -> void:
		# A curled plume, a little tufted ear and a warm, watchful eye.
		var tail := _path([Vector2(19,29),Vector2(6,27),Vector2(5,18),Vector2(10,11),
			Vector2(15,4),Vector2(25,7),Vector2(25,14),
			Vector2(25,19),Vector2(20,20),Vector2(18,17),
			Vector2(20,17),Vector2(21,14),Vector2(18,13),
			Vector2(14,12),Vector2(12,18),Vector2(16,22),
			Vector2(18,25),Vector2(23,26),Vector2(25,28),
			Vector2(25,31),Vector2(22,31),Vector2(19,29)])
		_paint(tail,Color("88442b"),FUR_LIGHT,1.3)
		_stroke(_path([Vector2(9,21),Vector2(8,15),Vector2(13,9),Vector2(19,10)]),CREAM,1.1,0.68)
		_oval(Vector2(23,29),Vector2(9,6),-0.17,FUR,FUR_LIGHT)
		_oval(Vector2(25,30),Vector2(5,4),0.0,FUR_LIGHT,CREAM)
		var ear := _path([Vector2(25,22),Vector2(23,19),Vector2(25,16),Vector2(25,13),
			Vector2(29,16),Vector2(29,19),Vector2(28,22),
			Vector2(27,23),Vector2(26,23),Vector2(25,22)])
		_paint(ear,FUR,FUR_LIGHT,1.0)
		_oval(Vector2(31,23),Vector2(7.1,6.5),-0.18,FUR,FUR_LIGHT)
		_oval(Vector2(35.4,25.7),Vector2(4.0,2.9),-0.12,FUR_LIGHT,CREAM)
		_dot(Vector2(32.7,21.8),1.65,Color("493020"))
		_dot(Vector2(32.2,21.2),0.55,Color("fff0c2"))
		_dot(Vector2(38.5,24.5),1.15,Color("78412e"))
		_stroke(_path([Vector2(34,26),Vector2(35,28),Vector2(36,28),Vector2(37,27)]),INK,0.9,0.78)
		_oval(Vector2(29,31),Vector2(3.7,2.3),-0.32,FUR_LIGHT,CREAM)
		_oval(Vector2(18,34),Vector2(4.0,1.7),0.0,FUR,FUR_LIGHT)

	func _cloth(u: float, v: float) -> Vector2:
		var top := Vector2(24,45).lerp(Vector2(78,33),u)
		var bottom := Vector2(35,82).lerp(Vector2(87,70),u)
		return top.lerp(bottom,v)

	func _paw(at: Vector2, turn: float) -> void:
		_oval(at,Vector2(3.8,3.0),turn,dark,light)
		for i in range(4):
			var x := float(i)-1.5
			var off := Vector2(x*2.25,-4.8+absf(x)*0.65)
			_oval(at+off.rotated(turn),Vector2(1.25,1.8),turn,dark,light)
		_stroke(PackedVector2Array([at+Vector2(-2,0.7).rotated(turn),
			at+Vector2(1.3,1.4).rotated(turn)]),CREAM,0.75,0.75)

	func _fabric() -> void:
		var shadow := _path([Vector2(25,48),Vector2(40,40),Vector2(68,33),Vector2(80,36),
			Vector2(84,46),Vector2(88,63),Vector2(89,72),
			Vector2(72,78),Vector2(47,84),Vector2(36,85),
			Vector2(30,76),Vector2(27,60),Vector2(25,48)])
		_wash(shadow,INK,INK,0.15)
		var sheet := _path([Vector2(24,45),Vector2(39,41),Vector2(65,35),Vector2(78,33),
			Vector2(81,43),Vector2(84,57),Vector2(87,70),
			Vector2(71,75),Vector2(48,80),Vector2(35,82),
			Vector2(31,73),Vector2(27,55),Vector2(24,45)])
		_paint(sheet,Color("b58a56"),Color("f0d5a3"),1.45)
		# A few translucent fibres and the hem follow the fabric's slant.
		for i in range(1,7):
			var v := float(i)/8.0
			_stroke(PackedVector2Array([_cloth(0.04,v),_cloth(0.45,v+0.015),_cloth(0.96,v)]),
				Color("a67d50"),0.65,0.37)
		for i in range(12):
			var u := 0.055+float(i)*0.075
			_stroke(PackedVector2Array([_cloth(u,0.93),_cloth(u+0.025,0.93)]),INK,1.15,0.67)
		for side: float in [0.035,0.96]:
			_stroke(PackedVector2Array([_cloth(side,0.14),_cloth(side,0.86)]),Color("a77e4e"),0.9,0.70)
		# Two soft, dyed squirrel tracks and an oak sprig sewn in gold.
		_paw(_cloth(0.28,0.47),-0.24)
		_paw(_cloth(0.54,0.69),0.13)
		var sprig := _cloth(0.75,0.28)
		var stitch := _path([sprig+Vector2(-5,4),sprig+Vector2(-6,1),sprig+Vector2(-3,0),sprig+Vector2(-3,-2),
			sprig+Vector2(-1,-2),sprig+Vector2(-1,-5),sprig+Vector2(1,-4),
			sprig+Vector2(4,-8),sprig+Vector2(7,-7),sprig+Vector2(6,-4),
			sprig+Vector2(8,-2),sprig+Vector2(4,0),sprig+Vector2(3,0),
			sprig+Vector2(3,2),sprig+Vector2(0,2),sprig+Vector2(-1,3),
			sprig+Vector2(-3,3),sprig+Vector2(-4,4),sprig+Vector2(-5,4)])
		_wash(stitch,Color("a4773c"),GOLD,0.98)
		var edge := stitch.duplicate()
		edge.append(edge[0])
		_stroke(edge,INK,0.75,0.74)
		_stroke(_path([sprig+Vector2(-7,6),sprig+Vector2(-3,2),sprig+Vector2(2,-3),sprig+Vector2(5,-5)]),
			CREAM,0.95,0.96)
		# The roll sits over the top edge. Its exposed end shows the spiral.
		var roll := _path([Vector2(20,40),Vector2(31,35),Vector2(62,30),Vector2(74,28),
			Vector2(79,28),Vector2(81,31),Vector2(79,35),
			Vector2(66,39),Vector2(39,44),Vector2(26,49),
			Vector2(21,50),Vector2(18,44),Vector2(20,40)])
		_paint(roll,Color("a97749"),Color("eed09b"),1.4)
		_stroke(_path([Vector2(27,40),Vector2(41,36),Vector2(60,33),Vector2(74,31)]),CREAM,1.3,0.85)
		_oval(Vector2(23,44),Vector2(4.7,5.4),-0.35,Color("9d7249"),Color("e3bd83"))
		_stroke(_path([Vector2(24,48),Vector2(19,45),Vector2(20,40),Vector2(24,41),
			Vector2(27,42),Vector2(26,46),Vector2(23,45)]),INK,1.15,0.83)

	func _pressed_leaf() -> void:
		var base := Vector2(65,89)
		var tip := Vector2(92,56)
		var axis := tip-base
		var side := axis.normalized().orthogonal()
		var lobes := _path([Vector2(0,0),Vector2(0.05,0.22),Vector2(0.10,0.73),Vector2(0.21,0.72),
			Vector2(0.26,0.72),Vector2(0.26,0.35),Vector2(0.32,0.45),
			Vector2(0.35,0.96),Vector2(0.44,1.02),Vector2(0.49,0.74),
			Vector2(0.52,0.55),Vector2(0.54,0.40),Vector2(0.59,0.48),
			Vector2(0.62,0.88),Vector2(0.71,0.83),Vector2(0.75,0.59),
			Vector2(0.80,0.40),Vector2(0.85,0.52),Vector2(0.90,0.33),
			Vector2(0.95,0.19),Vector2(0.97,0.09),Vector2(1,0)])
		var halves: Array[PackedVector2Array] = []
		var spine := PackedVector2Array()
		for sign_value: float in [-1.0,1.0]:
			var edge := PackedVector2Array()
			for p in lobes:
				var t := p.x
				var mid := base+axis*t+side*(1.15*sin(PI*t))
				edge.append(mid+side*(sign_value*8.0*p.y*(0.93 if sign_value<0.0 else 1.0)))
				if sign_value<0.0:
					spine.append(mid)
			halves.append(edge)
		var shadow := PackedVector2Array()
		for p in halves[0]:
			shadow.append(p+Vector2(0.7,1.1))
		for i in range(halves[1].size()-2,0,-1):
			shadow.append(halves[1][i]+Vector2(0.7,1.1))
		_wash(shadow,INK,INK,0.18)
		for half in range(2):
			var poly: PackedVector2Array = halves[half].duplicate()
			for i in range(spine.size()-2,0,-1):
				poly.append(spine[i])
			_wash(poly,OLIVE if half==0 else LEAF,LEAF_LIGHT,0.97)
			_stroke(halves[half],OLIVE,1.15,0.88)
		_stroke(spine,CREAM,1.15,0.89)
		_stroke(PackedVector2Array([base-axis*0.08,base]),OLIVE,1.5,0.88)
		for t: float in [0.20,0.39,0.62,0.79]:
			var mid := base+axis*t
			for sign_value: float in [-1.0,1.0]:
				_stroke(PackedVector2Array([mid-axis*0.04,mid+axis*0.05+side*sign_value*3.8]),
					OLIVE,0.75,0.70)

	func draw_study() -> void:
		_hazel()
		_fabric()
		_pressed_leaf()
