extends "res://features/water/scripts/water_body_3d.gd"
class_name AuthoredTerrainWaterBody3D
## WaterBody3D runtime whose renderer, swimmer queries and volume depth share
## one sparse authored terrain-water surface map.

const WaterModelScript := preload("res://addons/sh_water/water_model.gd")
const WaterProfileScript := preload("res://features/water/scripts/water_profile.gd")
const DefaultProfile: WaterProfile = preload("res://features/water/profiles/default_water_profile.tres")
const CELL_SIZE_M := WaterModelScript.CELL_SIZE_M
const REGION_SIZE := WaterModelScript.REGION_SIZE
const SAMPLE_COUNT := WaterModelScript.SAMPLE_COUNT

var surface_map: Dictionary = {"cells": {}, "sample_count": 0}
var _cell_surfaces: Dictionary = {}


func _enter_tree() -> void:
	call_deferred("_register_if_valid")


func _ready() -> void:
	if profile == null:
		profile = DefaultProfile.duplicate(true) as WaterProfile
	var quiet_profile := profile.duplicate(true) as WaterProfile
	quiet_profile.wave_height = 0.0
	quiet_profile.vertex_wave_amplitude = 0.0
	quiet_profile.shore_wave_strength = 0.0
	profile = quiet_profile
	max_depth = 20.0
	super._ready()
	if _surface_material != null:
		_surface_material.set_shader_parameter("water_outline_count", 0)
		_surface_material.set_shader_parameter("wave_height", 0.0)
		_surface_material.set_shader_parameter("vertex_wave_amplitude", 0.0)
	_rebuild_cell_surfaces()
	_register_if_valid()
	_sync_surface_visibility()


func _rebuild_surface() -> void:
	_outline_snapshot = outline.duplicate()
	if _surface != null:
		_surface.mesh = null
		_surface.visible = false
	_apply_surface_profile()
	if _surface_material != null:
		_surface_material.set_shader_parameter("water_outline_count", 0)


func _sync_surface_visibility() -> void:
	if _surface != null:
		_surface.visible = false
	for cell_variant: Variant in _cell_surfaces.keys():
		var instance: MeshInstance3D = _cell_surfaces[cell_variant]
		if is_instance_valid(instance):
			instance.visible = instance.mesh != null


func _register_if_valid() -> void:
	if not is_inside_tree():
		return
	if int(surface_map.get("sample_count", 0)) > 0:
		if not _is_registered:
			add_to_group(WATER_GROUP)
			_registration_serial = _next_registration_serial
			_next_registration_serial += 1
			_is_registered = true
	elif _is_registered:
		remove_from_group(WATER_GROUP)
		_is_registered = false


func contains_horizontal(point: Vector3) -> bool:
	var sample := WaterModelScript.sample_surface_from_map(surface_map,
		Vector2(point.x, point.z))
	return sample.ok and bool(sample.data.get("wet", false))


func get_surface_height_at(point: Vector3) -> float:
	var sample := WaterModelScript.sample_surface_from_map(surface_map,
		Vector2(point.x, point.z))
	return float(sample.data.surface_height_m) if sample.ok \
		and bool(sample.data.get("wet", false)) else NAN


func get_max_depth_at(point: Vector3) -> float:
	var sample := WaterModelScript.sample_surface_from_map(surface_map,
		Vector2(point.x, point.z))
	return float(sample.data.depth_m) if sample.ok \
		and bool(sample.data.get("wet", false)) else 0.0


func set_surface_map(next_surface_map: Dictionary) -> bool:
	if not next_surface_map.get("cells", {}) is Dictionary:
		return false
	surface_map = next_surface_map
	_rebuild_cell_surfaces()
	_register_if_valid()
	_sync_surface_visibility()
	return true


func stage_surface_map(next_surface_map: Dictionary,
		changed_cells: Array[Vector2i]) -> Dictionary:
	if not next_surface_map.get("cells", {}) is Dictionary \
			or changed_cells.size() > WaterModelScript.MAX_SURFACE_UPDATE_CELLS:
		return {}
	var next_cells: Dictionary = next_surface_map.cells
	var before_nodes: Dictionary = {}
	var after_nodes: Dictionary = {}
	for cell in _sorted_cells(changed_cells):
		before_nodes[cell] = _cell_surfaces.get(cell)
		var cell_samples: Variant = next_cells.get(cell, {})
		if not cell_samples is Dictionary or cell_samples.is_empty():
			after_nodes[cell] = null
			continue
		var mesh := _build_cell_mesh(cell, cell_samples)
		if mesh == null:
			return {}
		var instance := MeshInstance3D.new()
		instance.name = "WaterCell_%d_%d" % [cell.x, cell.y]
		instance.mesh = mesh
		instance.material_override = _surface_material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		after_nodes[cell] = instance
	return {"before_map": surface_map, "after_map": next_surface_map,
		"before_nodes": before_nodes, "after_nodes": after_nodes,
		"committed": false, "closed": false}


func commit_surface_map(lease: Dictionary) -> bool:
	if lease.is_empty() or bool(lease.get("closed", false)) \
			or bool(lease.get("committed", false)):
		return false
	if not _replace_cell_nodes(lease.before_nodes, lease.after_nodes):
		return false
	surface_map = lease.after_map
	lease["committed"] = true
	_register_if_valid()
	_sync_surface_visibility()
	return true


func rollback_surface_map(lease: Dictionary) -> bool:
	if lease.is_empty() or bool(lease.get("closed", false)):
		return false
	var rolled_back := true
	if bool(lease.get("committed", false)):
		rolled_back = _replace_cell_nodes(lease.after_nodes, lease.before_nodes)
		if rolled_back:
			surface_map = lease.before_map
			_register_if_valid()
			_sync_surface_visibility()
	if rolled_back:
		for node_variant: Variant in lease.get("after_nodes", {}).values():
			if is_instance_valid(node_variant) and node_variant.get_parent() == null:
				node_variant.free()
		lease["committed"] = false
		lease["closed"] = true
	return rolled_back


func finalize_surface_map(lease: Dictionary) -> bool:
	if lease.is_empty() or bool(lease.get("closed", false)) \
			or not bool(lease.get("committed", false)):
		return false
	for node_variant: Variant in lease.get("before_nodes", {}).values():
		if is_instance_valid(node_variant):
			node_variant.queue_free()
	lease["before_nodes"] = {}
	lease["after_nodes"] = {}
	lease["closed"] = true
	return true


func _replace_cell_nodes(from_nodes: Dictionary, to_nodes: Dictionary) -> bool:
	var cells := _sorted_cells(to_nodes.keys())
	for cell in cells:
		var current: Variant = _cell_surfaces.get(cell)
		var expected: Variant = from_nodes.get(cell)
		if current != expected:
			return false
	for cell in cells:
		var old_node: Variant = from_nodes.get(cell)
		var new_node: Variant = to_nodes.get(cell)
		if is_instance_valid(old_node) and old_node.get_parent() == self:
			remove_child(old_node)
		if is_instance_valid(new_node):
			if new_node.get_parent() != null:
				return false
			add_child(new_node)
			_cell_surfaces[cell] = new_node
		else:
			_cell_surfaces.erase(cell)
	return true


func _rebuild_cell_surfaces() -> void:
	var next_cells: Dictionary = surface_map.get("cells", {})
	for cell_variant: Variant in _cell_surfaces.keys().duplicate():
		var cell: Vector2i = cell_variant
		var old_node: Variant = _cell_surfaces[cell]
		if is_instance_valid(old_node):
			old_node.queue_free()
	_cell_surfaces.clear()
	for cell in _sorted_cells(next_cells.keys()):
		var cell_samples: Variant = next_cells[cell]
		if not cell_samples is Dictionary or cell_samples.is_empty():
			continue
		var mesh := _build_cell_mesh(cell, cell_samples)
		if mesh == null:
			continue
		var instance := MeshInstance3D.new()
		instance.name = "WaterCell_%d_%d" % [cell.x, cell.y]
		instance.mesh = mesh
		instance.material_override = _surface_material
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		_cell_surfaces[cell] = instance


func _build_cell_mesh(cell: Vector2i, cell_samples: Dictionary) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for index in SAMPLE_COUNT:
		if not cell_samples.has(index):
			continue
		var record: Dictionary = cell_samples[index]
		var x := index % REGION_SIZE
		var z := int(index / REGION_SIZE)
		var world_x := float(cell.x * CELL_SIZE_M + x)
		var world_z := float(cell.y * CELL_SIZE_M + z)
		var height := float(record.surface_height_m)
		var first := vertices.size()
		vertices.append(to_local(Vector3(world_x - 0.5, height, world_z - 0.5)))
		vertices.append(to_local(Vector3(world_x - 0.5, height, world_z + 0.5)))
		vertices.append(to_local(Vector3(world_x + 0.5, height, world_z + 0.5)))
		vertices.append(to_local(Vector3(world_x + 0.5, height, world_z - 0.5)))
		for point in [Vector2(world_x - 0.5, world_z - 0.5),
			Vector2(world_x - 0.5, world_z + 0.5),
			Vector2(world_x + 0.5, world_z + 0.5),
			Vector2(world_x + 0.5, world_z - 0.5)]:
			normals.append(Vector3.UP)
			uvs.append(point)
		indices.append_array(PackedInt32Array([first, first + 1, first + 2,
			first, first + 2, first + 3]))
	if vertices.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _sorted_cells(values: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for value: Variant in values:
		if value is Vector2i and not cells.has(value):
			cells.append(value)
	cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x)
	return cells
