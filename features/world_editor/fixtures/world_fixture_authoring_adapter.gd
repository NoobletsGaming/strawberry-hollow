class_name WorldFixtureAuthoringAdapter
extends WorldAuthoringFeatureAdapter
## Translates closed fixture intents into complete chunk patches. The shared
## workspace owns authorization, readiness, commit receipts, undo and redo.

const FixtureIntent := preload("res://features/world_editor/fixtures/world_fixture_intent.gd")
const FixturePolicy := preload("res://features/world_editor/fixtures/world_fixture_policy.gd")
const PreviewMaterialColor := Color(0.20, 0.96, 0.78, 0.34)
const PlacementReference := preload("res://features/world_editor/types/world_placement_reference.gd")

const ColliderBuilder := preload("res://features/world_editor/collision/world_static_mesh_collider_builder.gd")
const AuthoredWorldCatalogScript := preload("res://features/world_loading/authored_world_catalog.gd")

var _fixture_runtime: WorldFixtureRuntime


func _init() -> void:
	super(FixtureIntent.FEATURE_KIND)


## The game binder injects the runtime already composed by AuthoredWorldRoot.
## This adapter does not create another streamer, loader, history, or route index.
func setup_runtime(runtime: WorldFixtureRuntime) -> void:
	_fixture_runtime = runtime


func route_change_set_for_posts(changed_posts: Array[WorldPlacementReference],
		before_snapshot: Dictionary, after_snapshot: Dictionary) -> Dictionary:
	if _fixture_runtime == null:
		return {"ok": false, "code": &"fixture_runtime_unavailable"}
	return _fixture_runtime.route_change_set_for_posts(changed_posts,
		before_snapshot, after_snapshot)


func route_geometry_matches(before_snapshot: Dictionary, after_snapshot: Dictionary,
		route_reference: WorldPlacementReference) -> bool:
	return _fixture_runtime != null and _fixture_runtime.route_geometry_matches(
		before_snapshot, after_snapshot, route_reference)


func build_linked_route_preview(container: Node3D, record: Dictionary,
		cell: Vector2i, snapshot: Dictionary) -> bool:
	if str(record.get("asset_id", "")) != String(FixturePolicy.BALANCE_ROPE_ASSET):
		return false
	return _build_fixture_preview(container, record, cell, snapshot)


func accepts_intent(intent: Variant) -> bool:
	return intent is FixtureIntent


func build_patch_plan(
		intent: Variant,
		snapshot: Dictionary) -> WorldAuthoringEdits.PatchPlan:
	if not intent is FixtureIntent or not _snapshot_shape_is_valid(snapshot):
		return null
	var operation := intent as WorldFixtureIntent
	if not operation.validation_code().is_empty():
		return null
	if operation.kind == WorldFixtureIntent.Kind.CREATE_BALANCE_ROPE_ROUTE:
		return _build_route_creation_plan(operation, snapshot)
	var reference := operation.placement_reference
	if reference == null or reference.level_id != StringName(str(snapshot.manifest.level_id)):
		return null
	var index := _placement_index(snapshot.chunks)
	var target: Dictionary = index.get(String(reference.placement_id), {})
	if target.is_empty() or str(target.record.get("asset_id", "")) \
			!= String(reference.expected_asset_id):
		return null
	var before_record: Dictionary = target.record
	var after_record := before_record.duplicate(true)
	match operation.kind:
		WorldFixtureIntent.Kind.BALANCE_BEAM_SETTING:
			if str(before_record.asset_id) != String(FixturePolicy.BALANCE_BEAM_ASSET):
				return null
			var overrides: Dictionary = after_record.get("overrides", {}).duplicate(true)
			overrides[String(FixturePolicy.beam_override(operation.setting))] = operation.number
			after_record["overrides"] = overrides
		WorldFixtureIntent.Kind.BRIDGE_COLLISION_MODE:
			if str(before_record.asset_id) != String(FixturePolicy.STATIC_BRIDGE_ASSET):
				return null
			var overrides: Dictionary = after_record.get("overrides", {}).duplicate(true)
			overrides["collision_mode"] = operation.collision_mode
			after_record["overrides"] = overrides
		WorldFixtureIntent.Kind.BALANCE_ROPE_ROUTE:
			if str(before_record.asset_id) != String(FixturePolicy.BALANCE_ROPE_ASSET):
				return null
			var feature_data := operation.route_feature_data()
			if feature_data.is_empty():
				return null
			after_record["feature_data"] = feature_data
		_:
			return null
	if after_record == before_record:
		return null

	var owner_cell: Vector2i = target.cell
	var old_chunk: Dictionary = snapshot.chunks[owner_cell]
	var new_chunk := old_chunk.duplicate(false)
	var placements: Array = old_chunk.get("placements", []).duplicate(true)
	var target_index := int(target.index)
	if target_index < 0 or target_index >= placements.size() \
			or str(placements[target_index].get("placement_id", "")) \
			!= String(reference.placement_id):
		return null
	placements[target_index] = after_record.duplicate(true)
	new_chunk["placements"] = placements
	var changed_chunks := {owner_cell: new_chunk}
	var after_chunks: Dictionary = snapshot.chunks.duplicate(false)
	after_chunks[owner_cell] = new_chunk
	var after_snapshot := snapshot.duplicate(false)
	after_snapshot["chunks"] = after_chunks

	var read_cells: Array[Vector2i] = []
	var bounds: Array[AABB] = []
	if operation.kind == WorldFixtureIntent.Kind.BALANCE_ROPE_ROUTE:
		if _fixture_runtime == null:
			return null
		var old_geometry := _fixture_runtime.route_geometry_for_reference(snapshot, reference)
		var new_geometry := _fixture_runtime.route_geometry_for_reference(after_snapshot, reference)
		if not old_geometry.get("ok", false) or not new_geometry.get("ok", false):
			return null
		bounds.append(old_geometry.bounds)
		bounds.append(new_geometry.bounds)
		for geometry in [old_geometry, new_geometry]:
			for dependency_cell: Vector2i in geometry.dependency_cells:
				if dependency_cell != owner_cell and not read_cells.has(dependency_cell):
					read_cells.append(dependency_cell)
	else:
		bounds.append(_placement_world_bounds(before_record, owner_cell))
		bounds.append(_placement_world_bounds(after_record, owner_cell))

	var plan := WorldAuthoringEdits.PatchPlan.new(FixtureIntent.FEATURE_KIND,
		changed_chunks, read_cells, bounds, {
			"intent_kind": operation.kind,
			"placement_id": String(reference.placement_id),
		})
	if not plan._bind_adapter(self):
		return null
	return plan


func _build_route_creation_plan(
		operation: WorldFixtureIntent,
		snapshot: Dictionary) -> WorldAuthoringEdits.PatchPlan:
	if _fixture_runtime == null:
		return null
	var level_id := StringName(str(snapshot.manifest.get("level_id", "")))
	var index := _placement_index(snapshot.chunks)
	var ordered_posts := operation.ordered_posts
	if ordered_posts.is_empty():
		return null
	var first_entry: Dictionary = index.get(String(ordered_posts[0].placement_id), {})
	if first_entry.is_empty() or str(first_entry.record.get("asset_id", "")) \
			!= String(FixturePolicy.BALANCE_ROPE_POST_ASSET):
		return null
	for post_reference in ordered_posts:
		if post_reference.level_id != level_id:
			return null
		var entry: Dictionary = index.get(String(post_reference.placement_id), {})
		if entry.is_empty() or str(entry.record.get("asset_id", "")) \
				!= String(post_reference.expected_asset_id):
			return null
	var route_id := _new_placement_id(index)
	if route_id.is_empty():
		return null
	var owner_cell: Vector2i = first_entry.cell
	var first_position: Array = first_entry.record.get("position_m", [0.0, 0.0, 0.0])
	var route_record := {
		"placement_id": route_id,
		"asset_id": String(FixturePolicy.BALANCE_ROPE_ASSET),
		"position_m": first_position.duplicate(),
		"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0,
		"overrides": {},
		"feature_data": operation.route_feature_data(),
	}
	var owner_chunk: Dictionary = snapshot.chunks[owner_cell]
	var replacement := owner_chunk.duplicate(false)
	var placements: Array = owner_chunk.get("placements", []).duplicate(true)
	placements.append(route_record)
	replacement["placements"] = placements
	var after_chunks: Dictionary = snapshot.chunks.duplicate(false)
	after_chunks[owner_cell] = replacement
	var after_snapshot := snapshot.duplicate(false)
	after_snapshot["chunks"] = after_chunks
	var route_reference := PlacementReference.new(level_id, StringName(route_id),
		FixturePolicy.BALANCE_ROPE_ASSET) as WorldPlacementReference
	var geometry := _fixture_runtime.route_geometry_for_reference(after_snapshot, route_reference)
	if not geometry.get("ok", false):
		return null
	var read_cells: Array[Vector2i] = []
	for dependency_cell: Vector2i in geometry.dependency_cells:
		if dependency_cell != owner_cell and not read_cells.has(dependency_cell):
			read_cells.append(dependency_cell)
	var bounds: Array[AABB] = []
	if geometry.bounds.size != Vector3.ZERO:
		bounds.append(geometry.bounds)
	var plan := WorldAuthoringEdits.PatchPlan.new(FixtureIntent.FEATURE_KIND,
		{owner_cell: replacement}, read_cells, bounds, {
			"intent_kind": operation.kind,
			"placement_id": route_id,
		})
	if not plan._bind_adapter(self):
		return null
	return plan


func validate_patch(
		_before_snapshot: Dictionary,
		after_snapshot: Dictionary,
		plan: WorldAuthoringEdits.PatchPlan) -> StringName:
	if plan == null or plan.feature_kind != FixtureIntent.FEATURE_KIND \
			or plan.adapter_instance_id != get_instance_id():
		return &"invalid_fixture_patch"
	if _fixture_runtime == null:
		return &"fixture_runtime_unavailable"
	return _fixture_runtime.validate_snapshot(after_snapshot)


func stage_patch(root: Node, before_snapshot: Dictionary,
		after_snapshot: Dictionary, plan: WorldAuthoringEdits.PatchPlan) -> Variant:
	if not is_instance_valid(root) or _fixture_runtime == null or plan == null:
		return false
	var container := Node3D.new()
	container.name = "WorldFixturePreviews"
	root.add_child(container)
	var before_index := _placement_index(before_snapshot.get("chunks", {}))
	var after_index := _placement_index(after_snapshot.get("chunks", {}))
	for placement_id: String in after_index:
		var candidate: Dictionary = after_index[placement_id]
		var previous: Dictionary = before_index.get(placement_id, {})
		var is_changed: bool = previous.is_empty() or previous.record != candidate.record \
			or previous.cell != candidate.cell
		var asset_id := StringName(str(candidate.record.get("asset_id", "")))
		if not is_changed and asset_id == FixturePolicy.BALANCE_ROPE_ASSET:
			var route_reference := PlacementReference.new(
				StringName(str(after_snapshot.manifest.get("level_id", ""))),
				StringName(placement_id), asset_id) as WorldPlacementReference
			is_changed = not _fixture_runtime.route_geometry_matches(
				before_snapshot, after_snapshot, route_reference)
		if not is_changed:
			continue
		if asset_id not in [FixturePolicy.BALANCE_BEAM_ASSET,
				FixturePolicy.STATIC_BRIDGE_ASSET, FixturePolicy.BALANCE_ROPE_ASSET]:
			continue
		if not _build_fixture_preview(container, candidate.record, candidate.cell,
				after_snapshot):
			container.free()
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


func _build_fixture_preview(container: Node3D, record: Dictionary,
		cell: Vector2i, snapshot: Dictionary) -> bool:
	var asset_id := str(record.get("asset_id", ""))
	var resolved := AuthoredWorldCatalogScript.resolve_asset_scenes([asset_id])
	if not bool(resolved.get("ok", false)):
		return false
	var scene := (resolved.assets.get(asset_id) as PackedScene)
	if scene == null:
		return false
	var instance := scene.instantiate() as Node3D
	if instance == null:
		return false
	if not _apply_fixture_values(instance, record):
		instance.free()
		return false
	var desired_world := _placement_world_transform(record, cell)
	instance.transform = container.global_transform.affine_inverse() * desired_world
	container.add_child(instance)
	if record.asset_id == String(FixturePolicy.BALANCE_ROPE_ASSET):
		if not _configure_route_preview(instance as BalanceRope, record,
				snapshot, container):
			return false
	_apply_preview_state(instance)
	if record.asset_id == String(FixturePolicy.STATIC_BRIDGE_ASSET) \
			and int(record.get("overrides", {}).get("collision_mode",
				FixturePolicy.CollisionMode.AUTHORED_DEFAULT)) \
			== FixturePolicy.CollisionMode.MESH_GENERATED:
		var build_result := ColliderBuilder.build(instance, container)
		if not build_result.succeeded:
			return false
		if ColliderBuilder.make_preview(build_result, container) == null:
			return false
	return true


func _apply_fixture_values(instance: Node3D, record: Dictionary) -> bool:
	var asset_id := str(record.get("asset_id", ""))
	var overrides: Dictionary = record.get("overrides", {})
	if asset_id == String(FixturePolicy.BALANCE_BEAM_ASSET):
		if overrides.has("beam_length"):
			instance.set("beam_length", float(overrides.beam_length))
		if overrides.has("beam_radius"):
			instance.set("beam_radius", float(overrides.beam_radius))
	return true


func _configure_route_preview(route: BalanceRope, record: Dictionary,
		snapshot: Dictionary, container: Node3D) -> bool:
	if route == null:
		return false
	var feature_data: Dictionary = record.get("feature_data", {})
	var ordered_posts: Array[BalanceRopePost] = []
	var index := _placement_index(snapshot.get("chunks", {}))
	var level_id := StringName(str(snapshot.get("manifest", {}).get("level_id", "")))
	var post_scenes := AuthoredWorldCatalogScript.resolve_asset_scenes([
		String(FixturePolicy.BALANCE_ROPE_POST_ASSET)])
	if not bool(post_scenes.get("ok", false)):
		return false
	var post_scene := post_scenes.assets.get(String(FixturePolicy.BALANCE_ROPE_POST_ASSET)) as PackedScene
	if post_scene == null:
		return false
	var preview_index := 0
	for reference_value: Variant in feature_data.get("ordered_refs", []):
		var reference := PlacementReference.from_wire_record(reference_value) as WorldPlacementReference
		if reference == null or reference.level_id != level_id \
				or reference.expected_asset_id != FixturePolicy.BALANCE_ROPE_POST_ASSET:
			return false
		var entry: Dictionary = index.get(String(reference.placement_id), {})
		if entry.is_empty() or str(entry.record.get("asset_id", "")) \
				!= String(reference.expected_asset_id):
			return false
		var post := post_scene.instantiate() as BalanceRopePost
		if post == null:
			return false
		post.name = "PreviewLinkedPost_%02d" % preview_index
		post.transform = container.global_transform.affine_inverse() \
			* _placement_world_transform(entry.record, entry.cell)
		container.add_child(post)
		post.visible = false
		_apply_preview_state(post)
		ordered_posts.append(post)
		preview_index += 1
	route.set_posts(ordered_posts)
	return not route.geometry.points.is_empty()


func _apply_preview_state(node: Node) -> void:
	node.process_mode = Node.PROCESS_MODE_DISABLED
	if node is CollisionObject3D:
		var collision := node as CollisionObject3D
		collision.collision_layer = 0
		collision.collision_mask = 0
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	if node is GeometryInstance3D:
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		material.albedo_color = PreviewMaterialColor
		(node as GeometryInstance3D).material_overlay = material
	for child: Node in node.get_children():
		_apply_preview_state(child)


func _release_preview_lease(lease: Variant) -> bool:
	if not lease is Dictionary:
		return false
	var container := (lease as Dictionary).get("container") as Node3D
	if not is_instance_valid(container):
		return true
	container.queue_free()
	return true


func _snapshot_shape_is_valid(snapshot: Dictionary) -> bool:
	return snapshot.get("manifest", {}) is Dictionary \
		and snapshot.get("chunks", {}) is Dictionary \
		and not snapshot.get("chunks", {}).is_empty()


func _new_placement_id(existing: Dictionary) -> String:
	var crypto := Crypto.new()
	for _attempt in 8:
		var bytes := crypto.generate_random_bytes(16)
		if bytes.size() != 16:
			return ""
		bytes[6] = (bytes[6] & 0x0f) | 0x40
		bytes[8] = (bytes[8] & 0x3f) | 0x80
		var hex := bytes.hex_encode()
		var candidate := "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4),
			hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]
		if not existing.has(candidate):
			return candidate
	return ""


func _placement_index(chunks: Dictionary) -> Dictionary:
	var indexed: Dictionary = {}
	for cell_value: Variant in chunks.keys():
		if not cell_value is Vector2i:
			continue
		var cell: Vector2i = cell_value
		var chunk: Dictionary = chunks[cell]
		for index in chunk.get("placements", []).size():
			var record: Dictionary = chunk.placements[index]
			var placement_id := str(record.get("placement_id", ""))
			if placement_id.is_empty() or indexed.has(placement_id):
				return {}
			indexed[placement_id] = {"cell": cell, "record": record, "index": index}
	return indexed


func _placement_world_bounds(record: Dictionary, cell: Vector2i) -> AABB:
	var local := AuthoredWorldCatalogScript.footprint_local_bounds(record)
	if local.size.x < 0.0 or local.size.y < 0.0 or local.size.z < 0.0:
		return AABB()
	var transform := _placement_world_transform(record, cell)
	var first := transform * local.position
	var minimum := first
	var maximum := first
	for x in [local.position.x, local.end.x]:
		for y in [local.position.y, local.end.y]:
			for z in [local.position.z, local.end.z]:
				var point := transform * Vector3(float(x), float(y), float(z))
				minimum = minimum.min(point)
				maximum = maximum.max(point)
	return AABB(minimum, maximum - minimum)


func _placement_world_transform(record: Dictionary, cell: Vector2i) -> Transform3D:
	var position: Array = record.get("position_m", [0.0, 0.0, 0.0])
	var quaternion: Array = record.get("rotation_xyzw", [0.0, 0.0, 0.0, 1.0])
	var rotation := Quaternion(float(quaternion[0]), float(quaternion[1]),
		float(quaternion[2]), float(quaternion[3])).normalized()
	var scale := float(record.get("scale", 1.0))
	return Transform3D(Basis(rotation).scaled(Vector3.ONE * scale), Vector3(
		float(cell.x) * 64.0 + float(position[0]), float(position[1]),
		float(cell.y) * 64.0 + float(position[2])))
