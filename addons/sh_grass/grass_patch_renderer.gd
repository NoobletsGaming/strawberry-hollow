@tool
class_name GrassPatchRenderer
extends Node3D

## Patches are sampled in this node's local XZ plane. A surface callable takes
## a Vector2 (local XZ) and returns a local Vector3, or Vector3.INF to skip it.
const CELL_SIZE := 8.0
const SAMPLE_STEP := 0.125
const PRESENCE_RADIUS := 0.9
const MAX_SWEEP_DISTANCE := 1.5
const CLEARANCE_BLEND := 0.04

class Response:
	var peak := Vector2.ZERO
	var current := Vector2.ZERO
	var last_contact := 0.0
	var contact_pass := -1

class Batch:
	var node: MultiMeshInstance3D
	var area: Rect2
	var cell: Vector2i
	var transforms: Array[Transform3D] = []
	var responds_to_player: bool
	var responds_to_wind: bool
	var hold_seconds: float
	var recovery_seconds: float
	var roots := PackedVector3Array()
	var canopy_heights := PackedFloat32Array()
	var custom := PackedColorArray()
	var responses: Dictionary[int, Response] = {}

var _patches: Dictionary[StringName, Array] = {}
var _cells: Dictionary[Vector2i, Array] = {}
var _recovering: Dictionary[MultiMeshInstance3D, Batch] = {}
var _batch_lookup: Dictionary[MultiMeshInstance3D, Batch] = {}
var _has_player := false
var _player_position := Vector3.ZERO
var _sweep_start := Vector3.ZERO
var _sphere_radius := PRESENCE_RADIUS
var _sphere_strength := 1.0
var _wind := Vector3.ZERO
var _response_time := 0.0
var _contact_pass := 0
var _contacts_valid := false
var _contact_transform := Transform3D.IDENTITY


func _process(delta: float) -> void:
	advance_response(delta)


func _exit_tree() -> void:
	_has_player = false
	for batch in _recovering.values():
		_clear_batch_responses(batch)
	_recovering.clear()
	_response_time = 0.0
	_contact_pass = 0
	_contacts_valid = false


func configure_patch(id: StringName, bounds: Rect2, settings: GrassPatchSettings,
		sample_surface: Callable = Callable()) -> void:
	remove_patch(id)
	if settings == null or not bounds.is_finite() or not bounds.has_area():
		return
	var batches: Array[Batch] = []
	_patches[id] = batches
	if settings.density <= 0.0:
		return
	var first := Vector2i((bounds.position / CELL_SIZE).floor())
	var last := Vector2i((bounds.end / CELL_SIZE).ceil())
	for z in range(first.y, last.y):
		for x in range(first.x, last.x):
			var cell := Vector2i(x, z)
			var cell_area := Rect2(Vector2(cell) * CELL_SIZE, Vector2.ONE * CELL_SIZE)
			var area := bounds.intersection(cell_area)
			var batch := _make_batch(cell, area, settings, sample_surface)
			if batch == null:
				continue
			batches.append(batch)
			if not _cells.has(cell):
				_cells[cell] = []
			_cells[cell].append(batch)
	if _has_player:
		_apply_contacts()
		_update_recovery()


func remove_patch(id: StringName) -> void:
	if not _patches.has(id):
		return
	for batch: Batch in _patches[id]:
		_recovering.erase(batch.node)
		_batch_lookup.erase(batch.node)
		_cells[batch.cell].erase(batch)
		if _cells[batch.cell].is_empty():
			_cells.erase(batch.cell)
		batch.node.hide()
		if batch.node.is_inside_tree():
			batch.node.queue_free()
		else:
			remove_child(batch.node)
			batch.node.free()
	_patches.erase(id)


func set_player_position(world_position: Vector3) -> void:
	set_impact_sphere(world_position, PRESENCE_RADIUS)


## Updates a world-space sphere. Nearby samples sweep between positions to cover
## fast movement. A jump larger than MAX_SWEEP_DISTANCE tests only its endpoint.
func set_impact_sphere(center: Vector3, radius: float, strength: float = 1.0) -> void:
	if not center.is_finite() or not is_finite(radius) or not is_finite(strength) or radius <= 0.0 or strength <= 0.0:
		clear_player_position()
		return
	strength = clampf(strength, 0.0, 1.0)
	if _has_player and _contacts_valid and _player_position.is_equal_approx(center) \
			and is_equal_approx(_sphere_radius, radius) and is_equal_approx(_sphere_strength, strength) \
			and is_inside_tree() and _contact_transform.is_equal_approx(global_transform):
		return
	_sweep_start = _player_position if _has_player and _player_position.distance_to(center) <= MAX_SWEEP_DISTANCE else center
	_has_player = true
	_player_position = center
	_sphere_radius = radius
	_sphere_strength = strength
	_apply_contacts()
	_sweep_start = center
	_update_recovery()


func clear_player_position() -> void:
	_has_player = false
	_contacts_valid = false
	_contact_pass += 1
	_update_recovery()


## Advances the local response clock. Disable processing when driving it manually.
func advance_response(delta: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	_response_time += delta
	if _has_player and is_inside_tree() and (not _contacts_valid or not _contact_transform.is_equal_approx(global_transform)):
		_apply_contacts()
	_update_recovery()


## Current normalized bend in world XZ, including recovery. Invalid indices return zero.
func get_clump_bend(node: MultiMeshInstance3D, index: int) -> Vector2:
	if not _batch_lookup.has(node):
		return Vector2.ZERO
	var batch: Batch = _batch_lookup[node]
	if not batch.responses.has(index):
		return Vector2.ZERO
	return batch.responses[index].current


## Direction is in world XZ; strength is clamped to 0–1.
func set_wind(direction: Vector2, strength: float) -> void:
	if not direction.is_finite() or not is_finite(strength):
		return
	var wind := direction.normalized() * clampf(strength, 0.0, 1.0)
	var next := Vector3(wind.x, 0.0, wind.y)
	if _wind.is_equal_approx(next):
		return
	_wind = next
	for batches in _patches.values():
		for batch: Batch in batches:
			if batch.responds_to_wind:
				batch.node.set_instance_shader_parameter(&"grass_wind", _wind)


func get_batch_count() -> int:
	var count := 0
	for batches in _patches.values():
		count += batches.size()
	return count


func get_instance_count() -> int:
	var count := 0
	for batches in _patches.values():
		for batch: Batch in batches:
			count += batch.node.multimesh.instance_count
	return count


func get_patch_batches(id: StringName) -> Array[MultiMeshInstance3D]:
	var nodes: Array[MultiMeshInstance3D] = []
	for batch: Batch in _patches.get(id, []):
		nodes.append(batch.node)
	return nodes


## Returns transforms in renderer coordinates, ordered by cell then sample.
func get_patch_transforms(id: StringName) -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	for batch: Batch in _patches.get(id, []):
		if not batch.transforms.is_empty():
			transforms.append_array(batch.transforms)
		else:
			var mesh := batch.node.multimesh
			for index in mesh.instance_count:
				transforms.append(mesh.get_instance_transform(index))
	return transforms


func _make_batch(cell: Vector2i, area: Rect2, settings: GrassPatchSettings,
		sample_surface: Callable) -> Batch:
	var transforms: Array[Transform3D] = []
	var custom: Array[Color] = []
	var first := Vector2i((area.position / SAMPLE_STEP).floor())
	var last := Vector2i((area.end / SAMPLE_STEP).ceil())
	var random := RandomNumberGenerator.new()
	var density_chance := clampf(settings.density / 64.0, 0.0, 1.0)
	for z in range(first.y, last.y):
		for x in range(first.x, last.x):
			# A world-grid seed keeps samples fixed across cell boundaries and
			# changes in density or patch bounds, including negative coordinates.
			random.seed = hash(Vector3i(x, z, settings.seed))
			var point := (Vector2(x, z) + Vector2(random.randf(), random.randf())) * SAMPLE_STEP
			var chance := random.randf()
			var angle := random.randf_range(0.0, TAU)
			var size := random.randf_range(0.82, 1.18) * maxf(0.01, settings.blade_scale)
			var tint := random.randf()
			var phase := random.randf()
			if not area.has_point(point) or chance >= density_chance:
				continue
			var root := Vector3(point.x, 0.0, point.y)
			if sample_surface.is_valid():
				var sampled: Variant = sample_surface.call(point)
				if not sampled is Vector3 or not sampled.is_finite():
					continue
				root = sampled
			transforms.append(Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * size), root))
			custom.append(Color(tint, phase, 0.5, 0.5))
	if transforms.is_empty():
		return null
	return _build_batch(cell, area, settings, transforms, custom)


## Configure a patch from authored local transforms, grouped into spatial cells.
## This preserves externally sampled roots, rotations and scales.
func configure_transforms(id: StringName, transforms: Array[Transform3D],
		settings: GrassPatchSettings) -> void:
	remove_patch(id)
	if settings == null:
		return
	var batches: Array[Batch] = []
	_patches[id] = batches
	var grouped: Dictionary = {}
	for transform in transforms:
		if not transform.is_finite():
			continue
		var point := Vector2(transform.origin.x, transform.origin.z)
		var cell := Vector2i((point / CELL_SIZE).floor())
		if not grouped.has(cell):
			grouped[cell] = []
		grouped[cell].append(transform)
	var cells := grouped.keys()
	cells.sort()
	var random := RandomNumberGenerator.new()
	for cell: Vector2i in cells:
		var local_transforms: Array[Transform3D] = []
		var custom: Array[Color] = []
		for transform: Transform3D in grouped[cell]:
			local_transforms.append(transform)
			random.seed = hash(transform.origin)
			custom.append(Color(random.randf(), random.randf(), 0.5, 0.5))
		var area := Rect2(Vector2(cell) * CELL_SIZE, Vector2.ONE * CELL_SIZE)
		var batch := _build_batch(cell, area, settings, local_transforms, custom)
		batches.append(batch)
		if not _cells.has(cell):
			_cells[cell] = []
		_cells[cell].append(batch)
	if _has_player:
		_apply_contacts()
		_update_recovery()


func _build_batch(cell: Vector2i, area: Rect2, settings: GrassPatchSettings,
		transforms: Array[Transform3D], custom: Array[Color]) -> Batch:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_custom_data = true
	mesh.mesh = settings.mesh if settings.mesh != null else GrassDefaults.get_mesh()
	mesh.instance_count = transforms.size()
	for index in transforms.size():
		mesh.set_instance_transform(index, transforms[index])
		mesh.set_instance_custom_data(index, custom[index])
	var node := MultiMeshInstance3D.new()
	node.name = "Grass_%d_%d" % [cell.x, cell.y]
	node.multimesh = mesh
	node.material_override = settings.material if settings.material != null else GrassDefaults.get_material()
	node.extra_cull_margin = 1.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.set_instance_shader_parameter(&"grass_wind", _wind)
	node.set_instance_shader_parameter(&"grass_wind_enabled", 1.0 if settings.responds_to_wind else 0.0)
	node.set_instance_shader_parameter(&"grass_presence_enabled", 0.0)
	var batch := Batch.new()
	batch.node = node
	batch.area = area
	batch.cell = cell
	# The headless rendering server does not retain MultiMesh transforms.
	# Keep a CPU copy only there so inspection remains useful in CI.
	if DisplayServer.get_name() == "headless":
		batch.transforms = transforms
	batch.responds_to_player = settings.responds_to_player_presence
	batch.responds_to_wind = settings.responds_to_wind
	batch.hold_seconds = maxf(0.0, settings.presence_hold_seconds)
	batch.recovery_seconds = maxf(0.0, settings.presence_recovery_seconds)
	if batch.responds_to_player:
		var canopy_height := maxf(0.0, mesh.mesh.get_aabb().end.y)
		for transform in transforms:
			batch.roots.append(transform.origin)
			batch.canopy_heights.append(canopy_height * transform.basis.y.length())
		batch.custom = PackedColorArray(custom)
	_batch_lookup[node] = batch
	return batch


func _apply_contacts() -> void:
	if not is_inside_tree():
		return
	_contacts_valid = true
	_contact_transform = global_transform
	_contact_pass += 1
	var local := to_local(_player_position)
	var start_local := to_local(_sweep_start)
	var center := Vector2(local.x, local.z)
	var start := Vector2(start_local.x, start_local.z)
	var scale_min := minf(global_basis.x.length(), minf(global_basis.y.length(), global_basis.z.length()))
	var radius := _sphere_radius / maxf(scale_min, 0.001)
	var lower := start.min(center) - Vector2.ONE * radius
	var upper := start.max(center) + Vector2.ONE * radius
	var search_area := Rect2(lower, upper - lower)
	var first := Vector2i((lower / CELL_SIZE).floor())
	var last := Vector2i((upper / CELL_SIZE).floor())
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for batch: Batch in _cells.get(Vector2i(x, z), []):
				if not batch.responds_to_player:
					continue
				if not search_area.intersects(batch.area, true):
					continue
				_contact_batch(batch)


func _contact_batch(batch: Batch) -> void:
	var world := global_transform
	var margin := Vector3(_sphere_radius, _sphere_radius + CLEARANCE_BLEND, _sphere_radius)
	var lower := _sweep_start.min(_player_position) - margin
	var upper := _sweep_start.max(_player_position) + margin
	for index in batch.roots.size():
		var root := world * batch.roots[index]
		var top := root + world.basis.y * batch.canopy_heights[index]
		# Reject the canopy segment against the swept sphere bounds before
		# requesting closest points, including for rotated or scaled renderers.
		if maxf(root.x, top.x) < lower.x or minf(root.x, top.x) > upper.x \
				or maxf(root.y, top.y) < lower.y or minf(root.y, top.y) > upper.y \
				or maxf(root.z, top.z) < lower.z or minf(root.z, top.z) > upper.z:
			continue
		var top_y := maxf(root.y, top.y)
		var live := _footprint_pressure(root, top_y, _player_position)
		var sweep_point := _closest_footprint_point(root, top_y)
		var swept := _footprint_pressure(root, top_y, sweep_point)
		var strength := _sphere_strength * maxf(live, swept)
		if strength <= 0.0:
			continue
		var touching := live > 0.0
		var sphere_point := _player_position if touching else sweep_point
		var away := Vector2(root.x - sphere_point.x, root.z - sphere_point.z)
		var response: Response = batch.responses.get(index)
		var direction := away.normalized() if away.length_squared() > 0.000001 else Vector2.from_angle(batch.custom[index].g * TAU)
		if response == null:
			response = Response.new()
			batch.responses[index] = response
			if not _recovering.has(batch.node):
				_recovering[batch.node] = batch
				batch.node.set_instance_shader_parameter(&"grass_presence_enabled", 1.0)
		elif response.contact_pass != _contact_pass - 1:
			# Re-entry starts from the shape currently visible to the player.
			response.peak = response.current
		# Follow the sphere's direction while touching, including a reversal.
		response.peak = direction * maxf(strength, response.peak.length())
		response.last_contact = _response_time
		response.contact_pass = _contact_pass if touching else -1
		_write_bend(batch, index, response, response.peak)


func _footprint_pressure(root: Vector3, top_y: float, center: Vector3) -> float:
	var distance := Vector2(root.x - center.x, root.z - center.z).length()
	if distance >= _sphere_radius:
		return 0.0
	var edge := 1.0 - smoothstep(_sphere_radius * 0.8, _sphere_radius, distance)
	var above := 1.0 - smoothstep(top_y - CLEARANCE_BLEND, top_y + CLEARANCE_BLEND, center.y - _sphere_radius)
	var below := smoothstep(root.y - CLEARANCE_BLEND, root.y + CLEARANCE_BLEND, center.y + _sphere_radius)
	return edge * above * below


func _closest_footprint_point(root: Vector3, top_y: float) -> Vector3:
	# Restrict the horizontal sweep to positions with vertical clearance.
	var motion := _player_position - _sweep_start
	var low := root.y - _sphere_radius - CLEARANCE_BLEND
	var high := top_y + _sphere_radius + CLEARANCE_BLEND
	var first := 0.0
	var last := 1.0
	if absf(motion.y) > 0.000001:
		var a := (low - _sweep_start.y) / motion.y
		var b := (high - _sweep_start.y) / motion.y
		first = maxf(0.0, minf(a, b))
		last = minf(1.0, maxf(a, b))
		if first > last:
			return _player_position
	elif _sweep_start.y < low or _sweep_start.y > high:
		return _player_position
	var horizontal := Vector2(motion.x, motion.z)
	var offset := Vector2(root.x - _sweep_start.x, root.z - _sweep_start.z)
	var t := last
	if horizontal.length_squared() > 0.000001:
		t = clampf(offset.dot(horizontal) / horizontal.length_squared(), first, last)
	elif absf(motion.y) > 0.000001:
		t = clampf(((root.y + top_y) * 0.5 - _sweep_start.y) / motion.y, first, last)
	return _sweep_start + motion * t


func _update_recovery() -> void:
	var finished: Array[MultiMeshInstance3D] = []
	for node in _recovering:
		var batch: Batch = _recovering[node]
		var expired: Array[int] = []
		for index in batch.responses:
			var response: Response = batch.responses[index]
			if _has_player and response.contact_pass == _contact_pass:
				response.last_contact = _response_time
				continue
			var age := maxf(0.0, _response_time - response.last_contact)
			if age >= batch.hold_seconds + batch.recovery_seconds:
				_write_bend(batch, index, response, Vector2.ZERO)
				expired.append(index)
				continue
			var weight := 1.0
			if age > batch.hold_seconds and batch.recovery_seconds > 0.0:
				weight = 1.0 - smoothstep(0.0, batch.recovery_seconds, age - batch.hold_seconds)
			_write_bend(batch, index, response, response.peak * weight)
		for index in expired:
			batch.responses.erase(index)
		if batch.responses.is_empty():
			node.set_instance_shader_parameter(&"grass_presence_enabled", 0.0)
			finished.append(node)
	for node in finished:
		_recovering.erase(node)


func _write_bend(batch: Batch, index: int, response: Response, bend: Vector2) -> void:
	if response.current.is_equal_approx(bend):
		return
	response.current = bend
	var color := batch.custom[index]
	# Encode in 0–1 for renderers that store custom data in eight bits.
	color.b = bend.x * 0.5 + 0.5
	color.a = bend.y * 0.5 + 0.5
	batch.node.multimesh.set_instance_custom_data(index, color)


func _clear_batch_responses(batch: Batch) -> void:
	for index in batch.responses:
		_write_bend(batch, index, batch.responses[index], Vector2.ZERO)
	batch.responses.clear()
	batch.node.set_instance_shader_parameter(&"grass_presence_enabled", 0.0)
