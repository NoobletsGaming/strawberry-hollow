extends "res://tests/sandboxed_test.gd"
## Tests bounded water math, first-saddle fill, connected terrain changes,
## volume conservation, signed cells, and stable surface queries.

const WaterModel := preload("res://addons/sh_water/water_model.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_fill_raise_lower_drain()
	_fill_connected_dry_basins()
	_terrain_join_and_split()
	_trench_expands_into_known_cell()
	_surface_map_sparse_update()
	_large_world_local_domain()
	_signed_cell_and_refusal_checks()
	print("=== SH_WATER_MODEL: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _fill_raise_lower_drain() -> void:
	var snapshot := _snapshot([Vector2i.ZERO], 2.0)
	for z in range(29, 36):
		for x in range(29, 36):
			_set_height(snapshot, x, z, 1.0)
	_set_height(snapshot, 32, 32, 0.0)
	var source_chunk: Dictionary = snapshot.chunks[Vector2i.ZERO]
	var original_digest: Array = source_chunk.height_samples_m.duplicate()
	var fill := WaterModel.build_patch(snapshot, WaterModel.FILL, Vector2(32, 32))
	_check(fill.ok, "Fill resolves the first known saddle around a depression")
	_check(snapshot.chunks[Vector2i.ZERO].height_samples_m == original_digest
		and not snapshot.chunks[Vector2i.ZERO].has("water_volume_samples_m3"),
		"Water operations leave their source snapshot unchanged")
	if not fill.ok:
		return
	var filled := _apply_patch(snapshot, fill)
	var total := WaterModel.total_volume_m3(filled)
	_check(total.ok and float(total.data.volume_m3) > 0.0,
		"Fill creates a positive bounded water volume")
	var surface := WaterModel.sample_surface(filled, Vector2(32, 32))
	_check(surface.ok and surface.data.wet and float(surface.data.surface_height_m) < 2.0,
		"The surface query uses the exact stored volume and stays below the first saddle")
	var raise := WaterModel.build_patch(filled, WaterModel.RAISE, Vector2(32, 32),
		{"level_delta_m": 0.005})
	_check(raise.ok, "Raise accepts a waterline step below the known spill edge")
	if raise.ok:
		var raised := _apply_patch(filled, raise)
		var raised_surface := WaterModel.sample_surface(raised, Vector2(32, 32))
		_check(raised_surface.ok and is_equal_approx(float(raised_surface.data.surface_height_m),
			float(surface.data.surface_height_m) + 0.005),
			"Raise changes the surface by the requested waterline amount")
		var overflow := WaterModel.build_patch(raised, WaterModel.RAISE,
			Vector2(32, 32), {"level_delta_m": 0.1})
		_check(not overflow.ok and overflow.code == &"unavailable_bounds",
			"Raise refuses an edit that would cross the known spill edge")
		var lower := WaterModel.build_patch(raised, WaterModel.LOWER, Vector2(32, 32),
			{"level_delta_m": 0.2})
		_check(lower.ok, "Lower reduces a filled basin")
		if lower.ok:
			var lowered := _apply_patch(raised, lower)
			var drained := WaterModel.build_patch(lowered, WaterModel.DRAIN, Vector2(32, 32))
			_check(drained.ok, "Drain removes the selected basin's remaining water")
			if drained.ok:
				var dry := _apply_patch(lowered, drained)
				var dry_chunk: Dictionary = dry.chunks[Vector2i.ZERO]
				_check(not dry_chunk.has("water_volume_samples_m3"),
					"Draining a cell removes the optional field when the chunk becomes dry")
				var dry_query := WaterModel.sample_surface(dry, Vector2(32, 32))
				_check(dry_query.ok and not dry_query.data.wet,
					"The dry query agrees with the renderer-facing wet mask")


func _fill_connected_dry_basins() -> void:
	var snapshot := _snapshot([Vector2i.LEFT, Vector2i.ZERO], 3.0)
	for center_x in [-6, 6]:
		for z in range(11, 16):
			for x in range(center_x - 2, center_x + 3):
				_set_height(snapshot, x, z, 0.75)
	for x in range(-3, 4):
		_set_height(snapshot, x, 13, 0.75)
	var filled := WaterModel.build_patch(snapshot, WaterModel.FILL,
		Vector2(-6, 13))
	_check(filled.ok and filled.data.changed_chunks.has(Vector2i.LEFT)
		and filled.data.changed_chunks.has(Vector2i.ZERO),
		"Fill expands across a signed cell seam when dry bowls are already joined")
	if not filled.ok:
		return
	var result := _apply_patch(snapshot, filled)
	var left := WaterModel.sample_surface(result, Vector2(-6, 13))
	var channel := WaterModel.sample_surface(result, Vector2(0, 13))
	var right := WaterModel.sample_surface(result, Vector2(6, 13))
	_check(left.ok and channel.ok and right.ok and left.data.wet
		and channel.data.wet and right.data.wet
		and absf(float(left.data.surface_height_m)
			- float(right.data.surface_height_m)) < 0.001,
		"Fill settles the full preconnected dry catchment at one waterline")


func _terrain_join_and_split() -> void:
	var before := _snapshot([Vector2i(0, 0), Vector2i(1, 0)], 10.0)
	_set_height(before, 61, 32, 0.0)
	_set_height(before, 66, 32, 0.0)
	_set_volume(before, 61, 32, 4.0)
	_set_volume(before, 66, 32, 4.0)
	var old_total := WaterModel.total_volume_m3(before)
	_check(old_total.ok and is_equal_approx(float(old_total.data.volume_m3), 8.0),
		"Two separated ponds begin with eight cubic metres total")
	var drain_left := WaterModel.build_patch(before, WaterModel.DRAIN, Vector2(61, 32))
	_check(drain_left.ok, "Drain can target one isolated pond")
	if drain_left.ok:
		var one_drained := _apply_patch(before, drain_left)
		var remaining := WaterModel.total_volume_m3(one_drained)
		var other_surface := WaterModel.sample_surface(one_drained, Vector2(66, 32))
		_check(remaining.ok and is_equal_approx(float(remaining.data.volume_m3), 4.0)
			and other_surface.ok and other_surface.data.wet,
			"Draining one isolated pond leaves the other independent pond intact")
	var after := before.duplicate(true)
	for x in range(62, 66):
		_set_height(after, x, 32, 1.0)
	var joined := WaterModel.reconcile_terrain_patch(before, after,
		[Vector2i(0, 0), Vector2i(1, 0)])
	_check(joined.ok, "Carving a cross-cell trench settles within the fixed edge budget")
	if not joined.ok:
		return
	var joined_world := _apply_patch(after, joined)
	var joined_total := WaterModel.total_volume_m3(joined_world)
	_check(joined_total.ok and is_equal_approx(float(joined_total.data.volume_m3), 8.0),
		"A new terrain connection conserves total water volume")
	var left_surface := WaterModel.sample_surface(joined_world, Vector2(61, 32))
	var channel_surface := WaterModel.sample_surface(joined_world, Vector2(63, 32))
	var right_surface := WaterModel.sample_surface(joined_world, Vector2(66, 32))
	_check(left_surface.ok and channel_surface.ok and right_surface.ok
		and left_surface.data.wet and channel_surface.data.wet and right_surface.data.wet,
		"The conserved water fills both ponds and the carved channel")
	if left_surface.ok and channel_surface.ok and right_surface.ok \
			and left_surface.data.wet and channel_surface.data.wet and right_surface.data.wet:
		var waterline := float(left_surface.data.surface_height_m)
		_check(absf(waterline - float(channel_surface.data.surface_height_m)) < 0.001
			and absf(waterline - float(right_surface.data.surface_height_m)) < 0.001,
			"The connected cross-cell channel reaches one common waterline")
	var split_terrain := joined_world.duplicate(true)
	for x in range(62, 66):
		_set_height(split_terrain, x, 32, 4.0)
	var split := WaterModel.reconcile_terrain_patch(joined_world, split_terrain,
		[Vector2i(0, 0), Vector2i(1, 0)])
	_check(split.ok, "Raising the channel banks settles the split without losing water")
	if split.ok:
		var split_world := _apply_patch(split_terrain, split)
		var split_total := WaterModel.total_volume_m3(split_world)
		_check(split_total.ok and is_equal_approx(float(split_total.data.volume_m3), 8.0),
			"Splitting a connected basin conserves its volume")
		var split_channel := WaterModel.sample_surface(split_world, Vector2(63, 32))
		_check(split_channel.ok and not split_channel.data.wet,
			"Raised terrain separates the water again")


func _signed_cell_and_refusal_checks() -> void:
	var signed := _snapshot([Vector2i(-1, 0), Vector2i(0, 0)], 10.0)
	_set_height(signed, -1, 24, 0.0)
	for z in range(23, 26):
		for x in range(-2, 2):
			if x != -1:
				_set_height(signed, x, z, 2.0)
	var fill_signed := WaterModel.build_patch(signed, WaterModel.FILL, Vector2(-1, 24))
	_check(fill_signed.ok and fill_signed.data.changed_chunks.has(Vector2i(-1, 0)),
		"A sample immediately left of zero resolves to signed cell minus one")
	var flat := _snapshot([Vector2i.ZERO], 3.0)
	var refused := WaterModel.build_patch(flat, WaterModel.FILL, Vector2(32, 32))
	_check(not refused.ok and refused.code == &"sealed_dry_ground",
		"Fill reports sealed dry ground when the brush point has no depression")
	var edge := _snapshot([Vector2i.ZERO], 3.0)
	_set_volume(edge, 0, 32, 0.5)
	var unavailable := WaterModel.settle_snapshot(edge)
	_check(not unavailable.ok and unavailable.code == &"unavailable_bounds",
		"Settling refuses water that touches an unknown authored-area edge")
	var malformed := _snapshot([Vector2i.ZERO], 3.0)
	var bad_values: Array = []
	bad_values.resize(WaterModel.SAMPLE_COUNT)
	bad_values.fill(0.0)
	bad_values[12] = INF
	malformed.chunks[Vector2i.ZERO].water_volume_samples_m3 = bad_values
	var invalid := WaterModel.total_volume_m3(malformed)
	_check(not invalid.ok and invalid.code == &"invalid_snapshot",
		"Non-finite saved water volume is refused")
	var too_large := _snapshot(_cells(17), 3.0)
	var bounded := WaterModel.settle_snapshot(too_large)
	_check(not bounded.ok and bounded.code == &"unavailable_bounds",
		"A full-world settle is refused when it exceeds the explicit cell limit")


func _trench_expands_into_known_cell() -> void:
	var before := _snapshot([Vector2i.ZERO, Vector2i.RIGHT], 10.0)
	for center_x in [58, 70]:
		for z in range(11, 16):
			for x in range(center_x - 2, center_x + 3):
				_set_height(before, x, z, 0.0)
	for x in range(62, 68):
		_set_height(before, x, 13, 0.0)
	var fill := WaterModel.build_patch(before, WaterModel.FILL, Vector2(58, 13))
	_check(fill.ok, "Fill can start in a bowl beside a raised cross-cell plug")
	if not fill.ok:
		return
	var filled := _apply_patch(before, fill)
	var after := filled.duplicate(true)
	_set_height(after, 61, 13, 0.0)
	var reconciled := WaterModel.reconcile_terrain_patch(filled, after,
		[Vector2i.ZERO])
	_check(reconciled.ok, "Opening a trench expands settlement into the loaded neighbor cell")
	if not reconciled.ok:
		return
	var settled := _apply_patch(after, reconciled)
	var total := WaterModel.total_volume_m3(settled)
	var total_before := WaterModel.total_volume_m3(filled)
	var right_bowl := WaterModel.sample_surface(settled, Vector2(70, 13))
	var channel := WaterModel.sample_surface(settled, Vector2(64, 13))
	_check(reconciled.data.changed_chunks.has(Vector2i.RIGHT)
		and int(reconciled.data.diagnostics.domain_cell_count) == 2
		and total.ok and total_before.ok and is_equal_approx(float(total.data.volume_m3),
			float(total_before.data.volume_m3))
		and right_bowl.ok and right_bowl.data.wet and channel.ok and channel.data.wet,
		"Trench expansion conserves volume and wets both sides in one bounded patch")


func _large_world_local_domain() -> void:
	var cells := _cells(20)
	var large := _snapshot(cells, 2.0)
	var selected_x := 10 * 64 + 32
	for z in range(29, 36):
		for x in range(selected_x - 3, selected_x + 4):
			_set_height(large, x, 32 + z - 32, 1.0)
	_set_height(large, selected_x, 32, 0.0)
	var fill := WaterModel.build_patch(large, WaterModel.FILL,
		Vector2(selected_x, 32))
	_check(fill.ok and fill.data.changed_chunks.has(Vector2i(10, 0))
		and int(fill.data.diagnostics.domain_cell_count) == 1
		and int(fill.data.diagnostics.domain_sample_count) == WaterModel.SAMPLE_COUNT,
		"A pond in a large world uses only its local authored cell")
	if fill.ok:
		var filled := _apply_patch(large, fill)
		var surface := WaterModel.sample_surface(filled, Vector2(selected_x, 32))
		var total := WaterModel.total_volume_m3(filled)
		_check(surface.ok and surface.data.wet and total.ok
			and float(total.data.volume_m3) > 0.0,
			"Sparse water queries and volume totals work across the larger authored world")
	var dry_before := _snapshot(cells, 2.0)
	var dry_after := dry_before.duplicate(true)
	_set_height(dry_after, 1, 32, 1.5)
	var dry_reconcile := WaterModel.reconcile_terrain_patch(dry_before, dry_after,
		[Vector2i(0, 0)])
	_check(dry_reconcile.ok and dry_reconcile.data.changed_chunks.is_empty(),
		"Unrelated dry terrain edits remain valid in a world above the local cell budget")


func _surface_map_sparse_update() -> void:
	var snapshot := _snapshot([Vector2i.ZERO, Vector2i(19, 0)], 2.0)
	_set_volume(snapshot, 32, 32, 0.4)
	_set_volume(snapshot, 19 * 64 + 32, 32, 0.7)
	var initial := WaterModel.build_surface_map(snapshot)
	_check(initial.ok and int(initial.data.sample_count) == 2,
		"Sparse water views include wet samples from distant world cells")
	if not initial.ok:
		return
	var after := snapshot.duplicate(true)
	var left_values: Array = after.chunks[Vector2i.ZERO].water_volume_samples_m3
	left_values[32 * 64 + 32] = 0.0
	after.chunks[Vector2i.ZERO].water_volume_samples_m3 = left_values
	var updated := WaterModel.update_surface_map(initial.data.surface_map, after,
		[Vector2i.ZERO])
	var left := WaterModel.sample_surface_from_map(updated.data.surface_map,
		Vector2(32, 32)) if updated.ok else null
	var right := WaterModel.sample_surface_from_map(updated.data.surface_map,
		Vector2(19 * 64 + 32, 32)) if updated.ok else null
	_check(updated.ok and int(updated.data.sample_count) == 1 and left != null \
		and not left.data.wet and right != null and right.data.wet,
		"Replacing one wet cell preserves remote renderer and swimmer samples")


func _snapshot(cells: Array, height: float) -> Dictionary:
	var chunks := {}
	for cell: Vector2i in cells:
		var heights: Array[float] = []
		heights.resize(WaterModel.SAMPLE_COUNT)
		heights.fill(height)
		chunks[cell] = {"cell": [cell.x, cell.y], "height_samples_m": heights,
			"placements": []}
	return {"manifest": {}, "chunks": chunks}


func _set_height(snapshot: Dictionary, world_x: int, world_z: int, height: float) -> void:
	var cell := Vector2i(floori(float(world_x) / 64.0), floori(float(world_z) / 64.0))
	var local_x := world_x - cell.x * 64
	var local_z := world_z - cell.y * 64
	var index := local_z * 64 + local_x
	snapshot.chunks[cell].height_samples_m[index] = height


func _set_volume(snapshot: Dictionary, world_x: int, world_z: int, volume: float) -> void:
	var cell := Vector2i(floori(float(world_x) / 64.0), floori(float(world_z) / 64.0))
	var local_x := world_x - cell.x * 64
	var local_z := world_z - cell.y * 64
	var index := local_z * 64 + local_x
	var chunk: Dictionary = snapshot.chunks[cell]
	var values: Array = chunk.get("water_volume_samples_m3", [])
	if values.is_empty():
		values.resize(WaterModel.SAMPLE_COUNT)
		values.fill(0.0)
	chunk.water_volume_samples_m3 = values
	chunk.water_volume_samples_m3[index] = volume


func _apply_patch(snapshot: Dictionary, result: Variant) -> Dictionary:
	var changed := snapshot.duplicate(true)
	for cell: Vector2i in result.data.changed_chunks:
		changed.chunks[cell] = result.data.changed_chunks[cell].duplicate(true)
	return changed


func _cells(count: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for index in count:
		result.append(Vector2i(index, 0))
	return result


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
