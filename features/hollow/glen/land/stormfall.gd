extends Node3D
## A washed-up board and the small habitat around it. All state belongs to the
## caller. The bank has no collision and performs no frame work.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const BARK := preload("res://features/hollow/glen/land/bark.gdshader")
const STONE := preload("res://features/hollow/glen/land/stone.gdshader")
const MOSS := preload("res://features/hollow/glen/land/moss.gdshader")
const LEAF := preload("res://features/hollow/glen/land/reach_leaf.gdshader")
const TIMBER := preload("res://features/hollow/glen/land/reach_timber.gdshader")

const CENTRE := Vector2(76.0, -40.0)
const RIGHT := Vector2(0.8, -0.6)
const FRONT := Vector2(0.6, 0.8)

var _built := false
var _taken := false
var _highlighted := false
var _regrowth := 0.0
var _item: MeshInstance3D
var _glint: MeshInstance3D
var _shoots: MultiMeshInstance3D
var _leaves: MultiMeshInstance3D
var _sprout_frames: Array[Transform3D] = []
var _sprouts: Array[Vector2] = [Vector2(-0.12, -0.18), Vector2(0.17, 0.14), Vector2(-0.30, 0.18),
	Vector2(0.28, -0.29), Vector2(-0.02, 0.38)]

## Local coordinates within the wrack bed, expressed in route x/z.
static func _xz(local: Vector2) -> Vector2:
	return CENTRE + RIGHT * local.x + FRONT * local.y

## The intact plank rests along the slope. Local +Z points to the person.
static func item_pose() -> Transform3D:
	var e := 0.08
	var normal := Vector3(MAP.terrain(CENTRE - Vector2(e, 0.0)) - MAP.terrain(CENTRE + Vector2(e, 0.0)),
		2.0 * e, MAP.terrain(CENTRE - Vector2(0.0, e)) - MAP.terrain(CENTRE + Vector2(0.0, e))).normalized()
	var front := Vector3(FRONT.x, 0.0, FRONT.y)
	front = (front - normal * normal.dot(front)).normalized()
	return Transform3D(Basis.looking_at(-front, normal), Vector3(CENTRE.x, MAP.floor_y(CENTRE) + 0.055, CENTRE.y))

## The board's two hand contacts, in its own frame. The caller can pass an
## animated item frame to carry the same contacts through a pickup.
static func hand_target(frame: Transform3D, hand: int) -> Transform3D:
	var side := -1.0 if hand == 0 else 1.0
	return frame * Transform3D(Basis.IDENTITY, Vector3(side * 0.13, 0.055, 0.43))

static func grips(frame: Transform3D) -> PackedVector3Array:
	return PackedVector3Array([hand_target(frame, 0).origin, hand_target(frame, 1).origin])

static func stance() -> Transform3D:
	var q := _xz(Vector2(0.0, 0.93))
	var at := MAP.position_on(q)
	var facing := Vector3(CENTRE.x - q.x, 0.0, CENTRE.y - q.y)
	return Transform3D(Basis.looking_at(facing, Vector3.UP), at)

## An unobstructed short detour from the existing west-bank path.
static func approach() -> PackedVector3Array:
	return PackedVector3Array([MAP.position_on(Vector2(76.4, -36.9)), MAP.position_on(Vector2(76.2, -38.1)),
		stance().origin])

## Phase 0 sees the hand contacts from the side. Phase 1 shows the bed from
## the path. Camera forward is local -Z.
static func camera_mark(phase: int) -> Transform3D:
	var frame := item_pose()
	var eye: Vector3
	var aim: Vector3
	if phase == 0:
		eye = frame * Vector3(-1.12, 0.92, 0.85)
		aim = frame * Vector3(0.0, 0.04, 0.29)
	else:
		eye = frame * Vector3(1.75, 1.68, 2.55)
		aim = frame * Vector3(0.0, 0.10, 0.0)
	return Transform3D(Basis.looking_at(aim - eye, Vector3.UP), eye)

func setup() -> void:
	if _built:
		return
	var bark := ShaderMaterial.new()
	bark.shader = BARK
	var stone := ShaderMaterial.new()
	stone.shader = STONE
	var moss := ShaderMaterial.new()
	moss.shader = MOSS
	moss.set_shader_parameter("cushions", true)
	var leaf := ShaderMaterial.new()
	leaf.shader = LEAF
	var wood := ShaderMaterial.new()
	wood.shader = TIMBER
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.84
	var wet := StandardMaterial3D.new()
	wet.vertex_color_use_as_albedo = true
	wet.cull_mode = BaseMaterial3D.CULL_DISABLED
	wet.roughness = 0.30
	var s := SCULPT.new()
	var sheen := SCULPT.new()
	_build_bed(s, sheen)
	_build_wrack(s)
	_build_pebbles(s)
	_build_litter(s)
	_mesh(s.moss.finish(moss), "MossBed", moss, false)
	_mesh(s.wood.finish(bark), "BrokenBark", bark)
	_mesh(s.stone.finish(stone), "StreamPebbles", stone)
	_mesh(s.herbs.finish(paint), "CaughtFlowersAndGrass", paint)
	_mesh(sheen.herbs.finish(wet), "WetLines", wet, false)
	var board := SCULPT.new()
	_build_board(board.wood)
	_item = _mesh(board.wood.finish(wood), "SurvivingBoard", wood)
	_item.transform = item_pose()
	_build_glint()
	_build_regrowth(leaf, paint)
	_built = true
	_apply()

func _mesh(mesh: Mesh, label: String, _material: Material, shadow := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

## May be moved during the pickup. Its transform is route-local when this node
## is mounted at the route origin. Resetting the taken state restores the pose.
func place_item(frame: Transform3D) -> void:
	if _built and not _taken:
		_item.transform = frame
		_glint.transform = frame

func item_node() -> MeshInstance3D:
	return _item

func set_taken(taken: bool) -> void:
	if _taken == taken:
		return
	_taken = taken
	if _built and not taken:
		_item.transform = item_pose()
		_glint.transform = item_pose()
	_apply()

func set_highlight(on: bool) -> void:
	if _highlighted == on:
		return
	_highlighted = on
	if _built:
		_glint.visible = on and not _taken

func set_regrowth(amount: float) -> void:
	var value := clampf(amount, 0.0, 1.0) if is_finite(amount) else 0.0
	if is_equal_approx(value, _regrowth):
		return
	_regrowth = value
	_apply()

func _apply() -> void:
	if not _built:
		return
	_item.visible = not _taken
	_glint.visible = _highlighted and not _taken
	var has_growth := _taken and _regrowth > 0.001
	_shoots.visible = has_growth
	_leaves.visible = has_growth
	for j in _sprouts.size():
		var t := smoothstep(float(j) * 0.075, 0.63 + float(j) * 0.075, _regrowth)
		var frame := _sprout_frames[j]
		frame.basis = frame.basis * maxf(0.0001, t * (0.39 + float(j % 3) * 0.045))
		_shoots.multimesh.set_instance_transform(j, frame)
		_leaves.multimesh.set_instance_transform(j, frame)

static func _at(local: Vector2, offset: float) -> Vector3:
	var p := _xz(local)
	return Vector3(p.x, MAP.terrain(p) + offset, p.y)

## Approximate top of the irregular moss bed for embedded pieces of litter.
static func _bed_height(local: Vector2) -> float:
	var p := Vector2(local.x / 1.17, (local.y + 0.13) / 1.0)
	var a := atan2(p.y, p.x)
	var wobble := 1.0 + 0.07 * sin(3.0 * a + 0.5) + 0.05 * cos(5.0 * a)
	var r := p.length() / wobble
	return maxf(-0.09, -0.15 + 0.185 * (1.0 - smoothstep(0.72, 1.0, r)))

static func _bed_at(local: Vector2, offset := 0.0) -> Vector3:
	return _at(local, _bed_height(local) + offset)

func _build_bed(s: SCULPT, wet: SCULPT) -> void:
	var last := -1
	for ring in 9:
		var r := maxf(0.001, float(ring) / 8.0)
		var start := s.moss.count
		for j in 40:
			var a := TAU * float(j) / 40.0
			var w := 1.0 + 0.07 * sin(3.0 * a + 0.5) + 0.05 * cos(5.0 * a)
			var p := Vector2(cos(a) * 1.17 * r * w, -0.13 + sin(a) * r * w)
			var height := -0.15 + 0.185 * (1.0 - smoothstep(0.72, 1.0, r))
			s.moss.vertex(_at(p, height), Vector2(r, float(j) / 40.0))
		if last >= 0:
			for j in 40:
				var n := (j + 1) % 40
				s.moss.quad(last + j, start + j, start + n, last + n)
		last = start
	var dark := Color("433628").srgb_to_linear()
	# Narrow wet seams collect around the bark and stones in the moss.
	for line: Array in [
			[Vector2(-0.74, -0.46), Vector2(-0.42, -0.32), Vector2(-0.24, -0.13)],
			[Vector2(0.24, 0.02), Vector2(0.43, 0.18), Vector2(0.65, 0.23)],
			[Vector2(-0.51, 0.40), Vector2(-0.32, 0.48), Vector2(-0.17, 0.57)],
			[Vector2(0.17, -0.54), Vector2(0.41, -0.60), Vector2(0.60, -0.49)]]:
		for j in line.size() - 1:
			var a: Vector2 = line[j]
			var b: Vector2 = line[j + 1]
			var side := (b - a).normalized().orthogonal() * 0.013
			var v := wet.herbs.count
			for p: Vector2 in [a - side, b - side, b + side, a + side]:
				wet.herbs.vertex(_bed_at(p, 0.006), Vector2.ZERO, dark)
			wet.herbs.quad(v, v + 1, v + 2, v + 3)

func _build_wrack(s: SCULPT) -> void:
	# Drift branches lie beside and under the surviving board.
	var branches: Array = [
		[Vector2(-0.96, -0.54), Vector2(-0.74, -0.29), Vector2(-0.57, 0.10), Vector2(-0.48, 0.42)],
		[Vector2(-0.84, -0.69), Vector2(-0.37, -0.74), Vector2(0.16, -0.70), Vector2(0.72, -0.54)],
		[Vector2(0.73, -0.61), Vector2(0.62, -0.19), Vector2(0.56, 0.20), Vector2(0.67, 0.48)],
		[Vector2(-0.61, 0.28), Vector2(-0.22, 0.33), Vector2(0.16, 0.34), Vector2(0.54, 0.28)]]
	for j in branches.size():
		var line: Array = branches[j]
		var points: Array[Vector3] = []
		for k in line.size():
			points.append(_bed_at(line[k], 0.045 + 0.014 * sin(float(k) * 2.0 + j)))
		var radii := [0.084, 0.100, 0.074, 0.045] if j != 3 else [0.050, 0.050, 0.050, 0.035]
		s.tube(s.wood, points, radii, Color.WHITE, 9, 5, 0.20, 2.4)
		_cut_end(s.stone, points[0], (points[0] - points[1]).normalized(), float(radii[0]))
		_cut_end(s.stone, points[-1], (points[-1] - points[-2]).normalized(), float(radii[-1]))
	# Small broken flakes have irregular edges and a raised grain ridge.
	for j in 7:
		var side := -1.0 if j % 2 == 0 else 1.0
		var p := Vector2(side * (0.40 + 0.13 * float(j % 3)), -0.55 + 0.22 * float(j >> 1))
		_flake(s.wood, p, 0.18 + 0.035 * float(j % 3), 0.075, float(j) * 0.87)

func _cut_end(out: SCULPT.Surface, at: Vector3, normal: Vector3, radius: float) -> void:
	var side := normal.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.1:
		side = normal.cross(Vector3.RIGHT).normalized()
	var up := normal.cross(side).normalized()
	var light := Color("a97d4f").srgb_to_linear()
	var dark := Color("694b30").srgb_to_linear()
	var last := -1
	for ring in 7:
		var r := maxf(0.001, float(ring) / 6.0)
		var start := out.count
		for j in 12:
			var a := TAU * float(j) / 12.0
			var w := 1.0 + 0.10 * sin(3.0 * a + r * 0.5)
			var tint := light.lerp(dark, 0.58 if ring % 2 == 1 else 0.08)
			out.vertex(at + normal * 0.002 + (side * cos(a) + up * sin(a)) * radius * r * w,
				Vector2(r, float(j) / 12.0), tint)
		if last >= 0:
			for j in 12:
				var n := (j + 1) % 12
				out.quad(last + j, start + j, start + n, last + n)
		last = start

func _flake(out: SCULPT.Surface, at: Vector2, length: float, width: float, angle: float) -> void:
	var forward := Vector2(cos(angle), sin(angle))
	var side := forward.orthogonal()
	var centre := out.vertex(_bed_at(at, 0.047), Vector2(0.5, 0.5))
	var start := out.count
	for j in 10:
		var a := TAU * float(j) / 10.0
		var wobble := 1.0 + 0.17 * sin(3.0 * a + angle)
		var p := at + forward * cos(a) * length * wobble + side * sin(a) * width * wobble
		out.vertex(_bed_at(p, 0.007), Vector2(0.5 + 0.45 * sin(a), 0.5 + 0.3 * cos(a)))
	for j in 10:
		out.tri(centre, start + j, start + (j + 1) % 10)

func _build_pebbles(s: SCULPT) -> void:
	# Rounded stones gather in a broken crescent on the downhill side.
	var stones: Array[Vector4] = [
		Vector4(-0.98, -0.25, 0.14, 0.11), Vector4(-0.89, 0.09, 0.11, 0.16),
		Vector4(-0.79, 0.39, 0.15, 0.12), Vector4(-0.56, 0.67, 0.13, 0.09),
		Vector4(-0.30, 0.76, 0.08, 0.11), Vector4(0.27, 0.70, 0.12, 0.09),
		Vector4(0.53, 0.64, 0.10, 0.13), Vector4(0.83, 0.37, 0.16, 0.11),
		Vector4(0.94, 0.05, 0.11, 0.15), Vector4(0.89, -0.28, 0.13, 0.10),
		Vector4(0.72, -0.72, 0.11, 0.09), Vector4(-0.63, -0.83, 0.09, 0.13),
		Vector4(-0.26, -0.87, 0.11, 0.08), Vector4(0.41, -0.83, 0.08, 0.10)]
	for j in stones.size():
		var rock := stones[j]
		var at := _bed_at(Vector2(rock.x, rock.y), -0.015)
		s.pebble(at, Vector3(rock.z, minf(rock.z, rock.w) * 0.62, rock.w), float(j) * 0.91)
		if j % 3 == 0:
			s.cushion(at + Vector3.UP * minf(rock.z, rock.w) * 0.42,
				Vector2(rock.z * 0.72, rock.w * 0.64), 0.032, float(j))

func _build_litter(s: SCULPT) -> void:
	var grass := Color("7e9744").srgb_to_linear()
	for j in 32:
		var a := TAU * float(j) / 32.0
		var r := 0.76 + 0.10 * sin(float(j) * 2.39)
		var p := Vector2(cos(a) * 1.12 * r, -0.13 + sin(a) * r)
		# Leave a clean approach at the front of the board.
		if p.y > 0.46 and absf(p.x) < 0.42:
			continue
		s.tuft(_bed_at(p, -0.012), 0.10 + 0.035 * sin(float(j) * 1.7), a, grass.lightened(0.02 * (j % 3)))
	# A few bent flowers caught among the branches retain their colour.
	for j in 3:
		var root := _bed_at(Vector2(-0.68 + float(j) * 0.40, -0.64 + 0.06 * sin(float(j))), 0.035)
		var head := root + Vector3(0.09, 0.08 + float(j) * 0.016, 0.035)
		s.tube(s.herbs, [root, root.lerp(head, 0.52) + Vector3.UP * 0.025, head],
			[0.009, 0.007, 0.004], grass.darkened(0.20), 5, 3)
		var tint := Color("d895b4").lerp(Color("edc477"), float(j) * 0.33).srgb_to_linear()
		for k in 5:
			var a := TAU * float(k) / 5.0 + float(j)
			s.leaflet(head, Vector3(cos(a) * 0.052, 0.009, sin(a) * 0.052), 0.019, tint)

## The same bevel, dimensions and first-plank grain coordinates as the crossing.
func _build_board(out: SCULPT.Surface) -> void:
	var ends := MAP.bridge_ends(0)
	var bridge_x := lerpf(ends[0].x, ends[1].x, 0.5 / 11.0)
	var size := Vector3(0.185, 0.055, float(MAP.BRIDGE_HALF[0]) * 1.05)
	var outline := [Vector2(-1, -0.85), Vector2(-0.78, -1), Vector2(0.78, -1), Vector2(1, -0.85),
		Vector2(1, 0.85), Vector2(0.78, 1), Vector2(-0.78, 1), Vector2(-1, 0.85)]
	var last := -1
	for ring in 3:
		var start := out.count
		var inset: float = [0.91, 1.0, 0.91][ring]
		var y: float = [-size.y, size.y * 0.45, size.y][ring]
		for corner: Vector2 in outline:
			var p := Vector3(corner.x * size.x * inset, y, corner.y * size.z * inset)
			p.z += 0.018 * sin((bridge_x + p.x) * 4.0)
			out.vertex(p, Vector2(p.x * 1.9, p.z))
		if last >= 0:
			for j in 8:
				var n := (j + 1) % 8
				out.quad(last + j, start + j, start + n, last + n)
		last = start
	var top := out.vertex(Vector3.UP * size.y, Vector2.ZERO)
	for j in 8:
		out.tri(top, last + (j + 1) % 8, last + j)

func _build_glint() -> void:
	var s := SCULPT.new()
	var outline: Array[Vector3] = [Vector3(-0.205, -0.035, -0.53), Vector3(-0.16, -0.035, -0.635),
		Vector3(0.16, -0.035, -0.635), Vector3(0.205, -0.035, -0.53),
		Vector3(0.205, -0.035, 0.53), Vector3(0.16, -0.035, 0.635),
		Vector3(-0.16, -0.035, 0.635), Vector3(-0.205, -0.035, 0.53), Vector3(-0.205, -0.035, -0.53)]
	var radii: Array[float] = []
	for j in outline.size():
		radii.append(0.0045)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.56
	mat.emission_enabled = true
	mat.emission = Color("e2b76b")
	mat.emission_energy_multiplier = 0.18
	s.tube(s.herbs, outline, radii, Color("e2b76b").srgb_to_linear(), 5, 3)
	_glint = _mesh(s.herbs.finish(mat), "OptionalBoardGlint", mat, false)
	_glint.transform = item_pose()

func _build_regrowth(leaf: Material, paint: Material) -> void:
	var s := SCULPT.new()
	s.clover(Vector3.ZERO, 1.0, 0.0, Color("87a84e").srgb_to_linear())
	_shoots = _batch(s.herbs.finish(paint))
	_leaves = _batch(s.foliage.finish(leaf))
	for j in _sprouts.size():
		var q := _xz(_sprouts[j])
		_sprout_frames.append(Transform3D(Basis(Vector3.UP, float(j) * 2.1),
			Vector3(q.x, MAP.terrain(q) + 0.025, q.y)))

func _batch(mesh: Mesh) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = _sprouts.size()
	multi.custom_aabb = AABB(Vector3(CENTRE.x - 2.0, MAP.floor_y(CENTRE) - 2.0, CENTRE.y - 2.0), Vector3(4, 4, 4))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	add_child(node)
	return node
