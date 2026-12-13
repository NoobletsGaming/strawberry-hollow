extends "res://tests/sandboxed_test.gd"

const TEMPLATE = preload("res://features/world_library/woodland_world_template.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not _check_size_options():
		return
	if not _check_small_seed():
		return
	if not _check_standard_seed():
		return
	if not _check_fresh_data():
		return
	if not _check_invalid_size():
		return

	print("PASS: Woodland starter options, signed bounds, portable terrain data, and fresh snapshots")
	quit(0)


func _check_size_options() -> bool:
	var options: Array[Dictionary] = TEMPLATE.size_options()
	if not _check(options.size() == 2, "The Woodland template should expose exactly two starter sizes."):
		return false
	if not _check(
		options[0]["id"] == TEMPLATE.Size.SMALL
		and options[0]["label"] == "Small"
		and options[0]["min_cell"] == Vector2i.ZERO
		and options[0]["max_cell"] == Vector2i.ZERO
		and options[0]["cell_count"] == 1
		and options[0]["width_m"] == 64
		and options[0]["depth_m"] == 64
		and options[0]["is_default"] == false,
		"Small should be one cell at (0,0) with stable option ID 0."
	):
		return false
	return _check(
		options[1]["id"] == TEMPLATE.Size.STANDARD
		and options[1]["label"] == "Standard"
		and options[1]["min_cell"] == Vector2i(-1, -1)
		and options[1]["max_cell"] == Vector2i(0, 0)
		and options[1]["cell_count"] == 4
		and options[1]["width_m"] == 128
		and options[1]["depth_m"] == 128
		and options[1]["is_default"] == true,
		"Standard should be the four-cell (-1,-1)..(0,0) default with stable option ID 1."
	)


func _check_small_seed() -> bool:
	var result: Dictionary = TEMPLATE.build_initial_snapshot(TEMPLATE.Size.SMALL, "Small Garden")
	if not _check(result.has("seed_manifest") and result.has("chunks"), "A valid size should provide the manifest seed and chunk records."):
		return false
	var seed_manifest: Dictionary = result["seed_manifest"]
	var chunks: Dictionary = result["chunks"]
	if not _check(
		seed_manifest.get("format") == "sh_world"
		and seed_manifest.get("schema_version") == 1
		and seed_manifest.get("display_name") == "Small Garden"
		and seed_manifest.get("catalog") == {"id": "sh.chibi", "major": 1, "min_minor": 0}
		and seed_manifest.get("bounds_cells") == {"min": [0, 0], "max": [0, 0]}
		and seed_manifest.get("environment") == {"preset_id": "environment.woodland"},
		"The small seed should use the approved v1 Woodland metadata and one-cell bounds."
	):
		return false
	if not _check(
		not seed_manifest.has("level_id")
		and not seed_manifest.has("revision_id")
		and not seed_manifest.has("parent_revision_id")
		and not seed_manifest.has("chunks"),
		"The template should leave identities and persisted chunk indexing to the shared store and format."
	):
		return false
	if not _check(chunks.size() == 1 and chunks.has(Vector2i.ZERO), "Small should create only cell (0,0)."):
		return false
	var spawn: Dictionary = seed_manifest["spawn"]
	var spawn_position: Array = spawn["position_m"]
	return _check(
		spawn_position.size() == 3
		and is_equal_approx(float(spawn_position[0]), 32.0)
		and is_equal_approx(float(spawn_position[1]), 3.85)
		and is_equal_approx(float(spawn_position[2]), 32.0)
		and is_equal_approx(float(spawn["yaw_deg"]), 0.0),
		"The small starter spawn should be centered in its cell, above the 2.35 m ground, with yaw zero."
	)


func _check_standard_seed() -> bool:
	var result: Dictionary = TEMPLATE.build_initial_snapshot(TEMPLATE.Size.STANDARD, "Four Cells")
	var chunks: Dictionary = result.get("chunks", {})
	var standard_spawn: Array = result["seed_manifest"]["spawn"]["position_m"]
	if not _check(
		is_equal_approx(float(standard_spawn[0]), 4.0)
		and is_equal_approx(float(standard_spawn[1]), 3.85)
		and is_equal_approx(float(standard_spawn[2]), 4.0),
		"The standard starter spawn should stay near the origin seam, above the 2.35 m ground."
	):
		return false
	var expected_cells: Array[Vector2i] = [
		Vector2i(-1, -1),
		Vector2i(-1, 0),
		Vector2i(0, -1),
		Vector2i(0, 0),
	]
	if not _check(chunks.size() == expected_cells.size(), "Standard should include four cells."):
		return false
	for cell: Vector2i in expected_cells:
		if not _check(chunks.has(cell), "Standard should include signed cell %s." % cell):
			return false
		var chunk: Dictionary = chunks[cell]
		if not _check(chunk.get("cell") == [cell.x, cell.y], "Each standard chunk should repeat its signed cell coordinate."):
			return false
		if not _check(chunk.get("placements", []).is_empty(), "Woodland starter cells should have no placements."):
			return false
		var samples: Array = chunk.get("height_samples_m", [])
		if not _check(samples.size() == 4096, "Each cell should have 4,096 one-metre height samples."):
			return false
		for sample_index in samples.size():
			if not is_equal_approx(float(samples[sample_index]), 2.35):
				return _check(false, "Every starter height sample should be the existing 2.35 m Woodland surface.")
	return true


func _check_fresh_data() -> bool:
	var first: Dictionary = TEMPLATE.build_initial_snapshot(TEMPLATE.Size.SMALL, "First")
	var second: Dictionary = TEMPLATE.build_initial_snapshot(TEMPLATE.Size.SMALL, "Second")
	var first_chunk: Dictionary = first["chunks"][Vector2i.ZERO]
	var second_chunk: Dictionary = second["chunks"][Vector2i.ZERO]
	var first_samples: Array = first_chunk["height_samples_m"]
	var second_samples: Array = second_chunk["height_samples_m"]
	first_samples[0] = -99.0
	if not _check(
		second_samples[0] == 2.35
		and second["seed_manifest"]["display_name"] == "Second",
		"Separate template calls should not share mutable sample or manifest data."
	):
		return false
	var options_a: Array[Dictionary] = TEMPLATE.size_options()
	var options_b: Array[Dictionary] = TEMPLATE.size_options()
	options_a[0]["label"] = "Changed locally"
	return _check(
		options_b[0]["label"] == "Small",
		"Size option calls should return fresh option records."
	)


func _check_invalid_size() -> bool:
	return _check(
		TEMPLATE.build_initial_snapshot(-1, "Unknown").is_empty(),
		"An unknown size option should not produce a partial seed."
	)


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error(message)
	quit(1)
	return false
