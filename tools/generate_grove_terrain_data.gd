extends SceneTree

## Generates the First Steps Grove Terrain3D dataset into
## res://levels/first_steps/terrain/grove_data (4 regions over [-64, +64] m).
## Never modifies designer_starter_data/ or valley_data/.

const REGION_SIZE := 64
const GRID_SIZE := 128
const WORLD_MIN := -64
const DEFAULT_DATA_DIR := "res://levels/first_steps/terrain/grove_data"
const STARTER_DATA_DIR := "res://levels/first_steps/terrain/designer_starter_data"
const VALLEY_DATA_DIR := "res://levels/first_steps/terrain/valley_data"
const CONTROL_BLEND_STEPS := 255.0

# Walkable paths as Vector3(x, y, z) polylines for smooth terrain grading + Warm Path (slot 1) paint.
const MAIN_LOW_PATH: Array[Vector3] = [
	Vector3(-15.0, 2.0, 48.0),  # A Leaf den
	Vector3(-12.0, 3.0, 40.0),  # B Berry curtain
	Vector3(-7.0, 3.5, 30.0),   # C Listening bank
	Vector3(-2.0, 2.2, 27.5),   # Bank bend down to D
	Vector3(3.0, 0.8, 24.0),    # D Berry porters
	Vector3(5.5, 0.9, 18.0),    # Approach south of pool
	Vector3(6.5, 0.95, 12.0),   # H west dry bank
	Vector3(10.5, 1.15, 6.0),   # North of pool toward I
	Vector3(14.0, 1.4, 0.0),    # I Tassel garden
	Vector3(7.0, 1.75, -2.5),   # Approach J from east
	Vector3(0.0, 2.0, -4.0),    # J Village square
	Vector3(-5.0, 3.0, -12.0),  # K Moss seat
]

const DIRECT_BYPASS_H_TO_J: Array[Vector3] = [
	Vector3(6.5, 0.95, 12.0),   # H west dry bank
	Vector3(3.5, 1.45, 4.0),    # Direct north-northwest bypass
	Vector3(0.0, 2.0, -4.0),    # J Village square
]

const WEST_SPUR_AND_FALLBACK: Array[Vector3] = [
	Vector3(-7.0, 3.5, 30.0),   # C Listening bank
	Vector3(-14.0, 2.75, 23.0), # West spur saddle
	Vector3(-20.0, 2.0, 16.0),  # F Climb foot dry bowl
	Vector3(-13.0, 1.4, 14.5),  # Fallback east toward underpass
	Vector3(-5.0, 0.9, 13.0),   # Under E bridge floor
	Vector3(6.5, 0.95, 12.0),   # Connects under E to H dry bank
]

const UNDER_E_TO_J: Array[Vector3] = [
	Vector3(-5.0, 0.9, 13.0),   # Under E bridge floor
	Vector3(-7.5, 1.4, 4.5),    # West side of square apron
	Vector3(0.0, 2.0, -4.0),    # J Village square
]

const FAR_FOOTPATH_N: Array[Vector3] = [
	Vector3(0.0, 2.0, -4.0),    # J Village square
	Vector3(12.0, 2.0, -8.0),   # East apron
	Vector3(24.0, 2.2, -12.0),  # N Far footpath
	Vector3(34.0, 2.7, -17.0),  # Curves behind convex bank
	Vector3(44.0, 3.4, -24.0),  # Continues out of sight
]

const RUNNEL_CHANNEL: Array[Vector3] = [
	Vector3(11.0, 0.45, 7.5),   # North inlet to dew hollow
	Vector3(10.5, 0.40, 12.0),  # H Dew hollow pool center
	Vector3(13.5, 0.40, 16.5),  # Pool lip
	Vector3(18.5, 0.30, 24.0),  # Narrow SE notch
	Vector3(25.0, 0.20, 34.0),  # Outflow channel
	Vector3(34.0, 0.10, 48.0),  # Far SE drainage
]

# Discrete local grade anchors (center XZ, radius inner/outer, target Y).
const PAD_ANCHORS := [
	{"pos": Vector2(-15.0, 48.0), "r_in": 2.5, "r_out": 6.0, "y": 2.0},   # A Leaf den
	{"pos": Vector2(-12.0, 40.0), "r_in": 2.2, "r_out": 5.5, "y": 3.0},   # B Berry curtain
	{"pos": Vector2(-7.0, 30.0), "r_in": 2.5, "r_out": 6.0, "y": 3.5},    # C Listening bank
	{"pos": Vector2(3.0, 24.0), "r_in": 2.8, "r_out": 6.5, "y": 0.8},     # D Berry porters
	{"pos": Vector2(-5.0, 13.0), "r_in": 2.5, "r_out": 5.8, "y": 0.9},    # Under E floor
	{"pos": Vector2(-20.0, 16.0), "r_in": 3.2, "r_out": 7.0, "y": 2.0},   # F Climb foot bowl
	{"pos": Vector2(10.5, 12.0), "r_in": 2.4, "r_out": 5.5, "y": 0.4},    # H Pool center
	{"pos": Vector2(6.5, 12.0), "r_in": 1.6, "r_out": 3.8, "y": 0.95},    # H West dry bank
	{"pos": Vector2(14.0, 0.0), "r_in": 2.5, "r_out": 6.0, "y": 1.4},     # I Tassel garden
	{"pos": Vector2(2.0, -37.0), "r_in": 15.0, "r_out": 22.0, "y": 1.5},  # M Oak base (applied before L/K pockets)
	{"pos": Vector2(0.0, -4.0), "r_in": 5.5, "r_out": 11.0, "y": 2.0},    # J Village square
	{"pos": Vector2(-5.0, -12.0), "r_in": 2.4, "r_out": 5.5, "y": 3.0},   # K Moss seat
	{"pos": Vector2(1.0, -17.0), "r_in": 2.8, "r_out": 6.0, "y": 3.0},    # L Birth fold
	{"pos": Vector2(24.0, -12.0), "r_in": 2.5, "r_out": 6.5, "y": 2.2},   # N Far footpath
]

var _data_dir: String = DEFAULT_DATA_DIR
var _camera: Camera3D


func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	if not ClassDB.class_exists("Terrain3D") or not ClassDB.class_exists("Terrain3DRegion"):
		push_error("Terrain3D GDExtension is unavailable. Enable res://addons/terrain_3d/plugin.cfg first.")
		quit(1)
		return

	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--grove-data-dir="):
			_data_dir = arg.trim_prefix("--grove-data-dir=")

	if _data_dir == STARTER_DATA_DIR or _data_dir == VALLEY_DATA_DIR:
		push_error("Refusing to overwrite protected terrain directory: %s" % _data_dir)
		quit(1)
		return

	if not _prepare_dir(_data_dir):
		quit(1)
		return

	_camera = Camera3D.new()
	_camera.name = "GroveTerrainBuilderCamera"
	root.add_child(_camera)
	_camera.current = true

	var terrain := ClassDB.instantiate("Terrain3D") as Node
	terrain.set("clipmap_target", _camera.get_path())
	terrain.set("free_editor_textures", false)
	terrain.set("data_directory", _data_dir)
	root.add_child(terrain)
	await process_frame
	terrain.set("region_size", REGION_SIZE)
	terrain.set("vertex_spacing", 1.0)
	var data = terrain.get("data")
	if data == null:
		push_error("Terrain3D failed to initialize data resource.")
		quit(1)
		return

	var images := _create_images(_make_grove_heightmap())
	data.import_images(images, Vector3(WORLD_MIN, 0.0, WORLD_MIN))
	_paint_grove(data)
	data.update_maps()
	data.calc_height_range(true)
	data.save_directory(_data_dir)
	print("Saved Grove Terrain3D data to %s (%d regions)." % [_data_dir, data.get_regions_active().size()])

	var verified := await _verify_reopen()
	terrain.free()
	if not verified:
		quit(1)
		return
	print("Grove Terrain3D generation & reopen verification passed.")
	quit(0)


func _prepare_dir(res_path: String) -> bool:
	var abs_path := ProjectSettings.globalize_path(res_path)
	if DirAccess.dir_exists_absolute(abs_path):
		var dir := DirAccess.open(abs_path)
		if dir != null:
			for file_name in dir.get_files():
				if file_name.ends_with(".res"):
					dir.remove(file_name)
	else:
		var err := DirAccess.make_dir_recursive_absolute(abs_path)
		if err != OK:
			push_error("Could not create directory %s (err=%d)" % [abs_path, err])
			return false
	return true


func _create_images(height_map: Image) -> Array[Image]:
	var images: Array[Image] = []
	images.resize(Terrain3DRegion.TYPE_MAX)
	images[Terrain3DRegion.TYPE_HEIGHT] = height_map
	var control_map := Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RF)
	control_map.fill(Color(0.0, 0.0, 0.0, 0.0))
	images[Terrain3DRegion.TYPE_CONTROL] = control_map
	return images


func _make_grove_heightmap() -> Image:
	var height_map := Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RF)
	for y in range(GRID_SIZE):
		var world_z := float(WORLD_MIN + y)
		for x in range(GRID_SIZE):
			var world_x := float(WORLD_MIN + x)
			var h := _grove_height(world_x, world_z)
			height_map.set_pixel(x, y, Color(h, 0.0, 0.0, 1.0))
	return height_map


func _grove_height(wx: float, wz: float) -> float:
	var xz := Vector2(wx, wz)

	# Base bowl shape: gentle clay rise in south, higher west shoulder, gentler east drainage.
	var nx := wx / 64.0
	var nz := wz / 64.0
	var h := 2.2 + 2.4 * nx * nx + 1.8 * nz * nz
	# West shoulder rise behind F/G
	if wx < -24.0:
		h += 3.5 * smoothstep(-24.0, -58.0, wx)
	# South clay crescent behind A
	if wz > 50.0:
		h += 3.2 * smoothstep(50.0, 63.0, wz)
	# East gentle rim outside I/N, keeping SE drainage notch lower
	if wx > 28.0:
		var east_rise := 2.8 * smoothstep(28.0, 60.0, wx)
		var notch_suppression := 1.0 - 0.7 * exp(-pow((wz - 32.0) / 14.0, 2.0))
		h += east_rise * notch_suppression
	# Convex bank north of N curve (around (32, -20))
	h += 2.6 * exp(-pow(xz.distance_to(Vector2(26.0, -24.0)) / 9.0, 2.0))
	# Gentle natural undulation away from stations
	h += 0.14 * sin(wx * 0.11 + wz * 0.05) * cos(wz * 0.09)

	# Grade along walkable path polylines
	var paths: Array[Array] = [
		MAIN_LOW_PATH,
		DIRECT_BYPASS_H_TO_J,
		WEST_SPUR_AND_FALLBACK,
		UNDER_E_TO_J,
		FAR_FOOTPATH_N,
	]
	for poly in paths:
		var res := _closest_on_polyline(xz, poly)
		var w := 1.0 - smoothstep(2.0, 6.2, res.x)
		h = lerpf(h, res.y, w)

	# East runnel / dew hollow drainage cut
	var runnel_res := _closest_on_polyline(xz, RUNNEL_CHANNEL)
	var runnel_w := 1.0 - smoothstep(1.3, 4.2, runnel_res.x)
	h = lerpf(h, runnel_res.y, runnel_w)

	# Enforce exact footing around all station pads
	for anchor in PAD_ANCHORS:
		var d := xz.distance_to(anchor["pos"])
		var w := 1.0 - smoothstep(anchor["r_in"], anchor["r_out"], d)
		h = lerpf(h, anchor["y"], w)

	# Re-enforce narrow SE overflow notch & pool depression around (10.5, 12) so banks stay crisp
	var pool_d := xz.distance_to(Vector2(10.5, 12.0))
	var pool_w := 1.0 - smoothstep(1.6, 3.6, pool_d)
	h = lerpf(h, 0.4, pool_w)

	return h


func _paint_grove(data) -> void:
	for wz in range(WORLD_MIN, WORLD_MIN + GRID_SIZE):
		for wx in range(WORLD_MIN, WORLD_MIN + GRID_SIZE):
			var pos := Vector3(float(wx), 0.0, float(wz))
			var xz := Vector2(float(wx), float(wz))

			# Default base: slot 0 (Meadow Grass)
			data.set_control_base_id(pos, 0)
			data.set_control_overlay_id(pos, 0)
			data.set_control_blend(pos, 0.0)

			# Slot 2 (Creek Earth) in east drainage hollow, SE outflow, and damp underpass under E
			var d_runnel := _closest_on_polyline(xz, RUNNEL_CHANNEL).x
			var d_under_e := xz.distance_to(Vector2(-5.0, 13.0))
			if d_runnel < 4.5 or d_under_e < 3.2:
				var earth_d := minf(d_runnel, d_under_e + 0.6)
				if earth_d <= 1.8:
					data.set_control_base_id(pos, 2)
				else:
					data.set_control_overlay_id(pos, 2)
					data.set_control_blend(pos, _quantize(1.0 - smoothstep(1.8, 4.5, earth_d)))
				continue

			# Slot 1 (Warm Path) along all walkable routes & square apron
			var min_path_d := INF
			for poly in [MAIN_LOW_PATH, DIRECT_BYPASS_H_TO_J, WEST_SPUR_AND_FALLBACK, UNDER_E_TO_J, FAR_FOOTPATH_N]:
				min_path_d = minf(min_path_d, _closest_on_polyline(xz, poly).x)
			# Broaden apron around J (0, -4) and L (1, -17)
			min_path_d = minf(min_path_d, maxf(0.0, xz.distance_to(Vector2(0.0, -4.0)) - 3.0))
			min_path_d = minf(min_path_d, maxf(0.0, xz.distance_to(Vector2(1.0, -17.0)) - 1.5))

			if min_path_d < 4.2:
				data.set_control_base_id(pos, 0)
				data.set_control_overlay_id(pos, 1)
				data.set_control_blend(pos, _quantize(1.0 - smoothstep(1.3, 4.2, min_path_d)))
				continue

			# Slot 4 (InteractiveMeadow) focused off-trail lush pockets:
			# 1) H->I verge near CreekVegetation (12.6, 4.4)
			# 2) C->D south-east slope meadow (0.5, 29.0)
			# 3) A->B east verge (-9.0, 44.5)
			# 4) J west/south lawn skirt (-6.5, -1.5)
			var meadow_d := minf(
				minf(xz.distance_to(Vector2(12.6, 4.4)), xz.distance_to(Vector2(0.5, 29.0))),
				minf(xz.distance_to(Vector2(-9.0, 44.5)), xz.distance_to(Vector2(-6.5, -1.5)))
			)
			if meadow_d < 3.4:
				if meadow_d <= 2.1:
					data.set_control_base_id(pos, 4)
					data.set_control_overlay_id(pos, 4)
					data.set_control_blend(pos, 0.0)
				else:
					data.set_control_base_id(pos, 0)
					data.set_control_overlay_id(pos, 4)
					data.set_control_blend(pos, _quantize(1.0 - smoothstep(2.1, 3.4, meadow_d)))
				continue

			# Slot 3 (Mossy Stone) accents around F bowl perimeter, K/L buttress edges, and C crest
			var stone_d := minf(
				absf(xz.distance_to(Vector2(-20.0, 16.0)) - 4.0),
				absf(xz.distance_to(Vector2(-5.0, -12.0)) - 3.6)
			)
			stone_d = minf(stone_d, xz.distance_to(Vector2(-7.0, 27.0)))
			if stone_d < 2.8:
				data.set_control_base_id(pos, 0)
				data.set_control_overlay_id(pos, 3)
				data.set_control_blend(pos, _quantize(1.0 - smoothstep(0.8, 2.8, stone_d)))


func _quantize(value: float) -> float:
	return roundf(clampf(value, 0.0, 1.0) * CONTROL_BLEND_STEPS) / CONTROL_BLEND_STEPS


func _closest_on_polyline(xz: Vector2, poly: Array) -> Vector2:
	var best_d := INF
	var best_y := 0.0
	for i in range(poly.size() - 1):
		var a: Vector3 = poly[i]
		var b: Vector3 = poly[i + 1]
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var ab := b2 - a2
		var len_sq := ab.length_squared()
		var t := 0.0 if len_sq < 0.0001 else clampf((xz - a2).dot(ab) / len_sq, 0.0, 1.0)
		var proj := a2 + ab * t
		var d := xz.distance_to(proj)
		if d < best_d:
			best_d = d
			best_y = lerpf(a.y, b.y, t)
	return Vector2(best_d, best_y)


func _verify_reopen() -> bool:
	var reloaded := ClassDB.instantiate("Terrain3D") as Node
	reloaded.set("clipmap_target", _camera.get_path())
	reloaded.set("free_editor_textures", false)
	reloaded.set("data_directory", _data_dir)
	root.add_child(reloaded)
	await process_frame
	reloaded.set("region_size", REGION_SIZE)
	reloaded.set("vertex_spacing", 1.0)
	var data = reloaded.get("data")
	if data == null:
		push_error("Reloaded GroveTerrain failed to initialize data.")
		reloaded.free()
		return false
	data.load_directory(_data_dir)
	if data.get_regions_active().size() != 4:
		push_error("Reloaded GroveTerrain does not have 4 active regions.")
		reloaded.free()
		return false
	var check_points := {
		"A": Vector3(-15.0, 0.0, 48.0),
		"B": Vector3(-12.0, 0.0, 40.0),
		"C": Vector3(-7.0, 0.0, 30.0),
		"D": Vector3(3.0, 0.0, 24.0),
		"under_E": Vector3(-5.0, 0.0, 13.0),
		"F": Vector3(-20.0, 0.0, 16.0),
		"H_pool": Vector3(10.5, 0.0, 12.0),
		"H_bank": Vector3(6.5, 0.0, 12.0),
		"I": Vector3(14.0, 0.0, 0.0),
		"J": Vector3(0.0, 0.0, -4.0),
		"K": Vector3(-5.0, 0.0, -12.0),
		"L": Vector3(1.0, 0.0, -17.0),
		"N": Vector3(24.0, 0.0, -12.0),
	}
	for k in check_points:
		var p: Vector3 = check_points[k]
		var h: float = data.get_height(p)
		if not is_finite(h):
			push_error("Invalid height at station %s" % k)
			reloaded.free()
			return false
		print("TERRAIN_STATION ", k, " height=", snappedf(h, 0.01))
	reloaded.free()
	return true
