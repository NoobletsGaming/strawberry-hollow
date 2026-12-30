extends Node3D
## Two small bark landings and the banks shaped by the beetles. Coordinates
## match runnels.gd. The caller owns the water, gestures and all game state.

const PAINT := preload("res://features/hollow/glen/rain/landings.gdshader")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const LEFT := -1
const RIGHT := 1
const LIFT := 4.0 / 6.0
const RELEASE_START := 0.57
const HELD_Y := 0.23
const RAFT_X := 1.61
const RAFT_Z := -6.10
const RAFT_HALF := Vector2(0.215, 0.245)

## One indexed surface, with UV2 identifying the material on each piece.
class Batch:
	var tool := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	func vertex(p: Vector3, uv: Vector2, kind: float, tint: Color) -> int:
		tool.set_color(tint)
		tool.set_uv(uv)
		tool.set_uv2(Vector2(kind, 0.0))
		tool.add_vertex(p)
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
		tool.generate_normals()
		return tool.commit()

var _built := false
var _rill: Node3D
var _season := 0
var _time := 0.0
var _levels := [0.0, 0.0]
var _shapes := [0.0, 0.0]
var _poses: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _rafts: Array[Node3D] = []
var _ties: Array[MeshInstance3D] = []
var _shape_nodes: Array[MeshInstance3D] = []
var _shape_mats: Array[ShaderMaterial] = []
var _paint: ShaderMaterial

static func _side(side: int) -> float:
	return -1.0 if side < 0 else 1.0

static func _index(side: int) -> int:
	return 0 if side < 0 else 1

static func _unit(x: float) -> float:
	return clampf(x, 0.0, 1.0) if is_finite(x) else 0.0

static func release(level: float) -> float:
	return smoothstep(RELEASE_START, LIFT, _unit(level))

static func held_centre(side: int) -> Vector3:
	return Vector3(_side(side) * RAFT_X, HELD_Y, RAFT_Z)

static func peg_mark(side: int, slot: int) -> Vector3:
	var z := -5.93 if clampi(slot, 0, 1) == 0 else -6.27
	return Vector3(_side(side) * 1.92, 0.405, z)

static func boat_turn(side: int, level: float) -> Vector3:
	var p := RILL.water_mark(side, level)
	p.x -= _side(side) * 0.08
	p.z = -6.23
	return p

## The bank material grows from this low anchor toward the water.
static func shape_anchor(side: int) -> Vector3:
	return Vector3(-0.50, -0.07, -7.23) if side < 0 else Vector3(1.58, -0.07, -7.23)

static func _shape_curve(side: int, t: float) -> Vector3:
	var u := _unit(t)
	if side < 0:
		return Vector3(-0.50, -0.07, -7.23).bezier_interpolate(Vector3(-0.48, 0.54, -6.92),
			Vector3(-0.61, 0.52, -6.53), Vector3(-0.61, 0.10, -6.24), u)
	return Vector3(1.58, -0.07, -7.23).bezier_interpolate(Vector3(1.58, 0.54, -6.93),
		Vector3(1.54, 0.53, -6.64), Vector3(1.50, 0.14, -6.40), u)

## The tip moves with the same deformation as the bank mesh.
static func shape_tip(side: int, progress: float) -> Vector3:
	return shape_anchor(side).lerp(_shape_curve(side, 1.0), _unit(progress))

## Shared construction for round wood, thread and stones. UVs are local to
## each piece, so grain stays attached when the landing turns.
static func _tube(b: Batch, points: Array[Vector3], radius: float, kind: float, tint: Color, sides := 6) -> void:
	var last := -1
	var length := 0.0
	for i in points.size():
		var p := points[i]
		if i > 0:
			length += p.distance_to(points[i-1])
		var axis := (points[mini(i+1, points.size()-1)] - points[maxi(i-1, 0)]).normalized()
		var u := axis.cross(Vector3.UP).normalized()
		if u.length_squared() < 0.01:
			u = axis.cross(Vector3.RIGHT).normalized()
		var v := axis.cross(u).normalized()
		var start := b.count
		for j in sides:
			var a := TAU * float(j) / float(sides)
			b.vertex(p + (u * cos(a) + v * sin(a)) * radius, Vector2(float(j) / sides, length), kind, tint)
		if last >= 0:
			for j in sides:
				var n := (j + 1) % sides
				b.quad(last+j, start+j, start+n, last+n)
		last = start

static func _slat(b: Batch, x: float, length: float, phase: float, tint: Color) -> void:
	var last := -1
	const SIDES := 8
	for i in 9:
		var t := float(i) / 8.0
		var z := (t - 0.5) * length
		var cx := x + 0.006 * sin(t * PI * 1.7 + phase)
		var cy := 0.008 * sin(t * PI) + 0.003 * sin(t * TAU + phase)
		var w := 0.051 * (0.73 + 0.27 * pow(maxf(0.0, sin(PI*t)), 0.45))
		var start := b.count
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var dx := cos(a) * w
			var y := sin(a) * 0.036
			b.vertex(Vector3(cx+dx, cy+y, z), Vector2(dx, z), 0.0, tint.darkened(0.14 * (1.0-sin(a)) * 0.5))
		if last >= 0:
			for j in SIDES:
				var n := (j + 1) % SIDES
				b.quad(last+j, last+n, start+n, start+j)
		if i == 0 or i == 8:
			var centre := b.vertex(Vector3(cx, cy, z), Vector2.ZERO, 1.0, tint.lightened(0.14))
			var edge := b.count
			for j in SIDES:
				var a := TAU * float(j) / SIDES
				var q := Vector2(cos(a)*w, sin(a)*0.036)
				b.vertex(Vector3(cx+q.x, cy+q.y, z), q, 1.0, tint.lightened(0.12))
			for j in SIDES:
				var n := (j + 1) % SIDES
				if i == 0:
					b.tri(centre, edge+n, edge+j)
				else:
					b.tri(centre, edge+j, edge+n)
		last = start

static func _stump(b: Batch, tint: Color) -> void:
	var last := -1
	const SIDES := 14
	var centre := Vector3(0.0, 0.0, -0.035)
	for i in 5:
		var t := float(i) / 4.0
		var start := b.count
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var r := lerpf(0.087, 0.061, t) * (1.0 + 0.065 * sin(5.0*a+0.4))
			var p := centre + Vector3(cos(a)*r + 0.013*t, lerpf(0.023, 0.138, t), sin(a)*r*0.86)
			b.vertex(p, Vector2(float(j)/SIDES, t*0.115), 0.0, tint)
		if last >= 0:
			for j in SIDES:
				var n := (j + 1) % SIDES
				b.quad(last+j, last+n, start+n, start+j)
		last = start
	var cap_centre := centre + Vector3(0.013, 0.138, 0.0)
	var middle := b.vertex(cap_centre, Vector2.ZERO, 1.0, tint.lightened(0.20))
	var edge := b.count
	for j in SIDES:
		var a := TAU * float(j) / SIDES
		var q := Vector2(cos(a)*0.061, sin(a)*0.061*0.86) * (1.0 + 0.065*sin(5.0*a+0.4))
		b.vertex(cap_centre + Vector3(q.x, 0.0, q.y), q, 1.0, tint.lightened(0.20))
	for j in SIDES:
		b.tri(middle, edge+(j+1)%SIDES, edge+j)

static func _raft_mesh() -> ArrayMesh:
	var b := Batch.new()
	var bark := Color("98613d").srgb_to_linear()
	var rope := Color("c78b62").srgb_to_linear()
	for i in 4:
		_slat(b, (float(i)-1.5)*0.098, 0.47 + 0.017*sin(float(i)*2.3), float(i)*1.7,
			bark.lerp(Color("bc8552").srgb_to_linear(), float(i)*0.10))
	for z: float in [-0.155, 0.155]:
		var bar: Array[Vector3] = []
		for j in 7:
			var t := float(j) / 6.0
			bar.append(Vector3(lerpf(-0.194, 0.194, t), -0.037 - 0.008*sin(PI*t), z))
		_tube(b, bar, 0.019, 0.0, bark.darkened(0.12), 7)
		var wrap: Array[Vector3] = []
		for j in 29:
			var a := TAU * float(j) / 28.0
			wrap.append(Vector3(cos(a)*0.203, sin(a)*0.055, z+0.006*sin(2.0*a)))
		_tube(b, wrap, 0.008, 3.0, rope, 5)
	_stump(b, bark)
	return b.finish()

func _ground(p: Vector2) -> float:
	if is_instance_valid(_rill) and _rill.has_method("surface_height"):
		return float(_rill.call("surface_height", p))
	return 0.10

static func _disc(b: Batch, at: Vector3, rx: float, rz: float, kind: float, tint: Color) -> void:
	var middle := b.vertex(at, Vector2.ZERO, kind, tint)
	var start := b.count
	for j in 12:
		var a := TAU * float(j) / 12.0
		var q := Vector2(cos(a)*rx, sin(a)*rz)
		b.vertex(at + Vector3(q.x, 0.0, q.y), q, kind, tint)
	for j in 12:
		b.tri(middle, start+(j+1)%12, start+j)

func _peg_mesh() -> ArrayMesh:
	var b := Batch.new()
	var wood := Color("895b36").srgb_to_linear()
	var thread := Color("c38863").srgb_to_linear()
	for side: int in [LEFT, RIGHT]:
		for j in 2:
			var mark := peg_mark(side, j)
			var base := _ground(Vector2(mark.x, mark.z)) - 0.045
			var top := maxf(0.445, base + 0.10)
			var pole: Array[Vector3] = []
			for k in 5:
				var t := float(k) / 4.0
				pole.append(Vector3(mark.x + 0.012*sin(PI*t), lerpf(base, top, t), mark.z + 0.009*t))
			_tube(b, pole, 0.022, 0.0, wood, 8)
			_disc(b, pole[-1] + Vector3.UP * 0.001, 0.021, 0.021, 1.0, wood.lightened(0.16))
			var wrap: Array[Vector3] = []
			for k in 21:
				var t := float(k) / 20.0
				var a := TAU * 1.7 * t
				wrap.append(Vector3(mark.x + cos(a)*0.027, 0.392 + 0.021*t, mark.z + sin(a)*0.027 + 0.006))
			_tube(b, wrap, 0.0055, 3.0, thread, 5)
	return b.finish()

static func _tie_mesh() -> ArrayMesh:
	var b := Batch.new()
	var pts: Array[Vector3] = []
	for i in 9:
		var t := float(i) / 8.0
		pts.append(Vector3(0.0, 0.020*sin(PI*t), t))
	_tube(b, pts, 0.006, 3.0, Color("c68760").srgb_to_linear(), 5)
	return b.finish()

static func _shape_width(side: int, t: float) -> float:
	var belly := pow(maxf(0.0, sin(PI*_unit(t))), 0.52)
	return (0.17 if side < 0 else 0.12) * (0.30 + 0.70*belly)

static func _shape_cross(side: int, t: float) -> Vector3:
	var a := _shape_curve(side, maxf(0.0, t-0.001))
	var b := _shape_curve(side, minf(1.0, t+0.001))
	return Vector3(-(b.z-a.z), 0.0, b.x-a.x).normalized()

static func _shape_top(side: int, t: float, u: float) -> Vector3:
	var p := _shape_curve(side, t) + _shape_cross(side, t) * _shape_width(side, t) * u
	p.y -= 0.044 * u * u
	return p

static func _pebble(b: Batch, at: Vector3, size: Vector3, tint: Color, phase: float, kind := 4.0) -> void:
	var last := -1
	for i in 5:
		var phi := 0.005 + (PI-0.010) * float(i) / 4.0
		var start := b.count
		for j in 8:
			var a := TAU * float(j) / 8.0
			var wobble := 1.0 + 0.09*sin(3.0*a + phase + phi)
			var p := at + Vector3(cos(a)*sin(phi)*size.x*wobble, cos(phi)*size.y,
				sin(a)*sin(phi)*size.z*wobble)
			b.vertex(p, Vector2(p.x-at.x, p.z-at.z), kind, tint.darkened(0.14*float(i)/4.0))
		if last >= 0:
			for j in 8:
				var n := (j+1)%8
				b.quad(last+j, last+n, start+n, start+j)
		last = start

static func _shoot(b: Batch, at: Vector3, phase: float, tint: Color) -> void:
	for j in 3:
		var a := phase + float(j)*2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var w := Vector3.UP.cross(d) * 0.0028
		var root := at + d*0.002
		var mid := root + d*0.004 + Vector3.UP*0.010
		var tip := root + d*0.009 + Vector3.UP*(0.017+0.004*sin(a))
		var id := b.vertex(root-w, Vector2.ZERO, 2.0, tint.darkened(0.28))
		b.vertex(root+w, Vector2.ZERO, 2.0, tint.darkened(0.28))
		b.vertex(mid+w*0.5, Vector2.ZERO, 2.0, tint)
		b.vertex(mid-w*0.5, Vector2.ZERO, 2.0, tint)
		b.vertex(tip, Vector2.ZERO, 2.0, tint.lightened(0.08))
		b.quad(id, id+1, id+2, id+3)
		b.tri(id+3, id+2, id+4)

## The bank grows from its landward anchor. All sand, moss and stones share
## the same reversible shader deformation.
func _shape_mesh(side: int) -> ArrayMesh:
	var b := Batch.new()
	var last := -1
	var sand := Color("ba9463").srgb_to_linear()
	var moss := Color("87963d").srgb_to_linear()
	var main := sand if side < 0 else moss
	var kind := 4.0 if side < 0 else 2.0
	for i in 25:
		var t := float(i) / 24.0
		var cross := _shape_cross(side, t)
		var start := b.count
		for j in 9:
			var u := float(j)/4.0 - 1.0
			var p := _shape_top(side, t, u)
			p.y += 0.006*sin(t*19.0+u*4.0)*sin(PI*t)*(1.0-u*u)
			b.vertex(p, Vector2(u, t), kind, main.darkened(0.16*absf(u)))
		if last >= 0:
			for j in 8:
				b.quad(last+j, last+j+1, start+j+1, start+j)
		last = start
		if i == 0 or i == 24:
			# Close both ends into the carved bark, including the submerged tip.
			for j in 8:
				var u0 := float(j)/4.0 - 1.0
				var u1 := float(j+1)/4.0 - 1.0
				var a := _shape_top(side, t, u0)
				var c := _shape_top(side, t, u1)
				var lo_a := a
				var lo_c := c
				lo_a.y = minf(a.y-0.025, _ground(Vector2(a.x, a.z))-0.015)
				lo_c.y = minf(c.y-0.025, _ground(Vector2(c.x, c.z))-0.015)
				var e := b.vertex(a, Vector2.ZERO, kind, main)
				b.vertex(c, Vector2.ZERO, kind, main)
				b.vertex(lo_c, Vector2.ZERO, kind, main.darkened(0.25))
				b.vertex(lo_a, Vector2.ZERO, kind, main.darkened(0.25))
				b.quad(e, e+1, e+2, e+3)
		if i > 0:
			for sign_value: float in [-1.0, 1.0]:
				var p := _shape_top(side, t, sign_value)
				var prev := _shape_top(side, float(i-1)/24.0, sign_value)
				var low_p := p
				var low_prev := prev
				low_p.y = minf(p.y-0.025, _ground(Vector2(p.x, p.z))-0.015)
				low_prev.y = minf(prev.y-0.025, _ground(Vector2(prev.x, prev.z))-0.015)
				var e := b.vertex(prev, Vector2.ZERO, kind, main.darkened(0.12))
				b.vertex(p, Vector2.ZERO, kind, main.darkened(0.12))
				b.vertex(low_p, Vector2.ZERO, kind, main.darkened(0.30))
				b.vertex(low_prev, Vector2.ZERO, kind, main.darkened(0.30))
				b.quad(e, e+1, e+2, e+3)
		if side > 0 and i > 2 and i < 23:
			# A narrow, damp vein leads from the pool over the mossy rim.
			var vein := Color("6d9e72").srgb_to_linear()
			var p := _shape_top(side, t, 0.0) + Vector3.UP*0.008
			var before := _shape_top(side, float(i-1)/24.0, 0.0) + Vector3.UP*0.008
			var n := b.vertex(before-cross*0.012, Vector2.ZERO, 5.0, vein)
			b.vertex(before+cross*0.012, Vector2.ZERO, 5.0, vein)
			b.vertex(p+cross*0.012, Vector2.ZERO, 5.0, vein)
			b.vertex(p-cross*0.012, Vector2.ZERO, 5.0, vein)
			b.quad(n, n+1, n+2, n+3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 48231 if side < 0 else 68913
	for i in 18:
		var t := (float(i)+rng.randf_range(0.15, 0.85))/18.0
		var u := (-1.0 if i%2 == 0 else 1.0) * rng.randf_range(0.65, 0.95)
		var at := _shape_top(side, t, u)
		if side < 0 or i%3 == 0:
			var col := Color("927e65").srgb_to_linear().lerp(Color("c6a67e").srgb_to_linear(), rng.randf())
			_pebble(b, at, Vector3(0.024, 0.019, 0.030)*rng.randf_range(0.65, 1.12), col, t*13.0)
		else:
			_pebble(b, at, Vector3(0.030, 0.023, 0.038), moss, t*13.0, 2.0)
			for j in 3:
				_shoot(b, at+Vector3.UP*0.015, t*19.0+j*2.4, moss.lightened(0.06*j))
	return b.finish()

func _mesh(parent: Node3D, mesh: Mesh, mat: Material, label: String, shadow := true) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = mat
	if not shadow:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item

func _material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = PAINT
	mat.set_shader_parameter(&"season", _season)
	return mat

## Call after the runnels have been set up. Both nodes use the same local
## origin. Passing the rill seats the pegs and bank edges on its actual mesh.
func setup(rill: Node3D = null) -> void:
	if _built:
		return
	_built = true
	_rill = rill
	_paint = _material()
	_mesh(self, _peg_mesh(), _paint, "ShorePegs")
	var raft_mesh := _raft_mesh()
	var tie_mesh := _tie_mesh()
	for i in 2:
		var side := LEFT if i == 0 else RIGHT
		var raft := Node3D.new()
		raft.name = "QuietLanding" if i == 0 else "SwiftLanding"
		add_child(raft)
		_rafts.append(raft)
		_mesh(raft, raft_mesh, _paint, "BarkAndStump")
		for j in 2:
			_ties.append(_mesh(self, tie_mesh, _paint, "Pegtether%d%d" % [i, j], false))
		var mat := _material()
		mat.set_shader_parameter(&"shaping", true)
		mat.set_shader_parameter(&"anchor", shape_anchor(side))
		_shape_mats.append(mat)
		_shape_nodes.append(_mesh(self, _shape_mesh(side), mat, "SandBeach" if i == 0 else "NurseryWick"))
	_update()

func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _paint != null:
		_paint.set_shader_parameter(&"season", _season)
	for mat: ShaderMaterial in _shape_mats:
		mat.set_shader_parameter(&"season", _season)

## Levels match runnels.water_mark(). Shape is independent for each bank.
func present(left_level: float, right_level: float, left_shape: float, right_shape: float) -> void:
	_levels = [_unit(left_level), _unit(right_level)]
	_shapes = [_unit(left_shape), _unit(right_shape)]
	if _built:
		_update()

## The water state is supplied by present(). Only the free rafts drift.
func advance(delta: float, hour := 12.0) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	var day := fposmod(hour, 24.0) if is_finite(hour) else 12.0
	_time += minf(delta, 0.5) * (1.0 + 0.04*cos(day*TAU/24.0))
	if _built:
		_update()

static func _raft_pose(side: int, level: float, time: float) -> Transform3D:
	var d := _side(side)
	var r := release(level)
	var held := held_centre(side)
	var water := RILL.water_mark(side, level).y
	var tremor := smoothstep(RELEASE_START, 0.65, _unit(level)) * (1.0-r)
	var phase := time*1.65 + d*1.8
	held.y = lerpf(HELD_Y, water + 0.012 + 0.005*sin(phase), r) + 0.012*sin(PI*r)
	held.x += d * 0.009 * r * sin(phase*0.71)
	held.z += 0.013 * r * cos(phase*0.83)
	var yaw := d * r * (0.15 + 0.055*sin(phase*0.59))
	var pitch := r * 0.012*cos(phase*0.91)
	var roll := d * (0.022*tremor*sin(phase*2.1) + r*0.015*sin(phase))
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll), held)

func _update() -> void:
	for i in 2:
		var side := LEFT if i == 0 else RIGHT
		var level := float(_levels[i])
		var pose := _raft_pose(side, level, _time)
		_poses[i] = pose
		_rafts[i].transform = pose
		var r := release(level)
		for j in 2:
			var tie := _ties[i*2+j]
			var z := 0.155 if j == 0 else -0.155
			var deck := pose * Vector3(_side(side)*0.185, 0.018, z)
			var peg := peg_mark(side, j)
			var end := peg.lerp(deck + Vector3.UP*0.012, smoothstep(0.08, 0.92, r))
			end.y += 0.078*sin(PI*r)
			var d := end-deck
			var length := d.length()
			tie.visible = r < 0.985 and length > 0.001
			if length > 0.001:
				var zaxis := d/length
				var xaxis := Vector3.UP.cross(zaxis).normalized()
				if xaxis.length_squared() < 0.01:
					xaxis = Vector3.RIGHT
				var yaxis := zaxis.cross(xaxis).normalized()
				tie.transform = Transform3D(Basis(xaxis, yaxis, zaxis).scaled_local(Vector3(1, 1, length)), deck)
		_shape_mats[i].set_shader_parameter(&"growth", _shapes[i])
		_shape_nodes[i].visible = float(_shapes[i]) > 0.001

func landing_pose(side: int) -> Transform3D:
	return _poses[_index(side)]

## The approach lies in the water, the step on the inner edge of the deck,
## and the stump on the cut top. These follow the floating frame exactly.
func frog_approach(side: int) -> Vector3:
	var p := landing_pose(side) * Vector3(-_side(side)*0.34, 0.0, 0.02)
	p.y = RILL.water_mark(side, float(_levels[_index(side)])).y
	return p

func frog_step(side: int) -> Vector3:
	return landing_pose(side) * Vector3(-_side(side)*0.155, 0.050, 0.025)

func frog_stump(side: int) -> Vector3:
	return landing_pose(side) * Vector3(0.013, 0.140, -0.035)

## Beetles approach opposite edges of the growing bank. Their marks stay on
## the sampled bark or on the visible top of the shaped material.
func helper_pose(side: int, slot: int, progress: float) -> Transform3D:
	var g := _unit(progress)
	var t := 0.28 if clampi(slot, 0, 1) == 0 else 0.68
	var u := -0.82 if clampi(slot, 0, 1) == 0 else 0.82
	var full := _shape_top(side, t, u)
	var p := shape_anchor(side).lerp(full, g)
	p.y = maxf(p.y, _ground(Vector2(p.x, p.z)) + 0.018)
	var aim := shape_tip(side, g) - p
	aim.y = 0.0
	if aim.length_squared() < 0.00001:
		aim = Vector3.BACK
	return Transform3D(Basis.looking_at(aim.normalized(), Vector3.UP), p)
