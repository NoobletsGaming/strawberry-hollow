extends Node3D
## A folding passenger stool lashed to either side of the floating nursery.
## Mount at identity beneath the rocking hull. All marks are in this node's
## local space and +Z in the seat frame points toward the passenger's toes.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const SURFACE := preload("res://features/hollow/glen/blooms/reed_saddle.gdshader")

const WILLOW := 0.08
const WEAVE := 0.27
const CORD := 0.45
const PETAL := 0.62
const LEAF := 0.79
const SEAM := 0.94

const BARK := Color("725437")
const CANE := Color("a4824a")
const SAGE := Color("7d8752")
const PITH := Color("c4a268")
const HONEY := Color("cba55e")
const CORD_DARK := Color("9c743e")
const ROSE := Color("bd6d5d")
const PEACH := Color("e59b7f")
const CREAM := Color("edbe91")
const GREEN := Color("70864b")
const LEAF_LIGHT := Color("a1a65c")

const HINGE := Vector3(0.0, 0.145, 0.0)
# The art is authored around the pan centre. The axle sits 6 cm farther
# outboard so that the folded cushion clears the neighbouring pot.
const AXLE_IN_ART := Vector3(0.0, 0.0, 0.060)
const HIP := Vector3(0.0, 0.162, 0.125)
const HAND := Vector3(0.144, 0.221, 0.161)
# The boot rests on the upslope of the leaf with the toe pointing out.
# The pressure mark lies on one of the sixteen knots of the midrib.
const BOOT := 0.25
const RISE := 0.0089

static var _anchor_mesh: ArrayMesh
static var _pan_mesh: ArrayMesh
static var _foot_mesh: ArrayMesh
static var _material: ShaderMaterial

var _root: Node3D
var _pan: Node3D
var _foot: Node3D
var _side := 1
var _opening := 0.0

static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, steps: int) -> Array:
	var points: Array = []
	for i in steps + 1:
		points.append(a.bezier_interpolate(b, c, d, float(i) / steps))
	return points

## Two strands follow a stable frame around a lashing or rolled edge.
static func _cord(c: C, path: Array, radius: float, turns: float, tint: Color) -> void:
	for strand in 2:
		var winding: Array = []
		var across := Vector3.RIGHT
		for i in path.size():
			var a: Vector3 = path[maxi(0, i - 1)]
			var b: Vector3 = path[mini(path.size() - 1, i + 1)]
			var tangent := (b - a).normalized()
			across = across.slide(tangent).normalized()
			if across.length_squared() < 0.1:
				across = Vector3.BACK.slide(tangent).normalized()
			var normal := tangent.cross(across).normalized()
			var t := float(i) / float(path.size() - 1)
			var angle := TAU * turns * t + PI * float(strand)
			var p: Vector3 = path[i]
			winding.append(p + (across * cos(angle) + normal * sin(angle)) * radius * 0.55)
		c.tube(winding, [radius * 0.48], tint.lerp(CORD_DARK, 0.17 * strand), CORD, 5)

static func _ring(center: Vector3, rx: float, rz: float, steps: int) -> Array:
	var path: Array = []
	for i in steps + 1:
		var a := TAU * float(i) / steps
		path.append(center + Vector3(rx * cos(a), 0, rz * sin(a)))
	return path

static func _anchor() -> ArrayMesh:
	var c := C.new()
	# The low crosspiece catches the leaf edge or the central reed rail.
	var rail := _curve(Vector3(-0.155, 0.052, -0.046), Vector3(-0.05, 0.067, -0.058),
		Vector3(0.05, 0.067, -0.058), Vector3(0.155, 0.052, -0.046), 18)
	c.tube(rail, [0.010], CANE.lerp(BARK, 0.22), WILLOW, 8)
	for sign_value: float in [-1.0, 1.0]:
		var x := sign_value * 0.112
		var brace := _curve(Vector3(x, 0.025, -0.048), Vector3(x, 0.078, -0.036),
			Vector3(x, 0.137, -0.020), Vector3(x, 0.145, 0), 12)
		c.tube(brace, [0.010, 0.009, 0.008, 0.007], CANE, WILLOW, 7)
		c.oval(Vector3(x, 0.028, -0.048), Vector3(0.012, 0.005, 0.018), PITH.lerp(CANE, 0.55), WILLOW)
		var tie: Array = []
		for j in 57:
			var t := float(j) / 56.0
			var a := TAU * 2.2 * t
			tie.append(Vector3(x + 0.015 * cos(a), 0.052 + 0.014 * sin(a), -0.060 + 0.030 * t))
		_cord(c, tie, 0.0035, 7.0, HONEY)
	# A rounded axle and little end-grain pegs carry both moving frames.
	c.tube([Vector3(-0.150, 0.145, 0), Vector3(0.150, 0.145, 0)], [0.012], BARK.lerp(CANE, 0.45), WILLOW, 10)
	for sign_value: float in [-1.0, 1.0]:
		c.oval(Vector3(sign_value * 0.153, 0.145, 0), Vector3(0.010, 0.016, 0.016), PITH, SEAM)
		var wrap: Array = []
		for j in 49:
			var t := float(j) / 48.0
			var a := TAU * 2.0 * t
			wrap.append(Vector3(sign_value * (0.114 + 0.024 * t), 0.145 + 0.014 * cos(a), 0.014 * sin(a)))
		_cord(c, wrap, 0.0032, 6.0, HONEY)
	return c.finish()

## Outer basket surface in the moving pan frame.
static func _basket(t: float, a: float) -> Vector3:
	var r := 0.57 + 0.43 * sin(PI * 0.5 * clampf(t, 0.0, 1.0))
	return Vector3(0.143 * r * cos(a), 0.038 + 0.049 * t + 0.0015 * sin(3.0 * a) * t,
		0.125 + 0.120 * r * sin(a))

static func _pan_art() -> ArrayMesh:
	var c := C.new()
	# The bottom is woven too. Alternating over/under strands are visible from
	# below when the boat tips, and join the rising spokes at the oval edge.
	for direction in 2:
		for row in 9:
			var u := (float(row) - 4.0) / 4.8
			var reach := sqrt(maxf(0.0, 1.0 - u * u))
			var strand: Array = []
			for j in 25:
				var v := lerpf(-reach, reach, float(j) / 24.0)
				var x := 0.081 * (u if direction == 0 else v)
				var z := 0.125 + 0.068 * (v if direction == 0 else u)
				var wave := cos(PI * (v * 4.8 + float(row))) * (1.0 if direction == 0 else -1.0)
				strand.append(Vector3(x, 0.038 + 0.0017 * wave, z))
			c.tube(strand, [0.0027], CANE.lerp(PITH, 0.14 + 0.08 * float(row % 3)), WEAVE, 5)
	_cord(c, _ring(Vector3(0, 0.038, 0.125), 0.081, 0.068, 73), 0.0041, 9.0, CANE)
	for sign_value: float in [-1.0, 1.0]:
		var strut := _curve(Vector3(sign_value * 0.110, 0, 0.060), Vector3(sign_value * 0.105, 0.012, 0.075),
			Vector3(sign_value * 0.093, 0.027, 0.084), Vector3(sign_value * 0.090, 0.041, 0.125), 12)
		c.tube(strut, [0.008], CANE, WILLOW, 8)
	# Split willow rises from the underside of the bowl and crosses the weft.
	for j in 16:
		var a := TAU * float(j) / 16.0
		var spoke: Array = []
		for i in 13:
			var t := float(i) / 12.0
			spoke.append(_basket(t, a) + Vector3(cos(a), 0, sin(a)) * 0.0015 * sin(PI * t))
		c.tube(spoke, [0.0040], CANE.lerp(SAGE, 0.14 + 0.25 * float(j % 3) / 2.0), WEAVE, 6)
	for row in 5:
		var t := 0.12 + 0.172 * row
		var weft: Array = []
		for j in 65:
			var a := TAU * float(j) / 64.0
			var p := _basket(t, a)
			p += Vector3(cos(a), 0, sin(a)) * (0.0032 * cos(8.0 * a + PI * row))
			p.y += 0.0012 * sin(8.0 * a + PI * row)
			weft.append(p)
		c.tube(weft, [0.0036], PITH.lerp(CANE, 0.27 + 0.10 * float(row % 2)), WEAVE, 5)
	_cord(c, _ring(Vector3(0, 0.087, 0.125), 0.143, 0.120, 145), 0.0060, 18.0, HONEY)
	# The cushion sits in a darker lining and is quilted into overlapping petals.
	c.oval(Vector3(0, 0.100, 0.125), Vector3(0.135, 0.020, 0.112), ROSE, PETAL)
	for j in 5:
		var a := TAU * float(j) / 5.0 + 0.24
		var d := Vector3(cos(a), 0, sin(a))
		var at := Vector3(0, 0.116, 0.125) + Vector3(d.x * 0.068, 0, d.z * 0.051)
		var frame := Basis(Vector3.UP, atan2(d.x, d.z))
		c.oval(at, Vector3(0.038, 0.017, 0.060), PEACH.lerp(CREAM, 0.10 * float(j % 2)), PETAL, frame)
	c.oval(Vector3(0, 0.121, 0.125), Vector3(0.038, 0.019, 0.033), CREAM, PETAL)
	for j in 22:
		var a := TAU * (float(j) + 0.12) / 22.0
		var b := a + 0.095
		c.tube([Vector3(0.135 * cos(a), 0.112, 0.125 + 0.111 * sin(a)),
			Vector3(0.135 * cos(b), 0.113, 0.125 + 0.111 * sin(b))], [0.0016], CREAM, SEAM, 5)
	# Low curved handrails stay outside the seated hips.
	for sign_value: float in [-1.0, 1.0]:
		var x := sign_value * 0.149
		var handle := _curve(Vector3(x * 0.84, 0.067, 0.035), Vector3(x, 0.263, 0.124),
			Vector3(x, 0.263, 0.221), Vector3(x * 0.88, 0.072, 0.219), 18)
		c.tube(handle, [0.0065], CANE.lerp(SAGE, 0.20), WILLOW, 8)
	return c.finish()

## A small hollow float, rolled from a split reed. Its lower half sits in the
## water when the stool is open. Crosswise cords bind it to the foot assembly.
static func _float_point(t: float, a: float) -> Vector3:
	var u := clampf(t, 0.0, 1.0)
	var bulge := pow(maxf(0.0001, sin(PI * u)), 0.57)
	var tip := pow(absf(2.0 * u - 1.0), 4.0)
	return Vector3(lerpf(-0.171, 0.171, u), -0.145 + 0.010 * tip + 0.025 * bulge * sin(a),
		0.302 + 0.005 * sin(PI * u) + 0.044 * bulge * cos(a))

static func _float_normal(t: float, a: float) -> Vector3:
	var dt := _float_point(minf(1.0, t + 0.001), a) - _float_point(maxf(0.0, t - 0.001), a)
	var da := _float_point(t, a + 0.001) - _float_point(t, a - 0.001)
	return dt.cross(da).normalized()

static func _float_art(c: C) -> void:
	const ROWS := 28
	const SIDES := 14
	var previous := -1
	for i in ROWS + 1:
		var t := float(i) / ROWS
		var row := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var dye := CANE.lerp(SAGE, 0.21 + 0.16 * sin(a * 3.0 + t * 6.0))
			if sin(a) < 0.0:
				dye = dye.lerp(BARK, 0.16 * -sin(a))
			var id: int = c.point(_float_point(t, a), _float_normal(t, a), dye, WILLOW)
			if j == 0:
				row = id
		if previous >= 0:
			c.join(previous, row, SIDES)
		previous = row
	for a: float in [PI * 0.22, PI * 0.50, PI * 0.78]:
		var rib: Array = []
		for i in 25:
			var t := lerpf(0.03, 0.97, float(i) / 24.0)
			rib.append(_float_point(t, a) + _float_normal(t, a) * 0.0004)
		c.tube(rib, [0.0018], PITH.lerp(SAGE, 0.26), WEAVE, 5)
	for t: float in [0.22, 0.77]:
		var wrap: Array = []
		for i in 57:
			var f := float(i) / 56.0
			var a := TAU * 2.2 * f
			var u := t + 0.045 * (f - 0.5)
			wrap.append(_float_point(u, a) + _float_normal(u, a) * 0.0025)
		_cord(c, wrap, 0.0034, 7.0, HONEY)

## A cupped pair of real leaf surfaces supports the soles. The narrow rolled
## margins and veins follow the upward slope of each leaf under the boot.
static func _foot_leaf(side: float, t: float, u: float, underside: bool) -> Vector3:
	var f := clampf(t, 0.0, 1.0)
	var arch := maxf(0.0, sin(PI * f))
	var width := 0.040 * pow(maxf(0.0001, arch), 0.58)
	var y := -0.079 + arch * (RISE * (1.0 - u * u) + 0.003 * u * u) + 0.001 * f
	if underside:
		y -= 0.005 + 0.002 * arch * (1.0 - u * u)
	return Vector3(side * 0.071 + u * width, y, lerpf(0.291, 0.378, f))

static func _foot_normal(side: float, t: float, u: float, underside: bool) -> Vector3:
	var dt := _foot_leaf(side, minf(1.0, t + 0.001), u, underside) - _foot_leaf(side, maxf(0.0, t - 0.001), u, underside)
	var du := _foot_leaf(side, t, minf(1.0, u + 0.001), underside) - _foot_leaf(side, t, maxf(-1.0, u - 0.001), underside)
	var n := dt.cross(du).normalized()
	return -n if underside else n

static func _leaf_pad(c: C, side: float) -> void:
	const ROWS := 14
	const COLS := 8
	for underside: bool in [false, true]:
		var previous := -1
		for i in ROWS + 1:
			var t := float(i) / ROWS
			var row := -1
			for j in COLS + 1:
				var u := 2.0 * float(j) / COLS - 1.0
				var dye := GREEN.lerp(LEAF_LIGHT, 0.14 + 0.12 * absf(u) + 0.10 * t)
				if underside:
					dye = dye.lerp(BARK, 0.19)
				var id: int = c.point(_foot_leaf(side, t, u, underside), _foot_normal(side, t, u, underside), dye, LEAF)
				if j == 0:
					row = id
			if previous >= 0:
				for j in COLS:
					if underside:
						c.triangle(previous + j, row + j, previous + j + 1)
						c.triangle(previous + j + 1, row + j, row + j + 1)
					else:
						c.triangle(previous + j, previous + j + 1, row + j)
						c.triangle(previous + j + 1, row + j + 1, row + j)
			previous = row
	var rib: Array = []
	for i in 17:
		var t := float(i) / 16.0
		rib.append(_foot_leaf(side, t, 0.0, false) + Vector3.UP * 0.0005)
	c.tube(rib, [0.0015], LEAF_LIGHT, WEAVE, 5)
	for sign_value: float in [-1.0, 1.0]:
		var edge: Array = []
		for i in 17:
			edge.append(_foot_leaf(side, float(i) / 16.0, sign_value, false) - Vector3.UP * 0.0025)
		c.tube(edge, [0.0020], GREEN.lerp(LEAF_LIGHT, 0.30), LEAF, 5)
		for j in 3:
			var vein: Array = []
			for i in 7:
				var f := float(i) / 6.0
				var t := 0.18 + 0.21 * j + 0.13 * sin(PI * f * 0.5)
				vein.append(_foot_leaf(side, t, sign_value * f * 0.90, false) + Vector3.UP * 0.0004)
			c.tube(vein, [0.0008], GREEN.lerp(LEAF_LIGHT, 0.61), WEAVE, 4)

static func _foot_art() -> ArrayMesh:
	var c := C.new()
	for sign_value: float in [-1.0, 1.0]:
		var x := sign_value * 0.103
		var brace := _curve(Vector3(x, 0, 0.060), Vector3(x, -0.025, 0.135),
			Vector3(x, -0.083, 0.24), Vector3(x, -0.092, 0.337), 18)
		c.tube(brace, [0.008], CANE.lerp(SAGE, 0.19), WILLOW, 8)
		var tie := _curve(Vector3(x, -0.136, 0.302), Vector3(x, -0.12, 0.30),
			Vector3(x, -0.10, 0.32), Vector3(x, -0.092, 0.337), 12)
		c.tube(tie, [0.006], CANE, WILLOW, 7)
		var lashing: Array = []
		for i in 49:
			var t := float(i) / 48.0
			var a := TAU * 2.0 * t
			lashing.append(Vector3(x + 0.016 * (t - 0.5), -0.092 + 0.013 * cos(a), 0.337 + 0.013 * sin(a)))
		_cord(c, lashing, 0.0034, 6.0, HONEY)
	_float_art(c)
	var bar := _curve(Vector3(-0.151, -0.092, 0.337), Vector3(-0.05, -0.088, 0.337),
		Vector3(0.05, -0.088, 0.337), Vector3(0.151, -0.092, 0.337), 24)
	c.tube(bar, [0.010], CANE.lerp(BARK, 0.15), WILLOW, 8)
	var binding: Array = []
	for i in 81:
		var t := float(i) / 80.0
		var a := TAU * 9.0 * t
		binding.append(Vector3(lerpf(-0.139, 0.139, t), -0.092 + 0.011 * cos(a), 0.337 + 0.011 * sin(a)))
	_cord(c, binding, 0.0026, 10.0, HONEY)
	_leaf_pad(c, -1.0)
	_leaf_pad(c, 1.0)
	return c.finish()

func _base_frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(_side) * PI * 0.5), Vector3(float(_side) * 0.310, 0, 0))

func _pan_frame() -> Transform3D:
	var opened := smoothstep(0.0, 1.0, _opening)
	var turn := Basis(Vector3.RIGHT, -1.18 * (1.0 - opened))
	return Transform3D(turn, HINGE - turn * AXLE_IN_ART)

func _foot_frame() -> Transform3D:
	var opened := smoothstep(0.0, 1.0, _opening)
	var turn := Basis(Vector3.RIGHT, -1.38 * (1.0 - opened))
	return Transform3D(turn, HINGE - turn * AXLE_IN_ART)

static func _ensure_art() -> void:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SURFACE
	if _anchor_mesh == null:
		_anchor_mesh = _anchor()
	if _pan_mesh == null:
		_pan_mesh = _pan_art()
	if _foot_mesh == null:
		_foot_mesh = _foot_art()

static func _part(parent: Node3D, mesh: ArrayMesh, label: String) -> void:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = _material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)

## Safe to call repeatedly. The three pieces share meshes across both sides.
func setup() -> void:
	if _root != null:
		return
	_ensure_art()
	_root = Node3D.new()
	_root.name = "SaddleLash"
	add_child(_root)
	_part(_root, _anchor_mesh, "Anchors")
	_pan = Node3D.new()
	_pan.name = "WickerPanHinge"
	_root.add_child(_pan)
	_part(_pan, _pan_mesh, "QuiltedPetalPan")
	_foot = Node3D.new()
	_foot.name = "FootHinge"
	_root.add_child(_foot)
	_part(_foot, _foot_mesh, "LeafBarAndFloat")
	_update_frames()

func _update_frames() -> void:
	if _root == null:
		return
	_root.transform = _base_frame()
	_pan.transform = _pan_frame()
	_foot.transform = _foot_frame()

## The same seat fits the empty, single-pot and two-pot hull. A zero side
## selects +X. Invalid opening values leave the last finite value in place.
func present(_pots: int, side: int, opening: float) -> void:
	_side = -1 if side < 0 else 1
	if is_finite(opening):
		_opening = clampf(opening, 0.0, 1.0)
	_update_frames()

## Hip joint frame. +Z points outward and +Y follows the pan. The passenger
## should sit only when fully open. Marks remain valid while the seat folds.
func seat_pose() -> Transform3D:
	return _base_frame() * _pan_frame() * Transform3D(Basis.IDENTITY, HIP)

static func boot_mark(sign_value: float) -> Vector3:
	# The top edge of the cord sits 2mm above the blade.
	return _foot_leaf(sign_value, BOOT, 0.0, false) + Vector3.UP * 0.002

static func step_at_hip() -> Vector3:
	return boot_mark(0.0) - HIP

static func toe_pitch() -> float:
	var tangent := _foot_leaf(0.0, BOOT+0.001, 0.0, false) - _foot_leaf(0.0, BOOT-0.001, 0.0, false)
	return -atan2(tangent.y,tangent.z)

## Sole contact points in seat-module space, ordered by seat-frame X.
func soles() -> Array[Vector3]:
	var frame := _base_frame() * _foot_frame()
	var points: Array[Vector3] = []
	for sign_value: float in [-1.0, 1.0]:
		points.append(frame * boot_mark(sign_value))
	return points

## A low, fixed place for a palm to steady the passenger during the transfer.
func handhold() -> Vector3:
	return _base_frame() * _pan_frame() * HAND
