class_name WorldFixtureRuntime
extends Node
## Game-owned runtime adapters for the reusable fixtures available in
## Designer Mode. Durable placement data remains with the authored snapshot;
## this node owns only generated collision, weak scene-view indexes, and
## derived route bindings. Route residency follows the bounded normal interest
## window and never pins streamed chunk owners.

const CELL_SIZE_M := 64.0
const MAX_ROUTE_LENGTH_M := 48.0
const MAX_ROUTE_SPAN_M := 24.0
const MAX_ROUTE_OWNER_RADIUS_M := 48.0
const BOUNDS_PADDING_M := 0.18

const FixturePolicy := preload("res://features/world_editor/fixtures/world_fixture_policy.gd")
const ColliderBuilder := preload("res://features/world_editor/collision/world_static_mesh_collider_builder.gd")
const PlacementIndex := preload("res://features/world_editor/links/world_placement_reference_index.gd")
const RouteBinding := preload("res://features/world_editor/links/world_balance_rope_route_binding.gd")
const PlacementReference := preload("res://features/world_editor/types/world_placement_reference.gd")
const BalanceRopePathScript := preload("res://features/stations/balance_rope/scripts/balance_rope_path.gd")

var last_error: StringName = &""
var last_error_detail := ""

var _level_id: StringName = &""
var _collision_layer := 1
var _index: WorldPlacementReferenceIndex
var _streamer: WorldChunkStreamer
var _records_by_key: Dictionary = {}
var _bindings_by_key: Dictionary = {}
var _streamer_connected := false


## Build the durable route index before the initial placement cells are staged.
## This validates cross-cell dependencies and bounds route geometry before a
## world can publish any generated rope collision.
func configure_world(root_node: Node3D, snapshot: Dictionary,
		collision_layer: int) -> StringName:
	close()
	if not is_instance_valid(root_node) or collision_layer <= 0:
		return _fail(&"invalid_runtime_context", "A world root and positive host collision layer are required.")
	var manifest: Dictionary = snapshot.get("manifest", {})
	var level_id := StringName(str(manifest.get("level_id", "")))
	if level_id.is_empty() or not snapshot.get("chunks", {}) is Dictionary:
		return _fail(&"invalid_snapshot", "Fixture runtime setup requires a validated level snapshot.")
	_level_id = level_id
	_collision_layer = collision_layer
	_index = PlacementIndex.new() as WorldPlacementReferenceIndex
	_index.name = "PlacementReferenceIndex"
	add_child(_index)
	var error := _index_snapshot_records(snapshot)
	if error != &"":
		close()
		return error
	return &""


## Attaches to the root's existing streamer. Route endpoints remain inside the
## normal interest window while a runner approaches the bounded route.
func bind_streamer(value: WorldChunkStreamer) -> bool:
	if not is_instance_valid(value) or _index == null:
		return false
	_disconnect_streamer()
	_streamer = value
	_streamer.chunk_activated.connect(_on_chunk_activated)
	_streamer.chunk_retiring.connect(_on_chunk_retiring)
	_streamer_connected = true
	return true


## Called for each detached placement before the chunk factory returns. Mesh
## collision is fully built here so an invalid transform/mesh rejects staging
## before the authored edit can commit.
func build_placement_runtime(root_node: Node3D, cell: Vector2i,
		placement: Dictionary, instance: Node3D,
		prepared_chunk_world_transform: Transform3D) -> bool:
	if not is_instance_valid(root_node) or not is_instance_valid(instance):
		return _fail_bool(&"invalid_placement_view", "A staged fixture needs a live node and root.")
	var asset_id := StringName(str(placement.get("asset_id", "")))
	var overrides: Dictionary = placement.get("overrides", {})
	if asset_id == FixturePolicy.BALANCE_BEAM_ASSET:
		if overrides.has("beam_length"):
			instance.set("beam_length", float(overrides.beam_length))
		if overrides.has("beam_radius"):
			instance.set("beam_radius", float(overrides.beam_radius))
		return true
	if asset_id != FixturePolicy.STATIC_BRIDGE_ASSET:
		return true

	var mode := int(overrides.get("collision_mode", FixturePolicy.CollisionMode.AUTHORED_DEFAULT))
	if mode == FixturePolicy.CollisionMode.AUTHORED_DEFAULT:
		return true
	if mode == FixturePolicy.CollisionMode.DISABLED:
		_disable_instance_collision(instance)
		return true
	if mode != FixturePolicy.CollisionMode.MESH_GENERATED:
		return _fail_bool(&"invalid_collision_mode", "The bridge collision mode is outside the trusted numeric whitelist.")
	var collision_parent := instance.get_parent() as Node3D
	if collision_parent == null:
		return _fail_bool(&"missing_collision_parent", "The staged bridge must share its detached chunk ancestor before collision preflight.")
	var build_result := ColliderBuilder.build(instance, collision_parent,
		Callable(), prepared_chunk_world_transform)
	if not build_result.succeeded:
		return _fail_bool(build_result.code, build_result.detail)
	var body := ColliderBuilder.make_body(build_result, _collision_layer)
	if body == null:
		return _fail_bool(&"collision_build_failed", "The bridge mesh did not produce a static collision body.")
	collision_parent.add_child(body)
	return true


## Refresh all durable records and currently loaded weak views after a shared
## handoff publishes. `loaded_chunks` is a cell-to-detached-or-attached chunk
## map supplied by AuthoredWorldRoot; the streamer's lifecycle signals cover
## subsequent loads and retirements.
func synchronize_snapshot(snapshot: Dictionary, loaded_chunks: Dictionary) -> bool:
	if _index == null or _level_id.is_empty():
		return false
	_close_bindings(true)
	_index.clear_level(_level_id)
	_records_by_key.clear()
	var error := _index_snapshot_records(snapshot)
	if error != &"":
		last_error = error
		return false
	for cell: Vector2i in _sorted_cells(loaded_chunks.keys()):
		var chunk: Node3D = loaded_chunks.get(cell) as Node3D
		if is_instance_valid(chunk) and not _register_chunk_views(cell, chunk):
			return false
	for cell: Vector2i in _sorted_cells(loaded_chunks.keys()):
		var chunk: Node3D = loaded_chunks.get(cell) as Node3D
		if is_instance_valid(chunk) and not _bind_chunk_routes(cell, chunk):
			return false
	return true


## Validate data-only route replacements before a shared patch starts staging
## detached chunk views.
func validate_snapshot(snapshot: Dictionary) -> StringName:
	var manifest: Dictionary = snapshot.get("manifest", {})
	if StringName(str(manifest.get("level_id", ""))) != _level_id:
		return &"wrong_level"
	var records := _records_from_snapshot(snapshot)
	for entry: Dictionary in records.values():
		var placement: Dictionary = entry.record
		if str(placement.get("asset_id", "")) != String(FixturePolicy.BALANCE_ROPE_ASSET):
			continue
		var feature_data: Dictionary = placement.get("feature_data", {})
		if feature_data.get("kind", "") != String(FixturePolicy.BALANCE_ROPE_ROUTE_KIND):
			return &"invalid_rope_route"
		var ordered_posts: Array[WorldPlacementReference] = []
		for reference_value: Variant in feature_data.get("ordered_refs", []):
			var reference := PlacementReference.from_wire_record(reference_value) as WorldPlacementReference
			if reference == null or reference.level_id != _level_id \
					or reference.expected_asset_id != FixturePolicy.BALANCE_ROPE_POST_ASSET:
				return &"invalid_rope_reference"
			ordered_posts.append(reference)
		var geometry := _route_geometry_from_records(entry, ordered_posts, records)
		if not geometry.ok:
			return StringName(str(geometry.code))
	return &""


## Terrain or placement adapters use this to add route-owner rebuild cells and
## route bounds to the same shared patch plan as their changed post records.
## Endpoint cells remain read-only unless the caller already changes them.
func route_change_set_for_posts(changed_posts: Array[WorldPlacementReference],
		before_snapshot: Dictionary, after_snapshot: Dictionary) -> Dictionary:
	if _index == null:
		return {"ok": false, "code": &"runtime_unavailable"}
	var affected := _index.routes_for_posts(changed_posts)
	var before_records := _records_from_snapshot(before_snapshot)
	var after_records := _records_from_snapshot(after_snapshot)
	var changed_cells: Array[Vector2i] = []
	var read_cells: Array[Vector2i] = []
	var bounds: Array[AABB] = []
	var routes: Array[Dictionary] = []
	for route_reference in affected:
		var route_key := _reference_key(route_reference)
		var before_entry: Dictionary = before_records.get(route_key, {})
		var after_entry: Dictionary = after_records.get(route_key, {})
		if before_entry.is_empty():
			return {"ok": false, "code": &"invalid_route_geometry", "route": route_reference}
		var before_geometry := _route_geometry_from_records_for_entry(before_entry, before_records)
		var after_record: Dictionary = {}
		var after_cell: Variant = null
		var after_geometry: Dictionary = {"ok": true, "cell": before_entry.cell,
			"dependency_cells": [], "bounds": AABB()}
		if not after_entry.is_empty():
			after_cell = after_entry.cell
			after_record = after_entry.record.duplicate(true)
			var feature_data: Dictionary = after_record.get("feature_data", {})
			var retained_refs: Array[Dictionary] = []
			var retained_post_refs: Array[WorldPlacementReference] = []
			var deleted_post := false
			for reference_value: Variant in feature_data.get("ordered_refs", []):
				var post_reference := PlacementReference.from_wire_record(reference_value) as WorldPlacementReference
				if post_reference == null:
					return {"ok": false, "code": &"invalid_route_geometry", "route": route_reference}
				var post_entry: Dictionary = after_records.get(_reference_key(post_reference), {})
				if post_entry.is_empty() or str(post_entry.record.get("asset_id", "")) \
						!= String(post_reference.expected_asset_id):
					deleted_post = true
					continue
				retained_refs.append(post_reference.to_wire_record())
				retained_post_refs.append(post_reference)
			if retained_refs.size() < FixturePolicy.MIN_ROUTE_POSTS:
				after_record = {}
				after_cell = null
			else:
				feature_data["ordered_refs"] = retained_refs
				after_record["feature_data"] = feature_data
				after_entry["record"] = after_record
				after_records[route_key] = after_entry
				after_geometry = _route_geometry_from_records(after_entry,
					retained_post_refs, after_records)
				if deleted_post and not after_geometry.get("ok", false):
					after_record = {}
					after_cell = null
					after_geometry = {"ok": true, "cell": before_entry.cell,
						"dependency_cells": [], "bounds": AABB()}
		if not before_geometry.ok or not after_geometry.ok:
			return {"ok": false, "code": &"invalid_route_geometry", "route": route_reference}
		if after_cell == before_entry.cell and after_record == before_entry.record \
				and before_geometry.get("points", PackedVector3Array()) \
				== after_geometry.get("points", PackedVector3Array()):
			continue
		var route_change := {
			"reference": route_reference,
			"before_cell": before_entry.cell,
			"before_record": before_entry.record.duplicate(true),
			"after_cell": after_cell,
			"after_record": after_record,
		}
		routes.append(route_change)
		for owner_cell: Variant in [before_geometry.cell, after_geometry.cell]:
			if not owner_cell is Vector2i:
				continue
			if not changed_cells.has(owner_cell):
				changed_cells.append(owner_cell)
		for geometry in [before_geometry, after_geometry]:
			for dependency_cell: Vector2i in geometry.dependency_cells:
				if not read_cells.has(dependency_cell):
					read_cells.append(dependency_cell)
		if before_geometry.bounds.size != Vector3.ZERO:
			bounds.append(before_geometry.bounds)
		if after_geometry.bounds.size != Vector3.ZERO:
			bounds.append(after_geometry.bounds)
	changed_cells = _sorted_cells(changed_cells)
	read_cells = _sorted_cells(read_cells)
	return {
		"ok": true,
		"routes": routes,
		"changed_cells": changed_cells,
		"read_cells": read_cells,
		"bounds": bounds,
	}


## Used by a feature adapter to identify linked route previews when a placement
## record is unchanged but one of its referenced posts moved.
func route_geometry_matches(before_snapshot: Dictionary, after_snapshot: Dictionary,
		route_reference: WorldPlacementReference) -> bool:
	var before_geometry := _route_geometry(before_snapshot, route_reference)
	var after_geometry := _route_geometry(after_snapshot, route_reference)
	return before_geometry.get("ok", false) and after_geometry.get("ok", false) \
		and before_geometry.get("points", PackedVector3Array()) \
		== after_geometry.get("points", PackedVector3Array())


func route_dependency_cells(route_reference: WorldPlacementReference) -> WorldPlacementReferenceIndex.DependencyCellsResult:
	if _index == null:
		return PlacementIndex.DependencyCellsResult.failure(
			&"runtime_unavailable", "The fixture runtime is not configured.")
	return _index.dependency_cells_for_route(route_reference)


func resolve_placement_view(reference: WorldPlacementReference) -> Node3D:
	return _index.resolve_view(reference) if _index != null else null


func route_geometry_for_reference(snapshot: Dictionary,
		route_reference: WorldPlacementReference) -> Dictionary:
	return _route_geometry(snapshot, route_reference)


func close() -> void:
	_disconnect_streamer()
	_close_bindings(true)
	if _index != null and is_instance_valid(_index):
		if not _level_id.is_empty():
			_index.clear_level(_level_id)
			_index.queue_free()
	_index = null
	_streamer = null
	_level_id = &""
	_records_by_key.clear()
	last_error = &""
	last_error_detail = ""


func _exit_tree() -> void:
	close()


func _index_snapshot_records(snapshot: Dictionary) -> StringName:
	var chunks: Dictionary = snapshot.get("chunks", {})
	if chunks.is_empty():
		return _fail(&"empty_snapshot", "Fixture runtime needs at least one indexed cell.")
	for cell in _sorted_cells(chunks.keys()):
		var chunk: Dictionary = chunks.get(cell, {})
		var placements: Array = chunk.get("placements", [])
		for placement_variant: Variant in placements:
			if not placement_variant is Dictionary:
				return _fail(&"invalid_placement_record", "A validated chunk contained a non-record placement.")
			var placement: Dictionary = placement_variant
			var reference := _reference_for_record(placement)
			if reference == null or not _index.register_placement(reference, cell):
				return _fail(&"duplicate_placement_identity", "Fixture runtime found duplicate or invalid durable placement identity.")
			var key := _reference_key(reference)
			_records_by_key[key] = {
				"reference": reference,
				"cell": cell,
				"record": placement.duplicate(true),
			}
	for entry: Dictionary in _records_by_key.values():
		var placement: Dictionary = entry.record
		if str(placement.get("asset_id", "")) != String(FixturePolicy.BALANCE_ROPE_ASSET):
			continue
		var feature_data: Dictionary = placement.get("feature_data", {})
		if feature_data.get("kind", "") != String(FixturePolicy.BALANCE_ROPE_ROUTE_KIND):
			return _fail(&"invalid_rope_route", "Every balance rope needs one registered ordered post route.")
		var ordered_posts: Array[WorldPlacementReference] = []
		for reference_value: Variant in feature_data.get("ordered_refs", []):
			var reference := PlacementReference.from_wire_record(reference_value) as WorldPlacementReference
			if reference == null:
				return _fail(&"invalid_rope_reference", "A balance-rope route contains a malformed stable post reference.")
			ordered_posts.append(reference)
		var route_reference: WorldPlacementReference = entry.reference
		if not _index.register_route_links(route_reference, ordered_posts,
				FixturePolicy.BALANCE_ROPE_POST_ASSET):
			return _fail(&"invalid_rope_dependencies", "A balance-rope route must reference valid posts in at most four owner cells including its route cell.")
		var geometry := _route_geometry_from_records(entry, ordered_posts)
		if not geometry.ok:
			return _fail(StringName(str(geometry.code)), String(geometry.detail))
	return &""


func _route_geometry(snapshot: Dictionary,
		route_reference: WorldPlacementReference) -> Dictionary:
	if route_reference == null or not route_reference.is_valid():
		return {"ok": false, "code": &"invalid_route_reference"}
	var records := _records_from_snapshot(snapshot)
	var route_entry: Dictionary = records.get(_reference_key(route_reference), {})
	if route_entry.is_empty() \
			or route_reference.expected_asset_id != FixturePolicy.BALANCE_ROPE_ASSET \
			or str(route_entry.record.get("asset_id", "")) != String(route_reference.expected_asset_id):
		return {"ok": false, "code": &"route_missing"}
	return _route_geometry_from_records_for_entry(route_entry, records)


func _route_geometry_from_records_for_entry(route_entry: Dictionary,
		records: Dictionary) -> Dictionary:
	var feature_data: Dictionary = route_entry.record.get("feature_data", {})
	var posts: Array[WorldPlacementReference] = []
	for reference_value: Variant in feature_data.get("ordered_refs", []):
		var reference := PlacementReference.from_wire_record(reference_value) as WorldPlacementReference
		if reference == null:
			return {"ok": false, "code": &"invalid_reference"}
		posts.append(reference)
	return _route_geometry_from_records(route_entry, posts, records)


func _route_geometry_from_records(route_entry: Dictionary,
		ordered_posts: Array[WorldPlacementReference],
		records: Dictionary = {}) -> Dictionary:
	if records.is_empty():
		records = _records_by_key
	var route_reference: WorldPlacementReference = route_entry.get("reference")
	var route_record: Dictionary = route_entry.get("record", {})
	if route_reference == null or ordered_posts.size() < 2:
		return {"ok": false, "code": &"invalid_route", "detail": "A rope route needs at least two stable post references."}
	var route_transform := _placement_world_transform(route_record, Vector2i(route_entry.get("cell", Vector2i.ZERO)))
	var inverse_route := route_transform.affine_inverse()
	var anchors_world := PackedVector3Array()
	var anchors_local := PackedVector3Array()
	var grip_heights := PackedFloat32Array()
	for index in ordered_posts.size():
		var post_reference := ordered_posts[index]
		if post_reference == null or post_reference.level_id != route_reference.level_id \
				or post_reference.expected_asset_id != FixturePolicy.BALANCE_ROPE_POST_ASSET:
			return {"ok": false, "code": &"invalid_reference", "detail": "Every route endpoint must be a same-level balance-rope post."}
		var post_entry: Dictionary = records.get(_reference_key(post_reference), {})
		if post_entry.is_empty() \
				or str(post_entry.record.get("asset_id", "")) \
				!= String(post_reference.expected_asset_id):
			return {"ok": false, "code": &"post_missing", "detail": "A linked balance-rope post is missing from its owner cell."}
		var post_transform := _placement_world_transform(post_entry.record, Vector2i(post_entry.cell))
		var attachment := post_transform * (Vector3.UP * BalanceRopePost.ATTACH_HEIGHT)
		var grip := post_transform * (Vector3.UP * (BalanceRopePost.ATTACH_HEIGHT + BalanceRopePost.GRIP_HEIGHT))
		anchors_world.append(attachment)
		anchors_local.append(inverse_route * attachment)
		grip_heights.append((grip.y - attachment.y))
		if index > 0:
			var span := attachment.distance_to(anchors_world[index - 1])
			if span > MAX_ROUTE_SPAN_M:
				return {"ok": false, "code": &"route_span_too_long", "detail": "Every linked-post span must be at most %.1f metres." % MAX_ROUTE_SPAN_M}
	var path := BalanceRopePathScript.new()
	var path_error: String = BalanceRopePathScript.validation_error(anchors_local)
	if not path_error.is_empty():
		return {"ok": false, "code": &"invalid_route_geometry", "detail": path_error}
	path.build(anchors_local, grip_heights)
	if path.points.size() < 2 or path.length > MAX_ROUTE_LENGTH_M:
		return {"ok": false, "code": &"route_too_long", "detail": "A balance-rope route must stay within %.1f metres of rope geometry." % MAX_ROUTE_LENGTH_M}
	var world_points := PackedVector3Array()
	var route_origin := route_transform.origin
	for local_point: Vector3 in path.points:
		var world_point := route_transform * local_point
		if world_point.distance_to(route_origin) > MAX_ROUTE_OWNER_RADIUS_M:
			return {"ok": false, "code": &"route_out_of_owner_bounds", "detail": "Every route point must stay within %.1f metres of its owner placement." % MAX_ROUTE_OWNER_RADIUS_M}
		world_points.append(world_point)
	var bounds := _bounds_for_points(world_points)
	var dependency_cells: Array[Vector2i] = [Vector2i(route_entry.cell)]
	for post_reference in ordered_posts:
		var post_entry: Dictionary = records.get(_reference_key(post_reference), {})
		if post_entry.is_empty():
			return {"ok": false, "code": &"post_missing", "detail": "A linked post has no owner cell."}
		var owner_cell := Vector2i(post_entry.cell)
		if not dependency_cells.has(owner_cell):
			dependency_cells.append(owner_cell)
	if dependency_cells.size() > PlacementIndex.MAX_ROUTE_DEPENDENCY_CELLS:
		return {"ok": false, "code": &"too_many_cells", "detail": "A route may depend on at most four owner cells including its route cell."}
	return {
		"ok": true,
		"cell": Vector2i(route_entry.cell),
		"dependency_cells": dependency_cells,
		"bounds": bounds,
		"length": path.length,
		"sample_count": path.points.size(),
		"points": world_points,
	}


func _on_chunk_activated(cell: Vector2i, chunk: Node3D) -> void:
	if not _register_chunk_views(cell, chunk):
		last_error = &"placement_view_registration_failed"
		return
	_bind_chunk_routes(cell, chunk)


func _on_chunk_retiring(cell: Vector2i, chunk: Node3D) -> void:
	if not is_instance_valid(chunk):
		return
	for child in chunk.get_children():
		if not child is Node3D:
			continue
		var record: Dictionary = child.get_meta(&"world_placement_record", {})
		var reference := _reference_for_record(record)
		if reference == null:
			continue
		if reference.expected_asset_id == FixturePolicy.BALANCE_ROPE_ASSET:
			_close_route(reference, true)
	for child in chunk.get_children():
		if not child is Node3D:
			continue
		var record: Dictionary = child.get_meta(&"world_placement_record", {})
		var reference := _reference_for_record(record)
		if reference != null:
			_index.unregister_view(reference, child as Node3D)


func _register_chunk_views(cell: Vector2i, chunk: Node3D) -> bool:
	for child in chunk.get_children():
		if not child is Node3D:
			continue
		var instance := child as Node3D
		if not instance.has_meta(&"world_placement_record"):
			continue
		var record: Dictionary = instance.get_meta(&"world_placement_record", {})
		var reference := _reference_for_record(record)
		if reference == null or not _index.register_placement(reference, cell, instance):
			return false
		_records_by_key[_reference_key(reference)] = {
			"reference": reference,
			"cell": cell,
			"record": record.duplicate(true),
		}
	return true


func _bind_chunk_routes(cell: Vector2i, chunk: Node3D) -> bool:
	for child in chunk.get_children():
		if not child is BalanceRope:
			continue
		var route := child as BalanceRope
		var record: Dictionary = route.get_meta(&"world_placement_record", {})
		if str(record.get("asset_id", "")) != String(FixturePolicy.BALANCE_ROPE_ASSET):
			continue
		var route_reference := _reference_for_record(record)
		var key := _reference_key(route_reference) if route_reference != null else ""
		if route_reference == null or _bindings_by_key.has(key):
			return route_reference != null
		var feature_data: Dictionary = record.get("feature_data", {})
		var ordered_posts: Array[WorldPlacementReference] = []
		for reference_value: Variant in feature_data.get("ordered_refs", []):
			var reference := PlacementReference.from_wire_record(reference_value) as WorldPlacementReference
			if reference == null:
				return false
			ordered_posts.append(reference)
		var dependencies := _index.dependency_cells_for_route(route_reference)
		if not dependencies.succeeded:
			return false
		var binding := RouteBinding.new() as WorldBalanceRopeRouteBinding
		if not binding.bind(route, _index, route_reference, ordered_posts,
				FixturePolicy.BALANCE_ROPE_POST_ASSET):
			return false
		_bindings_by_key[key] = binding
	return true


func _close_route(route_reference: WorldPlacementReference, clear_live_route: bool) -> void:
	var key := _reference_key(route_reference)
	var binding := _bindings_by_key.get(key) as WorldBalanceRopeRouteBinding
	if binding != null:
		binding.close(clear_live_route)
		_bindings_by_key.erase(key)


func _close_bindings(clear_live_routes: bool) -> void:
	for binding_variant: Variant in _bindings_by_key.values():
		var binding := binding_variant as WorldBalanceRopeRouteBinding
		if binding != null:
			binding.close(clear_live_routes)
	_bindings_by_key.clear()


func _disable_instance_collision(instance: Node3D) -> void:
	var objects: Array[Node] = []
	if instance is CollisionObject3D:
		objects.append(instance)
	for candidate in instance.find_children("*", "CollisionObject3D", true, false):
		objects.append(candidate)
	for object in objects:
		var collision_object := object as CollisionObject3D
		collision_object.collision_layer = 0
		collision_object.collision_mask = 0
	for candidate in instance.find_children("*", "CollisionShape3D", true, false):
		(candidate as CollisionShape3D).disabled = true


func _records_from_snapshot(snapshot: Dictionary) -> Dictionary:
	var records: Dictionary = {}
	for cell in _sorted_cells(snapshot.get("chunks", {}).keys()):
		var chunk: Dictionary = snapshot.chunks.get(cell, {})
		for placement: Dictionary in chunk.get("placements", []):
			var reference := _reference_for_record(placement)
			if reference != null:
				records[_reference_key(reference)] = {
					"reference": reference,
					"cell": cell,
					"record": placement,
				}
	return records


func _placement_world_transform(placement: Dictionary, cell: Vector2i) -> Transform3D:
	var position: Array = placement.get("position_m", [0.0, 0.0, 0.0])
	var quaternion: Array = placement.get("rotation_xyzw", [0.0, 0.0, 0.0, 1.0])
	var rotation := Quaternion(float(quaternion[0]), float(quaternion[1]),
		float(quaternion[2]), float(quaternion[3])).normalized()
	var scale := float(placement.get("scale", 1.0))
	var world_position := Vector3(float(cell.x) * CELL_SIZE_M + float(position[0]),
		float(position[1]), float(cell.y) * CELL_SIZE_M + float(position[2]))
	return Transform3D(Basis(rotation).scaled(Vector3.ONE * scale), world_position)


func _reference_for_record(record: Dictionary) -> WorldPlacementReference:
	if record.is_empty():
		return null
	var reference := PlacementReference.new(
		_level_id,
		StringName(str(record.get("placement_id", ""))),
		StringName(str(record.get("asset_id", "")))
	) as WorldPlacementReference
	return reference if reference.is_valid() else null


func _reference_key(reference: WorldPlacementReference) -> String:
	return "%s/%s" % [String(reference.level_id), String(reference.placement_id)]


func _bounds_for_points(points: PackedVector3Array) -> AABB:
	if points.is_empty():
		return AABB()
	var minimum := points[0]
	var maximum := points[0]
	for point in points:
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	minimum -= Vector3.ONE * BOUNDS_PADDING_M
	maximum += Vector3.ONE * BOUNDS_PADDING_M
	return AABB(minimum, maximum - minimum)


func _sorted_cells(values: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for value: Variant in values:
		if value is Vector2i and not cells.has(value):
			cells.append(value)
	cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x
	)
	return cells


func _disconnect_streamer() -> void:
	if _streamer_connected and is_instance_valid(_streamer):
		if _streamer.chunk_activated.is_connected(_on_chunk_activated):
			_streamer.chunk_activated.disconnect(_on_chunk_activated)
		if _streamer.chunk_retiring.is_connected(_on_chunk_retiring):
			_streamer.chunk_retiring.disconnect(_on_chunk_retiring)
	_streamer_connected = false


func _fail(code: StringName, detail: String) -> StringName:
	last_error = code
	last_error_detail = detail
	return code


func _fail_bool(code: StringName, detail: String) -> bool:
	_fail(code, detail)
	return false
