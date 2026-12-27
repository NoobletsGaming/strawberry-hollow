extends Node3D
## The garden has geography. The wild pods face the front door, loose
## earth follows the curve of the grass and old reeds lean on the wall.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const GATHER := Vector3(25.04, 2.2, -36.62)
const SHELTER := Vector3(30.22, 2.2, -38.22)
const PLACES := [Vector3(29.46, 2.2, -36.14), Vector3(30.02, 2.2, -33.97),
	Vector3(28.67, 2.2, -32.08)]
const REED := ["b36b37","e1a854","e8b45e","c28640","f4c679"]
const GRASS := ["8fba4d","a4c94c","71a050","78a455"]
const ENTRY := Vector3(0,0.56,0.27)
# Curled leaf in local coordinates of the resident's reed mouth.
const SILL_HEEL := Vector3(-0.013,-0.070,-0.002)
const SILL_TIP := Vector3(0.057,-0.238,0.103)
const SILL_CURL := Vector3(0,0.055,0.088)
const DIRT := 0.043
var tufts: Node3D
var field: Node3D
var reed_bank: Node3D
var bundles: Node3D
var roof: Node3D
var flour: Node3D
var _footprints: MeshInstance3D
var pots: Array[Node3D] = []
var dark: Array[Node3D] = []
var stump: StaticBody3D
var _heartwood: CollisionShape3D
var _rest: MeshInstance3D
var _post := CylinderShape3D.new()
var _t := 0.0
var _last_measure := -1.0
var _first := true

func _item(label: String, where: Vector3, under: Node3D = null) -> Node3D:
	var node := Node3D.new()
	node.name = label
	(under if under else self).add_child(node)
	node.position = where
	return node

func setup() -> void:
	var fibres := LOOM.new()
	_pods(fibres)
	_reeds(fibres)
	for i in PLACES.size():
		_soil(fibres, i)

func _soil(m: LOOM, i: int) -> void:
	var origin := _item("Hollow%d" % (i+1), PLACES[i])
	pots.append(origin)
	var spin := 0.91 * i
	m.oval(Vector3(0,-0.018,0),Vector3(0.45,0.062,0.40),"513527","aa6544",0.0,0.78,19)
	for j in 19:
		# Break up the ring where Chibi has brushed the leaf litter aside.
		var a := float(j) * 2.4 + spin
		var radial := Vector3(cos(a),0,sin(a))
		var crumb := radial * (0.298 + 0.042 * sin(a * 3.0))
		crumb.y = 0.022
		var light := "d79458" if j % 3 else "a37357"
		m.oval(crumb,Vector3(0.063,0.028,0.038) * (0.84 + 0.24 * cos(a)),
			"553023",light,0.1 * sin(a),0.95,7)
		if j % 5 == 0:
			var root := radial * 0.38
			m.leaf(root,root + radial * 0.17 + Vector3.UP * 0.043,radial.cross(Vector3.UP) * 0.057,
				Vector3.UP * 0.044,GRASS[j % GRASS.size()],1)
	# Ground the stem in a crumb of darker soil. Keep the grit in the existing
	# surface, below the raised edge and visible through the wet patch.
	m.oval(Vector3(0,0.040,0),Vector3(0.030,0.008,0.022),"442620","603829",0.0,0.48,10)
	for j in 21:
		var a := spin + 2.40 * j
		var radius := 0.022 + 0.008 * j
		var point := Vector3(cos(a)*radius,0.043 - 0.14*radius*radius,sin(a)*radius)
		var r := 0.008 + 0.004 * sin(j*1.72)
		var tint: String = ["8e5034","bd7746","77412c","9d6036"][j%4]
		m.oval(point,Vector3(1.35*r,0.0038+0.23*r,0.83*r),"472822",tint,0.11*sin(a),0.75,7)
	m.piece(origin,"TilledMould")
	m.oval(Vector3(0,0.032,0),Vector3(0.283,0.014,0.26),"643829","704337",0.0,0.59)
	dark.append(m.piece(origin,"AfterRain"))

func _pods(m: LOOM) -> void:
	field = _item("WildGrain",GATHER)
	m.oval(Vector3(0,-0.006,0),Vector3(0.65,0.09,0.54),"64482b","899e42",0.0,0.81,15)
	for j in 17:
		var a := 2.4 * j
		var dir := Vector3(cos(a),0,sin(a))
		var foot := dir * (0.22 + 0.19 * cos(1.8 * a))
		var h := 0.21 + 0.08 * sin(4.0*a)
		m.leaf(foot,foot + dir * 0.32 + Vector3.UP * h,dir.cross(Vector3.UP) * 0.074,
			Vector3.UP * 0.11,GRASS[j % 4],1)
	m.piece(field,"Rhizomes")
	tufts = _item("Sheaf",Vector3.UP * 0.052,field)
	for j in 10:
		var a := 2.4 * j
		var dir := Vector3(cos(a),0,sin(a))
		var foot := dir * (0.136 + 0.11 * cos(a * 3.0))
		var h := 0.618 + 0.16 * cos(2.5 * a)
		var shoulder := foot + dir * 0.058 + Vector3.UP * h * 0.72
		var stem := foot + dir * 0.14 + Vector3.UP * h
		m.cord([foot,shoulder,stem],[0.023,0.018,0.012],"85a34a",6)
		m.leaf(foot.lerp(shoulder,0.31),shoulder + dir * 0.16,dir.cross(Vector3.UP) * 0.048,
			Vector3.UP * 0.068,GRASS[j % 4],1)
		for k in 5:
			var seed := stem + Vector3.UP * k * 0.035 + dir * k * 0.021
			var side := (-1.0 if k%2 else 1.0)
			seed += dir.cross(Vector3.UP) * side * 0.032
			m.oval(seed,Vector3(0.053,0.082,0.051),"be7130",REED[(j+k)%5],
				-0.62*side,0.16,8)
		m.cord([stem,stem + Vector3.UP * 0.152 + dir * 0.09,stem+Vector3.UP*0.18+dir*0.205],
			[0.014,0.010,0.001],"f6d78b",5)
	m.piece(tufts,"HoneySeeds")

func _reeds(m: LOOM) -> void:
	var post := _item("ReedBank",SHELTER)
	reed_bank = post
	# The flowers give way when brushed. The stump is solid even before
	# Chibi puzzles out what it could be used for.
	stump = StaticBody3D.new()
	stump.name = "Stump"
	stump.collision_layer = 1
	post.add_child(stump)
	_heartwood = CollisionShape3D.new()
	_post.radius = 0.36
	_post.height = 0.4
	_heartwood.shape = _post
	_heartwood.position.y = 0.2
	stump.add_child(_heartwood)
	# A split hazel stump and a scallop of shelf fungi make a natural
	# place to tuck the cut stems. Open ends always face out of the shade.
	post.rotation.y = -0.56
	m.cord([Vector3.DOWN * 0.1,Vector3.UP * 0.14, Vector3.UP * 0.36],
		[0.382,0.334,0.293],"79432a",14)
	m.oval(Vector3.UP * 0.36,Vector3(0.299,0.039,0.297),"885030","e7b579",0,0.52,17)
	for r: float in [0.14,0.19,0.24]:
		m.loop(Vector3.UP * (0.407-r*0.08),Vector3.RIGHT*r,Vector3.BACK*r,0.009,"b67c49")
	for j in 6:
		var a := 2.4 * j
		var dir := Vector3(cos(a),0,sin(a))
		m.oval(dir * 0.313 + Vector3.UP * (0.082+j*0.039),Vector3(0.148,0.045,0.12),
			"ffe7b3","ba582d",0.073,0.32,9)
	m.piece(post, "CutHazel")
	_reed_rest(m,post)
	bundles = _item("OpenReeds",Vector3.UP * 0.393,post)
	var mouth := Vector3.ZERO
	for j in 10:
		var radius := 0.061 if j < 7 else 0.053
		var ring := Vector2.from_angle(float(j-1)*PI/3.0)
		var p := Vector3(0,0.18,0)
		if j in [1,2,3,4,5,6]:
			p += Vector3(ring.x,ring.y,0) * 0.126
		elif j > 6:
			p += Vector3(0.128*(j-8),0.217,0)
		p.z += (0.025 * cos(2.66 * j))
		if j == 0:
			mouth = p + Vector3.BACK * 0.26
		m.cord([p + Vector3.FORWARD * 0.30, p + Vector3.BACK * 0.26],[radius],REED[j%5],10)
		m.loop(p + Vector3.BACK*0.26,Vector3.RIGHT*radius,Vector3.UP*radius,0.009,"ffe091")
		m.oval(p + Vector3.BACK * 0.239,Vector3(radius, radius,0.01),"442518","281b18",0,0.0,9)
	for z: float in [-0.138,0.157]:
		m.loop(Vector3(0,0.226,z),Vector3.RIGHT*0.206,Vector3.UP*0.246,0.02,"8b4334")
	m.leaf(mouth+SILL_HEEL,mouth+SILL_TIP,Vector3.RIGHT*0.13,SILL_CURL,"758d39",2)
	m.piece(bundles,"HollowStems")
	roof = _item("Weathertight",Vector3(0,0.895,0),post)
	for sign_x: float in [-1.0,1.0]:
		var root := Vector3.UP * 0.12
		var edge := Vector3(0.369*sign_x,-0.29,0)
		m.leaf(root+Vector3.BACK*0.075,edge + Vector3.BACK*0.10,
			Vector3.BACK * 0.61,Vector3(0.09*sign_x,0.15,0),"89ac45")
		for z in 13:
			var delta := Vector3.BACK*(0.063*z-0.352)
			m.cord([root+delta,root.lerp(edge,0.55)+delta+Vector3.UP*0.039,
				edge+delta+Vector3.DOWN*0.043*sin(2.4*z)],[0.041,0.037,0.028],REED[(z+1)%5],6)
	m.cord([Vector3(0,0.11,-0.43),Vector3(0,0.133,0),Vector3(0,0.117,0.43)],[0.053],"86422b")
	for z: float in [0.313,0.361]:
		m.loop(Vector3(0,0.128,z),Vector3.RIGHT*0.056,Vector3.UP*0.056,0.012,"d25c47")
	m.piece(roof,"DryThatch")
	flour = _item("Pollen",Vector3.ZERO,post)
	flour.hide()
	_pollen(m,bundles.position + mouth)

# Two shallow willow rests at the two tying stations. Keep both ends
# inside the press targets at x = ±0.196. Half the bed stays open.
# The last ear on the cut reed matches the stems Chibi can gather.
func _reed_rest(m: LOOM, post: Node3D) -> void:
	for z: float in [-0.138,0.157]:
		var bow: Array[Vector3] = []
		for i in 13:
			var a := PI * i / 12.0
			bow.append(Vector3(0.140*cos(a),0.132-0.138*sin(a),z))
		m.cord(bow,[0.018],"a45830",7)
		for end: float in [-1.0,1.0]:
			var lip := Vector3(0.140*end,0.132,z)
			m.cord([lip+Vector3(-0.014*end,-0.056,0),lip+Vector3.DOWN*0.015,lip],
				[0.019,0.021,0.016],"f6c678",7)
			m.cord([lip+Vector3.DOWN*0.040,lip+Vector3.DOWN*0.026],[0.022],"923b2f",7)
			m.oval(lip,Vector3(0.018,0.009,0.018),"995331","fff1bd",0,0.15,6)
	var sample := Vector3(-0.051,0.068,0.01)
	m.cord([sample+Vector3.FORWARD*0.239,sample+Vector3.BACK*0.247],[0.058],REED[1],10)
	for end: float in [-1.0,1.0]:
		var cut := sample + Vector3.BACK*(0.247 if end > 0.0 else -0.239)
		m.loop(cut,Vector3.RIGHT*0.057,Vector3.UP*0.057,0.010,"ffeb9a")
		m.oval(cut-Vector3.BACK*0.018*end,Vector3(0.057,0.057,0.009),"573120","311e18",0,0,9)
	var knot := sample+Vector3(0,0.047,-0.148)
	m.loop(sample+Vector3.FORWARD*0.148,Vector3.RIGHT*0.059,Vector3.UP*0.059,0.010,"923b2f")
	var head := knot + Vector3(-0.013,0.115,-0.018)
	m.cord([knot,head,head+Vector3(-0.022,0.086,-0.024),head+Vector3(-0.064,0.130,-0.052)],
		[0.013,0.010,0.006,0.001],"e5ba5c",5)
	m.leaf(knot,knot+Vector3(0.101,0.100,0.015),Vector3(0.029,-0.026,0),Vector3.UP*0.026,GRASS[1],1)
	for i in 4:
		var side := -1.0 if i%2 else 1.0
		var grain := head + Vector3(0.024*side-i*0.007,i*0.024,-i*0.008)
		m.oval(grain,Vector3(0.033,0.052,0.029),"be7130",REED[i+1],-0.62*side,0.16,7)
	_rest = m.piece(post,"ReedRest")
	_rest.position.y = 0.393
	_rest.hide()

func _pollen(m: LOOM, mouth: Vector3) -> void:
	# A broken line from the grass, a few grains caught on the cut edge.
	for j in 9:
		var p := Vector3(0.062 - 0.014*j + 0.046*sin(4.1*j),0.016,0.49 + 0.062*j)
		m.oval(p,Vector3(0.017,0.013,0.016),"de8427","fff167",0.3,0.24,6)
	for a: float in [-0.66,-0.38,0.14,0.38]:
		var p := mouth + Vector3(sin(a)*0.060,-cos(a)*0.060,0.006)
		m.oval(p,Vector3(0.010,0.008,0.007),"c26c19","ffe676",a,0.16,6)
	# Follow the actual midrib from the landing onto the curled face.
	var steps: Array[Vector3] = []
	for j in 4:
		var u := 0.095 + 0.102*j
		var p := mouth + SILL_HEEL.lerp(SILL_TIP,u) + SILL_CURL*sin(PI*u)
		p += Vector3(0.014 if j%2 else -0.012,0.005,0.0)
		m.oval(p,Vector3(0.016,0.008,0.013),"dc801c","ffea6a",0.0,0.2,6)
	for j in 5:
		var u := 0.46 + 0.11*j
		var p := mouth + SILL_HEEL.lerp(SILL_TIP,u) + SILL_CURL*sin(PI*u)
		var width := 0.055 - 0.006*float((j-2)*(j-2))
		m.oval(p,Vector3(width,0.022,0.014),"d67b16","ffdf55",0.07*sin(4.0*j),0.37,8)
		if j in [1,2,3]:
			steps.append(p)
			var side := -1.0 if j == 2 else 1.0
			m.oval(p + Vector3(side*(width+0.009),-0.005,-0.005),
				Vector3(0.009,0.008,0.009),"e88c1e","ffeb7b",0.2,0.32,6)
	m.piece(flour,"GoldDust")
	# Six small impressions. Darken the upper edge and catch light on
	# the lower one, as if the feet had pressed through to the leaf.
	for i in steps.size():
		for side: float in [-1.0,1.0]:
			var spread := 0.026 if i == 1 else 0.019
			var mark := steps[i] + Vector3(spread*side,0.004*side,0.012)
			m.oval(mark,Vector3(0.009,0.011,0.0035),"bb6921","55311a",side*0.38,0.12,7)
	_footprints = m.piece(flour,"SixFootfalls")
	_footprints.hide()

func advance(dt: float, state: Dictionary, progress := 1.0) -> void:
	_t += dt
	var fullness: float = state.patch
	if _first:
		_last_measure = fullness
	_first = false
	_last_measure = move_toward(_last_measure,fullness,2.8*dt)
	var k := 0.1 + 0.9 * _last_measure
	tufts.scale = Vector3(0.55+0.45*k, k, 0.55+0.45*k)
	tufts.rotation.z = (0.045*sin(2.4*_t) + 0.028*sin(3.8*_t+0.43))*k
	var height := 1.02 if state.built and progress >= 0.36 else 0.40
	if not is_equal_approx(_post.height,height):
		_post.height = height
		_heartwood.position.y = height * 0.5
	# Keep the sample through the approach, even if a cut or a build
	# fails. Only the committed rising bundle folds it into the wood.
	var tuck := smoothstep(0.0,0.22,progress) if state.built else 0.0
	_rest.visible = tuck < 1.0
	if _rest.visible and not is_equal_approx(_rest.scale.y,1.0-0.94*tuck):
		_rest.scale.y = 1.0-0.94*tuck
		_rest.position.y = 0.393-0.033*tuck
	bundles.visible = state.built and progress > 0.0
	bundles.scale.y = maxf(0.001,smoothstep(0.0,0.41,progress))
	roof.visible = state.built and progress > 0.36
	roof.position.y = 0.895 + 0.33 * (1.0-smoothstep(0.37,0.93,progress))
	roof.rotation.z = 0.12*sin(PI*smoothstep(0.38,1.0,progress))
	flour.visible = state.tracks or state.resident
	_footprints.visible = state.resident
