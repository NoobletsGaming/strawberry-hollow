extends "res://tests/sandboxed_test.gd"

## Standalone transaction checks. Run in a scratch copy with:
## godot --headless --path <scratch> --script res://tests/world_authoring/edits/test_world_authoring_edits.gd

const EditsScript := preload("res://features/world_authoring/edits/world_authoring_edits.gd")
const CELL_SIZE := 64.0

var _checks := 0
var _failures := 0


class FakeAuthority extends RefCounted:
	var admitted := true


class Fixture extends RefCounted:
	var tree: SceneTree
	var authorized := true
	var ready := true
	var stage_ok := true
	var handoff_ok := true
	var rollback_ok := true
	var validation_reason: StringName = &""
	var active_leases := 0
	var staged := 0
	var handed_off := 0
	var rolled_back := 0
	var last_touched: Array[Vector2i] = []
	var last_changed: Array[Vector2i] = []
	var reentrant_edits: Variant
	var reentrant_expected: Variant
	var reentrant_authority: Variant
	var reentrant_code := -1
	var cancel_after_ready_token := 0
	var cancel_after_ready_authority: Variant
	var _next_lease := 1

	func bindings() -> Dictionary:
		return {
			"authorize": authorize,
			"cell_for_position": cell_for_position,
			"local_for_position": local_for_position,
			"world_for_position": world_for_position,
			"cell_in_scope": cell_in_scope,
			"footprint_local_bounds": footprint_local_bounds,
			"validate_move": validate_move,
			"validate_patch": validate_patch,
			"cells_ready": cells_ready,
			"stage_handoff": stage_handoff,
			"stage_patch": stage_patch,
			"commit_handoff": commit_handoff,
			"rollback_handoff": rollback_handoff,
			"max_footprint_cells": 128,
		}

	func authorize(authority: RefCounted, _operation: StringName, _placement_id: StringName) -> bool:
		return authorized and authority is FakeAuthority and authority.admitted

	func cell_for_position(position: Vector3) -> Vector2i:
		return Vector2i(floori(position.x / CELL_SIZE), floori(position.z / CELL_SIZE))

	func local_for_position(position: Vector3) -> Vector3:
		var cell := cell_for_position(position)
		return Vector3(position.x - float(cell.x) * CELL_SIZE, position.y,
			position.z - float(cell.y) * CELL_SIZE)

	func world_for_position(cell: Vector2i, local: Vector3) -> Vector3:
		return Vector3(float(cell.x) * CELL_SIZE + local.x, local.y,
			float(cell.y) * CELL_SIZE + local.z)

	func cell_in_scope(cell: Vector2i, manifest: Dictionary) -> bool:
		var bounds: Dictionary = manifest.get("bounds_cells", {})
		var minimum: Array = bounds.get("min", [-1, -1])
		var maximum: Array = bounds.get("max", [0, 0])
		return cell.x >= int(minimum[0]) and cell.y >= int(minimum[1]) \
			and cell.x <= int(maximum[0]) and cell.y <= int(maximum[1])

	func footprint_local_bounds(record: Dictionary) -> AABB:
		var asset_id := String(record.get("asset_id", ""))
		if asset_id == "scenery.wide":
			return AABB(Vector3(-512.0, 0.0, -512.0), Vector3(1024.0, 2.0, 1024.0))
		if asset_id == "scenery.edge":
			return AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 2.0, 2.0))
		return AABB(Vector3(-1.0, 0.0, -1.0), Vector3(2.0, 2.0, 2.0))

	func validate_move(
		_before: Dictionary,
		_after: Dictionary,
		_source: Vector2i,
		_destination: Vector2i,
		_touched: Array[Vector2i],
		_snapshot: Dictionary
	) -> StringName:
		return validation_reason

	func validate_patch(
		_feature_kind: StringName,
		_before_snapshot: Dictionary,
		_after_snapshot: Dictionary,
		_plan: EditsScript.PatchPlan
	) -> StringName:
		return validation_reason

	func cells_ready(_cells: Array[Vector2i]) -> bool:
		await tree.process_frame
		if cancel_after_ready_token > 0 and reentrant_edits != null:
			reentrant_edits.cancel_preview(cancel_after_ready_token, cancel_after_ready_authority)
			cancel_after_ready_token = 0
		return ready

	func stage_handoff(
		_before: Dictionary,
		_after: Dictionary,
		changed: Array[Vector2i],
		touched: Array[Vector2i]
	) -> Variant:
		if reentrant_edits != null:
			var nested: Variant = reentrant_edits.preview(
				EditsScript.MovePlacement.new(&"placement-a", Vector3(8.0, 0.0, 8.0)),
				reentrant_expected,
				reentrant_authority
			)
			reentrant_code = nested.code
			reentrant_edits = null
		if not stage_ok:
			return false
		last_changed = changed.duplicate()
		last_touched = touched.duplicate()
		staged += 1
		active_leases += 1
		var lease := {"id": _next_lease, "active": true}
		_next_lease += 1
		return lease

	func stage_patch(
		_before_snapshot: Dictionary,
		_after_snapshot: Dictionary,
		plan: EditsScript.PatchPlan
	) -> Variant:
		if not stage_ok:
			return false
		last_changed = plan.changed_cells
		last_touched = plan.touched_cells
		staged += 1
		active_leases += 1
		var lease := {"id": _next_lease, "active": true}
		_next_lease += 1
		return lease

	func commit_handoff(lease: Variant) -> bool:
		await tree.process_frame
		if not handoff_ok:
			return false
		if lease is Dictionary and bool(lease.get("active", false)):
			lease["active"] = false
			active_leases -= 1
		handed_off += 1
		return true

	func rollback_handoff(lease: Variant) -> bool:
		rolled_back += 1
		if not rollback_ok:
			return false
		if lease is Dictionary and bool(lease.get("active", false)):
			lease["active"] = false
			active_leases -= 1
		return true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _cross_origin_move_tracks_sparse_cells()
	await _footprint_bounds_are_inclusive_and_bounded()
	await _no_op_does_not_create_history()
	await _feature_patches_share_causal_history()
	await _feature_patch_same_cell_undo_is_causal()
	await _feature_patch_undo_preserves_other_cells()
	await _feature_patch_inverse_failures_are_retryable()
	await _undo_redo_is_one_inverse_receipt()
	await _cancel_and_faults_release_leases()
	await _reentrancy_and_pending_cancel_are_safe()
	await _stale_prepared_preview_cannot_overwrite()
	await _intervening_edit_invalidates_old_inverse()
	await _guest_cannot_commit()
	await _expired_bindings_fail_cleanly()
	await _save_ack_preserves_edits_after_capture()
	await _save_ack_invalidates_prepared_base()
	await _close_releases_previews_and_keeps_dirty_snapshot()
	print("=== WORLD AUTHORING EDITS: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _cross_origin_move_tracks_sparse_cells() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var heights_before: Variant = edits.snapshot().chunks[Vector2i(-1, 0)].height_samples_m
	var expected = edits.workspace_stamp()
	var preview_result = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), expected, authority)
	_check(preview_result.succeeded, "A move preview is accepted without mutating the workspace")
	_check(edits.dirty_cells().is_empty(), "Preview does not mark chunks dirty")
	var preview = preview_result.preview
	var four_cells: Array[Vector2i] = [
		Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 0)
	]
	_check(preview.touched_cells == four_cells, "Footprint spans all four signed quadrants around the origin")
	_check(preview.changed_cells == [Vector2i(-1, -1), Vector2i(0, 0)],
		"Only the two placement owner chunks are changed")
	var prepared = await edits.prepare_preview(preview.token, authority)
	_check(prepared.succeeded and preview.prepared, "Preparation awaits every touched cell")
	_check(edits.dirty_cells().is_empty(), "Prepared preview is still non-mutating")
	var applied = await edits.apply(preview.token, expected, authority)
	_check(applied.succeeded and applied.receipt != null, "Prepared move commits with a typed receipt")
	_check(_contains(edits.snapshot(), Vector2i(0, 0), &"placement-a"),
		"Cross-origin placement is owned by its new anchor cell")
	_check(not _contains(edits.snapshot(), Vector2i(-1, -1), &"placement-a"),
		"Cross-origin move removes its old owner record")
	_check(edits.dirty_cells() == [Vector2i(-1, -1), Vector2i(0, 0)],
		"Only changed chunks are dirty for persistence")
	_check(edits.snapshot().chunks[Vector2i(-1, 0)].height_samples_m == heights_before,
		"Untouched chunk terrain payload is preserved")
	_check(edits.snapshot().is_read_only()
		and edits.snapshot().chunks[Vector2i(-1, 0)].height_samples_m.is_read_only(),
		"Snapshots and shared terrain arrays are immutable at the caller boundary")
	_check(fixture.handed_off == 1 and fixture.active_leases == 0,
		"Successful handoff consumes its staged lease")


func _footprint_bounds_are_inclusive_and_bounded() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edge_world := _world_snapshot()
	var edge_record: Dictionary = edge_world.chunks[Vector2i(-1, -1)].placements[0]
	edge_record["asset_id"] = "scenery.edge"
	var edge_edits: Variant = _new_edits(fixture, edge_world)
	var edge = edge_edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(63.0, 0.0, 10.0)),
		edge_edits.workspace_stamp(), authority)
	var edge_cells: Array = edge.diagnostics.get("touched_cells", [])
	_check(edge.code == EditsScript.Code.OUT_OF_SCOPE and edge_cells.has(Vector2i(1, 0)),
		"A closed footprint includes the next cell when its maximum lands exactly on the seam")
	_check(edge_edits.dirty_cells().is_empty(), "Boundary validation failure does not mutate placements")

	var wide_world := _world_snapshot()
	var wide_record: Dictionary = wide_world.chunks[Vector2i(-1, -1)].placements[0]
	wide_record["asset_id"] = "scenery.wide"
	var wide_edits: Variant = _new_edits(fixture, wide_world)
	var wide = wide_edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)),
		wide_edits.workspace_stamp(), authority)
	_check(wide.code == EditsScript.Code.FOOTPRINT_TOO_LARGE,
		"An oversized asset footprint is rejected before cell enumeration")
	_check(int(wide.diagnostics.get("requested_cell_count", 0)) > 128
		and wide.diagnostics.has("world_bounds"),
		"Oversize result preserves bounds and requested-cell diagnostics")
	_check(wide_edits.dirty_cells().is_empty(), "Oversized preview creates no workspace changes")


func _no_op_does_not_create_history() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var stamp = edits.workspace_stamp()
	var result = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(-0.5, 0.0, -0.5)), stamp, authority)
	_check(result.code == EditsScript.Code.NO_OP and result.succeeded, "Same transform is a successful no-op")
	_check(edits.workspace_stamp().sequence == stamp.sequence, "No-op does not advance the workspace sequence")
	_check(edits.dirty_cells().is_empty(), "No-op does not dirty the source chunk")
	_check(fixture.staged == 0 and fixture.active_leases == 0, "No-op creates no preview lease")


func _feature_patches_share_causal_history() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot(true))
	var adapter := RefCounted.new()
	var changed_cell := Vector2i(-1, -1)

	var initial: Dictionary = edits.snapshot()
	var placement_chunk: Dictionary = initial.chunks[changed_cell].duplicate(true)
	for placement: Dictionary in placement_chunk.placements:
		if placement.placement_id == "placement-z":
			placement.scale = 1.25
	var placement_a: Variant = await _commit_patch(edits, authority, adapter, &"placement",
		{changed_cell: placement_chunk}, [])
	_check(placement_a.succeeded and placement_a.receipt.feature_kind == &"placement",
		"A typed placement patch commits to the shared receipt history")

	var after_placement: Dictionary = edits.snapshot()
	var terrain_chunk: Dictionary = after_placement.chunks[changed_cell].duplicate(true)
	var heights: Array = terrain_chunk.height_samples_m.duplicate()
	heights[1] = 77.0
	terrain_chunk.height_samples_m = heights
	var controls: Array = terrain_chunk.get("control_samples_u32", []).duplicate()
	controls[1] = 88
	terrain_chunk["control_samples_u32"] = controls
	var terrain_b: Variant = await _commit_patch(edits, authority, adapter, &"terrain",
		{changed_cell: terrain_chunk}, [])
	_check(terrain_b.succeeded and terrain_b.receipt.feature_kind == &"terrain",
		"A terrain patch commits beside the placement patch")

	var same_cell_after_terrain: Dictionary = edits.snapshot().chunks[changed_cell]
	_check(same_cell_after_terrain.height_samples_m[1] == 77.0
		and same_cell_after_terrain.control_samples_u32[1] == 88
		and _placement_scale(same_cell_after_terrain, &"placement-z") == 1.25,
		"Placement and multiple terrain channels coexist in one complete chunk")
	_check(terrain_b.receipt.before_chunks.is_read_only()
		and terrain_b.receipt.after_chunks.is_read_only()
		and terrain_b.receipt.after_chunks[changed_cell].height_samples_m.is_read_only(),
		"Patch receipts expose frozen full payloads without copying every read")

	var terrain_undo: Variant = await edits.apply_inverse(terrain_b.receipt.id,
		edits.workspace_stamp(), authority)
	var placement_undo: Variant = await edits.apply_inverse(placement_a.receipt.id,
		edits.workspace_stamp(), authority)
	var after_undo: Dictionary = edits.snapshot().chunks[changed_cell]
	_check(terrain_undo.succeeded and placement_undo.succeeded
		and after_undo.height_samples_m[1] == float(changed_cell.x)
		and after_undo.control_samples_u32[1] == 18
		and _placement_scale(after_undo, &"placement-z") == 1.0,
		"Undo restores every terrain channel then placement through the same history")

	var placement_redo: Variant = await edits.apply_inverse(placement_undo.receipt.id,
		edits.workspace_stamp(), authority)
	var terrain_redo: Variant = await edits.apply_inverse(terrain_undo.receipt.id,
		edits.workspace_stamp(), authority)
	var after_redo: Dictionary = edits.snapshot().chunks[changed_cell]
	_check(placement_redo.succeeded and terrain_redo.succeeded
		and _placement_scale(after_redo, &"placement-z") == 1.25
		and after_redo.height_samples_m[1] == 77.0
		and after_redo.control_samples_u32[1] == 88,
		"Redo restores every terrain channel and placement in reverse commit order")


func _feature_patch_same_cell_undo_is_causal() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot(true))
	var adapter := RefCounted.new()
	var cell := Vector2i(-1, -1)
	var initial: Dictionary = edits.snapshot()
	var first_chunk: Dictionary = initial.chunks[cell].duplicate(true)
	for placement: Dictionary in first_chunk.placements:
		if placement.placement_id == "placement-z":
			placement.scale = 1.5
	var first: Variant = await _commit_patch(edits, authority, adapter, &"placement",
		{cell: first_chunk}, [])
	var second_chunk: Dictionary = edits.snapshot().chunks[cell].duplicate(true)
	for placement: Dictionary in second_chunk.placements:
		if placement.placement_id == "placement-a":
			placement.scale = 1.75
	var second: Variant = await _commit_patch(edits, authority, adapter, &"placement",
		{cell: second_chunk}, [])
	var first_undo: Variant = await edits.apply_inverse(first.receipt.id,
		edits.workspace_stamp(), authority)
	_check(second.succeeded and first_undo.code == EditsScript.Code.INVERSE_CONFLICT,
		"A same-cell patch cannot be undone across a later cell write")
	var second_undo: Variant = await edits.apply_inverse(second.receipt.id,
		edits.workspace_stamp(), authority)
	first_undo = await edits.apply_inverse(first.receipt.id,
		edits.workspace_stamp(), authority)
	var after_undo: Dictionary = edits.snapshot().chunks[cell]
	_check(second_undo.succeeded and first_undo.succeeded
		and _placement_scale(after_undo, &"placement-z") == 1.0
		and _placement_scale(after_undo, &"placement-a") == 1.0,
		"Undoing same-cell patches in reverse order restores their complete payloads")
	var first_redo: Variant = await edits.apply_inverse(first_undo.receipt.id,
		edits.workspace_stamp(), authority)
	var second_redo: Variant = await edits.apply_inverse(second_undo.receipt.id,
		edits.workspace_stamp(), authority)
	var after_redo: Dictionary = edits.snapshot().chunks[cell]
	_check(first_redo.succeeded and second_redo.succeeded
		and _placement_scale(after_redo, &"placement-z") == 1.5
		and _placement_scale(after_redo, &"placement-a") == 1.75,
		"Redo follows the same causal order and restores both records")


func _feature_patch_undo_preserves_other_cells() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot(true))
	var adapter := RefCounted.new()
	var first_cell := Vector2i(-1, -1)
	var second_cell := Vector2i(-1, 0)
	var first_chunk: Dictionary = edits.snapshot().chunks[first_cell].duplicate(true)
	for placement: Dictionary in first_chunk.placements:
		if placement.placement_id == "placement-z":
			placement.scale = 1.5
	var first: Variant = await _commit_patch(edits, authority, adapter, &"placement",
		{first_cell: first_chunk}, [])
	var second_chunk: Dictionary = edits.snapshot().chunks[second_cell].duplicate(true)
	for placement: Dictionary in second_chunk.placements:
		if placement.placement_id == "placement-b":
			placement.scale = 1.75
	var second: Variant = await _commit_patch(edits, authority, adapter, &"placement",
		{second_cell: second_chunk}, [])
	var first_undo: Variant = await edits.apply_inverse(first.receipt.id,
		edits.workspace_stamp(), authority)
	_check(first.succeeded and second.succeeded and first_undo.succeeded
		and _placement_scale(edits.snapshot().chunks[second_cell], &"placement-b") == 1.75,
		"Undo restores a changed cell while preserving a later write in another cell")
	var second_undo: Variant = await edits.apply_inverse(second.receipt.id,
		edits.workspace_stamp(), authority)
	_check(second_undo.succeeded
		and _placement_scale(edits.snapshot().chunks[second_cell], &"placement-b") == 1.0,
		"An unaffected later cell remains independently undoable")


func _feature_patch_inverse_failures_are_retryable() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var adapter := RefCounted.new()
	var cell := Vector2i(-1, -1)
	var changed_chunk: Dictionary = edits.snapshot().chunks[cell].duplicate(true)
	changed_chunk.placements[0].scale = 1.25
	var committed: Variant = await _commit_patch(edits, authority, adapter, &"placement",
		{cell: changed_chunk}, [])
	authority.admitted = false
	var denied: Variant = await edits.apply_inverse(committed.receipt.id,
		edits.workspace_stamp(), authority)
	authority.admitted = true
	fixture.stage_ok = false
	var stage_failed: Variant = await edits.apply_inverse(committed.receipt.id,
		edits.workspace_stamp(), authority)
	fixture.stage_ok = true
	var retried: Variant = await edits.apply_inverse(committed.receipt.id,
		edits.workspace_stamp(), authority)
	var redone: Variant = await edits.apply_inverse(retried.receipt.id,
		edits.workspace_stamp(), authority)
	_check(denied.code == EditsScript.Code.NOT_AUTHORIZED
		and stage_failed.code == EditsScript.Code.STAGE_FAILED
		and retried.succeeded and redone.succeeded,
		"Authorization and stage failures leave a patch receipt available for retry and redo")


func _undo_redo_is_one_inverse_receipt() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var initial_stamp = edits.workspace_stamp()
	var move = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), initial_stamp, authority)
	await edits.prepare_preview(move.preview.token, authority)
	var committed = await edits.apply(move.preview.token, initial_stamp, authority)
	var undo = await edits.apply_inverse(committed.receipt.id, edits.workspace_stamp(), authority)
	_check(undo.succeeded and _contains(edits.snapshot(), Vector2i(-1, -1), &"placement-a"),
		"Inverse restores the stable ID to its original chunk")
	_check(edits.dirty_cells().is_empty(), "Undo to saved content clears placement chunk dirtiness")
	var redo = await edits.apply_inverse(undo.receipt.id, edits.workspace_stamp(), authority)
	_check(redo.succeeded and _contains(edits.snapshot(), Vector2i(0, 0), &"placement-a"),
		"Inverting the undo receipt redoes the move")
	var old_undo = await edits.apply_inverse(committed.receipt.id, edits.workspace_stamp(), authority)
	_check(old_undo.code == EditsScript.Code.INVERSE_CONFLICT,
		"A previously valid receipt cannot overwrite a later move of its placement")


func _cancel_and_faults_release_leases() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var start_stamp = edits.workspace_stamp()
	var pending = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), start_stamp, authority)
	await edits.prepare_preview(pending.preview.token, authority)
	edits.cancel_preview(pending.preview.token, authority)
	_check(fixture.active_leases == 0 and fixture.rolled_back == 1, "Cancel releases a prepared lease")
	_check(edits.dirty_cells().is_empty(), "Cancel leaves workspace data unchanged")

	fixture.ready = false
	var not_ready = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), edits.workspace_stamp(), authority)
	var readiness_result = await edits.prepare_preview(not_ready.preview.token, authority)
	_check(readiness_result.code == EditsScript.Code.READINESS_FAILED,
		"Readiness failure rejects preparation")
	_check(fixture.active_leases == 0 and edits.dirty_cells().is_empty(),
		"Readiness failure holds no lease and writes no data")
	edits.cancel_preview(not_ready.preview.token, authority)

	fixture.ready = true
	fixture.stage_ok = false
	var no_stage = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), edits.workspace_stamp(), authority)
	var stage_result = await edits.prepare_preview(no_stage.preview.token, authority)
	_check(stage_result.code == EditsScript.Code.STAGE_FAILED,
		"Injected scene staging failure is reported")
	_check(fixture.active_leases == 0 and edits.dirty_cells().is_empty(),
		"Staging failure leaves records and leases unchanged")
	edits.cancel_preview(no_stage.preview.token, authority)

	fixture.stage_ok = true
	fixture.handoff_ok = false
	var no_handoff = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), edits.workspace_stamp(), authority)
	await edits.prepare_preview(no_handoff.preview.token, authority)
	var handoff_result = await edits.apply(no_handoff.preview.token, edits.workspace_stamp(), authority)
	_check(handoff_result.code == EditsScript.Code.HANDOFF_FAILED,
		"Injected handoff commit failure is reported")
	_check(fixture.active_leases == 0 and edits.dirty_cells().is_empty()
		and _contains(edits.snapshot(), Vector2i(-1, -1), &"placement-a"),
		"Failed handoff rolls back its lease without partial data")


func _stale_prepared_preview_cannot_overwrite() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var old_stamp = edits.workspace_stamp()
	var first = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), old_stamp, authority)
	await edits.prepare_preview(first.preview.token, authority)
	var second_stamp = edits.workspace_stamp()
	var second = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(1.5, 0.0, 1.5)), second_stamp, authority)
	await edits.prepare_preview(second.preview.token, authority)
	var accepted = await edits.apply(second.preview.token, second_stamp, authority)
	var stale = await edits.apply(first.preview.token, old_stamp, authority)
	_check(accepted.succeeded and stale.code == EditsScript.Code.STALE,
		"A later accepted move invalidates an older prepared edit")
	_check(fixture.active_leases == 0 and _contains(edits.snapshot(), Vector2i(0, 0), &"placement-a"),
		"Stale application rolls back its lease and preserves the newer record")
	var old_receipt_id: int = accepted.receipt.id
	var new_fixture := _fixture()
	var new_workspace: Variant = _new_edits(new_fixture, _world_snapshot())
	var new_pending = new_workspace.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(1.5, 0.0, 1.5)),
		new_workspace.workspace_stamp(), authority)
	_check(first.preview.token != new_pending.preview.token
		and old_stamp.workspace_epoch != new_workspace.workspace_stamp().workspace_epoch,
		"Preview tokens and stamps cannot alias a reset workspace")
	await new_workspace.prepare_preview(new_pending.preview.token, authority)
	var new_applied = await new_workspace.apply(new_pending.preview.token,
		new_workspace.workspace_stamp(), authority)
	_check(new_applied.receipt.id != old_receipt_id,
		"Receipt IDs remain unique across reset workspaces")
	var foreign_inverse = await new_workspace.apply_inverse(old_receipt_id,
		new_workspace.workspace_stamp(), authority)
	_check(foreign_inverse.code == EditsScript.Code.INVALID_RECEIPT,
		"A prior workspace receipt cannot target the new workspace")


func _reentrancy_and_pending_cancel_are_safe() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var expected = edits.workspace_stamp()
	var pending = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), expected, authority)
	fixture.reentrant_edits = edits
	fixture.reentrant_expected = expected
	fixture.reentrant_authority = authority
	var prepared = await edits.prepare_preview(pending.preview.token, authority)
	_check(prepared.succeeded and fixture.reentrant_code == EditsScript.Code.BUSY,
		"A staged callback cannot reenter and mutate the active transaction")
	edits.cancel_preview(pending.preview.token, authority)
	_check(fixture.active_leases == 0, "Reentrant callback test releases the staged lease")

	var cancel_pending = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(1.5, 0.0, 1.5)), edits.workspace_stamp(), authority)
	fixture.cancel_after_ready_token = cancel_pending.preview.token
	fixture.cancel_after_ready_authority = authority
	fixture.reentrant_edits = edits
	var cancelled = await edits.prepare_preview(cancel_pending.preview.token, authority)
	_check(cancelled.code == EditsScript.Code.PREVIEW_CANCELLED,
		"Cancellation while readiness is awaited is observed before staging")
	_check(fixture.active_leases == 0 and edits.dirty_cells().is_empty(),
		"Cancelled async preparation leaves no lease or partial workspace write")


func _intervening_edit_invalidates_old_inverse() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var world := _world_snapshot(true)
	var a_chunk: Dictionary = world.chunks[Vector2i(-1, -1)]
	var a_placements: Array = a_chunk.placements
	a_placements[0].position_m = [20.0, 0.0, 20.0]
	var edits: Variant = _new_edits(fixture, world)
	var first_stamp = edits.workspace_stamp()
	var first = await _move(edits, authority, &"placement-a", Vector3(-40.0, 0.0, -40.0), first_stamp)
	var second_stamp = edits.workspace_stamp()
	var second = await _move(edits, authority, &"placement-b", Vector3(-30.0, 0.0, 10.0), second_stamp)
	var preserved_undo = await edits.apply_inverse(first.receipt.id, edits.workspace_stamp(), authority)
	_check(second.succeeded and preserved_undo.succeeded,
		"A non-overlapping intervening edit does not block the first designer's undo")
	_check(_contains(edits.snapshot(), Vector2i(-1, -1), &"placement-a")
		and _contains(edits.snapshot(), Vector2i(-1, 0), &"placement-b"),
		"Undo restores only its placement and keeps the later edit")
	var repeated = await edits.apply_inverse(first.receipt.id, edits.workspace_stamp(), authority)
	_check(repeated.code == EditsScript.Code.INVERSE_CONFLICT,
		"Cell and record versions prevent replaying the same old inverse")


func _guest_cannot_commit() -> void:
	var fixture := _fixture()
	var guest := FakeAuthority.new()
	guest.admitted = false
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var result = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), edits.workspace_stamp(), guest)
	_check(result.code == EditsScript.Code.NOT_AUTHORIZED, "Guest authority is rejected before preview")
	_check(edits.dirty_cells().is_empty() and fixture.staged == 0, "Guest attempt has no workspace or scene effects")

	guest.admitted = true
	var pending = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), edits.workspace_stamp(), guest)
	await edits.prepare_preview(pending.preview.token, guest)
	fixture.authorized = false
	var denied = await edits.apply(pending.preview.token, edits.workspace_stamp(), guest)
	_check(denied.code == EditsScript.Code.NOT_AUTHORIZED and fixture.active_leases == 0,
		"Authority is checked again at commit and releases a prepared lease")
	_check(edits.dirty_cells().is_empty(), "Revoked authority cannot commit data")


func _expired_bindings_fail_cleanly() -> void:
	var fixture: Variant = _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	fixture = null
	await process_frame
	var result = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)),
		edits.workspace_stamp(), authority)
	_check(result.code == EditsScript.Code.BINDINGS_EXPIRED,
		"An expired Chibi callback owner produces a typed failure instead of a null call")
	_check(edits.dirty_cells().is_empty(), "Expired callbacks cannot mutate or save the snapshot")


func _save_ack_preserves_edits_after_capture() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot(true))
	var first = await _move(edits, authority, &"placement-a", Vector3(0.5, 0.0, 0.5), edits.workspace_stamp())
	var captured = edits.capture_snapshot()
	var second = await _move(edits, authority, &"placement-b", Vector3(1.5, 0.0, 1.5), edits.workspace_stamp())
	var saved = edits.mark_saved(captured, &"revision-next")
	_check(first.succeeded and second.succeeded and saved.succeeded, "Captured save receipt can be acknowledged")
	_check(edits.snapshot().manifest.revision_id == "revision-next", "Save acknowledgment updates the working base revision")
	_check(edits.workspace_stamp().base_revision_id == &"revision-next", "Save ack advances the optimistic base")
	_check(edits.dirty_cells() == [Vector2i(-1, 0), Vector2i(0, 0)],
		"Edits made after the captured write remain represented as dirty chunks")
	var old_ack = edits.mark_saved(captured, &"revision-too-old")
	_check(old_ack.code == EditsScript.Code.STALE_SAVE, "Repeated or out-of-order save ack cannot regress the base")


func _save_ack_invalidates_prepared_base() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var committed = await _move(edits, authority, &"placement-a", Vector3(0.5, 0.0, 0.5), edits.workspace_stamp())
	var stale_preview = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(1.5, 0.0, 1.5)),
		edits.workspace_stamp(), authority)
	var prepared = await edits.prepare_preview(stale_preview.preview.token, authority)
	var captured = edits.capture_snapshot()
	var acknowledged = edits.mark_saved(captured, &"revision-saved")
	var apply_result = await edits.apply(stale_preview.preview.token, edits.workspace_stamp(), authority)
	_check(committed.succeeded and prepared.succeeded and acknowledged.succeeded,
		"Save can advance the base while a separately prepared preview is staged")
	_check(apply_result.code == EditsScript.Code.STALE and fixture.active_leases == 0,
		"An acknowledged new base invalidates old preview tokens and releases their leases")
	_check(edits.dirty_cells().is_empty()
		and _contains(edits.snapshot(), Vector2i(0, 0), &"placement-a"),
		"Stale preview cleanup keeps the saved workspace intact")


func _close_releases_previews_and_keeps_dirty_snapshot() -> void:
	var fixture := _fixture()
	var authority := FakeAuthority.new()
	var edits: Variant = _new_edits(fixture, _world_snapshot())
	var pending = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(0.5, 0.0, 0.5)), edits.workspace_stamp(), authority)
	await edits.prepare_preview(pending.preview.token, authority)
	edits.close()
	_check(fixture.active_leases == 0 and fixture.rolled_back == 1, "Closing the world releases staged leases")
	_check(not edits.snapshot().is_empty() and edits.dirty_cells().is_empty(), "Closed core keeps readable clean data")
	var after_close = edits.preview(
		EditsScript.MovePlacement.new(&"placement-a", Vector3(1.5, 0.0, 1.5)), edits.workspace_stamp(), authority)
	_check(after_close.code == EditsScript.Code.CLOSED, "Closed core rejects new transactions")


func _move(edits: Variant, authority: FakeAuthority, id: StringName, target: Vector3, expected: Variant) -> Variant:
	var pending = edits.preview(EditsScript.MovePlacement.new(id, target), expected, authority)
	if not pending.succeeded:
		return pending
	var ready = await edits.prepare_preview(pending.preview.token, authority)
	if not ready.succeeded:
		return ready
	return await edits.apply(pending.preview.token, expected, authority)


func _commit_patch(
	edits: Variant,
	authority: FakeAuthority,
	adapter: RefCounted,
	kind: StringName,
	changed_chunks: Dictionary,
	read_cells: Array[Vector2i]
) -> Variant:
	var plan := EditsScript.PatchPlan.new(kind, changed_chunks, read_cells)
	plan._bind_adapter(adapter)
	var expected = edits.workspace_stamp()
	var pending = edits.preview_patch(plan, expected, authority)
	if not pending.succeeded:
		printerr("Patch preview failed: ", pending.reason, " ", pending.diagnostics)
		return pending
	var ready = await edits.prepare_preview(pending.preview.token, authority)
	if not ready.succeeded:
		printerr("Patch prepare failed: ", ready.reason, " ", ready.diagnostics)
		return ready
	var applied: Variant = await edits.apply(pending.preview.token, expected, authority)
	if not applied.succeeded:
		printerr("Patch apply failed: ", applied.reason, " ", applied.diagnostics)
	return applied


func _fixture() -> Fixture:
	var value := Fixture.new()
	value.tree = self
	return value


func _new_edits(fixture: Fixture, snapshot: Dictionary) -> Variant:
	var edits = EditsScript.new()
	var result = edits.bind(snapshot, fixture.bindings())
	if not result.ok:
		printerr("Bind failed: ", result.code, " ", result.detail, " ", result.diagnostics)
	_check(result.succeeded, "Minimal SHWorldFormat snapshot binds without a loader dependency")
	return edits


func _world_snapshot(include_second := false) -> Dictionary:
	var cells: Array[Vector2i] = [
		Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 0)
	]
	var chunks: Dictionary = {}
	for cell: Vector2i in cells:
		var placements: Array = []
		if cell == Vector2i(-1, -1):
			placements.append(_placement("placement-a", 63.5, 63.5, "scenery.small"))
			placements.append(_placement("placement-z", 30.0, 30.0, "scenery.small"))
		if include_second and cell == Vector2i(-1, 0):
			placements.append(_placement("placement-b", 63.5, 1.5, "scenery.small"))
		chunks[cell] = {
			"cell": [cell.x, cell.y],
			"height_samples_m": [float(cell.x), float(cell.y), 4.0, 5.0],
			"control_samples_u32": [17, 18, 19, 20],
			"placements": placements,
		}
	return {
		"manifest": {
			"format": "sh_world",
			"schema_version": 1,
			"level_id": "world-a",
			"revision_id": "revision-a",
			"bounds_cells": {"min": [-1, -1], "max": [0, 0]},
		},
		"chunks": chunks,
	}


func _placement(id: String, local_x: float, local_z: float, asset_id: String) -> Dictionary:
	return {
		"placement_id": id,
		"asset_id": asset_id,
		"position_m": [local_x, 0.0, local_z],
		"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0,
		"overrides": {},
	}


func _contains(snapshot: Dictionary, cell: Vector2i, id: StringName) -> bool:
	var chunk: Dictionary = snapshot.chunks.get(cell, {})
	for placement: Dictionary in chunk.get("placements", []):
		if StringName(placement.get("placement_id", "")) == id:
			return true
	return false


func _placement_scale(chunk: Dictionary, id: StringName) -> float:
	for placement: Dictionary in chunk.get("placements", []):
		if StringName(placement.get("placement_id", "")) == id:
			return float(placement.get("scale", 1.0))
	return -1.0


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
