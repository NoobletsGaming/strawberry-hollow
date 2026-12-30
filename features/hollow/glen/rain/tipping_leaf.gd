extends Node3D
## A living rain leaf. The caller supplies the water and lean targets. The
## spring, hand frame, exit and visible plant use the same deformation.

const C := preload("res://features/hollow/glen/blooms/case_craft.gd")
const SURFACE := preload("res://features/hollow/glen/rain/tipping_leaf.gdshader")
const BLADE := 0.0
const RIB := 0.25
const STEM := 0.50
const SMALL := 0.625
const BACK := 0.75
const POOL := 1.0
const ROOT := Vector3(0, 0, 0.55)
const HINGE := Vector3(0, 1.04, 0.28)
const WATER_CENTRE := Vector3(-0.0015, 1.083, -0.236)
# +X and -Z, away from the dry landing. The blade turns at the petiole
# so the basin stays upright while the spring lowers it within bowl reach.
const DIP_AXIS := Vector3(-0.5267827, 0, -0.85)
const DIP_ANGLE := 0.78
const POUR_T := 11.0 / 80.0
const POUR_U := 0.6
const POUR_SPOUT := Vector3(0, 0.195, -0.232)
const POUR_YAW := 0.60
const POUR_TILT := -0.20
const POUR_GAP := 0.12
const GREEN := Color("557c4a")
const LIGHT := Color("9eaa69")
const SHADE := Color("365e43")
const RIB_TINT := Color("82965c")
const STALK := Color("607b43")

static var _plant_mesh: ArrayMesh
static var _pool_mesh: ArrayMesh
static var _bead_mesh: ArrayMesh
static var _bead_material: StandardMaterial3D

var _surface: ShaderMaterial
var _pool: MeshInstance3D
var _beads: Array[MeshInstance3D] = []
var _built := false
var _fill := 0.0
var _target := 0.0
var _bend := 0.0
var _velocity := 0.0
var _seat_target := 0.0
var _seat := 0.0
var _seat_velocity := 0.0
var _phase := 0.0
var _season := 0

## Meshes are shared. Each leaf owns its spring and its material parameters.
func setup() -> void:
	if _built:
		return
	if _plant_mesh == null:
		_plant_mesh = _plant()
	if _pool_mesh == null:
		_pool_mesh = _water()
	if _bead_mesh == null:
		var c := C.new()
		c.oval(Vector3.ZERO, Vector3(0.013, 0.0105, 0.013), Color("789780"), 0.85)
		# A small painted glint stays readable without a white specular flash.
		c.oval(Vector3(-0.0035, 0.0081, 0.0025), Vector3(0.0033, 0.0013, 0.0030), Color("b6c7a7"), 0.85)
		_bead_mesh = c.finish()
		_bead_material = StandardMaterial3D.new()
		_bead_material.vertex_color_use_as_albedo = true
		_bead_material.roughness = 0.85
		_bead_material.metallic_specular = 0.0
	_surface = ShaderMaterial.new()
	_surface.shader = SURFACE
	var leaf := MeshInstance3D.new()
	leaf.name = "LivingLeaf"
	leaf.mesh = _plant_mesh
	leaf.material_override = _surface
	leaf.extra_cull_margin = 0.90
	add_child(leaf)
	_pool = MeshInstance3D.new()
	_pool.name = "RainInTheBasin"
	_pool.mesh = _pool_mesh
	_pool.material_override = _surface
	_pool.extra_cull_margin = 0.90
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)
	for i in 4:
		var bead := MeshInstance3D.new()
		bead.name = "RainBead%d" % i
		bead.mesh = _bead_mesh
		bead.material_override = _bead_material
		bead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bead)
		_beads.append(bead)
	_built = true
	_update()

## Fill is the visible amount in the basin. Lean is the target load, from 0 to
## 1. The stem follows it with a short damped spring, including on release.
func present(fill: float, lean: float, season: int, seat: float = 0.0) -> void:
	_fill = clampf(fill, 0.0, 1.0) if is_finite(fill) else 0.0
	_target = clampf(lean, 0.0, 1.0) if is_finite(lean) else 0.0
	_seat_target = clampf(seat, 0.0, 1.0) if is_finite(seat) else 0.0
	_season = clampi(season, 0, 3)
	if _built:
		_update()

func advance(delta: float, hour: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	var dt := minf(delta, 0.5)
	var steps := maxi(1, ceili(dt / 0.0125))
	var h := dt / steps
	for i in steps:
		_velocity += (_target - _bend) * 75.0 * h
		_velocity *= exp(-8.5 * h)
		_bend += _velocity * h
		_seat_velocity += (_seat_target - _seat) * 75.0 * h
		_seat_velocity *= exp(-8.5 * h)
		_seat += _seat_velocity * h
	_bend = clampf(_bend, -0.025, 1.025)
	_seat = clampf(_seat, -0.025, 1.025)
	var day := fposmod(hour, 24.0) if is_finite(hour) else 12.0
	_phase = fposmod(_phase + dt * (0.73 + 0.07 * cos(day * TAU / 24.0)), 1.0)
	if _built:
		_update()

func _update() -> void:
	_surface.set_shader_parameter(&"bend", _bend)
	_surface.set_shader_parameter(&"seat", _seat)
	_surface.set_shader_parameter(&"hinge", _legacy_deform(HINGE))
	_surface.set_shader_parameter(&"water_phase", _phase)
	_surface.set_shader_parameter(&"fill", _fill)
	_surface.set_shader_parameter(&"season", _season)
	_pool.visible = _fill > 0.003
	for i in _beads.size():
		var bead := _beads[i]
		var flow := smoothstep(0.26, 0.86, _bend)
		bead.visible = _fill > 0.03 and flow > 0.01
		var t := fposmod(_phase + float(i) * 0.237, 1.0)
		var p: Vector3
		if t < 0.82:
			var along := lerpf(0.48, 1.0, t / 0.82)
			p = _deform(_blade_point(along, 0.0, false)) + Vector3.UP * 0.012
		else:
			var fall := (t - 0.82) / 0.18
			p = tip() + Vector3(0.006 * sin(float(i) * 2.4), 0.012 - 0.040 * fall * fall, -0.085 * fall)
		bead.position = p
		var size := maxf(0.001, (0.48 + 0.19 * float(i % 3)) * flow * sqrt(_fill))
		bead.scale = Vector3(size, size * (1.0 + 0.22 * smoothstep(0.82, 1.0, t)), size)

## Exit of the midrib in leaf-local space, including the current spring pose.
func tip() -> Vector3:
	return _deform(_blade_point(1.0, 0.0, false))

## Frame at the stem centre. Palms can sit on either side of its local X axis.
func grip_pose() -> Transform3D:
	var t := 0.466
	var p := _deform(_stem_point(t))
	var y := (_deform(_stem_point(t + 0.002)) - _deform(_stem_point(t - 0.002))).normalized()
	var z := Vector3.BACK.slide(y).normalized()
	var x := y.cross(z).normalized()
	return Transform3D(Basis(x, y, z), p)

## The actor faces local -Z from the dry landing.
func stance() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.90))

## A second dry stance for the bowl. The caller supplies a 14 cm support
## under these feet. The actor faces the seated basin.
func seat_stance() -> Transform3D:
	var at := Vector3(1.10, 0.14, 0.35)
	var direction := Vector3(0.585, 0.0, -0.599) - at
	return Transform3D(Basis.looking_at(direction.normalized(), Vector3.UP), at)

## The centre of the visible water, in leaf space. This follows the spring,
## fill level and both poses, so a pour can land on the actual surface.
func fill_point() -> Vector3:
	return _deform(WATER_CENTRE + Vector3.DOWN * ((1.0 - _fill) * 0.018))

## World-space mark for a bowl pour. Mount the leaf before calling this.
func seated_world() -> Vector3:
	return to_global(fill_point())

## A point on the near slope, where a small stream can run into the basin.
## This leaves room for the bowl above the raised leaf margin.
func pour_point() -> Vector3:
	return _deform(_blade_point(POUR_T, POUR_U, false))

func pour_world() -> Vector3:
	return to_global(pour_point())

## Suggested local frame for the Wellspring bowl at full seat. The bowl's
## spout sits 12 cm above the receiving slope. The caller owns its approach,
## hand IK, tilt, flow and release. Use the same tilt when calling bowl.present.
func pour_pose() -> Transform3D:
	var axes := Basis(Vector3.UP, POUR_YAW) * Basis(Vector3.RIGHT, POUR_TILT)
	return Transform3D(axes, pour_point() + Vector3.UP * POUR_GAP - axes * POUR_SPOUT)

func pour_tilt() -> float:
	return POUR_TILT

func shot() -> Dictionary:
	return {"eye": Vector3(1.55, 1.95, 1.12), "aim": Vector3(0, 0.91, -0.15), "fov": 42.0}

## These equations are mirrored in tipping_leaf.gdshader. The stem is held at
## the ground, while the upper blade turns and flexes under the load.
func _deform(p: Vector3) -> Vector3:
	p = _legacy_deform(p)
	return _dip(p)

## The original runoff bend, before the articulated refill pose.
func _legacy_deform(p: Vector3) -> Vector3:
	# The rounded basin relaxes into the runoff channel under the load.
	p.y += _bend * _basin(p)
	var t := clampf((0.28 - p.z) / 1.20, 0.0, 1.0)
	var angle := -_bend * (0.19 * smoothstep(0.0, 0.92, p.y)
		+ 0.022 * sin(PI * t) * smoothstep(0.86, 1.03, p.y))
	return ROOT + (p - ROOT).rotated(Vector3.RIGHT, angle)

func _dip(p: Vector3) -> Vector3:
	if absf(_seat) < 0.00001:
		return p
	var hinge := _legacy_deform(HINGE)
	var a := _seat * DIP_ANGLE
	var w := smoothstep(0.0, 1.04, p.y)
	var blade := (1.0 - smoothstep(hinge.z, hinge.z + 0.16, p.z)) \
		* smoothstep(hinge.y - 0.32, hinge.y - 0.08, p.y)
	var stem := ROOT + (p - ROOT).rotated(DIP_AXIS, a * w)
	var joint := ROOT + (hinge - ROOT).rotated(DIP_AXIS, a)
	return stem.lerp(joint + p - hinge, blade)

static func _stem_point(t: float) -> Vector3:
	return ROOT.bezier_interpolate(Vector3(0.045, 0.39, 0.60), Vector3(-0.025, 0.77, 0.35),
		Vector3(0, 1.04, 0.28), t)

static func _stem_skin(t: float, a: float) -> Vector3:
	var centre := _stem_point(t)
	var axis := (_stem_point(minf(1.0, t + 0.001)) - _stem_point(maxf(0.0, t - 0.001))).normalized()
	var x := Vector3.RIGHT.slide(axis).normalized()
	var z := axis.cross(x).normalized()
	var rad := lerpf(0.052, 0.024, t) + 0.015 * exp(-t * 13.0)
	rad *= 1.0 + 0.075 * cos(5.0 * a - 1.8 * t) + 0.026 * sin(9.0 * a + 2.2 * t)
	return centre + x * (rad * cos(a)) + z * (rad * 0.88 * sin(a))

static func _stem_normal(t: float, a: float) -> Vector3:
	var dt := _stem_skin(minf(1.0, t + 0.001), a) - _stem_skin(maxf(0.0, t - 0.001), a)
	var da := _stem_skin(t, a + 0.001) - _stem_skin(t, a - 0.001)
	return da.cross(dt).normalized()

static func _petiole(c: C) -> void:
	const ROWS := 24
	const SIDES := 16
	var previous := -1
	for i in ROWS + 1:
		var t := float(i) / ROWS
		var row := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var dye := STALK.lerp(RIB_TINT, 0.12 + 0.13 * cos(5.0 * a - 1.8 * t))
			var id: int = c.point(_stem_skin(t, a), _stem_normal(t, a), dye, STEM)
			if j == 0:
				row = id
		if previous >= 0:
			for j in SIDES:
				var k := (j + 1) % SIDES
				c.triangle(previous + j, row + j, previous + k)
				c.triangle(previous + k, row + j, row + k)
		previous = row
	# Fibres spiral gently into the leaf's midrib.
	for j in 5:
		var ridge: Array = []
		var sizes: Array = []
		for i in 21:
			var t := float(i) / 20.0
			var a := TAU * float(j) / 5.0 + 0.36 * t
			ridge.append(_stem_skin(t, a))
			sizes.append(0.0011 + 0.0022 * sin(PI * t))
		c.tube(ridge, sizes, STALK.lerp(LIGHT, 0.24), RIB, 5)
	# The sheath hugs the petiole at its junction with the broad blade.
	c.oval(HINGE + Vector3(0, -0.014, 0.006), Vector3(0.031, 0.019, 0.035),
		STALK.lerp(GREEN, 0.46), STEM)
	for side: float in [-1.0, 0.0, 1.0]:
		var join: Array = []
		for i in 9:
			var t := float(i) / 8.0
			join.append(_blade_point(0.11 * t, side * 0.23 * t, true) - Vector3.UP * 0.001)
		c.tube(join, [0.0045, 0.0040, 0.0035, 0.003, 0.0025, 0.002, 0.0015, 0.001, 0.0008],
			STALK.lerp(RIB_TINT, 0.30), RIB, 5)

static func _blade_point(t: float, u: float, under: bool) -> Vector3:
	var arch := pow(maxf(0.00001, sin(PI * t)), 0.72)
	var width := 0.54 * arch * (0.94 + 0.10 * sin(TAU * t - 0.5))
	# A gently uneven margin, with the two halves growing at different rates.
	width *= 1.0 + 0.035 * u * sin(4.0 * PI * t + 0.45) + 0.013 * sin(9.0 * PI * t + u)
	var x := 0.025 * sin(PI * t) * sin(TAU * t + 0.5) + width * u
	var y := 1.04 + 0.13 * t + 0.018 * sin(PI * t)
	y += 0.16 * arch * pow(absf(u), 2.2) - 0.008 * arch * exp(-u * u * 55.0)
	y -= 0.040 * _bowl_factor(t, u)
	# A low upstream lip holds the first drops in the basin at rest.
	y += 0.045 * exp(-pow((t - 0.225) / 0.065, 2.0) - pow(u / 0.44, 4.0))
	y += 0.011 * arch * pow(absf(u), 3.0) * sin(5.0 * PI * t + u * 1.8)
	y += 0.0025 * arch * absf(u) * sin(TAU * (t * 7.0 - absf(u) * 0.55))
	if under:
		y -= 0.004 + 0.010 * arch * (1.0 - 0.65 * absf(u))
	return Vector3(x, y, lerpf(0.28, -0.92, t))

static func _bowl_factor(t: float, u: float) -> float:
	var s := (t - 0.43) / 0.17
	var v := u / 0.40
	return exp(-s * s - v * v * v * v)

static func _basin(p: Vector3) -> float:
	var t := (0.28 - p.z) / 1.20
	if t <= 0.0 or t >= 1.0:
		return 0.0
	var arch := pow(maxf(0.00001, sin(PI * t)), 0.72)
	var width := 0.54 * arch * (0.94 + 0.10 * sin(TAU * t - 0.5))
	var centre := 0.025 * sin(PI * t) * sin(TAU * t + 0.5)
	return 0.040 * _bowl_factor(t, (p.x - centre) / maxf(0.001, width))

static func _blade_normal(t: float, u: float, under: bool) -> Vector3:
	var dt := _blade_point(minf(1.0, t + 0.001), u, under) - _blade_point(maxf(0.0, t - 0.001), u, under)
	var du := _blade_point(t, minf(1.0, u + 0.001), under) - _blade_point(t, maxf(-1.0, u - 0.001), under)
	var n := du.cross(dt).normalized()
	return -n if under else n

static func _vein(c: C, start: float, side: float, lo: float, hi: float, rise: float, width: float) -> void:
	var previous := -1
	for i in 13:
		var f := float(i) / 12.0
		var t := minf(0.985, start + rise * sin(f * PI * 0.5))
		var u := side * lerpf(lo, hi, f)
		var w := width * (0.07 + 0.93 * pow(1.0 - f, 0.76))
		var row := -1
		for j in 5:
			var across := float(j) * 0.5 - 1.0
			var q := clampf(t + across * w / 1.20, 0.001, 0.999)
			var n := _blade_normal(q, u, false)
			var along := (_blade_point(minf(1.0, q + 0.001), u, false)
				- _blade_point(maxf(0.0, q - 0.001), u, false)).normalized()
			var p := _blade_point(q, u, false) + n * (0.0006 + (1.0 - across * across) * w * 0.27)
			var ridge_normal := (n + along * (across * 0.43)).normalized()
			var id: int = c.point(p, ridge_normal, GREEN.lerp(RIB_TINT, 0.43 + 0.21 * (1.0 - f)), RIB)
			if j == 0:
				row = id
		if previous >= 0:
			for j in 4:
				c.triangle(previous + j, row + j, previous + j + 1)
				c.triangle(previous + j + 1, row + j, row + j + 1)
		previous = row

static func _sprout(c: C, at: Vector3, angle: float, size: float) -> void:
	var dir := Vector3(sin(angle), 0, cos(angle))
	var side := Vector3(dir.z, 0, -dir.x)
	var previous := -1
	var mid := []
	for i in 11:
		var t := float(i) / 10.0
		var arch := pow(maxf(0.0001, sin(PI * t)), 0.70)
		var centre := at + dir * (size * t) + Vector3.UP * (size * (0.36 * t + 0.27 * arch))
		mid.append(centre + Vector3.UP * 0.001)
		var row := -1
		for j in 5:
			var u := float(j - 2) * 0.5
			var p := centre + side * (u * size * 0.32 * arch) + Vector3.UP * (0.07 * size * u * u * arch)
			var n := (Vector3.UP - side * u * 0.24 - dir * 0.18).normalized()
			var id: int = c.point(p, n, GREEN.lerp(LIGHT, 0.12 + 0.16 * t), SMALL)
			if j == 0:
				row = id
		if previous >= 0:
			for j in 4:
				c.triangle(previous + j, row + j, previous + j + 1)
				c.triangle(previous + j + 1, row + j, row + j + 1)
		previous = row
	c.tube(mid, [0.0020], RIB_TINT, RIB, 5)

static func _plant() -> ArrayMesh:
	var c := C.new()
	# Uneven roots clasp the soil at the foot of the pliant petiole.
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.35 + 0.15 * sin(float(i) * 2.7)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		var root := []
		for j in 9:
			var t := float(j) / 8.0
			root.append(ROOT + dir * ((0.205 + 0.026 * sin(a)) * t)
				+ side * (0.025 * sin(PI * t) * sin(a * 2.0))
				+ Vector3.UP * (0.035 * sin(PI * t) - 0.026 * t))
		c.tube(root, [0.021, 0.019, 0.016, 0.013, 0.010, 0.007, 0.004, 0.002, 0.001],
			Color("6d6134"), STEM, 6)
	_petiole(c)
	for i in 3:
		_sprout(c, ROOT + Vector3(0, 0.015, 0), 1.0 + float(i) * 2.17, 0.23 + 0.035 * i)
	# Thick, curved lamina, with a cupped upper surface and a quieter underside.
	const ROWS := 40
	const COLS := 18
	for under: bool in [false, true]:
		var previous := -1
		for i in ROWS + 1:
			var t := float(i) / ROWS
			var row := -1
			for j in COLS + 1:
				var u := float(j) / COLS * 2.0 - 1.0
				var dye := GREEN.lerp(LIGHT, 0.13 + 0.27 * absf(u) + 0.07 * sin(PI * t * 3.0))
				if under:
					dye = SHADE.lerp(GREEN, 0.25 + 0.18 * absf(u))
				var id: int = c.point(_blade_point(t, u, under), _blade_normal(t, u, under), dye, BACK if under else BLADE)
				if j == 0:
					row = id
			if previous >= 0:
				for j in COLS:
					if not under:
						c.triangle(previous + j, row + j, previous + j + 1)
						c.triangle(previous + j + 1, row + j, row + j + 1)
					else:
						c.triangle(previous + j, previous + j + 1, row + j)
						c.triangle(previous + j + 1, row + j + 1, row + j)
			previous = row
	# The thin turned-under margin closes the upper and lower surfaces.
	for side: float in [-1.0, 1.0]:
		var previous := -1
		for i in ROWS + 1:
			var t := float(i) / ROWS
			var top := _blade_point(t, side, false)
			var bottom := _blade_point(t, side, true)
			var n := _blade_normal(t, side, false)
			var row := -1
			for j in 5:
				var f := float(j) / 4.0
				var p := top.lerp(bottom, f) + Vector3.RIGHT * side * 0.0025 * sin(PI * f)
				var edge_n := (n * cos(PI * f) + Vector3.RIGHT * side * sin(PI * f)).normalized()
				var id: int = c.point(p, edge_n, GREEN.lerp(LIGHT, 0.32), RIB)
				if j == 0:
					row = id
			if previous >= 0:
				for j in 4:
					c.triangle(previous + j, row + j, previous + j + 1)
					c.triangle(previous + j + 1, row + j, row + j + 1)
			previous = row
		var rim := []
		for i in ROWS + 1:
			var t := float(i) / ROWS
			rim.append(_blade_point(t, side, false) - Vector3.UP * 0.002)
		c.tube(rim, [0.0045], GREEN.lerp(LIGHT, 0.44), RIB, 6)
		for i in 8:
			var start := 0.075 + float(i) * 0.102 + 0.009 * sin(float(i) * 2.4 + side)
			_vein(c, start, side, 0.025, 0.93, 0.095 + 0.010 * sin(float(i) + side), 0.008)
			if i < 7:
				_vein(c, start + 0.065, side, 0.43, 0.82, 0.043, 0.0035)
	var rib := []
	var rib_sizes := []
	for i in 35:
		var t := float(i) / 34.0
		rib.append(_blade_point(t, 0, true) - Vector3.UP * 0.002)
		rib_sizes.append(lerpf(0.018, 0.002, t))
	c.tube(rib, rib_sizes, STALK.lerp(RIB_TINT, 0.33), STEM, 7)
	# A handful of still beads rest on the cupped shoulders of the leaf.
	for mark: Vector2 in [Vector2(0.24, -0.52), Vector2(0.57, 0.65), Vector2(0.72, -0.37)]:
		var n := _blade_normal(mark.x, mark.y, false)
		var p := _blade_point(mark.x, mark.y, false) + n * 0.004
		var frame := Basis(Quaternion(Vector3.UP, n))
		c.oval(p, Vector3(0.012, 0.005, 0.014), Color("789780"), 0.85, frame)
		c.oval(p + frame * Vector3(-0.003, 0.0045, 0.002), Vector3(0.0028, 0.001, 0.0026),
			Color("b6c7a7"), 0.85, frame)
	return c.finish()

static func _water() -> ArrayMesh:
	var c := C.new()
	const SIDES := 28
	var previous := -1
	for i in 7:
		var r := float(i) / 6.0
		var row := -1
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var t := 0.43 + 0.18 * r * cos(a)
			var u := 0.33 * r * sin(a)
			var p := _blade_point(t, u, false)
			# A level surface intersects the curved leaf around the basin.
			p.y = 1.083
			var id: int = c.point(p, Vector3.UP, Color("83a994"), POOL)
			if j == 0:
				row = id
		if previous >= 0:
			for j in SIDES:
				var k := (j + 1) % SIDES
				c.triangle(previous + j, row + j, previous + k)
				c.triangle(previous + k, row + j, row + k)
		previous = row
	return c.finish()
