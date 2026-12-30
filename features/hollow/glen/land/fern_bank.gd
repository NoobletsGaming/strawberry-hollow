extends Node3D
## A short walk beyond the field seat. Mount at the glen origin. The existing
## field edge needs an opening where opens_field_edge() returns true.

const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const GREENHOUSE := preload("res://features/hollow/glen/land/greenhouse_growth.gd")
const GROWTH := preload("res://features/hollow/glen/land/bank_growth.gd")
const FLOOR_SHADER := preload("res://features/hollow/glen/land/greenhouse_bank.gdshader")
const MOSS := preload("res://features/hollow/glen/land/greenhouse_moss.gdshader")
const BARK := preload("res://features/hollow/glen/land/greenhouse_bark.gdshader")
const LEAF := preload("res://features/hollow/glen/land/greenhouse_leaf.gdshader")

const REACH_MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const PATH := [Vector2(56.1, -37.2), Vector2(58.6, -38.2), Vector2(59.25, -38.65),
	Vector2(60.5, -37.5), Vector2(62.3, -37.1), Vector2(64.4, -37.5), Vector2(65.0, -36.9)]
const WIDTHS := [0.96, 0.96, 0.75, 0.98, 1.18, 1.55, 1.32]

var _built := false
var _open := false
var _season := -1
var _restoration := -1
var _body: StaticBody3D
var _floor: ShaderMaterial
var _moss: ShaderMaterial
var _leaves: ShaderMaterial

static func entry() -> Vector3:
	return Vector3(56.1, 2.24, -37.2)

## The walk follows the existing bank up to the pocket.
static func height_at(p: Vector2) -> float:
	return maxf(2.20, GROUND.render_height(p.x, p.y) + 0.018) + _lookout_lift(p)

## A gentle rise gives the walker a clear view over the pool's near lip.
## The frog's perch remains on the original ground beyond the path.
static func _lookout_lift(p: Vector2) -> float:
	return 0.78 * smoothstep(60.3, 64.0, p.x) * (1.0 - smoothstep(65.4, 67.1, p.x)) * \
		smoothstep(-38.65, -37.25, p.y) * (1.0 - smoothstep(-36.0, -34.4, p.y))

static func resident() -> Vector3:
	var p := Vector2(65.08, -37.15)
	return Vector3(p.x, height_at(p) + 0.04, p.y)

static func feeding() -> Vector3:
	var p := Vector2(63.65, -38.15)
	return Vector3(p.x, height_at(p) + 0.04, p.y)

## A quiet standing place on the lower lip looks toward the second pool.
static func still_view() -> Vector3:
	var p := Vector2(59.25, -38.65)
	return Vector3(p.x, height_at(p) + 0.04, p.y)

static func view() -> Vector3:
	return Vector3(52.05, 2.0, -35.35)

## Return the nearest centre line point and its local half width.
static func _nearest(p: Vector2) -> Dictionary:
	var result := {"point": Vector2.ZERO, "width": 0.0, "distance": INF}
	var best := INF
	for i in PATH.size() - 1:
		var a: Vector2 = PATH[i]
		var b: Vector2 = PATH[i + 1]
		var d := b - a
		var t := clampf((p - a).dot(d) / d.length_squared(), 0.0, 1.0)
		var q := a + d * t
		var w := lerpf(float(WIDTHS[i]), float(WIDTHS[i + 1]), t)
		var distance := p.distance_to(q)
		if distance - w < best:
			best = distance - w
			result = {"point": q, "width": w, "distance": distance}
	return result

static func contains(p: Vector3, restoration := 0) -> bool:
	if restoration < 2 or not p.is_finite():
		return false
	var nearest := _nearest(Vector2(p.x, p.z))
	return float(nearest.distance) <= float(nearest.width)

static func safe_point(p: Vector3, restoration := 0) -> Vector3:
	if restoration < 2 or not p.is_finite():
		return entry()
	var xz := Vector2(p.x, p.z)
	var nearest := _nearest(xz)
	var centre: Vector2 = nearest.point
	var offset := (xz - centre).limit_length(maxf(0.0, float(nearest.width) - 0.22))
	var q := centre + offset
	return Vector3(q.x, height_at(q) + 0.04, q.y)

## Use the midpoint of each old field lip and wall segment to open the join.
static func opens_field_edge(p: Vector2) -> bool:
	if p.x < 56.4 or p.y > -36.0:
		return false
	var nearest := _nearest(p)
	return float(nearest.distance) <= float(nearest.width) + 0.20

func setup() -> void:
	if _built:
		return
	_built = true
	_floor = _shader(FLOOR_SHADER)
	_moss = _shader(MOSS)
	_moss.set_shader_parameter("cushions", true)
	var bark := _shader(BARK)
	var rows := _rows()
	var floor := SCULPT.Surface.new()
	_floor_geometry(floor, rows)
	var floor_mesh := floor.finish(_floor)
	_add_mesh(floor_mesh, "FernBankWalk", false)
	_body = StaticBody3D.new()
	_body.name = "FernBankGround"
	_body.collision_layer = 0
	_body.collision_mask = 0
	add_child(_body)
	var ground := ConcavePolygonShape3D.new()
	ground.backface_collision = true
	ground.set_faces(floor_mesh.get_faces())
	_add_shape(ground, "Walk")
	var sculpt := SCULPT.new()
	_lookout_turf(sculpt)
	_rim_and_walls(sculpt, rows)
	_landmarks(sculpt)
	_woodland_edge(sculpt)
	_add_mesh(sculpt.moss.finish(_moss), "FernBankMoss", false)
	_add_mesh(sculpt.wood.finish(bark), "FernBankRoot", true)
	_leaves = _shader(LEAF)
	_add_mesh(sculpt.foliage.finish(_leaves), "FernBankClover", false)
	var herbs := StandardMaterial3D.new()
	herbs.vertex_color_use_as_albedo = true
	herbs.cull_mode = BaseMaterial3D.CULL_DISABLED
	herbs.roughness = 0.82
	_add_mesh(sculpt.herbs.finish(herbs), "FernBankLeaves", false)
	visible = false

func advance(_delta: float, _hour: float, season: int, restoration: int) -> void:
	if not _built:
		return
	var open := restoration >= 2
	if open != _open:
		_open = open
		visible = open
		_body.collision_layer = 1 if open else 0
	if season != _season:
		_season = clampi(season, 0, 3)
		_floor.set_shader_parameter("season_tint", GROUND.SEASONS[_season])
		_moss.set_shader_parameter("season_tint", GROUND.SEASONS[_season])
		_leaves.set_shader_parameter("season_tint", GROUND.SEASONS[_season])
	if restoration != _restoration:
		_restoration = restoration
		_floor.set_shader_parameter("recovered", float(clampi(restoration, 0, 3)) / 3.0)

func _shader(program: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = program
	return material

func _add_mesh(mesh: Mesh, label: String, shadow: bool) -> void:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	if not shadow:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)

func _add_shape(shape: Shape3D, label: String) -> void:
	var item := CollisionShape3D.new()
	item.name = label
	item.shape = shape
	_body.add_child(item)

## Sample the route for a continuous floor and its two banks.
func _rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for i in PATH.size() - 1:
		var a: Vector2 = PATH[i]
		var b: Vector2 = PATH[i + 1]
		var steps := ceili(a.distance_to(b) / 0.28)
		for j in steps:
			var t := float(j) / steps
			rows.append({"p": a.lerp(b, t), "w": lerpf(float(WIDTHS[i]), float(WIDTHS[i + 1]), t)})
	rows.append({"p": PATH[-1], "w": WIDTHS[-1]})
	for i in rows.size():
		var before: Vector2 = rows[maxi(0, i - 1)].p
		var after: Vector2 = rows[mini(rows.size() - 1, i + 1)].p
		var fwd := (after - before).normalized()
		rows[i].fwd = fwd
		rows[i].side = Vector2(-fwd.y, fwd.x)
	return rows

func _floor_geometry(s: SCULPT.Surface, rows: Array[Dictionary]) -> void:
	var last := -1
	var across := 8
	for row: Dictionary in rows:
		var centre: Vector2 = row.p
		var side: Vector2 = row.side
		var width := float(row.w)
		var start := s.count
		for j in across + 1:
			var p := centre + side * width * (2.0 * float(j) / across - 1.0)
			# Bury the beginning of the new floor beneath the old walk. An uneven
			# rise into the surface avoids a straight seam across the path.
			var start_x := 56.10 + 0.16 * sin(p.y * 3.3) + 0.07 * cos(p.y * 6.1)
			var join := 0.050 * (1.0 - smoothstep(start_x, start_x + 0.88, p.x))
			s.vertex(Vector3(p.x, height_at(p) - join, p.y))
		if last >= 0:
			for j in across:
				s.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start

	# A rounded end leaves room to turn beside the resident.
	var end: Dictionary = rows[-1]
	var centre: Vector2 = end.p
	var side: Vector2 = end.side
	var fwd: Vector2 = end.fwd
	var width := float(end.w)
	var mid := s.vertex(Vector3(centre.x, height_at(centre), centre.y))
	last = -1
	for ring in range(1, 7):
		var start := s.count
		for j in 17:
			var a := PI * float(j) / 16.0
			var p := centre + (side * cos(a) + fwd * sin(a)) * width * float(ring) / 6.0
			s.vertex(Vector3(p.x, height_at(p), p.y))
		for j in 16:
			if last < 0:
				s.tri(mid, start + j, start + j + 1)
			else:
				s.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start

## Turf underneath the raised lookout blends the path into the old hillside.
## The sheet stays below the walking mesh and disappears into the ground at
## its edges, so there is no exposed platform edge.
func _lookout_turf(s: SCULPT) -> void:
	var last := -1
	var nx := 40
	var nz := 26
	for i in nx + 1:
		var x := lerpf(60.15, 67.25, float(i) / nx)
		var start := s.moss.count
		for j in nz + 1:
			var z := lerpf(-38.85, -34.20, float(j) / nz)
			var p := Vector2(x, z)
			var lift := _lookout_lift(p)
			var h := height_at(p) - 0.032 - 0.05 * (1.0 - smoothstep(0.0, 0.07, lift))
			s.moss.vertex(Vector3(x, h, z))
		if last >= 0:
			for j in nz:
				s.moss.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start

func _rim_and_walls(s: SCULPT, rows: Array[Dictionary]) -> void:
	var edge: Array[Dictionary] = []
	for row: Dictionary in rows:
		edge.append({"p": row.p, "out": row.side, "w": row.w})
	var end: Dictionary = rows[-1]
	var side: Vector2 = end.side
	var fwd: Vector2 = end.fwd
	for j in range(1, 17):
		var a := PI * float(j) / 16.0
		edge.append({"p": end.p, "out": side * cos(a) + fwd * sin(a), "w": end.w})
	for i in range(rows.size() - 2, -1, -1):
		edge.append({"p": rows[i].p, "out": -Vector2(rows[i].side), "w": rows[i].w})
	var walls := PackedVector3Array()
	var offsets := [0.0, 0.12, 0.34, 0.58, 0.85]
	var heights := [-0.035, 0.10, 0.30, 0.14, -0.04]
	var previous := -1
	for i in edge.size():
		var row: Dictionary = edge[i]
		var p: Vector2 = row.p
		var out: Vector2 = row.out
		var width := float(row.w)
		var start := s.moss.count
		for j in offsets.size():
			var q := p + out * (width + float(offsets[j]))
			var wave := 0.92 + 0.13 * sin(float(i) * 0.71) + 0.08 * cos(float(i) * 1.4)
			# Low lips at the entrance keep the close camera above the moss.
			var h := height_at(q) + float(heights[j]) * wave * smoothstep(57.2, 58.1, q.x) * \
				lerpf(0.40, 1.0, smoothstep(59.0, 61.5, q.x))
			s.moss.vertex(Vector3(q.x, h, q.y))
		if previous >= 0:
			var prev: Dictionary = edge[i - 1]
			var a: Vector2 = Vector2(prev.p) + Vector2(prev.out) * float(prev.w)
			var b := p + out * width
			var middle := a.lerp(b, 0.5)
			# The old field already provides the boundary at the entrance.
			if middle.distance_to(GROUND.field_nearest(middle)) > 1.0 and not REACH_MAP.opens_bank_edge(middle):
				for j in offsets.size() - 1:
					s.moss.quad(previous + j, start + j, start + j + 1, previous + j + 1)
				var low_a := Vector3(a.x, height_at(a) - 0.12, a.y)
				var low_b := Vector3(b.x, height_at(b) - 0.12, b.y)
				var high_a := low_a + Vector3.UP * 2.7
				var high_b := low_b + Vector3.UP * 2.7
				for vertex: Vector3 in [low_a, low_b, high_a, high_a, low_b, high_b]:
					walls.append(vertex)
		previous = start
	var wall := ConcavePolygonShape3D.new()
	wall.backface_collision = true
	wall.set_faces(walls)
	_add_shape(wall, "MossBanks")

func _landmarks(s: SCULPT) -> void:
	var green := Color("789d36").srgb_to_linear()
	var lime := Color("9fb849").srgb_to_linear()
	# Ferns lie beyond the walking lip, with room around the feeding marker.
	for p: Vector2 in [Vector2(58.4, -39.6), Vector2(60.4, -36.1), Vector2(61.6, -38.8),
			Vector2(63.0, -39.1), Vector2(64.7, -35.4), Vector2(65.9, -39.2)]:
		var at := Vector3(p.x, height_at(p) - 0.025, p.y)
		s.fern(at, 0.52 + 0.10 * sin(p.x * 2.0), p.x, green.lerp(lime, 0.4))
	# A root from the tree behind the pocket shelters the resident from the wind.
	var roots: Array[Vector3] = []
	for p: Vector2 in [Vector2(65.8, -39.4), Vector2(66.6, -38.3), Vector2(66.91, -37.84), Vector2(67.35, -37.12)]:
		roots.append(Vector3(p.x, height_at(p) + (0.52 if p.x > 66.2 else -0.08), p.y))
	s.tube(s.wood, roots, [0.10, 0.48, 0.44, 0.06], Color.WHITE, 10, 5, 0.16)
	for p: Vector2 in [Vector2(65.8, -39.1), Vector2(66.1, -39.3), Vector2(67.11, -37.28)]:
		s.mushroom(Vector3(p.x, height_at(p) + 0.01, p.y), 0.22, p.x)

## The path opens onto uneven wooded slopes. Low overlapping turf and broad
## clovers obscure the far terrain's straight horizon without blocking the walk.
func _woodland_edge(s: SCULPT) -> void:
	var jade := Color("61933b").srgb_to_linear()
	var lime := Color("a4b944").srgb_to_linear()
	var green := Color("769e37").srgb_to_linear()
	for i in 7:
		var p := Vector2(67.15 + 0.30 * sin(i * 2.4), -46.0 + float(i) * 3.0)
		# The old backdrop now borders an open trail. Keep the high
		# crowns on the outer slope, away from the maple and its soil.
		if i == 3 or i == 4:
			p = REACH_MAP.OLD_TREES[i-3]
		var base := Vector3(p.x, GROUND.render_height(p.x, p.y) - 0.17, p.y)
		var size := Vector2(1.80,1.74) if i == 3 or i == 4 else Vector2(1.46 + 0.09 * sin(i), 2.35)
		s.cushion(base, size, 0.77 + 0.19 * cos(i * 1.7), i * 1.6)
		var crown := base + Vector3.UP * (0.67 + 0.15 * cos(i * 1.7))
		GREENHOUSE.umbrella(s, crown, 1.30 + 0.19 * sin(i * 2.1), i * 2.4, jade.lerp(lime, 0.33))
	# Small groups on the outer edges have visible stems and folded leaflets.
	for p: Vector2 in [Vector2(58.8, -35.1), Vector2(60.1, -34.5), Vector2(62.3, -34.2),
			Vector2(65.2, -34.2), Vector2(67.0, -33.52), Vector2(58.0, -42.1),
			Vector2(60.7, -43.7), Vector2(63.0, -44.2), Vector2(66.6, -43.2)]:
		var at := Vector3(p.x, GROUND.render_height(p.x, p.y) - 0.04, p.y)
		s.cushion(at, Vector2(0.59, 0.65), 0.20, p.x)
		GREENHOUSE.umbrella(s, at + Vector3.UP * 0.10, 0.69 + 0.13 * sin(p.x * 2.0), p.x, green.lerp(lime, 0.30))
		GREENHOUSE.clover(s, at + Vector3(0.30, 0.05, 0.18), 0.43, p.x * 1.9, jade.lerp(lime, 0.45))
	# Ground-level clumps soften the steep verge. The bank remains open for the
	# lantern, pool and walking lane on the other side.
	for p: Vector2 in [Vector2(59.1, -36.4), Vector2(60.5, -36.25), Vector2(61.7, -35.85),
			Vector2(62.7, -35.67), Vector2(63.7, -35.38), Vector2(64.7, -35.53), Vector2(65.4, -34.88),
			Vector2(61.1, -38.85), Vector2(62.8, -38.82), Vector2(65.6, -39.55)]:
		for j in 3:
			var a := p.x * 2.4 + float(j) * 2.1
			var q := p + Vector2(cos(a), sin(a)) * (0.10 + 0.07 * float(j))
			var at := Vector3(q.x, height_at(q) + 0.10, q.y)
			s.cushion(at, Vector2(0.19, 0.25), 0.11 + 0.025 * sin(a), a)
			s.tuft(at + Vector3.UP * 0.07, 0.13 + 0.03 * sin(a), a, green.lerp(lime, 0.34))
			if j == 1:
				GREENHOUSE.clover(s, at + Vector3.UP * 0.08, 0.35, a, jade.lerp(lime, 0.35))
			elif j == 2:
				GREENHOUSE.flower(s, at + Vector3.UP * 0.07, 0.25, a, Color("d497b6").srgb_to_linear())
	# Several low patches have rounded leaf edges and overlapping moss. Keep
	# them on the outside of the upper path, below the camera's sightline.
	for p: Vector2 in [Vector2(61.8, -34.9), Vector2(63.1, -34.7), Vector2(64.4, -34.6),
			Vector2(65.8, -34.8), Vector2(66.8, -34.02)]:
		for j in 3:
			var a := p.x * 1.9 + float(j) * 2.4
			var q := p + Vector2(cos(a), sin(a)) * (0.12 + 0.14 * float(j))
			GROWTH.moss(s, q, Vector2(0.29, 0.34), 0.16, a, _lookout_lift(q))
			var at := Vector3(q.x, height_at(q) + 0.055, q.y)
			if j != 1:
				GROWTH.clover(s, at, 0.48 + 0.08 * sin(a), a, jade.lerp(lime, 0.50))
			else:
				s.bell(at, 0.37, a, Color("d39ab4").srgb_to_linear())
