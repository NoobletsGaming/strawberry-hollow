extends Control
## One drawn edge of the cottage doorway. The postcard owns visibility.
## Colours and the gather follow the RoseSilk mesh. The two wraps and
## single tucked loop follow the post, repeated in Chibi's field sketch.

const INK := Color("733338")
const HONEY := Color("ffcd64")
const SUN := Color("ffedaa")
const TIE := 0.594


func _ready() -> void:
	resized.connect(queue_redraw)


func _fold(h: float, across: float, t: float) -> Vector2:
	var spread := smoothstep(0.0,0.55,absf(t - TIE))
	var w := 22.0 + 21.0*spread
	var wave := 1.5*sin(TAU*t) + 0.9*sin(4.1*t)
	var edge := 5.0 + 6.5*across + 1.7*cos(3.0*TAU*across)
	return Vector2(across*(w+wave),t*h - edge*smoothstep(0.86,1.0,t))


func _silk(h: float) -> void:
	# A thin wash on the photograph, tucked behind the inner hem.
	var edge := PackedVector2Array()
	for i in 21:
		edge.append(_fold(h,1.0,i/20.0))
	edge[0] = Vector2(edge[0].x,0.6)
	var shade := edge.duplicate()
	for i in range(20,-1,-1):
		shade.append(edge[i]+Vector2(4,0))
	draw_colored_polygon(shade,Color("521f324c"))
	# Three tapering folds, each catching a narrow strip of morning light.
	for strip in 18:
		var points := PackedVector2Array()
		var colours := PackedColorArray()
		for side in 2:
			var u := (strip+side)/18.0
			for i in 21:
				if strip == 0 and side == 0 and i > 0 and i < 20:
					continue
				var t := i/20.0 if side == 0 else 1.0-i/20.0
				var glow := 0.5+0.5*cos(3.0*TAU*u + 0.55*t)
				var rose := Color("983848").lerp(Color("f69d87"),glow)
				var gather := 1.0 - smoothstep(0.0,0.19,absf(t-TIE))
				points.append(_fold(h,u,t))
				colours.append(rose.darkened(0.22*gather).lightened(0.10*t))
		draw_polygon(points,colours)
	draw_polyline(edge,INK,3.6,true)
	draw_polyline(edge,Color("ffc680"),1.8,true)
	var hem := PackedVector2Array()
	for j in 25:
		hem.append(_fold(h,maxf(0.048,j/24.0),1.0))
	draw_polyline(hem,INK,4.1,true)
	draw_polyline(hem,Color("ffc680"),2.0,true)
	for j in 6:
		var u := (j+0.17)/6.0
		draw_line(_fold(h,u,0.966),_fold(h,u+0.086,0.966),Color("ffdf9e"),1.4,true)


func _strand(path: PackedVector2Array, dye: Color) -> void:
	draw_polyline(path,Color("61263387"),8.0,true)
	draw_polyline(path,Color("844120"),6.1,true)
	draw_polyline(path,dye,4.0,true)


func _arc(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in 13:
		line.append(a.bezier_interpolate(b,c,d,i/12.0))
	return line


func _knot() -> void:
	for i in 2:
		var y := 6.4*i - 3.2
		_strand(_arc(Vector2(3.5,y+1),Vector2(7,y+3),Vector2(17,y+2),Vector2(23,y-2)),
			HONEY if i == 0 else Color("e69431"))
		draw_line(Vector2(3,y+1),Vector2(10,y+1.3),SUN,1.35,true)
	var turn := _arc(Vector2(13,2),Vector2(17,-14),Vector2(43,-20),Vector2(43,-8))
	turn.append_array(_arc(Vector2(43,-8),Vector2(43,4),Vector2(22,5),Vector2(15,1)).slice(1))
	_strand(turn,Color("ffdb78"))
	draw_polyline(turn.slice(2,10),SUN,1.6,true)
	var tail := _arc(Vector2(13,-2),Vector2(22,5),Vector2(17,11),Vector2(9,19))
	_strand(tail,HONEY)
	draw_polyline(tail.slice(1,7),SUN,1.65,true)


func _draw() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	# Leave the village bridge and the river in the photograph.
	var unit := 0.74*minf(size.x/236.0,size.y/176.0)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*unit)
	_silk(size.y/unit)
	draw_set_transform(Vector2(0,size.y*TIE),0,Vector2.ONE*unit)
	_knot()
	draw_set_transform(Vector2.ZERO)
