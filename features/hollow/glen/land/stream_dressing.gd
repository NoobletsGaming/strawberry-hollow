extends RefCounted
## Ground-following shore art. The stream, collision and walk map are unchanged.
## Build once at the glen origin. No frame work is required.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const SHORE := preload("res://features/hollow/glen/land/shore_dressing.gdshader")
const LEAF := preload("res://features/hollow/glen/land/reach_leaf.gdshader")
const Z0 := -47.4
const Z1 := -25.5
const DOCK_Z := -32.4
## Different shoals on either bank. Values are centre, spread and depth.
const WEST_SHOALS := [Vector3(-46.0, 0.75, 0.10), Vector3(-42.1, 1.18, 0.14),
	Vector3(-38.5, 0.55, 0.07), Vector3(-34.8, 0.91, 0.13),
	Vector3(-30.7, 0.70, 0.10), Vector3(-26.7, 0.56, 0.12)]
const EAST_SHOALS := [Vector3(-45.0, 0.96, 0.12), Vector3(-40.3, 0.65, 0.11),
	Vector3(-35.2, 1.03, 0.14), Vector3(-27.2, 0.87, 0.12)]
## Centres of the larger gravel and moss beds. The spaces between them stay open.
const WEST_BEDS := [Vector3(-46.1, 0.45, 0.68), Vector3(-43.9, 0.78, 1.0),
	Vector3(-41.3, 0.50, 0.72), Vector3(-38.95, 0.43, 0.58),
	Vector3(-35.1, 0.88, 1.0), Vector3(-33.5, 0.46, 0.58), Vector3(-27.4, 0.74, 0.90)]
const EAST_BEDS := [Vector3(-45.1, 0.78, 0.90), Vector3(-42.1, 0.53, 0.62),
	Vector3(-39.4, 0.74, 0.87), Vector3(-34.6, 0.52, 0.78), Vector3(-27.0, 0.74, 0.90)]

var _phase := 0
var _group: Node3D
var _bank_out: SCULPT.Surface
var _sculpt: SCULPT
var _season := 0
var _applied_season := -1

static func _rand(n: float) -> float:
	return fposmod(sin(n * 12.9898 + 7.31) * 43758.5453, 1.0)

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## The +Z bow follows the downstream tangent. Both frames are route-local.
static func dock_pose() -> Transform3D:
	var z := DOCK_Z
	var x := MAP.stream_x(z) + 0.27 * MAP.stream_width(z)
	var dx := (MAP.stream_x(z + 0.1) - MAP.stream_x(z - 0.1)) / 0.2
	var slope := Basis(Quaternion(Vector3.UP, Vector3(0, 1, 0.012).normalized()))
	return Transform3D(slope * Basis(Vector3.UP, atan(dx)), Vector3(x, MAP.water_y(z), z))

static func dock_stance() -> Transform3D:
	var z := DOCK_Z + 0.45
	var p := Vector2(MAP.stream_x(z) + MAP.stream_width(z) + 1.03, z)
	var bow := dock_pose() * Vector3(0, 0, 0.92)
	var d := (_xz(bow) - p).normalized()
	return Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), MAP.position_on(p))

## The exposed collar runs from under the water to the existing moss.
static func _limits(z: float, side: float) -> Vector2:
	var w := MAP.stream_width(z)
	return Vector2(w - 0.25 + 0.025 * sin(3.1 * z + side * 1.7),
		w + 1.64 + 0.11 * sin(1.7 * z - side))

static func _fade(z: float) -> float:
	var fade := smoothstep(Z0, Z0 + 0.40, z) * (1.0 - smoothstep(Z1 - 0.40, Z1, z))
	for bridge: float in MAP.BRIDGE_Z:
		# The substrate continues beneath a landing, without a cut across the bank.
		fade *= lerpf(0.78, 1.0, smoothstep(0.15, 1.90, absf(z - bridge)))
	return fade

static func _shoal(z: float, side: float) -> float:
	var result := 0.0
	for site: Vector3 in (WEST_SHOALS if side < 0.0 else EAST_SHOALS):
		var d := (z - site.x) / site.y
		result += site.z * exp(-d * d)
	# The raft has a clean, stable waterline at its cradle.
	if side > 0.0:
		result *= smoothstep(1.10, 2.10, absf(z - DOCK_Z))
	return minf(result, 0.15)

## Match the rendered sheet at the west end of the bank as well as the stream.
static func _base_y(p: Vector2) -> float:
	return MAP.turf_height(p)

## Pack the underlying turf normal into UV2. At the seam the shader uses
## this normal, then blends to the sculpted bank's own normal.
static func _base_normal(p: Vector2) -> Vector2:
	var e := 0.13
	var n := Vector3(_base_y(p - Vector2(e, 0)) - _base_y(p + Vector2(e, 0)), 2.0 * e,
		_base_y(p - Vector2(0, e)) - _base_y(p + Vector2(0, e))).normalized()
	return Vector2(n.x, n.z)

static func _raw_y(p: Vector2, side: float, base := INF, high := INF) -> float:
	var z := p.y
	if not is_finite(base):
		base = _base_y(p)
	var limits := _limits(z, side)
	var across := absf(p.x - MAP.stream_x(z))
	var t := clampf((across - limits.x) / (limits.y - limits.x), 0.0, 1.0)
	var w := MAP.stream_width(z)
	var shoal := _shoal(z, side)
	# The bank retreats around short pockets of soil and advances at mossy
	# shoulders. This changes the visual shore only, never the walking map.
	var bend := 0.056 * sin(1.87 * z + side * 1.4) + 0.028 * sin(4.6 * z - side * 0.7)
	# Keep the lowest bends wet where a shoal leans toward the channel.
	bend += .17*shoal*smoothstep(.01,.08,-bend)
	var shoulder := 0.040 * sin(2.6 * z + side * 2.1)
	if not is_finite(high):
		var top := Vector2(MAP.stream_x(z) + side * (w + 0.62), z)
		high = _base_y(top)
	var profile := lerpf(MAP.water_y(z) - 0.18, high + 0.025,
		smoothstep(w - 0.25 - shoal + bend, w + 0.62 - shoal * 0.35 + bend * 0.7 + shoulder, across))
	profile += sin(PI * t) * sin(PI * t) * (0.010 * sin(2.1 * z + side) + 0.006 * cos(5.7 * z))
	# Return to the original ground before the centre of a walking capsule.
	profile = lerpf(profile, minf(profile, base + 0.018), smoothstep(w + 0.36, w + 0.66, across))
	var blend := smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.72, 1.0, t)) * _fade(z)
	return lerpf(base - 0.075, profile, blend)

## The same trail wear value used by the original terrain shader.
static func _wear(p: Vector2) -> float:
	# Away from a crossing the nearest path and plots are beyond the wear radius.
	if p.x >= 80.0 and p.x <= 85.9:
		var crossing := false
		for bridge: float in MAP.BRIDGE_Z:
			crossing = crossing or absf(p.y - bridge) <= 1.30
		if not crossing:
			return 0.0
	var distance := MAP.trail_distance(p)
	var wear := 1.0 - smoothstep(0.24, 0.98, distance + 0.08 * sin(p.x * 3.1 + p.y * 2.7))
	for plot: Vector2 in MAP.PLOTS:
		var q := (p - plot) / Vector2(1.55, 1.40)
		wear = maxf(wear, (1.0 - smoothstep(0.65, 1.12, q.length())) * 0.68)
	return wear

## Visual surface at a point. The dressing never changes the walk height.
static func _ground_y(p: Vector2) -> float:
	var base := _base_y(p)
	var side := 1.0 if p.x >= MAP.stream_x(p.y) else -1.0
	var limits := _limits(p.y, side)
	var across := absf(p.x - MAP.stream_x(p.y))
	if p.y < Z0 or p.y > Z1 or across < limits.x or across > limits.y:
		return base
	return maxf(base, _raw_y(p, side, base))

static func _free(z: float, side: float, margin: float) -> bool:
	if z < Z0 + margin or z > Z1 - margin:
		return false
	for bridge: float in MAP.BRIDGE_Z:
		if absf(z - bridge) < 1.15 + margin:
			return false
	return side < 0.0 or absf(z - DOCK_Z) > 1.25 + margin

static func _shore_mat(kind: int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHORE
	mat.set_shader_parameter("surface_kind", kind)
	return mat

static func _shader(code: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = code
	return mat

static func _mesh(parent: Node3D, mesh: Mesh, label: String) -> void:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

static func build(parent: Node3D) -> Node3D:
	var group := Node3D.new()
	group.name = "StreamBanks"
	parent.add_child(group)
	var bank := SCULPT.Surface.new()
	var shine := SCULPT.Surface.new()
	var s := SCULPT.new()
	_bank(bank)
	_wet_lines(shine)
	_dress(s)
	_dock(s)
	_mesh(group, bank.finish(_shore_mat(0)), "LoamAndMoss")
	_mesh(group, shine.finish(_shore_mat(3)), "WetEdges")
	_finish_dress(group, s)
	return group

## Incremental alternative for the existing Reach construction queue.
## Call until true. Subsequent calls do nothing.
func prepare(parent: Node3D) -> bool:
	if _phase >= 6:
		return true
	match _phase:
		0:
			_group = Node3D.new()
			_group.name = "StreamBanks"
			parent.add_child(_group)
			_bank_out = SCULPT.Surface.new()
			_sculpt = SCULPT.new()
			_bank(_bank_out, -1.0)
		1:
			_bank(_bank_out, 1.0)
			_mesh(_group, _bank_out.finish(_shore_mat(0)), "LoamAndMoss")
			_bank_out = null
		2:
			var shine := SCULPT.Surface.new()
			_wet_lines(shine)
			_mesh(_group, shine.finish(_shore_mat(3)), "WetEdges")
		3:
			_dress(_sculpt, -1.0)
		4:
			_dress(_sculpt, 1.0)
		5:
			_dock(_sculpt)
			_finish_dress(_group, _sculpt)
			_sculpt = null
			_applied_season = -1
			set_season(_season)
	_phase += 1
	return _phase >= 6

## Match the surrounding terrain when the caller changes season.
func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _group == null or _applied_season == _season:
		return
	for node: Node in _group.get_children():
		if node is MeshInstance3D:
			var mat: Material = node.mesh.surface_get_material(0)
			if mat is ShaderMaterial and mat.shader == SHORE:
				mat.set_shader_parameter("season_tint", GROUND.SEASONS[_season])
	_applied_season = _season

static func _finish_dress(group: Node3D, s: SCULPT) -> void:
	if s.stone.count > 0:
		_mesh(group, s.stone.finish(_shore_mat(1)), "EmbeddedStone")
	if s.moss.count > 0:
		_mesh(group, s.moss.finish(_shore_mat(2)), "MossFringes")
	if s.wood.count > 0:
		_mesh(group, s.wood.finish(_shore_mat(4)), "RootFingersAndCradle")
	if s.foliage.count > 0:
		_mesh(group, s.foliage.finish(_shader(LEAF)), "HangingHearts")
	if s.herbs.count > 0:
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo = true
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint.roughness = 0.77
		_mesh(group, s.herbs.finish(paint), "ShortFringesAndBindings")

static func _bank(out: SCULPT.Surface, only_side := 0.0) -> void:
	var count := 120
	var across := 15
	for side: float in [-1.0, 1.0]:
		if only_side != 0.0 and side != only_side:
			continue
		# Sample the base once. Neighbouring grid points supply seam normals.
		var base_grid := PackedVector3Array()
		var tops := PackedFloat32Array()
		for i in count + 1:
			var z := lerpf(Z0, Z1, float(i) / count)
			var limits := _limits(z, side)
			tops.append(_base_y(Vector2(MAP.stream_x(z) + side * (MAP.stream_width(z) + 0.62), z)))
			for j in across:
				var t := pow(float(j) / (across - 1), 1.28)
				var p := Vector2(MAP.stream_x(z) + side * lerpf(limits.x, limits.y, t), z)
				base_grid.append(Vector3(p.x, _base_y(p), p.y))
		var last := -1
		for i in count + 1:
			var z := lerpf(Z0, Z1, float(i) / count)
			var limits := _limits(z, side)
			var start := out.count
			for j in across:
				var t := pow(float(j) / (across - 1), 1.28)
				var p := Vector2(MAP.stream_x(z) + side * lerpf(limits.x, limits.y, t), z)
				var base := base_grid[i * across + j].y
				var y := _raw_y(p, side, base, tops[i])
				var h := y - MAP.water_y(z)
				var tint := Color(1.0, 1.0, 1.0, _wear(p))
				var dx := base_grid[i * across + mini(j + 1, across - 1)] - base_grid[i * across + maxi(j - 1, 0)]
				var dz := base_grid[mini(i + 1, count) * across + j] - base_grid[maxi(i - 1, 0) * across + j]
				var normal := dz.cross(dx).normalized()
				if normal.y < 0.0:
					normal = -normal
				out.tool.set_uv2(Vector2(normal.x, normal.z))
				out.vertex(Vector3(p.x, y, p.y), Vector2(h, y - base), tint)
			if last >= 0:
				for j in across - 1:
					# The two banks have opposite winding.
					if side > 0.0:
						out.quad(last + j, start + j, start + j + 1, last + j + 1)
					else:
						out.quad(last + j + 1, start + j + 1, start + j, last + j)
			last = start
		var beds: Array = WEST_BEDS if side < 0.0 else EAST_BEDS
		for i in beds.size():
			var bed: Vector3 = beds[i]
			if not _free(bed.x, side, 0.85):
				continue
			var seed := float(i) * 3.7 + side * 29.0
			var q := Vector2(MAP.stream_x(bed.x) + side * (MAP.stream_width(bed.x) + 0.20), bed.x)
			_substrate(out, q, Vector2(0.19 + 0.10 * bed.z, bed.y * 0.76), seed, bed.z)

## A low, irregular gravel shelf merges into the shore at each bed.
static func _substrate(out: SCULPT.Surface, p: Vector2, size: Vector2, seed: float, weight: float) -> void:
	var last := -1
	for i in 6:
		var r := 0.001 + 0.999 * float(i) / 5.0
		var start := out.count
		for j in 12:
			var a := TAU * float(j) / 12.0
			var wobble := 1.0 + 0.17 * sin(3.0 * a + seed) + 0.08 * cos(5.0 * a - seed)
			var q := p + Vector2(cos(a) * size.x, sin(a) * size.y) * r * wobble
			var y := _ground_y(q) - 0.030 + (0.050 + 0.050 * weight) * pow(maxf(0.0, 1.0 - r * r), 1.35)
			out.tool.set_uv2(_base_normal(q))
			out.vertex(Vector3(q.x, y, q.y), Vector2(y - MAP.water_y(q.y), y - _base_y(q)),
				Color(1.0, 1.0, 1.0, _wear(q)))
		if last >= 0:
			for j in 12:
				var n := (j + 1) % 12
				out.quad(last + j, start + j, start + n, last + n)
		last = start

## Short, irregular glints sit just inside the water's edge.
static func _edge_x(z: float, side: float) -> float:
	var limits := _limits(z, side)
	var lo := limits.x
	var hi := limits.y
	for i in 10:
		var mid := (lo + hi) * 0.5
		var p := Vector2(MAP.stream_x(z) + side * mid, z)
		if _ground_y(p) < MAP.water_y(z):
			lo = mid
		else:
			hi = mid
	return MAP.stream_x(z) + side * (lo + hi) * 0.5

static func _wet_lines(out: SCULPT.Surface) -> void:
	var tint := Color("827448").srgb_to_linear()
	for side: float in [-1.0, 1.0]:
		var beds: Array = WEST_BEDS if side < 0.0 else EAST_BEDS
		for i in beds.size():
			var bed: Vector3 = beds[i]
			# A few breaks at the stones, rather than a continuous bright outline.
			if i % 3 == 2:
				continue
			var z := bed.x + 0.21 * sin(float(i) * 2.4)
			if not _free(z, side, 0.25):
				continue
			var length := 0.07 + 0.08 * _rand(float(i) + side * 17.0)
			var last := -1
			for j in 6:
				var t := float(j) / 5.0
				var qz := z + t * length
				var x := _edge_x(qz, side) - side * (0.019 + 0.009 * sin(t * PI))
				var w := 0.0015 + 0.007 * sin(t * PI)
				var at := out.count
				for dx: float in [-w, w]:
					out.vertex(Vector3(x + dx, MAP.water_y(qz) + 0.008, qz), Vector2(0.0, t), tint)
				if last >= 0:
					out.quad(last, at, at + 1, last + 1)
				last = at

static func _dress(s: SCULPT, only_side := 0.0) -> void:
	for side: float in [-1.0, 1.0]:
		if only_side != 0.0 and side != only_side:
			continue
		var beds: Array = WEST_BEDS if side < 0.0 else EAST_BEDS
		for i in beds.size():
			var bed: Vector3 = beds[i]
			var seed := float(i) * 3.7 + side * 29.0
			var z := bed.x
			if not _free(z, side, 0.42):
				continue
			var stones := 2 + floori(bed.z * 2.0)
			for j in stones:
				var n := seed + float(j) * 5.71
				var qz := z + (_rand(n + 1.0) - 0.5) * bed.y * 1.3
				var across := MAP.stream_width(qz) + lerpf(0.02, 0.56, pow(_rand(n + 2.0), 1.3))
				var p := Vector2(MAP.stream_x(qz) + side * across, qz)
				var size := Vector3(0.10 + 0.12 * _rand(n + 4.0), 0.10 + 0.15 * _rand(n + 5.0),
					0.15 + 0.24 * _rand(n + 6.0)) * bed.z
				_rock(s.stone, p, size, n)
			for j in 2 + floori(bed.z * 2.0):
				var n := seed + 11.0 + float(j) * 3.1
				var qz := z + (_rand(n + 3.0) - 0.5) * bed.y * 1.5
				var p := Vector2(MAP.stream_x(qz) + side * (MAP.stream_width(qz) + 0.53 + 0.65 * _rand(n)), qz)
				_moss(s.moss, p, Vector2(0.16 + 0.23 * _rand(n + 1.0), 0.23 + 0.37 * _rand(n + 2.0)), n)
				for k in 2:
					var a := n + float(k) * 2.39996
					var q := p + Vector2(cos(a), sin(a)) * 0.16
					var at := Vector3(q.x, _ground_y(q) + 0.008, q.y)
					s.tuft(at, 0.048 + 0.030 * _rand(a), a, Color("819443").srgb_to_linear())
			if (side < 0.0 and i in [1, 4, 6]) or (side > 0.0 and i in [0, 2, 4]):
				_root(s, z, side, seed)
			if (side < 0.0 and i in [1, 4]) or (side > 0.0 and i in [2, 4]):
				_hanging(s, z + 0.28, side, seed)

static func _rock(out: SCULPT.Surface, p: Vector2, size: Vector3, seed: float) -> void:
	# A buried cap follows the real slope all the way around its foot.
	var centre := _ground_y(p)
	var turn := (_rand(seed + 1.0) - 0.5) * 1.8
	var stone := Color("84704c").srgb_to_linear().lerp(Color("74633e").srgb_to_linear(), _rand(seed + 7.0))
	var moss := Color("74863e").srgb_to_linear()
	var last := -1
	for i in 6:
		var r := 0.001 + 0.999 * float(i) / 5.0
		var start := out.count
		for j in 11:
			var a := TAU * float(j) / 11.0
			var wobble := 1.0 + 0.12 * sin(3.0 * a + seed) + 0.055 * cos(5.0 * a - seed)
			var d := Vector2(cos(a) * size.x, sin(a) * size.z) * r * wobble
			var q := p + d.rotated(turn)
			var ground := _ground_y(q)
			var top := lerpf(centre, ground, r * 0.58) + size.y * 0.85 * (1.0 - 0.38 * r * r)
			var y := lerpf(top, ground - 0.040, smoothstep(0.25, 1.0, r))
			var h := y - MAP.water_y(q.y)
			var tint := stone.lerp(moss, 0.58 * smoothstep(0.08, 0.28, h) * (1.0 - r * r))
			out.vertex(Vector3(q.x, y, q.y), Vector2(h, r), tint)
		if last >= 0:
			for j in 11:
				var n := (j + 1) % 11
				out.quad(last + j, start + j, start + n, last + n)
		last = start

static func _moss(out: SCULPT.Surface, p: Vector2, size: Vector2, seed: float) -> void:
	var last := -1
	var low := Color("596c32").srgb_to_linear()
	var high := Color("87994c").srgb_to_linear()
	for i in 5:
		var r := 0.001 + 0.999 * float(i) / 4.0
		var start := out.count
		for j in 10:
			var a := TAU * float(j) / 10.0
			var wobble := 1.0 + 0.10 * sin(a * 3.0 + seed)
			var q := p + Vector2(cos(a), sin(a)) * size * r * wobble
			var y := _ground_y(q) - 0.035 + (0.065 + 0.035 * _rand(seed)) * pow(maxf(0.0, 1.0 - r * r), 0.70)
			var tint := high.lerp(low, r * 0.62)
			tint.a = _wear(q)
			out.vertex(Vector3(q.x, y, q.y), Vector2(y - MAP.water_y(q.y), r), tint)
		if last >= 0:
			for j in 10:
				var n := (j + 1) % 10
				out.quad(last + j, start + j, start + n, last + n)
		last = start

## A low, broad root ridge conforms to the bank at each point across its width.
## The lower half and the ends disappear into the ground.
static func _root_ridge(out: SCULPT.Surface, control: Array, widths: Array, bury_start := 0.10) -> void:
	var samples := PackedVector3Array()
	var radii := PackedFloat32Array()
	for k in control.size() - 1:
		var a: Vector3 = control[k]
		var b: Vector3 = control[k + 1]
		var before: Vector3 = control[maxi(0, k - 1)]
		var after: Vector3 = control[mini(control.size() - 1, k + 2)]
		for j in 2:
			var t := float(j) / 2.0
			samples.append(a.cubic_interpolate(b, before, after, t))
			radii.append(lerpf(float(widths[k]), float(widths[k + 1]), t))
	samples.append(control[-1])
	radii.append(float(widths[-1]))
	var last := -1
	var distance := 0.0
	for i in samples.size():
		var p := _xz(samples[i])
		var tangent := _xz(samples[mini(i + 1, samples.size() - 1)]) - _xz(samples[maxi(i - 1, 0)])
		if tangent.length_squared() < 0.000001:
			continue
		var side := Vector2(-tangent.y, tangent.x).normalized()
		if i > 0:
			distance += samples[i].distance_to(samples[i - 1])
		var t := float(i) / float(samples.size() - 1)
		var burial := bury_start * (1.0 - smoothstep(0.0, 0.20, t)) + 0.045 * smoothstep(0.78, 1.0, t)
		var r := radii[i]
		# Three ground samples fit the cross-section without sampling terrain
		# separately for every vertex around the ridge.
		var left := _ground_y(p - side * r)
		var middle := _ground_y(p)
		var right := _ground_y(p + side * r)
		var start := out.count
		for j in 9:
			var u := float(j) / 8.0
			var angle := u * TAU
			var across := cos(angle)
			var q := p + side * (across * r)
			var ground := lerpf(left, right, 0.5 + across * 0.5) \
				+ (middle - (left + right) * 0.5) * (1.0 - across * across)
			var y := ground + r * (0.55 * sin(angle) - 0.16) - burial
			out.vertex(Vector3(q.x, y, q.y), Vector2(u, distance))
		if last >= 0:
			for j in 8:
				out.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start

static func _root(s: SCULPT, z: float, side: float, seed: float) -> void:
	# Each cluster starts in the bank. Its fingers are mostly buried, following
	# the surface rather than arching above it like a rail.
	var drift := 0.65 if sin(seed * 1.3) > 0.0 else -0.72
	var a := Vector2(MAP.stream_x(z) + side * (MAP.stream_width(z) + 1.58), z - drift * 0.48)
	var b := Vector2(MAP.stream_x(z) + side * (MAP.stream_width(z) + 1.20), z - drift * 0.24)
	var c := Vector2(MAP.stream_x(z) + side * (MAP.stream_width(z) + 0.55), z + drift * 0.36)
	var d := Vector2(MAP.stream_x(z) + side * (MAP.stream_width(z) + 0.04), z + drift)
	var line: Array[Vector3] = []
	var widths: Array[float] = []
	for i in 8:
		var t := float(i) / 7.0
		var q := a.bezier_interpolate(b, c, d, t)
		var radius := lerpf(0.24, 0.020, pow(t, 0.83))
		var burial := 0.105 * (1.0 - smoothstep(0.0, 0.22, t)) + 0.05 * smoothstep(0.77, 1.0, t)
		line.append(Vector3(q.x, _ground_y(q) + radius * 0.08 - burial, q.y))
		widths.append(radius)
	_root_ridge(s.wood, line, widths)
	for branch in 2:
		var from: Vector3 = line[3 + branch]
		var end_z := z + drift * (0.35 + 0.33 * float(branch)) + (0.34 if branch == 0 else -0.29)
		var q := Vector2(MAP.stream_x(end_z) + side * (MAP.stream_width(end_z) + 0.10), end_z)
		var end := Vector3(q.x, _ground_y(q) - 0.045, q.y)
		var mid := from.lerp(end, 0.54)
		mid.y = _ground_y(_xz(mid)) + 0.012
		_root_ridge(s.wood, [from, mid, end], [0.080 - 0.015 * float(branch), 0.045, 0.014], 0.0)

static func _hanging(s: SCULPT, z: float, side: float, seed: float) -> void:
	var w := MAP.stream_width(z)
	var sx := MAP.stream_x(z)
	# Low curved petioles disappear into the moss. Their folded leaves turn
	# back toward the bank instead of forming a straight, cut grass fringe.
	var bend := 1.0 if _rand(seed + 5.0) > 0.5 else -1.0
	var a := Vector2(sx + side * (w + 0.95), z - bend * 0.16)
	var b := Vector2(sx + side * (w + 0.64), z - bend * 0.05)
	var c := Vector2(sx + side * (w + 0.43), z + bend * 0.11)
	var root := Vector3(a.x, _ground_y(a) - 0.035, a.y)
	var mid := Vector3(b.x, _ground_y(b) + 0.022, b.y)
	var joint := Vector3(c.x, maxf(_ground_y(c) + 0.027, MAP.water_y(c.y) + 0.024), c.y)
	var tint := Color("789744").srgb_to_linear()
	s.tube(s.herbs, [root, mid, joint], [0.013, 0.010, 0.004],
		Color("728747").srgb_to_linear(), 6, 3)
	for j in 3:
		var at := mid.lerp(joint, 0.36 + 0.29 * float(j))
		var dir := Vector3(-side * (0.10 + 0.022 * float(j)), -0.014 + 0.012 * float(j),
			bend * (float(j) - 1.0) * 0.095)
		s.heart(at, dir, 0.060 + 0.007 * float(j), 0.034, tint.lightened(0.02 * float(j)), 12)
	if _rand(seed + 2.0) > 0.42:
		var curl: Array[Vector3] = [mid, joint + Vector3.UP * 0.01]
		var radii: Array[float] = [0.009, 0.007]
		var centre := joint + Vector3.UP * 0.052
		for j in 5:
			var t := float(j) / 4.0
			var angle := -PI * 0.5 + TAU * 0.79 * t
			var r := 0.042 * (1.0 - 0.61 * t)
			curl.append(centre + Vector3(0.0, sin(angle) * r, bend * cos(angle) * r))
			radii.append(lerpf(0.007, 0.002, t))
		s.tube(s.herbs, curl, radii, tint.lightened(0.035), 5, 2)

static func _dock(s: SCULPT) -> void:
	# The two cradle roots turn along the waterline. Their broad shoulders
	# remain in the bank instead of forming rails across its steep face.
	for end: float in [-1.0, 1.0]:
		var z := DOCK_Z + end * 1.08
		var line: Array[Vector3] = []
		var widths: Array[float] = []
		for i in 9:
			var t := float(i) / 8.0
			var qz := z + end * (0.18 * (1.0 - t) + 0.22 * sin(t * PI))
			var x := _edge_x(qz, 1.0) + 0.018 + 0.050 * (1.0 - t) * (1.0 - t)
			var q := Vector2(x, qz)
			var r := lerpf(0.095, 0.018, t)
			var bury := 0.045 * (1.0 - smoothstep(0.0, 0.22, t)) + 0.025 * smoothstep(0.80, 1.0, t)
			line.append(Vector3(q.x, _ground_y(q) + 0.008 - bury, q.y))
			widths.append(r)
		_root_ridge(s.wood, line, widths)
		var cord: Array[Vector3] = []
		var radii: Array[float] = []
		var axis := (line[4] - line[2]).normalized()
		var u := axis.cross(Vector3.UP).normalized()
		var v := axis.cross(u).normalized()
		for j in 25:
			var t := float(j) / 24.0
			var a2 := t * TAU * 2.0
			var at := line[3] + axis * lerpf(-0.022, 0.022, t)
			cord.append(at + (u * cos(a2) + v * sin(a2)) * 0.050)
			radii.append(0.007)
		s.tube(s.herbs, cord, radii, Color("be7977").srgb_to_linear(), 5, 1)
