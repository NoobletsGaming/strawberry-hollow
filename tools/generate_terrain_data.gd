extends SceneTree

## Generates the independent four-region woodland Terrain3D starter dataset.
## Pass -- --replace to regenerate checked-in regions.

const REGION_SIZE := 64
const GRID_SIZE := 128
const WORLD_MIN := -64
const STARTER_DATA_DIR := "res://features/terrain/woodland/designer_starter_data"
const SWATCH_CENTERS := [-24.0, -8.0, 8.0, 24.0]
const SWATCH_SIZE := Vector2(12.0, 14.0)

var _data_directory := STARTER_DATA_DIR
var _builder_camera: Camera3D


func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	if not ClassDB.class_exists("Terrain3D") or not ClassDB.class_exists("Terrain3DRegion"):
		push_error("Terrain3D is unavailable. Import res://addons/terrain_3d/plugin.cfg first.")
		quit(1)
		return
	var replace_existing := OS.get_cmdline_user_args().has("--replace")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--starter-data-dir="):
			_data_directory = argument.trim_prefix("--starter-data-dir=")
	if not _prepare_data_directory(replace_existing):
		quit(1)
		return

	_builder_camera = Camera3D.new()
	_builder_camera.name = "WoodlandStarterBuilderCamera"
	root.add_child(_builder_camera)
	_builder_camera.current = true
	var terrain := _new_terrain()
	root.add_child(terrain)
	await process_frame
	terrain.set("region_size", REGION_SIZE)
	terrain.set("vertex_spacing", 1.0)
	var data = terrain.get("data")
	if data == null:
		push_error("Terrain3D failed to initialize the woodland starter data resource.")
		quit(1)
		return
	data.import_images(_create_images(), Vector3(WORLD_MIN, 0.0, WORLD_MIN))
	_paint_starter(data)
	data.update_maps()
	data.calc_height_range(true)
	data.save_directory(_data_directory)
	terrain.free()
	await process_frame

	var reopened := _new_terrain()
	root.add_child(reopened)
	await process_frame
	reopened.set("region_size", REGION_SIZE)
	reopened.get("data").load_directory(_data_directory)
	var reopened_data = reopened.get("data")
	var valid: bool = reopened_data.get_regions_active().size() == 4
	var expected_ids := [0, 1, 2, 3]
	for index in SWATCH_CENTERS.size():
		var point := Vector3(SWATCH_CENTERS[index], 0.0, 0.0)
		var actual_id: int = reopened_data.get_control_base_id(point)
		valid = valid and actual_id == expected_ids[index]
		if actual_id != expected_ids[index]:
			push_error("Starter swatch %d reopened with texture %d; expected %d." % [index + 1, actual_id, expected_ids[index]])
	var sample_height: float = reopened_data.get_height(Vector3.ZERO)
	valid = valid and is_finite(sample_height) and absf(sample_height - 2.35) < 0.05
	reopened.free()
	if valid:
		print("Woodland starter Terrain3D saved and reopened with four regions and four material swatches.")
		quit(0)
	else:
		push_error("Woodland starter Terrain3D save/reopen verification failed.")
		quit(1)


func _new_terrain() -> Node:
	var terrain := ClassDB.instantiate("Terrain3D") as Node
	terrain.set("clipmap_target", _builder_camera.get_path())
	terrain.set("free_editor_textures", false)
	terrain.set("data_directory", _data_directory)
	return terrain


func _create_images() -> Array[Image]:
	var images: Array[Image] = []
	images.resize(Terrain3DRegion.TYPE_MAX)
	var height_map := Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RF)
	height_map.fill(Color(2.35, 0.0, 0.0, 1.0))
	var control_map := Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RF)
	control_map.fill(Color(0.0, 0.0, 0.0, 0.0))
	images[Terrain3DRegion.TYPE_HEIGHT] = height_map
	images[Terrain3DRegion.TYPE_CONTROL] = control_map
	return images


func _paint_starter(data: Object) -> void:
	for swatch_index in SWATCH_CENTERS.size():
		var center_x: float = SWATCH_CENTERS[swatch_index]
		var min_x := int(center_x - SWATCH_SIZE.x * 0.5)
		var max_x := int(center_x + SWATCH_SIZE.x * 0.5)
		var min_z := int(-SWATCH_SIZE.y * 0.5)
		var max_z := int(SWATCH_SIZE.y * 0.5)
		for world_z in range(min_z, max_z):
			for world_x in range(min_x, max_x):
				data.set_control_base_id(Vector3(float(world_x), 0.0, float(world_z)), swatch_index)


func _prepare_data_directory(replace_existing: bool) -> bool:
	var absolute_directory := ProjectSettings.globalize_path(_data_directory)
	var error := DirAccess.make_dir_recursive_absolute(absolute_directory)
	if error != OK:
		push_error("Could not create %s: %s" % [_data_directory, error_string(error)])
		return false
	var existing_regions: Array[String] = []
	for file_name in DirAccess.get_files_at(absolute_directory):
		if file_name.begins_with("terrain3d_") and file_name.ends_with(".res"):
			existing_regions.append(file_name)
	if existing_regions.is_empty():
		return true
	if not replace_existing:
		push_error("Refusing to overwrite %s. Pass -- --replace to regenerate the regions." % _data_directory)
		return false
	for file_name in existing_regions:
		var remove_error := DirAccess.remove_absolute(absolute_directory.path_join(file_name))
		if remove_error != OK:
			push_error("Could not remove generated region %s: %s" % [file_name, error_string(remove_error)])
			return false
	return true
