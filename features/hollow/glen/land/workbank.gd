extends Node3D
## A quiet dyer's corner on the far bank. Geometry has no frame processing.
## The adventure owns the press, residents, interaction and route state.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const WOOD := preload("res://features/hollow/glen/land/reach_timber.gdshader")
const LEAF := preload("res://features/hollow/glen/land/reach_leaf.gdshader")
const TURF := preload("res://features/hollow/glen/land/reach_turf.gdshader")

const SHAPE := preload("res://features/hollow/glen/land/work_shape.gd")
const CENTRE := SHAPE.CENTRE
const RIGHT := SHAPE.RIGHT
const FRONT := SHAPE.FRONT
const YAW := SHAPE.YAW
const SEATS := SHAPE.SEATS
const WEST_PATH := [Vector2(89.6, -41.3), Vector2(90.25, -40.8), Vector2(90.85, -40.12), Vector2(91.36, -39.73)]
const NORTH_PATH := [Vector2(88.7, -34.8), Vector2(87.55, -35.5), Vector2(87.15, -37.2),
	Vector2(87.9, -38.5), Vector2(89.0, -39.5), Vector2(90.25, -40.8), Vector2(90.85, -40.12)]

var _built := false
var _site: Node3D
var _step: MeshInstance3D
var _open_roof: MeshInstance3D
var _rolled_roof: MeshInstance3D
var _rolled := false
# This corner can stay unbuilt through an entire village visit. Allocate
# its ribbon node only when there is a parent ready to own it.
const RIBBONS := preload("res://features/hollow/glen/blooms/sample_ribbons.gd")
var samples: RIBBONS
var _press: Node3D
var _press_mode := Node.PROCESS_MODE_INHERIT
var _turf: ShaderMaterial
var _leaf: ShaderMaterial
var _season := -1

## Coordinates are route-local. The site's +Z faces the person at the press.
static func to_route(local: Vector2) -> Vector2:
	return CENTRE + RIGHT * local.x + FRONT * local.y

static func player_mount() -> Transform3D:
	var p := to_route(Vector2(0.0, 0.55))
	return Transform3D(Basis(Vector3.UP, YAW), MAP.position_on(p))

static func site_frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, YAW), Vector3(CENTRE.x, player_mount().origin.y, CENTRE.y))

## The origin is the bare bench top. The real press fits 0.75 by 0.38 metres.
static func press_mount() -> Transform3D:
	return site_frame() * Transform3D(Basis.IDENTITY, Vector3.UP * 0.42)

## Seat contact is the middle of the shell, at hip height. -Z faces the bench.
static func seat_mount(index: int) -> Transform3D:
	var p: Vector2 = SEATS[clampi(index, 0, 1)]
	var q := to_route(p)
	var at := Vector3(q.x, MAP.floor_y(q) + 0.245, q.y)
	var facing := Vector3(CENTRE.x - q.x, 0.0, CENTRE.y - q.y)
	return Transform3D(Basis.looking_at(facing, Vector3.UP), at)

## A standing visitor has room behind the seats and faces the conversation.
static func visitor_mount() -> Transform3D:
	var q := to_route(Vector2(1.85, 0.85))
	var facing := Vector3(CENTRE.x - q.x, 0.0, CENTRE.y - q.y)
	return Transform3D(Basis.looking_at(facing, Vector3.UP), MAP.position_on(q))

## 0 approaches from the west, 1 from the north. The last point is the player.
static func approach(index: int) -> PackedVector3Array:
	var line: Array = WEST_PATH if index == 0 else NORTH_PATH
	var result := PackedVector3Array()
	for p: Vector2 in line:
		result.append(MAP.position_on(p))
	if index != 0:
		result.append(MAP.position_on(Vector2(WEST_PATH[-1])))
	return result

## No props occupy this lane. It stays clear of the player and the seats.
static func visitor_lane() -> PackedVector3Array:
	var result := PackedVector3Array()
	for local: Vector2 in [Vector2(2.35, 0.85), Vector2(2.10, 0.85), Vector2(1.85, 0.85)]:
		result.append(MAP.position_on(to_route(local)))
	return result

func setup() -> void:
	if _built:
		return
	_site = Node3D.new()
	_site.name = "ColourCorner"
	add_child(_site)
	_site.transform = site_frame()
	var details := preload("res://features/hollow/glen/land/colour_details.gd").new()
	_site.add_child(details)
	details.setup()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.86
	var wood := ShaderMaterial.new()
	wood.shader = WOOD
	_leaf = ShaderMaterial.new()
	_leaf.shader = LEAF
	_turf = ShaderMaterial.new()
	_turf.shader = TURF
	var s := SCULPT.new()
	_build_bench(s)
	_build_footrest(wood)
	_build_awning(s, paint)
	_build_seats(s)
	_build_rack(s)
	samples = RIBBONS.new()
	_site.add_child(samples)
	samples.setup()
	_build_dye_plants(s)
	_mesh(s.wood.finish(wood), "CarvedWood", _site)
	_mesh(s.herbs.finish(paint), "CordAndBobbins", _site)
	_mesh(s.stone.finish(paint), "ShellsAndSeedHeads", _site)
	_mesh(s.foliage.finish(_leaf), "DyeLeaves", _site)
	_build_paths()
	_build_collision()
	_built = true
	set_season(0)
	set_awning_rolled(_rolled)

func _mesh(mesh: Mesh, label: String, parent: Node3D, shadow := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

## The caller supplies the real press, already set up, with no parent. Parking
## keeps it available for reuse and disables its engine processing.
func mount_press(press: Node3D) -> bool:
	if not _built or _press != null or press == null or press.get_parent() != null:
		return false
	_press = press
	_press_mode = press.process_mode
	_site.add_child(press)
	press.transform = Transform3D(Basis.IDENTITY, Vector3.UP * 0.42)
	set_press_parked(false)
	return true

func set_press_parked(parked: bool) -> void:
	if _press == null:
		return
	_press.visible = not parked
	_press.process_mode = Node.PROCESS_MODE_DISABLED if parked else _press_mode

func unmount_press() -> Node3D:
	if _press == null:
		return null
	var press := _press
	_site.remove_child(press)
	press.process_mode = _press_mode
	press.visible = true
	_press = null
	return press

## The roof can be rolled onto the back rail without moving the work surface.
func set_awning_rolled(rolled: bool) -> void:
	_rolled = rolled
	if not _built:
		return
	_open_roof.visible = not rolled
	_rolled_roof.visible = rolled

func set_season(season: int) -> void:
	var value := clampi(season, 0, 3)
	if not _built or value == _season:
		return
	_season = value
	for mat: ShaderMaterial in [_leaf, _turf]:
		mat.set_shader_parameter("season_tint", GROUND.SEASONS[value])

func _ground(x: float, z: float) -> float:
	var p := to_route(Vector2(x, z))
	return MAP.floor_y(p) - _site.position.y

func _uniform_tube(s: SCULPT, out: SCULPT.Surface, points: Array, radius: float, tint: Color,
		sides: int, steps: int, rib := 0.0) -> void:
	var radii := []
	radii.resize(points.size())
	radii.fill(radius)
	s.tube(out, points, radii, tint, sides, steps, rib)

# A stout little drawer runs under the bench. Chibi can plant both
# feet on it while pressing. It goes away before the runner is released.
const STEP := Vector3(-.135,.107,.338)

func _build_footrest(wood: Material) -> void:
	var s := SCULPT.new()
	_board(s.wood,Vector3(0,-.026,0),Vector3(.266,.026,.149),.21)
	_board(s.wood,Vector3(0,-.064,0),Vector3(.241,.026,.135),.82)
	for x: float in [-.17,.17]:
		_board(s.wood,Vector3(x,-.106,0),Vector3(.039,.040,.124),.14)
	_step = _mesh(s.wood.finish(wood),"PineStep",_site)
	footrest(.0)

func footrest(progress: float) -> void:
	if not _step:
		return
	var amount := smoothstep(.0,1.0,progress)
	_step.position = Vector3(STEP.x,STEP.y,lerpf(.0,STEP.z,amount))
	_step.visible = progress > .001

func _build_bench(s: SCULPT) -> void:
	# Three hand-hewn planks share one level mounting surface.
	for j in 3:
		var z := -0.015 + (float(j) - 1.0) * 0.14
		_board(s.wood, Vector3(0.0, 0.395, z), Vector3(0.49, 0.025, 0.069), float(j))
	var cord := Color("c39b60").srgb_to_linear()
	for x: float in [-0.35, 0.35]:
		for z: float in [-0.14, 0.14]:
			var foot := Vector3(x * 1.10, _ground(x * 1.10, z * 1.16) - 0.045, z * 1.16)
			var head := Vector3(x, 0.36, z)
			s.tube(s.wood, [foot, foot.lerp(head, 0.5) + Vector3(0.015, 0.0, 0.0), head],
				[0.048, 0.039, 0.045], Color.WHITE, 9, 4, 0.09)
			for loop in 3:
				var y := 0.307 + float(loop) * 0.018
				var ring: Array[Vector3] = []
				for k in 9:
					var a := TAU * float(k) / 8.0
					ring.append(Vector3(x + cos(a) * 0.046, y, z + sin(a) * 0.046))
				_uniform_tube(s, s.herbs, ring, 0.009, cord, 5, 1)
	for z: float in [-0.14, 0.14]:
		s.tube(s.wood, [Vector3(-0.38, 0.29, z), Vector3(0.0, 0.27, z), Vector3(0.38, 0.29, z)],
			[0.035, 0.027, 0.035], Color.WHITE, 8, 4, 0.07)
	for x: float in [-0.35, 0.35]:
		_uniform_tube(s, s.wood, [Vector3(x, 0.15, -0.14), Vector3(x, 0.15, 0.14)], 0.026, Color.WHITE, 8, 3)

func _board(out: SCULPT.Surface, centre: Vector3, size: Vector3, phase: float) -> void:
	var outline := [Vector2(-1, -0.84), Vector2(-0.96, -1), Vector2(0.96, -1), Vector2(1, -0.84),
		Vector2(1, 0.84), Vector2(0.96, 1), Vector2(-0.96, 1), Vector2(-1, 0.84)]
	var last := -1
	for ring in 3:
		var start := out.count
		var inset: float = [0.94, 1.0, 0.94][ring]
		var y: float = [-size.y, size.y * 0.45, size.y][ring]
		for corner: Vector2 in outline:
			var p := centre + Vector3(corner.x * size.x * inset, y, corner.y * size.z * inset)
			out.vertex(p, Vector2((p.z - centre.z) * 3.0 + phase * 0.29, p.x * 1.3))
		if last >= 0:
			for j in 8:
				var n := (j + 1) % 8
				out.quad(last + j, start + j, start + n, last + n)
		last = start
	var top := out.vertex(centre + Vector3.UP * size.y, Vector2(phase * 0.29, centre.x * 1.3))
	for j in 8:
		out.tri(top, last + (j + 1) % 8, last + j)

func _roof_point(u: float, v: float) -> Vector3:
	return Vector3(lerpf(-1.20, 1.20, u), lerpf(1.48, 1.12, v) - 0.045 * sin(PI * u),
		lerpf(-1.42, -0.23, v))

func _build_awning(s: SCULPT, paint: Material) -> void:
	var cord := Color("bd9157").srgb_to_linear()
	for x: float in [-1.15, 1.15]:
		var foot := Vector3(x, _ground(x, -1.39) - 0.07, -1.39)
		var back := Vector3(x, 1.46, -1.42)
		var front := Vector3(x, 1.10, -0.23)
		s.tube(s.wood, [foot, Vector3(x * 1.035, 0.72, -0.87), front],
			[0.057, 0.044, 0.033], Color.WHITE, 9, 5, 0.10)
		s.tube(s.wood, [foot.lerp(back, 0.66), back, front],
			[0.028, 0.035, 0.029], Color.WHITE, 8, 4, 0.06)
		for joint: Vector3 in [back, front]:
			for loop in 2:
				var points: Array[Vector3] = []
				for k in 9:
					var a := TAU * float(k) / 8.0
					points.append(joint + Vector3(cos(a) * 0.043, sin(a) * 0.042, (float(loop) - 0.5) * 0.018))
				_uniform_tube(s, s.herbs, points, 0.007, cord, 5, 1)
	for v: float in [0.0, 1.0]:
		var points: Array[Vector3] = []
		for k in 7:
			points.append(_roof_point(float(k) / 6.0, v) - Vector3.UP * 0.024)
		_uniform_tube(s, s.wood, points, 0.032, Color.WHITE, 8, 3, 0.08)
	# Two interlaced sets of narrow, bowed leaf strips leave small light gaps.
	var roof := SCULPT.new()
	for j in 18:
		_weave_strip(roof.herbs, true, j, 18, 9)
	for j in 9:
		_weave_strip(roof.herbs, false, j, 9, 18)
	for edge in 4:
		var points: Array[Vector3] = []
		for j in 17:
			var t := float(j) / 16.0
			var u := t if edge < 2 else float(edge - 2)
			var v := float(edge) if edge < 2 else t
			points.append(_roof_point(u, v) + Vector3.UP * 0.009)
		_uniform_tube(roof, roof.herbs, points, 0.020, cord, 6, 2)
	_open_roof = _mesh(roof.herbs.finish(paint), "WovenAwning", _site)
	# A second, compact bundle rests on the rear rail when the awning is rolled.
	var rolled := SCULPT.new()
	var bundle: Array[Vector3] = []
	for j in 9:
		var u := float(j) / 8.0
		bundle.append(Vector3(lerpf(-1.19, 1.19, u), 1.48 - 0.045 * sin(PI * u), -1.40))
	_uniform_tube(rolled, rolled.herbs, bundle, 0.085, Color("aa955d").srgb_to_linear(), 12, 2, 0.08)
	for x: float in [-0.83, 0.0, 0.83]:
		var loop: Array[Vector3] = []
		for j in 11:
			var a := TAU * float(j) / 10.0
			loop.append(Vector3(x, 1.48 - 0.045 * sin(PI * (x + 1.19) / 2.38) + sin(a) * 0.091,
				-1.40 + cos(a) * 0.091))
		_uniform_tube(rolled, rolled.herbs, loop, 0.010, cord, 5, 1)
	_rolled_roof = _mesh(rolled.herbs.finish(paint), "RolledAwning", _site)

func _weave_strip(out: SCULPT.Surface, warp: bool, index: int, count: int, crossings: int) -> void:
	var a := Color("a28e52").srgb_to_linear()
	var b := Color("d0b875").srgb_to_linear()
	var accent := Color("8a9656").srgb_to_linear()
	var tint := a.lerp(b, 0.42 + 0.16 * sin(float(index) * 2.1))
	if index % 6 == 1:
		tint = tint.lerp(accent, 0.65)
	var last := -1
	var steps := crossings * 2
	for j in steps + 1:
		var t := float(j) / float(steps)
		var across := (float(index) + 0.5) / float(count)
		var wave := 0.011 * cos(PI * (t * crossings - 0.5 + index)) * (1.0 if warp else -1.0)
		var start := out.count
		for k in 3:
			var offset := float(k - 1) * (0.35 / float(count))
			var u := across + offset if warp else t
			var v := t if warp else across + offset
			var p := _roof_point(u, v) + Vector3.UP * (wave + (0.003 if k == 1 else 0.0))
			out.vertex(p, Vector2(t, float(k) * 0.5), tint.lightened(0.035) if k == 1 else tint)
		if last >= 0:
			for k in 2:
				out.quad(last + k, start + k, start + k + 1, last + k + 1)
		last = start

func _build_seats(s: SCULPT) -> void:
	var shell_low := Color("a5694d").srgb_to_linear()
	var shell_high := Color("e6b58f").srgb_to_linear()
	var cord := Color("ba9157").srgb_to_linear()
	for seat: Vector2 in SEATS:
		var base := Vector3(seat.x, _ground(seat.x, seat.y), seat.y)
		var frame := Transform3D(Basis.looking_at(Vector3(-seat.x, 0.0, -seat.y), Vector3.UP), base)
		for j in 3:
			var a := TAU * float(j) / 3.0 + 0.3
			var top: Vector3 = frame * Vector3(cos(a) * 0.09, 0.18, sin(a) * 0.09)
			var foot: Vector3 = frame * Vector3(cos(a) * 0.18, 0.0, sin(a) * 0.18)
			foot.y = _ground(foot.x, foot.z) - 0.035
			s.tube(s.wood, [foot, foot.lerp(top, 0.53) + Vector3.UP * 0.012, top],
				[0.025, 0.020, 0.027], Color.WHITE, 7, 3, 0.08)
		var last := -1
		for ring in 10:
			var r: float = maxf(0.002, float(ring) / 6.0) if ring <= 6 else [1.0, 0.82, 0.40][ring - 7]
			var start := s.stone.count
			for j in 32:
				var a := TAU * float(j) / 32.0
				var rib := cos(10.0 * a)
				var scallop := 1.0 + 0.045 * rib * r
				var y := 0.245 + (0.043 + 0.038 * maxf(0.0, sin(a))) * r * r + 0.007 * rib * r
				if ring == 7:
					y -= 0.040
				elif ring == 8:
					y = 0.188
				elif ring == 9:
					y = 0.166
				var p := frame * Vector3(cos(a) * 0.245 * r * scallop, y, sin(a) * 0.225 * r * scallop)
				var tint := shell_low.lerp(shell_high, clampf(0.52 + 0.23 * rib + 0.20 * r, 0.0, 1.0))
				s.stone.vertex(p, Vector2(r, float(j) / 32.0), tint)
			if last >= 0:
				for j in 32:
					var n := (j + 1) % 32
					s.stone.quad(last + j, start + j, start + n, last + n)
			last = start
		var binding: Array[Vector3] = []
		for j in 17:
			var a := TAU * float(j) / 16.0
			binding.append(frame * Vector3(cos(a) * 0.12, 0.17, sin(a) * 0.12))
		_uniform_tube(s, s.herbs, binding, 0.012, cord, 5, 1)

func _build_rack(s: SCULPT) -> void:
	# The rail sits behind the press, between the two leaning posts.
	s.tube(s.wood, [Vector3(-1.14, 0.78, -0.94), Vector3(0.0, 0.75, -0.94), Vector3(1.14, 0.78, -0.94)],
		[0.032, 0.028, 0.032], Color.WHITE, 8, 4, 0.08)
	for j in 3:
		var x := (float(j) - 1.0) * 0.57
		var tint := Color("e3c696").srgb_to_linear()
		# Wooden bobbin, with two flared ends and a real wound thread.
		s.tube(s.wood, [Vector3(x - 0.12, 0.79, -0.84), Vector3(x, 0.79, -0.84), Vector3(x + 0.12, 0.79, -0.84)],
			[0.044, 0.023, 0.044], Color.WHITE, 9, 3, 0.06)
		var winding: Array[Vector3] = []
		for k in 73:
			var t := float(k) / 72.0
			var a := TAU * 8.0 * t
			winding.append(Vector3(x + lerpf(-0.077, 0.077, t), 0.79 + cos(a) * 0.048, -0.84 + sin(a) * 0.048))
		_uniform_tube(s, s.herbs, winding, 0.009, tint, 5, 1)

func _build_dye_plants(s: SCULPT) -> void:
	# Low clumps behind the rear rail suggest where the skein colours came from.
	var leaf := Color("78974b").srgb_to_linear()
	var colours := [Color("ae6257"), Color("d1a250"), Color("76969b")]
	for patch in 3:
		var x0 := (float(patch) - 1.0) * 0.65
		var z0 := -1.77 - 0.06 * float(patch % 2)
		var tint: Color = colours[patch].srgb_to_linear()
		for j in 3:
			var a := float(j) * TAU / 3.0 + float(patch) * 0.9
			var x := x0 + cos(a) * 0.11
			var z := z0 + sin(a) * 0.10
			var root := Vector3(x, _ground(x, z) - 0.02, z)
			var top := root + Vector3(cos(a) * 0.055, 0.24 + 0.035 * float((j + patch) % 3), sin(a) * 0.055)
			s.tube(s.herbs, [root, root.lerp(top, 0.52) + Vector3.RIGHT * 0.025, top],
				[0.013, 0.010, 0.006], leaf.darkened(0.24), 6, 3)
			for side: float in [-1.0, 1.0]:
				var turn := a + side * 1.1
				var d := Vector3(cos(turn), 0.18, sin(turn)) * 0.14
				s.heart(root.lerp(top, 0.38), d, 0.061, 0.022, leaf.lightened(0.025 * j), 12)
			for k in 3:
				var head := top + Vector3(cos(a + k * 2.1) * 0.024, float(k) * 0.024, sin(a + k * 2.1) * 0.024)
				_berry(s.stone, head, Vector3(0.027, 0.035, 0.027), tint)

func _berry(out: SCULPT.Surface, at: Vector3, size: Vector3, tint: Color) -> void:
	var last := -1
	for ring in 6:
		var phi := 0.005 + (PI - 0.01) * float(ring) / 5.0
		var start := out.count
		for j in 8:
			var a := TAU * float(j) / 8.0
			out.vertex(at + Vector3(cos(a) * sin(phi) * size.x, cos(phi) * size.y, sin(a) * sin(phi) * size.z),
				Vector2(float(j) / 8.0, float(ring) / 5.0), tint.lightened(0.10 * (1.0 - float(ring) / 5.0)))
		if last >= 0:
			for j in 8:
				var n := (j + 1) % 8
				out.quad(last + j, last + n, start + n, start + j)
		last = start

static func _path_distance(p: Vector2, line: Array) -> float:
	var best := INF
	for j in line.size() - 1:
		var a: Vector2 = line[j]
		var d: Vector2 = line[j + 1] - a
		var q := a + d * clampf((p - a).dot(d) / d.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(q))
	return best

func _build_paths() -> void:
	# One sampled surface joins both trails without overlapping ribbons.
	var out := SCULPT.Surface.new()
	var distances := PackedFloat32Array()
	var nx := 38
	var nz := 48
	for i in nx + 1:
		for j in nz + 1:
			var p := Vector2(lerpf(86.65, 91.95, float(i) / nx), lerpf(-41.85, -34.25, float(j) / nz))
			var d := minf(_path_distance(p, WEST_PATH), _path_distance(p, NORTH_PATH))
			distances.append(d)
			var wear := (1.0 - smoothstep(0.11, 0.46, d + 0.025 * sin(p.x * 5.0 + p.y * 3.0))) * 0.86
			var old_wear := 1.0 - smoothstep(0.24, 0.98, MAP.trail_distance(p) + 0.08 * sin(p.x * 3.1 + p.y * 2.7))
			wear = maxf(wear, old_wear)
			out.vertex(Vector3(p.x, MAP.terrain(p) + 0.050, p.y), Vector2(wear, 0.0))
	for i in nx:
		for j in nz:
			var a := i * (nz + 1) + j
			var b := a + nz + 1
			if minf(minf(distances[a], distances[a + 1]), minf(distances[b], distances[b + 1])) < 0.52:
				out.quad(a, b, b + 1, a + 1)
	_mesh(out.finish(_turf), "WornApproaches", self, false)

func _collision_rod(body: StaticBody3D, a: Vector3, b: Vector3, radius: float) -> void:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = a.distance_to(b)
	var part := CollisionShape3D.new()
	part.shape = shape
	part.transform = Transform3D(Basis(Quaternion(Vector3.UP, (b - a).normalized())), a.lerp(b, 0.5))
	body.add_child(part)

func _build_collision() -> void:
	# Only the solid bench, shell seats and two posts block movement.
	var body := StaticBody3D.new()
	body.name = "WorkbankProps"
	body.collision_mask = 0
	_site.add_child(body)
	var top := BoxShape3D.new()
	top.size = Vector3(0.98, 0.050, 0.418)
	var slab := CollisionShape3D.new()
	slab.shape = top
	slab.position = Vector3(0.0, 0.395, -0.015)
	body.add_child(slab)
	for x: float in [-0.35, 0.35]:
		for z: float in [-0.14, 0.14]:
			_collision_rod(body, Vector3(x * 1.10, _ground(x * 1.10, z * 1.16) - 0.045, z * 1.16),
				Vector3(x, 0.36, z), 0.048)
	for x: float in [-1.15, 1.15]:
		_collision_rod(body, Vector3(x, _ground(x, -1.39) - 0.07, -1.39), Vector3(x, 0.72, -0.87), 0.055)
		_collision_rod(body, Vector3(x, 0.72, -0.87), Vector3(x, 1.10, -0.23), 0.045)
	for seat: Vector2 in SEATS:
		var ground := _ground(seat.x, seat.y)
		_collision_rod(body, Vector3(seat.x, ground - 0.03, seat.y), Vector3(seat.x, ground + 0.245, seat.y), 0.23)
