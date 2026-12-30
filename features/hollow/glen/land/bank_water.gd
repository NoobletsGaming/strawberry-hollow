extends Node3D
## Two pools on the fern bank. Mount at the glen origin. Positions and splash
## arguments use route-local coordinates. The walk and its collision live in
## fern_bank.gd; this installation stays entirely outside the walking surface.

const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const BANK := preload("res://features/hollow/glen/land/fern_bank.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const GROWTH := preload("res://features/hollow/glen/land/bank_growth.gd")
const MOSS := preload("res://features/hollow/glen/land/moss.gdshader")
const LEAF := preload("res://features/hollow/glen/land/leaf.gdshader")
const BANK_LEAF := preload("res://features/hollow/glen/land/bank_leaf.gdshader")
const WATER := preload("res://features/hollow/glen/land/bank_water.gdshader")
const RILL := preload("res://features/hollow/glen/land/bank_rill.gdshader")

const MAIN := Vector3(63.8, 5.95, -40.5)
const STILL := Vector3(59.3, 3.35, -40.4)
const FROG := Vector3(64.90, 6.0026, -38.80)
const LAMP := Vector3(63.0, 7.35, -40.35)
const MAIN_RADII := Vector2(0.80, 1.15)
const STILL_RADII := Vector2(0.70, 0.82)
const SPRING_PATH := [Vector2(65.16, -41.45), Vector2(64.80, -41.24), Vector2(64.40, -41.05)]
const BRANCH_PATH := [Vector2(62.99, -40.20), Vector2(62.4, -39.94), Vector2(61.5, -39.8),
	Vector2(60.5, -40.15), Vector2(59.82, -40.28)]
const WAVE_LIFE := 1.55
const WAVE_COUNT := 4
const DROP_COUNT := 8

var _built := false
var _diverted := false
var _shaded := false
var _roost := false
var _flow := 0.0
var _shade_amount := 0.0
var _growth := 0.0
var _tick := 0.0
var _drip_in := 4.0
var _slot := 0
var _ring := 0
var _rain_point := MAIN
var _second := false
var _waves: Array[Dictionary] = []
var _waters: Array[ShaderMaterial] = []
var _branch: ShaderMaterial
var _cap: Node3D
var _lever: Node3D
var _gate: Node3D
var _fern: Node3D
var _lamp: OmniLight3D
var _drops: MultiMesh
var _rng := RandomNumberGenerator.new()

static func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, GROUND.render_height(p.x, p.y) + 0.018, p.y)

static func _walk(p: Vector2) -> Vector3:
	return Vector3(p.x, BANK.height_at(p), p.y)

## Reachable control positions on the walk, and water and perch anchors.
static func diverter() -> Vector3:
	return _walk(Vector2(60.8, -38.15))

static func lantern() -> Vector3:
	return _walk(Vector2(62.4, -38.2))

static func moonfern() -> Vector3:
	return _walk(Vector2(63.45, -38.5))

static func frog() -> Vector3:
	return FROG

static func still() -> Vector3:
	return STILL

static func splash_point() -> Vector3:
	return MAIN

static func main_pool() -> Vector3:
	return MAIN

static func view() -> Vector3:
	# The high end of the walk looks down into both pools.
	return _walk(Vector2(64.1, -37.0))

static func still_view() -> Vector3:
	return BANK.still_view()

func set_diverted(value: bool) -> void:
	_diverted = value

func shade(value: bool) -> void:
	_shaded = value

func show_roost(value: bool) -> void:
	_roost = value

func setup() -> void:
	if _built:
		return
	_built = true
	_rng.seed = 825199
	for i in WAVE_COUNT:
		_waves.append({"point": Vector3.ZERO, "age": WAVE_LIFE, "strength": 0.0, "speed": PackedVector3Array()})
	var sculpt := SCULPT.new()
	_basin(sculpt, MAIN, MAIN_RADII, [Vector2(62.0, -39.9), Vector2(65.16, -41.45)])
	_basin(sculpt, STILL, STILL_RADII, [Vector2(61.0, -39.9)])
	_dress_brook(sculpt)
	_dress_backdrop(sculpt)
	var moss := _shader(MOSS)
	moss.set_shader_parameter("cushions", true)
	moss.set_shader_parameter("season_tint", Vector3(0.74, 0.77, 0.70))
	_mesh(sculpt.moss.finish(moss), "MossBanks")
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.82
	_mesh(sculpt.herbs.finish(paint), "RushesAndBells")
	_mesh(sculpt.stone.finish(paint), "WaterWornStone")
	if sculpt.foliage.count > 0:
		_mesh(sculpt.foliage.finish(_shader(BANK_LEAF)), "WaterLeaves")
	_water_mesh(MAIN, MAIN_RADII)
	_water_mesh(STILL, STILL_RADII)
	_make_rill(SPRING_PATH,
		GROUND.render_height(65.16, -41.45) + 0.035, MAIN.y + 0.012, false)
	_branch = _make_rill(BRANCH_PATH, MAIN.y + 0.012, STILL.y + 0.012, true)
	_make_spring_stones()
	_make_lantern()
	_make_lever()
	_make_gate()
	_make_fern()
	_make_drops()
	advance(0.0, 8.0, 0)

func _shader(program: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = program
	return material

func _mesh(mesh: Mesh, label: String, parent: Node3D = null) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	(parent if parent else self).add_child(item)
	return item

## Raised, irregular banks blend into the slope. Shallow notches connect the
## water to the rills, while the side facing the path stays low and narrow.
func _basin(s: SCULPT, centre: Vector3, radii: Vector2, mouths: Array) -> void:
	var last := -1
	var rings := [0.86, 0.98, 1.08, 1.22, 1.48, 1.80, 2.15, 2.55, 2.98, 3.45, 4.00, 4.60]
	var level := [-0.14, -0.04, 0.10, 0.16]
	var sides := 64
	for j in rings.size():
		var start := s.moss.count
		var r := float(rings[j])
		for i in sides:
			var a := TAU * float(i) / sides
			var w := 1.0 + 0.04 * sin(3.0 * a + 0.4) + 0.025 * cos(5.0 * a - 0.4)
			var z_scale := 1.0 + (r - 1.0) * (1.0 - 0.52 * maxf(0.0, sin(a)))
			var p := Vector2(centre.x, centre.z) + Vector2(cos(a) * radii.x * r, sin(a) * radii.y * z_scale) * w
			var ground := GROUND.render_height(p.x, p.y)
			# Raised water meets the hillside in a broad curved apron. The far
			# rings disappear below the original ground instead of ending in a wall.
			var h := centre.y + float(level[j]) if j < level.size() else \
				lerpf(centre.y + 0.16, ground - 0.06, smoothstep(1.22, 4.60, r))
			if j > 1:
				h = maxf(h, ground + (0.018 if j < 4 else -0.06))
			for mouth: Vector2 in mouths:
				var d := _segment_distance(p, Vector2(centre.x, centre.z), mouth)
				var cut := 1.0 - smoothstep(0.10, 0.30, d)
				h = lerpf(h, minf(h, centre.y - 0.035), cut)
			if j >= 4:
				# Leave both walks clear, and let the lower pool and rills cross
				# the apron without a ridge obscuring their water.
				h = lerpf(ground - 0.06, h, smoothstep(-0.20, 0.42, _walk_margin(p)))
				# Settle into the old soil at the foot of the nearby tree.
				var trunk := p.distance_to(Vector2(61.6, -41.8))
				h = lerpf(ground - 0.06, h, smoothstep(1.45, 2.65, trunk))
				var other := STILL if centre == MAIN else MAIN
				var other_radii := STILL_RADII if centre == MAIN else MAIN_RADII
				var other_d := ((p - Vector2(other.x, other.z)) / other_radii).length()
				h = lerpf(minf(h, other.y - 0.07), h, smoothstep(1.10, 1.60, other_d))
				var spring_y := GROUND.render_height(65.16, -41.45) + 0.035
				h = _clear_channel(p, h, SPRING_PATH, spring_y, MAIN.y + 0.012)
				h = _clear_channel(p, h, BRANCH_PATH, MAIN.y + 0.012, STILL.y + 0.012)
			s.moss.vertex(Vector3(p.x, h, p.y))
		if last >= 0:
			for i in sides:
				var n := (i + 1) % sides
				s.moss.quad(last + i, start + i, start + n, last + n)
		last = start
	# Small, overlapping cushions and reeds, leaving the frog's perch clear.
	for i in 12:
		var a := TAU * float(i) / 12.0 + 0.12
		var p := Vector2(centre.x, centre.z) + Vector2(cos(a) * radii.x, sin(a) * radii.y) * 1.17
		var near_mouth := false
		for mouth: Vector2 in mouths:
			if _segment_distance(p, Vector2(centre.x, centre.z), mouth) < 0.31:
				near_mouth = true
		if near_mouth or p.distance_to(Vector2(FROG.x, FROG.z)) < 0.52:
			continue
		var h := maxf(centre.y + 0.12, GROUND.render_height(p.x, p.y) + 0.02)
		var at := Vector3(p.x, h - 0.06, p.y)
		s.cushion(at, Vector2(0.15, 0.20), 0.085 + 0.025 * sin(a * 3.0), a)
		s.tuft(at + Vector3.UP * 0.05, 0.14, a, Color("8ca84a").srgb_to_linear())
		if i % 4 == 1:
			s.rush(at, 0.46 + 0.07 * sin(a), a)
		elif i % 4 == 3:
			s.bell(at, 0.37, a, Color("d39cb5").srgb_to_linear())
	for i in 8:
		var a := TAU * float(i) / 8.0 + 0.28
		var p := Vector2(centre.x, centre.z) + Vector2(cos(a) * radii.x, sin(a) * radii.y) * 1.05
		s.pebble(Vector3(p.x, centre.y - 0.015, p.y), Vector3(0.075, 0.045, 0.095), a)

static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var d := b - a
	return p.distance_to(a + d * clampf((p - a).dot(d) / maxf(d.length_squared(), 0.00001), 0.0, 1.0))

## Distance outside either walking lane. Negative values are on the walk.
static func _walk_margin(p: Vector2) -> float:
	var margin := p.distance_to(GROUND.field_nearest(p)) - 1.05
	for i in BANK.PATH.size() - 1:
		var a: Vector2 = BANK.PATH[i]
		var b: Vector2 = BANK.PATH[i + 1]
		var d := b - a
		var t := clampf((p - a).dot(d) / d.length_squared(), 0.0, 1.0)
		var width := lerpf(float(BANK.WIDTHS[i]), float(BANK.WIDTHS[i + 1]), t)
		margin = minf(margin, p.distance_to(a + d * t) - width)
	return margin

## Lower the apron beneath each stream's own bed, with a soft-sided cut.
static func _clear_channel(p: Vector2, land: float, path: Array, from_y: float, to_y: float) -> float:
	var distance := INF
	var along := 0.0
	for i in path.size() - 1:
		var a: Vector2 = path[i]
		var b: Vector2 = path[i + 1]
		var d := b - a
		var t := clampf((p - a).dot(d) / d.length_squared(), 0.0, 1.0)
		var next := p.distance_to(a + d * t)
		if next < distance:
			distance = next
			along = (float(i) + t) / float(path.size() - 1)
	if distance > 1.28:
		return land
	var stream_y := GROUND.render_height(p.x, p.y) + 0.055
	stream_y = lerpf(from_y, stream_y, smoothstep(0.05, 0.30, along))
	stream_y = lerpf(stream_y, to_y, smoothstep(0.75, 0.98, along))
	var width := 0.19 + clampf(maxf(0.0, land - stream_y) * 0.55, 0.0, 0.70)
	var cut := 1.0 - smoothstep(width, width + 0.38, distance)
	return lerpf(land, minf(land, stream_y - 0.045), cut)

## Rill shoulders must disappear beneath each pool instead of covering the
## surface with a rectangular strip where the two meshes meet.
static func _submerge(p: Vector2, height: float) -> float:
	var y := height
	for pool: Vector3 in [MAIN, STILL]:
		var radii := MAIN_RADII if pool == MAIN else STILL_RADII
		var q := (p - Vector2(pool.x, pool.z)) / radii
		var a := atan2(q.y, q.x) if q.length_squared() > 0.00001 else 0.0
		var d := q.length() / (1.0 + 0.04 * sin(3.0 * a + 0.4) + 0.025 * cos(5.0 * a - 0.4))
		var fade := 1.0 - smoothstep(0.99, 1.13, d)
		y = lerpf(y, minf(y, pool.y - 0.07), fade)
	return y

func _make_spring_stones() -> void:
	var s := SCULPT.new()
	# These cushions follow the hillside at every vertex, making the spring
	# emerge from a rounded, moss-covered shelf rather than a cut-off rock.
	for mark: Vector4 in [Vector4(65.50, -41.50, 0.58, 0.34), Vector4(65.12, -41.96, 0.31, 0.20),
			Vector4(65.20, -41.02, 0.34, 0.21), Vector4(65.85, -41.15, 0.38, 0.24)]:
		var p := Vector2(mark.x, mark.y)
		GROWTH.moss(s, p, Vector2(mark.z, mark.z * 0.87), mark.w, mark.x)
		var at := _ground(p) + Vector3.UP * (mark.w - 0.035)
		s.tuft(at, 0.14, mark.x, Color("8da547").srgb_to_linear())
		s.clover(at, 0.23, mark.y, Color("86a34b").srgb_to_linear())
	var rock := StandardMaterial3D.new()
	rock.vertex_color_use_as_albedo = true
	rock.cull_mode = BaseMaterial3D.CULL_DISABLED
	for p: Vector2 in [Vector2(65.04, -41.92), Vector2(65.08, -41.05)]:
		s.pebble(_ground(p) - Vector3.UP * 0.035, Vector3(0.12, 0.085, 0.14), p.x)
	_mesh(s.stone.finish(rock), "SpringCleft")
	var moss := _shader(MOSS)
	moss.set_shader_parameter("cushions", true)
	moss.set_shader_parameter("season_tint", Vector3(0.74, 0.77, 0.70))
	_mesh(s.moss.finish(moss), "SpringMoss")
	var leaves := StandardMaterial3D.new()
	leaves.vertex_color_use_as_albedo = true
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(s.herbs.finish(leaves), "SpringMossShoots")
	_mesh(s.foliage.finish(_shader(BANK_LEAF)), "SpringClover")

## Low, broken groups frame the pools without masking their surface or the
## frog's landing. The larger plants stand farther up the bank.
func _dress_brook(s: SCULPT) -> void:
	var green := Color("7b9c43").srgb_to_linear()
	var lime := Color("a6b34b").srgb_to_linear()
	var bell := Color("c991b0").srgb_to_linear()
	for p: Vector2 in [Vector2(63.0, -42.65), Vector2(64.55, -42.88), Vector2(65.85, -42.8),
			Vector2(66.20, -41.85), Vector2(60.03, -41.95), Vector2(58.36, -41.83),
			Vector2(59.18, -39.12)]:
		for j in 3:
			var a := p.x * 2.4 + float(j) * 2.1
			var q := p + Vector2(cos(a), sin(a)) * (0.12 + float(j) * 0.10)
			var at := _ground(q) - Vector3.UP * 0.035
			GROWTH.moss(s, q, Vector2(0.22, 0.29), 0.14 + 0.025 * sin(a), a)
			s.tuft(at + Vector3.UP * 0.09, 0.16, a, green.lerp(lime, 0.35))
			if j == 1:
				GROWTH.clover(s, at + Vector3.UP * 0.09, 0.39, a, green.lerp(lime, 0.28))
			elif j == 2:
				s.bell(at + Vector3.UP * 0.07, 0.33, a, bell)
	for p: Vector2 in [Vector2(64.2, -43.1), Vector2(58.0, -41.6)]:
		s.fern(_ground(p), 0.49, p.x, green)

## Layers of low clover and moss fill the rising bank beyond the water.
## Nothing here enters the walking lane or stands in front of either pool.
func _dress_backdrop(s: SCULPT) -> void:
	var shade := Color("708b39").srgb_to_linear()
	var leaf := Color("92aa3f").srgb_to_linear()
	var sun := Color("b4bd53").srgb_to_linear()
	for p: Vector2 in [Vector2(58.1, -42.9), Vector2(59.3, -43.3), Vector2(60.4, -43.8),
			Vector2(62.8, -44.1), Vector2(64.0, -44.0), Vector2(65.3, -43.6), Vector2(66.6, -42.9),
			Vector2(67.0, -41.6), Vector2(66.2, -40.2), Vector2(67.2, -38.8)]:
		for j in 3:
			var a := p.x * 1.8 + float(j) * 2.39996
			var q := p + Vector2(cos(a), sin(a)) * (0.14 + 0.20 * float(j))
			var base := _ground(q) - Vector3.UP * 0.04
			GROWTH.moss(s, q, Vector2(0.29, 0.37), 0.13 + 0.04 * sin(a), a)
			if j == 0 or j == 2:
				GROWTH.clover(s, base + Vector3.UP * 0.09, 0.51 + 0.12 * sin(a), a,
					shade.lerp(sun, 0.50 + 0.20 * sin(a)))
			else:
				s.bell(base + Vector3.UP * 0.08, 0.34 + 0.06 * sin(a), a, Color("c992ad").srgb_to_linear())
			for k in 3:
				var b := a + float(k) * 2.1
				var at := q + Vector2(cos(b), sin(b)) * 0.19
				s.tuft(_ground(at) + Vector3.UP * 0.035, 0.10 + 0.025 * sin(b), b, shade.lerp(leaf, 0.65))
	for p: Vector2 in [Vector2(59.0, -42.8), Vector2(63.1, -43.4), Vector2(65.7, -43.4)]:
		s.mushroom(_ground(p), 0.24 + 0.035 * sin(p.x), p.x)

func _water_mesh(centre: Vector3, radii: Vector2) -> void:
	var s := SCULPT.Surface.new()
	var mid := s.vertex(centre)
	var rim := s.count
	for i in 64:
		var a := TAU * float(i) / 64.0
		var w := 1.0 + 0.04 * sin(3.0 * a + 0.4) + 0.025 * cos(5.0 * a - 0.4)
		s.vertex(centre + Vector3(cos(a) * radii.x * w * 1.03, 0.0, sin(a) * radii.y * w * 1.03))
	for i in 64:
		s.tri(mid, rim + i, rim + (i + 1) % 64)
	var material := _shader(WATER)
	material.set_shader_parameter("centre", Vector2(centre.x, centre.z))
	material.set_shader_parameter("radii", radii)
	material.set_shader_parameter("water_y", centre.y)
	_waters.append(material)
	_mesh(s.finish(material), "MirrorPool").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## A ribbon of damp soil follows the slope beneath each thin stream.
func _make_rill(points: Array, from_y: float, to_y: float, branch: bool) -> ShaderMaterial:
	var soil := SCULPT.Surface.new()
	var stream := SCULPT.Surface.new()
	var previous_soil := -1
	var previous_water := -1
	for i in 49:
		var t := float(i) / 48.0
		var scaled := t * float(points.size() - 1)
		var k := mini(int(scaled), points.size() - 2)
		var u := scaled - float(k)
		var a: Vector2 = points[k]
		var b: Vector2 = points[k + 1]
		var before: Vector2 = points[maxi(0, k - 1)]
		var after: Vector2 = points[mini(points.size() - 1, k + 2)]
		var p := a.cubic_interpolate(b, before, after, u)
		var side := Vector2(-(b - a).y, (b - a).x).normalized()
		var ground := GROUND.render_height(p.x, p.y)
		var h := ground + 0.055
		h = lerpf(from_y, h, smoothstep(0.05, 0.30, t))
		h = lerpf(h, to_y, smoothstep(0.75, 0.98, t))
		var width := 0.115 + 0.026 * sin(t * 23.0)
		var wide := width + 0.19 + maxf(0.0, h - ground) * 0.65
		var start := soil.count
		for j in 5:
			var across := (float(j) / 4.0) * 2.0 - 1.0
			var q := p + side * wide * across
			var y := lerpf(h + 0.018, GROUND.render_height(q.x, q.y) - 0.04, smoothstep(0.45, 1.0, absf(across)))
			y = _submerge(q, y)
			soil.vertex(Vector3(q.x, y, q.y))
		if previous_soil >= 0:
			for j in 4:
				soil.quad(previous_soil + j, start + j, start + j + 1, previous_soil + j + 1)
		previous_soil = start
		start = stream.count
		for j in 3:
			var q := p + side * width * (float(j) - 1.0)
			stream.vertex(Vector3(q.x, _submerge(q, h + 0.028), q.y), Vector2(float(j) * 0.5, t))
		if previous_water >= 0:
			for j in 2:
				stream.quad(previous_water + j, start + j, start + j + 1, previous_water + j + 1)
		previous_water = start
	var moss := _shader(MOSS)
	moss.set_shader_parameter("cushions", true)
	_mesh(soil.finish(moss), "RillBed")
	var material := _shader(RILL)
	material.set_shader_parameter("flow", 0.0 if branch else 1.0)
	_mesh(stream.finish(material), "RunningRill").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return material

func _metal(colour: Color, metallic := 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.metallic = metallic
	material.roughness = 0.42
	return material

func _sphere(at: Vector3, radius: float, height: float, material: Material, label: String, parent: Node3D = null) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = height
	shape.radial_segments = 16
	shape.rings = 8
	shape.material = material
	var item := _mesh(shape, label, parent)
	item.position = at
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return item

func _cone(at: Vector3, upper: float, lower: float, height: float, material: Material, label: String, parent: Node3D = null) -> void:
	var shape := CylinderMesh.new()
	shape.top_radius = upper
	shape.bottom_radius = lower
	shape.height = height
	shape.radial_segments = 20
	shape.material = material
	var item := _mesh(shape, label, parent)
	item.position = at

func _make_lantern() -> void:
	var post := SCULPT.new()
	var base := lantern()
	var copper := Color("9e7540").srgb_to_linear()
	post.tube(post.herbs, [base - Vector3.UP * 0.04, base + Vector3(-0.04, 1.35, 0.0),
		base + Vector3(0.08, 2.34, -0.20), LAMP + Vector3(-0.04, 0.47, 0.0), LAMP + Vector3(0.0, 0.30, 0.0)],
		[0.065, 0.048, 0.043, 0.035, 0.025], copper, 9, 6, 0.10)
	post.tube(post.herbs, [base + Vector3(0.0, 1.78, -0.06), base + Vector3(0.23, 2.05, -0.32),
		LAMP + Vector3(-0.12, 0.31, 0.01)], [0.026, 0.021, 0.012], copper.lightened(0.12), 7, 5)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.metallic = 0.55
	material.roughness = 0.43
	_mesh(post.herbs.finish(material), "BentLanternStand")
	var bronze := _metal(Color("966731"), 0.65)
	var glass := _metal(Color("ffc466"), 0.08)
	glass.emission_enabled = true
	glass.emission = Color("ffad43")
	glass.emission_energy_multiplier = 0.85
	_sphere(LAMP, 0.115, 0.29, glass, "AmberGlass")
	_cone(LAMP + Vector3.DOWN * 0.15, 0.13, 0.075, 0.055, bronze, "LanternFoot")
	var rails := SCULPT.new()
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.40
		var out := Vector3(cos(a), 0.0, sin(a)) * 0.112
		rails.tube(rails.herbs, [LAMP + out + Vector3.DOWN * 0.13, LAMP + out * 1.08,
			LAMP + out + Vector3.UP * 0.14], [0.011, 0.012, 0.010], Color("966731").srgb_to_linear(), 5, 3)
	_mesh(rails.herbs.finish(material), "LanternRim")
	_cap = Node3D.new()
	_cap.name = "HingedCap"
	_cap.position = LAMP + Vector3(0.16, 0.22, 0.0)
	add_child(_cap)
	_cone(Vector3(-0.16, -0.04, 0.0), 0.042, 0.20, 0.12, bronze, "LeafCap", _cap)
	_cone(Vector3(-0.16, -0.103, 0.0), 0.205, 0.205, 0.020, bronze, "CapRim", _cap)
	_lamp = OmniLight3D.new()
	_lamp.name = "AmberLight"
	_lamp.position = LAMP
	_lamp.light_color = Color("ffb74f")
	_lamp.light_energy = 0.40
	_lamp.light_specular = 0.20
	_lamp.omni_range = 2.7
	_lamp.omni_attenuation = 1.6
	add_child(_lamp)

func _make_lever() -> void:
	var at := diverter()
	var stone := SCULPT.new()
	stone.pebble(at + Vector3.DOWN * 0.05, Vector3(0.25, 0.17, 0.23), 1.7)
	stone.cushion(at + Vector3.UP * 0.035, Vector2(0.23, 0.20), 0.11, 2.1)
	var moss := _shader(MOSS)
	moss.set_shader_parameter("cushions", true)
	_mesh(stone.moss.finish(moss), "MossySpindle")
	var rock := StandardMaterial3D.new()
	rock.vertex_color_use_as_albedo = true
	rock.cull_mode = BaseMaterial3D.CULL_DISABLED
	rock.roughness = 0.86
	_mesh(stone.stone.finish(rock), "SpindleStone")
	_lever = Node3D.new()
	_lever.name = "TurningLeaf"
	_lever.position = at + Vector3.UP * 0.14
	add_child(_lever)
	var handle := SCULPT.new()
	var green := Color("a0b747").srgb_to_linear()
	handle.tube(handle.herbs, [Vector3.ZERO, Vector3(0.04, 0.19, 0.0), Vector3(0.12, 0.33, 0.0)],
		[0.031, 0.025, 0.014], green.darkened(0.22), 7, 4)
	handle.heart(Vector3(0.10, 0.26, 0.0), Vector3(0.17, 0.20, 0.03), 0.13, 0.035, green)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(handle.herbs.finish(paint), "LeafHandle", _lever)
	_mesh(handle.foliage.finish(_shader(LEAF)), "LeafPaddle", _lever)

## A trailing root links the walking-side spindle to the small leaf gate at
## the still pool. The gate lifts clear of the channel when the water flows.
func _make_gate() -> void:
	var linkage := SCULPT.new()
	var bronze := Color("94713a").srgb_to_linear()
	var trail: Array[Vector3] = []
	for p: Vector2 in [Vector2(60.8, -38.15), Vector2(60.65, -38.72), Vector2(60.31, -39.25),
			Vector2(60.15, -39.75), Vector2(60.15, -40.40)]:
		trail.append(_ground(p) + Vector3.UP * 0.04)
	linkage.tube(linkage.herbs, trail, [0.035, 0.029, 0.025, 0.020, 0.018], bronze, 6, 4)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.78
	_mesh(linkage.herbs.finish(paint), "RootLink")
	_gate = Node3D.new()
	_gate.name = "LeafGate"
	_gate.position = _ground(Vector2(60.15, -40.40)) + Vector3.UP * 0.07
	add_child(_gate)
	var blade := SCULPT.new()
	blade.heart(Vector3.ZERO, Vector3(0.05, 0.0, 0.38), 0.16, 0.045, Color("819c3b").srgb_to_linear())
	_mesh(blade.foliage.finish(_shader(LEAF)), "GateLeaf", _gate)

func _make_fern() -> void:
	_fern = Node3D.new()
	_fern.name = "MoonfernRoost"
	_fern.position = moonfern()
	add_child(_fern)
	var fronds := SCULPT.new()
	var pale := Color("a7c99e").srgb_to_linear()
	var jade := Color("719e78").srgb_to_linear()
	for i in 6:
		var a := 0.7 + float(i) * TAU / 6.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3.UP.cross(d)
		var size := 0.76 + 0.10 * sin(a * 2.4)
		var spine: Array[Vector3] = [Vector3.ZERO, d * size * 0.20 + Vector3.UP * size * 0.45,
			d * size * 0.61 + Vector3.UP * size * 0.71, d * size * 0.84 + Vector3.UP * size * 0.61]
		fronds.tube(fronds.herbs, spine, [0.023, 0.017, 0.010, 0.004], jade, 7, 5)
		for k in 5:
			var t := 0.20 + float(k) * 0.145
			var base := _fern_curve(spine, t)
			var reach := size * (0.28 - 0.027 * float(k))
			for sign_value: float in [-1.0, 1.0]:
				var direction := side * sign_value * reach + d * reach * 0.48 + Vector3.UP * reach * 0.12
				_fern_blade(fronds, base, direction, reach * 0.28, jade.lerp(pale, 0.42 + 0.07 * k))
	# A tightly curled central frond rises above the paired leaflets.
	var dir := Vector3(cos(0.7), 0.0, sin(0.7))
	var curl: Array = [Vector3.ZERO, Vector3.UP * 0.39, dir * 0.045 + Vector3.UP * 0.55]
	var radii: Array = [0.029, 0.024, 0.021]
	for i in 15:
		var t := float(i) / 14.0
		var a := -PI * 0.5 + t * TAU * 0.96
		var r := 0.17 * (1.0 - 0.82 * t)
		curl.append(dir * (0.19 + cos(a) * r) + Vector3.UP * (0.75 + sin(a) * r))
		radii.append(0.019 - 0.011 * t)
	fronds.tube(fronds.herbs, curl, radii, pale, 8, 3)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.76
	_mesh(fronds.herbs.finish(paint), "PaleCurledFronds", _fern)

static func _fern_curve(points: Array[Vector3], t: float) -> Vector3:
	var scaled := clampf(t, 0.0, 1.0) * float(points.size() - 1)
	var k := mini(int(scaled), points.size() - 2)
	return points[k].cubic_interpolate(points[k + 1], points[maxi(0, k - 1)],
		points[mini(points.size() - 1, k + 2)], scaled - float(k))

## Folded, rounded leaflets have a raised midrib and soft, tapering edges.
func _fern_blade(s: SCULPT, root: Vector3, direction: Vector3, width: float, tint: Color) -> void:
	var side := Vector3.UP.cross(direction).normalized()
	var previous := -1
	for i in 7:
		var t := float(i) / 6.0
		var w := width * maxf(0.004, pow(maxf(0.0, sin(t * PI)), 0.72))
		var mid := root + direction * t + Vector3.UP * width * 0.42 * sin(t * PI)
		var start := s.herbs.count
		s.herbs.vertex(mid - side * w, Vector2(0.0, t), tint.darkened(0.10))
		s.herbs.vertex(mid + Vector3.UP * w * 0.20, Vector2(0.5, t), tint.lightened(0.10))
		s.herbs.vertex(mid + side * w, Vector2(1.0, t), tint)
		if previous >= 0:
			for j in 2:
				s.herbs.quad(previous + j, start + j, start + j + 1, previous + j + 1)
		previous = start

## A splash may be emitted at either pool. Positions outside both are ignored.
func splash(p: Vector3 = MAIN, strength := 1.0) -> void:
	if not _built or not p.is_finite():
		return
	var centre := MAIN
	var radii := MAIN_RADII
	if Vector2(p.x - STILL.x, p.z - STILL.z).length() < Vector2(p.x - MAIN.x, p.z - MAIN.z).length():
		centre = STILL
		radii = STILL_RADII
	var q := Vector2((p.x - centre.x) / radii.x, (p.z - centre.z) / radii.y)
	if q.length() > 1.08:
		return
	var force := clampf(strength, 0.12, 1.4)
	var speeds := PackedVector3Array()
	for i in DROP_COUNT:
		var a := TAU * (float(i) + _rng.randf_range(-0.26, 0.26)) / DROP_COUNT
		var speed := _rng.randf_range(0.22, 0.72) * force
		speeds.append(Vector3(cos(a) * speed, _rng.randf_range(0.7, 1.2) * sqrt(force), sin(a) * speed))
	_waves[_slot] = {"point": Vector3(p.x, centre.y, p.z), "age": 0.0, "strength": force, "speed": speeds}
	_slot = (_slot + 1) % WAVE_COUNT

## The listener samples the last natural drop. Skipping one is fine. This
## is strictly a visual cue, never persisted and never driven by a landing.
func ambient_pool() -> Dictionary:
	# The handle can move between splashes. Remember the actual impact.
	return {"ring_id":_ring,"point":_rain_point,"diverted":_diverted,"second":_second}

func _make_drops() -> void:
	var shape := SphereMesh.new()
	shape.radius = 0.012
	shape.height = 0.029
	shape.radial_segments = 8
	shape.rings = 4
	shape.material = _metal(Color("a4ceb7"), 0.17)
	_drops = MultiMesh.new()
	_drops.transform_format = MultiMesh.TRANSFORM_3D
	_drops.mesh = shape
	_drops.instance_count = WAVE_COUNT * DROP_COUNT
	var item := MultiMeshInstance3D.new()
	item.name = "WaterBeads"
	item.multimesh = _drops
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)

func advance(delta: float, hour: float, _season: int) -> void:
	if not _built:
		return
	var dt := maxf(delta, 0.0)
	# A zero-duration call restores the exact saved state immediately.
	_flow = float(_diverted) if dt == 0.0 else move_toward(_flow, float(_diverted), dt * 0.85)
	_shade_amount = float(_shaded) if dt == 0.0 else move_toward(_shade_amount, float(_shaded), dt * 1.7)
	_growth = float(_roost) if dt == 0.0 else move_toward(_growth, float(_roost), dt * 0.75)
	_cap.rotation.z = lerpf(-1.08, 0.0, _shade_amount)
	_lever.rotation.z = lerpf(-0.62, 0.52, _flow)
	_gate.rotation.x = lerpf(0.0, -1.20, _flow)
	_fern.visible = _growth > 0.01
	_fern.scale = Vector3.ONE * maxf(0.01, smoothstep(0.0, 1.0, _growth))
	var evening := maxf(1.0 - smoothstep(6.0, 11.0, hour), smoothstep(15.0, 20.0, hour))
	_lamp.light_energy = (0.20 + 0.42 * evening) * lerpf(1.0, 0.34, _shade_amount)
	_branch.set_shader_parameter("flow", _flow)
	_drip_in -= dt
	if _drip_in <= 0.0:
		_drip_in = _rng.randf_range(4.2, 7.0)
		_rain_point = MAIN + Vector3(_rng.randf_range(-0.35, 0.35), 0.0, _rng.randf_range(-0.45, 0.45))
		splash(_rain_point, 0.22)
		_ring += 1
		_second = _flow > 0.8
		if _second:
			splash(STILL, 0.20)
	_tick += dt
	if _tick < 0.045 and dt > 0.0:
		return
	var wave_dt := _tick
	_tick = 0.0
	for water: ShaderMaterial in _waters:
		water.set_shader_parameter("shade_amount", _shade_amount)
		water.set_shader_parameter("growth", _growth)
		water.set_shader_parameter("morning", 1.0 - smoothstep(9.0, 15.0, hour))
	for i in WAVE_COUNT:
		var wave: Dictionary = _waves[i]
		var age := minf(float(wave.age) + wave_dt, WAVE_LIFE)
		wave.age = age
		var p: Vector3 = wave.point
		var power := float(wave.strength) if age < WAVE_LIFE else 0.0
		var data := Vector4(p.x, p.z, age / WAVE_LIFE, power)
		for water: ShaderMaterial in _waters:
			water.set_shader_parameter("wave%d" % i, data)
		_update_drops(i, wave, power)

func _update_drops(slot: int, wave: Dictionary, power: float) -> void:
	var p: Vector3 = wave.point
	var speeds: PackedVector3Array = wave.speed
	var age := float(wave.age)
	for j in DROP_COUNT:
		var pose := Transform3D(Basis.IDENTITY, Vector3(0.0, -100.0, 0.0))
		if power > 0.0 and j < speeds.size():
			var v := speeds[j]
			var y := v.y * age - 4.9 * age * age
			if y > 0.0:
				pose = Transform3D(Basis.IDENTITY, p + Vector3(v.x * age, y + 0.015, v.z * age))
		_drops.set_instance_transform(slot * DROP_COUNT + j, pose)
