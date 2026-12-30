extends Node3D
## Low moss and primroses along the rain hollow. Mount at the rill origin and
## call setup after the rill has been built. All coordinates are rill-local.

const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const M := preload("res://features/hollow/glen/rain/shape.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const PAINT := preload("res://features/hollow/glen/rain/velvet.gdshader")
const BUDGET := 115000
const MOSS_BASE := Color("687b36")
const MOSS_TIP := Color("acb650")
const MOSS_EDGE := Color("788b3e")
const STEM := Color("879344")
const LEAF := Color("748d40")
const GOLD := Color("efbf48")
const PETALS := [Color("fff0d6"), Color("eaa3b8"), Color("a58acb")]

## Colour alpha records the tissue type, and UV2.x is a rooted wind weight.
class Batch:
	var tool := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(0)

	func vertex(p: Vector3, uv: Vector2, tint: Color, tissue: float, wind: float) -> int:
		var c := tint.srgb_to_linear()
		tool.set_color(Color(c.r, c.g, c.b, tissue))
		tool.set_uv(uv)
		tool.set_uv2(Vector2(wind, 0.0))
		tool.add_vertex(p)
		count += 1
		return count - 1

	func tri(a: int, b: int, c: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, c)
		tri(a, c, d)

	func finish() -> ArrayMesh:
		tool.generate_normals()
		return tool.commit()

static var _lines: Array[PackedVector3Array] = []
static var _prototypes: Array[ArrayMesh] = []
var _rill: Node3D
var _mat: ShaderMaterial
var _pads: Array[Dictionary] = []
var _plants: Array[Dictionary] = []
var _triangles := 0
var _reserved := 0
var _costs: Array[int] = []
var _draws := 0
var _season := 0
var _built := false

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

static func _lines_ready() -> void:
	if not _lines.is_empty():
		return
	for side: int in [0, -1, 1]:
		var line := PackedVector3Array()
		for i in 29:
			var t := float(i) / 28.0
			line.append(RILL.source_point(t) if side == 0 else RILL.channel_point(side, t))
		_lines.append(line)

## Signed horizontal clearance from the maximum wet footprint. The lip can
## carry moss close to the water, but no root is placed on a water ribbon.
static func water_gap(p: Vector2) -> float:
	_lines_ready()
	var gap := INF
	for side in [-1, 1]:
		var centre := Vector2(float(side) * RILL.POOL_X, RILL.POOL_Z)
		var q := (p - centre) / RILL.POOL_RADIUS
		var a := atan2(q.y, q.x)
		var rim := 1.0 + 0.035 * sin(3.0 * a + float(side)) + 0.022 * cos(5.0 * a)
		gap = minf(gap, (q.length() - rim * 1.025) * RILL.POOL_RADIUS.x)
	for k in 3:
		var line := _lines[k]
		for i in line.size() - 1:
			# Only the nearby portion of each monotonic channel can be the
			# closest edge at the clearances used for planting.
			if p.y < minf(line[i].z, line[i + 1].z) - 0.85 or p.y > maxf(line[i].z, line[i + 1].z) + 0.85:
				continue
			var a := _xz(line[i])
			var d := _xz(line[i + 1]) - a
			var u := clampf((p - a).dot(d) / maxf(d.length_squared(), 0.000001), 0.0, 1.0)
			var t := (float(i) + u) / float(line.size() - 1)
			var w := lerpf(0.26, 0.125, smoothstep(0.0, 1.0, t)) if k == 0 else RILL.half_width(t)
			gap = minf(gap, p.distance_to(a + d * u) - w)
	return gap

## Protect the walk, the cup, stone, bowl, wick, and the two landing marks.
## The low vegetation is visual only and adds no collision or input targets.
static func clear_of_actions(p: Vector2, radius: float) -> bool:
	if not p.is_finite() or not is_finite(radius) or radius < 0.0:
		return false
	for i in M.AROUND.size():
		var a: Vector2 = M.AROUND[i - 1]
		var b: Vector2 = M.AROUND[i]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(q) < M.BODY + radius * 0.78:
			return false
	for mark: Vector3 in [Vector3(0, 0, -3.73), Vector3(0.407, 0, 0.187),
		Vector3(0, 0, 0.55), Vector3(0, 0, -1.98), Vector3(-0.57, 0, -1.98),
		Vector3(-1.61, 0, -6.10), Vector3(1.61, 0, -6.10)]:
		var r := 0.44 if is_equal_approx(mark.z, -3.73) or is_equal_approx(mark.z, -1.98) else 0.30
		if p.distance_to(_xz(mark)) < r + radius * 0.8:
			return false
	return true

func _height(p: Vector2) -> float:
	var h := float(_rill.call("surface_height", p))
	if h < 0.07:
		var world := M.PLACE + p
		var floor := MAP.turf_height(world) - M.ORIGIN.y
		h = maxf(h, floor)
	return h

func _frame(p: Vector2, y: float, turn: float, size: float, tilt: float) -> Transform3D:
	var e := 0.035
	var dx := (_height(p + Vector2(e, 0)) - _height(p - Vector2(e, 0))) / (2.0 * e)
	var dz := (_height(p + Vector2(0, e)) - _height(p - Vector2(0, e))) / (2.0 * e)
	var up := Vector3(-clampf(dx, -1.3, 1.3) * tilt, 1.0, -clampf(dz, -1.3, 1.3) * tilt).normalized()
	var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, turn)
	return Transform3D(basis.scaled_local(Vector3.ONE * size), Vector3(p.x, y, p.y))

## Tubes are short and tapered. They share their surface with their leaves.
static func _tube(b: Batch, path: Array, radii: Array, tint: Color, kind: float, wind: float, sides := 4) -> void:
	var last := -1
	for i in path.size():
		var t := float(i) / float(path.size() - 1)
		var axis: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var x := axis.cross(Vector3.UP).normalized()
		if x.length_squared() < 0.1:
			x = axis.cross(Vector3.RIGHT).normalized()
		var z := axis.cross(x).normalized()
		var first := b.count
		for j in sides:
			var a := TAU * float(j) / float(sides)
			b.vertex(path[i] + (x * cos(a) + z * sin(a)) * float(radii[i]),
				Vector2(float(j) / sides, t), tint, kind, wind * t)
		if last >= 0:
			for j in sides:
				var k := (j + 1) % sides
				b.quad(last + j, last + k, first + k, first + j)
		last = first

## A folded little moss leaf, curled upward at its tip.
static func _leaf(b: Batch, root: Vector3, reach: Vector3, width: float, tint: Color, wind: float) -> void:
	var side := Vector3.UP.cross(reach).normalized()
	var last := -1
	for i in 4:
		var t := float(i) / 3.0
		var w := width * maxf(0.03, sin(PI * t))
		var mid := root + reach * t + Vector3.UP * (width * 0.5 * sin(PI * t))
		var first := b.count
		for j in 3:
			var u := float(j - 1)
			b.vertex(mid + side * (w * u) - Vector3.UP * (absf(u) * w * 0.28),
				Vector2(u, t), tint.lerp(MOSS_TIP, t * 0.16), 0.58, wind * (0.4 + 0.6 * t))
		if last >= 0:
			for j in 2:
				b.quad(last + j, first + j, first + j + 1, last + j + 1)
		last = first

static func _tuft(variant: int) -> ArrayMesh:
	var b := Batch.new()
	for i in 5:
		var a := float(i) * 2.39996 + float(variant) * 0.83
		var d := Vector3(cos(a), 0, sin(a))
		var root := d * (0.008 + float(i) * 0.006) - Vector3.UP * 0.008
		var h := 0.043 + 0.016 * (0.5 + 0.5 * sin(a * 1.7 + variant))
		var path := [root, root + d * 0.004 + Vector3.UP * (h * 0.43),
			root + d * 0.011 + Vector3.UP * (h * 0.86),
			root + d * 0.012 + Vector3.UP * h,
			root + d * 0.006 + Vector3.UP * (h * 0.97)]
		_tube(b, path, [0.0017, 0.0016, 0.0012, 0.0009, 0.00025],
			MOSS_EDGE.lerp(MOSS_TIP, 0.43), 0.35, 0.55, 3)
		var side := Vector3(-sin(a), 0, cos(a))
		for sign_value: float in [-1.0, 1.0]:
			_leaf(b, path[1], (d * 0.003 + side * sign_value * 0.008) + Vector3.UP * 0.012,
				0.0028, MOSS_EDGE.lerp(MOSS_TIP, 0.48), 0.65)
	return b.finish()

static func _petal(b: Batch, head: Vector3, face: Vector3, radial: Vector3, tint: Color) -> void:
	var side := face.cross(radial).normalized()
	var last := -1
	for i in 6:
		var t := float(i) / 5.0
		var w := 0.014 * pow(maxf(0.002, sin(PI * (0.015 + 0.89 * t))), 0.58)
		var first := b.count
		for j in 5:
			var u := float(j) * 0.5 - 1.0
			var lip := pow(t, 7.0) * (0.0035 * u * u + 0.001 * exp(-u * u * 24.0))
			var p := head + radial * (0.003 + 0.033 * t - lip) + side * (u * w)
			p += face * (0.010 * t * t + 0.0025 * u * u * t)
			b.vertex(p, Vector2(u, t), Color("e2bc84").lerp(tint, 0.20 + 0.77 * t), 0.76, 0.88)
		if last >= 0:
			for j in 4:
				b.quad(last + j, first + j, first + j + 1, last + j + 1)
		last = first

static func _pollen(b: Batch, centre: Vector3, face: Vector3, radius: float, tint: Color) -> void:
	var x := face.cross(Vector3.RIGHT).normalized()
	var z := face.cross(x).normalized()
	var last := -1
	for row in 4:
		var t := float(row) / 3.0
		var r := radius * maxf(0.025, sin(PI * t))
		var first := b.count
		for j in 6:
			var a := TAU * float(j) / 6.0
			b.vertex(centre + face * ((2.0 * t - 1.0) * radius) + (x * cos(a) + z * sin(a)) * r,
				Vector2(float(j) / 6.0, t), tint, 0.97, 0.88)
		if last >= 0:
			for j in 6:
				var k := (j + 1) % 6
				b.quad(last + j, last + k, first + k, first + j)
		last = first

static func _flower(kind: int) -> ArrayMesh:
	var b := Batch.new()
	var head := Vector3(0.012, 0.125 + float(kind) * 0.009, 0.009)
	var face := Vector3(0.12, 0.81, 0.56).normalized()
	var x := face.cross(Vector3.RIGHT).normalized()
	var z := face.cross(x).normalized()
	_tube(b, [Vector3(0, -0.016, 0), Vector3(-0.004, 0.047, 0.002), head],
		[0.0033, 0.0026, 0.0018], STEM, 0.35, 0.65, 5)
	for i in 3:
		var a := float(i) * 2.39996 + float(kind) * 0.8
		_leaf(b, Vector3(0, -0.008, 0), Vector3(cos(a) * 0.050, 0.024, sin(a) * 0.050),
			0.013, LEAF, 0.32)
	for j in 5:
		var a := TAU * float(j) / 5.0 + float(kind) * 0.42
		_petal(b, head, face, x * cos(a) + z * sin(a), PETALS[kind])
	_pollen(b, head + face * 0.003, face, 0.007, GOLD)
	for j in 4:
		var a := TAU * float(j) / 4.0 + 0.4
		var p := head + face * 0.010 + (x * cos(a) + z * sin(a)) * 0.004
		_tube(b, [head + face * 0.002, p], [0.0010, 0.0007], GOLD, 0.97, 0.88, 3)
		_pollen(b, p, face, 0.0024, Color("ffda76"))
	return b.finish()

static func _models() -> void:
	if not _prototypes.is_empty():
		return
	_prototypes.append(_tuft(0))
	_prototypes.append(_tuft(1))
	for kind in 3:
		_prototypes.append(_flower(kind))

static func _tri_count(mesh: ArrayMesh) -> int:
	var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	return int(indices.size() / 3.0)

## The pads conform to the sampled bark and soil at every vertex, letting their
## scalloped edges disappear into the slope rather than hovering over it.
func _pad(b: Batch, p: Vector2, axis: Vector2, along: float, across: float, height: float, phase: float) -> void:
	var side := Vector2(-axis.y, axis.x)
	var centre := b.vertex(Vector3(p.x, _height(p) + height, p.y), p, MOSS_TIP.lerp(MOSS_EDGE, 0.52), 0.10, 0.0)
	var last := -1
	const SIDES := 12
	for ring in 4:
		var r: float = [0.25, 0.52, 0.78, 1.0][ring]
		var first := b.count
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var wobble := 1.0 + 0.11 * sin(a * 3.0 + phase) + 0.07 * cos(a * 5.0 - phase)
			var q := p + (axis * (cos(a) * along) + side * (sin(a) * across)) * r * wobble
			# Keep the fringe off the wet surface, even on a sharply curved bank.
			for step in 3:
				if water_gap(q) >= 0.008 and clear_of_actions(q, 0.0):
					break
				q = q.lerp(p, 0.46)
			var dome := pow(maxf(0.0, 1.0 - r * r), 0.70)
			var y := _height(q) + height * dome - 0.009 * smoothstep(0.76, 1.0, r)
			var tint := MOSS_EDGE.lerp(MOSS_TIP, 0.22 + 0.36 * dome + 0.08 * sin(a * 2.0 + phase))
			b.vertex(Vector3(q.x, y, q.y), q, tint, 0.10, 0.0)
		if last < 0:
			for j in SIDES:
				b.tri(centre, first + (j + 1) % SIDES, first + j)
		else:
			for j in SIDES:
				var k := (j + 1) % SIDES
				b.quad(last + j, last + k, first + k, first + j)
		last = first
	_pads.append({"point": p, "axis": axis, "along": along, "across": across, "height": height})

func _plant(groups: Array, p: Vector2, kind: int, size: float, turn: float, y: float, tilt: float) -> void:
	if _reserved + _costs[kind] > BUDGET:
		return
	var radius := 0.042 * size if kind < 2 else 0.105 * size
	if water_gap(p) < (0.012 if kind < 2 else 0.040) or not clear_of_actions(p, radius):
		return
	for prior: Dictionary in _plants:
		var separation := 0.033 if kind < 2 and int(prior.kind) < 2 else 0.070
		if p.distance_to(prior.point) < separation * (size + float(prior.size)) * 0.5:
			return
	var frame := _frame(p, y, turn, size, tilt)
	groups[kind].append(frame)
	_plants.append({"point": p, "kind": kind, "size": size, "frame": frame})
	_reserved += _costs[kind]

func _colony(b: Batch, groups: Array, p: Vector2, axis: Vector2, rng: RandomNumberGenerator) -> void:
	const PAD_TRIANGLES := 84
	if _reserved + PAD_TRIANGLES > BUDGET:
		return
	if water_gap(p) < 0.035 or not clear_of_actions(p, 0.08):
		return
	for prior: Dictionary in _pads:
		if p.distance_to(prior.point) < 0.105:
			return
	var along := rng.randf_range(0.105, 0.195)
	var across := minf(rng.randf_range(0.050, 0.085), water_gap(p) * 0.76)
	var height := rng.randf_range(0.028, 0.053)
	_pad(b, p, axis, along, across, height, rng.randf_range(0.0, TAU))
	_reserved += PAD_TRIANGLES
	var side := Vector2(-axis.y, axis.x)
	for j in rng.randi_range(2, 3):
		var u := rng.randf_range(-0.74, 0.74)
		var v := rng.randf_range(-0.55, 0.55)
		var q := p + axis * (u * along) + side * (v * across)
		var lift := height * pow(maxf(0.0, 1.0 - u * u - v * v), 0.70)
		_plant(groups, q, rng.randi_range(0, 1), rng.randf_range(0.75, 1.22), rng.randf_range(0.0, TAU),
			_height(q) + lift - 0.010, 0.32)

func _flowers(groups: Array, centre: Vector2, kind: int, rng: RandomNumberGenerator) -> void:
	var turn := atan2(-centre.x, -3.7 - centre.y)
	var count := rng.randi_range(2, 3)
	for j in count:
		var a := float(j) * 2.39996 + rng.randf_range(-0.35, 0.35)
		var p := centre + Vector2(cos(a), sin(a)) * (0.030 + 0.058 * float(j))
		_plant(groups, p, kind + 2, rng.randf_range(0.78, 1.13), turn + rng.randf_range(-0.9, 0.9),
			_height(p) - 0.003, 0.10)

func _layout() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2289167
	var pads := Batch.new()
	var groups: Array = [[], [], [], [], []]
	for side: int in [-1, 1]:
		for i in 16:
			var t := lerpf(0.09, 0.92, (float(i) + rng.randf_range(0.08, 0.92)) / 16.0)
			var c := _xz(RILL.channel_point(side, t))
			var a := _xz(RILL.channel_point(side, maxf(0.0, t - 0.001)))
			var d := _xz(RILL.channel_point(side, minf(1.0, t + 0.001)))
			var along := (d - a).normalized()
			var across := Vector2(-along.y, along.x)
			for bank: float in [-1.0, 1.0]:
				var p := c + across * bank * (RILL.half_width(t) + rng.randf_range(0.084, 0.17))
				_colony(pads, groups, p, along, rng)
				if rng.randf() < 0.69:
					var outer := c + across * bank * (RILL.half_width(t) + rng.randf_range(0.22, 0.39))
					_colony(pads, groups, outer, along, rng)
					if i in [2, 6, 10, 14] and bank * float(side) > 0.0:
						_flowers(groups, outer, (int(float(i) / 2.0) + int(side > 0)) % 2, rng)
		var pool := Vector2(float(side) * RILL.POOL_X, RILL.POOL_Z)
		for i in 23:
			var a := TAU * (float(i) + rng.randf_range(-0.27, 0.27)) / 23.0
			var radial := Vector2(cos(a), sin(a))
			var tangent := Vector2(-radial.y, radial.x)
			var p := pool + radial * RILL.POOL_RADIUS * rng.randf_range(1.08, 1.32)
			_colony(pads, groups, p, tangent, rng)
			if i in [1, 5, 11, 17, 20]:
				_flowers(groups, p + radial * 0.055, 2 if i == 11 else (i + int(side > 0)) % 2, rng)
	# A few scalloped cushions bridge the bark into the nearby soil, in broken
	# groups instead of a continuous ring around the hollow.
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.65, -1.42, -2.38, -3.18, -4.63, -5.29, -6.55, -7.18]:
			for j in 2:
				var p := Vector2(side * rng.randf_range(1.82, 2.26), z + rng.randf_range(-0.13, 0.13))
				_colony(pads, groups, p, Vector2(0.15 * side, 1).normalized(), rng)
	if pads.count > 0:
		var mesh := pads.finish()
		_triangles += _tri_count(mesh)
		var draw := MeshInstance3D.new()
		draw.name = "ScallopedVelvet"
		draw.mesh = mesh
		draw.material_override = _mat
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(draw)
		_draws += 1
	for kind in 5:
		if groups[kind].is_empty():
			continue
		var mesh := _prototypes[kind]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = groups[kind].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, groups[kind][i])
		var draw := MultiMeshInstance3D.new()
		draw.name = ["CurledMoss", "MossShoots", "IvoryCups", "BlushCups", "VioletCups"][kind]
		draw.multimesh = batch
		draw.material_override = _mat
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(draw)
		_draws += 1
		_triangles += _tri_count(mesh) * batch.instance_count

## Idempotent. The caller mounts this node at the same origin as the rill.
func setup(rill: Node3D) -> void:
	if _built or not is_instance_valid(rill) or not rill.has_method("surface_height"):
		return
	_rill = rill
	_models()
	for mesh: ArrayMesh in _prototypes:
		_costs.append(_tri_count(mesh))
	_mat = ShaderMaterial.new()
	_mat.shader = PAINT
	_mat.set_shader_parameter(&"season", _season)
	_layout()
	_built = true

func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _mat != null:
		_mat.set_shader_parameter(&"season", _season)

func sites() -> Dictionary:
	return {"pads": _pads.duplicate(true), "plants": _plants.duplicate(true)}

func stats() -> Dictionary:
	return {"pads": _pads.size(), "plants": _plants.size(), "triangles": _triangles, "draws": _draws}
