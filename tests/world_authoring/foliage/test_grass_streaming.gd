extends "res://tests/sandboxed_test.gd"
## Exercise the production factory and streamer across the signed x=0 boundary.

const WorldRoot := preload("res://features/world_loading/authored_world_root.gd")
const Streamer := preload("res://features/world_streaming/world_chunk_streamer.gd")
const Grass := preload("res://features/vegetation/painted_grass/painted_grass_runtime.gd")
const Catalog := preload("res://features/world_loading/authored_world_catalog.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var chunks := {}
	var heights: Array = []
	heights.resize(4096)
	heights.fill(0.0)
	for cell in [Vector2i(-1, -1), Vector2i(0, -1)]:
		var records: Array = []
		for row in 2:
			var index: int = row * 2 + (0 if cell.x < 0 else 1)
			records.append(_record(index, 62 if cell.x < 0 else 2, 50 + row * 4))
		chunks[cell] = {"height_samples_m": heights, "placements": records}
	var snapshot := {"chunks": chunks}
	var world := WorldRoot.new() as AuthoredWorldRoot
	root.add_child(world)
	var chunk_root := Node3D.new()
	root.add_child(chunk_root)
	var streamer := Streamer.new()
	streamer.load_distance = 46.0
	streamer.unload_distance = 54.0
	root.add_child(streamer)
	var cells: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(0, -1)]
	var factory := func(cell: Vector2i) -> Node3D:
		return world.call("_build_chunk_from_snapshot", cell, snapshot, {}) as Node3D
	var activated := {}
	var retired := {}
	streamer.chunk_activated.connect(func(cell: Vector2i, _chunk: Node3D) -> void:
		activated[cell] = int(activated.get(cell, 0)) + 1)
	streamer.chunk_retiring.connect(func(cell: Vector2i, _chunk: Node3D) -> void:
		retired[cell] = int(retired.get(cell, 0)) + 1)
	streamer.configure_factory(chunk_root, cells, factory, 64.0)
	var baseline := {}
	for visit in 3:
		# Alternate the side from which we approach the boundary.
		streamer.update_interest(Vector3(-2.0 if visit % 2 == 0 else 2.0, 0.0, -32.0))
		for _frame in 120:
			if streamer.is_chunk_ready(cells[0]) and streamer.is_chunk_ready(cells[1]):
				break
			await physics_frame
		_check(streamer.is_chunk_ready(cells[0]) and streamer.is_chunk_ready(cells[1]),
			"both adjacent signed cells load on visit %d" % visit)
		if not streamer.is_chunk_ready(cells[0]) or not streamer.is_chunk_ready(cells[1]):
			break
		_check(chunk_root.get_child_count() == 2, "exactly two live chunks")
		var seen := {}
		for cell in cells:
			var chunk := streamer.get_chunk(cell) as Node3D
			_check(chunk.get_child_count() == 2, "each chunk has exactly two grass tiles")
			for tile: Node in chunk.get_children():
				var id := str(tile.get_meta("placement_id"))
				var index := int(id.trim_prefix("tile-"))
				var renderer := tile.get_node("Renderer") as GrassPatchRenderer
				var transforms := renderer.get_patch_transforms(Grass.PATCH_ID)
				_check(not transforms.is_empty(), "tile has clumps")
				if visit == 0:
					baseline[id] = transforms
				else:
					_check(baseline.get(id, []) == transforms, "distribution survives reload")
				var unique := true
				var correct_side := true
				var nearest_seam := INF
				for transform: Transform3D in transforms:
					var p := transform.origin
					var key := Vector2(p.x, p.z)
					unique = unique and not seen.has(key)
					seen[key] = true
					correct_side = correct_side and ((p.x < 0.0) == (cell.x < 0))
					nearest_seam = minf(nearest_seam, absf(p.x))
				_check(unique, "no duplicate clump roots")
				_check(correct_side, "roots stay on their side of the boundary")
				_check(nearest_seam < 0.75, "coverage reaches both sides of the cell seam")
				_check_response(renderer, transforms, index)
		_check(baseline.size() == 4, "all four response combinations are represented")
		streamer.update_interest(Vector3(300.0, 0.0, 300.0))
		for _frame in 5:
			await process_frame
		_check(chunk_root.get_child_count() == 0, "both chunks retire and free their grass")
		for cell in cells:
			_check(not streamer.is_chunk_ready(cell), "retired cell is not ready")
			_check(int(activated.get(cell, 0)) == visit + 1 and int(retired.get(cell, 0)) == visit + 1,
				"each visit activates and retires each cell once")
	streamer.queue_free()
	chunk_root.queue_free()
	world.queue_free()
	await process_frame
	print("=== GRASS STREAMING: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures else 0)


func _record(index: int, x: int, z: int) -> Dictionary:
	return {"placement_id": "tile-%d" % index, "asset_id": Catalog.GRASS_PATCH_ID,
		"position_m": [float(x), 0.0, float(z)], "rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0, "overrides": {"mask0": 65535, "mask1": 65535, "mask2": 65535,
		"mask3": 65535, "seed": 42, "density": 16, "player": index & 1, "wind": (index >> 1) & 1}}


func _check_response(renderer: GrassPatchRenderer, transforms: Array[Transform3D], index: int) -> void:
	var batches := renderer.get_patch_batches(Grass.PATCH_ID)
	_check(not batches.is_empty(), "tile has render batches")
	if batches.is_empty() or transforms.is_empty():
		return
	# Contact is centered above a real root, with a radius covering the canopy.
	var point := transforms[0].origin
	renderer.set_impact_sphere(point + Vector3.UP * 0.2, 1.0, 1.0)
	renderer.set_wind(Vector2.RIGHT, 0.75)
	var bent := false
	for batch: MultiMeshInstance3D in batches:
		for i in batch.multimesh.instance_count:
			if renderer.get_clump_bend(batch, i).length() > 0.01:
				bent = true
		var wind_enabled := float(batch.get_instance_shader_parameter(&"grass_wind_enabled")) > 0.5
		_check(wind_enabled == ((index & 2) != 0), "wind switch is local to the tile")
		if wind_enabled:
			_check((batch.get_instance_shader_parameter(&"grass_wind") as Vector3).is_equal_approx(
				Vector3(0.75, 0.0, 0.0)), "enabled wind receives the shared direction")
	_check(bent == ((index & 1) != 0), "player contact is local to the tile")
	renderer.clear_player_position()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
