extends RefCounted
## Watercolour study of the three silk samples at the workbank.
## Draw from Control._draw(); the paper remains transparent.

const KINDS := ["bilberry","marigold","lilac"]
const PIGMENTS := [Color("485a9e"),Color("cb702f"),Color("ab88c4")]
const LIGHTS := [Color("a9b6e0"),Color("f4b463"),Color("dfbee6")]

## Return a set of earned colours in rack order. An empty list leaves all
## three samples undyed. Unknown names are rejected.
static func mask(code: String) -> int:
	if not code.begins_with("swatch:"):
		return -1
	var list := code.trim_prefix("swatch:")
	if list.is_empty():
		return 0
	var bits := 0
	for word: String in list.split(","):
		var id := word.strip_edges()
		var i := KINDS.find(id)
		if i<0:
			return -1
		bits |= 1<<i
	return bits

static func square(box: Rect2) -> Rect2:
	if not box.position.is_finite() or not box.size.is_finite() or box.size.x<=0.0 or box.size.y<=0.0:
		return Rect2()
	var side := minf(box.size.x,box.size.y)
	return Rect2(box.get_center()-Vector2.ONE*side*0.5,Vector2.ONE*side)

static func draw_keepsake(paper: Control, code: String, box: Rect2) -> void:
	var bits := mask(code)
	var area := square(box)
	if paper==null or bits<0 or area.size.x<=0.0:
		return
	var painter := Painter.new(paper,area.position,area.size.x/100.0,bits)
	painter.draw_study()

class Painter:
	extends RefCounted
	const INK := Color("694634")
	const CREAM := Color("f6dca4")
	const PALE := Color("ffe9af")
	const BARK := Color("895b38")
	const BARK_LIGHT := Color("c79856")
	const LEAF := Color("75834b")
	const LEAF_LIGHT := Color("b2ab64")
	const UNDYED := Color("c9a674")
	const UNDYED_LIGHT := Color("f4dca9")

	var page: Control
	var origin: Vector2
	var zoom: float
	var bits: int
	# Optional local-space measurement for the geometry test.
	var tracking := false
	var bounds := Rect2()
	var has_ink := false

	func _init(paper: Control, at: Vector2, scale: float, earned: int) -> void:
		page=paper
		origin=at
		zoom=scale
		bits=earned

	func _at(p: Vector2) -> Vector2:
		return origin+p*zoom

	func _points(points: PackedVector2Array) -> PackedVector2Array:
		var result := PackedVector2Array()
		for p in points:
			result.append(_at(p))
		return result

	func _record(points: PackedVector2Array, padding := 0.0) -> void:
		if not tracking or points.is_empty():
			return
		var b := Rect2(points[0],Vector2.ZERO)
		for p in points:
			b=b.expand(p)
		b=b.grow(padding)
		bounds=bounds.merge(b) if has_ink else b
		has_ink=true

	func _fade(c: Color, alpha: float) -> Color:
		return Color(c.r,c.g,c.b,c.a*alpha)

	func _stroke(points: PackedVector2Array, c: Color, width: float, alpha := 1.0) -> void:
		if points.size()<2:
			return
		_record(points,width*0.5)
		if page!=null:
			page.draw_polyline(_points(points),_fade(c,alpha),width*zoom,true)

	func _wash(points: PackedVector2Array, low: Color, high: Color, alpha := 1.0) -> void:
		if points.size()<3:
			return
		_record(points)
		if page==null:
			return
		var lo := Vector2(INF,INF)
		var hi := Vector2(-INF,-INF)
		for p in points:
			lo=lo.min(p)
			hi=hi.max(p)
		var span := (hi-lo).max(Vector2.ONE)
		var colors := PackedColorArray()
		for p in points:
			var q := (p-lo)/span
			var v := clampf(0.91-0.52*q.y-0.20*q.x+0.025*sin(p.x*0.7+p.y*0.5),0.0,1.0)
			colors.append(_fade(low.lerp(high,v),alpha))
		page.draw_polygon(_points(points),colors)

	func _paint(points: PackedVector2Array, low: Color, high: Color, width := 1.0) -> void:
		_wash(points,low,high)
		var rim := points.duplicate()
		rim.append(rim[0])
		_stroke(rim,INK,width,0.77)

	func _curve(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in 13:
			points.append(a.bezier_interpolate(b,c,d,float(i)/12.0))
		return points

	func _path(runs: Array) -> PackedVector2Array:
		var points := PackedVector2Array()
		for run in runs:
			var curve := _curve(run[0],run[1],run[2],run[3])
			for i in range(0 if points.is_empty() else 1,curve.size()):
				points.append(curve[i])
		if points.size()>2 and points[0].is_equal_approx(points[-1]):
			points.resize(points.size()-1)
		return points

	func _oval(at: Vector2, radii: Vector2, turn: float, low: Color, high: Color, alpha := 1.0) -> void:
		var points := PackedVector2Array()
		for i in 20:
			var a := TAU*float(i)/20.0
			points.append(at+(Vector2(cos(a),sin(a))*radii).rotated(turn))
		_wash(points,low,high,alpha)

	func _leaf(base: Vector2, tip: Vector2, width: float) -> void:
		var axis := tip-base
		var side := axis.normalized().orthogonal()
		var mid := base.lerp(tip,0.48)
		var left := _curve(base,mid+side*width,tip+side*width*0.3,tip)
		var right := _curve(base,mid-side*width,tip-side*width*0.3,tip)
		var shape := left.duplicate()
		for i in range(right.size()-2,0,-1):
			shape.append(right[i])
		_wash(shape,LEAF,LEAF_LIGHT)
		_stroke(left,LEAF,0.85,0.8)
		_stroke(right,LEAF,0.85,0.8)
		_stroke(_curve(base,mid,mid,tip),CREAM,0.8,0.85)

	func _twig() -> void:
		# A forked, bent rail with a narrow warm edge and two little leaves.
		var rail := _path([
			[Vector2(8,34),Vector2(26,32),Vector2(42,29),Vector2(60,28)],
			[Vector2(60,28),Vector2(76,28),Vector2(84,23),Vector2(93,24)],
			[Vector2(93,24),Vector2(94,25),Vector2(94,27),Vector2(92,28)],
			[Vector2(92,28),Vector2(76,29),Vector2(72,32),Vector2(59,32)],
			[Vector2(59,32),Vector2(40,33),Vector2(25,36),Vector2(9,38)],
			[Vector2(9,38),Vector2(7,38),Vector2(6,35),Vector2(8,34)]])
		var shadow := PackedVector2Array()
		for p in rail:
			shadow.append(p+Vector2(0.5,1.5))
		_wash(shadow,INK,INK,0.18)
		_paint(rail,BARK,BARK_LIGHT,1.05)
		_stroke(_curve(Vector2(12,35),Vector2(36,32),Vector2(64,31),Vector2(87,26)),CREAM,0.82,0.79)
		_stroke(_curve(Vector2(14,35),Vector2(12,29),Vector2(10,25),Vector2(8,22)),BARK,2.0)
		_stroke(_curve(Vector2(85,27),Vector2(87,23),Vector2(91,20),Vector2(93,18)),BARK,1.7)
		_leaf(Vector2(10,26),Vector2(4,17),3.8)
		_leaf(Vector2(90,21),Vector2(97,14),3.3)

	func _ribbon(x: float, top: float, i: int) -> void:
		var dyed := (bits & (1<<i))!=0
		var low := (PIGMENTS[i] as Color) if dyed else UNDYED
		var high := (LIGHTS[i] as Color) if dyed else UNDYED_LIGHT
		# The curved front hangs over the twig. The dark fold shows below it.
		var fold := _path([
			[Vector2(x-6,top+1),Vector2(x-7,top-6),Vector2(x+5,top-7),Vector2(x+7,top-1)],
			[Vector2(x+7,top-1),Vector2(x+8,top+2),Vector2(x+5,top+7),Vector2(x+2,top+8)],
			[Vector2(x+2,top+8),Vector2(x-1,top+6),Vector2(x-6,top+3),Vector2(x-6,top+1)]])
		_paint(fold,low.darkened(0.18),high,0.85)
		var end := top+43.0+float(i%2)*3.0
		var front := _path([
			[Vector2(x-6,top),Vector2(x-2,top-3),Vector2(x+3,top-3),Vector2(x+7,top)],
			[Vector2(x+7,top),Vector2(x+5,top+14),Vector2(x+10,end-8),Vector2(x+5,end)],
			[Vector2(x+5,end),Vector2(x+0.5,end-1),Vector2(x-3,end+1),Vector2(x-7,end+1)],
			[Vector2(x-7,end+1),Vector2(x-3,end-10),Vector2(x-9,top+15),Vector2(x-6,top)]])
		var shadow := PackedVector2Array()
		for p in front:
			shadow.append(p+Vector2(1.1,1.4))
		_wash(shadow,INK,INK,0.17)
		_paint(front,low,high,1.02)
		_stroke(_curve(Vector2(x-4,top+4),Vector2(x-5,top+18),Vector2(x-2,end-11),Vector2(x-5,end-2)),PALE,0.85,0.74)
		_stroke(_curve(Vector2(x+5,top+4),Vector2(x+3,top+18),Vector2(x+8,end-10),Vector2(x+3,end-2)),low.darkened(0.20),0.72,0.70)
		_stroke(PackedVector2Array([Vector2(x-5,end-2),Vector2(x+3,end-3)]),CREAM,1.1,0.88)
		if dyed:
			_mark(x+0.8,top+24,i)

	func _clip(x: float, top: float) -> void:
		var pin := PackedVector2Array([Vector2(x-2,top-5),Vector2(x+1,top-5.5),
			Vector2(x+2.5,top+5),Vector2(x-0.7,top+6)])
		_paint(pin,Color("a67943"),Color("e6c382"),0.83)
		_stroke(PackedVector2Array([Vector2(x-1,top-2),Vector2(x+1,top-2.4)]),INK,0.80,0.8)

	func _mark(x: float, y: float, i: int) -> void:
		if i==0:
			# Two blueberries and their calyx.
			_leaf(Vector2(x,y-1),Vector2(x+4,y-5),2.1)
			_oval(Vector2(x-2,y),Vector2(3.2,3.4),-0.2,Color("39446f"),Color("8ca5cf"))
			_oval(Vector2(x+2.6,y+2),Vector2(3.1,3.2),0.3,Color("39446f"),Color("9eadd6"))
			_stroke(PackedVector2Array([Vector2(x+1,y+0.5),Vector2(x+2.5,y+1.4),Vector2(x+4,y+0.4)]),CREAM,0.8,0.8)
		elif i==1:
			# A small marigold, with overlapping petals around its centre.
			for j in 8:
				var a := TAU*float(j)/8.0
				var at := Vector2(x,y)+Vector2(cos(a),sin(a))*3.0
				_oval(at,Vector2(2.6,1.55),a,Color("b7652d"),Color("f5b84f"))
			_oval(Vector2(x,y),Vector2.ONE*2.1,0.0,Color("905328"),Color("e4a63c"))
		else:
			# Lilac florets gather in a little tapering cluster.
			for at: Vector2 in [Vector2(x-2,y+2),Vector2(x+2.5,y+1),Vector2(x,y-3)]:
				for j in 4:
					var a := TAU*float(j)/4.0+0.3
					_oval(at+Vector2(cos(a),sin(a))*1.5,Vector2(1.75,1.25),a,
						Color("78569b"),Color("e0bee8"))
				_oval(at,Vector2.ONE*0.8,0.0,CREAM,PALE)

	func draw_study() -> void:
		_twig()
		for i in 3:
			var x := 25.0+25.0*float(i)
			var top := 33.0-3.0*float(i)
			_ribbon(x,top,i)
			_clip(x+2.0,top)
