extends RefCounted
## A folded grass blade, three turns of twine and the maker's crossed thread.
## +Z is the flap. Both bags use the same cut, at different scales.
const LOOM := preload("res://features/hollow/moss/loom.gd")


static func _fold(m: LOOM, edge: Array) -> void:
	var crease := []
	for p: Vector3 in edge:
		crease.append(p + Vector3(0,0.006,0.003))
	m.cord(edge,[0.0088],"719236")
	m.cord(crease,[0.0054],"b3be50")


static func bag(parent: Node3D, mail: bool) -> Node3D:
	var item := Node3D.new()
	item.name = "Letters" if mail else "PollenSling"
	parent.add_child(item)
	var m := LOOM.new()
	m.oval(Vector3.ZERO,Vector3(0.088,0.066,0.034),"44601d","aec143",0,0.06,22)
	m.oval(Vector3(0,0.016,0.023),Vector3(0.079,0.045,0.021),"65802a","bbcd54",-0.05,0.06,19)
	m.cord([Vector3(0,0.056,0.029), Vector3(-0.002,0.005,0.045), Vector3(0,-0.028,0.03)],
			[0.0019],"d6d865")
	for side: float in [-1.0,1.0]:
		var tie := Vector3(side * 0.071,0.031,0.012)
		var tip := Vector3(side*0.10,0.11,-0.107) if mail else Vector3(side*0.04,0.081,-0.104)
		_fold(m,[tie, tie + Vector3(side*0.022,0.025,-0.014), tip.lerp(tie,0.39) + Vector3.UP*0.022,tip])
		for j in 3:
			var middle := tie + Vector3(0.004*side,0.004,0) * j
			m.loop(middle,Vector3(0.011,-side*0.006,0),Vector3.BACK*0.012,0.0028,"ffcd6a")
		var a := Vector3(side*0.016,0.004,0.045)
		m.cord([a,Vector3(0,0.017,0.049 + side*0.003),Vector3(-side*0.016,0.031,0.045)],
				[0.0043],"ffda6c")
		m.cord([Vector3(side*0.036,0.012,0.041),Vector3(side*0.044,0.005,0.04),
				Vector3(side*0.056,-0.013,0.033)],[0.003,0.004,0.001],"efd359")
	if not mail:
		for j in 7:
			var grain := Vector3((j-3)*0.014,0.044 + 0.02*sin(j*0.55),0.014)
			m.oval(grain,Vector3.ONE*0.009,"df8a16","ffcb3a",0,0.0,8)
	m.piece(item,"CrossedStitch")
	if mail:
		# The next folded envelope rises behind the flap.
		var letter := MeshInstance3D.new()
		var paper := BoxMesh.new()
		paper.size = Vector3(0.112,0.072,0.006)
		var cream := StandardMaterial3D.new()
		cream.albedo_color = Color("fff0ca")
		paper.material = cream
		letter.mesh = paper
		item.add_child(letter)
		letter.position = Vector3(0,0.064,0.0)
		letter.rotation.z = 0.045
		m.cord([Vector3(-0.055,0.035,0.004),Vector3(0,0.004,0.005),Vector3(0.055,0.035,0.004)],
				[0.0017],"cd954c",5)
		for side: float in [-1.0,1.0]:
			m.oval(Vector3(side*0.004,0.004,0.006),Vector3(0.006,0.01,0.003),"ae2422","f46845",-side*0.57)
		m.piece(letter,"Seal")
	return item


static func tea(parent: Node3D, lips: Array[Vector3]) -> Array[Node3D]:
	# An old hazel offcut with two storeys of bracket fungus. A bent
	# mint stem catches dew over a pair of upturned acorn cups.
	var m := LOOM.new()
	m.cord([Vector3(0.028,-0.02,-0.055),Vector3(0.074,0.2,-0.068),Vector3(0.108,0.264,-0.052)],
			[0.118,0.083,0.094],"81462e",13)
	m.oval(Vector3(0.12,0.244,-0.052),Vector3(0.18,0.041,0.116),"8f4829","e3ad5b",0,0.30,21)
	m.cord([Vector3(0,0,0.071),Vector3(0.004,0.091,0.172),Vector3(-0.01,0.128,0.269)],
			[0.081,0.052,0.035],"8a5635")
	m.cord([Vector3(0.178,0.25,-0.052),Vector3(0.266,0.29,-0.145),
			Vector3(0.385,0.403,-0.164),Vector3(0.416,0.496,-0.124),
			Vector3(0.403,0.542,-0.058),Vector3(0.404,0.542,-0.004)],
			[0.023,0.018,0.014,0.011,0.008,0.006],"966035")
	m.oval(Vector3(0.404,0.547,-0.004),Vector3(0.009,0.013,0.011),"985029","e2a24f")
	for wrap in 3:
		m.loop(Vector3(0.404,0.542,-0.035+0.006*wrap),Vector3.RIGHT*0.010,
				Vector3.UP*0.010,0.003,"edc168")
	m.leaf(Vector3(0.01,0.03,0.12),Vector3(0.172,0.13,0.21),Vector3(0.032,0,-0.05),Vector3.UP*0.074,"80922c")
	m.cord([Vector3(0.08,0.11,0.0),Vector3(0.168,0.234,0.055),Vector3(0.2,0.424,0.084)],
			[0.011,0.007,0.004],"61802f")
	m.leaf(Vector3(0.2,0.424,0.084), lips[1]+Vector3(0.023,0.094,0.01),
			Vector3(0.008,0.0,-0.038),Vector3.UP*0.036,"80a73f",2)
	var liquid: Array[Node3D] = []
	for p in lips:
		m.oval(p - Vector3.UP*0.06, Vector3(0.115,0.026,0.10),"a65d31","f7cd8c",0.0,0.48,16)
		m.cord([p - Vector3.UP*0.039,p - Vector3.UP*0.026,p],
				[0.017,0.038,0.048],"91512b",19)
		m.loop(p, Vector3.RIGHT*0.048,Vector3.BACK*0.048,0.004,"e7ad5a")
		m.loop(p + Vector3(0.044,-0.019,0),Vector3.RIGHT*0.024,Vector3.UP*0.019,0.005,"955229")
	m.piece(parent,"HazelAndMint")
	for p in lips:
		m.oval(Vector3.ZERO,Vector3(0.046,0.004,0.046),"af5314","efa22c",0,0,15)
		m.oval(Vector3(0.012,0.003,0.01),Vector3(0.014,0.0015,0.005),"f8c861","fff9cf")
		var drink := m.piece(parent,"Amber")
		drink.position = p
		liquid.append(drink)
	return liquid
