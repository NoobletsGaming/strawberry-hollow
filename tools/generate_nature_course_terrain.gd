extends SceneTree

## Paints the course-owned four-region copy of the woodland Terrain3D starter.
## Run this only after the Terrain3D extension has been imported in the editor.

const REGION_SIZE := 64
const GRID_SIZE := 128
const WORLD_MIN := -64
const COURSE_DATA_DIR := "res://levels/nature_obstacle_course/terrain/nature_course_data"
const STARTER_DATA_DIR := "res://levels/first_steps/terrain/designer_starter_data"
const CONTROL_BLEND_STEPS := 255.0
const MAIN_TRAIL: Array[Vector2] = [
	Vector2(0.0, 33.0), Vector2(0.0, 26.0), Vector2(0.0, 20.0),
	Vector2(0.0, 14.0), Vector2(0.0, 7.0), Vector2(0.0, 0.0),
	Vector2(0.0, -6.0), Vector2(0.0, -12.0), Vector2(0.0, -17.0),
	Vector2(0.0, -22.0), Vector2(0.0, -27.0), Vector2(0.0, -35.0),
	Vector2(0.0, -41.0), Vector2(0.0, -46.0), Vector2(0.0, -51.0),
	Vector2(0.0, -59.0),
]
const SIDE_ROUTES: Array[Array] = [
	[Vector2(-9.0, -10.0), Vector2(-4.0, -10.0), Vector2(0.0, -10.0), Vector2(4.0, -10.0), Vector2(9.0, -10.0)],
	[Vector2(-5.0, 7.0), Vector2(-1.5, 7.0), Vector2(1.5, 7.0), Vector2(5.0, 7.0)],
	[Vector2(-9.0, -27.0), Vector2(-5.0, -27.0), Vector2(0.0, -27.0)],
	[Vector2(-9.0, -35.0), Vector2(-5.0, -35.0), Vector2(0.0, -35.0), Vector2(5.0, -35.0), Vector2(9.0, -35.0)],
]
const STONE_ACCENTS: Array[Vector2] = [
	Vector2(-9.0, -11.0), Vector2(9.0, -12.0), Vector2(0.0, -22.0),
	Vector2(-5.0, -27.0), Vector2(0.0, -35.0),
]

var _builder_camera: Camera3D


func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	if not ClassDB.class_exists("Terrain3D") or not ClassDB.class_exists("Terrain3DRegion"):
		push_error("Terrain3D is unavailable. Import res://addons/terrain_3d/plugin.cfg before generating course terrain.")
		quit(1)
		return
	var starter_hashes := _region_hashes(STARTER_DATA_DIR)
	if starter_hashes.is_empty():
		push_error("Cannot fingerprint the protected starter terrain dataset.")
		quit(1)
		return
	_builder_camera = Camera3D.new()
	_builder_camera.name = "NatureCourseTerrainBuilderCamera"
	root.add_child(_builder_camera)
	_builder_camera.current = true

	var terrain := _new_terrain()
	root.add_child(terrain)
	await process_frame
	terrain.set("region_size", REGION_SIZE)
	terrain.set("vertex_spacing", 1.0)
	var data = terrain.get("data")
	if data == null:
		push_error("Terrain3D failed to initialize the course data resource.")
		quit(1)
		return
	var images := _create_images(_make_heightmap())
	data.import_images(images, Vector3(WORLD_MIN, 0.0, WORLD_MIN))
	_paint_course(data)
	data.update_maps()
	data.calc_height_range(true)
	data.save_directory(COURSE_DATA_DIR)
	if data.get_regions_active().size() != 4:
		push_error("Nature course terrain must save four local 64 m regions.")
		terrain.free()
		quit(1)
		return
	var generated_hashes := _region_hashes(COURSE_DATA_DIR)
	if generated_hashes.size() != 4:
		push_error("Expected four local Nature Course Terrain3D region files.")
		terrain.free()
		quit(1)
		return
	terrain.free()
	await process_frame

	var reopened := _new_terrain()
	root.add_child(reopened)
	await process_frame
	reopened.set("region_size", REGION_SIZE)
	var reopened_data = reopened.get("data")
	var center_height: float = reopened_data.get_height(Vector3(0.0, 0.0, 20.0))
	var bank_height: float = reopened_data.get_height(Vector3(20.0, 0.0, 20.0))
	var path_overlay: int = reopened_data.get_control_overlay_id(Vector3(0.0, 0.0, 20.0))
	var creek_base: int = reopened_data.get_control_base_id(Vector3(0.0, 0.0, -46.0))
	var starter_unchanged := starter_hashes == _region_hashes(STARTER_DATA_DIR)
	var passed: bool = absf(center_height) < 0.05 \
		and bank_height > center_height + 0.5 \
		and path_overlay == 1 \
		and creek_base == 2 \
		and starter_unchanged \
		and reopened_data.get_regions_active().size() == 4
	print("Nature course Terrain3D reopen: center %.2f m, woodland bank %.2f m, path overlay %d, creek base %d, four regions %s, starter unchanged %s" % [
		center_height, bank_height, path_overlay, creek_base,
		str(reopened_data.get_regions_active().size() == 4), str(starter_unchanged),
	])
	reopened.free()
	if not passed:
		push_error("Nature Course Terrain3D save/reopen verification failed.")
		quit(1)
	else:
		print("Nature Course terrain paint and local dataset verification passed.")
		quit(0)


func _new_terrain() -> Node:
	var terrain := ClassDB.instantiate("Terrain3D") as Node
	terrain.set("clipmap_target", _builder_camera.get_path())
	terrain.set("free_editor_textures", false)
	terrain.set("data_directory", COURSE_DATA_DIR)
	terrain.set("collision_mode", ClassDB.class_get_integer_constant("Terrain3DCollision", "FULL_GAME"))
	return terrain


func _create_images(height_map: Image) -> Array[Image]:
	var images: Array[Image] = []
	images.resize(Terrain3DRegion.TYPE_MAX)
	images[Terrain3DRegion.TYPE_HEIGHT] = height_map
	var control_map := Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RF)
	control_map.fill(Color(0.0, 0.0, 0.0, 0.0))
	images[Terrain3DRegion.TYPE_CONTROL] = control_map
	return images


func _make_heightmap() -> Image:
	var height_map := Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RF)
	for map_y in GRID_SIZE:
		var world_z := float(WORLD_MIN + map_y)
		for map_x in GRID_SIZE:
			var world_x := float(WORLD_MIN + map_x)
			height_map.set_pixel(map_x, map_y, Color(_course_height(world_x, world_z), 0.0, 0.0, 1.0))
	return height_map


func _course_height(world_x: float, world_z: float) -> float:
	# Keep every measured lane and the main route at the 0 m datum. The terrain
	# rises gradually beyond the playable rectangle to make a woodland bowl.
	var outside_x := maxf(absf(world_x) - 12.0, 0.0)
	var outside_z := maxf(maxf(world_z - 33.0, -61.0 - world_z), 0.0)
	var outside := maxf(outside_x, outside_z)
	var bank := smoothstep(0.0, 18.0, outside)
	var height := bank * (3.3 + 0.30 * sin(world_x * 0.19 + world_z * 0.055) + 0.18 * cos(world_z * 0.14))

	# A soft creek shoulder rolls the ground around the 5 x 8 m wading pool.
	var creek_radius := Vector2(world_x / 3.35, (world_z + 46.0) / 4.85).length()
	var creek_bank := exp(-pow((creek_radius - 1.08) / 0.32, 2.0)) * 0.42
	height += creek_bank
	return height


func _paint_course(data) -> void:
	for world_z in range(WORLD_MIN, WORLD_MIN + GRID_SIZE):
		for world_x in range(WORLD_MIN, WORLD_MIN + GRID_SIZE):
			var point := Vector2(float(world_x), float(world_z))
			var position := Vector3(point.x, 0.0, point.y)
			data.set_control_base_id(position, 0)
			data.set_control_overlay_id(position, 0)
			data.set_control_blend(position, 0.0)

			var creek_distance := _ellipse_radius(point, Vector2(0.0, -46.0), Vector2(3.3, 4.8))
			if creek_distance <= 0.78:
				data.set_control_base_id(position, 2)
			elif creek_distance < 1.65:
				data.set_control_overlay_id(position, 2)
				data.set_control_blend(position, _quantize(1.0 - smoothstep(0.78, 1.65, creek_distance)))

			var path_distance := _distance_to_polyline(point, MAIN_TRAIL)
			for side_route in SIDE_ROUTES:
				path_distance = minf(path_distance, _distance_to_polyline(point, side_route))
			if path_distance < 4.6:
				data.set_control_overlay_id(position, 1)
				data.set_control_blend(position, _quantize(1.0 - smoothstep(1.55, 4.6, path_distance)))

			var stone_distance := INF
			for accent in STONE_ACCENTS:
				stone_distance = minf(stone_distance, point.distance_to(accent))
			if stone_distance < 3.4 and path_distance > 1.4:
				data.set_control_overlay_id(position, 3)
				data.set_control_blend(position, _quantize(1.0 - smoothstep(0.8, 3.4, stone_distance)))


func _distance_to_polyline(point: Vector2, points: Array) -> float:
	var closest := INF
	for index in range(points.size() - 1):
		var start: Vector2 = points[index]
		var finish: Vector2 = points[index + 1]
		var segment := finish - start
		var amount := clampf((point - start).dot(segment) / maxf(segment.length_squared(), 0.0001), 0.0, 1.0)
		closest = minf(closest, point.distance_to(start + segment * amount))
	return closest


func _ellipse_radius(point: Vector2, center: Vector2, radii: Vector2) -> float:
	return Vector2((point.x - center.x) / radii.x, (point.y - center.y) / radii.y).length()


func _quantize(value: float) -> float:
	return roundf(clampf(value, 0.0, 1.0) * CONTROL_BLEND_STEPS) / CONTROL_BLEND_STEPS


func _region_hashes(resource_directory: String) -> Dictionary[String, String]:
	var result: Dictionary[String, String] = {}
	var absolute_directory := ProjectSettings.globalize_path(resource_directory)
	var directory := DirAccess.open(absolute_directory)
	if directory == null:
		return result
	for filename in directory.get_files():
		if filename.begins_with("terrain3d") and filename.ends_with(".res"):
			var file := FileAccess.open(absolute_directory.path_join(filename), FileAccess.READ)
			if file != null:
				result[filename] = FileAccess.get_sha256(absolute_directory.path_join(filename))
	return result
