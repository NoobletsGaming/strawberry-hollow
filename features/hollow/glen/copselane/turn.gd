extends Node3D
## Two fallen maple leaves. All coordinates are relative to the centre of the
## hollow at route (96, -37.95). Side 0 is +X, on the viewer's left from -Z.
## Mount at the terrain datum. setup() is idempotent and never adds physics.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const LEAF_SHADER := preload("res://features/hollow/glen/copselane/turn_leaf.gdshader")
const ORIGIN := Vector2(96.0, -37.95)
const MAX_ANGLE := 0.496
const TENT_HEIGHT := 0.24
const RINGS := 10
const SLICES := 144
const GRIP_T := 0.82

## Explicit normals keep the fine underside and edge independent of the top.
class Batch:
	var tool := SurfaceTool.new()
	var origin := Vector3.ZERO
	var count := 0

	func _init(at: Vector3 = Vector3.ZERO) -> void:
		origin = at
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func vertex(p: Vector3, uv: Vector2, tint: Color, weight: float, kind: float, normal: Vector3) -> int:
		tool.set_normal(normal.normalized())
		tool.set_uv(uv)
		tool.set_uv2(Vector2(weight, kind))
		tool.set_color(tint.srgb_to_linear())
		tool.add_vertex(p - origin)
		count += 1
		return count - 1

	func tri(a: int, b: int, c: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, d)
		tri(d, b, c)

	func finish() -> ArrayMesh:
		return tool.commit()

static var _datum: float = NAN
var _built := false
var _leaves: Array[MeshInstance3D] = []
var _materials: Array[ShaderMaterial] = []
var _floor_material: ShaderMaterial
var _raised := Vector2.ZERO
var _rolled := Vector2.ZERO
var _occupied := Vector2.ZERO
var _season := 0
var _cue := -1
var _age := 0.0

static func _ground(p: Vector2) -> float:
	if is_nan(_datum):
		_datum = MAP.turf_height(ORIGIN)
	return MAP.turf_height(ORIGIN + p) - _datum

static func _sign(side: int) -> float:
	return 1.0 if side == 0 else -1.0

static func _cx(side: int) -> float:
	return _sign(side) * 0.228

static func _uv(side: int, p: Vector3) -> Vector2:
	return Vector2((p.x - _cx(side)) / 0.235, p.z / 0.37)

## The rear edge stays pinned while the centre rises over the occupied bed.
## This function is also used by the shader and by the grip calculation.
static func tent_weight(side: int, p: Vector3) -> float:
	var q := _uv(side, p)
	var radial := pow(maxf(0.0, 1.0 - q.length_squared()), 0.75)
	# The shorter lobe ends at z=0.320. Pin its last centimetre,
	# including the underside, before rotating the blade as a whole.
	return radial * (1.0 - smoothstep(0.165, 0.310, p.z))

static func _peak(a: float, centre: float, width: float) -> float:
	var d := wrapf(a - centre, -PI, PI) / width
	return exp(-d * d)

## A lobed maple outline, with a longer central lobe and unequal shoulders.
## Positive theta points toward the right side of each individual blade.
static func _outline(side: int, a: float) -> Vector2:
	var phase := 0.7 if side == 0 else 2.3
	var radius := 0.63 + 0.42 * _peak(a, 0.0, 0.34)
	radius += 0.38 * _peak(a, 0.91, 0.28) + 0.35 * _peak(a, -0.88, 0.27)
	radius += 0.32 * _peak(a, 1.78, 0.30) + 0.36 * _peak(a, -1.83, 0.28)
	radius += 0.15 * _peak(a, 2.55, 0.25) + 0.13 * _peak(a, -2.53, 0.27)
	radius += 0.36 * _peak(a, PI, 0.47)
	radius *= 1.0 + (0.012 * sin(26.0 * a + phase) + 0.007 * sin(39.0 * a - phase)) * (0.5 + 0.5 * absf(sin(3.1 * a + phase)))
	var x := sin(a) * 0.202 * radius + _sign(side) * 0.003 * (1.0 - cos(a)) * radius
	var z := cos(a) * (0.295 + 0.015 * cos(a)) * radius
	return Vector2(_cx(side) + x, z - 0.006)

static func _blade(side: int, a: float, r: float) -> Vector3:
	var centre := Vector2(_cx(side), -0.006)
	var p := centre.lerp(_outline(side, a), r)
	var roll := 0.025 + 0.035 * (0.5 + 0.5 * sin(3.0 * a + (0.7 if side == 0 else 2.3)))
	var h := 0.012 + 0.040 * (1.0 - r * r) + roll * pow(r, 5.0)
	return Vector3(p.x, _ground(p) + h, p.y)

static func _normal(side: int, a: float, r: float) -> Vector3:
	if r < 0.015:
		return Vector3.UP
	var dr := _blade(side, a, minf(1.0, r + 0.002)) - _blade(side, a, maxf(0.0, r - 0.002))
	var da := _blade(side, a + 0.002, r) - _blade(side, a - 0.002, r)
	var n := dr.cross(da).normalized()
	return n if n.y >= 0.0 else -n

static func _pivot(side: int) -> Vector3:
	# The far, dry lobe rests on the soil and remains the hinge when lifted.
	return _blade(side, 0.0, 1.0) - Vector3.UP * 0.003

static func _stem(side: int, t: float) -> Vector3:
	var root := _blade(side, PI, 1.0)
	var tip_xz := Vector2(_cx(side) + _sign(side) * 0.018, -0.545)
	var tip := Vector3(tip_xz.x, _ground(tip_xz) + 0.022, tip_xz.y)
	return root.lerp(tip, t) + Vector3(_sign(side) * 0.013 * sin(PI * t), 0.012 * sin(PI * t), 0.0)

func bed(side: int) -> Vector3:
	var p := Vector2(_cx(side), 0.0)
	return Vector3(p.x, _ground(p) + 0.004, p.y)

## When Chibi lets go, the leaf springs out to the edge of the bed.
## Both the grip and the mesh pivot about the same grounded tip.
func _lift_frame(side: int) -> Basis:
	var free := _raised[side]*_rolled[side]
	var tip := Basis(Vector3.UP,-_sign(side)*.42*free)
	return tip*Basis(Vector3.RIGHT,MAX_ANGLE*_raised[side]-.040*free)

## The point is on the upper surface of the petiole, after both deformation
## and rotation. It remains valid before setup() and when the other leaf lifts.
func grip(side: int) -> Vector3:
	var p := _stem(side, GRIP_T) + Vector3.UP * 0.008
	p.y += TENT_HEIGHT * _occupied[side] * tent_weight(side, p)
	var pivot := _pivot(side)
	return pivot + _lift_frame(side) * (p - pivot)

static func _tint(a: float, r: float, side: int, underside: bool) -> Color:
	var amber := Color("d69b4e")
	var green := Color("a7a653")
	var blush := Color("bc6d45")
	var edge := Color("85482f")
	var cloud := 0.5 + 0.5 * sin(4.3 * a + 7.1 * r + float(side) * 2.0)
	var tint := amber.lerp(green, 0.08 + 0.38 * cloud)
	tint = tint.lerp(blush, 0.12 + 0.21 * (0.5 + 0.5 * sin(2.7 * a - 5.0 * r)))
	tint = tint.lerp(edge, smoothstep(0.83, 1.0, r) * 0.68)
	return tint.darkened(0.13) if underside else tint

func _vertex(out: Batch, side: int, p: Vector3, tint: Color, kind: float, normal: Vector3) -> int:
	return out.vertex(p, _uv(side, p), tint, tent_weight(side, p), kind, normal)

func _blade_mesh(out: Batch, side: int) -> void:
	var centre := _blade(side, 0.0, 0.0)
	var top_c := _vertex(out, side, centre, _tint(0.0, 0.0, side, false), 0.0, Vector3.UP)
	var low_c := _vertex(out, side, centre - Vector3.UP * 0.0075, _tint(0.0, 0.0, side, true), 1.0, Vector3.DOWN)
	var last_top := PackedInt32Array()
	var last_low := PackedInt32Array()
	for i in range(1, RINGS + 1):
		var r := float(i) / float(RINGS)
		var top := PackedInt32Array()
		var low := PackedInt32Array()
		for j in SLICES:
			var a := TAU * float(j) / float(SLICES)
			var p := _blade(side, a, r)
			var n := _normal(side, a, r)
			top.append(_vertex(out, side, p, _tint(a, r, side, false), 0.0, n))
			low.append(_vertex(out, side, p - Vector3.UP * (0.0055 + 0.002 * (1.0 - r)), _tint(a, r, side, true), 1.0, -n))
		if i == 1:
			for j in SLICES:
				var k := (j + 1) % SLICES
				out.tri(top_c, top[k], top[j])
				out.tri(low_c, low[j], low[k])
		else:
			for j in SLICES:
				var k := (j + 1) % SLICES
				out.quad(last_top[j], last_top[k], top[k], top[j])
				out.quad(last_low[k], last_low[j], low[j], low[k])
		last_top = top
		last_low = low
	# A thin, warm edge with its own outward normals.
	for j in SLICES:
		var a := TAU * float(j) / float(SLICES)
		var b := TAU * float(j + 1) / float(SLICES)
		var p := _blade(side, a, 1.0)
		var q := _blade(side, b, 1.0)
		var n := Vector3(p.x - _cx(side), 0.0, p.z).normalized()
		var m := Vector3(q.x - _cx(side), 0.0, q.z).normalized()
		var tint := Color("955334")
		var v0 := _vertex(out, side, p, tint, 1.0, n)
		var v1 := _vertex(out, side, q, tint, 1.0, m)
		var v2 := _vertex(out, side, q - Vector3.UP * 0.0055, tint, 1.0, m)
		var v3 := _vertex(out, side, p - Vector3.UP * 0.0055, tint, 1.0, n)
		out.quad(v0, v1, v2, v3)

## Raised, tapering ribs on both sides of the leaf.
func _rib(out: Batch, side: int, angles: PackedFloat32Array, radii: PackedFloat32Array, width: float) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for j in angles.size():
		points.append(_blade(side, angles[j], radii[j]))
		normals.append(_normal(side, angles[j], radii[j]))
	for underside: bool in [false, true]:
		var last := -1
		for j in points.size():
			var t := float(j) / float(points.size() - 1)
			var tangent := points[mini(j + 1, points.size() - 1)] - points[maxi(0, j - 1)]
			var cross := Vector3(tangent.z, 0.0, -tangent.x).normalized()
			var n := normals[j] * (-1.0 if underside else 1.0)
			var p := points[j] + n * (0.0075 if underside else 0.0015)
			var w := width * lerpf(1.0, 0.20, t)
			var tint := Color("ddad61").lerp(Color("bc7845"), t * 0.65)
			var first := _vertex(out, side, p - cross * w, tint.darkened(0.14), 2.0, n)
			_vertex(out, side, p + n * 0.0012, tint, 2.0, n)
			_vertex(out, side, p + cross * w, tint.darkened(0.10), 2.0, n)
			if last >= 0:
				out.quad(last, last + 1, first + 1, first)
				out.quad(last + 1, last + 2, first + 2, first + 1)
			last = first

func _veins(out: Batch, side: int) -> void:
	var angles := PackedFloat32Array()
	var radii := PackedFloat32Array()
	for j in 29:
		var t := float(j) / 28.0
		angles.append(PI if t < 0.5 else 0.0)
		radii.append(absf(2.0 * t - 1.0) * 0.97)
	_rib(out, side, angles, radii, 0.0038)
	for direction: float in [-1.83, -0.88, 0.91, 1.78]:
		angles.clear()
		radii.clear()
		for j in 13:
			var t := float(j) / 12.0
			angles.append(direction + 0.12 * sin(PI * t) * signf(direction))
			radii.append(0.035 + 0.90 * t)
		_rib(out, side, angles, radii, 0.0023)
		for branch: float in [-1.0, 1.0]:
			angles.clear()
			radii.clear()
			for j in 8:
				var t := float(j) / 7.0
				angles.append(direction + branch * 0.30 * t + 0.08 * sin(PI * (0.42 + 0.48 * t)))
				radii.append(0.40 + 0.46 * t)
			_rib(out, side, angles, radii, 0.0012)

func _petiole(out: Batch, side: int) -> void:
	var last := -1
	for i in 13:
		var t := float(i) / 12.0
		var p := _stem(side, t)
		var tangent := (_stem(side, minf(1.0, t + 0.01)) - _stem(side, maxf(0.0, t - 0.01))).normalized()
		var right := tangent.cross(Vector3.UP).normalized()
		var up := right.cross(tangent).normalized()
		var radius := lerpf(0.011, 0.0065, t)
		var first := out.count
		for j in 8:
			var a := TAU * float(j) / 8.0
			var n := right * cos(a) + up * sin(a)
			_vertex(out, side, p + n * radius, Color("a96036").lerp(Color("cc8e49"), 0.42 + 0.28 * cos(a)), 3.0, n)
		if last >= 0:
			for j in 8:
				var k := (j + 1) % 8
				out.quad(last + j, last + k, first + k, first + j)
		last = first
	var tip := _stem(side, 1.0)
	var c := _vertex(out, side, tip, Color("d6a36a"), 3.0, (_stem(side, 1.0) - _stem(side, 0.99)).normalized())
	for j in 8:
		out.tri(c, last + j, last + (j + 1) % 8)

func setup() -> void:
	if _built:
		return
	_built = true
	for side in 2:
		var pivot := _pivot(side)
		var out := Batch.new(pivot)
		_blade_mesh(out, side)
		_veins(out, side)
		_petiole(out, side)
		var mat := ShaderMaterial.new()
		mat.shader = LEAF_SHADER
		var draw := MeshInstance3D.new()
		draw.name = "MapleLeft" if side == 0 else "MapleRight"
		draw.mesh = out.finish()
		draw.material_override = mat
		draw.extra_cull_margin = TENT_HEIGHT + 0.02
		add_child(draw)
		_leaves.append(draw)
		_materials.append(mat)
	_ground_details()
	_apply()

func _unit(v: float) -> float:
	return clampf(v, 0.0, 1.0) if is_finite(v) else 0.0

## raised and occupied are independent per side. cue=-1 leaves both stems dry.
func pose(age: float, raised: Vector2, occupied: Vector2, season: int, cue: int, rolled := Vector2.ZERO) -> void:
	_age = maxf(age, 0.0) if is_finite(age) else 0.0
	_raised = Vector2(_unit(raised.x), _unit(raised.y))
	_occupied = Vector2(_unit(occupied.x), _unit(occupied.y))
	_rolled = Vector2(_unit(rolled.x),_unit(rolled.y))
	_season = clampi(season, 0, 3)
	_cue = cue if cue == 0 or cue == 1 else -1
	if _built:
		_apply()

func _apply() -> void:
	for side in _leaves.size():
		_leaves[side].transform = Transform3D(_lift_frame(side), _pivot(side))
		_materials[side].set_shader_parameter(&"occupied", _occupied[side])
		_materials[side].set_shader_parameter(&"season", _season)
		_materials[side].set_shader_parameter(&"cue", 0.65 + 0.35 * sin(_age * 2.4) if _cue == side else 0.0)
	if _floor_material != null:
		_floor_material.set_shader_parameter(&"season", _season)

## The scent trail is a short, curved walk from the southern oak path.
static func trail_point(t: float) -> Vector2:
	var u := clampf(t, 0.0, 1.0)
	var v := 1.0 - u
	return Vector2(1.1, -3.45) * v * v * v + Vector2(0.97, -2.75) * 3.0 * v * v * u \
		+ Vector2(-0.10, -1.74) * 3.0 * v * u * u + Vector2(0.0, -0.55) * u * u * u

static func _floor_vertex(out: Batch, p: Vector2, h: float, tint: Color, normal: Vector3 = Vector3.UP) -> int:
	return out.vertex(Vector3(p.x, _ground(p) + h, p.y), p, tint, 0.0, 4.0, normal)

## The rim disappears beneath the terrain rather than forming a decal edge.
static func _moss_pad(out: Batch, centre: Vector2, radius: Vector2, phase: float) -> void:
	var middle := _floor_vertex(out, centre, 0.009, Color("777342"))
	var last := -1
	for i in range(1, 6):
		var r := float(i) / 5.0
		var first := out.count
		for j in 26:
			var a := TAU * float(j) / 26.0
			var warp := 1.0 + 0.15 * sin(3.0 * a + phase) + 0.07 * cos(5.0 * a - phase)
			var d := Vector2(cos(a), sin(a))
			var p := centre + d * radius * r * warp
			var h := -0.012 + 0.021 * pow(maxf(0.0, 1.0 - r * r), 0.75)
			var tint := Color("777342").lerp(Color("85824b"), 0.5 + 0.3 * sin(4.0 * a + phase))
			var n := Vector3(d.x * r * 0.10, 1.0, d.y * r * 0.10).normalized()
			_floor_vertex(out, p, h, tint, n)
		if last < 0:
			for j in 26:
				out.tri(middle, first + (j + 1) % 26, first + j)
		else:
			for j in 26:
				var k := (j + 1) % 26
				out.quad(last + j, last + k, first + k, first + j)
		last = first

## A shallow, asymmetrical impression with a pressed centre and a raised lip.
static func _imprint(out: Batch, centre: Vector2, forward: Vector2, size: Vector2, phase: float) -> void:
	var across := Vector2(forward.y, -forward.x)
	var dark := Color("78603c")
	var rim := Color("a08a50")
	var middle := _floor_vertex(out, centre, 0.001, dark)
	var last := -1
	for i in 3:
		var r: float = [0.43, 0.80, 1.18][i]
		var h: float = [0.0015, 0.006, -0.009][i]
		var tint := dark.lerp(rim, [0.12, 0.70, 0.48][i])
		var first := out.count
		for j in 12:
			var a := TAU * float(j) / 12.0
			var wobble := 1.0 + 0.08 * sin(3.0 * a + phase)
			var d := across * cos(a) * size.x + forward * sin(a) * size.y
			var p := centre + d * r * wobble
			var n := Vector3(-d.x * 2.0, 1.0, -d.y * 2.0).normalized() if i == 0 else Vector3.UP
			_floor_vertex(out, p, h, tint, n)
		if last < 0:
			for j in 12:
				out.tri(middle, first + (j + 1) % 12, first + j)
		else:
			for j in 12:
				var k := (j + 1) % 12
				out.quad(last + j, last + k, first + k, first + j)
		last = first

## Small folded pieces at the hollow, kept separate from the larger handles.
static func _litter(out: Batch, centre: Vector2, direction: Vector2, phase: float, tint: Color) -> void:
	var across := Vector2(direction.y, -direction.x)
	var mid := _floor_vertex(out, centre, 0.010, tint.lightened(0.10))
	var first := out.count
	for j in 16:
		var a := TAU * float(j) / 16.0
		var scallop := 1.0 + 0.16 * sin(5.0 * a + phase)
		var p := centre + (across * cos(a) * 0.026 + direction * sin(a) * 0.060) * scallop
		var h := 0.005 + 0.007 * pow(absf(sin(a)), 3.0)
		_floor_vertex(out, p, h, tint.darkened(0.10 + 0.08 * cos(a)), Vector3.UP)
	for j in 16:
		out.tri(mid, first + (j + 1) % 16, first + j)

func _ground_details() -> void:
	var out := Batch.new()
	for i in 4:
		var p: Vector2 = [Vector2(0.25, 0.03), Vector2(-0.25, 0.04), Vector2(0.02, -0.30), Vector2(0.02, 0.28)][i]
		var size: Vector2 = [Vector2(0.31, 0.36), Vector2(0.29, 0.34), Vector2(0.30, 0.18), Vector2(0.27, 0.13)][i]
		_moss_pad(out, p, size, float(i) * 1.7)
	for i in 9:
		var t := 0.045 + 0.104 * float(i)
		var p := trail_point(t)
		var forward := (trail_point(minf(1.0, t + 0.01)) - trail_point(maxf(0.0, t - 0.01))).normalized()
		var across := Vector2(forward.y, -forward.x)
		var hand := 1.0 if i % 2 == 0 else -1.0
		p += across * hand * (0.064 + 0.012 * sin(float(i) * 2.1))
		_moss_pad(out, p, Vector2(0.105, 0.13), float(i) * 2.3)
		_imprint(out, p, forward, Vector2(0.031, 0.038), float(i))
		for j in 4:
			var s := float(j) - 1.5
			var toe := p + forward * (0.036 + 0.009 * cos(s)) + across * s * 0.016
			_imprint(out, toe, forward, Vector2(0.008, 0.011), float(i + j))
		if i % 2 == 0:
			var fragment := p + across * hand * 0.12
			_litter(out, fragment, (forward + across * 0.55 * hand).normalized(), float(i), Color("a27543"))
	for i in 6:
		var p: Vector2 = [Vector2(0.49, 0.16), Vector2(-0.49, 0.09), Vector2(0.37, -0.37), Vector2(-0.38, -0.35), Vector2(0.05, 0.41), Vector2(-0.03, -0.57)][i]
		var a := float(i) * 2.39996
		_litter(out, p, Vector2(cos(a), sin(a)), a, Color("a98048").lerp(Color("878149"), float(i % 3) * 0.24))
	_floor_material = ShaderMaterial.new()
	_floor_material.shader = LEAF_SHADER
	var draw := MeshInstance3D.new()
	draw.name = "PressedMossAndLitter"
	draw.mesh = out.finish()
	draw.material_override = _floor_material
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(draw)
