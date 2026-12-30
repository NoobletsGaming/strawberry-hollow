extends Node3D
## Sheltered, flowering pockets beneath the high Rainwater crowns. All roots
## and camera clearances are measured in route space. No collision or input.

const S := preload("res://features/hollow/glen/land/sculpt.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const GROWTH := preload("res://features/hollow/glen/land/rain_wood_growth.gd")
const RAIN := preload("res://features/hollow/glen/rain/shape.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const SHADER := preload("res://features/hollow/glen/land/rain_meadow.gdshader")

const LEAF := Color("668443")
const LEAF_LIT := Color("a3a858")
const STEM := Color("718044")
const POLLEN := Color("e8ae4d")
const ROSE := Color("cb7892")
const ROSE_TIP := Color("efb4bf")
const IVORY := Color("dfc397")
const IVORY_TIP := Color("f8e7c8")
const BLUSH := Color("cf8b99")
const BLUSH_TIP := Color("edc1bd")

## Each point is a pocket of growth, with a preferred habit. The arc of its
## satellites creates gaps between clusters, and leaves the centre path open.
const SITES := [
	Vector3(96.9, -43.8, 0), Vector3(98.6, -46.1, 2), Vector3(99.3, -44.0, 1),
	Vector3(98.7, -38.0, 0), Vector3(99.3, -35.6, 1), Vector3(98.4, -29.1, 2),
	Vector3(100.8, -45.7, 0), Vector3(102.0, -44.1, 2), Vector3(101.0, -35.4, 1),
	Vector3(102.6, -30.7, 0), Vector3(100.4, -27.6, 1), Vector3(104.5, -46.4, 1),
	Vector3(104.8, -28.5, 0), Vector3(107.5, -27.9, 2), Vector3(109.9, -28.2, 1),
	Vector3(112.7, -29.1, 0), Vector3(112.6, -33.7, 2), Vector3(112.6, -37.1, 0),
	Vector3(112.5, -40.1, 1), Vector3(112.8, -44.8, 2), Vector3(109.1, -45.4, 0),
	Vector3(106.7, -46.2, 1),
]
const WOODS := [Vector2(106.7, -49.6), Vector2(111.2, -49.4), Vector2(115.6, -45.7),
	Vector2(106.7, -24.1), Vector2(111.4, -24.7)]
const HEIGHTS := [Vector3(0.67, 0.49, 0.56), Vector3(0.47, 0.39, 0.53), Vector3(0.77, 0.58, 0.65)]
const LIMIT := 220000

static var _meshes: Array[ArrayMesh] = []
var _material: ShaderMaterial
var _season := 0
var _batches: Array[MultiMeshInstance3D] = []
var frames: Array[Dictionary] = []

static func _tone(c: Color, tissue: float) -> Color:
	var linear := c.srgb_to_linear()
	return Color(linear.r, linear.g, linear.b, tissue)

## A thick folded leaf with a raised midrib. Both faces follow the same curve.
static func _leaf(s: S, root: Vector3, reach: Vector3, width: float, rise: float, tint: Color) -> void:
	var side := Vector3.UP.cross(reach).normalized()
	var last := -1
	for row in 5:
		var t := float(row) / 4.0
		var w := width * maxf(0.015, pow(maxf(0.0, sin(PI * t)), 0.63))
		var at := root + reach * t + Vector3.UP * rise * sin(PI * t)
		var start := s.herbs.count
		for k in 6:
			var a := TAU * float(k) / 6.0
			var x := cos(a)
			var y := sin(a) * 0.13 + (1.0 - absf(x)) * 0.22
			var c := tint.lerp(LEAF_LIT, 0.12 * t)
			s.herbs.vertex(at + side * x * w + Vector3.UP * y * w, Vector2(x, t), _tone(c, 0.0))
		if last >= 0:
			for k in 6:
				var n := (k + 1) % 6
				s.herbs.quad(last + k, last + n, start + n, start + k)
		last = start

static func _bud(s: S, at: Vector3, face: Vector3, radius: float, height: float, tint: Color, tissue: float) -> void:
	var u := face.cross(Vector3.RIGHT).normalized()
	if u.length_squared() < 0.1:
		u = face.cross(Vector3.FORWARD).normalized()
	var v := face.cross(u).normalized()
	var last := -1
	for row in 5:
		var t := float(row) / 4.0
		var r := radius * maxf(0.015, sin(PI * t))
		var start := s.herbs.count
		for k in 7:
			var a := TAU * float(k) / 7.0
			s.herbs.vertex(at + face * (t - 0.5) * height + (u * cos(a) + v * sin(a)) * r,
				Vector2(0, t), _tone(tint.darkened(0.12 * (1.0 - t)), tissue))
		if last >= 0:
			for k in 7:
				var n := (k + 1) % 7
				s.herbs.quad(last + k, last + n, start + n, start + k)
		last = start

## Five plump, cupped spoons face the light. Unequal petals and a soft lip
## distinguish the flower from the small unopened buds below it.
static func _flower(s: S, at: Vector3, face: Vector3, radius: float, turn: float, base: Color, tip: Color) -> void:
	var u := face.cross(Vector3.RIGHT).normalized()
	if u.length_squared() < 0.1:
		u = face.cross(Vector3.FORWARD).normalized()
	var v := face.cross(u).normalized()
	for petal in 5:
		var a := turn + TAU * float(petal) / 5.0
		var radial := u * cos(a) + v * sin(a)
		var side := face.cross(radial).normalized()
		var length := radius * (0.82 + 0.055 * sin(a * 2.3))
		var last := -1
		for row in 5:
			var t := float(row) / 4.0
			var w := radius * 0.39 * maxf(0.015, pow(maxf(0.0, sin(PI * t)), 0.60))
			var p := at + radial * (radius * 0.15 + length * t) + face * radius * (0.10 + 0.32 * t * t)
			var start := s.herbs.count
			for k in 6:
				var b := TAU * float(k) / 6.0
				var q := p + side * cos(b) * w + face * sin(b) * w * 0.24
				s.herbs.vertex(q, Vector2(cos(b), t), _tone(base.lerp(tip, 0.17 + 0.76 * t), 0.51))
			if last >= 0:
				for k in 6:
					var n := (k + 1) % 6
					s.herbs.quad(last + k, last + n, start + n, start + k)
			last = start
	_bud(s, at + face * radius * 0.15, face, radius * 0.21, radius * 0.26, POLLEN, 0.77)

static func mesh_for(kind: int) -> ArrayMesh:
	var s := S.new()
	# Basal leaves and tiny low shoots soften the join with the soil.
	for j in 5:
		var a := 0.46 + float(j) * 2.39996
		var d := Vector3(cos(a), 0, sin(a))
		_leaf(s, Vector3(0, -0.010, 0), d * (0.17 + 0.019 * sin(a)) + Vector3.UP * (0.07 + 0.012 * j),
			0.047, 0.053, LEAF.lerp(LEAF_LIT, 0.10 * j))
	for j in 3:
		var a := 1.1 + float(j) * 2.39996
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3.UP.cross(d)
		var height: float = HEIGHTS[kind][j]
		var root := d * 0.022 + Vector3.DOWN * 0.012
		var top := d * (0.15 + 0.035 * j) + Vector3.UP * height
		s.tube(s.herbs, [root, root.lerp(top, 0.52) - d * 0.040, top],
			[0.009, 0.006, 0.0035], _tone(STEM, 0.22), 5, 2)
		_leaf(s, root.lerp(top, 0.37), side * 0.10 + d * 0.045 + Vector3.UP * 0.065,
			0.029, 0.025, LEAF)
		var face := (Vector3.UP + d * (0.52 if kind != 2 else 1.0)).normalized()
		var base := ROSE if kind == 0 else IVORY if kind == 1 else BLUSH
		var tip := ROSE_TIP if kind == 0 else IVORY_TIP if kind == 1 else BLUSH_TIP
		var radius := 0.074 if kind == 0 else 0.089 if kind == 1 else 0.081
		_flower(s, top, face, radius, a, base, tip)
		if kind == 0:
			var branch := top + side * 0.105 - Vector3.UP * 0.056
			s.tube(s.herbs, [root.lerp(top, 0.66), top.lerp(branch, 0.57), branch],
				[0.004, 0.003, 0.0025], _tone(STEM, 0.22), 5, 1)
			_flower(s, branch, (face + side * 0.32).normalized(), radius * 0.78, a + 0.4, base, tip)
		elif kind == 2:
			var young := top - Vector3.UP * 0.067 + side * 0.042
			s.tube(s.herbs, [root.lerp(top, 0.78), young], [0.0035, 0.002], _tone(STEM, 0.22), 5, 2)
			_bud(s, young, face, 0.018, 0.047, BLUSH, 0.51)
	# A pair of fallen petals, close to the living stems.
	for j in 2:
		var a := 0.8 + float(j) * 2.7
		var p := Vector3(cos(a), 0.0, sin(a)) * 0.18 + Vector3.UP * 0.014
		_bud(s, p, Vector3.UP, 0.012, 0.006, ROSE_TIP if kind != 1 else IVORY_TIP, 0.51)
	return s.herbs.finish(null)

static func _ground(p: Vector2) -> float:
	return GROWTH.floor_at(p).y

static func _clear(p: Vector2, radius: float) -> bool:
	if p.x < 96.0 or p.x > 113.3 or p.y < -47.0 or p.y > -26.2:
		return false
	if RAIN.gap(p) < 0.55 + radius or MAP.trail_distance(p) < 1.05 + radius:
		return false
	for view: Vector2 in MAP.RAIN_VIEWS:
		if p.distance_to(view) < 1.15 + radius:
			return false
	for tree: Vector2 in MAP.TREES + WOODS:
		if p.distance_to(tree) < 1.45 + radius:
			return false
	return true

static func _frame(p: Vector2, size: float, turn: float) -> Transform3D:
	var e := 0.055
	var dx := (_ground(p + Vector2(e, 0)) - _ground(p - Vector2(e, 0))) / (2.0 * e)
	var dz := (_ground(p + Vector2(0, e)) - _ground(p - Vector2(0, e))) / (2.0 * e)
	var up := Vector3(-0.14 * clampf(dx, -1.0, 1.0), 1.0, -0.14 * clampf(dz, -1.0, 1.0)).normalized()
	var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, turn)
	return Transform3D(basis.scaled_local(Vector3.ONE * size), Vector3(p.x, _ground(p) - 0.013, p.y))

func set_season(i: int) -> void:
	_season = clampi(i, 0, 3)
	if _material != null:
		_material.set_shader_parameter("season_tint", GROUND.SEASONS[_season])

## Three reusable meshes are partitioned by small spatial cells for culling.
func setup() -> void:
	if not _batches.is_empty():
		return
	if _meshes.is_empty():
		for kind in 3:
			_meshes.append(mesh_for(kind))
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	set_season(_season)
	var rng := RandomNumberGenerator.new()
	rng.seed = 712930
	var costs: Array[int] = []
	for mesh: ArrayMesh in _meshes:
		var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		costs.append(int(float(indices.size()) / 3.0))
	var groups := {}
	var accepted: Array[Vector3] = []
	var total := 0
	for site in SITES:
		var centre := Vector2(site.x, site.y)
		var kind := int(site.z)
		var turn := rng.randf_range(0.0, TAU)
		var along := Vector2(cos(turn), sin(turn))
		var across := Vector2(-along.y, along.x)
		for j in rng.randi_range(6, 8):
			var a := float(j) * 2.39996 + turn
			var r := 0.0 if j == 0 else (0.38 + 0.115 * float(j)) * rng.randf_range(0.91, 1.11)
			var p := centre + along * cos(a) * r + across * sin(a) * r * 0.65
			var size := rng.randf_range(0.80, 1.17)
			var radius := 0.40 * size
			if not _clear(p, radius) or total + costs[kind] > LIMIT:
				continue
			var separate := true
			for prior: Vector3 in accepted:
				if p.distance_to(Vector2(prior.x, prior.y)) < 0.64 * (radius + prior.z):
					separate = false
					break
			if not separate:
				continue
			accepted.append(Vector3(p.x, p.y, radius))
			var key := Vector3i(floori((p.x - 96.0) / 6.0), floori((p.y + 47.0) / 6.0), kind)
			if not groups.has(key):
				groups[key] = []
			groups[key].append(_frame(p, size, rng.randf_range(0.0, TAU)))
			total += costs[kind]
	for key: Vector3i in groups:
		var placements: Array = groups[key]
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = _meshes[key.z]
		instances.instance_count = placements.size()
		for i in instances.instance_count:
			instances.set_instance_transform(i, placements[i])
		var draw := MultiMeshInstance3D.new()
		draw.name = "FlowerPocket_%d_%d_%d" % [key.x, key.y, key.z]
		draw.multimesh = instances
		draw.material_override = _material
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		draw.visibility_range_end = 27.0
		draw.visibility_range_end_margin = 2.0
		add_child(draw)
		_batches.append(draw)
		frames.append({"kind": key.z, "placements": placements})
