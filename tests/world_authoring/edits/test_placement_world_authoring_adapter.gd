extends "res://tests/sandboxed_test.gd"

const AdapterScript := preload("res://features/world_editor/placement_world_authoring_adapter.gd")
const OperationScript := preload("res://addons/sh_placement/types/sh_placement_operation.gd")
const Format := preload("res://addons/sh_world_format/world_format.gd")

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

	_finish()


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
