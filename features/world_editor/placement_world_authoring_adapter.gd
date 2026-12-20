class_name PlacementWorldAuthoringAdapter
extends WorldAuthoringFeatureAdapter

## Translates portable placement intents into complete chunk patches. The
## shared workspace still owns readiness, authority, receipts and history.

const OperationScript := preload("res://addons/sh_placement/types/sh_placement_operation.gd")
const TransformScript := preload("res://addons/sh_placement/scripts/sh_placement_transform.gd")
const PreviewScript := preload("res://addons/sh_placement/scripts/sh_placement_preview.gd")
const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")
const FixturePolicy := preload("res://features/world_editor/fixtures/world_fixture_policy.gd")
const PlacementReference := preload("res://features/world_editor/types/world_placement_reference.gd")
const CELL_SIZE_M := 64.0
const FOOTPRINT_CELL_LIMIT := 64

var _fixture_adapter: WorldFixtureAuthoringAdapter


func _init() -> void:
	super(&"placement")


func setup_fixture_adapter(adapter: WorldFixtureAuthoringAdapter) -> void:
	_fixture_adapter = adapter


func accepts_intent(intent: Variant) -> bool:
	return intent is OperationScript


func build_patch_plan(
	intent: Variant,
	snapshot: Dictionary
) -> WorldAuthoringEdits.PatchPlan:
	if not intent is OperationScript or not _snapshot_shape_is_valid(snapshot):
		return null
	var operation := intent as ShPlacementOperation
	var chunks: Dictionary = snapshot.chunks
	var index := _placement_index(chunks)
	var removals: Dictionary = {}
	var additions: Array[Dictionary] = []
	var reads: Dictionary = {}
	var bounds: Array[AABB] = []
	match operation.kind:
		ShPlacementOperation.Kind.PLACE:
			var placed := _new_placement(operation)
			if placed.is_empty():
				return null
			additions.append(placed)
			_add_footprint_reads(placed.record, placed.cell, chunks, reads)
			bounds.append(_world_bounds(placed))
		ShPlacementOperation.Kind.TRANSFORM:
			var selected := _selected_placements(operation.placement_ids, index)
			if selected.is_empty():
				return null
			for entry: Dictionary in selected:
				var original: Dictionary = entry.record
				var cell: Vector2i = entry.cell
				var changed := _transform_placement(original, cell, operation)
				if changed.is_empty():
					return null
				_mark_removal(removals, cell, str(original.placement_id))
				additions.append(changed)
				_add_footprint_reads(original, cell, chunks, reads)
				_add_footprint_reads(changed.record, changed.cell, chunks, reads)
				bounds.append(_world_bounds({"cell": cell, "record": original}))
				bounds.append(_world_bounds(changed))
		ShPlacementOperation.Kind.DELETE:
			var selected := _selected_placements(operation.placement_ids, index)
			if selected.is_empty():
				return null
			for entry: Dictionary in selected:
				_mark_removal(removals, entry.cell, str(entry.record.placement_id))
				_add_footprint_reads(entry.record, entry.cell, chunks, reads)
				bounds.append(_world_bounds(entry))
		ShPlacementOperation.Kind.DUPLICATE:
			var selected := _selected_placements(operation.placement_ids, index)
			if selected.is_empty():
				return null
			for entry: Dictionary in selected:
				var duplicate: Dictionary = entry.record.duplicate(true)
				duplicate["placement_id"] = _new_uuid()
				var source_world := _world_position(entry.cell, entry.record)
				var target_world := source_world + operation.translation
				if not target_world.is_finite():
					return null
				if _has_snap_step(operation.snap_step):
					target_world = TransformScript.snap_position(target_world,
						operation.snap_step)
				var converted := _set_world_position(duplicate, target_world)
				if converted.is_empty():
					return null
				additions.append(converted)
				_add_footprint_reads(converted.record, converted.cell, chunks, reads)
				bounds.append(_world_bounds(converted))
		ShPlacementOperation.Kind.ALIGN, ShPlacementOperation.Kind.SPACE:
			var selected := _selected_placements(operation.placement_ids, index)
			if selected.size() < (3 if operation.kind == ShPlacementOperation.Kind.SPACE else 2) \
					or operation.axis < 0 or operation.axis > 2:
				return null
			var transforms: Array[Transform3D] = []
			for entry: Dictionary in selected:
				transforms.append(Transform3D(Basis.IDENTITY,
					_world_position(entry.cell, entry.record)))
			var target_transforms := TransformScript.align_group(transforms,
				operation.axis, operation.alignment) if operation.kind == ShPlacementOperation.Kind.ALIGN \
				else TransformScript.space_group(transforms, operation.axis)
			for position_index in selected.size():
				var entry: Dictionary = selected[position_index]
				var original: Dictionary = entry.record
				var cell: Vector2i = entry.cell
				var changed := _set_world_position(original, target_transforms[position_index].origin)
				if changed.is_empty():
					return null
				_mark_removal(removals, cell, str(original.placement_id))
				additions.append(changed)
				_add_footprint_reads(original, cell, chunks, reads)
				_add_footprint_reads(changed.record, changed.cell, chunks, reads)
				bounds.append(_world_bounds({"cell": cell, "record": original}))
				bounds.append(_world_bounds(changed))
		_:
			return null
	return _patch_plan(snapshot, index, removals, additions, reads, bounds,
		operation.kind)


func validate_patch(
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan
) -> StringName:
	if plan == null or plan.feature_kind != &"placement" \
			or not _snapshot_shape_is_valid(after_snapshot):
		return &"invalid_placement_patch"
	if _grass_records(before_snapshot) != _grass_records(after_snapshot):
		return &"grass_requires_foliage_brush"
	var manifest: Dictionary = after_snapshot.manifest
	var seen_ids: Dictionary = {}
	for cell_value: Variant in after_snapshot.chunks.keys():
		if not cell_value is Vector2i:
			return &"invalid_placement_cell"
		var cell: Vector2i = cell_value
		var chunk: Variant = after_snapshot.chunks[cell]
		if not chunk is Dictionary or not chunk.get("placements", null) is Array:
			return &"invalid_placement_chunk"
		for placement_value: Variant in chunk.placements:
			if not placement_value is Dictionary:
				return &"invalid_placement_record"
			var placement: Dictionary = placement_value
			var placement_id := str(placement.get("placement_id", ""))
			var asset_id := str(placement.get("asset_id", ""))
			if not WorldFormat.is_canonical_uuid(placement_id) or seen_ids.has(placement_id):
				return &"invalid_placement_identity"
			seen_ids[placement_id] = true
			var definition := AuthoredWorldCatalog.asset_definition(asset_id)
			if definition.is_empty():
				return &"asset_not_registered"
			if not _placement_transform_is_valid(placement, cell, definition):
				return &"invalid_placement_transform"
			var footprint := AuthoredWorldCatalog.footprint_local_bounds(placement)
			if not _valid_bounds(footprint):
				return &"asset_footprint_unavailable"
			var covered := _covered_cells(placement, cell)
			if covered.is_empty() or covered.size() > FOOTPRINT_CELL_LIMIT:
				return &"placement_footprint_too_large"
			for covered_cell: Vector2i in covered:
				if not after_snapshot.chunks.has(covered_cell) \
						or not _cell_is_in_scope(covered_cell, manifest):
					return &"placement_outside_world"
	return &""


func stage_patch(
	root: Node,
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan
) -> Variant:
	if not is_instance_valid(root) or plan == null:
		return false
	var container := Node3D.new()
	container.name = "DesignerPlacementPreviews"
	root.add_child(container)
	var before_index := _placement_index(before_snapshot.get("chunks", {}))
	var after_index := _placement_index(after_snapshot.get("chunks", {}))
	var level_id := StringName(str(after_snapshot.get("manifest", {}).get("level_id", "")))
	for placement_id: String in after_index:
		var candidate: Dictionary = after_index[placement_id]
		var previous: Dictionary = before_index.get(placement_id, {})
		var asset_id := str(candidate.record.get("asset_id", ""))
		var route_geometry_changed := false
		var route_reference: WorldPlacementReference
		if asset_id == String(FixturePolicy.BALANCE_ROPE_ASSET):
			route_reference = PlacementReference.new(level_id,
				StringName(placement_id), FixturePolicy.BALANCE_ROPE_ASSET) \
				as WorldPlacementReference
			if _fixture_adapter == null or route_reference == null:
				container.queue_free()
				return false
			route_geometry_changed = not _fixture_adapter.route_geometry_matches(
				before_snapshot, after_snapshot, route_reference)
		if not previous.is_empty() and previous.record == candidate.record \
				and previous.cell == candidate.cell and not route_geometry_changed:
			continue
		if asset_id == String(FixturePolicy.BALANCE_ROPE_ASSET):
			if not _fixture_adapter.build_linked_route_preview(container,
					candidate.record, candidate.cell, after_snapshot):
				container.queue_free()
				return false
			continue
		var loaded := AuthoredWorldCatalog.resolve_asset_scenes([asset_id])
		if not bool(loaded.get("ok", false)):
			container.queue_free()
			return false
		var scene := loaded.assets.get(asset_id) as PackedScene
		if scene == null:
			container.queue_free()
			return false
		var preview := PreviewScript.new() as ShPlacementPreview
		container.add_child(preview)
		if not preview.show_scene(scene, _world_transform(candidate.cell, candidate.record)):
			container.queue_free()
			return false
	return {"container": container, "committed": false}


func commit_patch(_root: Node, lease: Variant) -> bool:
	if not lease is Dictionary:
		return false
	var container := (lease as Dictionary).get("container") as Node3D
	if not is_instance_valid(container):
		return false
	lease["committed"] = true
	return true


func rollback_patch(_root: Node, lease: Variant) -> bool:
	return _release_preview_lease(lease)


func finalize_patch(_root: Node, lease: Variant) -> void:
	_release_preview_lease(lease)


func _release_preview_lease(lease: Variant) -> bool:
	if not lease is Dictionary:
		return false
	var container := (lease as Dictionary).get("container") as Node3D
	if not is_instance_valid(container):
		return true
	container.queue_free()
	return true


func _patch_plan(snapshot: Dictionary, placement_index: Dictionary,
		removals: Dictionary, additions: Array[Dictionary], reads: Dictionary,
		bounds: Array[AABB], kind: int) -> WorldAuthoringEdits.PatchPlan:
	var chunks: Dictionary = snapshot.get("chunks", {})
	var changed_cells: Dictionary = {}
	for cell_value: Variant in removals.keys():
		changed_cells[cell_value] = true
	for entry: Dictionary in additions:
		changed_cells[entry.cell] = true
	if changed_cells.is_empty():
		return null
	var replacements: Dictionary = {}
	for cell_value: Variant in changed_cells.keys():
		var cell: Vector2i = cell_value
		if not chunks.has(cell):
			return null
		var chunk: Dictionary = chunks[cell].duplicate(false)
		var placements: Array = chunks[cell].get("placements", []).duplicate(true)
		var remove_ids: Dictionary = removals.get(cell, {})
		if not remove_ids.is_empty():
			for index in range(placements.size() - 1, -1, -1):
				var item: Dictionary = placements[index]
				if remove_ids.has(str(item.get("placement_id", ""))):
					placements.remove_at(index)
		for entry: Dictionary in additions:
			if entry.cell == cell:
				placements.append(entry.record.duplicate(true))
		chunk["placements"] = placements
		replacements[cell] = chunk
	var changed_posts: Array[WorldPlacementReference] = []
	var level_id := StringName(str(snapshot.get("manifest", {}).get("level_id", "")))
	for remove_cell: Variant in removals:
		var remove_ids: Dictionary = removals[remove_cell]
		for placement_id_value: Variant in remove_ids.keys():
			var placement_id := str(placement_id_value)
			var original: Dictionary = placement_index.get(placement_id, {})
			if original.is_empty() or str(original.record.get("asset_id", "")) \
					!= String(FixturePolicy.BALANCE_ROPE_POST_ASSET):
				continue
			var post_reference := PlacementReference.new(level_id,
				StringName(placement_id), FixturePolicy.BALANCE_ROPE_POST_ASSET) \
				as WorldPlacementReference
			if post_reference == null or not post_reference.is_valid():
				return null
			changed_posts.append(post_reference)
	var route_read_cells: Array[Vector2i] = []
	if not changed_posts.is_empty():
		if _fixture_adapter == null:
			return null
		var preview_chunks: Dictionary = chunks.duplicate(false)
		for cell_value: Variant in replacements.keys():
			preview_chunks[cell_value] = replacements[cell_value]
		var after_snapshot := snapshot.duplicate(false)
		after_snapshot["chunks"] = preview_chunks
		var route_changes := _fixture_adapter.route_change_set_for_posts(
			changed_posts, snapshot, after_snapshot)
		if not route_changes.get("ok", false):
			return null
		for route_change: Dictionary in route_changes.get("routes", []):
			if not _apply_route_change(chunks, replacements, route_change):
				return null
		for cell: Vector2i in route_changes.get("changed_cells", []):
			changed_cells[cell] = true
		route_read_cells.assign(route_changes.get("read_cells", []))
		bounds.append_array(route_changes.get("bounds", []))
		for cell_value: Variant in replacements.keys():
			changed_cells[cell_value] = true
	var read_cells: Array[Vector2i] = []
	for cell_value: Variant in reads.keys():
		var cell: Vector2i = cell_value
		if not changed_cells.has(cell):
			read_cells.append(cell)
	for cell: Vector2i in route_read_cells:
		if not changed_cells.has(cell) and not read_cells.has(cell):
			read_cells.append(cell)
	return WorldAuthoringEdits.PatchPlan.new(&"placement", replacements,
		read_cells, bounds, {"operation_kind": kind})


func _apply_route_change(chunks: Dictionary, replacements: Dictionary,
		route_change: Dictionary) -> bool:
	var before_cell: Variant = route_change.get("before_cell")
	var after_cell: Variant = route_change.get("after_cell")
	var before_record: Dictionary = route_change.get("before_record", {})
	var after_record: Dictionary = route_change.get("after_record", {})
	var route_id := str(before_record.get("placement_id", ""))
	if not before_cell is Vector2i or route_id.is_empty() \
			or not chunks.has(before_cell):
		return false
	var cells: Array[Vector2i] = [before_cell]
	if not after_record.is_empty():
		if not after_cell is Vector2i or not chunks.has(after_cell):
			return false
		if not cells.has(after_cell):
			cells.append(after_cell)
	for cell in cells:
		var source: Dictionary = replacements.get(cell, chunks[cell])
		var chunk := source.duplicate(false)
		var placements: Array = source.get("placements", []).duplicate(true)
		if cell == before_cell:
			var route_index := -1
			for index in placements.size():
				if str(placements[index].get("placement_id", "")) == route_id:
					route_index = index
					break
			if route_index < 0:
				return false
			if cell == after_cell and not after_record.is_empty():
				placements[route_index] = after_record.duplicate(true)
			else:
				placements.remove_at(route_index)
		if cell == after_cell and cell != before_cell and not after_record.is_empty():
			placements.append(after_record.duplicate(true))
		chunk["placements"] = placements
		replacements[cell] = chunk
	return true


func _new_placement(operation: ShPlacementOperation) -> Dictionary:
	var asset_id := str(operation.asset_id)
	if AuthoredWorldCatalog.is_grass_patch(asset_id):
		return {}
	var definition := AuthoredWorldCatalog.asset_definition(asset_id)
	if definition.is_empty():
		return {}
	var percent := operation.scale_percent
	var scale := percent * 0.01 if operation.changes_scale else 1.0
	if not is_finite(scale) or scale < float(definition.scale_min) \
			or scale > float(definition.scale_max):
		return {}
	var position := operation.world_position
	if not position.is_finite():
		return {}
	if _has_snap_step(operation.snap_step):
		position = TransformScript.snap_position(position, operation.snap_step)
	var rotation := operation.rotation.normalized() if operation.changes_rotation \
		else Quaternion.IDENTITY
	var record := {
		"placement_id": _new_uuid(),
		"asset_id": asset_id,
		"position_m": [position.x, position.y, position.z],
		"rotation_xyzw": [rotation.x, rotation.y, rotation.z, rotation.w],
		"scale": scale,
		"overrides": {},
	}
	var local_bounds := AuthoredWorldCatalog.footprint_local_bounds(record)
	if not _valid_bounds(local_bounds):
		return {}
	if _is_terrain_attached_asset(asset_id):
		position.y -= _minimum_transformed_y(local_bounds, rotation, scale)
	return _set_world_position(record, position)


func _transform_placement(record: Dictionary, cell: Vector2i,
		operation: ShPlacementOperation) -> Dictionary:
	var changed := record.duplicate(true)
	var old_rotation := _rotation_of(record)
	var old_scale := float(record.get("scale", 1.0))
	var new_rotation := TransformScript.rotate_y(old_rotation,
		operation.rotation_degrees) if operation.changes_rotation else old_rotation
	var new_scale := operation.scale_percent * 0.01 if operation.changes_scale else old_scale
	var definition := AuthoredWorldCatalog.asset_definition(str(record.get("asset_id", "")))
	if definition.is_empty() or not is_finite(new_scale) \
			or new_scale < float(definition.scale_min) or new_scale > float(definition.scale_max):
		return {}
	var position := _world_position(cell, record) + operation.translation
	if not position.is_finite():
		return {}
	var bounds := AuthoredWorldCatalog.footprint_local_bounds(record)
	if not _valid_bounds(bounds):
		return {}
	if _is_terrain_attached_asset(str(record.get("asset_id", ""))):
		position.y += _minimum_transformed_y(bounds, old_rotation, old_scale) \
			- _minimum_transformed_y(bounds, new_rotation, new_scale)
	if _has_snap_step(operation.snap_step):
		position = TransformScript.snap_position(position, operation.snap_step)
	changed["scale"] = new_scale
	changed["rotation_xyzw"] = [new_rotation.x, new_rotation.y,
		new_rotation.z, new_rotation.w]
	return _set_world_position(changed, position)


func _set_world_position(record: Dictionary, world_position: Vector3) -> Dictionary:
	if not world_position.is_finite():
		return {}
	var cell := WorldFormat.cell_for_position(world_position)
	var local_position := WorldFormat.local_for_position(world_position)
	if not local_position.is_finite() or local_position.x < 0.0 \
			or local_position.x >= CELL_SIZE_M or local_position.z < 0.0 \
			or local_position.z >= CELL_SIZE_M:
		return {}
	var result := record.duplicate(true)
	result["position_m"] = [local_position.x, local_position.y, local_position.z]
	return {"cell": cell, "record": result}


func _selected_placements(ids: Array[StringName], index: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen: Dictionary = {}
	for placement_id: StringName in ids:
		if placement_id.is_empty() or seen.has(String(placement_id)):
			continue
		seen[String(placement_id)] = true
		var entry: Variant = index.get(String(placement_id))
		if not entry is Dictionary:
			return []
		if AuthoredWorldCatalog.is_grass_patch(str(entry.record.get("asset_id", ""))):
			return []
		result.append(entry)
	return result


func _grass_records(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for cell: Variant in snapshot.get("chunks", {}):
		var chunk: Dictionary = snapshot.chunks[cell]
		for record: Dictionary in chunk.get("placements", []):
			if AuthoredWorldCatalog.is_grass_patch(str(record.get("asset_id", ""))):
				result[str(record.get("placement_id", ""))] = [cell, record]
	return result


func _placement_index(chunks: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for cell_value: Variant in chunks.keys():
		if not cell_value is Vector2i:
			continue
		var cell: Vector2i = cell_value
		var chunk: Dictionary = chunks[cell]
		for record: Dictionary in chunk.get("placements", []):
			result[str(record.get("placement_id", ""))] = {
				"cell": cell,
				"record": record,
			}
	return result


func _mark_removal(removals: Dictionary, cell: Vector2i, placement_id: String) -> void:
	var ids: Dictionary = removals.get(cell, {})
	ids[placement_id] = true
	removals[cell] = ids


func _world_position(cell: Vector2i, record: Dictionary) -> Vector3:
	var values: Array = record.get("position_m", [])
	if values.size() != 3:
		return Vector3(INF, INF, INF)
	var local_position := Vector3(float(values[0]), float(values[1]), float(values[2]))
	return WorldFormat.world_for_position(cell, local_position)


func _world_transform(cell: Vector2i, record: Dictionary) -> Transform3D:
	var rotation := _rotation_of(record)
	var scale := float(record.get("scale", 1.0))
	return Transform3D(Basis(rotation).scaled(Vector3.ONE * scale),
		_world_position(cell, record))


func _rotation_of(record: Dictionary) -> Quaternion:
	var values: Array = record.get("rotation_xyzw", [])
	if values.size() != 4:
		return Quaternion.IDENTITY
	return Quaternion(float(values[0]), float(values[1]),
		float(values[2]), float(values[3])).normalized()


func _minimum_transformed_y(bounds: AABB, rotation: Quaternion, scale: float) -> float:
	var minimum := INF
	var basis := Basis(rotation).scaled(Vector3.ONE * scale)
	for x_index in 2:
		for y_index in 2:
			for z_index in 2:
				var corner := Vector3(
					bounds.position.x if x_index == 0 else bounds.end.x,
					bounds.position.y if y_index == 0 else bounds.end.y,
					bounds.position.z if z_index == 0 else bounds.end.z
				)
				minimum = minf(minimum, (basis * corner).y)
	return minimum


func _is_terrain_attached_asset(asset_id: String) -> bool:
	return AuthoredWorldCatalog.is_terrain_attached_asset(asset_id)


func _world_bounds(entry: Dictionary) -> AABB:
	var record: Dictionary = entry.record if entry.has("record") else entry
	var cell: Vector2i = entry.cell if entry.has("cell") else \
		WorldFormat.cell_for_position(_world_position(Vector2i.ZERO, record))
	var local_bounds := AuthoredWorldCatalog.footprint_local_bounds(record)
	if not _valid_bounds(local_bounds):
		return AABB()
	var position := _world_position(cell, record)
	var basis := Basis(_rotation_of(record)).scaled(Vector3.ONE * float(record.scale))
	var minimum := Vector3(INF, INF, INF)
	var maximum := Vector3(-INF, -INF, -INF)
	for x_index in 2:
		for y_index in 2:
			for z_index in 2:
				var corner := Vector3(
					local_bounds.position.x if x_index == 0 else local_bounds.end.x,
					local_bounds.position.y if y_index == 0 else local_bounds.end.y,
					local_bounds.position.z if z_index == 0 else local_bounds.end.z
				)
				var world_corner := position + basis * corner
				minimum = minimum.min(world_corner)
				maximum = maximum.max(world_corner)
	return AABB(minimum, maximum - minimum)


func _covered_cells(record: Dictionary, cell: Vector2i) -> Array[Vector2i]:
	var bounds := _world_bounds({"cell": cell, "record": record})
	if bounds.size.x <= 0.0 or bounds.size.z <= 0.0:
		return []
	var start := WorldFormat.cell_for_position(Vector3(bounds.position.x, 0.0, bounds.position.z))
	var safe_end_x := bounds.end.x - 0.0001
	var safe_end_z := bounds.end.z - 0.0001
	var finish := WorldFormat.cell_for_position(Vector3(safe_end_x, 0.0, safe_end_z))
	var result: Array[Vector2i] = []
	for x in range(start.x, finish.x + 1):
		for z in range(start.y, finish.y + 1):
			result.append(Vector2i(x, z))
	return result


func _add_footprint_reads(record: Dictionary, owner_cell: Vector2i,
		chunks: Dictionary, reads: Dictionary) -> void:
	for cell: Vector2i in _covered_cells(record, owner_cell):
		if chunks.has(cell):
			reads[cell] = true


func _placement_transform_is_valid(record: Dictionary, cell: Vector2i,
		definition: Dictionary) -> bool:
	var position: Variant = record.get("position_m", null)
	var rotation: Variant = record.get("rotation_xyzw", null)
	var scale: Variant = record.get("scale", null)
	var overrides: Variant = record.get("overrides", null)
	if not position is Array or position.size() != 3 or not rotation is Array \
			or rotation.size() != 4 or not (scale is float or scale is int) \
			or not overrides is Dictionary:
		return false
	var local_position := Vector3(float(position[0]), float(position[1]), float(position[2]))
	if not local_position.is_finite() or local_position.x < 0.0 \
			or local_position.x >= CELL_SIZE_M or local_position.z < 0.0 \
			or local_position.z >= CELL_SIZE_M:
		return false
	if WorldFormat.cell_for_position(WorldFormat.world_for_position(cell, local_position)) != cell:
		return false
	var quaternion := Quaternion(float(rotation[0]), float(rotation[1]),
		float(rotation[2]), float(rotation[3]))
	if not quaternion.is_finite() or absf(quaternion.length_squared() - 1.0) > 0.0001:
		return false
	var current_scale := float(scale)
	if not is_finite(current_scale) or current_scale < float(definition.scale_min) \
			or current_scale > float(definition.scale_max):
		return false
	for override_name: String in overrides:
		if not definition.overrides.has(override_name):
			return false
		var value: Variant = overrides[override_name]
		var rule: Dictionary = definition.overrides[override_name]
		if not (value is float or value is int) or not is_finite(float(value)) \
				or float(value) < float(rule.min) or float(value) > float(rule.max):
			return false
	return true


func _cell_is_in_scope(cell: Vector2i, manifest: Dictionary) -> bool:
	var bounds: Dictionary = manifest.get("bounds_cells", {})
	var minimum: Array = bounds.get("min", [])
	var maximum: Array = bounds.get("max", [])
	return minimum.size() == 2 and maximum.size() == 2 \
		and cell.x >= int(minimum[0]) and cell.y >= int(minimum[1]) \
		and cell.x <= int(maximum[0]) and cell.y <= int(maximum[1])


func _snapshot_shape_is_valid(snapshot: Dictionary) -> bool:
	return snapshot.get("manifest", null) is Dictionary \
		and snapshot.get("chunks", null) is Dictionary \
		and not snapshot.chunks.is_empty()


func _valid_bounds(bounds: AABB) -> bool:
	return bounds.position.is_finite() and bounds.size.is_finite() \
		and bounds.size.x > 0.0 and bounds.size.y > 0.0 and bounds.size.z > 0.0


func _has_snap_step(step: Vector3) -> bool:
	return step.x > 0.0 or step.y > 0.0 or step.z > 0.0


func _new_uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	if bytes.size() != 16:
		return ""
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4),
		hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]
