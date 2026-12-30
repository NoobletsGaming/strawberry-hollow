extends Node3D
## A quiet, repeatable change beside the old tree. All marks are route-local.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const SOIL := preload("res://features/hollow/glen/land/verge_soil.gdshader")
const LEAF := preload("res://features/hollow/glen/land/reach_leaf.gdshader")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")

const TREE := Vector2(72.8, -45.5)
const GREET := Vector2(70.85, -42.45)
const DIG := Vector2(71.28, -42.95)
const CACHE := Vector2(71.5, -43.15)
const HOLLOW := Vector2(73.7, -42.8)
const TRACK := [
	Vector2(80.0, -36.35), Vector2(78.2, -38.0), Vector2(76.3, -38.45),
	Vector2(74.5, -39.1), Vector2(72.0, -39.4), Vector2(70.7, -40.7),
	Vector2(70.3, -42.2), GREET
]
const PATCHES := [Vector2(78.0, -38.7), Vector2(73.4, -39.65), HOLLOW]
const CLOVERS := [
	Vector2(77.8, -37.8), Vector2(77.4, -38.0), Vector2(76.8, -38.05),
	Vector2(76.15, -38.05), Vector2(75.55, -38.3), Vector2(74.95, -38.7),
	Vector2(74.4, -42.0), Vector2(74.0, -41.9), Vector2(73.6, -41.8),
	Vector2(72.55, -41.55), Vector2(72.15, -41.65), Vector2(71.8, -41.8)
]

var _first: Node3D
var _green: Node3D
var _prints: Node3D
var _leaf_frames: Array[Transform3D] = []
var posed: Array[Transform3D] = []
var _leaves: MultiMeshInstance3D
var _stems: MultiMeshInstance3D
var _dew: MultiMeshInstance3D
var _ready_once := false
var _visit := 0
var _hour := 8.0
var _lean_bin := -1
var _season := 0
var _soil_mat: ShaderMaterial
var _leaf_mat: ShaderMaterial
var _terrain_samples := {}

static func _point(p: Vector2) -> Vector3:
	return MAP.position_on(p)

static func tree_centre() -> Vector3:
	return _point(TREE)

static func hollow_point() -> Vector3:
	return _point(HOLLOW)

static func trail() -> PackedVector3Array:
	var result := PackedVector3Array()
	for p: Vector2 in TRACK:
		result.append(_point(p))
	return result

static func hollows() -> PackedVector3Array:
	var result := PackedVector3Array()
	for p: Vector2 in PATCHES:
		result.append(_point(p))
	return result

## Hazel faces local +Z. The cache and the character remain owned by the caller.
static func _frame(p: Vector2, toward: Vector2, height_offset := 0.0) -> Transform3D:
	var forward := (toward - p).normalized()
	var at := _point(p) + Vector3.UP * height_offset
	return Transform3D(Basis(Vector3.UP, atan2(forward.x, forward.y)), at)

static func greet_pose() -> Transform3D:
	return _frame(GREET, Vector2(74.5, -39.1))

static func dig_pose() -> Transform3D:
	return _frame(DIG, CACHE)

static func cache_pose() -> Transform3D:
	var pose := dig_pose()
	pose.origin = _point(CACHE) - Vector3.UP * 0.04
	return pose

## The height of the rendered ground at the plant's root.
func _surface(p: Vector2) -> float:
	return _ground_sample(p).x

## Match the actual triangulated ReachGround, including the diagonal used by
## Surface.quad. The analytic terrain can differ slightly between its samples.
func _corner(p: Vector2) -> Vector2:
	if not _terrain_samples.has(p):
		var distance := MAP.trail_distance(p)
		var wear := 1.0 - smoothstep(0.24, 0.98, distance + 0.08 * sin(p.x * 3.1 + p.y * 2.7))
		for plot: Vector2 in MAP.PLOTS:
			var q := (p - plot) / Vector2(1.55, 1.40)
			wear = maxf(wear, (1.0 - smoothstep(0.65, 1.12, q.length())) * 0.68)
		_terrain_samples[p] = Vector2(MAP.turf_height(p, distance), wear)
	return _terrain_samples[p]

func _ground_sample(p: Vector2) -> Vector2:
	# These are the active ReachGround tiles and its 0.42 m sampling step.
	var lo := 65.4 if p.x < 72.0 else (72.0 if p.x < 80.0 else 80.0)
	var hi := 72.0 if p.x < 72.0 else (80.0 if p.x < 80.0 else 87.0)
	var nx := ceili((hi - lo) / 0.42)
	var nz := ceili(23.0 / 0.42)
	var grid := Vector2((p.x - lo) * nx / (hi - lo), (p.y + 48.0) * nz / 23.0)
	var ix := clampi(floori(grid.x), 0, nx - 1)
	var iz := clampi(floori(grid.y), 0, nz - 1)
	var uv := grid - Vector2(ix, iz)
	var a := Vector2(lerpf(lo, hi, float(ix) / nx), lerpf(-48.0, -25.0, float(iz) / nz))
	var b := Vector2(lerpf(lo, hi, float(ix + 1) / nx), a.y)
	var d := Vector2(a.x, lerpf(-48.0, -25.0, float(iz + 1) / nz))
	var c := Vector2(b.x, d.y)
	if uv.x + uv.y <= 1.0:
		return _corner(a) * (1.0 - uv.x - uv.y) + _corner(b) * uv.x + _corner(d) * uv.y
	return _corner(c) * (uv.x + uv.y - 1.0) + _corner(d) * (1.0 - uv.x) + _corner(b) * (1.0 - uv.y)

func _ground_normal(p: Vector2) -> Vector2:
	var e := 0.13
	var n := Vector3(_ground_sample(p - Vector2(e, 0)).x - _ground_sample(p + Vector2(e, 0)).x,
		2.0 * e, _ground_sample(p - Vector2(0, e)).x - _ground_sample(p + Vector2(0, e)).x).normalized()
	return Vector2(n.x, n.z)

## Optional when the surrounding Reach changes season.
func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _soil_mat != null:
		_soil_mat.set_shader_parameter("season_tint", GROUND.SEASONS[_season])
	if _leaf_mat != null:
		_leaf_mat.set_shader_parameter("season_tint", GROUND.SEASONS[_season])

func setup() -> void:
	if _ready_once:
		return
	_ready_once = true
	_soil_mat = ShaderMaterial.new()
	_soil_mat.shader = SOIL
	_leaf_mat = ShaderMaterial.new()
	_leaf_mat.shader = LEAF
	set_season(_season)
	_first = Node3D.new()
	_first.name = "DampHollows"
	add_child(_first)
	_green = Node3D.new()
	_green.name = "TurningClover"
	add_child(_green)
	_prints = Node3D.new()
	_prints.name = "PressedVerge"
	add_child(_prints)
	var sculpt := SCULPT.new()
	var earth := SCULPT.Surface.new()
	for i in PATCHES.size():
		var p: Vector2 = PATCHES[i]
		var size := Vector2(0.63, 0.40) if i < 2 else Vector2(0.43, 0.34)
		_pad(earth, p, size, 0.8 + float(i) * 2.1)
		_stalks_at(sculpt, p, 4 if i < 2 else 7, float(i) * 1.9)
	for i in 4:
		var fallen: Vector2 = [Vector2(74.35, -43.45), Vector2(74.8, -44.0),
			Vector2(73.95, -44.3), Vector2(70.3, -43.65)][i]
		_maple(sculpt, fallen, 0.13 + 0.015 * float(i), float(i) * 1.7)
	# At the cache the soil blends directly into the sloping turf.
	# Reserve the small raised details here for bent shoots and tracks.
	_mesh(_first, earth.finish(_soil_mat), "DarkEarth")
	_mesh(_first, sculpt.herbs.finish(_leaf_mat), "BentStalks")
	_mesh(_first, sculpt.foliage.finish(_leaf_mat), "FallenMaple")
	var leaves := SCULPT.new()
	leaves.clover(Vector3.ZERO, 1.0, 0.0, Color("77a34c").srgb_to_linear())
	_stems = _instances(_green, leaves.herbs.finish(_leaf_mat), "CloverStems")
	_leaves = _instances(_green, leaves.foliage.finish(_leaf_mat), "CloverLeaves")
	var dew_surface := SCULPT.Surface.new()
	# The positions are the centres of the three folded clover leaflets.
	_dewdrop(dew_surface, Vector3(0.455, 0.842, 0.0), 0.052)
	_dewdrop(dew_surface, Vector3(-0.032, 0.840, 0.281), 0.038)
	_dewdrop(dew_surface, Vector3(-0.032, 0.840, -0.281), 0.028)
	var dew_mat := StandardMaterial3D.new()
	dew_mat.albedo_color = Color("b2c994")
	dew_mat.roughness = 0.14
	dew_mat.metallic = 0.08
	dew_mat.metallic_specular = 0.68
	_dew = _instances(_green, dew_surface.finish(dew_mat), "Dew")
	for i in CLOVERS.size():
		var p: Vector2 = CLOVERS[i]
		var turn := float(i) * 2.39996
		var size := 0.24 + 0.045 * (0.5 + 0.5 * sin(turn * 1.3))
		var b := Basis(Vector3.UP, turn).scaled(Vector3.ONE * size)
		_leaf_frames.append(Transform3D(b, Vector3(p.x, _surface(p) + 0.006, p.y)))
	_update_leaves()
	_make_tracks()
	_terrain_samples.clear()
	set_visit(_visit)

func _mesh(parent: Node3D, mesh: Mesh, label: String) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

func _instances(parent: Node3D, mesh: Mesh, label: String) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = CLOVERS.size()
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = multi
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

## The damp soil spreads in unequal lobes, with no raised rim. The shader
## returns to the exact turf colour before the patch enters the ground.
func _pad(out: SCULPT.Surface, p: Vector2, size: Vector2, phase: float) -> void:
	var normal := _ground_normal(p)
	var last := -1
	for i in 7:
		var r := 0.001 + 0.999 * float(i) / 6.0
		var start := out.count
		for j in 24:
			var a := TAU * float(j) / 24.0
			var w := 1.0 + 0.23 * sin(2.0 * a + phase) + 0.14 * sin(3.0 * a - phase) \
				+ 0.06 * cos(5.0 * a + phase)
			var q := p + Vector2(cos(a) * size.x, sin(a) * size.y) * r * w
			var ground := _ground_sample(q)
			var y := ground.x + 0.007 - 0.044 * smoothstep(0.73, 1.0, r)
			var damp := (1.0 - smoothstep(0.12, 0.72, r)) * 0.82
			out.tool.set_uv2(normal)
			out.vertex(Vector3(q.x, y, q.y), Vector2(ground.y, damp), Color(0, 0, 0, 1))
		if last >= 0:
			for j in 24:
				var n := (j + 1) % 24
				out.quad(last + j, start + j, start + n, last + n)
		last = start

## Small curled, five-lobed leaves under the old maple.
func _maple(s: SCULPT, p: Vector2, size: float, turn: float) -> void:
	var outline := [
		Vector2(0, -0.85), Vector2(0.19, -0.60), Vector2(0.62, -0.58),
		Vector2(0.51, -0.28), Vector2(0.91, -0.08), Vector2(0.62, 0.10),
		Vector2(0.73, 0.48), Vector2(0.35, 0.31), Vector2(0.24, 0.76),
		Vector2(0, 1), Vector2(-0.24, 0.76), Vector2(-0.35, 0.31),
		Vector2(-0.73, 0.48), Vector2(-0.62, 0.10), Vector2(-0.91, -0.08),
		Vector2(-0.51, -0.28), Vector2(-0.62, -0.58), Vector2(-0.19, -0.60)
	]
	var tint := Color("aa7138").srgb_to_linear().lerp(Color("aa9042").srgb_to_linear(), 0.5 + 0.45 * sin(turn))
	var centre := s.foliage.vertex(Vector3(p.x, _surface(p) + 0.035, p.y), Vector2(0, 0.5), tint)
	var last := -1
	for ring in 2:
		var start := s.foliage.count
		for v: Vector2 in outline:
			var d := v.rotated(turn) * size * (0.52 if ring == 0 else 1.0)
			var q := p + d
			var y := _surface(q) + (0.029 if ring == 0 else 0.012) + 0.006 * sin(v.x * 4.0)
			s.foliage.vertex(Vector3(q.x, y, q.y), Vector2(v.x * 0.48, v.y * 0.5 + 0.5), tint)
		for j in outline.size():
			var n := (j + 1) % outline.size()
			if last < 0:
				s.foliage.tri(centre, start + j, start + n)
			else:
				s.foliage.quad(last + j, start + j, start + n, last + n)
		last = start
	var stem := Vector2(0, -1.23).rotated(turn) * size
	var end := p + stem
	var base := p + Vector2(0, -0.73).rotated(turn) * size
	s.tube(s.herbs, [Vector3(end.x, _surface(end) + 0.012, end.y),
		Vector3(base.x, _surface(base) + 0.018, base.y)], [0.004, 0.003], tint, 5, 2)

func _stalks_at(s: SCULPT, p: Vector2, count: int, phase: float) -> void:
	var green := Color("8b9c4e").srgb_to_linear()
	for i in count:
		var a := float(i) * 2.39996 + phase
		var q := p + Vector2(cos(a), sin(a)) * (0.11 + 0.025 * float(i))
		var root := Vector3(q.x, _surface(q) + 0.012, q.y)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var h := 0.21 + 0.08 * (0.5 + 0.5 * sin(a * 2.2))
		var tip := root + dir * 0.09 + Vector3.UP * h
		s.tube(s.herbs, [root, root + Vector3.UP * h * 0.68, tip],
			[0.009, 0.007, 0.002], green, 5, 2)
		s.leaflet(root + Vector3.UP * 0.055, dir * 0.095 + Vector3.UP * 0.09, 0.018, green)
		s.tube(s.herbs, [tip - Vector3.UP * 0.035, tip, tip + Vector3.UP * 0.025],
			[0.006, 0.014, 0.002], Color("ad884b").srgb_to_linear(), 5, 2)

func _dewdrop(out: SCULPT.Surface, at: Vector3, radius: float) -> void:
	var last := -1
	for i in 5:
		var phi := 0.006 + (PI - 0.012) * float(i) / 4.0
		var start := out.count
		for j in 8:
			var a := TAU * float(j) / 8.0
			out.vertex(at + Vector3(cos(a) * sin(phi), cos(phi) * 0.70,
				sin(a) * sin(phi)) * radius)
		if last >= 0:
			for j in 8:
				var n := (j + 1) % 8
				out.quad(last + j, last + n, start + n, start + j)
		last = start

func _update_leaves() -> void:
	if _leaves == null:
		return
	var bin := floori(_hour * 4.0)
	if bin == _lean_bin:
		return
	_lean_bin = bin
	# The same plants lean gently toward morning light. Their roots do not move.
	var lean := 0.08 + 0.10 * (0.5 + 0.5 * cos((float(bin) * 0.25 - 8.0) * PI / 12.0))
	posed.resize(_leaf_frames.size())
	for i in _leaf_frames.size():
		var frame := _leaf_frames[i]
		var plant_size := frame.basis.get_scale().x
		var turn := float(i) * 2.39996
		frame.basis = Basis(Vector3.RIGHT, lean).scaled(Vector3.ONE * plant_size) * Basis(Vector3.UP, turn)
		posed[i] = frame
		_stems.multimesh.set_instance_transform(i, frame)
		_leaves.multimesh.set_instance_transform(i, frame)
		_dew.multimesh.set_instance_transform(i, frame)

func set_visit(visit: int) -> void:
	_visit = clampi(visit, 0, 2)
	if _green != null:
		_green.visible = _visit >= 1
	if _prints != null:
		_prints.visible = _visit >= 2
	if _visit >= 1:
		_update_leaves()

func set_hour(hour: float) -> void:
	if not is_finite(hour):
		return
	_hour = fposmod(hour, 24.0)
	if _visit >= 1:
		_update_leaves()

func _make_tracks() -> void:
	var earth := SCULPT.Surface.new()
	var grass := SCULPT.new()
	var pressed := Color("68763d").srgb_to_linear()
	var step := 0
	for k in TRACK.size() - 1:
		var a: Vector2 = TRACK[k]
		var b: Vector2 = TRACK[k + 1]
		var f := (b - a).normalized()
		var side := Vector2(-f.y, f.x)
		var count := maxi(1, roundi(a.distance_to(b) / 0.54))
		for j in count:
			var p := a.lerp(b, (float(j) + 0.5) / count)
			# Only the feet disturb the soil. A broad disc under each pair made
			# the trail look stamped into mud.
			if p.distance_to(CACHE) < 0.55 or p.distance_to(DIG) < 0.45:
				continue
			for side_sign: float in [-1.0, 1.0]:
				var q := p + side * side_sign * 0.067 + f * side_sign * 0.018
				_foot(earth, q, f, side)
			for j2 in 3:
				var q := p + side * (0.13 + float(j2) * 0.032) * (1.0 if step % 2 == 0 else -1.0)
				var root := Vector3(q.x, _surface(q) + 0.012, q.y)
				var d := Vector3(f.x, 0.10, f.y) * (0.11 + 0.025 * float(j2))
				grass.leaflet(root, d, 0.012, pressed)
			step += 1
	_mesh(_prints, earth.finish(_soil_mat), "PairedPrints")
	_mesh(_prints, grass.herbs.finish(_leaf_mat), "PressedGrass")

func _foot(out: SCULPT.Surface, p: Vector2, f: Vector2, side: Vector2) -> void:
	var normal := _ground_normal(p)
	_oval(out, p, f, side, Vector2(0.047, 0.030), normal, 0.72)
	for i in 4:
		var q := p + f * (0.047 + 0.008 * sin(float(i) * PI / 3.0)) + side * (float(i) - 1.5) * 0.021
		_oval(out, q, f, side, Vector2(0.015, 0.011), normal, 0.58)

func _oval(out: SCULPT.Surface, p: Vector2, f: Vector2, side: Vector2,
		size: Vector2, normal: Vector2, strength: float) -> void:
	var ground := _ground_sample(p)
	out.tool.set_uv2(normal)
	var centre := out.vertex(Vector3(p.x, ground.x + 0.006, p.y), Vector2(ground.y, strength))
	var last := -1
	for ring in 2:
		var r := 0.50 if ring == 0 else 1.0
		var start := out.count
		for j in 8:
			var a := TAU * float(j) / 8.0
			var q := p + (f * cos(a) * size.x + side * sin(a) * size.y) * r
			var g := _ground_sample(q)
			var y := g.x + (0.004 if ring == 0 else -0.028)
			out.tool.set_uv2(normal)
			out.vertex(Vector3(q.x, y, q.y), Vector2(g.y, strength * 0.65 if ring == 0 else 0.0))
		for j in 8:
			var n := (j + 1) % 8
			if last < 0:
				out.tri(centre, start + j, start + n)
			else:
				out.quad(last + j, start + j, start + n, last + n)
		last = start
