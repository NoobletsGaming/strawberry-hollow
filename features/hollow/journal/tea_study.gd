extends "res://features/hollow/journal/field_sketch.gd"
## Both satchels stay on their owners. As the tea cools Chibi finds the
## matching stitch. Play once on unfolding and leave the last drawing still.
const SHEET := Vector2(420,212)
const FINISH := 4.55
const THREAD := Color("fff095")
const SOFT := Color("ffd286")
const BLUSH := Color("ee8961")
const STRIPE := Color("7c4330")
var elapsed := 0.0
var _origin := Vector2.ZERO
var _scale := 1.0


func _ready() -> void:
	set_process(false)


func play() -> void:
	elapsed = 0.0
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	var frame := floori(elapsed * 24.0)
	elapsed = minf(FINISH,elapsed + delta)
	if elapsed >= FINISH:
		set_process(false)
	if frame != floori(elapsed * 24.0) or elapsed >= FINISH:
		queue_redraw()


func _at(p := Vector2.ZERO, turn := 0.0, ratio := 1.0) -> void:
	draw_set_transform(_origin + p * _scale, turn, Vector2.ONE * (_scale * ratio))


func _bow(start: float, deep: float, end: float) -> float:
	return smoothstep(start,deep,elapsed) * (1.0 - smoothstep(deep,end,elapsed))


func _garden() -> void:
	_wash([19,139, 23,97,82,64,153,82, 218,104,248,59,326,61,
		388,56,405,115,395,148, 379,196,285,186,233,192,
		174,202,19,208,19,139],Color("d8dfa6"),Color("c5ce8d"),1.4)
	_leaf(Vector2(20,174),Vector2(8,126),8)
	_leaf(Vector2(32,182),Vector2(9,156),6,LEAF)
	_leaf(Vector2(345,180),Vector2(394,145),10)
	_leaf(Vector2(338,177),Vector2(352,145),7,LEAF)
	_leaf(Vector2(355,183),Vector2(407,172),8)
	for p: Vector2 in [Vector2(319,166),Vector2(305,182),Vector2(384,180)]:
		for i in 5:
			var a := TAU*i/5.0
			_dot(p + Vector2(cos(a),sin(a))*5.5,4.8,MILK)
		_dot(p,4.1,OCHRE)
	_ink([47,188, 125,201,144,189,193,188, 254,186,259,199,311,189],Color("889449"),3.2)


func _table() -> void:
	# An empty curled peg and two shelves of the same hazel stump.
	_wash([209,118, 231,124,253,112,259,122, 251,145,246,169,265,182,
		249,190,209,188,191,183, 211,173,218,148,209,118],Color("b66b3f"),BARK,3.2)
	_ink([247,132,241,146,238,160,247,177],PEACH,2.7)
	_ink([228,127,227,141,224,175,217,180],BARK,2.4)
	_ink([243,137,249,102,272,66,244,32, 236,16,219,26,229,37],INK,7.4)
	_ink([242,136,247,101,270,65,242,32, 235,18,220,27,228,36],OCHRE,3.4)
	_dot(Vector2(229,37),4.8,BARK)
	_dot(Vector2(228,36),2.7,PEACH)
	_leaf(Vector2(255,51),Vector2(222,49),5.4)
	_wash([191,119,193,110,265,106,265,118, 267,134,190,135,191,119],PEACH,BARK,3.0)
	_wash([163,168,161,154,225,154,226,166, 232,182,167,185,163,168],PEACH,BARK,3.0)


func _cup(at: Vector2, side: float, phase: float) -> void:
	_at(at)
	_ink([16*side,4,32*side,-5,31*side,16,10*side,13],BARK,5.0)
	_ink([16*side,3,32*side,-6,30*side,15,10*side,12],GOLD,2.1)
	_wash([-21,0,-19,24,18,26,21,0,17,-4,-16,-4,-21,0],OCHRE,INK,2.6)
	_ink([-14,8,-9,13,0,15,7,12],GOLD,2.9)
	_wash([-21,0,-21,-8,21,-8,21,0,21,8,-21,8,-21,0],Color("a45629"),GOLD,3.1)
	_ink([-14,-1,-10,-3,-6,-3,-3,-2],MILK,2.5)
	var drift := 5.0*sin(phase + elapsed*3.6)
	_ink([0,-9,12+drift,-17,-13+drift,-20,1,-30],Color("fffbedc5"),3.2)


func _shell() -> void:
	_wash([34,170, 7,149,11,93,46,76, 79,57,122,81,127,121,
		130,164,84,191,34,170],Color("ce7842"),INK,3.4)
	_ink([37,158, -3,94,77,48,106,101, 135,155,47,171,47,122,
		46,90,89,91,86,115, 84,130,67,127,69,116],BARK,6.3)
	_ink([35,157, -5,93,77,46,104,100, 133,154,46,168,45,120,
		44,88,88,89,84,114, 82,128,67,125,67,115],PEACH,3.3)
	_ink([26,119,24,92,53,74,70,76],GOLD,3.1)
	_wash([21,171,51,181,88,153,97,130, 105,111,152,108,155,129,
		153,166,131,187,96,188, 72,190,25,186,21,171],SOFT,INK,3.1)
	_ink([80,181,118,182,134,163,137,150],OCHRE,3.2)
	_ink([92,158,100,160,109,159,115,156],MILK,2.4)
	_ink([42,84,36,97,43,122,57,137],LEAF,6.1)
	_ink([42,84,36,97,43,122,57,137],MOSS,3.0)


func _postmaster(bow: float) -> void:
	_at(Vector2(135,109)+Vector2(6,7)*bow,0.15*bow)
	_wash([-33,23,-46,-2,-28,-35,-2,-34, 25,-35,44,-24,43,-4,
		44,18,23,29,5,35, -6,38,-29,34,-33,23],SOFT,INK,3.1)
	_ink([-23,29,-17,34,-5,34,1,34],GOLD,4.2)
	# The cap dips, then the feelers catch up.
	_wash([-33,-25,-43,-34,-39,-49,-26,-51, -10,-56,7,-52,10,-37,
		21,-36,23,-30,13,-27, 2,-24,-23,-17,-33,-25],LEAF,INK,2.7)
	_ink([-32,-28,-20,-25,-4,-29,10,-34],GOLD,3.6)
	_dot(Vector2(-15,-40),4.2,OCHRE)
	_ink([-16,-42,-16,-47,-12,-47,-11,-47],MOSS,2.5)
	var tilt := 6.0*_bow(0.29,1.04,1.90)
	for i in 2:
		var x := 9.0 + 19.0*i
		var high := -60.0 + 7.0*i
		_ink([x,-28,x+2,-47,x+12,-47,x+9+tilt,high],INK,5.8)
		_ink([x,-28,x+2,-47,x+12,-47,x+9+tilt,high],GOLD,3.0)
		_dot(Vector2(x+9+tilt,high),7.5,INK)
		_dot(Vector2(x+9+tilt,high),5.6,OCHRE)
		_dot(Vector2(x+7+tilt,high-2),2.1,MILK)
	_ink([0,-8,3,-16,12,-17,15,-10],INK,3.4)
	_ink([30,-12,32,-18,38,-17,40,-11],INK,2.9)
	_dot(Vector2(2,3),6.5,BLUSH)
	_dot(Vector2(27,-4),3.5,BARK)
	_ink([17,3,21,10,29,10,33,3],INK,3.0)


func _bee(bow: float) -> Vector2:
	# Hinge each wing at the shoulder. The feet hang behind the short dip.
	var spot := Vector2(330,91) + Vector2(-6,9)*bow
	var roll := -0.16*bow
	var flutter := sin(elapsed*16.0) * (1.0 - smoothstep(2.4,4.4,elapsed))
	var shoulder := spot + Vector2(14,-23).rotated(roll)
	_at(shoulder,roll+0.081*flutter)
	_wash([0,1,-21,-22,-13,-65,4,-60, 23,-57,18,-25,0,1],
		Color("d1e6e3"),WATER,2.5)
	_ink([1,-5,0,-19,6,-40,2,-52],MILK,2.5)
	_at(shoulder,roll-0.115*flutter)
	_wash([0,2,4,-21,43,-66,57,-45, 71,-23,31,-8,0,2],
		Color("d9c8e5"),Color("8b6285"),2.5)
	_ink([7,-5,20,-17,42,-24,49,-39],MILK,2.3)
	_ink([16,-11,23,-15,28,-20,31,-33],Color("a27c99"),1.6)
	_at(spot,roll)
	for j in 3:
		var x := -18.0 + 25.0*j
		var dy := 46.0 + 5.0*sin(2.2*j)
		var tail := x+7.0*_bow(0.75,1.55,2.49)
		_ink([x,20,x,33,x-6,39,tail,dy],INK,4.0)
		_dot(Vector2(tail,dy),5.2,STRIPE)
	_wash([-21,-24,5,-47,53,-40,65,-12, 85,28,26,49,-16,30,
		-35,23,-43,-6,-21,-24],GOLD,INK,3.2)
	_wash([11,-34,24,-15,25,15,10,36, 18,38,26,37,33,34,
		47,12,41,-19,31,-35, 26,-37,16,-37,11,-34],STRIPE,INK,2.3)
	_ink([49,-25,61,-12,63,1,55,19],STRIPE,9.0)
	_ink([31,-31,44,-22,45,0,43,9],LEAF,5.8)
	_wash([-53,-3,-55,-22,-35,-39,-12,-33, 23,-27,19,18,-5,28,
		-29,39,-51,19,-53,-3],SOFT,INK,3.2)
	for i in 2:
		var u := -36.0 + i*19.0
		var tall := -48.0 - i*6.0
		_ink([u,-29,u-8,-36,u-2,-45,u-13,tall],INK,3.0)
		_dot(Vector2(u-13,tall),5.4,BARK)
		_dot(Vector2(u-14,tall-1),3.6,GOLD)
	_ink([-49,-4,-48,-11,-41,-11,-39,-5],INK,3.3)
	_ink([-27,-8,-24,-16,-14,-14,-11,-8],INK,3.3)
	_dot(Vector2(-11,5),6.7,BLUSH)
	_ink([-37,3,-34,11,-27,12,-23,4],INK,3.0)
	return spot + Vector2(40,23).rotated(roll)


func _bag(at: Vector2, letter: bool, t: float) -> void:
	_at(at,-0.12 if letter else 0.12,1.0 if letter else 0.92)
	if letter:
		_wash([-17,-9,-19,-17,-16,-25,-15,-30, -9,-31,11,-32,18,-29,
			20,-24,18,-14,17,-8],MILK,INK,2.5)
		_ink([-14,-28,-2,-17,2,-15,16,-28],BARK,2.2)
		_dot(Vector2(1,-20),4.4,ROSE)
	else:
		for i in 4:
			_dot(Vector2(-13+i*8,-11-2*(i%2)),5.0,OCHRE)
	_wash([-26,-10,-31,0,-24,19,-11,20, 9,23,25,17,26,4,
		29,-8,25,-12,19,-12, 5,-10,-10,-13,-26,-10],LEAF,INK,3.2)
	_wash([-26,-10,-19,-17,17,-14,25,-11, 23,5,3,11,-12,6,
		-22,3,-24,-4,-26,-10],MOSS,INK,2.6)
	_ink([-19,10,-10,17,3,17,12,14],Color("c7c960"),2.1)
	for i in 2:
		var amount := clampf(2.0*t-i,0.0,1.0)
		if amount <= 0.0:
			continue
		var sign_x := 1.0 if i == 0 else -1.0
		var a := Vector2(-8*sign_x,-6)
		var b := a.lerp(Vector2(8*sign_x,9),amount)
		draw_line(a,b,INK,7.0,true)
		draw_line(a,b,THREAD,4.8,true)
		_dot(b,2.5,THREAD)


func _draw() -> void:
	_scale = minf(size.x/SHEET.x,size.y/SHEET.y)
	if _scale <= 0:
		return
	_origin = (size - SHEET * _scale)*0.5
	_at()
	_garden()
	_table()
	_cup(Vector2(193,149),-1.0,0.55)
	_cup(Vector2(227,101),1.0,2.0)
	_at()
	_shell()
	_postmaster(_bow(0.18,0.84,1.62))
	var pouch := _bee(_bow(0.99,1.61,2.31))
	_bag(Vector2(61,147),true,smoothstep(2.11,3.05,elapsed))
	_bag(pouch,false,smoothstep(3.18,4.24,elapsed))
	draw_set_transform(Vector2.ZERO)
