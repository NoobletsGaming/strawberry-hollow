extends Node3D
const BRAID := preload("res://features/hollow/glen/land/living_braid.gd")
const WRAP := preload("res://features/hollow/glen/land/crossing_knots.gd")
## A temporary, collision-free overlay for the two Reach crossings.
## The owner opens the permanent bridge when pose() reaches one.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const TIMBER := preload("res://features/hollow/glen/land/reach_timber.gdshader")
const LEAF := preload("res://features/hollow/glen/land/reach_leaf.gdshader")

var _index := -1
var _rails: Array[MeshInstance3D] = []
var _boards: Array[MeshInstance3D] = []
var _cord: MultiMeshInstance3D
var _cord_places: Array[Transform3D] = []
var _stems: MeshInstance3D
var _leaves: Array[MultiMeshInstance3D] = []
var _leaf_places: Array[Array] = []
var _binding: MeshInstance3D
var _flower: MeshInstance3D
var _seeds: Array[MeshInstance3D] = []

# The route is fixed. Cache terrain samples rather than evaluating the terrain
# functions every animation frame or when a hand queries its target.
static var _rail_from: Array[Transform3D] = []
static var _rail_to: Array[Transform3D] = []
static var _board_from: Array[Transform3D] = []
static var _board_to: Array[Transform3D] = []

## One overlay per crossing. Calling setup again with the same index is safe.
func setup(index: int) -> void:
	var i := clampi(index, 0, 1)
	if _index >= 0:
		return
	_index = i
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.82
	if i == 0:
		_setup_timber(paint)
	else:
		_setup_living(paint)
	visible = false

## Progress is scrub-safe. Elapsed drives only the small, temporary breeze.
func pose(progress: float, elapsed: float) -> void:
	if _index < 0:
		return
	var p := clampf(progress, 0.0, 1.0)
	visible = true
	if _index == 0:
		for j in _rails.size():
			_rails[j].transform = _rail_pose(j, p)
		for j in _boards.size():
			_boards[j].transform = _board_pose(j, p)
		var wrap := smoothstep(0.86, 1.0, p)
		_cord.visible = wrap > 0.001
		for j in _cord_places.size():
			var at := _cord_places[j]
			# Cress secures the far end first. Chibi closes the last turn.
			var knot := smoothstep(.074*(7-j),.45+.074*(7-j),wrap)
			at.basis = at.basis.scaled(Vector3.ONE * maxf(0.001,knot))
			_cord.multimesh.set_instance_transform(j, at)
		visible = p < 1.0
	else:
		var growth := Vector2(smoothstep(0.02, 0.76, p), smoothstep(0.36, 0.76, p))
		var mat := _stems.material_override as ShaderMaterial
		mat.set_shader_parameter("growth", growth)
		mat.set_shader_parameter("elapsed", elapsed)
		_stems.visible = growth.x > 0.001 and p < 1.0
		for side in 2:
			var batch := _leaves[side]
			batch.visible = p < 1.0
			for j in 10:
				var t := (float(j) + 0.5) / 10.0
				var arrival := 0.68 * (1.0 - absf(2.0 * t - 1.0))
				var size := smoothstep(arrival, arrival + 0.18, p)
				var turn := (1.0 - size) * 0.17 * sin(PI * size) + \
					0.045 * sin(elapsed * 1.6 + j) * sin(PI * p)
				var at: Transform3D = _leaf_places[side][j]
				at.basis = Basis(Vector3.UP, turn * (-1.0 if side == 0 else 1.0)) * at.basis * maxf(0.0001, size)
				batch.multimesh.set_instance_transform(j, at)
		var tie := smoothstep(0.80, 1.0, p)
		_binding.visible = tie > 0.001
		(_binding.material_override as ShaderMaterial).set_shader_parameter("growth", tie)
		var ends := MAP.bridge_ends(1)
		for bank in 2:
			var seed_size := 1.0 - smoothstep(0.14 + bank * 0.25, 0.36 + bank * 0.25, p)
			_seeds[bank].visible = seed_size > 0.001
			var seed_at := ends[bank] + Vector3.UP * (0.015 - (1.0 - seed_size) * 0.06)
			var seed_basis := Basis(Vector3.UP, PI * bank) * Basis(Vector3.BACK, 0.18 * sin(PI * seed_size))
			_seeds[bank].transform = Transform3D(seed_basis * maxf(0.0001, seed_size), seed_at)
		var bloom := smoothstep(0.58, 0.89, p)
		_flower.visible = bloom > 0.001
		_flower.transform = _flower_pose(bloom, p, elapsed)

## Timber has two rails, eleven boards, then the lashings. Living has two
## shore seeds and a central tie. These are animation indices only.
static func piece_count(index: int) -> int:
	return 14 if index == 0 else 3

static func active_piece(index: int, progress: float) -> int:
	var p := clampf(progress, 0.0, 1.0)
	if index != 0:
		return 0 if p < 0.36 else (1 if p < 0.76 else 2)
	if p < 0.16:
		return 0
	if p < 0.25:
		return 1
	if p >= 0.88:
		return 13
	var rank := clampi(int((p - 0.238) / 0.054), 0, 10)
	return 2 + _board_for_rank(rank)

## The near-bank stance faces the first interaction. Position is at the feet.
static func near_shore(index: int) -> Transform3D:
	var ends := MAP.bridge_ends(index)
	var x := ends[0].x - 0.48
	var z := ends[0].z + 0.45
	var at := Vector3(x, MAP.floor_y(Vector2(x, z)) + 0.04, z)
	var facing := ends[0] - at
	facing.y = 0.0
	return Transform3D(Basis.looking_at(facing, Vector3.UP), at)

## Left and right contact points in route space. Either hand may be used alone.
static func grips(index: int, piece: int, progress: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	for hand in 2:
		result.append(hand_target(index, piece, progress, hand).origin)
	return result

static func hand_target(index: int, piece: int, progress: float, hand: int) -> Transform3D:
	var side := -1.0 if hand == 0 else 1.0
	if index == 0:
		if piece < 2:
			var at := _rail_pose(clampi(piece, 0, 1), progress)
			var rail_ends := MAP.bridge_ends(0)
			var toward: Vector3 = (rail_ends[1 - clampi(piece, 0, 1)] - rail_ends[clampi(piece, 0, 1)]).normalized()
			return at * Transform3D(Basis.IDENTITY, toward * (0.70 + side * 0.075) + Vector3.UP*.091)
		if piece < 13:
			var at := _board_pose(clampi(piece - 2, 0, 10), progress)
			return at * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.055, side * 0.30))
		var lash_ends := MAP.bridge_ends(0)
		var wrap := clampf((progress - 0.86) / 0.14, 0.0, 0.999)
		var board: int = [0, 1, 9, 10][mini(3, int(wrap * 4.0))]
		var x := lerpf(lash_ends[0].x, lash_ends[1].x, (float(board) + 0.5) / 11.0)
		var y := MAP.bridge_y(Vector2(x, lash_ends[0].z), 0)
		return Transform3D(Basis.IDENTITY, Vector3(x, y - 0.04, lash_ends[0].z + side * float(MAP.BRIDGE_HALF[0]) * 0.72))
	else:
		if piece < 2:
			var seed_ends := MAP.bridge_ends(1)
			var end := seed_ends[clampi(piece, 0, 1)]
			var at := end + Vector3(0.0, 0.045, side * 0.075)
			return Transform3D(Basis.IDENTITY, at)
	var tie_ends := MAP.bridge_ends(clampi(index, 0, 1))
	var mid := tie_ends[0].lerp(tie_ends[1], 0.5)
	mid.y = MAP.bridge_y(Vector2(mid.x, mid.z), clampi(index, 0, 1))
	return Transform3D(Basis.IDENTITY, mid + Vector3(side * 0.08, 0.035, 0.0))

## Phase zero frames the first hand contact. Phase one is a wider bank view.
static func camera_mark(index: int, phase: int) -> Transform3D:
	var ends := MAP.bridge_ends(index)
	var mid := ends[0].lerp(ends[1], 0.5)
	var eye: Vector3
	var aim: Vector3
	if phase == 0:
		eye = ends[0] + Vector3(-0.95, 0.93, -1.42)
		aim = hand_target(index, 0, 0.0, 1).origin
	else:
		eye = mid + Vector3(-1.35, 1.65, 3.25)
		aim = mid + Vector3(0.0, 0.10, 0.0)
	return Transform3D(Basis.looking_at(aim - eye, Vector3.UP), eye)

static func _rail_pivot(rail: int) -> Vector3:
	var ends := MAP.bridge_ends(0)
	var side := 1.0 if rail == 0 else -1.0
	return ends[rail] + Vector3(0.0, -0.17, side * float(MAP.BRIDGE_HALF[0]) * 0.72)

static func _prepare_timber() -> void:
	if not _rail_from.is_empty():
		return
	var ends := MAP.bridge_ends(0)
	for rail in 2:
		var direction := -1.0 if rail == 1 else 1.0
		var side := 1.0 if rail == 0 else -1.0
		var pivot := _rail_pivot(rail)
		var tip := ends[1 - rail] + Vector3(0.0, -0.17, side * float(MAP.BRIDGE_HALF[0]) * 0.72)
		var start := pivot + Vector3(-direction * 0.19, 0.0, 0.0)
		start.y = MAP.floor_y(Vector2(start.x, start.z)) + 0.105
		var yaw := Basis(Vector3.UP, direction * 1.50)
		var along := yaw * (tip - pivot)
		var end_xz := Vector2(start.x + along.x, start.z + along.z)
		var wanted := Vector3(along.x, MAP.floor_y(end_xz) + 0.105 - start.y, along.z)
		var tilt := Basis(Quaternion(along.normalized(), wanted.normalized()))
		_rail_from.append(Transform3D(tilt * yaw, start))
		_rail_to.append(Transform3D(Basis.IDENTITY, pivot))
	for board in 11:
		var rank := _board_rank(board)
		var x := lerpf(ends[0].x, ends[1].x, (float(board) + 0.5) / 11.0)
		var z := ends[0].z
		var goal := Vector3(x, MAP.bridge_y(Vector2(x, z), 0) - 0.055, z)
		var bank := 0 if rank % 2 == 0 else 1
		var pile := (rank >> 1) % 2
		var side := 1.0 if (rank >> 2) % 2 == 0 else -1.0
		var start_x := ends[bank].x + (-1.0 if bank == 0 else 1.0) * (1.17 + 0.43 * pile)
		var start_z := z + side * 1.32
		# The top board always moves first. Three piles carry a second
		# board. The other five sit directly on the ground.
		var under := .112 if rank < 3 else .0
		var start := Vector3(start_x, MAP.terrain(Vector2(start_x,start_z))+.057+under,start_z)
		_board_from.append(Transform3D(Basis(Vector3.UP, side * 0.17), start))
		_board_to.append(Transform3D(Basis.IDENTITY, goal))

static func _rail_pose(rail: int, progress: float) -> Transform3D:
	_prepare_timber()
	var t := smoothstep(0.06 * rail, 0.20 + 0.06 * rail, clampf(progress, 0.0, 1.0))
	var at := _rail_from[rail].interpolate_with(_rail_to[rail], t)
	at.origin += Vector3.UP * (sin(PI * t) * 0.20)
	return at

static func _board_for_rank(rank: int) -> int:
	return (rank >> 1) if rank % 2 == 0 else 10 - (rank >> 1)

static func _board_rank(board: int) -> int:
	return board * 2 if board < 5 else (20 - board * 2 + 1 if board > 5 else 10)

static func _board_pose(board: int, progress: float) -> Transform3D:
	_prepare_timber()
	var rank := _board_rank(board)
	var t := smoothstep(0.20 + rank * 0.054, 0.33 + rank * 0.054, clampf(progress, 0.0, 1.0))
	var at := _board_from[board].interpolate_with(_board_to[board], t)
	at.origin += Vector3.UP * (0.20 * sin(PI * t))
	return at

func _mesh(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	add_child(node)
	return node

func _batch(mesh: Mesh, count: int, material: Material, colours := false) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = colours
	multi.mesh = mesh
	multi.instance_count = count
	var ends := MAP.bridge_ends(_index)
	multi.custom_aabb = AABB(ends[0].min(ends[1]) - Vector3.ONE,
		(ends[1] - ends[0]).abs() + Vector3.ONE * 2.0)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	add_child(node)
	return node

func _setup_timber(paint: Material) -> void:
	var wood := ShaderMaterial.new()
	wood.shader = TIMBER
	var ends := MAP.bridge_ends(0)
	var half := float(MAP.BRIDGE_HALF[0])
	for rail in 2:
		var side := 1.0 if rail == 0 else -1.0
		var a := ends[0] + Vector3(0.0, -0.17, side * half * 0.72)
		var b := ends[1] + Vector3(0.0, -0.17, side * half * 0.72)
		var pivot := a if rail == 0 else b
		var s := SCULPT.new()
		s.tube(s.wood, [a - pivot, a.lerp(b, 0.5) - Vector3.UP * 0.055 - pivot, b - pivot],
			[0.105, 0.095, 0.11], Color.WHITE, 9, 6, 0.13)
		_rails.append(_mesh(s.wood.finish(wood), wood))
	for j in 11:
		var x := lerpf(ends[0].x, ends[1].x, (float(j) + 0.5) / 11.0)
		var centre := Vector3(x, MAP.bridge_y(Vector2(x, ends[0].z), 0) - 0.055, ends[0].z)
		var s := SCULPT.new()
		_plank(s.wood, centre, Vector3(0.185, 0.055, half * 1.05), float(j))
		_boards.append(_mesh(s.wood.finish(wood), wood))
	var cord := SCULPT.new()
	WRAP.tie(cord,Vector3.ZERO)
	for j: int in [0, 1, 9, 10]:
		var x := lerpf(ends[0].x, ends[1].x, (float(j) + 0.5) / 11.0)
		var y := MAP.bridge_y(Vector2(x, ends[0].z), 0)
		for side: float in [-1.0, 1.0]:
			_cord_places.append(Transform3D(Basis.IDENTITY, Vector3(x, y - 0.09, ends[0].z + side * half * 0.72)))
	_cord = _batch(cord.herbs.finish(paint), _cord_places.size(), paint)

## The same bevel rings and UVs as the permanent hand-cut boards.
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
			out.vertex(p - centre, Vector2((p.x - centre.x) * 1.9 + phase * 0.29, p.z - centre.z))
		if last >= 0:
			for j in 8:
				var n := (j + 1) % 8
				out.quad(last + j, start + j, start + n, last + n)
		last = start
	var top := out.vertex(Vector3.UP * size.y, Vector2(phase * 0.29, 0.0))
	for j in 8:
		out.tri(top, last + (j + 1) % 8, last + j)

func _setup_living(paint: Material) -> void:
	var ends := MAP.bridge_ends(1)
	var half := float(MAP.BRIDGE_HALF[1])
	var growth := BRAID.stem_material(ends, half)
	# Two small husks mark the first contact, then sink as the stems emerge.
	var husk := SCULPT.new()
	var seed_dark := Color("a96731").srgb_to_linear()
	var seed_light := Color("f2c879").srgb_to_linear()
	var seed_last := -1
	for ring in 9:
		var t := 0.001 + 0.998 * float(ring) / 8.0
		var width := pow(sin(PI * t), 0.65) * (0.75 + 0.5 * t)
		var start := husk.herbs.count
		for j in 10:
			var a := TAU * float(j) / 10.0
			var shade := clampf(0.51 + 0.34 * sin(a) + 0.10 * cos(3.0 * a), 0.0, 1.0)
			var point := Vector3(lerpf(-0.10, 0.10, t), sin(a) * 0.055 * width,
				cos(a) * 0.085 * width + sin(PI * t) * 0.008)
			husk.herbs.vertex(point, Vector2(t, float(j) / 10.0), seed_dark.lerp(seed_light, shade))
		if seed_last >= 0:
			for j in 10:
				var n := (j + 1) % 10
				husk.herbs.quad(seed_last + j, start + j, start + n, seed_last + n)
		seed_last = start
	var seed_mesh := husk.herbs.finish(paint)
	for bank in 2:
		_seeds.append(_mesh(seed_mesh, paint))
	var s := SCULPT.new()
	BRAID.append_stems(s, ends, half)
	_stems = _mesh(s.herbs.finish(growth), growth)
	_stems.custom_aabb = AABB(ends[0].min(ends[1]) - Vector3.ONE * 0.8,
		(ends[1] - ends[0]).abs() + Vector3.ONE * 1.6)
	var leaf_mat := ShaderMaterial.new()
	leaf_mat.shader = LEAF
	for side_index in 2:
		var side := -1.0 if side_index == 0 else 1.0
		var prototype := SCULPT.new()
		BRAID.append_leaf(prototype, Vector3.ZERO, BRAID.leaf_direction(side, half), 0.18, Color.WHITE)
		var batch := _batch(prototype.foliage.finish(leaf_mat), 10, leaf_mat, true)
		var places: Array[Transform3D] = []
		for j in 10:
			places.append(BRAID.leaf_frame(ends, half, side, j))
			batch.multimesh.set_instance_color(j, BRAID.leaf_tint(j, side))
		_leaves.append(batch)
		_leaf_places.append(places)
	var binding := SCULPT.new()
	BRAID.append_binding(binding,ends,half)
	var twine := BRAID.binding_material(ends,half)
	_binding = _mesh(binding.herbs.finish(twine),twine)
	var mid := ends[0].lerp(ends[1], 0.5)
	mid.y = MAP.bridge_y(Vector2(mid.x, mid.z), 1) - BRAID.DEPTH
	_binding.position = mid
	var flower := SCULPT.new()
	flower.bloom(Vector3.ZERO, 0.24, 0.8)
	_flower = _mesh(flower.herbs.finish(paint), paint)

static func _flower_pose(t: float, p: float, elapsed: float) -> Transform3D:
	var ends := MAP.bridge_ends(1)
	var mid := ends[0].lerp(ends[1], 0.5)
	mid.y = MAP.bridge_y(Vector2(mid.x, mid.z), 1) - 0.045
	mid.z += float(MAP.BRIDGE_HALF[1]) * 0.98
	var sway := 0.07 * sin(elapsed * 1.7) * sin(PI * p) + 0.18 * sin(PI * t)
	return Transform3D(Basis(Vector3.BACK, sway) * maxf(0.0001, t), mid)
