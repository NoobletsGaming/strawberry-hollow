extends Node3D
const WET := preload("res://features/hollow/glen/land/stream_dressing.gd")
const REED_BANK := preload("res://features/hollow/glen/land/reed_bank.gd")
const BRAID := preload("res://features/hollow/glen/land/living_braid.gd")
const WRAP := preload("res://features/hollow/glen/land/crossing_knots.gd")
## Clover Reach. Geometry and collision use route coordinates. The caller owns
## the adventure state and supplies the three openings through set_open().

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const GROVE := preload("res://features/hollow/glen/land/river_wood.gd")
const HERO := preload("res://features/hollow/glen/land/hero_clover.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const TURF := preload("res://features/hollow/glen/land/reach_turf.gdshader")
const LEAF := preload("res://features/hollow/glen/land/reach_leaf.gdshader")
const WATER := preload("res://features/hollow/glen/land/reach_water.gdshader")
const MOSS := preload("res://features/hollow/glen/land/moss.gdshader")
const BARK := preload("res://features/hollow/glen/land/bark.gdshader")
const STONE := preload("res://features/hollow/glen/land/stone.gdshader")
const TIMBER := preload("res://features/hollow/glen/land/reach_timber.gdshader")

const X_TILES := MAP.X_TILES
const Z_TILES := MAP.Z_TILES
const LEAF_DARK := Color("66983b")
const LEAF_GOLD := Color("b4c84e")

var grove := GROVE.new()
var _built := false
var _next := 0
var _lip_open := false
var _bridge_open := [false, false]
var _lip: StaticBody3D
var _bridges: Array[StaticBody3D] = []
var _portals: Array[StaticBody3D] = []
var _stream_surface: ShaderMaterial
var _boat := Vector4.ZERO
var _turf: ShaderMaterial
var _leaf: ShaderMaterial
var _moss: ShaderMaterial
var _bark: ShaderMaterial
var _stone: ShaderMaterial
var _timber: ShaderMaterial
var _paint: StandardMaterial3D
var _season := -1
var _hearts: Array[ShaderMaterial] = []

static func entry() -> Vector3:
	return MAP.entry()

static func contains(p: Vector3, lip: bool, material: bool, living: bool) -> bool:
	return MAP.contains(p, lip, material, living)

static func safe_point(p: Vector3, lip: bool, material: bool, living: bool) -> Vector3:
	return MAP.safe_point(p, lip, material, living)

static func opens_bank_edge(p: Vector2) -> bool:
	return MAP.opens_bank_edge(p)

static func bridge_ends(i: int) -> PackedVector3Array:
	return MAP.bridge_ends(i)

static func bridge_anchor(i: int, end: int) -> Transform3D:
	return MAP.shore_pose(i, end)

static func plot(i: int) -> Transform3D:
	return MAP.plot_pose(i)

static func overlook(i: int) -> Transform3D:
	return MAP.overlook_pose(i)

static func walk_route(i: int) -> PackedVector3Array:
	return MAP.walk_route(i)

func _shader(code: Shader) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = code
	return result

func _mesh(mesh: Mesh, label: String, parent: Node3D = null, shadow := true) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.set_meta(&"surface",label)
	if not shadow:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else self).add_child(item)
	return item

func _body(label: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	return body

func _shape(body: StaticBody3D, shape: Shape3D) -> void:
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)

func _faces(body: StaticBody3D, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	_shape(body, shape)

func setup() -> void:
	while not _built:
		build_step()

## Start while Chibi is still walking through the meadow. Divide geometry
## into individual batches so distant trees do not delay the village.
func build_step() -> bool:
	if _built:
		return true
	if not _turf:
		_turf = _shader(TURF)
		_leaf = _shader(LEAF)
		_moss = _shader(MOSS)
		_moss.set_shader_parameter("cushions", true)
		_bark = _shader(BARK)
		_stone = _shader(STONE)
		_timber = _shader(TIMBER)
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paint.roughness = 0.82
	var tiles := (X_TILES.size()-1)*(Z_TILES.size()-1)
	var step := _next
	_next += 1
	if step < tiles * 2:
		var tile := int(step / 2)
		var x := int(tile / (Z_TILES.size()-1))
		# The playable belt first, then its northern and southern edges.
		var z: int = [1,0,2][tile % (Z_TILES.size()-1)]
		if step % 2 == 0:
			_terrain_tile(float(X_TILES[x]), float(X_TILES[x+1]), float(Z_TILES[z]), float(Z_TILES[z+1]))
		else:
			_cover_tile(float(X_TILES[x]), float(X_TILES[x+1]), float(Z_TILES[z]), float(Z_TILES[z+1]))
		return false
	match step - tiles * 2:
		0: _stream()
		1: _walk_collision()
		2: _make_lip()
		3: _make_bridge(0)
		4: _make_bridge(1)
		_:
			if not grove.prepare(self):
				return false
			_built = true
			_apply_open()
			advance(0.0, 8.0, 0)
	return _built

## The caller can change these before setup. A closed lip has a full-height
## collision wall, including the small opening in the older fern bank.
func set_open(lip: bool, material: bool, living: bool) -> void:
	_lip_open = lip
	_bridge_open = [material, living]
	if _built:
		_apply_open()

func _apply_open() -> void:
	if _lip:
		_lip.visible = not _lip_open
		_lip.collision_layer = 0 if _lip_open else 1
	for i in _bridges.size():
		var open := bool(_bridge_open[i])
		_bridges[i].visible = open
		_bridges[i].collision_layer = 1 if open else 0
		_portals[i].collision_layer = 0 if open else 1

func advance(_delta: float, _hour: float, season: int) -> void:
	if not _built or season == _season:
		return
	_season = clampi(season, 0, 3)
	grove._banks.set_season(_season)
	for material: ShaderMaterial in [_turf, _leaf, _moss]+_hearts:
		material.set_shader_parameter("season_tint", GROUND.SEASONS[_season])

func _terrain_tile(x0: float, x1: float, z0: float, z1: float) -> void:
	var surface := SCULPT.Surface.new()
	var active := z0 == MAP.Z_TILES[1] or (x0 >= 80.0 and x0 < 87.0)
	var step := MAP.TURF_STEP if active else 1.0
	var nx := ceili((x1 - x0) / step)
	var nz := ceili((z1 - z0) / step)
	for i in nx + 1:
		for j in nz + 1:
			var p := Vector2(lerpf(x0, x1, float(i) / nx), lerpf(z0, z1, float(j) / nz))
			var distance := MAP.trail_distance(p) if p.x < MAP.RAIN_X_MAX + 1.5 and p.y > -49.0 and p.y < -24.0 else INF
			var wear := 1.0 - smoothstep(0.24, 0.98, distance + 0.08 * sin(p.x * 3.1 + p.y * 2.7))
			for plot_point: Vector2 in MAP.PLOTS:
				var q := (p - plot_point) / Vector2(1.55, 1.40)
				wear = maxf(wear, (1.0 - smoothstep(0.65, 1.12, q.length())) * 0.68)
			var h := MAP.turf_height(p,distance)
			surface.vertex(Vector3(p.x, h, p.y), Vector2(wear, 0.0))
	for i in nx:
		for j in nz:
			var a := i * (nz + 1) + j
			surface.quad(a, a + nz + 1, a + nz + 2, a + 1)
	_mesh(surface.finish(_turf), "ReachGround", self, false)

func _stream() -> void:
	var surface := SCULPT.Surface.new()
	var last := -1
	for i in 257:
		var z := lerpf(-70.0, -6.0, float(i) / 256.0)
		var x := MAP.stream_x(z)
		var width := MAP.stream_width(z) + 0.42
		# Store the signed distance from each sculpted edge. The distance
		# across the sheet is linear and exact within this row.
		var west := x-width+.26
		var east := x+width-.26
		if z >= WET.Z0 and z <= WET.Z1:
			west = WET._edge_x(z,-1.0)
			east = WET._edge_x(z,1.0)
		var start := surface.count
		for j in 5:
			var p := Vector2(x + width * (float(j) * 0.5 - 1.0), z)
			surface.vertex(Vector3(p.x, MAP.water_y(z), p.y), Vector2(p.x-west,east-p.x))
		if last >= 0:
			for j in 4:
				surface.quad(last + j, start + j, start + j + 1, last + j + 1)
		last = start
	_stream_surface = _shader(WATER)
	_mesh(surface.finish(_stream_surface), "RunningWater", self, false)

## In route space, xy is the centre and zw is the unit tangent multiplied by
## the wet half width. A zero vector removes the contact from this clearing.
func shadow_on_water(mark: Vector4) -> void:
	if not _stream_surface or _boat.is_equal_approx(mark):
		return
	_boat = mark
	_stream_surface.set_shader_parameter(&"hull", mark)

## A continuous ground collider lies below the path and the water. Walls follow
## the shores and the clearing edge. Only the two bridge portals can open.
func _walk_collision() -> void:
	var floor := PackedVector3Array()
	var nx := 121
	var nz := 54
	var vertices := PackedVector3Array()
	for i in nx + 1:
		var x := lerpf(65.30, MAP.RAIN_X_MAX + 0.25, float(i) / nx)
		for j in nz + 1:
			var z := lerpf(-47.45, -25.55, float(j) / nz)
			vertices.append(_floor(Vector2(x, z)))
	for i in nx:
		for j in nz:
			var k := i * (nz + 1) + j
			var a := vertices[k]
			var b := vertices[k + nz + 1]
			var c := vertices[k + nz + 2]
			var d := vertices[k + 1]
			for v: Vector3 in [a, b, d, d, b, c]:
				floor.append(v)
	var body := _body("ReachGround")
	_faces(body, floor)
	var walls := PackedVector3Array()
	walls = _wall(walls, Vector2(68.8, MAP.Z_MIN), Vector2(MAP.RAIN_JOIN_X, MAP.Z_MIN))
	walls = _wall(walls, Vector2(68.8, MAP.Z_MAX), Vector2(MAP.RAIN_JOIN_X, MAP.Z_MAX))
	# The old east wall now opens onto two approaches. The return walls at
	# each end retain the original narrow strips of bank.
	walls = _wall(walls, Vector2(MAP.RAIN_JOIN_X, MAP.Z_MIN), Vector2(MAP.RAIN_JOIN_X, MAP.RAIN_Z_MIN))
	walls = _wall(walls, Vector2(MAP.RAIN_JOIN_X, MAP.RAIN_Z_MIN), Vector2(MAP.RAIN_X_MAX, MAP.RAIN_Z_MIN))
	walls = _wall(walls, Vector2(MAP.RAIN_X_MAX, MAP.RAIN_Z_MIN), Vector2(MAP.RAIN_X_MAX, MAP.RAIN_Z_MAX))
	walls = _wall(walls, Vector2(MAP.RAIN_X_MAX, MAP.RAIN_Z_MAX), Vector2(MAP.RAIN_JOIN_X, MAP.RAIN_Z_MAX))
	walls = _wall(walls, Vector2(MAP.RAIN_JOIN_X, MAP.RAIN_Z_MAX), Vector2(MAP.RAIN_JOIN_X, MAP.Z_MAX))
	walls = _wall(walls, Vector2(68.8, MAP.Z_MIN), Vector2(68.8, -36.23))
	walls = _wall(walls, Vector2(68.8, -34.43), Vector2(68.8, MAP.Z_MAX))
	# Follow both sides of the narrow lip path back to the old fern walk.
	var seam: Array[Vector2] = [Vector2(65.5, -36.4), Vector2(67.5, -35.4), Vector2(68.8, -35.33)]
	for sign_value: float in [-1.0, 1.0]:
		for i in seam.size() - 1:
			var a := seam[i]
			var b := seam[i + 1]
			var side := Vector2(-(b - a).y, (b - a).x).normalized() * sign_value * 0.90
			walls = _wall(walls, a + side, b + side)
	var breaks := MAP.shore_breaks()
	var gates: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for k in breaks.size() - 1:
		var a := breaks[k]
		var b := breaks[k + 1]
		var steps := ceili((b - a) / 0.32)
		for j in steps:
			var z0 := lerpf(a, b, float(j) / steps)
			var z1 := lerpf(a, b, float(j + 1) / steps)
			for side: float in [-1.0, 1.0]:
				var p := Vector2(MAP.stream_x(z0) + side * (MAP.stream_width(z0) + 0.48), z0)
				var q := Vector2(MAP.stream_x(z1) + side * (MAP.stream_width(z1) + 0.48), z1)
				if k == 1:
					gates[0] = _wall(gates[0], p, q)
				elif k == 3:
					gates[1] = _wall(gates[1], p, q)
				else:
					walls = _wall(walls, p, q)
	# The tree roots and little pools share the same outline as the map.
	var rim := MAP.RAIN.boundary()
	for i in rim.size():
		walls = _wall(walls,rim[i-1],rim[i])
	_faces(body, walls)
	for i in 2:
		var portal := _body("ClosedShore%d" % i)
		_faces(portal, gates[i])
		_portals.append(portal)
	# Tree trunks have a little clearance around their roots.
	for p: Vector2 in MAP.OLD_TREES + MAP.TREES:
		if p.x > MAP.RAIN_X_MAX or p.y < MAP.RAIN_Z_MIN or p.y > MAP.RAIN_Z_MAX:
			continue
		var trunk := CylinderShape3D.new()
		trunk.radius = 1.70
		trunk.height = 5.0
		var tree := _body("TreeFoot")
		tree.position = _floor(p) + Vector3.UP * 2.25
		_shape(tree, trunk)

func _floor(p: Vector2) -> Vector3:
	return Vector3(p.x, MAP.floor_y(p), p.y)

func _wall(out: PackedVector3Array, a: Vector2, b: Vector2) -> PackedVector3Array:
	var low_a := _floor(a) - Vector3.UP * 0.22
	var low_b := _floor(b) - Vector3.UP * 0.22
	var high_a := low_a + Vector3.UP * 3.2
	var high_b := low_b + Vector3.UP * 3.2
	for point: Vector3 in [low_a, low_b, high_a, high_a, low_b, high_b]:
		out.append(point)
	return out

func _make_lip() -> void:
	_lip = _body("RootAtTheLip")
	var side := Vector2(-MAP.FORWARD.y, MAP.FORWARD.x)
	var a: Vector2 = MAP.LIP - side * 1.03
	var b: Vector2 = MAP.LIP + side * 1.03
	var wall := PackedVector3Array()
	wall = _wall(wall, a, b)
	_faces(_lip, wall)
	var s := SCULPT.new()
	var mid := _floor(MAP.LIP)
	var left := _floor(a) - Vector3.UP * 0.12
	var right := _floor(b) - Vector3.UP * 0.12
	s.tube(s.wood, [left, left.lerp(mid, 0.47) + Vector3.UP * 0.43,
		mid + Vector3.UP * 0.53, mid.lerp(right, 0.57) + Vector3.UP * 0.36, right],
		[0.20, 0.24, 0.25, 0.20, 0.13], Color.WHITE, 9, 5, 0.17)
	s.cushion(mid + Vector3.UP * 0.66, Vector2(0.30, 0.42), 0.13, 2.3)
	s.clover(mid + Vector3.UP * 0.74, 0.34, 2.4, LEAF_GOLD.srgb_to_linear())
	_mesh(s.wood.finish(_bark), "LipRoot", _lip)
	_mesh(s.moss.finish(_moss), "LipMoss", _lip)
	_mesh(s.foliage.finish(_leaf), "LipLeaves", _lip)
	_mesh(s.herbs.finish(_paint), "LipStems", _lip)

func _make_bridge(i: int) -> void:
	var bridge := _body("TimberBridge" if i == 0 else "LivingBridge")
	_bridges.append(bridge)
	var ends := MAP.bridge_ends(i)
	var half := float(MAP.BRIDGE_HALF[i])
	var deck := PackedVector3Array()
	for j in 16:
		var x0 := lerpf(ends[0].x, ends[1].x, float(j) / 16.0)
		var x1 := lerpf(ends[0].x, ends[1].x, float(j + 1) / 16.0)
		var z := ends[0].z
		var a := Vector3(x0, MAP.bridge_y(Vector2(x0, z), i), z - half)
		var b := Vector3(x1, MAP.bridge_y(Vector2(x1, z), i), z - half)
		var c := Vector3(x1, MAP.bridge_y(Vector2(x1, z), i), z + half)
		var d := Vector3(x0, MAP.bridge_y(Vector2(x0, z), i), z + half)
		for v: Vector3 in [a, b, d, d, b, c]:
			deck.append(v)
	# Join the exact open shore corners. The ground under the river is
	# continuous, but a sideways step should never land under a bridge.
	var breaks := MAP.shore_breaks()
	for j in 2:
		var rail := MAP.rail(breaks[1 + i * 2 + j])
		deck = _wall(deck,rail[0],rail[1])
	_faces(bridge, deck)
	var s := SCULPT.new()
	if i == 0:
		_timber_deck(s, ends, half)
	else:
		_living_deck(s, ends, half)
	if s.wood.count > 0:
		_mesh(s.wood.finish(_timber), "LashedTimber", bridge)
	if s.foliage.count > 0:
		_mesh(s.foliage.finish(_leaf), "LivingLeaves", bridge)
	if s.herbs.count > 0:
		var stem_paint: Material = _paint if i == 0 else BRAID.stem_material(ends, half)
		_mesh(s.herbs.finish(stem_paint), "StemsAndCord", bridge)

## The boards rest on two long timbers, with cord wrapped around each end.
func _timber_deck(s: SCULPT, ends: PackedVector3Array, half: float) -> void:
	var z := ends[0].z
	for side: float in [-1.0, 1.0]:
		var a := ends[0] + Vector3(0.0, -0.17, side * half * 0.72)
		var b := ends[1] + Vector3(0.0, -0.17, side * half * 0.72)
		s.tube(s.wood, [a, a.lerp(b, 0.5) - Vector3.UP * 0.055, b], [0.105, 0.095, 0.11], Color.WHITE, 9, 6, 0.13)
	for j in 11:
		var t := (float(j) + 0.5) / 11.0
		var x := lerpf(ends[0].x, ends[1].x, t)
		var y := MAP.bridge_y(Vector2(x, z), 0)
		_plank(s.wood, Vector3(x, y - 0.055, z), Vector3(0.185, 0.055, half * 1.05), float(j))
		if j == 0 or j == 1 or j == 9 or j == 10:
			for side: float in [-1.0, 1.0]:
				WRAP.tie(s,Vector3(x,y-.09,z+side*half*.72))

## Three bevel rings make each board catch the light at its hand-cut edges.
func _plank(out: SCULPT.Surface, centre: Vector3, size: Vector3, phase: float) -> void:
	var outline := [Vector2(-1, -0.85), Vector2(-0.78, -1), Vector2(0.78, -1), Vector2(1, -0.85),
		Vector2(1, 0.85), Vector2(0.78, 1), Vector2(-0.78, 1), Vector2(-1, 0.85)]
	var last := -1
	for ring in 3:
		var start := out.count
		var inset: float = [0.91, 1.0, 0.91][ring]
		var y: float = [-size.y, size.y * 0.45, size.y][ring]
		for corner: Vector2 in outline:
			var p := centre + Vector3(corner.x * size.x * inset, y, corner.y * size.z * inset)
			p.z += 0.018 * sin(phase * 2.1 + p.x * 4.0)
			out.vertex(p, Vector2((p.x - centre.x) * 1.9 + phase * 0.29, p.z - centre.z))
		if last >= 0:
			for j in 8:
				var n := (j + 1) % 8
				out.quad(last + j, start + j, start + n, last + n)
		last = start
	var top := out.vertex(centre + Vector3.UP * size.y, Vector2(phase * 0.29, 0.0))
	for j in 8:
		out.tri(top, last + (j + 1) % 8, last + j)

func _living_deck(s: SCULPT, ends: PackedVector3Array, half: float) -> void:
	BRAID.append_stems(s, ends, half)
	for j in 10:
		for side: float in [-1.0, 1.0]:
			var at := BRAID.leaf_frame(ends, half, side, j)
			BRAID.append_leaf(s,Vector3.ZERO,BRAID.leaf_direction(side,half),
				.18,BRAID.leaf_tint(j,side),at)

## Details are batched by tile so the far side of the woods can be culled.
func _cover_tile(x0: float, x1: float, z0: float, z1: float) -> void:
	var s := SCULPT.new()
	var plants: Array[Vector4] = [
		Vector4(66.9, -38.6, 0.80, 0.3), Vector4(68.0, -33.0, 1.05, 1.4),
		Vector4(70.7, -39.7, 1.52, 2.5), Vector4(71.1, -31.1, 1.50, 0.7),
		Vector4(72.8, -40.9, 1.24, 2.1), Vector4(73.1, -32.7, 1.40, 4.2),
		Vector4(75.5, -43.7, 1.75, 1.9), Vector4(77.5, -34.3, 1.30, 3.2),
		Vector4(79.2, -44.8, 1.55, 5.0), Vector4(79.4, -26.8, 1.30, 0.6),
		Vector4(86.6, -43.6, 1.20, 2.4), Vector4(87.0, -27.2, 1.38, 3.7),
		Vector4(89.1, -36.8, 1.25, 1.2), Vector4(92.7, -29.4, 1.53, 0.8),
		Vector4(94.2, -36.8, 1.64, 4.3), Vector4(94.9, -41.0, 1.35, 2.3),
		Vector4(95.5, -30.45, 1.16, 5.2), Vector4(99.7, -44.4, 1.48, 1.8),
		Vector4(102.0, -46.1, 2.05, 0.7), Vector4(104.0, -30.8, 1.86, 2.1),
		Vector4(113.8, -36.5, 1.55, 4.2), Vector4(108.5, -25.5, 1.85, 3.3),
	]
	var clover := SCULPT.new()
	var dew := SCULPT.Surface.new()
	for plant: Vector4 in plants:
		if _in_tile(plant.x, plant.y, x0, x1, z0, z1):
			var p := Vector2(plant.x,plant.y)
			var green := LEAF_DARK.srgb_to_linear().lerp(LEAF_GOLD.srgb_to_linear(),.33+.20*sin(plant.w))
			var near := plant.z > 1.18 and p.x < 95 and p.y < -28.0
			HERO.append(clover,dew,_floor(p)-Vector3.UP*.093,plant.z,plant.w,green,near)
			_moss_pad(s,p,Vector2(plant.z*.28,plant.z*.34),.146,plant.w)
	if clover.foliage.count > 0:
		var group := HERO.mount(self,clover,dew,dew.count > 0)
		for mesh: MeshInstance3D in group.get_children():
			_hearts.append(mesh.mesh.surface_get_material(0))
	for tree: Vector2 in MAP.TREES:
		if _in_tile(tree.x, tree.y, x0, x1, z0, z1):
			_tree(s, tree)
	if z0 < -48.0 or z1 > -25.0:
		if s.wood.count > 0:
			_mesh(s.wood.finish(_bark), "DistantRoots")
		if s.foliage.count > 0:
			_mesh(s.foliage.finish(_leaf), "DistantLeaves")
		if s.herbs.count > 0:
			_mesh(s.herbs.finish(_paint), "DistantStems", self, false)
		if s.moss.count > 0:
			_mesh(s.moss.finish(_moss), "DistantMoss", self, false)
		return
	for i in MAP.PLOTS.size():
		var p: Vector2 = MAP.PLOTS[i]
		if _in_tile(p.x, p.y, x0, x1, z0, z1):
			_plot(s, p, i)
	for i in MAP.VIEWS.size():
		var p: Vector2 = MAP.VIEWS[i]
		if _in_tile(p.x, p.y, x0, x1, z0, z1):
			_overlook(s, p, i)
	# Broken groups along the stream leave open water and both crossings clear.
	var rng := RandomNumberGenerator.new()
	rng.seed = 70139
	for j in 18:
		var z := -47.0 + float(j) * 1.23
		for side: float in [-1.0, 1.0]:
			var p := Vector2(MAP.stream_x(z) + side * (MAP.stream_width(z) + rng.randf_range(0.16, 0.72)), z)
			if not _in_tile(p.x, p.y, x0, x1, z0, z1):
				continue
			if absf(z - float(MAP.BRIDGE_Z[0])) < 1.25 or absf(z - float(MAP.BRIDGE_Z[1])) < 1.20:
				continue
			_shore_group(s, p, j, side)
	if s.wood.count > 0:
		_mesh(s.wood.finish(_bark), "ReachTrunks")
	if s.foliage.count > 0:
		_mesh(s.foliage.finish(_leaf), "LuminousClover")
	if s.herbs.count > 0:
		_mesh(s.herbs.finish(_paint), "RootsAndShoots", self, false)
	if s.moss.count > 0:
		_mesh(s.moss.finish(_moss), "MossPads", self, false)
	if s.stone.count > 0:
		_mesh(s.stone.finish(_stone), "ShoreAndPlotStone")

func _in_tile(x: float, z: float, x0: float, x1: float, z0: float, z1: float) -> bool:
	return x >= x0 and x < x1 and z >= z0 and z < z1

func _tree(s: SCULPT, p: Vector2) -> void:
	var at := _floor(p) - Vector3.UP * 0.15
	var turn := p.x * 0.72 + p.y * 0.29
	var direction := Vector3(cos(turn), 0.0, sin(turn))
	var top := at + direction * 1.7 + Vector3.UP * 9.0
	s.tube(s.wood, [at - Vector3.UP * 0.2, at + Vector3.UP * 2.0, at + direction * 0.7 + Vector3.UP * 5.5, top],
		[1.20, 0.88, 0.57, 0.09], Color.WHITE, 12, 6, 0.18, 2.4)
	for j in 5:
		var a := turn + float(j) * TAU / 5.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var end := at + d * (2.3 + 0.35 * sin(a))
		end.y = MAP.terrain(Vector2(end.x, end.z)) - 0.11
		var q := Vector2(end.x, end.z)
		if MAP.trail_distance(q) > 1.35:
			s.tube(s.wood, [at + Vector3.UP * 1.1, at + d * 1.05 + Vector3.UP * 0.20, end],
				[0.46, 0.31, 0.025], Color.WHITE, 9, 5, 0.14)
		var branch := at + d * (2.0 + 0.32 * sin(a * 2.0)) + Vector3.UP * (6.2 + float(j) * 0.48)
		s.tube(s.wood, [at + Vector3.UP * (4.5 + float(j) * 0.45), branch, branch + d * 0.65 + Vector3.UP * 0.5],
			[0.34, 0.20, 0.035], Color.WHITE, 8, 4, 0.13)
		for k in 3:
			var angle := a + float(k) * TAU / 3.0
			var dir := Vector3(cos(angle), 0.08, sin(angle)) * (1.2 + 0.2 * sin(a))
			s.heart(branch + d * 0.65 + Vector3.UP * 0.5, dir, 0.68, 0.19,
				LEAF_DARK.srgb_to_linear().lerp(LEAF_GOLD.srgb_to_linear(), 0.24 + float(k) * 0.14), 12)
	_moss_pad(s, p, Vector2(1.45, 1.34), 0.22, turn)

## Ground-following velvet patches have soft edges on every slope.
func _moss_pad(s: SCULPT, p: Vector2, size: Vector2, height: float, phase: float) -> void:
	var previous := -1
	for ring in 5:
		var t := 0.001 + 0.999 * float(ring) / 4.0
		var start := s.moss.count
		for j in 12:
			var a := TAU * float(j) / 12.0
			var w := 1.0 + 0.10 * sin(3.0 * a + phase) + 0.04 * cos(5.0 * a - phase)
			var q := p + Vector2(cos(a), sin(a)) * size * t * w
			var h := MAP.terrain(q) - 0.045 + height * pow(maxf(0.0, 1.0 - t * t), 0.72)
			s.moss.vertex(Vector3(q.x, h, q.y), Vector2(t, float(j) / 12.0))
		if previous >= 0:
			for j in 12:
				var n := (j + 1) % 12
				s.moss.quad(previous + j, start + j, start + n, previous + n)
		previous = start

func _plot(s: SCULPT, p: Vector2, index: int) -> void:
	# A level patch with a few weathered roots and stones at its back. The
	# approach stays open for carrying materials into the future home.
	for corner: Vector2 in [Vector2(1.45, -1.25), Vector2(1.45, 1.25), Vector2(-1.35, -1.25), Vector2(-1.35, 1.25)]:
		var q := p + corner
		var at := _floor(q) - Vector3.UP * 0.025
		s.pebble(at, Vector3(0.18, 0.12, 0.20), q.x)
		_moss_pad(s, q + Vector2(0.10, 0.04), Vector2(0.22, 0.27), 0.09, q.y)
	var back: Array[Vector3] = []
	for dz: float in [-1.10, -0.38, 0.42, 1.12]:
		var q := p + Vector2(1.48 + 0.05 * sin(dz * 4.0), dz)
		back.append(_floor(q) - Vector3.UP * 0.035)
	s.tube(s.wood, back, [0.055, 0.070, 0.060, 0.035], Color.WHITE, 7, 4, 0.12)
	for j in 3:
		var q := p + Vector2(1.72 + 0.06 * sin(float(j)), -0.65 + float(j) * 0.61)
		s.mushroom(_floor(q) - Vector3.UP * 0.015, 0.18 + 0.025 * float(j), q.y)
	if index == 0:
		var q := p + Vector2(1.65, -0.65)
		s.bloom(_floor(q), 0.31, q.x)

func _overlook(s: SCULPT, p: Vector2, index: int) -> void:
	# A low stone sits behind each viewing spot, facing the flowing water.
	var q := p + Vector2(-0.70 if index == 0 else 0.70, 0.08)
	var at := _floor(q) - Vector3.UP * 0.07
	s.pebble(at + Vector3.UP * 0.05, Vector3(0.48, 0.24, 0.39), q.x)
	_moss_pad(s, q + Vector2(0.12, 0.12), Vector2(0.33, 0.36), 0.18, q.y)
	for j in 3:
		var a := float(j) * 2.39996 + q.x
		var v := q + Vector2(cos(a), sin(a)) * 0.34
		s.tuft(_floor(v) - Vector3.UP * 0.015, 0.13, a, LEAF_GOLD.srgb_to_linear())

func _shore_group(s: SCULPT, p: Vector2, index: int, side: float) -> void:
	# The two dedicated mooring cushions replace the overlapping generic pad.
	if REED_BANK._near_tie(p, 0.49):
		return
	var phase := float(index) * 1.7 + side
	_moss_pad(s, p, Vector2(0.23, 0.39), 0.12 + 0.025 * sin(phase), phase)
	# The camera skims this bank during the ferry visit. Keep only low moss
	# inside its local sightline and leave the other shore groups unchanged.
	var low := REED_BANK.lens_near(p, 0.75)
	for j in 3:
		var a := phase + float(j) * 2.39996
		var q := p + Vector2(cos(a), sin(a)) * (0.10 + float(j) * 0.06)
		var at := Vector3(q.x, MAP.terrain(q) + 0.045, q.y)
		s.tuft(at, (0.042 if low else 0.11) + 0.012 * sin(a), a, LEAF_GOLD.srgb_to_linear().darkened(0.18))
	if index % 3 == 0:
		var q := p + Vector2(side * 0.19, 0.11)
		s.pebble(Vector3(q.x, MAP.terrain(q) - 0.035, q.y), Vector3(0.19, 0.14, 0.23), phase)
	elif index % 3 == 1:
		if not low:
			s.rush(_floor(p), 0.42 + 0.06 * sin(phase), phase)
	else:
		s.bell(_floor(p), 0.16 if low else 0.32, phase, Color("cb8fb8").srgb_to_linear())
