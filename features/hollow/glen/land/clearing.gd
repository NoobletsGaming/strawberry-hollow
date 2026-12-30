extends Node3D
## The glen is authored in the same local frame as Sunrise. No state is saved
## here. The owner supplies clock, season and restoration when calling advance.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const GREENHOUSE := preload("res://features/hollow/glen/land/greenhouse_growth.gd")
const MOSS := preload("res://features/hollow/glen/land/greenhouse_moss.gdshader")
const BARK := preload("res://features/hollow/glen/land/greenhouse_bark.gdshader")
const LEAF := preload("res://features/hollow/glen/land/greenhouse_leaf.gdshader")
const POOL := preload("res://features/hollow/glen/land/pool.gdshader")
const SKY := preload("res://features/hollow/glen/land/sky.gdshader")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const BANK := preload("res://features/hollow/glen/land/fern_bank.gd")
const MEADOW_DRESS := preload("res://features/hollow/glen/land/meadow_dress.gd")
const REACH_MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const FLOOR := 2.20
const SEASONS := GROUND.SEASONS
const FIELD_PATH := GROUND.FIELD_PATH

var _ground: ShaderMaterial
var _cushions: ShaderMaterial
var _leaves: ShaderMaterial
var _lights: Array[OmniLight3D] = []
var _motes: MultiMesh
var _age := 0.0
var _mote_tick := 0.0
var _built := false
var _rng := RandomNumberGenerator.new()
var _field_gate: CollisionShape3D
var _field_seal: Node3D
var _field_growth: MeshInstance3D
var _fern_bank := BANK.new()
var _restoration := -1
var _season := -1
var _hour := -100.0

## Walking bounds. The short western entrance overlaps the main clearing.
static func contains(p: Vector3, restoration := 0) -> bool:
	if not p.is_finite():
		return false
	var core := p.x >= 34.5 and p.x <= 48.5 and p.z >= -43.0 and p.z <= -29.0
	var gate := p.x >= 31.5 and p.x <= 34.75 and p.z >= -36.95 and p.z <= -33.85
	var field := restoration >= 2 and Vector2(p.x, p.z).distance_to(_field_nearest(Vector2(p.x, p.z))) <= 1.0
	return core or gate or field or BANK.contains(p, restoration)

## Return a grounded position clear of the lip, including on an invalid load.
static func safe_point(p: Vector3, restoration := 0) -> Vector3:
	if not p.is_finite():
		return Vector3(35.3, FLOOR + 0.04, -35.4)
	var core := Vector3(clampf(p.x, 34.72, 48.25), FLOOR + 0.04, clampf(p.z, -42.75, -29.25))
	var gate := Vector3(clampf(p.x, 31.70, 34.72), FLOOR + 0.04, clampf(p.z, -36.72, -34.08))
	var result := core if Vector2(core.x - p.x, core.z - p.z).length_squared() < Vector2(gate.x - p.x, gate.z - p.z).length_squared() else gate
	if restoration >= 2:
		var xz := Vector2(p.x, p.z)
		var near := _field_nearest(xz)
		var offset := (xz - near).limit_length(0.72)
		var field := near + offset
		if field.distance_squared_to(xz) < Vector2(result.x, result.z).distance_squared_to(xz):
			result = Vector3(field.x, FLOOR + 0.04, field.y)
		var bank := BANK.safe_point(p, restoration)
		if Vector2(bank.x, bank.z).distance_squared_to(xz) < Vector2(result.x, result.z).distance_squared_to(xz):
			result = bank
	return result

## A pose on the overlook seat and the view it faces, in route coordinates.
## The owner can bind its normal sitting interaction to these markers.
static func field_seat() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(57.0, 2.91, -35.4))

static func field_view() -> Vector3:
	return Vector3(52.05, 2.15, -35.35)

static func resident() -> Vector3:
	return BANK.resident()

static func feeding() -> Vector3:
	return BANK.feeding()

static func bank_view() -> Vector3:
	return BANK.view()

## Verify the field join before building either set of collision shapes.
static func bank_seam_checks() -> bool:
	var entry := BANK.entry()
	var start := Vector2(entry.x, entry.z)
	if start.distance_to(_field_nearest(start)) > 1.0 or not BANK.contains(entry, 2):
		return false
	if BANK.contains(entry, 1) or BANK.opens_field_edge(Vector2(57.0, -35.4)):
		return false
	var outline := _field_outline()
	var centres: PackedVector2Array = outline.centers
	var outward: PackedVector2Array = outline.outward
	var openings := 0
	for i in centres.size() - 1:
		var a := centres[i] + outward[i] * 0.97
		var b := centres[i + 1] + outward[i + 1] * 0.97
		if BANK.opens_field_edge(a.lerp(b, 0.5)):
			openings += 1
	return openings >= 2 and contains(BANK.resident(), 2) and contains(BANK.feeding(), 2)

static func _field_nearest(point: Vector2) -> Vector2:
	return GROUND.field_nearest(point)

func setup() -> void:
	if _built:
		return
	assert(bank_seam_checks(), "The fern bank must join the restored field walk")
	_built = true
	_rng.seed = 270184
	_ground = _shader(MOSS)
	_cushions = _shader(MOSS)
	_cushions.set_shader_parameter("cushions", true)
	_leaves = _shader(LEAF)
	var bark := _shader(BARK)
	var pool := _shader(POOL)
	var herbs := _paint()
	var stone := _shader(preload("res://features/hollow/glen/land/stone.gdshader"))
	var sculpt := SCULPT.new()
	_terrain()
	_collision()
	_pool(pool)
	_border(sculpt)
	_garden(sculpt)
	MEADOW_DRESS.build(sculpt)
	_field_walk(sculpt, bark)
	_pond_plants(sculpt)
	_horizon(sculpt)
	_sky()
	_grass()
	_mesh(sculpt.moss.finish(_cushions), "VelvetBanks")
	_mesh(sculpt.wood.finish(bark), "LivingRoots")
	_mesh(sculpt.foliage.finish(_leaves), "CloverLeaves")
	_mesh(sculpt.herbs.finish(herbs), "FernAndStems")
	_mesh(sculpt.stone.finish(stone), "RiverStones")
	_fern_bank.name = "FernBank"
	add_child(_fern_bank)
	_fern_bank.setup()
	_lighting()
	_make_motes()
	advance(0.0, 8.0, 0, 0)

func _shader(program: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = program
	return material

func _paint() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.86
	return material

func _mesh(mesh: Mesh, label: String, parent: Node3D = null) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	(parent if parent else self).add_child(item)
	return item

## The playable floor stays level. Beyond the walking edge the turf rises
## into soft banks and falls into the little pool.
static func _height(x: float, z: float) -> float:
	return GROUND.height(x, z)

func _terrain() -> void:
	var surface := SCULPT.Surface.new()
	# The wide sheet continues beyond the visible bank to hide the world edge.
	_sheet(surface, 34.5, 62.0, -53.0, -21.0, false)
	_sheet(surface, 31.65, 34.5, -53.0, -37.40, false)
	_sheet(surface, 31.65, 34.5, -33.40, -21.0, false)
	_sheet(surface, 31.43, 34.5, -37.40, -33.40, true)
	_sheet(surface, 62.0, 80.0, -70.0, -6.0, false, 1.4)
	_sheet(surface, 31.65, 62.0, -70.0, -53.0, false, 1.4)
	_sheet(surface, 31.65, 62.0, -21.0, -6.0, false, 1.4)
	var ground := _mesh(surface.finish(_ground), "MossFloor")
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _sheet(surface: SCULPT.Surface, x0: float, x1: float, z0: float, z1: float, gate: bool, step := 0.40) -> void:
	var nx := ceili((x1 - x0) / step)
	var nz := ceili((z1 - z0) / step)
	var start := surface.count
	for ix in nx + 1:
		for iz in nz + 1:
			var x := lerpf(x0, x1, float(ix) / nx)
			var z := lerpf(z0, z1, float(iz) / nz)
			var y := 2.194 if gate else _height(x, z)
			# The high path brings its own finer turf through the old scenery.
			# Lower the underlay only inside that overlap so the two grids
			# never break through one another under a walking foot.
			if x > 65.55 and x < 80.0:
				var edge := smoothstep(65.55, 67.48, x)
				var lane := 1.0 - smoothstep(1.55, 3.20, absf(z + 35.44))
				y -= maxf(lane * edge, smoothstep(68.9, 70.6, x)) * 0.135
			surface.vertex(Vector3(x, y, z))
	for ix in nx:
		for iz in nz:
			var a := start + ix * (nz + 1) + iz
			surface.quad(a, a + nz + 1, a + nz + 2, a + 1)

func _collision() -> void:
	var body := StaticBody3D.new()
	body.name = "GlenGround"
	add_child(body)
	_box(body, Vector3(41.5, FLOOR - 0.25, -36), Vector3(14, 0.5, 14))
	_box(body, Vector3(33.125, FLOOR - 0.25, -35.4), Vector3(3.25, 0.5, 3.10))
	# These sit inside the roots and stones around the walking edge.
	_box(body, Vector3(41.5, 3.1, -28.85), Vector3(14.5, 4.0, 0.30))
	_box(body, Vector3(41.5, 3.1, -43.15), Vector3(14.5, 4.0, 0.30))
	# The north-bank opening has a reversible root seal.
	_box(body, Vector3(48.65, 3.1, -34.60), Vector3(0.30, 4.0, 11.5))
	_box(body, Vector3(48.65, 3.1, -42.90), Vector3(0.30, 4.0, 0.50))
	_field_gate = _box(body, Vector3(48.65, 3.1, -41.5), Vector3(0.30, 4.0, 2.30))
	_box(body, Vector3(34.35, 3.1, -31.35), Vector3(0.30, 4.0, 5.0))
	_box(body, Vector3(34.35, 3.1, -39.975), Vector3(0.30, 4.0, 6.05))
	# Short overlapping strips and round joins follow the bank path.
	for i in FIELD_PATH.size() - 1:
		var a: Vector2 = FIELD_PATH[i]
		var b: Vector2 = FIELD_PATH[i + 1]
		var d := b - a
		var m := a.lerp(b, 0.5)
		var strip := _box(body, Vector3(m.x, FLOOR - 0.25, m.y), Vector3(d.length(), 0.5, 2.14))
		strip.rotation.y = -atan2(d.y, d.x)
	for point: Vector2 in FIELD_PATH:
		var join := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 1.07
		cylinder.height = 0.5
		join.shape = cylinder
		join.position = Vector3(point.x, FLOOR - 0.25, point.y)
		body.add_child(join)
	# The stone seat is solid. Its moss cap sits at the seating marker.
	_box(body, Vector3(57.55, 2.52, -35.4), Vector3(1.05, 0.68, 1.70))
	_field_edge_collision(body)

func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> CollisionShape3D:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = at
	body.add_child(collider)
	return collider

func _pool(material: ShaderMaterial) -> void:
	var surface := SCULPT.Surface.new()
	var center := Vector3(52.05, 1.98, -35.35)
	var mid := surface.vertex(center)
	var rim := surface.count
	for i in 64:
		var a := TAU * float(i) / 64.0
		var r := 1.02 + 0.025 * sin(a * 5.0) + 0.018 * cos(a * 8.0)
		surface.vertex(center + Vector3(2.8 * cos(a) * r, 0.0, 3.55 * sin(a) * r))
	for i in 64:
		surface.tri(mid, rim + i, rim + (i + 1) % 64)
	var pool := _mesh(surface.finish(material), "StillwaterPool")
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _border(s: SCULPT) -> void:
	# The trunks taper into real branching crowns. Their roots and branches
	# share the same sculpted bark as the rest of the bank.
	var trees: Array[Vector4] = [
		Vector4(36.5, -26.9, 0.91, 1.0), Vector4(49.9, -27.7, 1.08, 4.4),
		Vector4(58.8, -29.2, 0.95, 2.8), Vector4(61.6, -41.8, 1.17, 5.0),
		Vector4(51.0, -46.0, 1.02, 1.7), Vector4(37.2, -45.5, 1.13, 5.8),
		Vector4(68.8, -32.2, 1.10, 3.4),
	]
	for mark: Vector4 in trees:
		var base := Vector3(mark.x, _height(mark.x, mark.y) - 0.14, mark.y)
		_tree(s, base, mark.z, mark.w)
	# A swept arch on the far bank, beyond the restoration hollow.
	s.tube(s.wood, [Vector3(50.2, 2.1, -31.0), Vector3(50.7, 3.5, -30.6),
		Vector3(52.2, 4.0, -30.3), Vector3(54.3, 2.15, -29.6)],
		[0.44, 0.51, 0.37, 0.10], Color.WHITE, 11, 7, 0.16)
	for i in 102:
		var x: float
		var z: float
		var side := i % 3
		if side == 0:
			x = _rng.randf_range(34.1, 49.1)
			z = _rng.randf_range(-29.0, -27.4)
		elif side == 1:
			x = _rng.randf_range(34.1, 49.3)
			z = _rng.randf_range(-44.7, -43.1)
		else:
			x = _rng.randf_range(48.9, 50.3)
			z = _rng.randf_range(-43.2, -28.6)
		var at := Vector3(x, _height(x, z) - 0.07, z)
		if _field_distance(Vector2(x, z)) < 1.65:
			continue
		var rad := _rng.randf_range(0.36, 0.88)
		var tall := _rng.randf_range(0.16, 0.63)
		s.cushion(at, Vector2(rad * _rng.randf_range(0.9, 1.45), rad), tall, i * 1.7)
		if i % 4 == 0:
			var rock := at - Vector3.UP * 0.13
			s.pebble(rock, Vector3(rad * 1.23, tall * 0.90, rad * 0.88), i)
	# Low stones follow the outside of the pool, leaving its surface visible.
	for i in 36:
		var a := TAU * float(i) / 36.0
		var x := 52.05 + 2.78 * cos(a)
		var z := -35.35 + 3.52 * sin(a)
		var r := _rng.randf_range(0.09, 0.30)
		s.pebble(Vector3(x, _height(x, z) - 0.025, z), Vector3(r * 1.2, r * 0.62, r), a)
	# The western lip leaves a generous opening into Sunrise.
	for i in 32:
		var z := _rng.randf_range(-43.3, -37.3) if i % 2 == 0 else _rng.randf_range(-33.5, -28.8)
		var x := _rng.randf_range(33.5, 34.35)
		var at := Vector3(x, _height(x, z) - 0.07, z)
		s.cushion(at, Vector2(_rng.randf_range(0.32, 0.70), _rng.randf_range(0.42, 0.85)),
			_rng.randf_range(0.18, 0.52), i * 2.3)

static func _field_distance(p: Vector2) -> float:
	return p.distance_to(_field_nearest(p))

func _field_walk(s: SCULPT, bark: ShaderMaterial) -> void:
	# An old root holds the entrance closed until the hollow is restored.
	_field_seal = Node3D.new()
	_field_seal.name = "UnrestoredRoot"
	add_child(_field_seal)
	var seal := SCULPT.new()
	seal.tube(seal.wood, [Vector3(50.5, 2.65, -43.7), Vector3(49.5, 2.70, -42.6),
		Vector3(48.95, 2.64, -41.5), Vector3(49.5, 2.55, -40.3)],
		[0.40, 0.44, 0.38, 0.07], Color.WHITE, 11, 6, 0.16)
	seal.tube(seal.wood, [Vector3(49.65, 2.70, -42.6), Vector3(48.75, 2.45, -42.0),
		Vector3(48.3, 2.18, -41.2)], [0.21, 0.16, 0.02], Color.WHITE, 8, 5, 0.1)
	seal.cushion(Vector3(49.05, 2.91, -41.55), Vector2(0.40, 0.76), 0.18, 1.9)
	_mesh(seal.wood.finish(bark), "CrossingRoot", _field_seal)
	_mesh(seal.moss.finish(_cushions), "RootMoss", _field_seal)
	_field_edge(s)
	# The broad root arch stands at the bend, behind the brook's camera views.
	# Its feet and crown stay outside the walking and sight corridors.
	s.tube(s.wood, [Vector3(56.40, _height(56.40, -42.25) - 0.18, -42.25),
		Vector3(56.65, 5.15, -41.15), Vector3(56.65, 6.30, -38.35),
		Vector3(56.90, 5.55, -35.35), Vector3(57.15, _height(57.15, -33.75) - 0.15, -33.75)],
		[0.43, 0.49, 0.46, 0.39, 0.17], Color.WHITE, 12, 6, 0.16)
	s.tube(s.wood, [Vector3(56.65, 5.15, -41.15), Vector3(56.30, 4.75, -41.72),
		Vector3(55.98, _height(55.98, -42.65) - 0.10, -42.65)],
		[0.19, 0.13, 0.025], Color.WHITE, 8, 5, 0.1)
	s.cushion(Vector3(56.65, 6.62, -38.30), Vector2(0.45, 1.10), 0.18, 2.3)
	s.cushion(Vector3(56.87, 5.93, -36.35), Vector2(0.39, 0.62), 0.16, 3.1)
	_field_seat_rock(s)
	for i in 16:
		var t := float(i) / 15.0
		var x := lerpf(58.7, 59.3, t) + 0.3 * sin(i * 2.1)
		var z := lerpf(-38.0, -32.8, t)
		s.cushion(Vector3(x, _height(x, z) - 0.07, z), Vector2(0.48, 0.57), 0.32, i)
	# Broken fragments and low ferns mark the bends without crowding the walk.
	for i in range(1, FIELD_PATH.size() - 1):
		var a: Vector2 = FIELD_PATH[i]
		var b: Vector2 = FIELD_PATH[i + 1]
		var direction := (b - a).normalized()
		var side := Vector2(-direction.y, direction.x)
		for sign_value: float in [-1.0, 1.0]:
			for j in 3:
				var p := a.lerp(b, (float(j) + 0.5) / 3.0) + side * sign_value * _rng.randf_range(1.42, 1.80)
				var basin := Vector2((p.x - 52.05) / 2.80, (p.y + 35.35) / 3.55).length()
				if basin < 1.10:
					continue
				var at := Vector3(p.x, _height(p.x, p.y), p.y)
				s.cushion(at - Vector3.UP * 0.06, Vector2(0.39, 0.45), _rng.randf_range(0.17, 0.34), i + j)
				GREENHOUSE.clover(s, at, _rng.randf_range(0.32, 0.53), _rng.randf() * TAU, Color("92b83e").srgb_to_linear())
				if j == 1:
					s.fern(at, 0.72, _rng.randf() * TAU, Color("7ba437").srgb_to_linear())
	# These new flowers appear with the restored bank.
	var growth := SCULPT.new()
	for i in 24:
		var a: Vector2 = FIELD_PATH[1 + i % (FIELD_PATH.size() - 2)]
		var b: Vector2 = FIELD_PATH[2 + i % (FIELD_PATH.size() - 2)]
		var d := (b - a).normalized()
		var side := Vector2(-d.y, d.x) * (1.0 if i % 2 == 0 else -1.0)
		var p := a.lerp(b, _rng.randf()) + side * _rng.randf_range(1.50, 2.05)
		var basin := Vector2((p.x - 52.05) / 2.80, (p.y + 35.35) / 3.55).length()
		if basin < 1.10 or BANK.contains(Vector3(p.x, FLOOR, p.y), 2):
			continue
		growth.bloom(Vector3(p.x, _height(p.x, p.y), p.y), _rng.randf_range(0.22, 0.40), i)
	_field_growth = _mesh(growth.herbs.finish(_paint()), "FlowersOnTheRestoredBank")

## A low, weathered seat with a soft moss cushion. Its top remains at the
## seated marker, while the irregular sides catch the light in thin strata.
func _field_seat_rock(s: SCULPT) -> void:
	var rings := [[0.94, 2.08], [1.00, 2.28], [1.03, 2.40], [1.01, 2.49],
		[0.99, 2.56], [0.96, 2.65], [0.89, 2.74], [0.74, 2.81], [0.42, 2.84], [0.02, 2.85]]
	var dark := Color("665747").srgb_to_linear()
	var light := Color("aa9874").srgb_to_linear()
	var last := -1
	var sides := 40
	for i in rings.size():
		var start := s.stone.count
		for j in sides:
			var a := TAU * float(j) / sides
			var w := float(rings[i][0]) * (1.0 + 0.055 * sin(3.0 * a + 1.7) + 0.035 * cos(7.0 * a))
			var h := float(rings[i][1]) + 0.015 * sin(a * 3.0 + 0.5) * w
			var strata := 0.45 + 0.23 * sin(h * 56.0 + sin(a * 4.0)) + 0.12 * sin(a * 9.0 + i)
			s.stone.vertex(Vector3(57.55 + cos(a) * 0.76 * w, h, -35.4 + sin(a) * 1.07 * w),
				Vector2(float(j) / sides, float(i) / rings.size()), dark.lerp(light, clampf(strata, 0.0, 1.0)))
		if last >= 0:
			for j in sides:
				var n := (j + 1) % sides
				s.stone.quad(last + j, start + j, start + n, last + n)
		last = start
	var mid := s.stone.vertex(Vector3(57.55, 2.85, -35.4), Vector2.ZERO, dark.lerp(light, 0.63))
	for j in sides:
		s.stone.tri(mid, last + (j + 1) % sides, last + j)
	s.cushion(Vector3(57.47, 2.79, -35.4), Vector2(0.67, 0.96), 0.15, 4.2)
	var moss := Color("88a43b").srgb_to_linear()
	for j in 8:
		var a := TAU * float(j) / 8.0 + 0.16
		var at := Vector3(57.55 + 0.64 * cos(a), 2.72 + 0.025 * sin(a * 3.0), -35.4 + 0.89 * sin(a))
		s.cushion(at, Vector2(0.15, 0.22), 0.08 + 0.025 * sin(a), a)
		s.tuft(at + Vector3.UP * 0.045, 0.12, a, moss)
	# The turf climbs around the foot, breaking the line with patches of
	# soft soil. Leave the approach and the centre of the seat clear.
	for j in 17:
		var a := float(j)*TAU/17.0
		var p := Vector2(57.55 + cos(a)*0.78, -35.4 + sin(a)*1.06)
		var at := Vector3(p.x, _height(p.x,p.y)-.036, p.y)
		var h := .125+.046*sin(5.0*a)
		s.cushion(at,Vector2(.19+.042*sin(a*7.0),.25),h,a*2.0)
		s.tuft(at+Vector3.UP*(h-.02),.085+.06*cos(a*3),a,moss)
	# Small flowers grow behind the seat, clear of the sitting pose.
	for j in 3:
		var at := Vector3(58.20 + float(j) * 0.09, 2.31, -35.8 + float(j) * 0.28)
		s.bell(at, 0.32 + 0.06 * sin(j * 2.0), j * 2.4, Color("d49ac2").srgb_to_linear())

## Outward normals trace both banks and the rounded end of the walk. The
## centre line starts at the opening in the glen's eastern edge.
static func _field_outline() -> Dictionary:
	var route := PackedVector2Array()
	var first: Vector2 = FIELD_PATH[0]
	var next: Vector2 = FIELD_PATH[1]
	route.append(first.lerp(next, (48.65 - first.x) / (next.x - first.x)))
	for i in FIELD_PATH.size() - 1:
		var a: Vector2 = route[-1] if i == 0 else FIELD_PATH[i]
		var b: Vector2 = FIELD_PATH[i + 1]
		var steps := ceili(a.distance_to(b) / 0.48)
		for j in range(1, steps + 1):
			route.append(a.lerp(b, float(j) / steps))
	var normals := PackedVector2Array()
	for i in route.size():
		var before := (route[i] - route[maxi(i - 1, 0)]).normalized()
		var after := (route[mini(i + 1, route.size() - 1)] - route[i]).normalized()
		var tangent := (before + after).normalized()
		normals.append(Vector2(-tangent.y, tangent.x))
	var centers := PackedVector2Array()
	var outward := PackedVector2Array()
	for i in route.size():
		centers.append(route[i])
		outward.append(normals[i])
	var end := route[route.size() - 1]
	var side := normals[normals.size() - 1]
	var forward := Vector2(side.y, -side.x)
	for j in range(1, 11):
		var angle := PI * float(j) / 10.0
		centers.append(end)
		outward.append(side * cos(angle) + forward * sin(angle))
	for i in range(route.size() - 2, -1, -1):
		centers.append(route[i])
		outward.append(-normals[i])
	return {"centers": centers, "outward": outward}

func _field_edge_collision(body: StaticBody3D) -> void:
	var outline := _field_outline()
	var centers: PackedVector2Array = outline.centers
	var outward: PackedVector2Array = outline.outward
	var faces := PackedVector3Array()
	for i in centers.size() - 1:
		var a := centers[i] + outward[i] * 0.97
		var b := centers[i + 1] + outward[i + 1] * 0.97
		if BANK.opens_field_edge(a.lerp(b, 0.5)):
			continue
		var low_a := Vector3(a.x, FLOOR - 0.10, a.y)
		var low_b := Vector3(b.x, FLOOR - 0.10, b.y)
		var high_a := Vector3(a.x, FLOOR + 4.2, a.y)
		var high_b := Vector3(b.x, FLOOR + 4.2, b.y)
		for vertex: Vector3 in [low_a, low_b, high_a, high_a, low_b, high_b]:
			faces.append(vertex)
	var wall := ConcavePolygonShape3D.new()
	wall.backface_collision = true
	wall.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.name = "FieldWalkBanks"
	shape.shape = wall
	body.add_child(shape)

func _field_edge(s: SCULPT) -> void:
	var outline := _field_outline()
	var centers: PackedVector2Array = outline.centers
	var outward: PackedVector2Array = outline.outward
	# A low, rounded shoulder keeps the walk visible from the close camera.
	var offsets := [0.70, 0.87, 1.10, 1.37, 1.63, 1.92, 2.15]
	var heights := [-0.05, -0.015, 0.035, 0.13, 0.20, 0.09, -0.07]
	var previous := -1
	for i in centers.size():
		var start := s.moss.count
		var amplitude := 0.98 + 0.16 * sin(float(i) * 0.59) + 0.09 * cos(float(i) * 1.19)
		# Lower the lip at the approach to the fern walk so the close camera
		# can see the ground and the walker through the opening.
		amplitude *= 1.0 - 0.70 * smoothstep(54.8, 56.8, centers[i].x)
		for j in offsets.size():
			var p := centers[i] + outward[i] * float(offsets[j])
			var y := lerpf(FLOOR, _height(p.x, p.y), smoothstep(1.10, 2.15, offsets[j]))
			# The seat faces the path, with a low lip in front of it.
			var seat := 1.0 - smoothstep(0.9, 1.7, p.distance_to(Vector2(57.4, -35.4)))
			y += float(heights[j]) * amplitude * (1.0 - 0.80 * seat)
			s.moss.vertex(Vector3(p.x, y, p.y))
		var edge := centers[i] + outward[i] * 0.97
		if previous >= 0:
			var before := centers[i - 1] + outward[i - 1] * 0.97
			if not BANK.opens_field_edge(before.lerp(edge, 0.5)):
				for j in offsets.size() - 1:
					s.moss.quad(previous + j, start + j, start + j + 1, previous + j + 1)
		previous = start
		if BANK.opens_field_edge(edge):
			continue
		var crest := centers[i] + outward[i] * 1.63
		var seat := 1.0 - smoothstep(0.9, 1.7, crest.distance_to(Vector2(57.4, -35.4)))
		var y := lerpf(FLOOR, _height(crest.x, crest.y), smoothstep(1.10, 2.15, 1.63))
		y += 0.20 * amplitude * (1.0 - 0.80 * seat)
		var at := Vector3(crest.x, y - 0.015, crest.y)
		if i % 3 == 0:
			s.tuft(at, 0.13 + 0.045 * sin(float(i)), i * 1.7, Color("a4aa43").srgb_to_linear())
		# Low warm cushions gather under the arch, away from the walking lane.
		if i % 2 == 0 and crest.x > 54.3 and crest.x < 57.8 and seat < 0.45:
			s.cushion(at - Vector3.UP * 0.045, Vector2(0.20, 0.25), 0.11, float(i))
			s.tuft(at + Vector3.UP * 0.055, 0.11, float(i) * 2.4, Color("b4b84c").srgb_to_linear())
			if i % 4 == 0:
				GREENHOUSE.clover(s, at + Vector3.UP * 0.045, 0.30, float(i) * 1.7, Color("9caf43").srgb_to_linear())

func _tree(s: SCULPT, base: Vector3, vigor: float, turn: float, far := false) -> void:
	var dir := Vector3(cos(turn), 0.0, sin(turn))
	var side := Vector3.UP.cross(dir)
	var trunk: Array[Vector3] = [
		base - Vector3.UP * 0.34,
		base + (dir * 0.16 + Vector3.UP * 2.0) * vigor,
		base + (dir * 0.76 + side * 0.29 + Vector3.UP * 5.2) * vigor,
		base + (dir * 1.42 - side * 0.36 + Vector3.UP * 8.4) * vigor,
		base + (dir * 2.05 + side * 0.38 + Vector3.UP * 12.6) * vigor,
	]
	s.tube(s.wood, trunk, [1.46 * vigor, 1.08 * vigor, 0.76 * vigor, 0.43 * vigor, 0.035],
		Color.WHITE, 15, 7, 0.22, 3.7 * vigor)
	if not far:
		for j in 6:
			var a := turn + float(j) * TAU / 6.0 + 0.16 * sin(float(j) * 2.4)
			var d := Vector3(cos(a), 0.0, sin(a))
			var cross := Vector3.UP.cross(d)
			var end := base + d * (2.7 + 0.55 * sin(a * 3.1)) * vigor
			end.y = _height(end.x, end.z) - 0.16
			var bend := base + (d * 1.15 + cross * 0.25) * vigor
			bend.y = maxf(base.y, _height(bend.x, bend.z)) + 0.28 * vigor
			if _field_distance(Vector2(bend.x, bend.z)) < 1.3 or _field_distance(Vector2(end.x, end.z)) < 1.3:
				continue
			if not _bank_root_clear(bend, end):
				continue
			s.tube(s.wood, [base + Vector3.UP * 1.5 * vigor, bend, end],
				[0.63 * vigor, 0.40 * vigor, 0.025], Color.WHITE, 10, 6, 0.17, 1.8 * vigor)
			if j % 2 == 0:
				var fork := end + cross * 0.48 * vigor
				fork.y = _height(fork.x, fork.z) - 0.16
				if _bank_root_clear(bend, fork):
					s.tube(s.wood, [bend, bend.lerp(fork, 0.55) + Vector3.UP * 0.08, fork],
						[0.20 * vigor, 0.11 * vigor, 0.012], Color.WHITE, 7, 4, 0.11)
	var starts: Array[Vector3] = [
		trunk[1].lerp(trunk[2], 0.72), trunk[2], trunk[2].lerp(trunk[3], 0.60),
		trunk[3], trunk[3].lerp(trunk[4], 0.64),
	]
	var leaf_a := Color("648f3d").srgb_to_linear()
	var leaf_b := Color("96af42").srgb_to_linear()
	for j in 5:
		var a := turn + float(j) * 2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var cross := Vector3.UP.cross(d)
		var origin := starts[j]
		var elbow := origin + (d * 1.08 + Vector3.UP * 0.72) * vigor
		var fork := origin + (d * (2.22 + 0.26 * sin(a)) + cross * 0.28 + Vector3.UP * 1.65) * vigor
		var tip := origin + (d * (3.35 + 0.48 * cos(a * 1.8)) + cross * 0.39 + Vector3.UP * 2.05) * vigor
		s.tube(s.wood, [origin, elbow, fork, tip],
			[0.46 * vigor, 0.32 * vigor, 0.17 * vigor, 0.025], Color.WHITE, 9, 5, 0.14, 1.5 * vigor)
		var branch_tint := leaf_a.lerp(leaf_b, 0.25 + 0.58 * (0.5 + 0.5 * sin(a * 1.3)))
		GREENHOUSE.spray(s, tip, 1.85 * vigor, a, branch_tint)
		if not far or j % 2 == 0:
			var twig := fork + cross * 0.82 * vigor + Vector3.UP * 0.37 * vigor
			s.tube(s.wood, [elbow, fork + cross * 0.33 * vigor, twig],
				[0.18 * vigor, 0.10 * vigor, 0.018], Color.WHITE, 7, 4, 0.12)
			GREENHOUSE.spray(s, twig, 1.47 * vigor, a + 1.8, branch_tint)
	GREENHOUSE.spray(s, trunk[4], 2.05 * vigor, turn + 0.8, leaf_b)

## Keep exposed roots and their forks out of the restored walking corridor.
## The extra space also protects the camera when looking down the bank.
static func _bank_root_clear(a: Vector3, b: Vector3) -> bool:
	for j in 9:
		var p := a.lerp(b, float(j) / 8.0)
		if REACH_MAP.clear_plant(Vector2(p.x, p.z)):
			return false
		if p.x < 55.0 or p.x > 68.0:
			continue
		var q := Vector2(p.x, p.z)
		# Keep roots clear of both pools and the flower beside the still one.
		var still := (q - Vector2(59.3, -40.4)) / Vector2(1.13, 1.25)
		var main := (q - Vector2(63.8, -40.5)) / Vector2(1.23, 1.58)
		if still.length_squared() < 1.0 or main.length_squared() < 1.0 or q.distance_to(Vector2(59.83, -40.59)) < 0.72:
			return false
		var near := BANK._nearest(q)
		if float(near.distance) < float(near.width) + 0.72:
			return false
	return true

func _horizon(s: SCULPT) -> void:
	# Far trees break up the sky between the rising clover slopes.
	for mark: Vector4 in [
		Vector4(66, -51, 1.25, 1.0), Vector4(68, -38, 1.22, 4.4),
		Vector4(67, -23, 1.32, 0.7), Vector4(55, -13, 1.20, 2.2),
		Vector4(41, -14, 1.30, 4.7), Vector4(43, -58, 1.22, 5.5),
		Vector4(56, -59, 1.18, 4.2),
	]:
		var base := Vector3(mark.x, _height(mark.x, mark.y) - 0.20, mark.y)
		_tree(s, base, mark.z, mark.w, true)
	_grove(s)
	_verge(s)

func _sky() -> void:
	# The sky surrounds the glen. Sunrise and the western grove remain in
	# front of the distant arc, including when the walker turns back.
	var dome := SCULPT.Surface.new()
	_sky_band(dome, -PI, PI, -0.30, 0.73, 128, 15)
	_sky_band(dome, -PI, PI, 0.73, PI * 0.5 - 0.001, 96, 12)
	var sky := _mesh(dome.finish(_shader(SKY)), "SkyBeyondTheGrove")
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _sky_band(surface: SCULPT.Surface, a0: float, a1: float, e0: float, e1: float, across: int, up: int) -> void:
	var origin := Vector3(43.0, 3.0, -36.0)
	var start := surface.count
	for i in across + 1:
		var a := lerpf(a0, a1, float(i) / across)
		for j in up + 1:
			var e := lerpf(e0, e1, float(j) / up)
			surface.vertex(origin + Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e)) * 110.0)
	for i in across:
		for j in up:
			var a := start + i * (up + 1) + j
			surface.quad(a, a + up + 1, a + up + 2, a + 1)

func _grove(s: SCULPT) -> void:
	# Broad clovers overlap at different depths. Keep the path and its camera
	# sightline free, and let their lit undersides frame the distant trunks.
	var places: Array[Vector3] = [
		Vector3(35.5, -26.5, 1.45), Vector3(38.4, -26.9, 1.78),
		Vector3(41.6, -26.8, 1.48), Vector3(45.5, -26.9, 1.68),
		Vector3(49.0, -27.8, 1.85), Vector3(52.5, -28.1, 2.05),
		Vector3(56.0, -29.4, 1.58), Vector3(59.6, -28.1, 1.85),
		Vector3(35.5, -45.1, 1.55), Vector3(39.4, -45.0, 1.72),
		Vector3(43.0, -45.7, 1.55), Vector3(46.4, -45.2, 1.84),
		Vector3(50.6, -45.5, 1.65), Vector3(54.5, -44.3, 1.55),
		Vector3(56.8, -44.6, 1.58), Vector3(57.1, -45.3, 1.75),
		Vector3(60.2, -34.0, 1.65), Vector3(59.9, -30.5, 1.55),
		Vector3(49.9, -31.4, 1.12), Vector3(52.6, -29.9, 1.25),
		Vector3(54.0, -30.0, 1.05), Vector3(50.4, -38.8, 0.95),
		Vector3(62.8, -33.4, 2.10), Vector3(66.5, -45.2, 2.20),
		Vector3(61.7, -44.8, 2.12), Vector3(57.7, -48.5, 2.05),
		Vector3(52.7, -49.4, 2.10), Vector3(46.5, -49.6, 2.15),
		Vector3(40.5, -49.7, 2.10), Vector3(35.9, -49.0, 1.95),
		Vector3(61.8, -25.5, 2.15), Vector3(56.3, -24.2, 2.05),
		Vector3(51.1, -23.1, 2.00), Vector3(45.0, -22.7, 2.10),
		Vector3(39.8, -22.8, 2.00), Vector3(34.8, -23.1, 1.95),
	]
	var lime := Color("94af3d").srgb_to_linear()
	var jade := Color("568c3e").srgb_to_linear()
	for i in places.size():
		var mark := places[i]
		var at := Vector3(mark.x, _height(mark.x, mark.y) - 0.05, mark.y)
		var turn := float(i) * 2.39996
		GREENHOUSE.umbrella(s, at, mark.z, turn, jade.lerp(lime, 0.30 + 0.60 * (0.5 + 0.5 * sin(turn))))
		if i % 3 == 0:
			s.fern(at + Vector3(0.48, 0.0, -0.24), mark.z * 0.56, turn,
				Color("77a23e").srgb_to_linear())
			GREENHOUSE.flower(s, at + Vector3(-0.43, 0.02, 0.35), mark.z * 0.30, turn, Color("d69caf").srgb_to_linear())
	# The low clover roof catches the light above the west entrance.
	for place: Vector3 in [Vector3(33.5, -32.1, 2.25), Vector3(33.7, -38.6, 2.30)]:
		var root := Vector3(place.x, _height(place.x, place.y) - 0.04, place.y)
		var turn := -PI * 0.5 if place.y > -35.0 else PI * 0.5
		GREENHOUSE.umbrella(s, root, place.z, turn, lime.lerp(jade, 0.27))
	# Two broad leaf roofs frame the glen. Their stems sit beyond the beds and
	# their leaves remain above the path and the interaction sightlines.
	for place: Vector3 in [Vector3(38.04, -29.29, 2.30), Vector3(42.80, -42.15, 2.35)]:
		var root := Vector3(place.x, _height(place.x, place.y) - 0.035, place.y)
		var turn := -PI * 0.5 if place.y > -35.0 else PI * 0.5
		GREENHOUSE.umbrella(s, root, place.z, turn, lime.lerp(jade, 0.22))
	# More distant, overlapping leaves rise over the wooded slopes. Different
	# heights and offsets keep the skyline irregular in an upward view.
	var distant: Array[Vector3] = []
	for row in 3:
		for j in 8:
			var x := 63.0 + float(row) * 6.0 + 0.9 * sin(j * 2.4 + row)
			var z := -58.0 + float(j) * 5.7 + 1.0 * cos(j * 1.7 - row)
			# Leave the brook and its frog's jump clear of giant petioles.
			if row == 0 and j == 3:
				x = 66.98
				z = -42.70
			distant.append(Vector3(x, z, 3.2 + float(row) * 0.8 + 0.32 * sin(j * 2.1)))
	for row in 2:
		for j in 7:
			var x := 34.5 + float(j) * 5.0 + 0.9 * sin(j * 1.8 + row)
			var north := -55.0 - float(row) * 7.0 + 0.8 * cos(j * 2.3)
			var south := -17.0 + float(row) * 6.0 + 0.8 * sin(j * 1.9)
			distant.append(Vector3(x, north, 3.4 + float(row) * 0.9))
			distant.append(Vector3(x + 1.7, south, 3.6 + float(row) * 0.8))
	for i in distant.size():
		var mark := distant[i]
		if REACH_MAP.clear_plant(Vector2(mark.x,mark.y)):
			continue
		var at := Vector3(mark.x, _height(mark.x, mark.y) - 0.07, mark.y)
		GREENHOUSE.umbrella(s, at, mark.z, float(i) * 2.39996, jade.lerp(lime, 0.12 + 0.34 * (0.5 + 0.5 * sin(i * 1.4))))
	# Thick, braided roots shape the near silhouettes and rest in the turf.
	for roots: Array in [
			[Vector3(36.4, 3.0, -27.0), Vector3(38.3, 4.0, -27.7), Vector3(40.2, 3.4, -27.5), Vector3(42.0, 2.4, -27.4)],
			[Vector3(49.8, 3.1, -27.7), Vector3(51.6, 4.1, -28.8), Vector3(53.5, 3.7, -29.3), Vector3(55.1, 2.5, -29.5)],
			[Vector3(37.3, 3.1, -44.9), Vector3(39.4, 4.0, -44.2), Vector3(42.0, 3.3, -44.3), Vector3(44.0, 2.4, -44.7)],
			[Vector3(51.0, 3.2, -46.0), Vector3(52.1, 4.1, -44.7), Vector3(54.5, 3.5, -44.9), Vector3(56.2, 2.6, -44.5)]]:
		s.tube(s.wood, roots, [0.61, 0.56, 0.39, 0.035], Color.WHITE, 12, 7, 0.19)
		_root_growth(s, roots, float(roots[0].x))
		var a: Vector3 = roots[1]
		var b: Vector3 = roots[2]
		s.tube(s.wood, [a + Vector3.UP * 0.16, a.lerp(b, 0.56) + Vector3.UP * 0.23, b + Vector3.UP * 0.10],
			[0.24, 0.19, 0.04], Color.WHITE, 8, 5, 0.14)

## Soft moss patches follow the upper surface of the exposed roots.
func _root_growth(s: SCULPT, roots: Array, phase: float) -> void:
	var radii := [0.61, 0.56, 0.39, 0.035]
	var shade := Color("698d32").srgb_to_linear()
	var lime := Color("adba44").srgb_to_linear()
	for i in 3:
		var a: Vector3 = roots[i]
		var b: Vector3 = roots[i + 1]
		var before: Vector3 = roots[maxi(0, i - 1)]
		var after: Vector3 = roots[mini(3, i + 2)]
		var side := (b - a).cross(Vector3.UP).normalized()
		for j in 2:
			var turn := phase + float(i * 2 + j) * 2.39996
			var t := (float(j) + 0.30 + 0.12 * sin(turn)) / 2.0
			var radius := lerpf(float(radii[i]), float(radii[i + 1]), t)
			var size := clampf(radius / 0.60, 0.28, 1.0)
			var at := a.cubic_interpolate(b, before, after, t) + Vector3.UP * radius * 0.79 + side * radius * 0.20 * sin(turn)
			s.cushion(at, Vector2(0.39, 0.20) * size, 0.12 * size, turn)
			s.tuft(at + Vector3.UP * 0.085 * size, 0.12 * size, turn, shade.lerp(lime, 0.5 + 0.4 * sin(turn)))
			if i == 1 and j == 0:
				s.mushroom(at + Vector3.UP * 0.10 * size, 0.22 * size, turn)

func _verge(s: SCULPT) -> void:
	# Flower groups follow the outer banks. Their small leaves and curved
	# stalks leave the beds, wheel and walking lane unobstructed.
	var flower_colors := [Color("b96ab7"), Color("e796a0"), Color("e2ae62"), Color("9882ce")]
	for i in 22:
		var x := 34.9 + float(i % 11) * 1.30
		var z := -27.95 if i < 11 else -44.05
		var tint: Color = flower_colors[i % flower_colors.size()].srgb_to_linear()
		for j in 4:
			var a := float(j) * 2.39996 + float(i)
			var px := x + cos(a) * (0.16 + float(j) * 0.095)
			var pz := z + sin(a) * (0.16 + float(j) * 0.095)
			var at := Vector3(px, _height(px, pz) - 0.025, pz)
			if j % 2 == 0:
				s.bell(at, 0.54 + 0.10 * sin(a), a, tint)
			else:
				GREENHOUSE.flower(s, at, 0.29 + 0.07 * sin(a), a, tint)
	# Fine curling runners under the tallest clovers.
	for i in 14:
		var x := 35.2 + float(i % 7) * 1.9
		var z := -27.7 if i < 7 else -44.4
		var root := Vector3(x, _height(x, z), z)
		var tip := root + Vector3(0.56, 0.70, 0.10)
		var curl := root + Vector3(0.75, 0.77, 0.12)
		s.tube(s.herbs, [root, root + Vector3(0.18, 0.41, 0.03), tip, curl,
			curl + Vector3(0.05, -0.12, 0.0)], [0.022, 0.018, 0.014, 0.012, 0.004],
			Color("89a940").srgb_to_linear(), 5, 3)

func _pond_plants(s: SCULPT) -> void:
	# A few floating leaves and seed heads break the pool's edge without
	# interrupting its reflection or the view from the glen.
	var pad := Color("65903a").srgb_to_linear()
	for i in 9:
		var a := 0.31 + float(i) * 0.19
		var root := Vector3(52.05 + cos(a) * 1.75, 2.015, -35.35 + sin(a) * 2.65)
		var d := Vector3(cos(a + 0.8), 0.0, sin(a + 0.8)) * (0.36 + 0.09 * sin(i * 2.3))
		s.heart(root, d, d.length() * 0.58, 0.022, pad.lightened(0.02 * (i % 3)))
	for i in 3:
		var a := 0.62 + float(i) * 0.53
		s.bloom(Vector3(52.05 + cos(a) * 1.58, 1.99, -35.35 + sin(a) * 2.35), 0.24, a)
	for a: float in [0.2, 0.52, 1.0, 1.4, 2.2, 3.7, 4.0, 4.4, 5.2]:
		var x := 52.05 + 2.82 * cos(a)
		var z := -35.35 + 3.58 * sin(a)
		if _field_distance(Vector2(x, z)) < 1.75:
			continue
		s.rush(Vector3(x, _height(x, z) - 0.015, z), 0.76 + 0.17 * sin(a * 3.0), a)

func _grass() -> void:
	# Low, grouped shoots break the floor into soft patches. Leave the beds,
	# path and interaction marks clear.
	var patch := SCULPT.new()
	var random := RandomNumberGenerator.new()
	random.seed = 912784
	var dark := Color("67832a").srgb_to_linear()
	var light := Color("b1ba46").srgb_to_linear()
	var beds := [Vector2(37.5, -33), Vector2(40.5, -33), Vector2(43.5, -33),
		Vector2(37.5, -37.8), Vector2(40.5, -37.8), Vector2(43.5, -37.8)]
	var marks := [Vector2(35.5, -32.1), Vector2(36, -39.8), Vector2(46.2, -35.4),
		Vector2(42, -40.8), Vector2(42, -30), Vector2(37.86,-41.74),Vector2(46.43,-30.78),
		Vector2(47.45,-33.28),Vector2(35.45,-37.72),Vector2(39.12,-30.29)]
	for i in 105:
		var center := Vector2(random.randf_range(34.7, 48.2), random.randf_range(-42.7, -29.3))
		for j in 5:
			var p := center + Vector2(random.randf_range(-0.46, 0.46), random.randf_range(-0.46, 0.46))
			if p.x < 34.65 or p.x > 48.35 or p.y < -42.8 or p.y > -29.2 or absf(p.y + 35.4) < 1.02:
				continue
			var clear := true
			for bed: Vector2 in beds:
				if p.distance_to(bed) < 1.18:
					clear = false
			for mark: Vector2 in marks:
				if p.distance_to(mark) < 0.90:
					clear = false
			if not clear:
				continue
			patch.tuft(Vector3(p.x, 2.198, p.y), random.randf_range(0.06, 0.19),
				random.randf() * TAU, dark.lerp(light, random.randf() * 0.8))
	for i in 40:
		var x := random.randf_range(35.0, 47.9)
		var z := -35.4 + (1.0 if i % 2 == 0 else -1.0) * random.randf_range(0.4, 0.94)
		var a := random.randf() * TAU
		var d := Vector3(cos(a), 0.01, sin(a)) * random.randf_range(0.05, 0.13)
		patch.leaflet(Vector3(x, 2.212, z), d, d.length() * 0.30,
			Color("c49b4a").lerp(Color("e0bd71"), random.randf()).srgb_to_linear())
	var shoots := _mesh(patch.herbs.finish(_paint()), "MossShootsAndLeafLitter")
	shoots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _garden(s: SCULPT) -> void:
	var green := Color("82aa32").srgb_to_linear()
	var lime := Color("afbf42").srgb_to_linear()
	var fern_green := Color("6e9d36").srgb_to_linear()
	# Only the perimeter receives tall plants. All six beds, the main walk
	# and the four interaction marks remain free of decorative geometry.
	for i in 66:
		var x: float
		var z: float
		if i % 3 == 0:
			x = _rng.randf_range(34.6, 48.3)
			z = _rng.randf_range(-28.9, -28.35)
		elif i % 3 == 1:
			x = _rng.randf_range(34.6, 48.3)
			z = _rng.randf_range(-43.8, -43.15)
		else:
			x = _rng.randf_range(48.7, 49.7)
			z = _rng.randf_range(-42.8, -29.1)
		var at := Vector3(x, _height(x, z) + 0.01, z)
		GREENHOUSE.clover(s, at, _rng.randf_range(0.34, 0.72), _rng.randf() * TAU, green.lerp(lime, _rng.randf() * 0.65))
		if i % 5 == 0:
			s.fern(at + Vector3(0.28, 0.0, 0.08), _rng.randf_range(0.68, 1.03), _rng.randf() * TAU, fern_green)
	# Small moss islands mark the entry without crossing the path.
	for mark: Vector3 in [Vector3(32.4, 2.19, -33.55), Vector3(33.6, 2.19, -37.25),
			Vector3(34.8, 2.19, -29.8), Vector3(47.7, 2.19, -42.1)]:
		s.cushion(mark - Vector3.UP * 0.045, Vector2(0.48, 0.34), 0.20, mark.x)
		GREENHOUSE.clover(s, mark, 0.48, mark.x, green)
	# Sheltered clusters on the outer lip, never in a bed or walking lane.
	for i in 16:
		var x := 35.0 + float(i) * 0.85
		var z := -28.55 if i % 2 == 0 else -43.45
		for j in 3:
			var px := x + _rng.randf_range(-0.22, 0.22)
			var pz := z + _rng.randf_range(-0.18, 0.18)
			var at := Vector3(px, _height(px, pz), pz)
			s.mushroom(at, _rng.randf_range(0.18, 0.42), _rng.randf() * TAU)

func _lighting() -> void:
	for mark: Vector4 in [Vector4(35.5, 5.2, -35.4, 4.9), Vector4(42.4, 5.5, -36.3, 5.8),
			Vector4(48.8, 4.8, -35.4, 4.6)]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(mark.x, mark.y, mark.z)
		lamp.light_color = Color("ffe0a5")
		lamp.light_energy = 1.2
		lamp.light_specular = 0.20
		lamp.omni_range = mark.w
		lamp.omni_attenuation = 1.55
		add_child(lamp)
		_lights.append(lamp)

func _make_motes() -> void:
	var seed_mesh := SphereMesh.new()
	seed_mesh.radial_segments = 6
	seed_mesh.rings = 3
	var material := ShaderMaterial.new()
	material.shader = preload("res://features/hollow/glen/land/pollen.gdshader")
	seed_mesh.material = material
	_motes = MultiMesh.new()
	_motes.transform_format = MultiMesh.TRANSFORM_3D
	_motes.mesh = seed_mesh
	_motes.instance_count = 42
	var dots := MultiMeshInstance3D.new()
	dots.name = "DriftingPollen"
	dots.multimesh = _motes
	dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dots)

func advance(delta: float, hour: float, season: int, restoration: int) -> void:
	if not _built:
		return
	_fern_bank.advance(delta, hour, season, restoration)
	_age += maxf(delta, 0.0)
	_mote_tick += maxf(delta, 0.0)
	if _restoration != restoration:
		_restoration = restoration
		if _field_gate:
			_field_gate.set_deferred("disabled", restoration >= 2)
		if _field_seal:
			_field_seal.visible = restoration < 2
		if _field_growth:
			_field_growth.visible = restoration >= 2
		for material: ShaderMaterial in [_ground, _cushions]:
			material.set_shader_parameter("recovered", float(clampi(restoration, 0, 3)) / 3.0)
	if _season != season:
		_season = season
		var tint: Vector3 = SEASONS[clampi(season, 0, 3)]
		for material: ShaderMaterial in [_ground, _cushions, _leaves]:
			material.set_shader_parameter("season_tint", tint)
	if absf(_hour - hour) >= 0.08:
		_hour = hour
		for lamp in _lights:
			lamp.light_energy = 1.12 + 0.25 * cos((hour - 12.0) * PI / 12.0)
	if _motes and (_mote_tick >= 0.065 or delta == 0.0):
		_mote_tick = 0.0
		for i in _motes.instance_count:
			var a := i * 2.39996
			var t := _age * (0.38 + 0.03 * (i % 5)) + i * 1.71
			var pos := Vector3(41.7 + 6.0 * sin(a) + 0.40 * cos(t),
				2.8 + 1.8 * (0.5 + 0.5 * sin(i * 7.12)) + 0.28 * sin(t * 1.1),
				-36.0 + 5.7 * cos(a) + 0.33 * cos(t * 0.76))
			var size := 0.012 + 0.009 * (0.5 + 0.5 * sin(t * 2.1))
			_motes.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), pos))
