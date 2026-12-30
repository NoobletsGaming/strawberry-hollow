extends Node3D
## Small colonies on the far bank. All coordinates are route-local, so this
## node belongs at the route origin. No collision or interaction is created.

const S := preload("res://features/hollow/glen/land/sculpt.gd")
const STREAM := preload("res://features/hollow/glen/land/stream_dressing.gd")
const REEDS := preload("res://features/hollow/glen/land/reed_bank.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SURFACE := preload("res://features/hollow/glen/land/shore_blossoms.gdshader")

const LEAF := Color("789344")
const LEAF_LIT := Color("a4ae5b")
const STEM := Color("78853e")
const HONEY := Color("d39a34")
const POLLEN := Color("f1c468")
const PINK := Color("d7879c")
const PINK_TIP := Color("f3bdc3")
const CREAM := Color("ead6a8")
const CREAM_TIP := Color("fff0d2")
const MUSHROOM := Color("bf9467")
const LIMIT := 105000
const SITES := [Vector2(84.87, -35.18), Vector2(85.32, -34.76),
	Vector2(84.68, -34.20), Vector2(85.22, -33.68), Vector2(85.38, -32.91),
	Vector2(85.34, -32.18), Vector2(85.17, -31.53), Vector2(84.84, -30.90),
	Vector2(85.51, -33.15), Vector2(85.54, -32.50), Vector2(85.55, -31.48)]
const HABITS := [0, 1, 0, 2, 1, 0, 2, 1, 0, 2, 0]

static var _meshes: Array[ArrayMesh] = []
var _material: ShaderMaterial
var _batches: Array[MultiMeshInstance3D] = []
var frames: Array = []
var _season := 0

## Shader colour tags distinguish leaf, stalk, petal, pollen and mushroom.
static func _tone(colour: Color, tissue: float) -> Color:
	var c := colour.srgb_to_linear()
	return Color(c.r, c.g, c.b, tissue)

## A folded, heart-shaped clover leaflet. The lobes rise around the notch,
## and the underside returns to the curved rim with a little thickness.
static func _heart(s: S, root: Vector3, reach: Vector3, width: float, lift: float, colour: Color) -> void:
	var side := Vector3.UP.cross(reach).normalized()
	var out := s.herbs
	var mid := out.vertex(root + reach * 0.53 + Vector3.UP * lift, Vector2(0, 0.53), _tone(colour, 0.0))
	var last := -1
	const SIDES := 18
	for ring in 3:
		var r := float(ring + 1) / 3.0
		var start := out.count
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var x := pow(sin(a), 3.0) * r
			var h := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
			var t := lerpf(0.53, h, r)
			var y := lift * sin(PI * clampf(t, 0.0, 1.0)) - absf(x) * width * 0.19
			y += width * 0.07 * r * r
			var p := root + reach * t + side * (x * width) + Vector3.UP * y
			out.vertex(p, Vector2(x, t), _tone(colour.lerp(LEAF_LIT, 0.13 * r), 0.0))
		if last < 0:
			for j in SIDES:
				out.tri(mid, start + j, start + (j + 1) % SIDES)
		else:
			for j in SIDES:
				var k := (j + 1) % SIDES
				out.quad(last + j, start + j, start + k, last + k)
		last = start
	var lower := out.count
	for j in SIDES:
		# Read back no vertices. The bottom edge follows the same outline.
		var a := TAU * float(j) / SIDES
		var x := pow(sin(a), 3.0)
		var t := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
		var y := lift * sin(PI * clampf(t, 0.0, 1.0)) - absf(x) * width * 0.19 + width * 0.07 - 0.002
		out.vertex(root + reach * t + side * (x * width) + Vector3.UP * y,
			Vector2(x, t), _tone(colour.darkened(0.12), 0.0))
	for j in SIDES:
		var k := (j + 1) % SIDES
		out.quad(last + j, lower + j, lower + k, last + k)
	var bottom := out.vertex(root + reach * 0.53 + Vector3.UP * (lift - 0.006),
		Vector2(0, 0.53), _tone(colour.darkened(0.17), 0.0))
	for j in SIDES:
		out.tri(bottom, lower + (j + 1) % SIDES, lower + j)

static func _clover(s: S, root: Vector3, turn: float, size: float) -> void:
	var dir := Vector3(cos(turn), 0, sin(turn))
	var hub := root + dir * size * 0.37 + Vector3.UP * size * 0.74
	s.tube(s.herbs, [root, root.lerp(hub, 0.56) - dir * size * 0.12, hub],
		[0.006, 0.004, 0.003], _tone(STEM, 0.22), 5, 2)
	for j in 3:
		var a := turn + TAU * float(j) / 3.0
		var d := Vector3(cos(a), 0, sin(a))
		_heart(s, hub, d * size + Vector3.UP * size * 0.11, size * 0.47,
			size * 0.16, LEAF.lerp(LEAF_LIT, 0.13 * j))

## Closed spoon petals, slightly unequal and cupped toward a warm centre.
static func _flower(s: S, root: Vector3, turn: float, pale: bool, height: float) -> void:
	var outward := Vector3(cos(turn), 0, sin(turn))
	var head := root + outward * 0.054 + Vector3.UP * height
	s.tube(s.herbs, [root, root.lerp(head, 0.55) - outward * 0.025, head],
		[0.006, 0.004, 0.003], _tone(STEM, 0.22), 5, 3)
	var face := (Vector3.UP + outward * 0.45).normalized()
	var right := face.cross(Vector3.RIGHT).normalized()
	var across := face.cross(right).normalized()
	var base := CREAM if pale else PINK
	var tip := CREAM_TIP if pale else PINK_TIP
	for petal in 5:
		var a := turn + TAU * float(petal) / 5.0
		var radial := right * cos(a) + across * sin(a)
		var side := face.cross(radial).normalized()
		var length := 0.035 * (1.0 + 0.09 * sin(a * 2.3))
		var last := -1
		for row in 6:
			var t := float(row) / 5.0
			var w := 0.017 * maxf(0.025, pow(maxf(0.0, sin(PI * t)), 0.59))
			var p := head + radial * (0.004 + length * t) + face * (0.014 * t * t)
			var col := base.lerp(tip, 0.22 + 0.72 * t)
			var start := s.herbs.count
			for k in 6:
				var x: float = [-1.0, -0.53, 0.0, 0.53, 1.0, 0.0][k]
				var y: float = [0.0, 0.18, 0.27, 0.18, 0.0, -0.18][k]
				s.herbs.vertex(p + side * (x * w) + face * (y * w), Vector2(x, t), _tone(col, 0.51))
			if last >= 0:
				for k in 6:
					var n := (k + 1) % 6
					s.herbs.quad(last + k, last + n, start + n, start + k)
			last = start
	_bud(s, head + face * 0.006, face, 0.009, 0.011, HONEY, 0.77)
	for j in 3:
		var a := turn + TAU * float(j) / 3.0
		_bud(s, head + face * 0.013 + (right * cos(a) + across * sin(a)) * 0.004,
			face, 0.0028, 0.005, POLLEN, 0.77)

static func _bud(s: S, at: Vector3, axis: Vector3, radius: float, height: float, colour: Color, tissue: float) -> void:
	var u := axis.cross(Vector3.RIGHT).normalized()
	if u.length_squared() < 0.1:
		u = axis.cross(Vector3.FORWARD).normalized()
	var v := axis.cross(u).normalized()
	var last := -1
	for row in 5:
		var t := float(row) / 4.0
		var r := radius * maxf(0.015, sin(PI * t))
		var start := s.herbs.count
		for j in 7:
			var a := TAU * float(j) / 7.0
			s.herbs.vertex(at + axis * ((t - 0.5) * height) + (u * cos(a) + v * sin(a)) * r,
				Vector2(0, t), _tone(colour.darkened(0.15 * (1.0 - t)), tissue))
		if last >= 0:
			for j in 7:
				var k := (j + 1) % 7
				s.herbs.quad(last + j, last + k, start + k, start + j)
		last = start

static func _pin_feather(s: S, root: Vector3, reach: Vector3, width: float, colour: Color) -> void:
	var side := Vector3.UP.cross(reach).normalized()
	var last := -1
	for row in 5:
		var t := float(row) / 4.0
		var p := root + reach * t + Vector3.UP * (width * sin(PI * t) * 0.65)
		var w := width * maxf(0.02, sin(PI * t))
		var start := s.herbs.count
		for j in 3:
			var u := float(j - 1)
			s.herbs.vertex(p + side * (w * u) - Vector3.UP * (absf(u) * w * 0.25),
				Vector2(u, t), _tone(colour, 0.0))
		if last >= 0:
			for j in 2:
				s.herbs.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start

## Small fern fronds with paired leaflets and two rounded woodland mushrooms.
static func _fern(s: S) -> void:
	for frond in 3:
		var a := 0.7 + float(frond) * 2.14
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3.UP.cross(dir)
		var end := dir * (0.15 + 0.025 * frond) + Vector3.UP * (0.16 + 0.018 * frond)
		s.tube(s.herbs, [Vector3.ZERO, end * 0.50 + Vector3.UP * 0.035, end],
			[0.0045, 0.003, 0.0015], _tone(STEM, 0.22), 5, 3)
		for j in 4:
			var t := 0.29 + 0.17 * j
			var at := end * t + Vector3.UP * (0.035 * sin(PI * t))
			for sign: float in [-1.0, 1.0]:
				_pin_feather(s, at, (dir * 0.035 + side * sign * (0.057 * (1.0 - t) + 0.012)),
					0.013 * (1.0 - 0.54 * t), LEAF.lerp(LEAF_LIT, 0.27 + 0.11 * frond))
		_pin_feather(s, end * 0.84, dir * 0.041 + Vector3.UP * 0.022, 0.008, LEAF_LIT)
	for mushroom in 2:
		var at := Vector3(-0.045 + 0.055 * mushroom, 0, -0.035 + 0.025 * mushroom)
		var h := 0.056 + 0.024 * mushroom
		var top := at + Vector3.UP * h
		s.tube(s.herbs, [at, at.lerp(top, 0.52) + Vector3.RIGHT * 0.004, top],
			[0.008, 0.005, 0.006], _tone(CREAM.darkened(0.18), 0.94), 6, 2)
		var last := -1
		for row in 5:
			var t := float(row) / 4.0
			var start := s.herbs.count
			for j in 10:
				var a := TAU * float(j) / 10.0
				var r := (0.027 + 0.004 * mushroom) * maxf(0.018, sin(t * PI * 0.5))
				var p := top + Vector3(cos(a) * r, 0.014 * cos(t * PI * 0.5) - 0.004 * t * t, sin(a) * r)
				s.herbs.vertex(p, Vector2(t, float(j) / 10.0), _tone(MUSHROOM.lerp(CREAM, 0.18 * (1.0 - t)), 0.94))
			if last >= 0:
				for j in 10:
					var k := (j + 1) % 10
					s.herbs.quad(last + j, last + k, start + k, start + j)
			last = start

static func mesh_for(habit: int) -> ArrayMesh:
	var s := S.new()
	if habit == 2:
		_fern(s)
		_clover(s, Vector3(0.025, -0.018, 0.015), 1.2, 0.074)
	else:
		_clover(s, Vector3(-0.028, -0.018, 0.012), 0.4, 0.090)
		_clover(s, Vector3(0.028, -0.018, -0.015), 3.5, 0.079)
		_flower(s, Vector3(-0.026, -0.019, -0.016), 1.1, habit == 1, 0.23)
		_flower(s, Vector3(0.025, -0.019, 0.022), 3.8, habit == 1, 0.17)
	return s.herbs.finish(null)

## This follows the same raised cushions as the mooring reeds.
static func _ground(p: Vector2) -> float:
	return maxf(STREAM._ground_y(p), maxf(REEDS._hero_y(p, 0), REEDS._hero_y(p, 1)))

## The old scatter uses the hill height instead of the dressed shore height.
## The caller may omit those old blossoms in this small replacement strip.
static func replaces(p: Vector2) -> bool:
	return p.x >= 84.20 and p.x <= 85.68 and p.y >= -35.55 and p.y <= -30.48

static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	if a.distance_squared_to(b) < 0.000001:
		return p.distance_to(a)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## Keep the reed tie, the actor's dry stance and all ferry lenses clear.
static func _clear(p: Vector2, radius: float) -> bool:
	if not replaces(p):
		return false
	if REEDS._near_tie(p, radius + 0.08):
		return false
	for z: float in MAP.BRIDGE_Z:
		if absf(p.y - z) < 1.15 + radius:
			return false
	for i in 2:
		var walk := LANE.approach(i)
		for j in walk.size() - 1:
			if _segment_distance(p, _xz(walk[j]), _xz(walk[j + 1])) < 0.39 + radius:
				return false
	var at := Vector3(p.x, _ground(p) + 0.13, p.y)
	for i in 17:
		var view := LANE.camera_mark(float(i) / 16.0)
		var a: Vector3 = view.eye
		var b: Vector3 = view.aim
		var d := b - a
		var t := clampf((at - a).dot(d) / maxf(d.length_squared(), 0.00001), 0.0, 1.0)
		if at.distance_to(a + d * t) < radius + 0.20:
			return false
	return true

## The petioles grow mostly upright, with a small lean away from the slope.
static func _frame(p: Vector2, size: float, turn: float) -> Transform3D:
	var e := 0.045
	var dx := (_ground(p + Vector2(e, 0)) - _ground(p - Vector2(e, 0))) / (2.0 * e)
	var dz := (_ground(p + Vector2(0, e)) - _ground(p - Vector2(0, e))) / (2.0 * e)
	var up := Vector3(-0.18 * clampf(dx, -1.0, 1.0) - 0.025, 1.0,
		-0.18 * clampf(dz, -1.0, 1.0)).normalized()
	var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, turn)
	return Transform3D(basis.scaled_local(Vector3.ONE * size), Vector3(p.x, _ground(p) + 0.006, p.y))

func set_season(i: int) -> void:
	_season = clampi(i, 0, 3)
	if _material != null:
		_material.set_shader_parameter(&"season", _season)

## Three shared meshes and at most three draws. The explicit triangle cap is
## on the complete bank, so it also bounds any single camera's submission.
func setup() -> void:
	if not _batches.is_empty():
		return
	if _meshes.is_empty():
		for habit in 3:
			_meshes.append(mesh_for(habit))
	_material = ShaderMaterial.new()
	_material.shader = SURFACE
	_material.set_shader_parameter(&"season", _season)
	var groups: Array = [[], [], []]
	var accepted: Array[Vector3] = []
	var total := 0
	for site in SITES.size():
		var kind: int = HABITS[site]
		var indices: PackedInt32Array = _meshes[kind].surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var cost := int(float(indices.size()) / 3.0)
		for satellite in 3:
			var a := float(site) * 2.39996 + float(satellite) * 2.18
			var offset := Vector2(cos(a), sin(a)) * (0.12 + 0.11 * satellite) if satellite > 0 else Vector2.ZERO
			var p: Vector2 = SITES[site] + offset
			var size := 1.20 + 0.25 * (0.5 + 0.5 * sin(a * 1.71))
			var radius := 0.18 * size + .002
			if not _clear(p, radius) or total + cost > LIMIT:
				continue
			var separate := true
			for prior: Vector3 in accepted:
				if p.distance_to(Vector2(prior.x, prior.y)) < (radius + prior.z) * 0.86:
					separate = false
					break
			if not separate:
				continue
			accepted.append(Vector3(p.x, p.y, radius))
			groups[kind].append(_frame(p, size, a))
			total += cost
	# Smaller rosettes fill the spaces *between* the taller stems. Start
	# each family a little above the waterline, where the bank actually is.
	var edge_rng := RandomNumberGenerator.new()
	edge_rng.seed = 32593
	var edge_costs: Array[int] = []
	for mesh in _meshes:
		var faces: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		edge_costs.append(int(faces.size()/3))
	for n in 152:
		var z := -35.52 + fposmod(n * 2.7837 + edge_rng.randf()*.15,4.78)
		var x := STREAM._edge_x(z,1.0) + edge_rng.randf_range(.035,1.12)
		var p := Vector2(x,z)
		var size := edge_rng.randf_range(.62,1.04)
		var radius := .18*size + .004
		var kind := 2 if n % 4 == 0 else n%2
		if not _clear(p,radius) or total+edge_costs[kind] > LIMIT:
			continue
		if _ground(p) < MAP.water_y(z)+.027:
			continue
		var separate := true
		for prior: Vector3 in accepted:
			if p.distance_to(Vector2(prior.x,prior.y)) < (radius+prior.z) * .62:
				separate = false
				break
		if separate:
			accepted.append(Vector3(p.x,p.y,radius))
			groups[kind].append(_frame(p,size,edge_rng.randf_range(.0,TAU)))
			total += edge_costs[kind]
	for habit in 3:
		if groups[habit].is_empty():
			continue
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = _meshes[habit]
		instances.instance_count = groups[habit].size()
		frames.append(groups[habit])
		for i in instances.instance_count:
			instances.set_instance_transform(i, groups[habit][i])
		var draw := MultiMeshInstance3D.new()
		draw.name = ["PinkClover", "CreamClover", "FernAndMushrooms"][habit]
		draw.multimesh = instances
		draw.material_override = _material
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		draw.visibility_range_end = 28.0
		draw.visibility_range_end_margin = 2.0
		add_child(draw)
		_batches.append(draw)
