extends "res://tests/sandboxed_test.gd"

const Binding := preload("res://features/world_editor/links/world_balance_rope_route_binding.gd")
const Index := preload("res://features/world_editor/links/world_placement_reference_index.gd")
const Reference := preload("res://features/world_editor/types/world_placement_reference.gd")
const ROUTE_SCENE := preload("res://features/stations/balance/rope/balance_rope.tscn")
const POST_SCENE := preload("res://features/stations/balance/rope/balance_rope_post.tscn")

const LEVEL_ID := "9b92ecba-85bc-496e-b0cc-96dce0954e02"
const ROUTE_ID := "30000000-0000-4000-8000-000000000001"
const POST_A_ID := "30000000-0000-4000-8000-000000000002"
const POST_B_ID := "30000000-0000-4000-8000-000000000003"
const POST_C_ID := "30000000-0000-4000-8000-000000000004"
const POST_D_ID := "30000000-0000-4000-8000-000000000005"
const POST_E_ID := "30000000-0000-4000-8000-000000000006"
const POST_F_ID := "30000000-0000-4000-8000-000000000007"
const POST_ASSET := &"station.balance_rope_post"
const ROUTE_ASSET := &"station.balance_rope"

var _root: Node3D
var _index: WorldPlacementReferenceIndex
var _route: BalanceRope
var _post_a: BalanceRopePost
var _post_b: BalanceRopePost
var _post_c: BalanceRopePost
var _route_ref: WorldPlacementReference
var _post_a_ref: WorldPlacementReference
var _post_b_ref: WorldPlacementReference
var _post_c_ref: WorldPlacementReference
var _binding: WorldBalanceRopeRouteBinding
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_root = Node3D.new()
	_root.name = "WorldBalanceRopeLinkProbe"
	root.add_child(_root)
	_index = Index.new()
	_index.name = "PlacementReferenceIndex"
	_root.add_child(_index)

	var owner_chunk := _make_chunk("OwnerCell", Vector2i(0, 0))
	var neighbor_chunk := _make_chunk("NeighborCell", Vector2i(1, 0))
	_post_a = _make_post(owner_chunk, "PostA", Vector3(61.0, 0.0, 4.0))
	_post_b = _make_post(neighbor_chunk, "PostB", Vector3(65.0, 0.0, 4.0))
	_post_c = _make_post(neighbor_chunk, "PostC", Vector3(69.0, 0.0, 4.0))
	_route = ROUTE_SCENE.instantiate() as BalanceRope
	_route.name = "Route"
	owner_chunk.add_child(_route)
	await physics_frame
	await physics_frame

	_route_ref = Reference.new(LEVEL_ID, ROUTE_ID, ROUTE_ASSET)
	_post_a_ref = Reference.new(LEVEL_ID, POST_A_ID, POST_ASSET)
	_post_b_ref = Reference.new(LEVEL_ID, POST_B_ID, POST_ASSET)
	_post_c_ref = Reference.new(LEVEL_ID, POST_C_ID, POST_ASSET)
	_check(_route_ref.is_valid() and _post_a_ref.is_valid(), "typed references validate canonical level and placement UUIDs")
	_check(Reference.from_wire_record(_post_a_ref.to_wire_record()).same_identity(_post_a_ref),
		"typed endpoint references have a stable JSON record round trip")
	_check(Reference.from_wire_record({"post_ids": "%s,%s" % [POST_A_ID, POST_B_ID]}) == null,
		"route IDs cannot be packed into an untyped setting string")

	_check(_index.register_placement(_route_ref, Vector2i(0, 0), _route), "route placement registers in its owner cell")
	_check(_index.register_placement(_post_a_ref, Vector2i(0, 0), _post_a), "first post registers in the owner cell")
	_check(_index.register_placement(_post_b_ref, Vector2i(1, 0), _post_b), "neighboring post registers by stable ID")
	_check(_index.register_placement(_post_c_ref, Vector2i(1, 0), _post_c), "third post registers for chained spans")

	_binding = Binding.new()
	_check(_binding.bind(_route, _index, _route_ref, [_post_a_ref, _post_b_ref], POST_ASSET),
		"route binds its ordered stable references to the production balance rope")
	_check(_binding.state == Binding.State.RESOLVED and _route.posts() == [_post_a, _post_b],
		"route resolves posts across two chunk roots")
	var before_move := _route.geometry.points.duplicate()
	var old_route_end: Vector3 = _route.to_global(before_move[-1])
	_post_b.global_position = Vector3(68.5, 0.45, 6.0)
	_check(_index.notify_placement_changed(_post_b_ref),
		"a same-cell move publishes a stable placement change")
	_check(_route.geometry.points != before_move, "moving a linked post regenerates rope geometry")
	var new_route_end: Vector3 = _route.to_global(_route.geometry.points[-1])
	_check(_binding.last_changed_bounds.has_point(old_route_end)
		and _binding.last_changed_bounds.has_point(new_route_end),
		"terrain and placement edits expose the old and new route bounds")
	_check(_index.owner_cell_for(_route_ref) == Vector2i(0, 0),
		"moving an endpoint does not migrate the route's owner cell")

	var changed_posts: Array[WorldPlacementReference] = [_post_b_ref]
	var affected: Array[WorldPlacementReference] = _index.routes_for_posts(changed_posts)
	_check(affected.size() == 1 and affected[0].same_identity(_route_ref),
		"the reverse link index finds routes touched by a terrain or placement change")
	var dependencies := _binding.route_dependency_cells()
	_check(dependencies.succeeded and dependencies.cells == [Vector2i(0, 0), Vector2i(1, 0)],
		"cross-cell readiness contains the route owner and its post cells in stable order")

	_check(_binding.set_ordered_posts([_post_a_ref, _post_b_ref, _post_c_ref]),
		"chaining adds a post ID to the same route record")
	_check(_route.posts() == [_post_a, _post_b, _post_c], "chained route shares all existing post views")
	_check(not _index.forget_placement(_post_b_ref), "a linked post cannot be forgotten before its route reference is changed")

	var geometry_before_terrain_change := _route.geometry.points.duplicate()
	var old_terrain_route_end: Vector3 = _route.to_global(geometry_before_terrain_change[-1])
	_post_c.global_position.y += 0.30
	_check(_index.notify_placement_changed(_post_c_ref), "terrain moves publish a stable placement change")
	_check(_route.geometry.points != geometry_before_terrain_change,
		"a terrain-driven endpoint move regenerates linked rope geometry")
	var new_terrain_route_end: Vector3 = _route.to_global(_route.geometry.points[-1])
	_check(_binding.last_changed_bounds.has_point(old_terrain_route_end)
		and _binding.last_changed_bounds.has_point(new_terrain_route_end),
		"terrain refresh bounds cover both the old and new route spans")

	# Deleting one of three posts prunes it from the route in one reversible data
	# edit. The remaining ordered pair keeps a valid rope.
	_check(_binding.set_ordered_posts([_post_a_ref, _post_c_ref]), "deleting a linked middle post can prune its route reference")
	_check(_index.forget_placement(_post_b_ref), "a pruned post can be removed without leaving a dangling reference")
	_check(_route.posts() == [_post_a, _post_c], "the remaining route regenerates from its surviving ordered endpoints")

	var post_b_weak: WeakRef = weakref(_post_b)
	_check(_index.resolve_view(_post_b_ref) == null,
		"deleting a pruned post removes its stable view registration")
	neighbor_chunk.remove_child(_post_b)
	_post_b.free()
	_post_b = null
	await process_frame
	_check(post_b_weak.get_ref() == null, "the route binding does not keep a retired post or chunk view alive")
	_check(_route.posts() == [_post_a, _post_c], "retiring an unrelated deleted view leaves the pruned route valid")

	var before_unload := _route.geometry.points.duplicate()
	_check(_index.unregister_view(_post_c_ref, _post_c), "a linked view can retire without deleting its durable record")
	_check(_binding.state == Binding.State.WAITING_FOR_POSTS and _route.posts().is_empty(),
		"a missing remote endpoint clears generated collision until its chunk returns")
	_check(_route.geometry.points.is_empty(), "unloading a linked post clears the old route geometry")
	var reloaded_post := _make_post(neighbor_chunk, "PostCReloaded", _post_c.global_position)
	_check(_index.register_placement(_post_c_ref, Vector2i(1, 0), reloaded_post),
		"reopening the referenced chunk registers a fresh view under the same ID")
	_check(_binding.state == Binding.State.RESOLVED and _route.posts() == [_post_a, reloaded_post],
		"the route resolves again after a chunk reload without a path migration")
	_check(not _route.geometry.points.is_empty() and _route.geometry.points == before_unload,
		"route mesh and collision rebuild from the reopened post's saved transform")

	var post_d_ref := Reference.new(LEVEL_ID, POST_D_ID, POST_ASSET)
	var post_e_ref := Reference.new(LEVEL_ID, POST_E_ID, POST_ASSET)
	var post_f_ref := Reference.new(LEVEL_ID, POST_F_ID, POST_ASSET)
	_check(_index.register_placement(post_d_ref, Vector2i(2, 0)), "a route post can be indexed in a third dependency cell")
	_check(_index.register_placement(post_e_ref, Vector2i(3, 0)), "a route post can be indexed in a fourth dependency cell")
	_check(_index.register_placement(post_f_ref, Vector2i(4, 0)), "a candidate post can be indexed beyond the route bound")
	var four_cell_route: Array[WorldPlacementReference] = [_post_a_ref, _post_c_ref, post_d_ref, post_e_ref]
	_check(_index.register_route_links(_route_ref, four_cell_route, POST_ASSET),
		"a route can span four distinct owner cells including its route owner")
	var four_cells := _index.dependency_cells_for_route(_route_ref)
	_check(four_cells.succeeded and four_cells.cells.size() == Index.MAX_ROUTE_DEPENDENCY_CELLS,
		"cross-cell dependency readiness stays within its four-cell limit")
	var five_cell_route: Array[WorldPlacementReference] = [_post_a_ref, _post_c_ref, post_d_ref, post_e_ref, post_f_ref]
	_check(not _index.register_route_links(_route_ref, five_cell_route, POST_ASSET),
		"route edits that exceed the bounded dependency-cell limit are rejected")
	var retained_cells := _index.dependency_cells_for_route(_route_ref)
	_check(retained_cells.succeeded and retained_cells.cells == four_cells.cells,
		"a rejected wider route keeps its previous dependency links intact")

	_binding.close()
	_check(_index.unregister_route_links(_route_ref), "route-link index state can be released with its world scope")
	_root.free()
	await process_frame
	print("World balance-rope route check: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _make_chunk(chunk_name: String, cell: Vector2i) -> Node3D:
	var chunk := Node3D.new()
	chunk.name = chunk_name
	chunk.position = Vector3(float(cell.x) * 64.0, 0.0, float(cell.y) * 64.0)
	_root.add_child(chunk)
	return chunk


func _make_post(parent: Node3D, node_name: String, world_position: Vector3) -> BalanceRopePost:
	var post := POST_SCENE.instantiate() as BalanceRopePost
	post.name = node_name
	parent.add_child(post)
	post.global_position = world_position
	return post


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)
