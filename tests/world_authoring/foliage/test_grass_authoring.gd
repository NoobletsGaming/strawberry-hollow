extends "res://tests/sandboxed_test.gd"

const Adapter := preload("res://features/vegetation/brush_authoring/foliage_world_authoring_adapter.gd")
const Intent := preload("res://features/vegetation/brush_authoring/foliage_stroke_intent.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var adapter := Adapter.new() as FoliageWorldAuthoringAdapter
	var before := _snapshot()
	var paint := _stroke(Intent.Operation.PAINT, "00000000-0000-4000-8000-000000000251")
	var plan := adapter.build_patch_plan(paint, before)
	_check(plan != null, "Grass paint produces a plan")
	if plan == null:
		_finish()
		return
	var after := _apply(before, plan)
	_check(plan.changed_cells.has(Vector2i(-1, 0)) and plan.changed_cells.has(Vector2i(0, 0)), "Signed cells are both painted")
	_check(adapter.validate_patch(before, after, plan).is_empty(), "Paint validates")
	var picked := adapter.grass_patch_at(after, Vector3(-0.25, 0, 0.25))
	_check(not picked.is_empty() and picked.density == 56, "Pick returns settings at a covered site")
	_check(adapter.grass_patch_at(after, Vector3(15, 0, 15)).is_empty(), "Pick rejects uncovered sites")
	var repeated := adapter.build_patch_plan(paint, before)
	_check(repeated != null and repeated.changed_chunks == plan.changed_chunks, "Paint is deterministic")
	_check(adapter.build_patch_plan(paint, after) == null, "Painting occupied grass does not add layers")
	var erase := _stroke(Intent.Operation.ERASE, "00000000-0000-4000-8000-000000000252")
	erase.brush_radius_m = 1.0
	var erase_plan := adapter.build_patch_plan(erase, after)
	_check(erase_plan != null, "Partial erase produces a plan")
	if erase_plan != null:
		var erased := _apply(after, erase_plan)
		_check(adapter.grass_patch_at(erased, Vector3(-0.25, 0, 0.25)).is_empty(), "Erase clears covered sites")
		_check(not adapter.grass_patch_at(erased, Vector3(1.75, 0, 0.25)).is_empty(), "Erase preserves nearby coverage")
		_check(adapter.validate_patch(after, erased, erase_plan).is_empty(), "Erase validates")
		var inverse := WorldAuthoringEdits.PatchPlan.new(&"foliage", _old_chunks(after, erase_plan))
		inverse._bind_adapter(adapter)
		_check(adapter.validate_patch(erased, _apply(erased, inverse), inverse).is_empty(), "Inverse restores mask bits")
		var selected := adapter.grass_patch_at(erased, Vector3(1.75, 0, 0.25))
		var update := _stroke(Intent.Operation.UPDATE, "00000000-0000-4000-8000-000000000253")
		update.grass_patch_seed = int(selected.get("seed", -1))
		update.grass_density = 32
		update.grass_player = false
		var update_plan := adapter.build_patch_plan(update, erased)
		_check(update_plan != null, "Selected patch settings update")
		if update_plan != null:
			var updated := _apply(erased, update_plan)
			var new_pick := adapter.grass_patch_at(updated, Vector3(1.75, 0, 0.25))
			_check(new_pick.density == 32 and new_pick.player == 0 and new_pick.wind == 1, "Settings are independent")
			_check(adapter.validate_patch(erased, updated, update_plan).is_empty(), "Update validates")
	var parent := Node3D.new()
	root.add_child(parent)
	var world := Node3D.new()
	parent.add_child(world)
	var lease: Variant = adapter.stage_patch(world, before, after, plan)
	_check(lease is Dictionary and is_instance_valid(lease.get("container")), "Grass preview stages exact tiles")
	_check(adapter.rollback_patch(world, lease), "Grass preview releases on cancel")
	if erase_plan != null:
		var original := Node3D.new()
		original.set_meta(&"placement_id", str(picked.placement_id))
		world.add_child(original)
		var erased := _apply(after, erase_plan)
		var erase_lease: Variant = adapter.stage_patch(world, after, erased, erase_plan)
		_check(erase_lease is Dictionary and not original.visible, "Erase preview hides the original tile")
		_check(adapter.rollback_patch(world, erase_lease) and original.visible, "Cancel restores the original tile")
	parent.queue_free()
	_finish()


func _stroke(operation: int, id: String) -> FoliageStrokeIntent:
	var points: Array[Vector3] = [Vector3.ZERO]
	var stroke := Intent.new(operation, points, {}, 2.5, 1.0, 1, false, 251, id) as FoliageStrokeIntent
	stroke.grass_mode = true
	stroke.grass_density = 56
	return stroke


func _snapshot() -> Dictionary:
	var chunks: Dictionary = {}
	for z in range(-1, 1):
		for x in range(-1, 1):
			var heights: Array[float] = []
			heights.resize(4096)
			heights.fill(0.0)
			chunks[Vector2i(x, z)] = {"cell": [x, z], "height_samples_m": heights, "placements": []}
	return {"manifest": {"catalog": {"id": "sh.chibi", "major": 1, "min_minor": 0}}, "chunks": chunks}


func _apply(snapshot: Dictionary, plan: WorldAuthoringEdits.PatchPlan) -> Dictionary:
	var result := snapshot.duplicate(true)
	for cell: Vector2i in plan.changed_cells:
		result.chunks[cell] = plan.changed_chunks[cell].duplicate(true)
	return result


func _old_chunks(snapshot: Dictionary, plan: WorldAuthoringEdits.PatchPlan) -> Dictionary:
	var chunks: Dictionary = {}
	for cell: Vector2i in plan.changed_cells:
		chunks[cell] = snapshot.chunks[cell]
	return chunks


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL: " + message)


func _finish() -> void:
	print("=== GRASS_AUTHORING: %d checks, %d failures ===" % [checks, failures])
	quit(1 if failures else 0)
