extends Node3D
## At the glade's origin. All addresses below are physical pockets, never
## root slots. The simulation and the three living FlowerViews stay outside.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const PLOT := preload("res://features/hollow/meadow/sites.gd")
const POCKETS := preload("res://features/hollow/nursery/pockets.gd")
# The wearer looks along +Z. The soft foot hangs 0.17 m below the stem.
const GRIP_L := Vector3(0.170,0.017,-0.052)
const GRIP_R := Vector3(-0.170,0.017,-0.052)

var sling: MeshInstance3D
var cradle: MeshInstance3D
var _grip: MeshInstance3D
var berth: MeshInstance3D
var _scuffs: Array[MeshInstance3D] = []
var _moss: Array[MeshInstance3D] = []
var _cover: Array = []


func setup() -> void:
	reset()
	var m := LOOM.new()
	_wrap(m)
	sling = m.piece(self,"UnderTheRoots")
	sling.hide()
	_nest(m)
	cradle = m.piece(self,"SpareCradle")
	cradle.hide()
	_willow(m)
	_grip = m.piece(cradle,"BoundWillow")
	_grip.position = Vector3(0.314,0.09,0)
	_grip.rotation.z = 1.13
	_rails(m)
	berth = m.piece(self,"ReedRest")
	berth.rotation.y = -0.56
	berth.hide()
	# Two shared surfaces. Only disturbed pockets draw either of these.
	_scuff(m)
	var bare := m.piece(self,"PressedGrass")
	_cushion(m)
	var green := m.piece(self,"NewTips")
	for i in 6:
		var dirt := bare
		var moss := green
		if i > 0:
			dirt = MeshInstance3D.new()
			moss = MeshInstance3D.new()
			dirt.mesh = bare.mesh
			moss.mesh = green.mesh
			add_child(dirt)
			add_child(moss)
		dirt.rotation.y = 2.4*i
		moss.rotation.y = dirt.rotation.y
		_scuffs.append(dirt)
		_moss.append(moss)
		dirt.hide()
		moss.hide()


func _ground(i: int) -> Vector3:
	if i < 4:
		return POCKETS.bed_position(i)
	return PLOT.SHELTER if i == 4 else POCKETS.EAST_REEDS


func sync(view: Dictionary) -> void:
	if not is_instance_valid(cradle):
		return
	if view.is_empty():
		cradle.hide()
		berth.hide()
		_cover = []
		for i in 6:
			_heal(i,1.0)
		return
	cradle.position = _ground(view.spare)
	cradle.show()
	berth.position = _ground(5 - int(view.reed))
	berth.show()
	_cover = view.cover
	for i in 6:
		var foot := _ground(i)
		# Moving into an empty tilled bed swaps that bare mound back here.
		if view.beds.has(i):
			foot.y += PLOT.DIRT * 0.87
		_scuffs[i].position = foot
		_moss[i].position = foot
		_heal(i,1.0 if view.marks[i] < 0 else _cover[i])


func _heal(i: int, cover: float) -> void:
	var bare := _scuffs[i]
	var green := _moss[i]
	bare.visible = cover < 1.0
	green.visible = cover > 0.0 and cover < 1.0
	if cover < 1.0:
		# Moss closes from the rim. The new tips then settle back into
		# the grass. No wall clock or local growth timer to jump on reload.
		var spread := smoothstep(0.0,0.86,cover)
		var rest := 1.0 - smoothstep(0.68,1.0,cover)
		var gap := 1.0 - 0.62*spread
		bare.scale = Vector3(gap,maxf(0.013,(1.0-0.69*spread)*rest),gap)
		green.scale = Vector3(1,0.05 + 0.95*spread*rest,1)


## Optional hand pressure before contact. sync() restores the saved amount.
func tend(mark: int, progress: float) -> void:
	if mark >= 0 and mark < _cover.size():
		_heal(mark,lerpf(_cover[mark],1.0,smoothstep(0.0,1.0,progress)))


## Pose is at the soil line, in glade coordinates. Only the bag turns with
## the hands. Keep the actual bloom's facing, brushed leaves and pigment.
func carry(bloom: Node3D, pose: Transform3D, lift: float) -> void:
	if not is_instance_valid(sling):
		return
	if not is_instance_valid(bloom):
		release()
		return
	bloom.global_position = to_global(pose.origin)
	sling.visible = lift > 0.0
	sling.transform = pose
	# Release the weight into the earth from below. Don't shrink the
	# flower or pull the grips out from under either hand.
	var weight := smoothstep(0.0,1.0,lift)
	sling.scale.y = lerpf(0.24,1.0,weight)
	sling.position += pose.basis.y * (GRIP_L.y * (1.0 - sling.scale.y))


func release() -> void:
	if is_instance_valid(sling):
		sling.hide()


func reset() -> void:
	for part in [sling,cradle,berth] + _scuffs + _moss:
		if is_instance_valid(part):
			part.free()
	sling = null
	cradle = null
	_grip = null
	berth = null
	_scuffs.clear()
	_moss.clear()
	_cover = []


func _wrap(m: LOOM) -> void:
	# A wad of damp earth between two broad dock leaves. A few uncut
	# roots are visible in the open ends of the sling.
	m.oval(Vector3(0,-0.073,0),Vector3(0.147,0.077,0.128),"48291f","95583b",0.0,0.45,19)
	for i in 9:
		var a := 2.4*i
		var p := Vector3(0.086*cos(a),-0.012,0.079*sin(a))
		m.oval(p,Vector3(0.032,0.018,0.023),"693425","bc7650",a,0.83,7)
	for side: float in [-1.0,1.0]:
		m.cord([Vector3(-0.033,-0.023,0.078*side),Vector3(-0.017,-0.047,0.124*side),
				Vector3(0.007,-0.084,0.131*side),Vector3(-0.007,-0.123,0.103*side)],
				[0.007,0.005,0.004,0.001],"e7bf81",5)
		m.leaf(Vector3(-0.154*side,-0.035,-0.044),Vector3(0.154*side,-0.035,0.044),
				Vector3(-side*0.024,0,0.090),Vector3.DOWN*(0.126+side*0.002),"789948" if side > 0 else "94ab53",2)
		# Two bowed rushes under the leaves share the load.
		var bow := []
		for i in 15:
			var a := PI*i/14.0
			bow.append(Vector3(-0.154*cos(a),-0.047-0.112*sin(a),side*0.063))
		m.cord(bow,[0.008],"d28c4b")
		var hand := GRIP_L if side > 0 else GRIP_R
		m.cord([Vector3(0.154*side,-0.047,-0.063),hand+Vector3.FORWARD*0.045,
			hand,hand+Vector3.BACK*0.049,Vector3(0.154*side,-0.047,0.063)],[0.009,0.013,0.014,0.013,0.009],"ae6232")
		for z: float in [-0.036,-0.024,0.024,0.036]:
			m.loop(hand + Vector3.BACK*z,Vector3.RIGHT*0.014,Vector3.UP*0.014,0.003,"ffd587")
		m.cord([hand+Vector3(0,0.013,-0.043),hand+Vector3(0,0.014,0.047)],[0.003],"f2b561",5)


func _nest(m: LOOM) -> void:
	# Two willow hoops with a low, open lip and little ties across them.
	for h: float in [0.022,0.052]:
		var rim := []
		for i in 33:
			var a := TAU*i/32.0
			var p := Vector3(0.33*cos(a),h + 0.043*pow(cos(a),2.0),0.284*sin(a))
			rim.append(p)
			if h < 0.03 and i % 4 == 1:
				var out := Vector3(cos(a),0,sin(a))
				m.cord([p-out*0.04+Vector3.DOWN*0.091,p+out*0.022,p+out*0.02+Vector3.UP*0.034,
					p+Vector3.UP*0.052,p-out*0.02+Vector3.UP*0.032],[0.012],"f7c56c")
		m.cord(rim,[0.018],"946039" if h < 0.03 else "cf8849")
	for side: float in [-1.0,1.0]:
		var lip := Vector3(0.314*side,0.09,0)
		if side < 0.0:
			m.cord([lip + Vector3.FORWARD*0.112,lip + Vector3(0.02,0.049,-0.076),
					lip + Vector3(0,0.054,0.062),lip + Vector3.BACK*0.111],[0.014],"b77544")
		m.leaf(lip+Vector3.DOWN*0.072,Vector3(0.458*side,0.023,0.054),
				Vector3.BACK*0.061,Vector3.UP*0.042,"86a74e",1)


# The right loop turns about its two ends in the rim. Its honey-coloured
# bindings repeat the pairs on the hand grips under the living roots.
func _willow(m: LOOM) -> void:
	m.cord([Vector3(0,0,-0.112),Vector3(0,0.047,-0.100),Vector3(0,0.086,-0.078),
			Vector3(0,0.107,-0.049),Vector3(0,0.109,0.046),Vector3(0,0.089,0.075),
			Vector3(0,0.046,0.103),Vector3(0,0,0.111)],
			[0.012,0.012,0.013,0.015,0.015,0.013,0.012,0.012],"ae6232",7)
	for z: float in [-0.036,-0.024,0.024,0.036]:
		m.loop(Vector3(0,0.108+0.021*z,z),Vector3.RIGHT*0.015,Vector3.UP*0.015,0.005,"ffd587")
	m.cord([Vector3(0,0.122,-0.043),Vector3(0,0.124,0.044)],[0.004],"f2b561",5)


func lift_grip(delta: float, amount: float) -> void:
	var to := lerpf(1.13,0.16,amount)
	if not is_equal_approx(_grip.rotation.z,to):
		_grip.rotation.z = lerpf(_grip.rotation.z,to,1.0-exp(-7.5*delta))


func _rails(m: LOOM) -> void:
	# Grass grows up between two hazel rails, ready to take the house.
	for side: float in [-1.0,1.0]:
		var end := Vector3(0.208*side,0.027,0)
		m.cord([end+Vector3.FORWARD*0.299,end,end+Vector3.BACK*0.29],[0.046,0.038,0.045],"854e32",10)
		for z: float in [-0.277,0.27]:
			var at := end + Vector3.BACK*z
			m.oval(at,Vector3(0.048,0.047,0.043),"7e4628","e5ae62",0.0,0.33,8)
			for k in 2:
				m.loop(at - Vector3.BACK*(z*(0.17+0.07*k)),Vector3.RIGHT*0.046,Vector3.UP*0.046,0.006,"f0bb60")
		m.leaf(end + Vector3.DOWN*0.022,end + Vector3(0.128*side,0.047,-0.224),
			Vector3(0.069,0,0.044*side),Vector3.UP*0.064,"8aab4c",1)


func _scuff(m: LOOM) -> void:
	m.oval(Vector3(0,-0.011,0),Vector3(0.259,0.039,0.212),"593920","9b6643",0.0,0.97,17)
	for i in 11:
		var dir := Vector3(cos(2.4*i),0,sin(2.4*i))
		var tip := dir*(0.203 + 0.033*sin(3.0*i))
		m.oval(tip,Vector3(0.04,0.026,0.031),"63412a","c28557",0.13,0.9,7)
		if i % 2 == 0:
			m.cord([tip,tip-dir*0.047+Vector3.UP*0.038,tip+Vector3(0.072,0.028,0.041)],
				[0.009,0.011,0.001],"c5ae55",5)


func _cushion(m: LOOM) -> void:
	for i in 13:
		var a := 2.4*i
		var dir := Vector3(cos(a),0,sin(a))
		var point := dir * (0.148 + 0.063*cos(a*3.0))
		m.oval(point,Vector3(0.104,0.056+0.013*cos(a),0.091),"54712e",PLOT.GRASS[i%4],0.14,0.85,8)
		if i % 3 == 0:
			var tip := point + dir * 0.056 + Vector3.UP * (0.093 + 0.024*sin(a))
			m.cord([point,tip-dir*0.026,tip],[0.007,0.004,0.003],"94ad3c",5)
			m.oval(tip,Vector3(0.012,0.019,0.011),"8b9a2b","f8d669",-0.5,0.0,6)
