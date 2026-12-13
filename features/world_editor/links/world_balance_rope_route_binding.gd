class_name WorldBalanceRopeRouteBinding
extends RefCounted

## Resolves durable route endpoint IDs into current chunk views and delegates
## geometry, collision, supports, and traversal to the production BalanceRope.
## This binding never retains chunk nodes or streamer leases.

signal regenerated(route_reference: WorldPlacementReference, changed_bounds: AABB)

enum State {
	UNBOUND,
	RESOLVED,
	WAITING_FOR_POSTS,
	INVALID_LINKS,
}

const BOUNDS_PADDING := 0.18

var state := State.UNBOUND
var last_error: StringName = &""
var current_bounds := AABB()
var last_changed_bounds := AABB()

var _route: BalanceRope
var _index: WorldPlacementReferenceIndex
var _route_reference: WorldPlacementReference
var _ordered_posts: Array[WorldPlacementReference] = []
var _post_asset_id: StringName
var _is_bound := false


## Binds one stored route to the currently available world view index.
func bind(
	route: BalanceRope,
	index: WorldPlacementReferenceIndex,
	route_reference: WorldPlacementReference,
	ordered_posts: Array[WorldPlacementReference],
	post_asset_id: StringName
) -> bool:
	if _is_bound:
		close()
	if not is_instance_valid(route) or not route.is_inside_tree() \
			or not is_instance_valid(index) or not index.is_inside_tree() \
			or route_reference == null or not route_reference.is_valid():
		last_error = &"invalid_binding"
		state = State.INVALID_LINKS
		return false
	if not _valid_ordered_posts(route_reference, ordered_posts, post_asset_id):
		last_error = &"invalid_links"
		state = State.INVALID_LINKS
		return false
	if not index.register_route_links(route_reference, ordered_posts, post_asset_id):
		last_error = &"invalid_links"
		state = State.INVALID_LINKS
		return false
	_route = route
	_index = index
	_route_reference = route_reference
	_ordered_posts = ordered_posts.duplicate()
	_post_asset_id = post_asset_id
	_index.placement_changed.connect(_on_placement_changed)
	_is_bound = true
	refresh()
	return true


## Replaces the ordered endpoint list after a snap or chained span is approved.
func set_ordered_posts(ordered_posts: Array[WorldPlacementReference]) -> bool:
	if not _is_bound or not _valid_ordered_posts(_route_reference, ordered_posts, _post_asset_id):
		last_error = &"invalid_links"
		return false
	if not _index.register_route_links(_route_reference, ordered_posts, _post_asset_id):
		last_error = &"invalid_links"
		return false
	_ordered_posts = ordered_posts.duplicate()
	refresh()
	return true


## Refreshes the route after any endpoint view is registered, moved, or
## unloaded. The emitted bounds include both the previous and new geometry so
## a shared patch plan can invalidate the full affected area.
func refresh() -> bool:
	if not _is_bound or not is_instance_valid(_route) or not is_instance_valid(_index):
		state = State.UNBOUND
		last_error = &"unbound"
		return false
	var old_bounds := current_bounds
	var resolved_posts: Array[BalanceRopePost] = []
	for post_reference in _ordered_posts:
		if post_reference.level_id != _route_reference.level_id \
			or post_reference.expected_asset_id != _post_asset_id:
			state = State.INVALID_LINKS
			last_error = &"invalid_links"
			_route.set_posts([])
			current_bounds = AABB()
			last_changed_bounds = _merge_bounds(old_bounds, current_bounds)
			regenerated.emit(_route_reference, last_changed_bounds)
			return false
		var view := _index.resolve_view(post_reference)
		if view == null:
			state = State.WAITING_FOR_POSTS
			last_error = &"post_view_unavailable"
			_route.set_posts([])
			current_bounds = AABB()
			last_changed_bounds = _merge_bounds(old_bounds, current_bounds)
			regenerated.emit(_route_reference, last_changed_bounds)
			return false
		if not view is BalanceRopePost:
			state = State.INVALID_LINKS
			last_error = &"wrong_post_type"
			_route.set_posts([])
			current_bounds = AABB()
			last_changed_bounds = _merge_bounds(old_bounds, current_bounds)
			regenerated.emit(_route_reference, last_changed_bounds)
			return false
		resolved_posts.append(view)

	_route.set_posts(resolved_posts)
	state = State.RESOLVED
	last_error = &""
	current_bounds = _route_bounds()
	last_changed_bounds = _merge_bounds(old_bounds, current_bounds)
	regenerated.emit(_route_reference, last_changed_bounds)
	return true


func route_dependency_cells() -> WorldPlacementReferenceIndex.DependencyCellsResult:
	if not _is_bound:
		return WorldPlacementReferenceIndex.DependencyCellsResult.failure(
			&"unbound", "The route is not bound to a world index.")
	return _index.dependency_cells_for_route(_route_reference)


## Detaches only the live binding. Durable route links stay in the world index;
## the authored-world adapter owns link deletion and transaction receipts.
func close(clear_live_route := false) -> void:
	if _index != null and _index.placement_changed.is_connected(_on_placement_changed):
		_index.placement_changed.disconnect(_on_placement_changed)
	if clear_live_route and is_instance_valid(_route):
		_route.set_posts([])
	_route = null
	_index = null
	_route_reference = null
	_ordered_posts.clear()
	_post_asset_id = &""
	_is_bound = false
	state = State.UNBOUND
	last_error = &""
	current_bounds = AABB()
	last_changed_bounds = AABB()


func _on_placement_changed(reference: WorldPlacementReference) -> void:
	if not _is_bound or reference == null:
		return
	for linked in _ordered_posts:
		if linked.same_identity(reference):
			refresh()
			return


func _valid_ordered_posts(
	route_reference: WorldPlacementReference,
	ordered_posts: Array[WorldPlacementReference],
	post_asset_id: StringName
) -> bool:
	if route_reference == null or not route_reference.is_valid() \
		or ordered_posts.size() < 2 \
		or ordered_posts.size() > WorldPlacementReferenceIndex.MAX_ROUTE_POSTS \
		or post_asset_id == &"":
		return false
	for index in ordered_posts.size():
		var reference := ordered_posts[index]
		if reference == null or not reference.is_valid() \
			or reference.level_id != route_reference.level_id \
			or reference.expected_asset_id != post_asset_id \
			or route_reference.same_identity(reference):
			return false
		for earlier_index in index:
			if ordered_posts[earlier_index].same_identity(reference):
				return false
	return true


func _route_bounds() -> AABB:
	if not is_instance_valid(_route) or _route.geometry.points.is_empty():
		return AABB()
	var first := _route.to_global(_route.geometry.points[0])
	var minimum := first
	var maximum := first
	for local_point in _route.geometry.points:
		var world_point := _route.to_global(local_point)
		minimum = minimum.min(world_point)
		maximum = maximum.max(world_point)
	minimum -= Vector3.ONE * BOUNDS_PADDING
	maximum += Vector3.ONE * BOUNDS_PADDING
	return AABB(minimum, maximum - minimum)


static func _merge_bounds(first: AABB, second: AABB) -> AABB:
	if first.size == Vector3.ZERO:
		return second
	if second.size == Vector3.ZERO:
		return first
	var minimum := first.position.min(second.position)
	var maximum := first.end.max(second.end)
	return AABB(minimum, maximum - minimum)
