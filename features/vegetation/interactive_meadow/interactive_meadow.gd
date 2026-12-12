@tool
extends Node3D

const PAINT_ID := 4
const GRASS_SPACING := 0.17
const FLOWER_SPACING := 1.15
const BATCH_VERTICES := 8
const REFRESH_BUDGET_USEC := 3200
const CHECK_INTERVAL := 0.20
const FOOTPRINT_MARGIN := 0.08
const FLOWER_DRAW_DISTANCE := 26.0
const GRASS_STYLE := preload("res://features/vegetation/reactive_grass/reactive_grass_style.tscn")
const GRASS_STYLE_HELPER := preload("res://features/vegetation/reactive_grass/reactive_grass_style.gd")
const DEFAULT_GRASS_MESH: Mesh = preload("res://addons/simplegrasstextured/default_mesh.tres")
const FLOWER := preload("res://assets/environment/woodland/valley_flora/valley_bellflowers.glb")
const WOODLAND := "res://assets/environment/woodland/"

class Footprint:
	var area: Rect2
	var inverse: Transform3D
	var center: Vector2
	var half: Vector2
	var bottom: float
	var top: float

	func covers(position: Vector3) -> bool:
		if position.y < bottom - 0.22 or position.y > top + 0.12:
			return false
		var local := inverse * position
		return ((Vector2(local.x, local.z) - center) / half).length_squared() <= 1.0

class Batch:
	var grass: MultiMeshInstance3D
	var grass_area: Rect2
	var grass_positions := PackedVector3Array()
	var flower_positions := PackedVector3Array()
	var flowers: Dictionary[Vector3, MeshInstance3D] = {}

@export var terrain: Terrain3D
@export var authored_clearings: Array[Node3D]
@export_range(0.1, 4.0, 0.05) var flower_scale: float = 0.42

var grass_positions: PackedVector3Array:
	get:
		var positions := PackedVector3Array()
		var ids := _batches.keys()
		ids.sort()
		for id in ids:
			positions.append_array(_batches[id].grass_positions)
		return positions

var flower_positions: PackedVector3Array:
	get:
		var positions := PackedVector3Array()
		var ids := _batches.keys()
		ids.sort()
		for id in ids:
			positions.append_array(_batches[id].flower_positions)
		return positions

var last_refresh_ms := 0.0
var _batches: Dictionary[Vector2i, Batch] = {}
var _dirty: Dictionary[Vector2i, bool] = {}
var _interactive: Dictionary[MultiMeshInstance3D, bool] = {}
var _stone_meshes: Array[MeshInstance3D] = []
var _stone_state: Dictionary[int, Transform3D] = {}
var _footprints: Dictionary[int, Footprint] = {}
var _coverage_cache: Dictionary[Vector2i, float] = {}
var _rescan_stones := true
var _map_signal := false
var _has_edited_area := false
var _regions_changed := true
var _next_blocker_check := 0.0


func _ready() -> void:
	if terrain == null or terrain.data == null:
		set_process(false)
		return
	terrain.data.control_maps_changed.connect(_on_maps_changed)
	terrain.data.height_maps_changed.connect(_on_maps_changed)
	terrain.data.region_map_changed.connect(_on_regions_changed)
	terrain.data.maps_edited.connect(_on_area_edited)
	get_tree().node_added.connect(_scene_node_changed)
	get_tree().node_removed.connect(_scene_node_changed)
	_refresh_blockers()
	_queue_loaded_regions()
	_regions_changed = false
	_refresh_batches()


func _on_maps_changed() -> void:
	_map_signal = true


func _on_regions_changed() -> void:
	_regions_changed = true


func _on_area_edited(area: AABB) -> void:
	_has_edited_area = true
	_queue_area(_horizontal_rect(area).grow(terrain.vertex_spacing))


func _scene_node_changed(node: Node) -> void:
	if node is Node3D and _is_stone(node):
		_rescan_stones = true


func _process(delta: float) -> void:
	# Programmatic edits can refresh the maps without reporting a brush area.
	if _regions_changed or (_map_signal and not _has_edited_area):
		_queue_loaded_regions()
	_regions_changed = false
	_map_signal = false
	_has_edited_area = false
	_next_blocker_check -= delta
	if _next_blocker_check <= 0.0 or _rescan_stones:
		_next_blocker_check = CHECK_INTERVAL
		_refresh_blockers()
	if not _dirty.is_empty():
		_refresh_batches()


func _batch_width() -> float:
	return BATCH_VERTICES * terrain.vertex_spacing


func _batch_id(point: Vector2) -> Vector2i:
	return Vector2i((point / _batch_width()).floor())


func _horizontal_rect(bounds: AABB) -> Rect2:
	return Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))


func _queue_area(area: Rect2) -> void:
	var first := _batch_id(area.position)
	var last := _batch_id(area.end)
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			_dirty[Vector2i(x, z)] = true


func _queue_loaded_regions() -> void:
	for id in _batches:
		_dirty[id] = true
	var width := terrain.region_size * terrain.vertex_spacing
	for region: Vector2i in terrain.data.get_region_locations():
		var start := Vector2(region) * width
		var size := Vector2.ONE * (width - terrain.vertex_spacing * 0.5)
		_queue_area(Rect2(start, size))


func _refresh_batches() -> void:
	var start := Time.get_ticks_usec()
	_coverage_cache.clear()
	while not _dirty.is_empty():
		var id: Vector2i = _dirty.find_key(true)
		_dirty.erase(id)
		_refresh_batch(id)
		if Time.get_ticks_usec() - start >= REFRESH_BUDGET_USEC:
			break
	last_refresh_ms = (Time.get_ticks_usec() - start) / 1000.0


func _refresh_blockers() -> void:
	if _rescan_stones:
		_rescan_stones = false
		_stone_meshes.clear()
		for node in terrain.get_parent().find_children("*", "Node3D", true, false):
			if _is_stone(node):
				var mesh := _stone_base_mesh(node)
				if mesh != null:
					_stone_meshes.append(mesh)
		for prop in authored_clearings:
			var mesh := _mesh_in(prop)
			if mesh != null and not _stone_meshes.has(mesh):
				_stone_meshes.append(mesh)
	var next_state: Dictionary[int, Transform3D] = {}
	for mesh in _stone_meshes:
		if is_instance_valid(mesh) and mesh.is_visible_in_tree():
			var id := mesh.get_instance_id()
			var transform := mesh.global_transform
			next_state[id] = transform
			if not _stone_state.has(id) or _stone_state[id] != transform:
				_remove_footprint(id)
				var footprint := _footprint(mesh)
				if footprint != null:
					_footprints[id] = footprint
					_queue_area(footprint.area)
	for id in _stone_state:
		if not next_state.has(id):
			_remove_footprint(id)
	_stone_state = next_state


func _remove_footprint(id: int) -> void:
	if _footprints.has(id):
		_queue_area(_footprints[id].area)
		_footprints.erase(id)


func _footprint(mesh: MeshInstance3D) -> Footprint:
	var transform := mesh.global_transform
	if is_zero_approx(transform.basis.determinant()):
		return null
	var bounds := mesh.get_aabb()
	var box: AABB = transform * bounds
	var footprint := Footprint.new()
	footprint.area = _horizontal_rect(box).grow(FOOTPRINT_MARGIN)
	footprint.inverse = transform.affine_inverse()
	footprint.center = Vector2(bounds.get_center().x, bounds.get_center().z)
	var margin := Vector2(FOOTPRINT_MARGIN / transform.basis.x.length(),
		FOOTPRINT_MARGIN / transform.basis.z.length())
	footprint.half = Vector2(bounds.size.x, bounds.size.z) * 0.5 + margin
	footprint.bottom = box.position.y
	footprint.top = box.end.y
	return footprint



func _is_stone(node: Node) -> bool:
	if node.is_in_group("meadow_vegetation_blocker"):
		return true
	var path := node.scene_file_path
	if not path.begins_with(WOODLAND):
		return false
	var variations := path.begins_with(WOODLAND + "boulder_variants/") or path.begins_with(WOODLAND + "valley_cliffs/")
	var name := path.get_file().to_lower()
	return variations or name.contains("boulder") or name.contains("rock") or name.contains("stone")


func _mesh_in(node: Node) -> MeshInstance3D:
	if not is_instance_valid(node):
		return null
	if node is MeshInstance3D and node.mesh != null:
		return node
	for child in node.find_children("*", "MeshInstance3D", true, false):
		if child.mesh != null:
			return child
	return null


func _stone_base_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and node.mesh != null:
		return node
	var widest: MeshInstance3D
	var max_area := 0.0
	for child: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if child.mesh != null:
			var size := child.get_aabb().size * child.global_basis.get_scale().abs()
			var area := size.x * size.z
			if area > max_area:
				max_area = area
				widest = child
	return widest


func _refresh_batch(id: Vector2i) -> void:
	var width := _batch_width()
	var area := Rect2(Vector2(id) * width, Vector2.ONE * width)
	var grass_transforms: Array[Transform3D] = []
	var flowers := PackedVector3Array()
	if terrain.data.has_regionp(Vector3(area.get_center().x, 0.0, area.get_center().y)) and _has_meadow(id):
		var footprints: Array[Footprint] = []
		for footprint in _footprints.values():
			if footprint.area.intersects(area):
				footprints.append(footprint)
		_sample_grass(area, footprints, grass_transforms)
		_sample_flowers(area, footprints, flowers)
	var batch: Batch = _batches.get(id)
	if grass_transforms.is_empty() and flowers.is_empty():
		if batch != null:
			_clear_grass(batch)
			for mesh in batch.flowers.values():
				_discard_flower(mesh)
			_batches.erase(id)
		return
	if batch == null:
		batch = Batch.new()
		_batches[id] = batch
	_refresh_grass(batch, grass_transforms)
	_refresh_flowers(batch, flowers)


func _has_meadow(id: Vector2i) -> bool:
	var first := id * BATCH_VERTICES
	for z in range(BATCH_VERTICES + 1):
		for x in range(BATCH_VERTICES + 1):
			if _weight(first + Vector2i(x, z)) > 0.0:
				return true
	return false


func _sample_grass(area: Rect2, footprints: Array[Footprint], transforms: Array[Transform3D]) -> void:
	# World-grid seeds keep a sample stable even when its cell overlaps two batches.
	var first := Vector2i((area.position / GRASS_SPACING).floor())
	var last := Vector2i((area.end / GRASS_SPACING).ceil())
	var random := RandomNumberGenerator.new()
	for z in range(first.y, last.y):
		for x in range(first.x, last.x):
			random.seed = hash(Vector3i(x, z, 1771))
			var point := (Vector2(x, z) + Vector2(random.randf(), random.randf())) * GRASS_SPACING
			if not area.has_point(point) or random.randf() >= _coverage(point):
				continue
			var origin := _root_at(point, footprints)
			if origin.is_finite():
				var size := random.randf_range(0.83, 1.19)
				var angle := random.randf_range(0.0, TAU)
				transforms.append(Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * size), origin))


func _sample_flowers(area: Rect2, footprints: Array[Footprint], positions: PackedVector3Array) -> void:
	var first := Vector2i((area.position / FLOWER_SPACING).floor())
	var last := Vector2i((area.end / FLOWER_SPACING).ceil())
	var random := RandomNumberGenerator.new()
	for z in range(first.y, last.y):
		for x in range(first.x, last.x):
			random.seed = hash(Vector3i(x, z, 245))
			var jitter := Vector2(random.randf_range(0.24, 0.75), random.randf_range(0.24, 0.75))
			var point := (Vector2(x, z) + jitter) * FLOWER_SPACING
			if not area.has_point(point) or _coverage(point) < 0.62:
				continue
			var origin := _root_at(point, footprints)
			if origin.is_finite():
				positions.append(origin)


func _coverage(point: Vector2) -> float:
	var grid := point / terrain.vertex_spacing
	var vertex := Vector2i(grid.floor())
	var blend := grid - grid.floor()
	var bottom := lerpf(_weight(vertex), _weight(vertex + Vector2i.RIGHT), blend.x)
	var top := lerpf(_weight(vertex + Vector2i.DOWN), _weight(vertex + Vector2i.ONE), blend.x)
	return lerpf(bottom, top, blend.y)


func _weight(vertex: Vector2i) -> float:
	if _coverage_cache.has(vertex):
		return _coverage_cache[vertex]
	var point := Vector2(vertex) * terrain.vertex_spacing
	var paint := terrain.data.get_texture_id(Vector3(point.x, 0.0, point.y))
	var weight := 0.0
	if paint.is_finite():
		weight = (1.0 - paint.z if int(paint.x) == PAINT_ID else 0.0) + (paint.z if int(paint.y) == PAINT_ID else 0.0)
	_coverage_cache[vertex] = weight
	return weight


func _root_at(point: Vector2, footprints: Array[Footprint]) -> Vector3:
	var pos := Vector3(point.x, 0.0, point.y)
	pos.y = terrain.data.get_height(pos)
	if not pos.is_finite() or terrain.data.get_control_hole(pos):
		return Vector3.INF
	for footprint in footprints:
		if footprint.covers(pos):
			return Vector3.INF
	return pos


func _create_grass(mesh: MultiMesh, style: MultiMeshInstance3D) -> MultiMeshInstance3D:
	var grass := style
	if Engine.is_editor_hint():
		grass = MultiMeshInstance3D.new()
		grass.material_override = GRASS_STYLE_HELPER.make_tinted_material(style)
		style.free()
	else:
		grass.set("baked_height_map", null)
	grass.multimesh = mesh
	add_child(grass)
	GRASS_STYLE_HELPER.apply_tint(grass)
	return grass


func _refresh_grass(batch: Batch, transforms: Array[Transform3D]) -> void:
	if transforms.is_empty():
		_clear_grass(batch)
		return
	var positions := PackedVector3Array()
	var minimum := Vector2.INF
	var maximum := -Vector2.INF
	for transform in transforms:
		positions.append(transform.origin)
		var point := Vector2(transform.origin.x, transform.origin.z)
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	if positions == batch.grass_positions:
		return
	batch.grass_positions = positions
	batch.grass_area = Rect2(minimum, maximum - minimum)
	var style: MultiMeshInstance3D
	if batch.grass == null:
		style = GRASS_STYLE.instantiate() as MultiMeshInstance3D
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = style.get("mesh") as Mesh if style != null else batch.grass.multimesh.mesh
	if mesh.mesh == null:
		mesh.mesh = DEFAULT_GRASS_MESH
	mesh.instance_count = transforms.size()
	for index in transforms.size():
		var transform := transforms[index]
		transform.origin = to_local(transform.origin)
		mesh.set_instance_transform(index, transform)
	if style != null:
		batch.grass = _create_grass(mesh, style)
	else:
		if _interactive.erase(batch.grass):
			batch.grass.set("interactive", false)
		batch.grass.multimesh = mesh
		if not Engine.is_editor_hint():
			batch.grass.set("baked_height_map", null)


func _clear_grass(batch: Batch) -> void:
	if batch.grass != null:
		_interactive.erase(batch.grass)
		remove_child(batch.grass)
		batch.grass.queue_free()
		batch.grass = null
	batch.grass_positions.clear()


func _refresh_flowers(batch: Batch, positions: PackedVector3Array) -> void:
	if positions == batch.flower_positions:
		return
	batch.flower_positions = positions
	for position in batch.flowers.keys():
		if not positions.has(position):
			_discard_flower(batch.flowers[position])
			batch.flowers.erase(position)
	for position in positions:
		if batch.flowers.has(position):
			continue
		var bloom := FLOWER.instantiate() as Node3D
		add_child(bloom)
		bloom.global_position = position
		bloom.scale = Vector3.ONE * flower_scale
		bloom.rotation.y = fposmod(position.x * 4.0 + position.z * 9.0, TAU)
		var mesh := _mesh_in(bloom)
		mesh.extra_cull_margin = maxf(mesh.extra_cull_margin, 0.22 * maxf(1.0, flower_scale / 0.42))
		mesh.visibility_range_end = FLOWER_DRAW_DISTANCE
		mesh.visibility_range_end_margin = 2.0
		batch.flowers[position] = mesh


func _discard_flower(mesh: MeshInstance3D) -> void:
	var bloom := mesh if mesh.get_parent() == self else mesh.get_parent()
	# The packed flower scene has one mesh, under its root.
	remove_child(bloom)
	bloom.queue_free()


func grass_batches_near(player: Vector3, radius: float) -> Array[MultiMeshInstance3D]:
	var center := Vector2(player.x, player.z)
	var first := _batch_id(center - Vector2.ONE * radius)
	var last := _batch_id(center + Vector2.ONE * radius)
	var nearby: Array[MultiMeshInstance3D] = []
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var batch: Batch = _batches.get(Vector2i(x, z))
			if batch == null or batch.grass == null:
				continue
			var area := batch.grass_area
			var nearest := center.clamp(area.position, area.end)
			if center.distance_squared_to(nearest) < radius * radius:
				nearby.append(batch.grass)
	return nearby


func update_grass_interaction(player: Vector3, radius: float) -> bool:
	var nearby: Dictionary[MultiMeshInstance3D, bool] = {}
	for grass in grass_batches_near(player, radius):
		nearby[grass] = true
		if not _interactive.has(grass):
			if grass.get("baked_height_map") == null:
				grass.set("baked_height_map", grass.call("_create_height_map_image", false))
			grass.set("interactive", true)
	for grass in _interactive:
		if not nearby.has(grass):
			grass.set("interactive", false)
	_interactive = nearby
	return not _interactive.is_empty()


func deactivate_interaction() -> void:
	for grass in _interactive:
		grass.set("interactive", false)
	_interactive.clear()


func flowers_near(player: Vector3, radius: float) -> Array[MeshInstance3D]:
	var center := Vector2(player.x, player.z)
	var first := _batch_id(center - Vector2.ONE * radius)
	var last := _batch_id(center + Vector2.ONE * radius)
	var nearby: Array[MeshInstance3D] = []
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var batch: Batch = _batches.get(Vector2i(x, z))
			if batch == null:
				continue
			for position in batch.flowers:
				if player.distance_squared_to(position) < radius * radius:
					nearby.append(batch.flowers[position])
	return nearby
