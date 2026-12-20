extends "res://tests/sandboxed_test.gd"

const Grass := preload("res://features/vegetation/painted_grass/painted_grass_runtime.gd")
const Catalog := preload("res://features/world_loading/authored_world_catalog.gd")
const WorldRoot := preload("res://features/world_loading/authored_world_root.gd")
const PlacementAdapter := preload("res://features/world_editor/placement_world_authoring_adapter.gd")
const PlacementOperation := preload("res://addons/sh_placement/types/sh_placement_operation.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var cell := Vector2i(-1, -1)
	var heights: Array = []
	for z in 64:
		for x in 64:
			heights.append(float(x + z))
	var first := _record("one", 1)
	var second := _record("two", 2)
	var snapshot := {"chunks": {cell: {"height_samples_m": heights, "placements": [first, second]}}}
	_check(Grass.valid_chunk(cell, snapshot.chunks[cell]), "disjoint masks share a signed tile")
	var overlap := second.duplicate(true)
	overlap.overrides.mask0 = 1
	_check(not Grass.valid_chunk(cell, {"placements": [first, overlap]}), "overlapping masks are rejected")
	var invalid := first.duplicate(true)
	invalid.position_m[0] = 3.0
	_check(not Grass.valid_record(cell, invalid), "misaligned tile is rejected")
	invalid = first.duplicate(true)
	invalid.overrides.seed = 0
	_check(not Grass.valid_record(cell, invalid), "invalid seed is rejected")
	_check(is_equal_approx(Grass.sample_height(snapshot, Vector2(-62.5, -62.5)), 3.0),
		"terrain samples interpolate in signed cells")
	_check(is_nan(Grass.sample_height(snapshot, Vector2(2.0, 2.0))), "missing terrain is skipped")
	var sample := func(point: Vector2) -> float: return Grass.sample_height(snapshot, point)
	var parent := Node3D.new()
	root.add_child(parent)
	parent.position = Vector3(-64, 0, -64)
	var tile := Grass.build_tile(cell, first, sample)
	_check(tile != null, "tile builds from trusted record")
	if tile == null:
		parent.queue_free()
		_finish()
		return
	parent.add_child(tile)
	var renderer := tile.get_node("Renderer") as GrassPatchRenderer
	var transforms := renderer.get_patch_transforms(Grass.PATCH_ID)
	_check(not transforms.is_empty(), "covered subcell contains deterministic clumps")
	for transform: Transform3D in transforms:
		var p := transform.origin
		_check(p.x >= -64.0 and p.x < -63.5 and p.z >= -64.0 and p.z < -63.5,
			"clumps stay within the selected half-metre subcell")
		_check(is_equal_approx(p.y, Grass.sample_height(snapshot, Vector2(p.x, p.z))),
			"clumps follow the terrain lattice")
	_check(renderer.global_position.is_equal_approx(Vector3.ZERO), "renderer uses world-grid coordinates")
	var rebuilt := Grass.build_tile(cell, first, sample)
	var again := rebuilt.get_node("Renderer") as GrassPatchRenderer
	_check(transforms == again.get_patch_transforms(Grass.PATCH_ID), "rebuilding preserves distribution")
	rebuilt.free()
	var changed := first.duplicate(true)
	changed.overrides.mask0 = 4
	var replacement := Grass.build_tile(cell, changed, sample)
	var changed_transforms := (replacement.get_node("Renderer") as GrassPatchRenderer).get_patch_transforms(Grass.PATCH_ID)
	_check(changed_transforms != transforms, "updated coverage rebuilds the tile")
	replacement.free()
	var adapter := PlacementAdapter.new()
	_check(adapter.call("_grass_records", snapshot).size() == 2, "generic placement recognizes protected records")
	var placement_snapshot := snapshot.duplicate(true)
	placement_snapshot["manifest"] = {}
	_check(adapter.build_patch_plan(PlacementOperation.place(&"vegetation.grass_patch", Vector3.ZERO),
		placement_snapshot) == null, "generic placement cannot create grass")
	_check(adapter.build_patch_plan(PlacementOperation.transform_group([&"one"], Vector3.RIGHT),
		placement_snapshot) == null, "generic placement cannot move grass")
	_check(adapter.build_patch_plan(PlacementOperation.delete([&"one"]), placement_snapshot) == null,
		"generic placement cannot delete grass")
	var world_root := WorldRoot.new() as AuthoredWorldRoot
	root.add_child(world_root)
	var chunk := world_root.call("_build_chunk_from_snapshot", cell, snapshot, {}) as Node3D
	_check(chunk != null and chunk.get_child_count() == 2, "streamed chunks build both disjoint records")
	if chunk != null:
		_check(chunk.find_children("DesignerSelectionProxy", "Area3D", true, false).is_empty(),
			"grass has no generic placement selection proxy")
		chunk.free()
	var before := snapshot.duplicate(true)
	before.chunks[Vector2i(-2, -1)] = {"height_samples_m": heights, "placements": []}
	var after := before.duplicate(true)
	after.chunks[Vector2i(-2, -1)].height_samples_m[63] = 99.0
	var changed_cells: Array[Vector2i] = [Vector2i(-2, -1)]
	var view_cells: Array[Vector2i] = world_root.call("_grass_view_cells", changed_cells, before, after)
	_check(view_cells.has(cell), "height edits rebuild neighboring grass views")
	var runner := preload("res://features/character/chibi_player.tscn").instantiate() as ChibiPlayer
	root.add_child(runner)
	world_root.runner = runner
	world_root.set("_runner_read", runner.get_read_view())
	world_root.call("_mount_grass_inputs")
	var impact := world_root.get_node("RunnerGrassImpact") as RunnerGrassImpact
	_check(impact != null and impact.runner_entity >= 0, "one shared impact is mounted")
	root.remove_child(world_root)
	root.add_child(world_root)
	await process_frame
	await process_frame
	_check(impact != null and impact.world.has_component(impact.runner_entity, RunnerGrassImpact.IMPACTS_GRASS),
		"impact is restored after root reparent")
	_check(world_root.get_node_or_null("AmbientBreeze") != null, "shared breeze survives reparent")
	root.remove_child(world_root)
	world_root.free()
	runner.free()
	parent.queue_free()
	await process_frame
	_finish()


func _record(id: String, mask: int) -> Dictionary:
	return {"placement_id": id, "asset_id": Catalog.GRASS_PATCH_ID,
		"position_m": [2.0, 2.0, 2.0], "rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0, "overrides": {"mask0": mask, "mask1": 0, "mask2": 0, "mask3": 0,
			"seed": 42, "density": 16, "player": 1, "wind": 1}}


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)


func _finish() -> void:
	print("=== GRASS RUNTIME: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures else 0)
