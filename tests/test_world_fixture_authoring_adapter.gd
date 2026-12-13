extends "res://tests/sandboxed_test.gd"

const AdapterScript := preload("res://features/world_editor/fixtures/world_fixture_authoring_adapter.gd")
const RuntimeScript := preload("res://features/world_editor/fixtures/world_fixture_runtime.gd")
const IntentScript := preload("res://features/world_editor/fixtures/world_fixture_intent.gd")
const Policy := preload("res://features/world_editor/fixtures/world_fixture_policy.gd")
const Reference := preload("res://features/world_editor/types/world_placement_reference.gd")
const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")
const PostScene := preload("res://features/stations/balance_rope/balance_rope_post.tscn")

const LEVEL_ID := "9a000000-0000-4000-8000-000000000001"
const BEAM_ID := "9a000000-0000-4000-8000-000000000002"
const BRIDGE_ID := "9a000000-0000-4000-8000-000000000003"
const OTHER_ID := "9a000000-0000-4000-8000-000000000004"
const POST_A_ID := "9a000000-0000-4000-8000-000000000005"
const POST_B_ID := "9a000000-0000-4000-8000-000000000006"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	world.name = "FixtureAuthoringAdapterProbe"
	root.add_child(world)
	var runtime := RuntimeScript.new() as WorldFixtureRuntime
	runtime.name = "WorldFixtureRuntime"
	world.add_child(runtime)
	await process_frame
	var before := _snapshot()
	_check(runtime.configure_world(world, before, 1).is_empty(),
		"A validated fixture snapshot configures for adapter preview")
	_mount_post_views(world, runtime, before)
	var adapter := AdapterScript.new() as WorldAuthoringFeatureAdapter
	adapter.call("setup_runtime", runtime)
	var beam_ref := Reference.new(LEVEL_ID, BEAM_ID, Policy.BALANCE_BEAM_ASSET)
	var intent := IntentScript.set_balance_beam_setting(
		beam_ref, Policy.BalanceBeamSetting.LENGTH, 9.0)
	_check(adapter.accepts_intent(intent), "The registered fixture adapter accepts only its typed intent")
	var plan := adapter.build_patch_plan(intent, before) as WorldAuthoringEdits.PatchPlan
	_check(plan != null and plan.changed_cells == [Vector2i.ZERO]
		and plan.bounds.size() == 2,
		"A beam setting becomes one complete owner-chunk patch with old and new bounds")
	if plan != null:
		var after := _snapshot_after(before, plan)
		_check(adapter.validate_patch(before, after, plan).is_empty(),
			"The fixture patch validates against the composed runtime policy")
		var lease: Variant = adapter.stage_patch(world, before, after, plan)
		_check(lease is Dictionary and is_instance_valid(lease.get("container")),
			"A beam change stages its ghost through the feature lease")
		if lease is Dictionary:
			var preview_container := lease.container as Node3D
			_check(preview_container.get_child_count() == 1
				and preview_container.get_child(0) is ParkourBalanceBeam,
				"The preview uses the reusable beam scene with tuned values")
			_check(adapter.commit_patch(world, lease),
				"The prepared fixture preview participates in the shared atomic handoff")
			adapter.finalize_patch(world, lease)
		await process_frame

	var post_a_ref := Reference.new(LEVEL_ID, POST_A_ID, Policy.BALANCE_ROPE_POST_ASSET)
	var post_b_ref := Reference.new(LEVEL_ID, POST_B_ID, Policy.BALANCE_ROPE_POST_ASSET)
	var create_route := IntentScript.create_balance_rope_route([post_a_ref, post_b_ref])
	var route_plan := adapter.build_patch_plan(create_route, before) as WorldAuthoringEdits.PatchPlan
	_check(route_plan != null and route_plan.changed_cells == [Vector2i.ZERO]
		and route_plan.read_cells.has(Vector2i(1, 0)),
		"Connecting selected posts creates a route in the first post owner cell and reads its endpoint cell")
	if route_plan != null:
		var route_after := _snapshot_after(before, route_plan)
		var new_route: Dictionary = route_after.chunks[Vector2i.ZERO].placements.back()
		_check(WorldFormat.is_canonical_uuid(new_route.placement_id)
			and new_route.asset_id == String(Policy.BALANCE_ROPE_ASSET)
			and new_route.feature_data.ordered_refs.size() == 2,
			"The new route ID and typed links are authored atomically in its owner chunk")
		var route_lease: Variant = adapter.stage_patch(world, before, route_after, route_plan)
		_check(route_lease is Dictionary,
			"The linked route can prepare a transient preview from durable post records")
		if route_lease is Dictionary:
			var route_preview := route_lease.container as Node3D
			_check(not route_preview.find_children("RopeGeometry", "Node3D", true, false).is_empty(),
				"The route preview generates rope geometry across its endpoint cells")
			adapter.rollback_patch(world, route_lease)
		var route_record: Dictionary = route_after.chunks[Vector2i.ZERO].placements.back()
		var route_reference := Reference.new(LEVEL_ID,
			StringName(str(route_record.placement_id)), Policy.BALANCE_ROPE_ASSET)
		var moved_route_after := route_after.duplicate(true)
		moved_route_after.chunks[Vector2i(1, 0)].placements[0].position_m[0] = 2.0
		var moved_route_lease: Variant = adapter.stage_patch(world, route_after,
			moved_route_after, route_plan)
		_check(moved_route_lease is Dictionary,
			"A linked-post move can stage a regenerated route from its after snapshot")
		if moved_route_lease is Dictionary:
			var moved_container := moved_route_lease.container as Node3D
			var moved_preview: BalanceRope
			for child: Node in moved_container.get_children():
				if child is BalanceRope:
					moved_preview = child as BalanceRope
					break
			var expected_geometry: Dictionary = runtime.route_geometry_for_reference(
				moved_route_after, route_reference)
			var matches_after_snapshot: bool = moved_preview != null \
				and expected_geometry.get("ok", false) \
				and moved_preview.geometry.points.size() == expected_geometry.points.size()
			if matches_after_snapshot:
				for index in moved_preview.geometry.points.size():
					var actual_world := moved_preview.global_transform \
						* moved_preview.geometry.points[index]
					if not actual_world.is_equal_approx(expected_geometry.points[index]):
						matches_after_snapshot = false
						break
			_check(matches_after_snapshot,
				"The rope preview snaps to moved post transforms instead of stale live views")
			adapter.rollback_patch(world, moved_route_lease)

	var bridge_ref := Reference.new(LEVEL_ID, BRIDGE_ID, Policy.STATIC_BRIDGE_ASSET)
	var bridge_intent := IntentScript.set_bridge_collision_mode(
		bridge_ref, Policy.CollisionMode.MESH_GENERATED)
	var bridge_plan := adapter.build_patch_plan(bridge_intent, before) as WorldAuthoringEdits.PatchPlan
	if bridge_plan != null:
		var bridge_after := _snapshot_after(before, bridge_plan)
		var bridge_lease: Variant = adapter.stage_patch(world, before, bridge_after, bridge_plan)
		_check(bridge_lease is Dictionary,
			"An approved static bridge can prepare its generated collision preview")
		if bridge_lease is Dictionary:
			var preview_container := bridge_lease.container as Node3D
			_check(not preview_container.find_children("GeneratedMeshCollisionPreview",
				"MeshInstance3D", true, false).is_empty(),
				"The per-instance generated surface appears in the bridge preview")
			adapter.rollback_patch(world, bridge_lease)
	else:
		_check(false, "The bridge collision intent builds a typed patch")

	runtime.close()
	world.free()
	await process_frame
	print("World fixture authoring adapter check: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _snapshot() -> Dictionary:
	var placements: Array[Dictionary] = [
		_placement(BEAM_ID, Policy.BALANCE_BEAM_ASSET, {"beam_length": 8.0}),
		_placement(BRIDGE_ID, Policy.STATIC_BRIDGE_ASSET, {}),
		_placement(OTHER_ID, &"scenery.fungus_block", {}),
		_placement(POST_A_ID, Policy.BALANCE_ROPE_POST_ASSET, {}),
	]
	var distant_posts: Array[Dictionary] = [
		_placement(POST_B_ID, Policy.BALANCE_ROPE_POST_ASSET, {}),
	]
	distant_posts[0]["position_m"] = [1.0, 0.0, 4.0]
	placements[3]["position_m"] = [61.0, 0.0, 4.0]
	return {
		"manifest": {"level_id": LEVEL_ID},
		"chunks": {
			Vector2i.ZERO: {"placements": placements},
			Vector2i(1, 0): {"placements": distant_posts},
		},
	}


func _mount_post_views(world: Node3D, runtime: WorldFixtureRuntime,
		snapshot: Dictionary) -> void:
	for cell: Vector2i in [Vector2i.ZERO, Vector2i(1, 0)]:
		var chunk := Node3D.new()
		chunk.name = "PostCell_%d" % cell.x
		chunk.position = Vector3(float(cell.x) * 64.0, 0.0, float(cell.y) * 64.0)
		world.add_child(chunk)
		var placements: Array = snapshot.chunks[cell].placements
		for record: Dictionary in placements:
			if str(record.asset_id) != String(Policy.BALANCE_ROPE_POST_ASSET):
				continue
			var post := PostScene.instantiate() as BalanceRopePost
			post.position = Vector3(float(record.position_m[0]),
				float(record.position_m[1]), float(record.position_m[2]))
			post.set_meta(&"world_placement_record", record.duplicate(true))
			chunk.add_child(post)
		runtime._on_chunk_activated(cell, chunk)


func _snapshot_after(before: Dictionary, plan: WorldAuthoringEdits.PatchPlan) -> Dictionary:
	var after := before.duplicate(false)
	var chunks: Dictionary = before.chunks.duplicate(false)
	for cell: Vector2i in plan.changed_chunks:
		chunks[cell] = plan.changed_chunks[cell]
	after["chunks"] = chunks
	return after


func _placement(placement_id: String, asset_id: StringName,
		overrides: Dictionary) -> Dictionary:
	return {
		"placement_id": placement_id,
		"asset_id": String(asset_id),
	"position_m": [4.0 if placement_id == OTHER_ID else 0.0, 0.0, 0.0],
		"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0,
		"overrides": overrides,
	}


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)
