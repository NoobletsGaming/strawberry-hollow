extends Node3D
## A split seed in a folded leaf. All motion is visual and controlled by the
## caller. Mount below the rocking hull, not below the waterline frame.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const ART := preload("res://features/hollow/glen/blooms/raft_craft.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const SURFACE := preload("res://features/hollow/glen/blooms/river_seed.gdshader")
const DARK := ["bb443f", "b56a15", "7552a4", "bb8547", "a84472", "388460"]
const LIGHT := ["ffb09c", "ffda76", "d2b1ff", "fff0c7", "f7add1", "b4ebbf"]
const LEAF := Color("718746")
const LEAF_EDGE := Color("a8a658")
const VEIN := Color("c0ad63")
const SHELL := Color("b7833e")
const LINING := Color("946038")
const PAPER := Color("ebcc89")
const PIVOT := Vector3(0.0, 0.020, 0.0)
const OPEN_ANGLE := 1.14

static var _leaf_mesh: ArrayMesh
static var _shells: Dictionary = {}
static var _paper_mesh: ArrayMesh
static var _panel_meshes: Dictionary = {}
static var _stamp_meshes: Dictionary = {}

var _surface: ShaderMaterial
var _halves: Array[MeshInstance3D] = []
var _packet: MeshInstance3D
var _panels: Array[MeshInstance3D] = []
var _stamp_node: MeshInstance3D
var _painted_line := ""
var _built := false
var _line := "0000"
var _unfold := 0.0
var _phase := 0.0

## +Z is the bow. The leaf lies on the cupped hull or the bound forward
## crosspiece. The local Y axis follows the surface of the single leaf.
static func mount(pots: int) -> Transform3D:
	if pots > 1:
		return Transform3D(Basis.IDENTITY, Vector3(-0.42, 0.096, 0.56))
	var t := (0.68 + ART.HALF_LENGTH) / (2.0 * ART.HALF_LENGTH)
	var n: Vector3 = ART._leaf_normal(t, -0.68, false)
	var z := Vector3.BACK.slide(n).normalized()
	var x := n.cross(z).normalized()
	var p: Vector3 = ART._leaf_pos(t, -0.68) + n * 0.004
	return Transform3D(Basis(x, n, z), p)

## Safe to call repeatedly, and after present(). Geometry is shared by all
## ferries. Only the inexpensive material parameters belong to this instance.
func setup() -> void:
	if _built:
		return
	if _leaf_mesh == null:
		_leaf_mesh = _leaf()
	if _paper_mesh == null:
		_paper_mesh = _paper()
	for side: int in [-1, 1]:
		if not _shells.has(side):
			_shells[side] = _shell(side)
	_surface = ShaderMaterial.new()
	_surface.shader = SURFACE
	_mesh(_leaf_mesh, "FoldedLeaf")
	_packet = _mesh(_paper_mesh, "FoldedPacket")
	for side: int in [-1, 1]:
		if not _panel_meshes.has(side):
			_panel_meshes[side] = _panel(side)
		_panels.append(_mesh(_panel_meshes[side], "LetterFoldLeft" if side < 0 else "LetterFoldRight", _packet))
	_stamp_node = _mesh(_stamp(BOOK.gene(_line, BOOK.SHAPE)), "FlowerSeal", _packet)
	for side: int in [-1, 1]:
		var half := _mesh(_shells[side], "SeedShellLeft" if side < 0 else "SeedShellRight")
		_halves.append(half)
	_built = true
	_tint()
	_pose()

func _mesh(geometry: ArrayMesh, part_name: String, parent: Node3D = null) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = geometry
	part.material_override = _surface
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if parent == null:
		add_child(part)
	else:
		parent.add_child(part)
	return part

## The code uses the seed book's shape, opening, scent and marks digits. An
## invalid code uses the warm Dawn cup. Unfold is an absolute, reversible pose.
func present(code: String, unfold: float) -> void:
	_line = code if BOOK.valid(code) else "0000"
	_unfold = clampf(unfold, 0.0, 1.0) if is_finite(unfold) else 0.0
	if _built:
		_tint()
		_pose()

func _tint() -> void:
	if _painted_line == _line:
		return
	_painted_line = _line
	var marks := BOOK.gene(_line, BOOK.MARKS)
	_stamp_node.mesh = _stamp(BOOK.gene(_line, BOOK.SHAPE))
	_surface.set_shader_parameter(&"line_dark", Color(DARK[marks]))
	_surface.set_shader_parameter(&"line_light", Color(LIGHT[marks]))
	_surface.set_shader_parameter(&"line_shape", BOOK.gene(_line, BOOK.SHAPE))
	_surface.set_shader_parameter(&"line_pattern", BOOK.PATTERNS[marks])

static func _angle(side: int, unfold: float, phase: float) -> float:
	# A closed seam stays exact. The small flutter only reaches the open shell.
	var ease := smoothstep(0.0, 1.0, unfold)
	return -float(side) * (OPEN_ANGLE * ease + 0.012 * ease * sin(phase))

func _pose() -> void:
	for i in _halves.size():
		var side := -1 if i == 0 else 1
		_halves[i].transform = Transform3D(Basis(Vector3.BACK, _angle(side, _unfold, _phase)), PIVOT)
	var lift := smoothstep(0.42, 0.92, _unfold)
	var spread := smoothstep(0.53, 0.98, _unfold)
	_packet.transform = Transform3D(Basis.from_euler(Vector3(0.60 * lift, 0.0, -0.20 * lift)),
		Vector3(0, lerpf(0.0145, 0.048, lift), -0.003 * lift))
	for i in _panels.size():
		var side := -1 if i == 0 else 1
		_panels[i].transform = Transform3D(Basis(Vector3.BACK, float(side) * PI * (1.0 - spread)),
			Vector3(float(side) * 0.0135, -0.0010, 0))
	_packet.visible = _unfold > 0.015

## No timers, physics or state changes. Hour changes only the gentle breeze.
func advance(delta: float, hour: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	var day := fposmod(hour, 24.0) if is_finite(hour) else 12.0
	_phase = fposmod(_phase + delta * (1.2 + 0.12 * cos(day * TAU / 24.0)), TAU)
	if _built:
		_pose()

## A real point on the right shell, including its current hinge rotation.
## This is local to the cradle, as are the camera marks in shot().
func grain_point() -> Vector3:
	return PIVOT + Basis(Vector3.BACK, _angle(1, _unfold, _phase)) * _shell_point(1, 0.55, 0.97, false)

func shot() -> Dictionary:
	var lift := smoothstep(0.42, 0.92, _unfold)
	return {"eye": Vector3(0.095, 0.120, 0.155),
		"aim": Vector3(0, lerpf(0.025, 0.041, lift), 0), "fov": 34.0}

## The leaf has a thick, curved margin and a low midrib. Its root extends a
## little beyond the cradle, as if the young leaf was folded back into place.
static func _leaf_point(t: float, u: float, back: bool) -> Vector3:
	var arch := pow(maxf(0.00001, sin(PI * t)), 0.78)
	var x := 0.040 * arch * u + 0.003 * sin(PI * t)
	var y := 0.004 + 0.004 * arch + 0.010 * u * u * arch + 0.006 * pow(t, 8.0)
	if back:
		y -= 0.0016 + 0.0008 * arch
	return Vector3(x, y, lerpf(-0.074, 0.076, t))

static func _leaf_normal(t: float, u: float, back: bool) -> Vector3:
	var dt := _leaf_point(minf(1.0, t + 0.001), u, back) - _leaf_point(maxf(0.0, t - 0.001), u, back)
	var du := _leaf_point(t, minf(1.0, u + 0.001), back) - _leaf_point(t, maxf(-1.0, u - 0.001), back)
	var n := dt.cross(du).normalized()
	return -n if back else n

static func _leaf() -> ArrayMesh:
	var c := C.new()
	const ROWS := 12
	const COLS := 6
	for back: bool in [false, true]:
		var previous := -1
		for i in ROWS + 1:
			var t := float(i) / ROWS
			var row := -1
			for j in COLS + 1:
				var u := float(j) / COLS * 2.0 - 1.0
				var dye := LEAF.lerp(LEAF_EDGE, 0.12 + 0.20 * absf(u) + 0.08 * sin(PI * t))
				if back:
					dye = dye.lerp(Color("536540"), 0.32)
				var id: int = c.point(_leaf_point(t, u, back), _leaf_normal(t, u, back), dye, C.WOOD)
				if j == 0:
					row = id
			if previous >= 0:
				for j in COLS:
					if back:
						c.triangle(previous + j, row + j, previous + j + 1)
						c.triangle(previous + j + 1, row + j, row + j + 1)
					else:
						c.triangle(previous + j, previous + j + 1, row + j)
						c.triangle(previous + j + 1, row + j + 1, row + j)
			previous = row
	for side: float in [-1.0, 1.0]:
		var rim := []
		for i in 13:
			rim.append(_leaf_point(float(i) / 12.0, side, false) - Vector3.UP * 0.0005)
		c.tube(rim, [0.0011], LEAF_EDGE, C.BARK, 5)
		for j in 3:
			var vein := []
			for k in 5:
				var f := float(k) / 4.0
				var t := 0.17 + float(j) * 0.23 + 0.13 * sin(f * PI * 0.5)
				vein.append(_leaf_point(t, side * (0.05 + 0.88 * f), false) + Vector3.UP * 0.0004)
			c.tube(vein, [0.00065], LEAF.lerp(VEIN, 0.64), C.BARK, 4)
	var rib := []
	for i in 15:
		rib.append(_leaf_point(float(i) / 14.0, 0.0, false) + Vector3.UP * 0.0005)
	c.tube(rib, [0.0013], VEIN, C.BARK, 5)
	c.tube([Vector3(-0.005, 0.001, -0.088), Vector3(-0.003, 0.003, -0.081),
		_leaf_point(0.05, 0.0, false)], [0.0017, 0.0016, 0.0012], LEAF_EDGE, C.BARK, 6)
	return c.finish()

## Each shell is a real half of an asymmetric seed. Its lower seam is the
## hinge. Both the outer coat and the soft inner lining have thickness.
static func _shell_point(side: int, t: float, a: float, inner: bool) -> Vector3:
	var profile := pow(maxf(0.0001, sin(PI * t)), 0.72) * (0.84 + 0.22 * t)
	var rx := 0.0175 * profile
	var ry := 0.0125 * profile
	if inner:
		rx *= 0.88
		ry *= 0.86
	var ridge := 1.0 + 0.018 * cos(a * 7.0 + t * 2.0) * sin(PI * t)
	return Vector3(float(side) * rx * cos(a) * ridge,
		0.0125 + ry * sin(a) * ridge, lerpf(-0.026, 0.026, t))

static func _shell_normal(side: int, t: float, a: float, inner: bool) -> Vector3:
	var dt := _shell_point(side, minf(1.0, t + 0.001), a, inner) \
		- _shell_point(side, maxf(0.0, t - 0.001), a, inner)
	var da := _shell_point(side, t, a + 0.001, inner) - _shell_point(side, t, a - 0.001, inner)
	var n := da.cross(dt).normalized() * float(side)
	return -n if inner else n

static func _shell(side: int) -> ArrayMesh:
	var c := C.new()
	const ROWS := 12
	const ARC := 10
	for inner: bool in [false, true]:
		var previous := -1
		for i in ROWS + 1:
			var t := float(i) / ROWS
			var row := -1
			for j in ARC + 1:
				var a := lerpf(-PI * 0.5, PI * 0.5, float(j) / ARC)
				var tint := LINING if inner else SHELL.lerp(Color("d9a95e"), 0.16 + 0.14 * sin(PI * t))
				var id: int = c.point(_shell_point(side, t, a, inner), _shell_normal(side, t, a, inner), tint, C.ENAMEL)
				if j == 0:
					row = id
			if previous >= 0:
				for j in ARC:
					if (side < 0) != inner:
						c.triangle(previous + j, previous + j + 1, row + j)
						c.triangle(previous + j + 1, row + j + 1, row + j)
					else:
						c.triangle(previous + j, row + j, previous + j + 1)
						c.triangle(previous + j + 1, row + j, row + j + 1)
			previous = row
	# Roll the cut edges inward. Narrow tubes cover the two open seams, and
	# transverse faces close the thickness without a dark dotted gap.
	for a: float in [-PI * 0.5, PI * 0.5]:
		var rim := []
		for i in 11:
			var t := float(i) / 10.0
			var outer := _shell_point(side, t, a, false)
			var inside := _shell_point(side, t, a, true)
			rim.append(outer.lerp(inside, 0.30))
			if i > 0:
				var t0 := float(i - 1) / 10.0
				var p := _shell_point(side, t0, a, false)
				var q := _shell_point(side, t0, a, true)
				c.face(p, q, outer, SHELL, C.ENAMEL)
				c.face(q, inside, outer, SHELL, C.ENAMEL)
		c.tube(rim, [0.0007], Color("d2a460"), C.ENAMEL, 4)
	return c.finish()

static func _paper() -> ArrayMesh:
	var c := C.new()
	# Local origin is the letter's centre. It lifts and tilts out of the seed
	# as the two side folds open, leaving its raised flower seal in view.
	c.box(Vector3.ZERO, Vector3(0.027, 0.0020, 0.039), 0.0009, PAPER, C.PAPER)
	var flap := Color("dfbb78")
	c.face(Vector3(-0.012, 0.0011, -0.017), Vector3(0.012, 0.0011, -0.017),
		Vector3(0, 0.0015, -0.012), flap, C.PAPER)
	for side: float in [-1.0, 1.0]:
		c.tube([Vector3(side * 0.012, 0.0013, -0.017), Vector3(side * 0.006, 0.0015, -0.0145),
			Vector3(0, 0.0017, -0.012)], [0.00035, 0.00029, 0.00020], Color("bc9253"), C.PAPER, 5)
	return c.finish()

static func _panel(side: int) -> ArrayMesh:
	var c := C.new()
	c.box(Vector3(float(side) * 0.0067, 0, 0), Vector3(0.0134, 0.0015, 0.037),
		0.0007, Color("e2be7d"), 0.82)
	# Shallow creases are visible only when the little letter opens.
	for z: float in [-0.013, 0.013]:
		c.tube([Vector3(side * 0.001, 0.0009, z), Vector3(side * 0.006, 0.0009, z * 0.92),
			Vector3(side * 0.012, 0.0009, z * 0.81)], [0.00025], Color("c69857"), 0.82, 4)
	return c.finish()

## A shallow, rounded petal embossed on the centre of the paper. All petals
## share the seed-book pigments, while their silhouettes follow the shape gene.
static func _petal(c: C, at: Vector3, angle: float, width: float, length: float) -> void:
	var turn := Basis(Vector3.UP, angle)
	const SIDES := 9
	for row in 4:
		var v := PI * 0.5 * float(row) / 3.0
		var first := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var q := Vector3(cos(a) * maxf(0.001, cos(v)), sin(v), sin(a) * maxf(0.001, cos(v)))
			var taper := 0.88 + 0.12 * q.z
			var p := Vector3(q.x * width * taper, q.y * 0.00085, q.z * length)
			var normal := Vector3(q.x / width, q.y / 0.00085, q.z / length).normalized()
			var id: int = c.point(at + turn * p, turn * normal, Color.WHITE, 0.90)
			if j == 0:
				first = id
		if row > 0:
			c.join(first - SIDES, first, SIDES)

static func _stamp(shape: int) -> ArrayMesh:
	if _stamp_meshes.has(shape):
		return _stamp_meshes[shape]
	var c := C.new()
	var base := Vector3(0, 0.0011, 0.001)
	if shape == 0:
		# Three cupped petals and a wide folded lip.
		for i in 3:
			var s := float(i - 1)
			_petal(c, base + Vector3(s * 0.0055, 0, -0.003), PI + s * 0.31, 0.0029, 0.0058)
		_petal(c, base + Vector3(0, 0, 0.003), PI * 0.5, 0.0028, 0.0076)
	elif shape == 1 or shape == 2:
		# The bell's broad lip and the lantern's long shoulders differ in profile.
		for i in 3:
			var s := float(i - 1)
			_petal(c, base + Vector3(s * 0.0038, 0, -0.0005), -s * 0.18,
				0.0026 if shape == 1 else 0.0023, 0.0064 if shape == 1 else 0.0082)
		if shape == 1:
			_petal(c, base + Vector3(0, 0, 0.0056), PI * 0.5, 0.0018, 0.0081)
	elif shape == 5:
		# Staggered florets rise along a short plume.
		for i in 6:
			var s := -1.0 if i % 2 == 0 else 1.0
			var z := 0.007 - float(i) * 0.0028
			_petal(c, base + Vector3(s * (0.004 - 0.00045 * i), 0, z),
				s * 0.65, 0.0018, 0.0031)
	else:
		var count := 5 if shape == 3 else 9
		for i in count:
			var a := TAU * float(i) / count
			var r := 0.0043
			var dir := Vector3(sin(a), 0, cos(a))
			_petal(c, base + dir * r, a, 0.0028 if shape == 3 else 0.0015,
				0.0044 if shape == 3 else 0.0048)
	# The warm centre is separate from the dyed petals.
	c.oval(base + Vector3.UP * 0.0008, Vector3(0.0020, 0.0009, 0.0020), Color.WHITE, 0.98)
	_stamp_meshes[shape] = c.finish()
	return _stamp_meshes[shape]
