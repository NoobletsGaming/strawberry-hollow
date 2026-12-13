extends "res://tests/sandboxed_test.gd"

const AdapterScript := preload("res://features/world_editor/placement_world_authoring_adapter.gd")
const OperationScript := preload("res://addons/sh_placement/types/sh_placement_operation.gd")
const Format := preload("res://addons/sh_world_format/world_format.gd")
const FixtureAdapterScript := preload("res://features/world_editor/fixtures/world_fixture_authoring_adapter.gd")
const FixtureRuntimeScript := preload("res://features/world_editor/fixtures/world_fixture_runtime.gd")
const FixturePolicy := preload("res://features/world_editor/fixtures/world_fixture_policy.gd")
const PlacementReference := preload("res://features/world_editor/types/world_placement_reference.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var adapter := AdapterScript.new() as PlacementWorldAuthoringAdapter
	var snapshot := _snapshot()
	var original_snapshot := snapshot.duplicate(true)
	var place := OperationScript.place(&"scenery.fungus_block",
		Vector3(63.8, 2.0, 32.0))
	var plan := adapter.build_patch_plan(place, snapshot)
	_check(plan != null and plan.feature_kind == &"placement",
		"placement preview becomes a typed feature patch")
	if plan == null:
		_finish()
		return
	_check(plan.changed_cells == [Vector2i(0, 0)]
		and plan.read_cells == [Vector2i(1, 0)],
		"cross-cell footprint retains the neighbour as read-only support")
	_check(plan.changed_chunks[Vector2i(0, 0)].placements.size() == 1
		and snapshot == original_snapshot,
		"building a placement patch leaves the workspace snapshot unchanged")
	var after := _apply_plan(snapshot, plan)
	_check(adapter.validate_patch(snapshot, after, plan).is_empty(),
		"trusted catalog assets validate without requiring a saved marker bump")
	var placed: Dictionary = after.chunks[Vector2i(0, 0)].placements[0]
	_check(Format.is_canonical_uuid(str(placed.placement_id))
		and is_equal_approx(float(placed.position_m[0]), 63.8)
		and is_equal_approx(float(placed.position_m[1]), 2.0),
		"new placement has durable identity and preserves ground contact")

	var stage_root := Node3D.new()
	root.add_child(stage_root)
	var lease: Variant = adapter.stage_patch(stage_root, snapshot, after, plan)
	_check(lease is Dictionary and is_instance_valid(lease.get("container")),
		"the game adapter stages a disposable candidate preview")
	if lease is Dictionary:
		var previews: Array[Node] = lease.container.get_children()
		var preview_node := previews[0] as ShPlacementPreview if not previews.is_empty() else null
		var collision_disabled := false
		if preview_node != null and preview_node.get_child_count() > 0:
			var collision := _find_collision_shape(preview_node)
			collision_disabled = collision == null or collision.disabled
		_check(collision_disabled, "candidate previews cannot contribute world collision")
		_check(adapter.commit_patch(stage_root, lease), "the candidate lease commits")
		adapter.finalize_patch(stage_root, lease)
		await process_frame
		_check(stage_root.get_child_count() == 0, "finalizing a lease releases its preview instance")
	stage_root.queue_free()

	var crossing_record := placed.duplicate(true)
	var moved_snapshot := _snapshot()
	moved_snapshot.chunks[Vector2i(0, 0)].placements.append(crossing_record)
	var move := OperationScript.transform_group([StringName(crossing_record.placement_id)],
		Vector3(1.0, 0.0, 0.0))
	var move_plan := adapter.build_patch_plan(move, moved_snapshot)
	_check(move_plan != null and move_plan.changed_cells == [Vector2i(0, 0), Vector2i(1, 0)],
		"a snapped transform transfers one placement between owner cells atomically")
	if move_plan != null:
		var moved := _apply_plan(moved_snapshot, move_plan)
		_check(moved.chunks[Vector2i(0, 0)].placements.is_empty()
			and moved.chunks[Vector2i(1, 0)].placements.size() == 1,
			"cross-cell movement preserves exactly one placement identity")

	var oak_plan := adapter.build_patch_plan(OperationScript.place(
		&"nature.tree.ancient_oak", Vector3(20.0, 0.0, 20.0)), snapshot)
	_check(oak_plan != null, "a newly curated complete tree can be previewed from a legacy world")
	if oak_plan != null:
		var oak_after := _apply_plan(snapshot, oak_plan)
		_check(adapter.validate_patch(snapshot, oak_after, oak_plan).is_empty(),
			"the catalog validates the complete tree and its saved footprint")

	await _verify_linked_route_placement_changes()

	_finish()


func _verify_linked_route_placement_changes() -> void:
	var route_world := Node3D.new()
	root.add_child(route_world)
	var runtime := FixtureRuntimeScript.new() as WorldFixtureRuntime
	route_world.add_child(runtime)
	var before := _route_snapshot()
	await process_frame
	_check(runtime.configure_world(route_world, before, 1).is_empty(),
		"the placement adapter test configures a four-cell linked route")
	var fixture_adapter := FixtureAdapterScript.new() as WorldFixtureAuthoringAdapter
	fixture_adapter.setup_runtime(runtime)
	var placement_adapter := AdapterScript.new() as PlacementWorldAuthoringAdapter
	placement_adapter.setup_fixture_adapter(fixture_adapter)
	var post_b_id := StringName("5b000000-0000-4000-8000-000000000004")
	var move := OperationScript.transform_group([post_b_id], Vector3(0.5, 0.0, 0.0))
	var plan := placement_adapter.build_patch_plan(move, before) \
		as WorldAuthoringEdits.PatchPlan
	_check(plan != null and plan.changed_cells == [Vector2i.ZERO, Vector2i(1, 0)]
		and plan.read_cells.has(Vector2i(1, 1)) and plan.read_cells.has(Vector2i(0, 1)),
		"moving a linked post rebuilds its route owner and readiness-checks unchanged endpoint cells")
	if plan != null:
		var after := _apply_plan(before, plan)
		var route_record: Dictionary = after.chunks[Vector2i.ZERO].placements[0]
		_check(route_record.feature_data.ordered_refs.size() == 4
			and runtime.validate_snapshot(after).is_empty(),
			"moving one post regenerates the same durable ordered route")
		var preview_root := Node3D.new()
		root.add_child(preview_root)
		var lease: Variant = placement_adapter.stage_patch(preview_root,
			before, after, plan)
		var ropes := preview_root.find_children("*", "BalanceRope", true, false)
		var route_preview := ropes[0] as BalanceRope if not ropes.is_empty() else null
		var route_reference := PlacementReference.new(
			StringName("5b000000-0000-4000-8000-000000000001"),
			StringName(str(route_record.placement_id)), FixturePolicy.BALANCE_ROPE_ASSET)
		var expected: Dictionary = runtime.route_geometry_for_reference(after, route_reference)
		var matches_after_snapshot: bool = lease is Dictionary and route_preview != null \
			and expected.get("ok", false) \
			and route_preview.geometry.points.size() == expected.points.size()
		if matches_after_snapshot:
			for index in route_preview.geometry.points.size():
				if not (route_preview.global_transform * route_preview.geometry.points[index]) \
						.is_equal_approx(expected.points[index]):
					matches_after_snapshot = false
					break
		_check(matches_after_snapshot,
			"the placement preview regenerates rope geometry from moved post transforms")
		if lease is Dictionary:
			placement_adapter.rollback_patch(preview_root, lease)
		preview_root.queue_free()
	var deletion := OperationScript.delete([post_b_id])
	var delete_plan := placement_adapter.build_patch_plan(deletion, before) \
		as WorldAuthoringEdits.PatchPlan
	var deleted := _apply_plan(before, delete_plan) if delete_plan != null else {}
	var surviving_routes: Array[Dictionary] = []
	if not deleted.is_empty():
		for placement: Dictionary in deleted.chunks[Vector2i.ZERO].placements:
			if str(placement.get("asset_id", "")) == String(FixturePolicy.BALANCE_ROPE_ASSET):
				surviving_routes.append(placement)
	_check(delete_plan != null and delete_plan.changed_cells.has(Vector2i.ZERO)
		and surviving_routes.size() == 1
		and surviving_routes[0].get("feature_data", {}).get("ordered_refs", []).size() == 3
		and runtime.validate_snapshot(deleted).is_empty(),
		"deleting a linked post atomically prunes its route link and rebuilds the owner cell")
	runtime.close()
	route_world.queue_free()
	await process_frame


func _route_snapshot() -> Dictionary:
	var level_id := "5b000000-0000-4000-8000-000000000001"
	var route_id := "5b000000-0000-4000-8000-000000000002"
	var post_ids := [
		"5b000000-0000-4000-8000-000000000003",
		"5b000000-0000-4000-8000-000000000004",
		"5b000000-0000-4000-8000-000000000005",
		"5b000000-0000-4000-8000-000000000006",
	]
	var records: Array[Dictionary] = []
	var cells := [Vector2i.ZERO, Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
	var positions := [Vector3(62.0, 0.0, 41.0), Vector3(2.0, 0.0, 41.0),
		Vector3(2.0, 0.0, 0.0), Vector3(62.0, 0.0, 0.0)]
	for index in post_ids.size():
		records.append(_placement(post_ids[index], String(FixturePolicy.BALANCE_ROPE_POST_ASSET),
			positions[index]))
	var ordered_refs: Array[Dictionary] = []
	for placement_id in post_ids:
		ordered_refs.append({"level_id": level_id, "placement_id": placement_id,
			"expected_asset_id": String(FixturePolicy.BALANCE_ROPE_POST_ASSET)})
	var route := _placement(route_id, String(FixturePolicy.BALANCE_ROPE_ASSET),
		positions[0])
	route["feature_data"] = {"kind": String(FixturePolicy.BALANCE_ROPE_ROUTE_KIND),
		"ordered_refs": ordered_refs}
	var chunks := {
		Vector2i.ZERO: {"placements": [route, records[0]]},
		Vector2i(1, 0): {"placements": [records[1]]},
		Vector2i(1, 1): {"placements": [records[2]]},
		Vector2i(0, 1): {"placements": [records[3]]},
	}
	return {"manifest": {"level_id": level_id,
		"bounds_cells": {"min": [0, 0], "max": [1, 1]}}, "chunks": chunks}


func _placement(placement_id: String, asset_id: String, position: Vector3) -> Dictionary:
	return {"placement_id": placement_id, "asset_id": asset_id,
		"position_m": [position.x, position.y, position.z],
		"rotation_xyzw": [0.0, 0.0, 0.0, 1.0], "scale": 1.0, "overrides": {}}


func _snapshot() -> Dictionary:
	var chunks: Dictionary = {}
	for cell: Vector2i in [Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1)]:
		chunks[cell] = {
			"cell": [cell.x, cell.y],
			"height_samples_m": [0.0],
			"placements": [],
		}
	return {
		"manifest": {
			"level_id": "fe2393fa-6c82-4e4c-993f-147bdf57fac8",
			"catalog": {"id": "sh.chibi", "major": 1, "min_minor": 0},
			"bounds_cells": {"min": [-1, -1], "max": [1, 1]},
		},
		"chunks": chunks,
	}


func _apply_plan(snapshot: Dictionary, plan: WorldAuthoringEdits.PatchPlan) -> Dictionary:
	var after := snapshot.duplicate(true)
	for cell: Vector2i in plan.changed_cells:
		after.chunks[cell] = plan.changed_chunks[cell].duplicate(true)
	return after


func _find_collision_shape(node: Node) -> CollisionShape3D:
	if node is CollisionShape3D:
		return node as CollisionShape3D
	for child: Node in node.get_children():
		var found := _find_collision_shape(child)
		if found != null:
			return found
	return null


func _finish() -> void:
	print("Placement authoring adapter: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
