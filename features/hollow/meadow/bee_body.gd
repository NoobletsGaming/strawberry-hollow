extends Node3D
## The feet are at local zero, face along +Z. The two pairs of wings,
## six legs and both antennae keep their own joints at the body surface.

const LOOM := preload("res://features/hollow/moss/loom.gd")
const FUR := preload("res://features/hollow/meadow/bee_down.gdshader")
const WING := preload("res://features/hollow/meadow/bee_wing.gdshader")
const GLASS := preload("res://features/hollow/moss/mouse/eyes.gdshader")

var _breast: Node3D
var _head: Node3D
var _eyes: Array[Node3D] = []
var _lids: Array[Node3D] = []
var _feelers: Array[Node3D] = []
var _wings: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _iris: ShaderMaterial
var _flap := 0.0
var _clock := 0.0
var _heat := 0.0

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var hinge := Node3D.new()
	parent.add_child(hinge)
	hinge.position = at
	return hinge

func build() -> void:
	var wool := LOOM.new()
	_breast = _pivot(self, Vector3(0,0.079,-0.013))
	_head = _pivot(_breast, Vector3(0,0.019,0.069))
	var stripes := ShaderMaterial.new()
	stripes.shader = FUR
	wool.oval(Vector3.ZERO,Vector3(0.075,0.069,0.101),"68371f","fecd53",0.0,0.035,28)
	wool.piece(_breast,"HoneyAndCocoa").material_override = stripes
	# A dusting on just one shoulder, the way a petal brushes past.
	for j in 13:
		var a := 2.39996*j
		var radius := 0.0075 - 0.00035*j
		var p := Vector3(-0.061 - 0.005*cos(a),0.03 + 0.012*sin(a),0.031 + 0.014*cos(a))
		wool.oval(p, Vector3.ONE*radius, "d97715","ffdb33",0,0.45,7)
	wool.piece(_breast,"CaughtPollen")
	_face(wool)
	_join_wings()
	_join_legs(wool)

func _face(m: LOOM) -> void:
	m.oval(Vector3.ZERO,Vector3(0.061,0.050,0.048),"cf7531","ffe583",0,0,24)
	for s: float in [-1.0,1.0]:
		m.oval(Vector3(0.036*s,-0.011,0.037),Vector3(0.010,0.005,0.004),"db7442","ffb673",0.32*s)
	m.oval(Vector3(0,-0.002,0.048),Vector3(0.0046,0.0033,0.004),"733424","c25a31")
	var smile: Array[Vector3] = []
	for i in 9:
		var t := float(i)/8.0
		smile.append(Vector3(0.027*(t-0.5),-0.005-0.007*sin(t*PI),0.0475))
	m.cord(smile,[0.00164],"512a22",6)
	m.piece(_head,"A little smile")
	_iris = ShaderMaterial.new()
	_iris.shader = GLASS
	for s: float in [-1.0,1.0]:
		var eye := _pivot(_head,Vector3(s*0.024,0.005,0.043))
		eye.rotation.y = s*0.28
		m.oval(Vector3.ZERO,Vector3(0.010,0.011,0.008),"261811","4a2a24",0,0,15)
		m.piece(eye,"Chestnut").material_override = _iris
		_eyes.append(eye)
		var lid: Array[Vector3] = []
		for j in 7:
			var u := j/6.0
			var x := lerpf(0.014,0.034,u)
			lid.append(Vector3(s*x,0.005-0.003*sin(PI*u),0.0485*sqrt(1.0-x*x/0.003721)+0.001))
		m.cord(lid,[0.0008,0.0012,0.0015,0.0017,0.0015,0.0012,0.0008],"442021",5)
		_lids.append(m.piece(_head,"Lid"))
		var hinge := _pivot(_head,Vector3(0.015*s,0.039,0.01))
		var end := Vector3(s*0.017,0.039,0.012)
		m.cord([Vector3.ZERO,Vector3(s*0.001,0.017,0.002),Vector3(s*0.007,0.031,0.006),end],
			[0.0035,0.003,0.0025,0.0025],"482321",7)
		m.oval(end,Vector3.ONE*0.009,"d76e15","ffc64b",0,0,9)
		m.piece(hinge,"Listener")
		_feelers.append(hinge)

func _join_wings() -> void:
	var glass := ShaderMaterial.new()
	glass.shader = WING
	var web := SurfaceTool.new()
	web.begin(Mesh.PRIMITIVE_TRIANGLES)
	web.set_material(glass)
	# Side by side forewing and hindwing share a coupling at the shoulder.
	for part in 2:
		var first := part*17*9
		for row in 17:
			var u := row/16.0
			var arch := maxf(0.0,sin(PI*pow(u,1.27)))
			var width := 0.001 + (0.040 if part == 0 else 0.026)*pow(arch,0.52)
			for j in 9:
				var v := (j - 4.0)*0.25
				var run := u*(0.142 if part == 0 else 0.098)
				var depth := u*(-0.025 if part == 0 else -0.112)
				var rise := 0.013*arch*(1.0-v*v) + 0.014*u*u
				web.set_uv(Vector2(u,v))
				web.add_vertex(Vector3(run,rise,depth+width*v))
			if row:
				for j in 8:
					var k := first + (row-1)*9+j
					for ix: int in [k,k+1,k+9,k+1,k+10,k+9]:
						web.add_index(ix)
	web.generate_normals()
	var pair := web.commit()
	for s: float in [-1.0,1.0]:
		var hinge := _pivot(_breast,Vector3(s*0.024,0.055,-0.004))
		var sail := MeshInstance3D.new()
		sail.mesh = pair
		sail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sail.scale.x = s
		hinge.add_child(sail)
		_wings.append(hinge)

func _join_legs(m: LOOM) -> void:
	for i in 3:
		var reach := (1.0 - i)*0.022
		for s: float in [-1.0,1.0]:
			var hinge := _pivot(self,Vector3(s*0.033,0.040,0.032-i*0.044))
			var end := Vector3(s*(0.021+0.011*sin(i*1.7)),-0.030,reach)
			m.cord([Vector3.ZERO,Vector3(s*0.024,-0.009,reach*0.7),end],
				[0.0061,0.0052,0.0038],"4e2822",7)
			m.oval(end,Vector3(0.011,0.011,0.013),"321719","714636",0,0,8)
			if i == 2:
				m.oval(end*0.59 + Vector3(s*0.012,0,0),Vector3(0.012,0.014,0.011),
					"c67110","ffd847",0,0.19,8)
			m.piece(hinge,"PollenFoot")
			_legs.append(hinge)

func pose(dt: float, flying: float, asleep: float, sip: float, near: float, glance: float) -> void:
	_clock += dt
	_heat = move_toward(_heat,flying,dt*5.9)
	_flap = fposmod(_flap + dt*TAU*(0.47+16.91*_heat),TAU)
	# A visit can override the resting pose for one frame without advancing
	# flight physics or the wing clock a second time.
	var heat := maxf(_heat,flying) if dt == 0.0 else _heat
	var beat := _clock*TAU*17.38 if dt == 0.0 and flying > 0.0 else _flap
	var breath := sin(_clock * lerpf(4.21,2.87,asleep))
	var bob := (1.0 - heat) * (0.0025*breath - 0.004*sip - 0.006*asleep)
	_breast.position.y = 0.079 + bob
	_breast.rotation.x = 0.29*sip + 0.11*asleep
	_head.rotation = Vector3(-0.23 + 1.16*sip + 0.23*asleep - 0.32*near,
		glance,0.12*sin(_clock*1.63)*(1.0-asleep)+0.18*asleep)
	var close := maxf(asleep,1.0-smoothstep(0.023,0.101,absf(fposmod(_clock,3.84)-1.84)))
	_iris.set_shader_parameter(&"sky_light",1.0-smoothstep(0.07,0.47,close))
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var flutter := heat * (0.41 + 0.83*sin(beat))
		var rest := (1.0-heat)*(0.52 + 0.08*breath - 0.51*asleep)
		_wings[i].rotation = Vector3(0.19+0.13*cos(beat)*heat,s*(0.39-0.44*heat+0.27*asleep),s*(flutter+rest))
		_eyes[i].visible = close < 0.62
		_eyes[i].scale.y = maxf(0.19,1.0-1.27*close)
		_lids[i].visible = close >= 0.62
		_feelers[i].rotation = Vector3(0.42*asleep - 0.22*near + 0.08*breath,
			0.0,s*((1.0-asleep)*0.15*sin(_clock*4.41+i)-0.21*asleep))
	for j in 6:
		var s := -1.0 if j%2 == 0 else 1.0
		var fold := heat*(0.67 + 0.061*sin(_clock*8.2+j))
		_legs[j].rotation = Vector3(fold + 0.50*asleep,0.0,-s*0.21*fold)
