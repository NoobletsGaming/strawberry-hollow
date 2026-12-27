extends Node3D
## A rolled blanket of living moss. The same clump is loosened from its
## roots, carried under strain, untied and patted into a shallow bed.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const STICK := Vector3(6.70, 2.20, -31.82)
const MOSS := Vector3(9.66, 2.20, -33.30)
const BED := Vector3(15.88, 2.20, -32.10)
const PERCH := BED + Vector3(0.70, 0.366, -0.52)
const PILLOW := BED + Vector3(0.0, 0.26, 0.06)
const POSTS := [Vector3(-0.51, 0.47, -0.04), Vector3(0.51, 0.47, -0.04)]
const CROWN := ["95bc45", "bad449", "739b34", "88a43a"]
var bundle: Node3D
var tuft: Node3D
var ropes: Node3D
var stick: Node3D
var shell: Node3D
var branch: Node3D
var cover: Node3D
var ties: Array[Node3D] = []
var blanket: Node3D
var base: Node3D
var _seat: Node3D
var _loom := LOOM.new()
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _unrolled := false

func _group(host: Node3D, title: String, at: Vector3) -> Node3D:
	var group := Node3D.new()
	group.name = title
	group.position = at
	host.add_child(group)
	return group

func setup() -> void:
	_rng.seed = 6784
	_stand()
	_bed()
	_hazel()
	_roll()
	_daylight()
	_obstacles()
	advance(0.0, &"idle", 0, 0, MOSS, false)

func _hazel() -> void:
	# Amber buds and one stubbornly green leaf at the end of the switch.
	var a := Vector3(-0.43, 0.04, -0.11)
	var b := Vector3(-0.05, 0.077, 0.013)
	var c := Vector3(0.14, 0.083, -0.02)
	var d := Vector3(0.40, 0.14, 0.16)
	_loom.cord([a, b, c, d], [0.051, 0.043, 0.034, 0.023], "9c5333", 11)
	_loom.cord([c, Vector3(0.16, 0.11, -0.14), Vector3(0.32, 0.16, -0.28)],
			[0.024, 0.023, 0.014], "b16a38", 8)
	_loom.oval(a, Vector3(0.013, 0.048, 0.046), "df9b53", "fff1bb")
	_loom.leaf(d, d + Vector3(0.16, 0.18, -0.17), Vector3(0.02, 0.067, 0.093),
			Vector3(-0.05, 0.048, -0.02), "99b42c", 3)
	for i in 3:
		var p := Vector3(0.32, 0.16, -0.28) + Vector3(i * 0.029, i * 0.035, 0)
		_loom.oval(p, Vector3(0.039, 0.060, 0.032), "cb6230", "ffdb5f", -0.34)
	for i in 5:
		_loom.loop(a.lerp(b, 0.19 + 0.075 * i), Vector3.DOWN * 0.052, Vector3.BACK * 0.055, 0.0063, "e7af5d")
	stick = _loom.piece(self, "ForkedHazel")
	stick.position = STICK
	_loom.oval(Vector3(0, 0.032, 0), Vector3(0.58, 0.057, 0.45), "375027", "694622")
	for i in 17:
		var u := TAU * i / 17.0
		_loom.oval(Vector3(cos(u) * 0.52, 0.030, sin(u) * 0.43),
			Vector3(0.17, 0.099, 0.11), "304217", CROWN[i % 4], u * 0.23, 0.87)
	base = _loom.piece(self, "RootsLeftToGrow")
	base.position = MOSS

func _roll() -> void:
	bundle = _group(self, "SpringMoss", MOSS)
	for i in 3:
		var spot := Marker3D.new()
		spot.name = ["GripL", "GripR", "Cord"][i]
		spot.position = [Vector3(-0.17, 0.08, 0.16), Vector3(0.17, 0.08, 0.16), Vector3(0.30, 0.48, 0.22)][i]
		bundle.add_child(spot)
	blanket = _group(bundle, "Fleece", Vector3.ZERO)
	_loom.oval(Vector3(0, 0.40, 0), Vector3(0.515, 0.412, 0.382), "38491e", "aec94a", -0.06, 0.82, 24)
	for i in 68:
		var a := i * 2.39996
		var h := float(i) / 68.0 * 1.83 - 0.88
		var r := sqrt(1.0 - h * h)
		var nest := Vector3(cos(a) * 0.475 * r, 0.42 + h * 0.338, sin(a) * 0.34 * r)
		var large := _rng.randf_range(0.77, 1.34)
		_loom.oval(nest, Vector3(0.131, 0.121, 0.115) * large, "384922", CROWN[i % 4], a, 0.94, 9)
		if h > 0.18 and i % 2:
			for j in 3:
				var tip := nest + Vector3(cos(a + j) * 0.103, 0.16 + j * 0.015, sin(a + j) * 0.11)
				_loom.cord([nest, tip], [0.010, 0.005], "9fba3c", 4)
				_loom.oval(tip, Vector3(0.017, 0.038, 0.015), "a5762b", "ffd64d", -0.42, 0.0, 7)
	tuft = _loom.piece(blanket, "SoftAndHeavy")
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var cord := Vector3(side * (0.19 + k * 0.023), 0.43, 0.0)
			_loom.loop(cord, Vector3(0.038 * side, 0.43, 0.005), Vector3(0, 0.0, 0.428),
				0.013, "f5b959" if k else "804326")
	_loom.loop(Vector3(0, 0.41, 0), Vector3(0.585, 0.068, 0), Vector3(0.0, 0.014, 0.432), 0.017, "d89948")
	_loom.loop(Vector3(0.235, 0.53, 0.393), Vector3(0.07, 0.02, 0), Vector3(-0.02, 0.065, 0.03), 0.013, "fcd879")
	ropes = _loom.piece(blanket, "KeepingItTogether")

func _stand() -> void:
	# A bark cup, its saw cut pale enough to pick out a curled tail.
	_loom.cord([Vector3(0, -0.12, 0), Vector3(-0.02, 0.17, 0), Vector3(0, 0.33, 0)],
			[0.397, 0.297, 0.32], "7c4830", 17)
	_loom.oval(Vector3(0, 0.33, 0), Vector3(0.32, 0.037, 0.318), "623420", "dfae61", 0, 0.2, 21)
	for i in 3:
		var r := 0.065 + i * 0.073
		_loom.loop(Vector3(0, 0.367 - i * 0.004, 0), Vector3.RIGHT * r, Vector3.BACK * r * 0.94, 0.005, "ab6c3e")
	for i in 5:
		_loom.oval(Vector3(0.27, i * 0.046, 0.15), Vector3(0.107, 0.03, 0.08), "9c4931", "ffd988")
	_seat = _loom.piece(self, "ReadingStump")
	_seat.position = PERCH - Vector3.UP * 0.366

func _bed() -> void:
	shell = _group(self, "HazelHome", BED)
	_loom.oval(Vector3(0, 0.038, 0), Vector3(0.744, 0.088, 0.60), "3f381f", "725128", 0, 0.5, 22)
	for i in 23:
		var a := TAU * i / 23.0
		var at := Vector3(cos(a)*0.633, 0.084, sin(a)*0.51)
		_loom.oval(at, Vector3(0.175, 0.112 - 0.033 * sin(a), 0.144), "4e442a", "b97d40", -a*0.1, 0.94)
	for i in 2:
		var root: Vector3 = POSTS[i] + Vector3(0, -0.48, -0.21)
		_loom.cord([root, POSTS[i], POSTS[i] + Vector3(0.02,0.055,0)], [0.08, 0.049, 0.01], "965d41")
	# A poppy behind the reading stump, high enough to see over the load.
	var bloom := Vector3(1.18, 1.96, 0.16)
	var crook := Vector3(1.72, 1.23, -0.25)
	_loom.cord([Vector3(1.60, -0.06, -0.32), crook, Vector3(1.57, 1.87, 0.01), bloom],
		[0.034, 0.028, 0.022, 0.017], "729533")
	_loom.leaf(crook, crook + Vector3(0.06, 0.28, -0.38), Vector3(0.08, 0.07, 0.05),
		Vector3(0.0, 0.10, 0.0), "93b540", 2)
	for i in 5:
		var a := TAU * i / 5.0
		var centre := bloom + Vector3(-0.033, 0.166 * cos(a), 0.173 * sin(a))
		_loom.oval(centre, Vector3(0.063, 0.145, 0.155), "b41430", "ff5142", 0.15 * sin(a), 0.3, 10)
	_loom.oval(bloom + Vector3.LEFT * 0.092, Vector3(0.04, 0.106, 0.106), "b35518", "fff08a")
	_loom.piece(shell, "LittleWattle")
	_loom.cord([POSTS[0], Vector3(-0.46,0.74,-0.29), Vector3(-0.24,0.98,-0.38),
		Vector3(0,1.092,-0.4), Vector3(0.27,0.96,-0.39), Vector3(0.46,0.78,-0.23), POSTS[1]],
		[0.052,0.052,0.044,0.046,0.044,0.048,0.05],"ac6236",10)
	for i in 9:
		var s := (i - 4.0) * 0.13
		_loom.leaf(Vector3(s * 0.84, 0.18, -0.47), Vector3(s, 0.94 - s * s, -0.42),
			Vector3(0.142, 0.015, 0), Vector3(0, 0, -0.16), "647f37")
	branch = _loom.piece(shell, "BackAndBeam")
	for i in 7:
		var turn := i * 0.414 - 1.242
		var root := Vector3(0, 1.021 + 0.005*i, -0.404)
		var tip := Vector3(0.738 * sin(turn), 0.762 + 0.086 * cos(2*turn), -0.017 + 0.61*cos(turn))
		var span := Vector3(cos(turn) * 0.26, 0.0, -sin(turn) * 0.28)
		_loom.leaf(root, tip, span, Vector3(0, 0.154, 0.00), ["637b28", "90a03b", "729138"][i%3])
	_loom.cord([Vector3(0,1.05,-0.39),Vector3(-0.11,1.24,-0.30),Vector3(0.019,1.34,-0.33)],
		[0.039,0.032,0.025],"97623e")
	_loom.leaf(Vector3(0.019,1.34,-0.33),Vector3(0.28,1.42,-0.25), Vector3(-0.054,0.094,-0.08),
		Vector3(0,0.053,0), "95bd47", 2)
	cover = _loom.piece(shell, "Weatherproof")
	for i in 2:
		var at: Vector3 = POSTS[i]
		for row in 5:
			_loom.loop(Vector3(0, row * 0.016, 0), Vector3(0.074,0.011,0), Vector3(0,0,0.073),
					0.014,"bd6d27" if row % 2 == 0 else "ffd678")
		_loom.loop(Vector3(0.047,0.04,0.092), Vector3(0.04,0.011,0), Vector3(-0.018,0.048,0.006), 0.009,"ffe68e")
		var tie := _loom.piece(shell, "Knot" + str(i))
		tie.position = at
		ties.append(tie)

func _daylight() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sun := OmniLight3D.new()
	add_child(sun)
	sun.position = BED + Vector3(-0.47, 1.82, 1.29)
	sun.light_color = Color("ffe8b8")
	sun.light_energy = 0.95
	sun.omni_range = 3.08
	sun.light_specular = 0.18

func _obstacles() -> void:
	var body := StaticBody3D.new()
	body.name = "LittleHearth"
	add_child(body)
	_obstacle(body, BED, 0.60, 0.64)
	_obstacle(body, PERCH - Vector3.UP * 0.366, 0.27, 0.44)

func _obstacle(body: StaticBody3D, where: Vector3, radius: float, height: float) -> void:
	var shape := CylinderShape3D.new()
	shape.height = height
	shape.radius = radius
	var object := CollisionShape3D.new()
	object.shape = shape
	object.position = where + Vector3.UP * height * 0.5
	body.add_child(object)

func advance(delta: float, beat: StringName, elapsed: float, seams: int, _feet: Vector3, paid: bool) -> void:
	_clock += delta
	if beat in [&"idle", &"escort", &"twig"]:
		stick.rotation.z = 0.034 * sin(2.3 * _clock)
	elif paid and beat != &"place":
		stick.hide()
	var ready := beat in [&"idle", &"escort", &"twig", &"pluck", &"moss"]
	if ready:
		bundle.position = MOSS
	var hoist := smoothstep(0.0, 0.72, elapsed) if beat in [&"pass", &"lift"] else 0.0 if ready else 1.0
	var down := (smoothstep(0.51, 1.41, elapsed) if beat == &"place" else 1.0) if paid else 0.0
	if beat == &"carry":
		_unrolled = true
	if beat == &"pass" and _unrolled:
		hoist = 1.0
	blanket.scale = Vector3(1.08, 0.70, 1.07).lerp(Vector3.ONE, hoist).lerp(Vector3(1.12,0.309,1.31),down)
	ropes.visible = down < 0.89
	ropes.scale = Vector3.ONE * maxf(0.01, 1.0 - smoothstep(0.41, 0.93, down))
	var lift := 0.0
	if seams > 0:
		lift = 1.0
	elif beat == &"tie":
		lift = smoothstep(0.0, 1.34, elapsed)
	branch.visible = lift > 0.0
	branch.position = Vector3(0,0,-0.04) * (1.0 - lift)
	branch.scale = Vector3(1.0, maxf(0.01, lift), 1.0)
	var unfurl := 1.0 if seams >= 2 else 0.0
	if beat == &"tie" and seams == 1:
		unfurl = smoothstep(0.21, 1.80, elapsed)
	cover.visible = unfurl > 0.0
	cover.scale = Vector3(1,1,maxf(0.01, unfurl))
	cover.position.z = -0.40 * (1.0 - unfurl)
	cover.rotation.x = -0.02 * sin(_clock * 1.12) * unfurl
	for i in 2:
		var loop := 1.0 if seams > i else 0.0
		if seams == i and beat == &"tie":
			loop = smoothstep(1.15, 1.95, elapsed)
		ties[i].visible = loop > 0.001
		ties[i].scale = Vector3.ONE * maxf(0.01, loop)
