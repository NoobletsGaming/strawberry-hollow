class_name WorldPlacementReferenceIndex
extends Node

## World-scoped index for stable placement records and their temporary scene
## views. It stores cells as lookup metadata and weakly references nodes so
## authored links never keep streamed chunk owners alive.

signal placement_view_available(reference: WorldPlacementReference)
signal placement_view_unavailable(reference: WorldPlacementReference)
signal placement_changed(reference: WorldPlacementReference)

const MAX_ROUTE_POSTS := 32
const MAX_ROUTE_DEPENDENCY_CELLS := 4

var _records_by_level: Dictionary = {}
var _routes_by_level: Dictionary = {}
var _routes_by_post: Dictionary = {}


class DependencyCellsResult extends RefCounted:
	var succeeded := false
	var code: StringName = &"invalid"
	var detail := ""
	var cells: Array[Vector2i] = []

	static func success(value_cells: Array[Vector2i]) -> DependencyCellsResult:
		var result := DependencyCellsResult.new()
		result.succeeded = true
		result.code = &"ok"
		result.cells = value_cells.duplicate()
		return result

	static func failure(value_code: StringName, message: String) -> DependencyCellsResult:
		var result := DependencyCellsResult.new()
		result.code = value_code
		result.detail = message
		return result


## Registers durable lookup metadata for an authored record and optionally its
## currently loaded view. The record survives chunk retirement; the view does
## not. `reference.expected_asset_id` is the actual registered asset ID here.
func register_placement(
	reference: WorldPlacementReference,
	owner_cell: Vector2i,
	view: Node3D = null
) -> bool:
	if reference == null or not reference.is_valid():
		return false
	if view != null and (not is_instance_valid(view) or not view.is_inside_tree()):
		return false
	var level_records := _records_for_level(reference.level_id, true)
	var current: Dictionary = level_records.get(reference.placement_id, {})
	if not current.is_empty() and current.asset_id != reference.expected_asset_id:
		return false
	var old_cell: Vector2i = current.get("owner_cell", owner_cell)
	var old_view := _weak_view(current)
	var weak_view: WeakRef = weakref(view) if view != null else null
	level_records[reference.placement_id] = {
		"asset_id": reference.expected_asset_id,
		"owner_cell": owner_cell,
		"view": weak_view,
	}
	if old_view != view:
		if old_view != null:
			placement_view_unavailable.emit(reference)
		if view != null:
			placement_view_available.emit(reference)
	if old_cell != owner_cell or old_view != view:
		placement_changed.emit(reference)
	return true


## Releases the view while retaining its durable cell and asset record.
## Supplying `expected_view` prevents an old chunk retirement from removing a
## newly registered view with the same stable placement ID.
func unregister_view(
	reference: WorldPlacementReference,
	expected_view: Node3D = null
) -> bool:
	if reference == null:
		return false
	var record := _record_for(reference)
	if record.is_empty():
		return false
	var current_view := _weak_view(record)
	if current_view == null:
		return false
	if expected_view != null and current_view != expected_view:
		return false
	record["view"] = null
	_records_by_level[reference.level_id][reference.placement_id] = record
	placement_view_unavailable.emit(reference)
	placement_changed.emit(reference)
	return true


## Updates the scene view after a placement or terrain edit. Call this after
## applying the new transform; subscribers can rebuild dependent routes and
## return their old/new bounds to the shared change set.
func notify_placement_changed(reference: WorldPlacementReference) -> bool:
	if resolve_view(reference) == null:
		return false
	placement_changed.emit(reference)
	return true


## Removes a durable record after its linked routes have been updated or
## deleted in the same authored-world patch.
func forget_placement(reference: WorldPlacementReference) -> bool:
	if reference == null:
		return false
	var references: Array[WorldPlacementReference] = [reference]
	var affected := routes_for_posts(references)
	if not affected.is_empty():
		return false
	var level_records := _records_for_level(reference.level_id, false)
	if not level_records.has(reference.placement_id):
		return false
	var record: Dictionary = level_records[reference.placement_id]
	var view := _weak_view(record)
	level_records.erase(reference.placement_id)
	if view != null:
		placement_view_unavailable.emit(reference)
	placement_changed.emit(reference)
	return true


func resolve_view(reference: WorldPlacementReference) -> Node3D:
	var record := _record_for(reference)
	if record.is_empty() or record.asset_id != reference.expected_asset_id:
		return null
	var view := _weak_view(record)
	return view if is_instance_valid(view) and view.is_inside_tree() else null


func owner_cell_for(reference: WorldPlacementReference) -> Variant:
	var record := _record_for(reference)
	if record.is_empty() or record.asset_id != reference.expected_asset_id:
		return null
	return record.owner_cell


func record_exists(reference: WorldPlacementReference) -> bool:
	return not _record_for(reference).is_empty() \
		and _record_for(reference).asset_id == reference.expected_asset_id


## Registers the ordered durable endpoints of one route. The cells returned by
## `dependency_cells_for_route` are readiness inputs only; this index never
## acquires or retains a streamer lease.
func register_route_links(
	route_reference: WorldPlacementReference,
	ordered_posts: Array[WorldPlacementReference],
	post_asset_id: StringName
) -> bool:
	if route_reference == null or not route_reference.is_valid() \
		or not record_exists(route_reference) \
		or ordered_posts.size() < 2 or ordered_posts.size() > MAX_ROUTE_POSTS:
		return false
	var seen_posts: Array[WorldPlacementReference] = []
	var dependency_cells: Array[Vector2i] = []
	var route_owner: Variant = owner_cell_for(route_reference)
	if route_owner == null:
		return false
	dependency_cells.append(Vector2i(route_owner))
	for post_reference in ordered_posts:
		if post_reference == null or not post_reference.is_valid() \
			or post_reference.level_id != route_reference.level_id \
			or post_reference.expected_asset_id != post_asset_id \
			or not record_exists(post_reference) \
			or route_reference.same_identity(post_reference):
			return false
		for seen_reference in seen_posts:
			if seen_reference.same_identity(post_reference):
				return false
		var post_owner: Variant = owner_cell_for(post_reference)
		if post_owner == null:
			return false
		if not dependency_cells.has(Vector2i(post_owner)):
			dependency_cells.append(Vector2i(post_owner))
			if dependency_cells.size() > MAX_ROUTE_DEPENDENCY_CELLS:
				return false
		seen_posts.append(post_reference)

	_remove_route_links(route_reference)
	var route_level := _routes_for_level(route_reference.level_id, true)
	route_level[route_reference.placement_id] = {
		"route": route_reference,
		"posts": ordered_posts.duplicate(),
	}
	for post_reference in ordered_posts:
		var post_level := _post_routes_for_level(post_reference.level_id, true)
		var routes: Dictionary = post_level.get(post_reference.placement_id, {})
		routes[route_reference.placement_id] = route_reference
		post_level[post_reference.placement_id] = routes
	return true


func unregister_route_links(route_reference: WorldPlacementReference) -> bool:
	return _remove_route_links(route_reference)


## Returns the route refs affected by a set of post changes in stable order.
## Terrain edits should pass the same stable refs in their shared change set.
func routes_for_posts(changed_posts: Array[WorldPlacementReference]) -> Array[WorldPlacementReference]:
	var found: Dictionary = {}
	for changed_post in changed_posts:
		if changed_post == null:
			continue
		var post_level := _post_routes_for_level(changed_post.level_id, false)
		var routes: Dictionary = post_level.get(changed_post.placement_id, {})
		for route_key: Variant in routes.keys():
			found[route_key] = routes[route_key]
	var result: Array[WorldPlacementReference] = []
	for route_variant: Variant in found.values():
		if route_variant is WorldPlacementReference:
			result.append(route_variant)
	result.sort_custom(func(left: WorldPlacementReference, right: WorldPlacementReference) -> bool:
		if left.level_id == right.level_id:
			return String(left.placement_id) < String(right.placement_id)
		return String(left.level_id) < String(right.level_id)
	)
	return result


## Lists the route owner cell followed by its post cells. A caller can use this
## bounded set for patch readiness or short-lived, externally owned leases.
func dependency_cells_for_route(
	route_reference: WorldPlacementReference
) -> DependencyCellsResult:
	if route_reference == null or not route_reference.is_valid():
		return DependencyCellsResult.failure(&"invalid_reference", "A valid route reference is required.")
	var route_level := _routes_for_level(route_reference.level_id, false)
	var route_record: Dictionary = route_level.get(route_reference.placement_id, {})
	var indexed_route: Variant = route_record.get("route")
	if route_record.is_empty() or not indexed_route is WorldPlacementReference \
			or not route_reference.same_identity(indexed_route):
		return DependencyCellsResult.failure(&"route_not_found", "The balance-rope route is not indexed.")
	var owner_cell: Variant = owner_cell_for(route_reference)
	if owner_cell == null:
		return DependencyCellsResult.failure(&"route_owner_missing", "The route owner cell is not indexed.")
	var cells: Array[Vector2i] = [Vector2i(owner_cell)]
	for post_reference: WorldPlacementReference in route_record.posts:
		var post_cell: Variant = owner_cell_for(post_reference)
		if post_cell == null:
			return DependencyCellsResult.failure(&"post_missing", "A linked balance-rope post has no owner cell.")
		if not cells.has(Vector2i(post_cell)):
			cells.append(Vector2i(post_cell))
	if cells.size() > MAX_ROUTE_DEPENDENCY_CELLS:
		return DependencyCellsResult.failure(&"too_many_cells", "A route may depend on at most %d distinct cells, including its owner." % MAX_ROUTE_DEPENDENCY_CELLS)
	cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x
	)
	return DependencyCellsResult.success(cells)


func clear_level(level_id: StringName) -> void:
	var level_records := _records_for_level(level_id, false)
	for placement_id: Variant in level_records.keys():
		var reference := WorldPlacementReference.new(level_id, StringName(placement_id), level_records[placement_id].asset_id)
		if _weak_view(level_records[placement_id]) != null:
			placement_view_unavailable.emit(reference)
	_records_by_level.erase(level_id)
	_routes_by_level.erase(level_id)
	_routes_by_post.erase(level_id)


func _remove_route_links(route_reference: WorldPlacementReference) -> bool:
	if route_reference == null:
		return false
	var route_level := _routes_for_level(route_reference.level_id, false)
	if not route_level.has(route_reference.placement_id):
		return false
	var route_record: Dictionary = route_level[route_reference.placement_id]
	for post_reference: WorldPlacementReference in route_record.posts:
		var post_level := _post_routes_for_level(post_reference.level_id, false)
		var routes: Dictionary = post_level.get(post_reference.placement_id, {})
		routes.erase(route_reference.placement_id)
		if routes.is_empty():
			post_level.erase(post_reference.placement_id)
		else:
			post_level[post_reference.placement_id] = routes
		route_level.erase(route_reference.placement_id)
	return true


func _record_for(reference: WorldPlacementReference) -> Dictionary:
	if reference == null:
		return {}
	var level_records := _records_for_level(reference.level_id, false)
	var record: Dictionary = level_records.get(reference.placement_id, {})
	return record


func _weak_view(record: Dictionary) -> Node3D:
	var weak: WeakRef = record.get("view")
	if weak == null:
		return null
	var value: Variant = weak.get_ref()
	return value as Node3D if value is Node3D and is_instance_valid(value) else null


func _records_for_level(level_id: StringName, create: bool) -> Dictionary:
	if not _records_by_level.has(level_id) and create:
		_records_by_level[level_id] = {}
	return _records_by_level.get(level_id, {})


func _routes_for_level(level_id: StringName, create: bool) -> Dictionary:
	if not _routes_by_level.has(level_id) and create:
		_routes_by_level[level_id] = {}
	return _routes_by_level.get(level_id, {})


func _post_routes_for_level(level_id: StringName, create: bool) -> Dictionary:
	if not _routes_by_post.has(level_id) and create:
		_routes_by_post[level_id] = {}
	return _routes_by_post.get(level_id, {})
