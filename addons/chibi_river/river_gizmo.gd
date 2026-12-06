@tool
extends EditorNode3DGizmoPlugin

const PLACEMENT_SCRIPT: Script = preload("res://features/water/river/river_placement_3d.gd")
const SECTION_SCRIPT: Script = preload("res://features/water/river/river_section_3d.gd")
const WATER_HANDLE_OFFSET: float = 0.9

var undo_redo: EditorUndoRedoManager
var _handle_material: Material
var _center_material: Material
var _bank_material: Material
var _flow_material: Material
var _handle_metadata: Dictionary = {}


func _init() -> void:
	create_material("river_center", Color(0.14, 0.8, 0.95, 0.95), false, true)
	create_material("river_bank", Color(0.1, 0.56, 0.72, 0.9), false, true)
	create_material("river_flow", Color(0.96, 0.88, 0.34, 1.0), false, true)
	create_handle_material("river_handles", false)
	_center_material = get_material("river_center")
	_bank_material = get_material("river_bank")
	_flow_material = get_material("river_flow")
	_handle_material = get_material("river_handles")


func _has_gizmo(spatial: Node3D) -> bool:
	return spatial.get_script() == PLACEMENT_SCRIPT


func _get_gizmo_name() -> String:
	return "Chibi River Placement"


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var placement := gizmo.get_node_3d()
	if placement == null or placement.get_script() != PLACEMENT_SCRIPT:
		return
	_handle_metadata[gizmo.get_instance_id()] = {}
	var sections: Array = placement.call("get_sections")
	if sections.is_empty():
		return

	var centers := PackedVector3Array()
	var left_banks := PackedVector3Array()
	var right_banks := PackedVector3Array()
	var handles_world := PackedVector3Array()
	var handle_ids := PackedInt32Array()
	var metadata: Dictionary = _handle_metadata[gizmo.get_instance_id()]
	for index in sections.size():
		var section: Node3D = sections[index]
		if section.get_script() != SECTION_SCRIPT:
			continue
		var center := section.global_position
		var bank_positions: Array = placement.call("get_bank_positions", index)
		if bank_positions.size() != 2:
			continue
		var left_bank: Vector3 = bank_positions[0]
		var right_bank: Vector3 = bank_positions[1]
		centers.append(center + Vector3.UP * 0.025)
		left_banks.append(left_bank + Vector3.UP * 0.025)
		right_banks.append(right_bank + Vector3.UP * 0.025)
		var base_id := index * 4
		handles_world.append(center)
		handle_ids.append(base_id)
		metadata[base_id] = {"section": section, "kind": "center"}
		handles_world.append(left_bank)
		handle_ids.append(base_id + 1)
		metadata[base_id + 1] = {"section": section, "kind": "left_width"}
		handles_world.append(right_bank)
		handle_ids.append(base_id + 2)
		metadata[base_id + 2] = {"section": section, "kind": "right_width"}
		handles_world.append(center + Vector3.UP * WATER_HANDLE_OFFSET)
		handle_ids.append(base_id + 3)
		metadata[base_id + 3] = {"section": section, "kind": "waterline"}

	if centers.size() >= 2:
		var path_segments := PackedVector3Array()
		var left_segments := PackedVector3Array()
		var right_segments := PackedVector3Array()
		var arrows := PackedVector3Array()
		for i in range(centers.size() - 1):
			path_segments.append(centers[i])
			path_segments.append(centers[i + 1])
			left_segments.append(left_banks[i])
			left_segments.append(left_banks[i + 1])
			right_segments.append(right_banks[i])
			right_segments.append(right_banks[i + 1])
			var forward := (centers[i + 1] - centers[i]).normalized()
			if forward.length_squared() > 0.0001:
				var mid := (centers[i] + centers[i + 1]) * 0.5
				var lateral := Vector3(-forward.z, 0.0, forward.x)
				var arrow_base := mid - forward * 0.36
				arrows.append(arrow_base + lateral * 0.19)
				arrows.append(mid + forward * 0.2)
				arrows.append(arrow_base - lateral * 0.19)
				arrows.append(mid + forward * 0.2)
		gizmo.add_lines(_to_local(placement, path_segments), _center_material)
		gizmo.add_lines(_to_local(placement, left_segments), _bank_material)
		gizmo.add_lines(_to_local(placement, right_segments), _bank_material)
		gizmo.add_lines(_to_local(placement, arrows), _flow_material)

	var cross_sections := PackedVector3Array()
	for index in sections.size():
		var bank_positions: Array = placement.call("get_bank_positions", index)
		if bank_positions.size() == 2:
			var left_bank: Vector3 = bank_positions[0]
			var right_bank: Vector3 = bank_positions[1]
			cross_sections.append(left_bank + Vector3.UP * 0.025)
			cross_sections.append(right_bank + Vector3.UP * 0.025)
	gizmo.add_lines(_to_local(placement, cross_sections), _bank_material)
	var handles := _to_local(placement, handles_world)
	if not handles.is_empty():
		gizmo.add_handles(handles, _handle_material, handle_ids)


func _get_handle_name(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> String:
	var metadata: Dictionary = _metadata_for(gizmo, handle_id)
	var kind := String(metadata.get("kind", "handle"))
	return "%s %d" % [kind.capitalize().replace("_", " "), handle_id / 4 + 1]


func _get_handle_value(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> Variant:
	var metadata := _metadata_for(gizmo, handle_id)
	var section: Node3D = metadata.get("section")
	if section == null or not is_instance_valid(section):
		return null
	return _read_handle_value(section, String(metadata.get("kind", "")))


func _set_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool, camera: Camera3D, screen_pos: Vector2) -> void:
	var metadata := _metadata_for(gizmo, handle_id)
	var section: Node3D = metadata.get("section")
	var placement := gizmo.get_node_3d()
	if section == null or placement == null:
		return
	var kind := String(metadata.get("kind", ""))
	var origin := camera.project_ray_origin(screen_pos)
	var direction := camera.project_ray_normal(screen_pos)
	var hit: Variant
	if kind == "waterline":
		var normal := camera.global_transform.basis.z
		normal.y = 0.0
		if normal.length_squared() < 0.0001:
			normal = camera.global_transform.basis.x
			normal.y = 0.0
		if normal.length_squared() < 0.0001:
			normal = Vector3.FORWARD
		normal = normal.normalized()
		hit = Plane(normal, normal.dot(section.global_position)).intersects_ray(origin, direction)
		if hit == null:
			return
		var point: Vector3 = hit
		set_handle_value(placement, section, kind, point.y - WATER_HANDLE_OFFSET)
	else:
		hit = Plane(Vector3.UP, section.global_position.y).intersects_ray(origin, direction)
		if hit == null:
			return
		var point: Vector3 = hit
		if kind == "center":
			var current := section.global_position
			set_handle_value(placement, section, kind, Vector3(point.x, current.y, point.z))
		else:
			var index: int = placement.call("get_section_index", section)
			var bank_positions: Array = placement.call("get_bank_positions", index)
			if bank_positions.size() != 2:
				return
			var bank_point: Vector3 = bank_positions[0] if kind == "left_width" else bank_positions[1]
			var side := (bank_point - section.global_position).normalized()
			set_handle_value(placement, section, kind, maxf(0.05, (point - section.global_position).dot(side)))
	placement.update_gizmos()


func _commit_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool, restore: Variant, cancel: bool) -> void:
	var metadata := _metadata_for(gizmo, handle_id)
	var section: Node3D = metadata.get("section")
	var placement := gizmo.get_node_3d()
	if section == null or placement == null:
		return
	var kind := String(metadata.get("kind", ""))
	var current := _read_handle_value(section, kind)
	if cancel:
		set_handle_value(placement, section, kind, restore)
		return
	if current == restore or undo_redo == null:
		return
	var scene_root: Object = placement.owner if is_instance_valid(placement.owner) else placement
	undo_redo.create_action("Adjust river %s" % kind.replace("_", " "), UndoRedo.MERGE_DISABLE, scene_root)
	undo_redo.add_do_method(self, "set_handle_value", placement, section, kind, current)
	undo_redo.add_undo_method(self, "set_handle_value", placement, section, kind, restore)
	undo_redo.commit_action()


func set_handle_value(placement: Node3D, section: Node3D, kind: String, value: Variant) -> void:
	match kind:
		"center":
			section.global_position = value
		"left_width", "right_width":
			section.set(kind, float(value))
		"waterline":
			var position := section.global_position
			position.y = float(value)
			section.global_position = position
	placement.call("notify_path_changed")
	placement.update_gizmos()


func _read_handle_value(section: Node3D, kind: String) -> Variant:
	match kind:
		"center":
			return section.global_position
		"left_width", "right_width":
			return float(section.get(kind))
		"waterline":
			return section.global_position.y
	return null


func _metadata_for(gizmo: EditorNode3DGizmo, handle_id: int) -> Dictionary:
	var by_gizmo: Dictionary = _handle_metadata.get(gizmo.get_instance_id(), {})
	return by_gizmo.get(handle_id, {})


func _to_local(node: Node3D, points: PackedVector3Array) -> PackedVector3Array:
	var local_points := PackedVector3Array()
	for point in points:
		local_points.append(node.to_local(point))
	return local_points
