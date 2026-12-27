extends "res://features/hollow/journal/field_sketch.gd"
## Briar's hazel plan. In this overhead study the cottage is on the left.
## The two pegs are both on that bank, in bridge.anchor(4), anchor(5) order.
const FINISH := 4.60
const SHEET := Vector2(420,144)
var elapsed := 0.0


func _ready() -> void:
	set_process(false)


func play() -> void:
	elapsed = 0.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	var old := floori(elapsed * 20.0)
	elapsed = minf(FINISH,elapsed + delta)
	if elapsed >= FINISH:
		set_process(false)
	if old != floori(elapsed * 20.0) or elapsed >= FINISH:
		queue_redraw()


static func progress(index: int, seconds: float) -> float:
	var start := 0.16 + index * 0.59 if index < 4 else 2.64 + (index - 4) * 0.99
	return smoothstep(start,start + (0.56 if index < 4 else 0.91),seconds)


func _banks() -> void:
	_wash([66,43,117,5,229,24,286,20,379,15,394,66,350,105,
		297,137,131,124,75,113,35,105,35,72,66,43],Color("b4d4c4"),Color("74a59a"),1.4)
	for p: Vector2 in [Vector2(124,32),Vector2(230,34),Vector2(165,121),Vector2(282,115)]:
		_ink([p.x,p.y,p.x+9,p.y-5,p.x+17,p.y+6,p.x+28,p.y],MILK,2.6)
	_wash([8,90,13,49,66,10,83,52,94,76,81,91,84,115,
		66,138,11,123,8,90],Color("c1ce76"),LEAF)
	_wash([342,38,372,22,401,36,412,66,422,97,389,124,346,114,
		332,85,355,70,342,38],Color("c5cb73"),LEAF)
	# A lit window, arched door and the warm curled tip of the thatch.
	_wash([20,56,20,52,52,44,58,57,63,67,60,79,59,86,
		46,92,23,91,19,86,17,71,17,61,20,56],MILK)
	_wash([12,59,22,41,36,29,27,18,49,21,48,44,68,54,
		60,66,50,49,39,54,28,53,25,67,12,59],Color("b45642"))
	_ink([29,39,39,32,43,47,54,49],PEACH,2.2)
	_wash([39,88,35,61,59,59,54,87,51,90,42,90,39,88],BARK)
	_dot(Vector2(28,72),7,BARK)
	_dot(Vector2(28,72),5,GOLD)
	_dot(Vector2(51,78),1.5,GOLD)
	_leaf(Vector2(374,84),Vector2(389,31),11,LEAF)
	_leaf(Vector2(371,88),Vector2(410,62),9)
	_leaf(Vector2(378,88),Vector2(357,51),8)
	for p: Vector2 in [Vector2(27,104),Vector2(55,112),Vector2(367,97),Vector2(392,90)]:
		_dot(p,4.5,MILK)
		_dot(p,2.3,OCHRE)


func _panel(i: int, t: float) -> void:
	var x := 82.0 + i * 65.0
	if t <= 0.0:
		return
	var lift := 21.0*(1.0-t) - 2.8*sin(t*PI)
	var y := 39.0 - lift
	# Four separate sets of slats. The second pass catches the grain.
	draw_rect(Rect2(x+3,44,60,67),Color("57382e38"))
	for j in 4:
		var a := x + j * 15.5
		var b := y + 1.4*sin(i*7+j*4)
		_wash([a,b,a+5,b-3,a+10,b-1,a+14,b,a+17,b+22,a+12,b+45,a+14,b+64,
			a+8,b+67,a+5,b+66,a,b+64,a-1,b+43,a+2,b+20,a,b],
			Color("e7a763") if (i+j)%2 == 0 else Color("f1c58a"),BARK,1.9)
		_ink([a+4,b+14,a+8,b+22,a+1,b+36,a+5,b+51],Color("fff0b3"),2.2)
		if j == i:
			_dot(Vector2(a+9,b+35),2.7,BARK)
			_dot(Vector2(a+8,b+35),1.1,PEACH)
	for h in [y+7,y+57]:
		for k in 2:
			var u := x + k*31.0
			for slope in [-1,1]:
				var a := Vector2(u,h-5*slope)
				var b := Vector2(u+30,h+5*slope)
				draw_line(a,b,BARK,5.0,true)
				draw_line(a,b,GOLD,2.5,true)


func _tie(side: int, t: float) -> void:
	var s := -1.0 if side == 0 else 1.0
	var y := 72 - 31*s
	_dot(Vector2(73,y+3),10,INK)
	_dot(Vector2(73,y),9,BARK)
	_dot(Vector2(72,y-2),6,PEACH)
	_dot(Vector2(72,y-2),3,BARK)
	if t <= 0.0:
		return
	var loop := _path([91,y+5*s,72,y+6*s,57,y+12*s,60,y-3*s,
		62,y-16*s,83,y-15*s,83,y-4*s,84,y+13*s,53,y+3*s,49,y-19*s,
		48,y-32*s,64,y-28*s,69,y-12*s,73,y-3*s,79,y-20*s,87,y-19*s])
	var end := clampi(1+ceili(t*(loop.size()-1)),2,loop.size())
	var line := loop.slice(0,end)
	draw_polyline(line,INK,8.0,true)
	draw_polyline(line,OCHRE,5.7,true)
	draw_polyline(line,GOLD,2.5,true)
	_dot(line[-1],4,ROSE)
	_dot(line[-1]+Vector2(-1,-1),1.7,MILK)


func _draw() -> void:
	var zoom := minf(size.x / SHEET.x,size.y / SHEET.y)
	if zoom <= 0:
		return
	draw_set_transform((size-SHEET*zoom)*0.5,0.0,Vector2.ONE*zoom)
	_banks()
	for y in [46,98]:
		draw_line(Vector2(73,y),Vector2(351,y),BARK,7,true)
		draw_line(Vector2(73,y-1),Vector2(351,y-1),PEACH,2,true)
	for i in 4:
		_panel(i,progress(i,elapsed))
	for side in 2:
		_tie(side,progress(side+4,elapsed))
	draw_set_transform(Vector2.ZERO)
