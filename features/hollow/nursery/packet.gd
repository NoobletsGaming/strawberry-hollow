extends Node3D
## A folded dock leaf lined with three slips of bark. The pressed samples
## and seeds travel with their slips. Local +Z faces the player, +Y is up.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const VEIL := [Color("df4668"), Color("e08719"), Color("8851bc")]
const LIP := [Color("ffbdc7"), Color("ffdb58"), Color("c2a2fa")]
const FLAX := "ffdc91"
const TRAVEL := 0.18
var _wrap: MeshInstance3D
var _slips: Array[MeshInstance3D] = []
var _rise := PackedFloat32Array()
var _first := true


func setup() -> void:
	reset()
	var m := LOOM.new()
	_wallet(m)
	_wrap = m.piece(self, "FoldedDock")
	for i in 3:
		_pocket(m, i)
		_sample(m, i)
		_slips.append(m.piece(self, "SeedFold%d" % i))
		_rise.append(0.0)
		_settle(i, 0.0)


func act(delta: float, choice: int) -> void:
	# The first view already shows the saved pick. Each subsequent lift
	# can reverse midway without replaying a flourish or queuing inputs.
	var step := 1.0 if _first else maxf(0.0, delta) / TRAVEL
	for i in _slips.size():
		var want := 1.0 if choice == i else 0.0
		if _rise[i] != want:
			_rise[i] = move_toward(_rise[i], want, step)
			_settle(i, smoothstep(0.0, 1.0, _rise[i]))
	_first = false


func _settle(i: int, lift: float) -> void:
	var slip := _slips[i]
	slip.rotation.x = -0.70 + 0.070 * lift
	slip.position = Vector3((i - 1) * 0.226, 0.030 + 0.074 * lift, 0.084 + 0.023 * lift)


func reset() -> void:
	if is_instance_valid(_wrap):
		_wrap.free()
	_wrap = null
	for slip in _slips:
		if is_instance_valid(slip):
			slip.free()
	_slips.clear()
	_rise.clear()
	_first = true


# Open strips use the loom's own vertex colour, indexing and normals.
func _seam(m: LOOM, count: int) -> void:
	var first := m.index - count * 2
	for j in count - 1:
		m._stitch(first + j, first + j + 1, count)


func _wallet(m: LOOM) -> void:
	# One continuous blade, folded under at the midrib and rolled up
	# towards us. The little points on either end curl in over the hem.
	var folds := [
		Vector3(0.284, 0.185, -0.128), Vector3(0.320, 0.148, -0.108),
		Vector3(0.378, 0.037, -0.049), Vector3(0.369, 0.002, 0.006),
		Vector3(0.320, 0.002, 0.107), Vector3(0.356, 0.033, 0.149),
		Vector3(0.346, 0.110, 0.159)]
	var hem := []
	for k in folds.size():
		var edge: Vector3 = folds[k]
		for j in 31:
			var s := (j - 15.0) / 15.0
			var ridge := sin(3.0 * PI * s)
			var curl := pow(absf(s), 8.0)
			var p := Vector3(edge.x * s, edge.y + 0.019 * curl, edge.z)
			if k == 0:
				p.y += 0.015 * cos(PI * s) + 0.008 * ridge
			if k == folds.size() - 1:
				p.y += 0.006 * ridge - 0.006 * cos(3.0 * PI * s)
				hem.append(p)
			var tint := Color("385b35").lerp(Color("83a644"), k / 6.0)
			m._point(p, tint.lightened(0.09 * curl + 0.041 * ridge))
		if k:
			_seam(m, 31)
	m.cord(hem, [0.005], "c2cb68")
	for j in range(1, 29, 2):
		var drop := Vector3(0, -0.016, 0.001)
		m.cord([hem[j] + drop, hem[j + 1] + drop], [0.0027], FLAX, 5)
	for side: float in [-1.0, 1.0]:
		m.leaf(Vector3(0.327 * side, 0.018, -0.018), Vector3(0.319 * side, 0.086, 0.142),
			Vector3(0.035, -0.015 * side, 0), Vector3(0.047 * side, 0.060, 0.008),
			"709741", 2)
	# A twist of bast ties the wallet shut when rolled.
	var tie := Vector3(-0.229, 0.069, 0.158)
	for side: float in [-1.0, 1.0]:
		m.loop(tie + Vector3(0.023 * side, 0.005, 0.004),
			Vector3(0.024 * side, 0.007, 0.004), Vector3(0, 0.012, 0.006), 0.0032, FLAX)
		m.cord([tie, tie + Vector3(0.013 * side, -0.017, 0.008),
			tie + Vector3(0.033 * side, -0.020, 0.019)], [0.004, 0.003, 0.001], "e0a252")
	m.oval(tie, Vector3(0.010, 0.009, 0.008), "9d5628", FLAX, 0.0, 0.1, 8)


func _pocket(m: LOOM, kind: int) -> void:
	# Dark leaf lining makes the cut edges of the flowers easy to read.
	# The shallow arch of the bark turns into a deep pouch below them.
	var rim := []
	var mouth := []
	for j in 17:
		var s := (j - 8.0) * 0.125
		var cut := pow(absf(s), 4.0)
		rim.append(Vector3(0.105 * s, 0.265 - 0.040 * cut + 0.003 * sin(7.0 * s + kind), 0))
		mouth.append(Vector3(0.105 * s, 0.053 + 0.026 * s * s, 0.040 - 0.034 * cut))
	for k in 4:
		for j in 17:
			var top: Vector3 = rim[j]
			var p := Vector3(top.x, -0.036, 0.0).lerp(top, k / 3.0)
			var tint := Color("483326").lerp(Color("416749"), k / 3.0)
			m._point(p, tint.lightened(0.074 * absf(j - 8.0) / 8.0))
		if k:
			_seam(m, 17)
	m.cord(rim, [0.004], "bda059", 6)
	for side: int in [0, 16]:
		var edge: Vector3 = rim[side]
		m.cord([Vector3(edge.x, 0, 0), edge], [0.004], "98763e", 6)
	# Tuck each grain into the actual recess behind the lip.
	for j in 3:
		var spin := 0.54 * (1 - j) + 0.09 * sin(2.0 * kind + j)
		var grain := Vector3(0.044 * (j - 1), 0.061 + 0.003 * cos(3.0 * j + kind), 0.019)
		m.oval(grain, Vector3(0.016, 0.025, 0.013), "673722", "efae51", spin, 0.14, 9)
		var axis := Vector3(-sin(spin), cos(spin), 0)
		m.cord([grain - 0.014 * axis + Vector3.BACK * 0.010, grain + Vector3.BACK * 0.013,
			grain + 0.021 * axis + Vector3.BACK * 0.007], [0.001, 0.002, 0.0006], FLAX, 5)
	for k in 4:
		for j in 17:
			var lip: Vector3 = mouth[j]
			var t := k / 3.0
			var p := Vector3(lip.x * 0.87, -0.036, 0.001).lerp(lip, t)
			p.z += 0.012 * sin(PI * t) * (1.0 - absf(j - 8.0) / 8.0)
			m._point(p, Color("744126").lerp(Color("d38b47"), t))
		if k:
			_seam(m, 17)
	m.cord(mouth, [0.0046], "f1bc66", 6)
	for j in range(1, 16, 2):
		var down := Vector3(0, -0.010, 0.002)
		m.cord([mouth[j] + down, mouth[j + 1] + down], [0.002], FLAX, 5)
	# Pulled clear of the hem only on the chosen fold.
	var at := Vector3(0, -0.007, 0.026)
	for side: float in [-1.0, 1.0]:
		m.cord([at + Vector3(0.015 * side, -0.009, -0.006), at,
			at + Vector3(-0.015 * side, 0.011, 0.005)], [0.0036], FLAX, 6)


func _sample(m: LOOM, kind: int) -> void:
	var heart := Vector3(0, 0.176, 0.006)
	for j in 5:
		var angle := TAU * j / 5.0 + 0.08 * (kind - 1) + 0.024 * sin(2.5 * j)
		var reach := Vector3(sin(angle), -cos(angle), 0)
		var side := Vector3(cos(angle), sin(angle), 0)
		_petal(m, kind, heart, reach, side)
	m.oval(heart + Vector3.BACK * 0.005, Vector3(0.023, 0.023, 0.008),
		"a45616", "ffcb3e", 0, 0.11, 12)
	for j in 7:
		var a := TAU * j / 7.0
		m.oval(heart + Vector3(0.015 * cos(a), 0.015 * sin(a), 0.011),
			Vector3(0.0041, 0.0041, 0.0029), "db751b", "fff291", a, 0.0, 6)


func _petal(m: LOOM, kind: int, heart: Vector3, reach: Vector3, side: Vector3) -> void:
	# A notched heart, a slimmer spoon and a pointed blade. Keep the
	# pigment on the surface of each pressed petal, even at an angle.
	for row in 7:
		var t := row / 6.0
		var width := 0.007 + 0.027 * sin(2.40 * t)
		if kind == 1:
			width = 0.006 + 0.021 * sin(2.74 * t)
		elif kind == 2:
			width = 0.004 + 0.028 * sin(3.06 * t)
		for column in 9:
			var s := (column - 4.0) * 0.25
			var lip := 0.009 * s * s
			if kind == 0:
				lip += 0.010 * (1.0 - smoothstep(0.0, 0.48, absf(s)))
			var length := 0.012 + 0.071 * t - lip * pow(t, 4.0)
			var dye: Color = VEIL[kind].lerp(LIP[kind], smoothstep(0.0, 0.85, t))
			var at := heart + reach * length + side * width * s
			at.z += 0.0017 * (s * s + t * t)
			m._point(at, dye.lightened(0.14 * absf(s) + 0.03 * cos(11.0 * s)))
		if row:
			_seam(m, 9)
	var mark := heart + 0.055 * reach + 0.0016 * Vector3.BACK
	if kind == 0:
		m.oval(mark - 0.011 * side, Vector3(0.0063, 0.0063, 0.0015), "761632", "94173f", 0, 0, 9)
		m.oval(mark + 0.003 * side + 0.008 * reach, Vector3(0.0045, 0.0045, 0.0015),
			"761632", "94173f", 0, 0, 8)
	elif kind == 1:
		m.cord([mark - 0.033 * reach, mark - 0.012 * reach, mark + 0.018 * reach],
			[0.003, 0.007, 0.0008], "9c4613", 8)
	else:
		# Five short raised points around a common centre.
		for j in 5:
			var a := TAU * j / 5.0
			var point := reach * cos(a) + side * sin(a)
			m.cord([mark, mark + point * 0.006, mark + point * 0.016],
				[0.0053, 0.0041, 0.0006], "fff8d8", 6)
