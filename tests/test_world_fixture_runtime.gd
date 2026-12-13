extends "res://tests/sandboxed_test.gd"

const Runtime := preload("res://features/world_editor/fixtures/world_fixture_runtime.gd")
const AuthoredWorldRootScript := preload("res://features/world_loading/authored_world_root.gd")
const Policy := preload("res://features/world_editor/fixtures/world_fixture_policy.gd")
const Reference := preload("res://features/world_editor/types/world_placement_reference.gd")
const BridgeScene := preload("res://assets/environment/woodland/forest/autumn_leaf_bridge.glb")
const BeamScene := preload("res://features/stations/balance_beam/parkour_balance_beam.tscn")
const RouteScene := preload("res://features/stations/balance_rope/balance_rope.tscn")
const PostScene := preload("res://features/stations/balance_rope/balance_rope_post.tscn")

const LEVEL_ID := "8a000000-0000-4000-8000-000000000001"
const ROUTE_ID := "8a000000-0000-4000-8000-000000000002"
const POST_A_ID := "8a000000-0000-4000-8000-000000000003"
const POST_B_ID := "8a000000-0000-4000-8000-000000000004"
const POST_C_ID := "8a000000-0000-4000-8000-000000000007"
const BEAM_ID := "8a000000-0000-4000-8000-000000000005"
const BRIDGE_ID := "8a000000-0000-4000-8000-000000000006"

var _world: Node3D
var _runtime: WorldFixtureRuntime
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_world = Node3D.new()
	_world.name = "FixtureRuntimeProbe"
	root.add_child(_world)
	_runtime = Runtime.new() as WorldFixtureRuntime
	_runtime.name = "WorldFixtureRuntime"
	_world.add_child(_runtime)
	await process_frame
	_check(AuthoredWorldRootScript != null,
		"AuthoredWorldRoot composes the fixture runtime without a parallel loader")

	var snapshot := _valid_snapshot()
	_check(_runtime.configure_world(_world, snapshot, 1).is_empty(),
		"A bounded cross-cell rope route configures before cells stream")
	_check(_runtime.validate_snapshot(snapshot).is_empty(),
		"The full route geometry validates from durable placement records")
	_verify_temporary_detach_preserves_runtime(snapshot)
	await _verify_route_residency_and_regeneration(snapshot)
	_verify_static_bridge_modes()
	await _verify_required_beam_collision()
	_verify_route_bounds()

	_runtime.close()
	_world.free()
	await process_frame
	print("World fixture runtime check: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _verify_temporary_detach_preserves_runtime(snapshot: Dictionary) -> void:
	var original_index := _runtime._index
	_world.remove_child(_runtime)
	_check(_runtime._index == original_index and _runtime.validate_snapshot(snapshot).is_empty(),
		"A temporary staging-tree detach preserves the configured route index")
	_world.add_child(_runtime)
	_check(_runtime._index == original_index and _runtime.validate_snapshot(snapshot).is_empty(),
		"The published runtime remains configured after re-entering the world tree")


func _verify_route_residency_and_regeneration(snapshot: Dictionary) -> void:
	var owner_chunk := _make_chunk("OwnerCell", Vector2i.ZERO)
	var route_record: Dictionary = snapshot.chunks[Vector2i.ZERO].placements[0]
	var post_a_record: Dictionary = snapshot.chunks[Vector2i.ZERO].placements[1]
	var route := RouteScene.instantiate() as BalanceRope
	route.name = "Route"
	route.position = Vector3(63.0, 0.0, 4.0)
	route.set_meta(&"world_placement_record", route_record.duplicate(true))
	owner_chunk.add_child(route)
	var post_a := PostScene.instantiate() as BalanceRopePost
	post_a.position = Vector3(61.0, 0.0, 4.0)
	post_a.set_meta(&"world_placement_record", post_a_record.duplicate(true))
	owner_chunk.add_child(post_a)
	_runtime._on_chunk_activated(Vector2i.ZERO, owner_chunk)
	await physics_frame
	_check(route.posts().is_empty() and route.get_node_or_null("RopeGeometry") == null,
		"A route with an unloaded endpoint has no stale rope geometry or collision")

	var endpoint_chunk := _make_chunk("EndpointCell", Vector2i(1, 0))
	var post_b_record: Dictionary = snapshot.chunks[Vector2i(1, 0)].placements[0]
	var post_b := PostScene.instantiate() as BalanceRopePost
	post_b.position = Vector3(1.0, 0.0, 4.0)
	post_b.set_meta(&"world_placement_record", post_b_record.duplicate(true))
	endpoint_chunk.add_child(post_b)
	_runtime._on_chunk_activated(Vector2i(1, 0), endpoint_chunk)
	await physics_frame
	_check(route.posts() == [post_a, post_b] and route.geometry.points.size() > 1,
		"A cross-cell route resolves and regenerates when its endpoint streams in")
	var before_move := route.geometry.points.duplicate()
	post_b.position.x += 1.0
	_check(_runtime._index.notify_placement_changed(
		Reference.new(LEVEL_ID, POST_B_ID, Policy.BALANCE_ROPE_POST_ASSET)),
		"A durable endpoint change reaches the world route index")
	_check(route.geometry.points != before_move,
		"Moving a linked post rebuilds the live route geometry")

	_runtime._on_chunk_retiring(Vector2i(1, 0), endpoint_chunk)
	await physics_frame
	_check(route.posts().is_empty() and route.get_node_or_null("RopeGeometry") == null,
		"Retiring a post cell removes generated rope collision until it returns")
	endpoint_chunk.queue_free()
	owner_chunk.queue_free()
	await process_frame


func _verify_static_bridge_modes() -> void:
	var chunk := Node3D.new()
	chunk.name = "BridgeStage"
	chunk.position = Vector3(64.0, 0.0, 0.0)
	var bridge := BridgeScene.instantiate() as Node3D
	bridge.name = "GeneratedBridge"
	bridge.position = Vector3(2.0, 0.0, 3.0)
	bridge.rotation.y = deg_to_rad(23.0)
	bridge.scale = Vector3.ONE * 1.4
	chunk.add_child(bridge)
	var record := _placement(BRIDGE_ID, Policy.STATIC_BRIDGE_ASSET,
		Vector3(2.0, 0.0, 3.0), {"collision_mode": Policy.CollisionMode.MESH_GENERATED})
	var prepared := _world.global_transform * chunk.transform
	_check(_runtime.build_placement_runtime(_world, Vector2i(1, 0), record,
		bridge, prepared), "Mesh collision is generated during detached staging")
	var body := chunk.get_node_or_null("GeneratedMeshCollision") as StaticBody3D
	var shape := body.get_node_or_null("CollisionShape3D") as CollisionShape3D if body != null else null
	_check(body != null and shape != null and body.collision_layer == 1
		and shape.shape is ConcavePolygonShape3D,
		"The bridge receives a per-instance static trimesh on the host collision layer")
	_check(body != null and body.scale.is_equal_approx(Vector3.ONE)
		and body.transform.basis.is_finite(),
		"Generated bridge collision stays unscaled after transformed mesh baking")
	chunk.free()

	var pass_through_chunk := Node3D.new()
	var twin := BridgeScene.instantiate() as Node3D
	pass_through_chunk.add_child(twin)
	var default_record := _placement(BRIDGE_ID, Policy.STATIC_BRIDGE_ASSET,
		Vector3.ZERO, {"collision_mode": Policy.CollisionMode.AUTHORED_DEFAULT})
	_check(_runtime.build_placement_runtime(_world, Vector2i.ZERO, default_record,
		twin, _world.global_transform), "The bridge default mode remains accepted")
	_check(pass_through_chunk.get_node_or_null("GeneratedMeshCollision") == null,
		"The untouched bridge twin remains a pass-through placement")
	pass_through_chunk.free()

	var disabled_chunk := Node3D.new()
	var disabled := BridgeScene.instantiate() as Node3D
	disabled_chunk.add_child(disabled)
	var disabled_record := _placement(BRIDGE_ID, Policy.STATIC_BRIDGE_ASSET,
		Vector3.ZERO, {"collision_mode": Policy.CollisionMode.DISABLED})
	_check(_runtime.build_placement_runtime(_world, Vector2i.ZERO, disabled_record,
		disabled, _world.global_transform), "The per-instance disabled mode remains pass-through")
	_check(disabled_chunk.get_node_or_null("GeneratedMeshCollision") == null,
		"Disabled bridge mode does not create a generated body")
	disabled_chunk.free()


func _verify_required_beam_collision() -> void:
	var chunk := Node3D.new()
	var beam := BeamScene.instantiate() as Node3D
	chunk.add_child(beam)
	var beam_record := _placement(BEAM_ID, Policy.BALANCE_BEAM_ASSET, Vector3.ZERO,
		{"beam_length": 9.0, "beam_radius": 0.4})
	_check(_runtime.build_placement_runtime(_world, Vector2i.ZERO, beam_record,
		beam, _world.global_transform), "Whitelisted beam settings stage on the existing gameplay fixture")
	_world.add_child(chunk)
	await process_frame
	var shapes := beam.find_children("*", "CollisionShape3D", true, false)
	var shape := shapes[0] as CollisionShape3D if not shapes.is_empty() else null
	_check(shape != null and shape.shape is BoxShape3D
		and is_equal_approx((shape.shape as BoxShape3D).size.x, 0.8)
		and is_equal_approx((shape.shape as BoxShape3D).size.z, 9.0),
		"Tuned beam dimensions regenerate its required gameplay collider")
	chunk.queue_free()
	await process_frame


func _verify_route_bounds() -> void:
	var too_far := _valid_snapshot()
	var distant_post: Dictionary = too_far.chunks[Vector2i(1, 0)].placements[0]
	distant_post.position_m = [30.0, 0.0, 4.0]
	_check(_runtime.validate_snapshot(too_far) == &"route_span_too_long",
		"Routes reject spans beyond the normal streaming approach bound")

	var far_owner := _valid_snapshot()
	var far_route: Dictionary = far_owner.chunks[Vector2i.ZERO].placements[0]
	var far_a: Dictionary = far_owner.chunks[Vector2i.ZERO].placements[1]
	var far_b: Dictionary = far_owner.chunks[Vector2i(1, 0)].placements[0]
	far_route.position_m = [16.0, 0.0, 4.0]
	far_a.position_m = [40.0, 0.0, 4.0]
	far_b.position_m = [0.0, 0.0, 4.0]
	_check(_runtime.validate_snapshot(far_owner) == &"route_out_of_owner_bounds",
		"The whole route footprint stays close enough to its owner cell for streaming")

	var post_ref := Reference.new(LEVEL_ID, POST_B_ID, Policy.BALANCE_ROPE_POST_ASSET)
	var after := _valid_snapshot()
	var moved_post: Dictionary = after.chunks[Vector2i(1, 0)].placements[0]
	moved_post.position_m = [1.0, 0.0, 5.0]
	var changes := _runtime.route_change_set_for_posts([post_ref], _valid_snapshot(), after)
	_check(changes.ok and changes.changed_cells == [Vector2i.ZERO]
		and changes.read_cells.has(Vector2i(1, 0)) and changes.bounds.size() == 2,
		"Post changes add route-owner rebuilds, endpoint reads, and old/new bounds")
	_check(not _runtime.route_geometry_matches(_valid_snapshot(), after,
		Reference.new(LEVEL_ID, ROUTE_ID, Policy.BALANCE_ROPE_ASSET)),
		"A moved linked post marks an unchanged route record for preview regeneration")
	var unchanged := _valid_snapshot()
	_check(_runtime.route_geometry_matches(unchanged, unchanged,
		Reference.new(LEVEL_ID, ROUTE_ID, Policy.BALANCE_ROPE_ASSET)),
		"An unchanged route keeps the same preview geometry")
	var before_delete := _valid_snapshot()
	var after_delete := _valid_snapshot()
	after_delete.chunks[Vector2i(1, 0)].placements.clear()
	var delete_changes := _runtime.route_change_set_for_posts(
		[post_ref], before_delete, after_delete)
	_check(delete_changes.ok and delete_changes.routes[0].after_record.is_empty()
		and delete_changes.changed_cells == [Vector2i.ZERO]
		and delete_changes.bounds.size() == 1,
		"Deleting a required endpoint prunes its route owner with the old bounds")
	var chained := _valid_snapshot()
	var chain_route: Dictionary = chained.chunks[Vector2i.ZERO].placements[0]
	var chain_post_a: Dictionary = chained.chunks[Vector2i.ZERO].placements[1]
	var chain_post_b: Dictionary = chained.chunks[Vector2i(1, 0)].placements[0]
	chain_post_a.position_m = [44.0, 0.0, 4.0]
	chain_post_b.position_m = [1.0, 0.0, 4.0]
	var chain_post_c := _placement(POST_C_ID, Policy.BALANCE_ROPE_POST_ASSET,
		Vector3(5.0, 0.0, 4.0))
	chained.chunks[Vector2i(1, 0)].placements.append(chain_post_c)
	var ordered_refs: Array = chain_route.feature_data.ordered_refs.duplicate()
	ordered_refs.append(Reference.new(LEVEL_ID, POST_C_ID,
		Policy.BALANCE_ROPE_POST_ASSET).to_wire_record())
	chain_route.feature_data.ordered_refs = ordered_refs
	var chain_runtime := Runtime.new() as WorldFixtureRuntime
	_world.add_child(chain_runtime)
	_check(chain_runtime.configure_world(_world, chained, 1).is_empty(),
		"A chained route is indexed before endpoint changes")
	var chain_after := chained.duplicate(true)
	chain_after.chunks[Vector2i(1, 0)].placements.remove_at(0)
	var invalid_remainder := chain_runtime.route_change_set_for_posts(
		[Reference.new(LEVEL_ID, POST_B_ID, Policy.BALANCE_ROPE_POST_ASSET)],
		chained, chain_after)
	_check(invalid_remainder.ok and invalid_remainder.routes.size() == 1
		and invalid_remainder.routes[0].after_record.is_empty(),
		"Deleting a middle post removes a route that would become out of bounds")
	chain_runtime.close()


func _make_chunk(chunk_name: String, cell: Vector2i) -> Node3D:
	var chunk := Node3D.new()
	chunk.name = chunk_name
	chunk.position = Vector3(float(cell.x) * 64.0, 0.0, float(cell.y) * 64.0)
	_world.add_child(chunk)
	return chunk


func _valid_snapshot() -> Dictionary:
	var post_a := _placement(POST_A_ID, Policy.BALANCE_ROPE_POST_ASSET, Vector3(61.0, 0.0, 4.0))
	var post_b := _placement(POST_B_ID, Policy.BALANCE_ROPE_POST_ASSET, Vector3(1.0, 0.0, 4.0))
	var route := _placement(ROUTE_ID, Policy.BALANCE_ROPE_ASSET, Vector3(63.0, 0.0, 4.0))
	route["feature_data"] = {
		"kind": String(Policy.BALANCE_ROPE_ROUTE_KIND),
		"ordered_refs": [
			Reference.new(LEVEL_ID, POST_A_ID, Policy.BALANCE_ROPE_POST_ASSET).to_wire_record(),
			Reference.new(LEVEL_ID, POST_B_ID, Policy.BALANCE_ROPE_POST_ASSET).to_wire_record(),
		],
	}
	return {
		"manifest": {"level_id": LEVEL_ID},
		"chunks": {
			Vector2i.ZERO: {"placements": [route, post_a]},
			Vector2i(1, 0): {"placements": [post_b]},
		},
	}


func _placement(placement_id: String, asset_id: StringName, position: Vector3,
		overrides: Dictionary = {}) -> Dictionary:
	return {
		"placement_id": placement_id,
		"asset_id": String(asset_id),
		"position_m": [position.x, position.y, position.z],
		"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0,
		"overrides": overrides.duplicate(true),
	}


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)
