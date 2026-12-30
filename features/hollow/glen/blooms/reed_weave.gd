extends Node3D
## A low woven mat and rounded bindings on the split-reed nursery hull.
## Mount at identity beneath the rocking hull. The leaf hull stays unchanged.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const WEAVE := preload("res://features/hollow/glen/blooms/raft_weave.gd")
const SURFACE := preload("res://features/hollow/glen/blooms/raft_surface.gdshader")

const REED := 0.50
const CUT := 0.54
const RIM := 0.56
const CROSS := 0.60
const CORD := 0.68
const WARP := 15
const WEFT := 25
const WILLOW := Color("967246")
const HONEY := Color("af8953")
const PITH := Color("bb9863")
const OLIVE := Color("74804f")
const BARK := Color("634a32")

static var _mesh: ArrayMesh
static var _material: ShaderMaterial
var _mat: MeshInstance3D
var _pots := 1

## The patch follows the bowed outline of the reeds, with rounded corners.
## Both strand families sample the same surface before their over/under lift.
static func _point(u: float, v: float) -> Vector3:
	var x := u * (0.459 - 0.027 * pow(absf(v), 12.0)) + 0.004 * sin(PI * v) * (1.0 - u * u)
	var z := v * (0.794 - 0.034 * pow(absf(u), 12.0)) + 0.003 * sin(PI * u) * (1.0 - v * v)
	var y := 0.075 + 0.003 * sin(PI * (v * 1.4 + u * 0.31))
	y += 0.003 * (1.0 - u * u) * (1.0 - v * v)
	return Vector3(x, y, z)

static func _strand_point(warp: bool, row: int, t: float) -> Vector3:
	var u := lerpf(-0.94, 0.94, float(row) / float(WARP - 1)) if warp else lerpf(-1.0, 1.0, t)
	var v := lerpf(-1.0, 1.0, t) if warp else lerpf(-0.94, 0.94, float(row) / float(WEFT - 1))
	var crossing := (v + 0.94) / 1.88 * float(WEFT - 1) if warp else (u + 0.94) / 1.88 * float(WARP - 1)
	var p := _point(u, v)
	p.y += (1.0 if warp else -1.0) * 0.0045 * cos(PI * (crossing + float(row)))
	return p

## Flattened, rounded split reeds. The alternating lift makes the crossings
## real geometry, and the darker underside gives a soft contact line.
static func _strand(c: C, warp: bool, row: int) -> void:
	const SIDES := 6
	var steps := 2 * (WEFT if warp else WARP) + 2
	var tint := WILLOW.lerp(OLIVE, 0.20 + 0.13 * sin(float(row) * 1.72))
	if not warp:
		tint = HONEY.lerp(WILLOW, 0.32 + 0.14 * sin(float(row) * 2.13))
	var previous := -1
	for i in steps + 1:
		var t := float(i) / float(steps)
		var p := _strand_point(warp, row, t)
		var tangent := (_strand_point(warp, row, minf(1.0, t + 0.001))
			- _strand_point(warp, row, maxf(0.0, t - 0.001))).normalized()
		var across := tangent.cross(Vector3.UP).normalized()
		var up := across.cross(tangent).normalized()
		var end := smoothstep(0.0, 0.045, t) * (1.0 - smoothstep(0.955, 1.0, t))
		var width := (0.028 if warp else 0.030) * lerpf(0.77, 1.0, end)
		var thick := 0.0030
		var first := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var ca := cos(a)
			var sa := sin(a)
			var n := (across * (ca / width) + up * (sa / thick)).normalized()
			var dye := tint.lerp(BARK, 0.18 * maxf(0.0, -sa))
			dye = dye.lerp(PITH, 0.07 * maxf(0.0, sa))
			var id: int = c.point(p + across * (width * ca) + up * (thick * sa), n, dye, REED if warp else CROSS)
			if j == 0:
				first = id
		if previous >= 0:
			c.join(previous, first, SIDES)
		previous = first

static func _edge_point(t: float) -> Vector3:
	var a := fposmod(t, 1.0) * 4.0
	var u := 0.0
	var v := 0.0
	if a < 1.0:
		u = lerpf(-1.0, 1.0, a)
		v = -1.0
	elif a < 2.0:
		u = 1.0
		v = lerpf(-1.0, 1.0, a - 1.0)
	elif a < 3.0:
		u = lerpf(1.0, -1.0, a - 2.0)
		v = 1.0
	else:
		u = -1.0
		v = lerpf(1.0, -1.0, a - 3.0)
	return _point(u, v) + Vector3.UP * 0.002

static func _edge(c: C) -> void:
	var rim: Array = []
	var fibre: Array = []
	for i in 81:
		var t := float(i) / 80.0
		var p := _edge_point(t)
		rim.append(p)
		fibre.append(p + Vector3.UP * (0.006 + 0.0007 * sin(TAU * t * 14.0)))
	c.tube(rim, [0.0075], WILLOW.lerp(OLIVE, 0.18), CORD, 7)
	c.tube(fibre, [0.0028], PITH.lerp(HONEY, 0.42), CORD, 4)
	# Tucked cross-stitches join the folded edge to the mat.
	for t: float in [0.09, 0.27, 0.42, 0.58, 0.73, 0.91]:
		var p := _edge_point(t)
		var inward := Vector3(-p.x, 0, -p.z).normalized()
		var stitch: Array = []
		for j in 9:
			var a := PI * float(j) / 8.0
			stitch.append(p + inward * (0.018 * sin(a)) + Vector3.UP * (0.008 * cos(a)))
		c.tube(stitch, [0.0027], HONEY.lerp(PITH, 0.28), CORD, 5)

## Low open collars remain on the hull when a pot is lifted out.
static func _collar(c: C, z: float) -> void:
	for row in 2:
		var ring: Array = []
		for j in 49:
			var a := TAU * float(j) / 48.0
			var r := 0.110 + 0.012 * float(row) + 0.0013 * cos(a * 8.0 + PI * float(row))
			ring.append(Vector3(r * cos(a), 0.101 + 0.025 * float(row) + 0.0011 * sin(a * 8.0), z + r * sin(a)))
		c.tube(ring, [0.0043], HONEY.lerp(OLIVE, 0.17 + 0.12 * float(row)), CORD, 5)
	for j in 12:
		var a := TAU * float(j) / 12.0
		var stave: Array = []
		for i in 6:
			var t := float(i) / 5.0
			var r := lerpf(0.108, 0.122, t) + 0.0012 * sin(PI * t)
			stave.append(Vector3(r * cos(a), lerpf(0.093, 0.127, t), z + r * sin(a)))
		c.tube(stave, [0.0031], WILLOW.lerp(PITH, 0.18), REED, 4)

static func _binding(c: C, side: float, z: float) -> void:
	# The rounded cord passes around the outer reed and its transverse rail.
	var path: Array = []
	for i in 33:
		var t := float(i) / 32.0
		# Follow the original lashing so the fuller cord covers its thin core.
		var a := PI * 0.5 + TAU * 1.7 * t
		path.append(Vector3(side * 0.432 + 0.069 * cos(a) + 0.008 * (t - 0.5),
			0.006 + 0.073 * sin(a), z + 0.025 * cos(a) + 0.010 * (t - 0.5)))
	c.tube(path, [0.0055], HONEY.lerp(OLIVE, 0.20), CORD, 6)

static func _cut_ends(c: C) -> void:
	# A rolled lip and a darker pith crescent soften each split reed end.
	for stalk in 7:
		var x := lerpf(-0.432, 0.432, float(stalk) / 6.0)
		var seed := float(stalk) * 1.71
		for t: float in [0.0, 1.0]:
			var sign_z := -1.0 if t == 0.0 else 1.0
			var lip: Array = []
			var grain: Array = []
			for j in 13:
				var a := lerpf(WEAVE.ARC_A, WEAVE.ARC_B, float(j) / 12.0)
				var outer := WEAVE.reed_point(t, a, x, seed, false)
				var inner := WEAVE.reed_point(t, a, x, seed, true)
				lip.append(outer.lerp(inner, 0.45) + Vector3(0, 0, sign_z * 0.0023))
				if j >= 2 and j <= 10:
					grain.append(outer.lerp(inner, 0.72) + Vector3(0, 0, sign_z * 0.0030))
			c.tube(lip, [0.0038], PITH.lerp(WILLOW, 0.28), RIM, 6)
			c.tube(grain, [0.0012], BARK.lerp(PITH, 0.32), CUT, 4)

static func _build() -> ArrayMesh:
	var c := C.new()
	for i in WARP:
		_strand(c, true, i)
	for i in WEFT:
		_strand(c, false, i)
	_edge(c)
	for z: float in [-0.355, 0.365]:
		_collar(c, z)
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.56, -0.05, 0.56]:
			_binding(c, side, z)
	_cut_ends(c)
	return c.finish()

## Idempotent. One shared mesh and one material, with no processing or physics.
func setup() -> void:
	if _mat != null:
		return
	if _mesh == null:
		_mesh = _build()
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SURFACE
	_mat = MeshInstance3D.new()
	_mat.name = "WovenNurseryMat"
	_mat.mesh = _mesh
	_mat.material_override = _material
	_mat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mat)
	_mat.visible = _pots >= 2

## The split-reed hull alone uses the mat. A cupped leaf remains exposed.
func present(pots: int) -> void:
	_pots = clampi(pots, 0, 2)
	if _mat != null:
		_mat.visible = _pots >= 2
