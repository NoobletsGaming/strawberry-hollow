extends "res://tests/sandboxed_test.gd"

const FIXTURE := "res://tests/fixtures/interactive_meadow_fixture.tscn"
const MEADOW := NodePath("InteractiveMeadow")
const CENTER := Vector3(-21.0, 0.0, -8.0)
const TRAILHEAD_SEAM := Vector3(0.0, 0.0, 26.0)
const MEADOW_ID := 4
const EARTH_ID := 2
const CATALOG := preload("res://features/world_loading/authored_world_catalog.gd")
const AuthoredRootScript := preload("res://features/world_loading/authored_world_root.gd")
const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")
const PaintedGrass := preload("res://features/vegetation/painted_grass/painted_grass_runtime.gd")
const STONE_ASSET_ID := "nature.stone.creek_skimmer"

class UndoBridge:
	extends Node
	var ui := Node.new()
	var history := UndoRedo.new()

	func _ready() -> void:
		add_child(ui)

	func _exit_tree() -> void:
		history.free()

	func create_undo_action(action_name: String) -> void:
		history.create_action(action_name)

	func add_undo_method(action: Callable) -> void:
		history.add_undo_method(action)

	func add_do_method(action: Callable) -> void:
		history.add_do_method(action)

	func commit_action(execute: bool) -> void:
		history.commit_action(execute)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fixture := (load(FIXTURE) as PackedScene).instantiate()
	var terrain := fixture.get_node("Terrain") as Terrain3D
	terrain.free_editor_textures = false
	root.add_child(fixture)
	current_scene = fixture
	await _preview_frames()
	var meadow := current_scene.get_node(MEADOW)
	var point := CENTER
	point.y = terrain.data.get_height(point)
	var grass_before: PackedVector3Array = meadow.grass_positions.duplicate()
	var flowers_before: PackedVector3Array = meadow.flower_positions.duplicate()
	var before_control: int = terrain.data.get_control(point)
	var swatch := terrain.assets.get_texture_asset(MEADOW_ID)
	print("BRUSH setup slots=", terrain.assets.texture_list, " grass=", grass_before.size(), " control=", before_control)
	if (swatch == null or swatch.name != "Interactive Meadow" or grass_before.is_empty()
			or flowers_before.is_empty() or terrain.data.get_control_base_id(point) != MEADOW_ID):
		_fail("The saved paint and swatch did not load.")
		return
	if not await _verify_meadow_response(meadow, CENTER):
		return
	var plugin := UndoBridge.new()
	root.add_child(plugin)
	var editor := Terrain3DEditor.new()
	terrain.set_plugin(plugin)
	terrain.set_editor(editor)
	editor.set_terrain(terrain)
	editor.set_tool(Terrain3DEditor.TEXTURE)
	editor.set_operation(Terrain3DEditor.REPLACE)
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var texture := ImageTexture.create_from_image(image)
	_paint(editor, image, texture, point, EARTH_ID)
	await _preview_frames()
	var grass_erased: PackedVector3Array = meadow.grass_positions.duplicate()
	if grass_erased.size() >= grass_before.size() or terrain.data.get_control_base_id(point) != EARTH_ID:
		_fail("A native Creek Earth stroke did not clear meadow growth.")
		return
	_paint(editor, image, texture, point, MEADOW_ID)
	await _preview_frames()
	if meadow.grass_positions.size() <= grass_erased.size() or terrain.data.get_control_base_id(point) != MEADOW_ID:
		_fail("A native Interactive Meadow stroke did not restore growth.")
		return
	if not plugin.history.undo():
		_fail("Undo did not replay the earth stroke.")
		return
	await _preview_frames()
	if meadow.grass_positions != grass_erased or not plugin.history.undo():
		_fail("Undo did not restore the earth coverage.")
		return
	await _preview_frames()
	if (meadow.grass_positions != grass_before or meadow.flower_positions != flowers_before
			or terrain.data.get_control(point) != before_control or not plugin.history.redo()):
		_fail("Undo did not restore the original scatter and control data.")
		return
	await _preview_frames()
	if meadow.grass_positions != grass_erased:
		_fail("Redo did not restore the cleared area.")
		return
	print("BRUSH native_erase=true native_repaint=true undo=true redo=true saved_paint_grass=",
		grass_before.size(), " erased_grass=", grass_erased.size())
	if not await _verify_meadow_paint(terrain, meadow, editor, plugin, image, texture):
		return
	terrain.set_editor(null)
	terrain.set_plugin(null)
	editor.set_terrain(null)
	editor.free()
	plugin.free()
	change_scene_to_file(FIXTURE)
	await scene_changed
	await _preview_frames()
	meadow = current_scene.get_node(MEADOW)
	if meadow.grass_positions != grass_before or meadow.flower_positions != flowers_before:
		_fail("Reopening the saved region did not regenerate its scatter.")
		return
	print("REOPEN saved_grass=", meadow.grass_positions.size(),
		" saved_flowers=", meadow.flower_positions.size(), " identical=true")
	quit()


func _verify_meadow_response(meadow: Node, center: Vector3) -> bool:
	var grass: Array = meadow.grass_batches_near(center, 5.0)
	if grass.is_empty():
		return _fail("No meadow renderers near the fixture center.")
	var renderer := grass[0] as GrassPatchRenderer
	var batches := renderer.get_patch_batches(&"meadow")
	var transforms := renderer.get_patch_transforms(&"meadow")
	if batches.is_empty() or transforms.is_empty():
		return _fail("The authored meadow has no clumps.")
	var root_position := renderer.to_global(transforms[0].origin)
	var runner := preload("res://features/character/chibi_player.tscn").instantiate() as ChibiPlayer
	runner.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(runner)
	runner.global_position = root_position - Vector3.UP * RunnerGrassImpact.DEFAULT_WAIST_OFFSET
	var impact := RunnerGrassImpact.new()
	root.add_child(impact)
	impact.bind_actor(runner.get_read_view())
	var inputs := PaintedGrass.Inputs.new()
	inputs.impact = impact
	meadow.bind_inputs(inputs)
	await physics_frame
	await process_frame
	meadow.call("_process", 0.0)
	var bent := renderer.get_clump_bend(batches[0], 0).length() > 0.0
	var fixed := renderer.get_patch_transforms(&"meadow") == transforms
	meadow.bind_inputs(null)
	impact.queue_free()
	runner.queue_free()
	if not bent or not fixed:
		return _fail("The shared waist impact did not bend the authored meadow with fixed roots.")
	print("MEADOW shared impact bends authored roots without moving them")
	return true


func _verify_meadow_paint(terrain: Terrain3D, meadow: Node, editor: Terrain3DEditor,
		plugin: UndoBridge, image: Image, texture: Texture2D) -> bool:
	var point := TRAILHEAD_SEAM
	point.y = terrain.data.get_height(point)
	var creek_grass: Array[GrassPatchRenderer] = meadow.grass_batches_near(CENTER, 5.0)
	if creek_grass.is_empty():
		return _fail("The creek meadow was missing before the distant paint stroke.")
	var creek_mesh := creek_grass[0].get_patch_batches(&"meadow")[0]
	editor.set_operation(Terrain3DEditor.ADD)
	_paint(editor, image, texture, point, MEADOW_ID, 7.0, 22.0)
	await _preview_frames()
	var blended := _trailhead_positions(meadow.grass_positions)
	var paint: Vector3 = terrain.data.get_texture_id(point)
	var coverage := (1.0 - paint.z if int(paint.x) == MEADOW_ID else 0.0) + (paint.z if int(paint.y) == MEADOW_ID else 0.0)
	if blended.is_empty() or coverage <= 0.0 or coverage >= 0.62 or not plugin.history.undo():
		return _fail("The native overlay brush did not generate tapered grass.")
	await _preview_frames()
	editor.set_operation(Terrain3DEditor.REPLACE)
	_paint(editor, image, texture, point, MEADOW_ID, 7.0)
	await _preview_frames()
	var painted := _trailhead_positions(meadow.grass_positions)
	var flowers := _trailhead_positions(meadow.flower_positions)
	if painted.size() <= blended.size() or not _spans_seam(painted) or not _spans_seam(flowers):
		return _fail("The normal brush did not grow both plants across the trailhead region seam.")
	if creek_grass[0].get_patch_batches(&"meadow")[0] != creek_mesh:
		return _fail("A distant stroke rebuilt the creek grass mesh.")
	var east_bank := Vector3(22.0, 0.0, -30.0)
	east_bank.y = terrain.data.get_height(east_bank)
	_paint(editor, image, texture, east_bank, MEADOW_ID, 4.0)
	await _preview_frames()
	if meadow.grass_batches_near(east_bank, 3.0).is_empty() or meadow.flowers_near(east_bank, 3.0).is_empty() \
			or not plugin.history.undo():
		return _fail("The brush did not grow grass and flowers in the northeast region.")
	await _preview_frames()
	if not meadow.grass_batches_near(east_bank, 3.0).is_empty() or not meadow.flowers_near(east_bank, 3.0).is_empty():
		return _fail("Undo left plants in the northeast region.")
	_paint(editor, image, texture, point, EARTH_ID, 7.0)
	await _preview_frames()
	if not _trailhead_positions(meadow.grass_positions).is_empty() or not plugin.history.undo():
		return _fail("The trailhead erase stroke did not clear the meadow.")
	await _preview_frames()
	if _trailhead_positions(meadow.grass_positions) != painted or not plugin.history.redo():
		return _fail("Undo did not restore identical meadow positions at the seam.")
	await _preview_frames()
	if not _trailhead_positions(meadow.grass_positions).is_empty() or not plugin.history.undo():
		return _fail("Redo did not clear the trailhead meadow again.")
	await _preview_frames()
	var west := Vector3.ZERO
	var east := Vector3.ZERO
	for position in flowers:
		if position.x < 0.0:
			west = position
		else:
			east = position
	var resolved_stone := CATALOG.resolve_asset_scenes([STONE_ASSET_ID])
	if not bool(resolved_stone.get("ok", false)) \
			or not CATALOG.is_meadow_vegetation_blocker(STONE_ASSET_ID):
		return _fail("The catalog did not resolve this stone's meadow blocker policy.")
	var stone_cell: Vector2i = WorldFormat.cell_for_position(west)
	var local_position := Vector3(
		west.x - float(stone_cell.x) * 64.0,
		west.y,
		west.z - float(stone_cell.y) * 64.0
	)
	var placement_record := {
		"placement_id": "12345678-1234-4234-8234-123456789abc",
		"asset_id": STONE_ASSET_ID,
		"position_m": [local_position.x, local_position.y, local_position.z],
		"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
		"scale": 1.0,
		"overrides": {},
	}
	var runtime_builder := AuthoredRootScript.new() as AuthoredWorldRoot
	var stone_chunk := runtime_builder.call("_build_chunk_from_snapshot", stone_cell, {
		"chunks": {stone_cell: {"placements": [placement_record]}},
	}, resolved_stone.assets) as Node3D
	runtime_builder.free()
	if stone_chunk == null or stone_chunk.get_child_count() == 0:
		return _fail("The authored-world chunk builder could not create the catalog stone.")
	stone_chunk.position = Vector3(float(stone_cell.x) * 64.0, 0.0,
		float(stone_cell.y) * 64.0)
	var stone := stone_chunk.get_child(0) as Node3D
	if stone == null or not stone.is_in_group(&"meadow_vegetation_blocker"):
		return _fail("The authored-world chunk builder did not mark the catalog stone as a blocker.")
	current_scene.add_child(stone_chunk)
	await _preview_frames()
	if meadow.flower_positions.has(west) or not meadow.flower_positions.has(east):
		return _fail("A stone did not clear its original footprint at the region seam.")
	stone.global_position = east
	await _preview_frames()
	if not meadow.flower_positions.has(west) or meadow.flower_positions.has(east):
		return _fail("The stone's old and new footprints did not refresh across the seam.")
	stone_chunk.queue_free()
	await _preview_frames()
	if _trailhead_positions(meadow.grass_positions) != painted or _trailhead_positions(meadow.flower_positions) != flowers:
		return _fail("Removing the stone did not restore the trailhead meadow.")
	var height_before := point.y
	terrain.data.set_height(point, height_before + 1.0)
	terrain.data.update_maps(Terrain3DRegion.TYPE_HEIGHT)
	await _preview_frames()
	var sculpted := _trailhead_positions(meadow.grass_positions)
	if painted.size() != sculpted.size() or painted == sculpted:
		return _fail("Updating terrain height did not re-root the trailhead meadow.")
	terrain.data.set_control_hole(point, true)
	terrain.data.update_maps(Terrain3DRegion.TYPE_CONTROL)
	await _preview_frames()
	var with_hole := _trailhead_positions(meadow.grass_positions)
	if with_hole.size() >= sculpted.size():
		return _fail("The meadow grew over a terrain hole.")
	var scratch := "user://meadow-paint-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(scratch)
	for region: Vector2i in terrain.data.get_region_locations():
		terrain.data.set_region_modified(region, true)
		terrain.data.save_region(region, scratch)
	var copy := (load("res://tests/fixtures/shared_course/terrain.tscn") as PackedScene).instantiate() as Terrain3D
	copy.data_directory = scratch
	copy.collision_mode = 0
	var preview := (meadow.get_script() as GDScript).new() as Node3D
	preview.set("terrain", copy)
	var fixture := Node3D.new()
	fixture.add_child(copy)
	fixture.add_child(preview)
	root.add_child(fixture)
	var remaining := await _preview_frames(preview)
	var reopened := _trailhead_positions(preview.get("grass_positions"))
	fixture.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(scratch):
		DirAccess.remove_absolute(scratch.path_join(file))
	DirAccess.remove_absolute(scratch)
	if remaining > 0:
		return _fail("Meadow preview timed out with %s batches remaining." % remaining)
	if reopened != with_hole:
		return _fail("The saved trailhead paint did not regenerate after reopening its terrain regions.")
	print("MEADOW brush_overlay=", blended.size(), " seam_grass=", painted.size(), " seam_flowers=", flowers.size(),
		" hole_grass=", with_hole.size(), " all_regions=true undo_redo=true stone_move=true height_refresh=true save_reopen=true")
	return true


func _trailhead_positions(positions: PackedVector3Array) -> PackedVector3Array:
	var local := PackedVector3Array()
	for position in positions:
		if absf(position.z - TRAILHEAD_SEAM.z) < 8.0 and absf(position.x) < 8.0:
			local.append(position)
	return local


func _spans_seam(positions: PackedVector3Array) -> bool:
	var west := false
	var east := false
	var unique := {}
	for position in positions:
		west = west or position.x < 0.0
		east = east or position.x >= 0.0
		unique[position] = true
	return west and east and unique.size() == positions.size()


func _paint(editor: Terrain3DEditor, image: Image, texture: Texture2D, point: Vector3, id: int,
		size := 2.2, strength := 100.0) -> void:
	editor.set_brush_data({"brush": [image, texture], "size": size, "strength": strength,
		"mouse_pressure": 1.0, "enable_texture": true, "texture_asset_ids": [id], "gamma": 1.0,
		"enable_angle": false, "enable_scale": false, "auto_regions": false})
	editor.start_operation(point)
	editor.operate(point, 0.0)
	editor.stop_operation()


func _preview_frames(meadow: Node = null) -> int:
	for tick in range(25):
		await physics_frame
	# Meadow batches rebuild on process frames with a time budget. Physics
	# ticks alone can advance several times before a rendered frame.
	await process_frame
	await process_frame
	if meadow == null and current_scene != null:
		meadow = current_scene.get_node_or_null(MEADOW)
	if meadow != null:
		for frame in range(600):
			if (meadow.get("_dirty") as Dictionary).is_empty():
				return 0
			await process_frame
		return (meadow.get("_dirty") as Dictionary).size()
	return 0


func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false
