extends Node3D
## The thatch, pollen, open tubes and hazel base ride together. The bank's
## one collider stays in its saved berth until the owner confirms the move.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const ROAD := 5.84
const PAD := Vector3(0,0.038,0.062)
const BRISTLES := 0.239
var tray: MeshInstance3D
var brush: MeshInstance3D
var carrier: Node3D
var basket: MeshInstance3D
var sill: MeshInstance3D
var cord: MeshInstance3D
var line: MeshInstance3D
var loop: MeshInstance3D
var _bank: Node3D
var _riders: Array[Node3D] = []
var _start := Vector3.ZERO
var _end := Vector3.ZERO


func setup() -> void:
	var m := LOOM.new()
	# A shallow dock-leaf saucer. The pollen feet sit at the crest.
	m.oval(PAD+Vector3.DOWN*0.014,Vector3(0.117,0.016,0.127),"50863c","b3d55c",0,0.42,12)
	for s: float in [-1.0,1.0]:
		m.leaf(Vector3(0,0.012,-0.056),Vector3(s*0.074,0.037,0.162),
				Vector3(0.058,0,-s*0.029),Vector3(s*0.035,0.013,0),"87aa52",2)
	m.cord([Vector3(0,0.009,-0.088),Vector3.ZERO,Vector3(0,0.018,0.12)],[0.012,0.009,0.003],"a9bd4d")
	tray = m.piece(self,"ForSixFeet")
	tray.hide()
	# A split stem with the soft end of a milkweed plume.
	m.cord([Vector3.FORWARD*0.046,Vector3.ZERO,Vector3.BACK*0.17],[0.009,0.012,0.008],"a95a32")
	for i in 3:
		m.loop(Vector3.BACK*(0.148+i*0.009),Vector3.RIGHT*0.011,Vector3.UP*0.011,0.004,"edb85d")
	for i in 13:
		var side := Vector3(cos(2.4*i),sin(2.4*i),0)
		var tip := side*0.019 + Vector3.BACK*(BRISTLES-0.005*sin(2.2*i))
		m.cord([Vector3.BACK*0.173+side*0.005,Vector3.BACK*0.205+side*0.016,tip],
				[0.005,0.007,0.002],"fff0bd" if i%2 else "ffce83",5)
	brush = m.piece(self,"ThistleDown")
	brush.hide()
	carrier = Node3D.new()
	add_child(carrier)
	carrier.hide()
	for s: float in [-1.0,1.0]:
		var top := Vector3(0,1.37,0)
		var x := s*0.408
		m.cord([Vector3(0,-0.019,0),Vector3(x,-0.011,0),Vector3(x,0.421,0),
				Vector3(x,0.959,0),top],[0.033,0.032,0.028,0.021,0.021],"70873a",8)
		m.leaf(Vector3(x,0.942,0),Vector3(s*0.604,1.132,0.088),
				Vector3(0.059,-s*0.058,0),Vector3.UP*0.065,"9eb94b",2)
		for h: float in [0.11,0.15]:
			m.loop(Vector3(x,h,0),Vector3.RIGHT*0.033,Vector3.BACK*0.033,0.012,"e4a94b")
	m.loop(Vector3.UP*0.151,Vector3.RIGHT*0.407,Vector3.BACK*0.363,0.027,"809746")
	m.loop(Vector3.UP*1.423,Vector3.RIGHT*0.065,Vector3.UP*0.064,0.019,"a4592e")
	basket = m.piece(carrier,"BasketOfBindweed")
	# A short leaf bridge out past the eaves for the last invitation.
	m.leaf(Vector3(0,0.472,0.221),Vector3(0,0.497,0.707),Vector3.RIGHT*0.125,
			Vector3.UP*0.035,"8ba743",2)
	m.oval(Vector3(0,0.503,0.581),Vector3(0.092,0.021,0.097),"8c572b","f1ce65",0,0.18,11)
	sill = m.piece(carrier,"PollenPorch")
	m.cord([Vector3.ZERO,Vector3.UP],[0.014],"829346",7)
	cord = m.piece(self,"Hoist")
	cord.hide()
	m.cord([Vector3.ZERO,Vector3.UP],[0.009],"cbae56",6)
	loop = m.piece(self,"Pull")
	loop.hide()
	# High clover stalks above Sunrise carry the clothesline.
	for at in [Vector3(32.66,0,-31.7),Vector3(33.5,0,-36.3)]:
		var lip := Vector3(30.58,ROAD,-30.38 if at.x < 33.0 else -38.82)
		m.cord([at+Vector3.UP*9.1,lip+Vector3(0.33,0.21,0),lip],[0.09,0.048,0.032],"627d38")
		m.leaf(lip,lip+Vector3(-0.64,0.29,0.11),Vector3.BACK*0.29,Vector3.UP*0.24,"86a94c")
	m.cord([Vector3(30.58,ROAD,-38.83),Vector3(30.58,ROAD,-30.37)],[0.034],"557337")
	line = m.piece(self,"CanopyLine")
	line.hide()


func take(bank: Node3D, start: Vector3, end: Vector3, occupied: bool) -> void:
	_bank = bank
	_start = start
	_end = end
	carrier.global_transform = bank.global_transform
	for part in bank.get_children():
		if part is Node3D and not (part is CollisionObject3D):
			_riders.append(part)
			part.reparent(carrier,false)
	sill.visible = occupied
	basket.visible = true
	carrier.show()
	line.show()
	travel(0.0,0.0)


func _rope(node: Node3D, bottom: Vector3, top: Vector3, amount: float) -> void:
	node.visible = amount > 0.002
	if not node.visible:
		return
	var delta := top - bottom
	var facing := Basis(Quaternion(Vector3.UP,delta.normalized()))
	node.transform = Transform3D(facing.scaled_local(Vector3(amount,delta.length(),amount)),bottom)


func travel(u: float, power: float) -> void:
	var along := smoothstep(0.14,0.86,u)
	var lift := smoothstep(0.0,0.31,u)*(1.0-smoothstep(0.69,1.0,u))
	var at := _start.lerp(_end,along)
	# Stay above the largest corolla and to the east of the bee's flight.
	at += Vector3(0.51*lift,1.63*lift + sin(PI*along)*0.126,0)
	carrier.position = at
	carrier.rotation.z = 0.047*sin(TAU*along)*lift
	basket.scale.y = maxf(0.001,power)
	basket.visible = power > 0.002
	_rope(cord,carrier.transform*(Vector3.UP*1.48),Vector3(30.58,ROAD,at.z),power)


func pull(from: Vector3, berth: Vector3, amount: float) -> void:
	_rope(loop,from,Vector3(30.58,ROAD,berth.z),amount)


func dock() -> void:
	for part in _riders:
		if is_instance_valid(part) and is_instance_valid(_bank):
			part.reparent(_bank,false)
	_riders.clear()
	_bank = null
	basket.hide()
	loop.hide()
	line.hide()
	cord.hide()


func clear() -> void:
	dock()
	carrier.hide()
	tray.hide()
	brush.hide()
