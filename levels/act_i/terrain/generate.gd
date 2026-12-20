extends SceneTree
## Rebuild only Act I's owned Terrain3D regions. Run through tools/launch.gd.
## Pass -- --replace to overwrite the generated data directory.

const DATA_DIR := "res://levels/act_i/terrain/data"
const MIN_X := -192
const MIN_Z := -192
const WIDTH := 448
const DEPTH := 320
const REGION := 64

# Survey coordinates are east and north; Godot uses negative Z for north.
const CREEK := [Vector2(-92, -31), Vector2(23, -30), Vector2(79, -35),
	Vector2(109, -22), Vector2(133, -4), Vector2(155, 8)]
const DRIVE := [Vector2(-145, 123), Vector2(-110, 80), Vector2(-85, 50),
	Vector2(-67, 37), Vector2(-60, 20), Vector2(-60, 0),
	Vector2(-55, -11), Vector2(-45, -14), Vector2(-15, -14),
	Vector2(-8, -12), Vector2(-8, -5)]
const WALK := [Vector2(3, 0), Vector2(3, -5), Vector2(78, -5), Vector2(84, -5)]
const TRAIL := [Vector2(84, -5), Vector2(101, -5), Vector2(115, 2),
	Vector2(122, 15), Vector2(132, 22), Vector2(145, 23),
	Vector2(151, 38), Vector2(161, 49), Vector2(176, 53),
	Vector2(184, 66), Vector2(198, 77), Vector2(211, 79)]

var _camera: Camera3D
var _noise := FastNoiseLite.new()


func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
	_noise.seed = 276
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.012
	_noise.fractal_octaves = 3
	var grid_path := ""
	var grid_only := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--height-grid="):
			grid_path = argument.trim_prefix("--height-grid=")
		elif argument == "--height-grid-only":
			grid_only = true
	if not grid_path.is_empty():
		if not grid_path.is_absolute_path() or not _write_height_grid(grid_path):
			push_error("Cannot write height grid: " + grid_path)
			quit(1)
			return
	if grid_only:
		quit(0 if not grid_path.is_empty() else 1)
		return
	if not ClassDB.class_exists("Terrain3D") or not ClassDB.class_exists("Terrain3DRegion"):
		push_error("Terrain3D is unavailable.")
		quit(1)
		return
	var directory := ProjectSettings.globalize_path(DATA_DIR)
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		push_error("Cannot create " + DATA_DIR)
		quit(1)
		return
	var existing: Array[String] = []
	var region_name := RegEx.new()
	region_name.compile("^terrain3d[_-][0-9]{2}[_-][0-9]{2}\\.res$")
	for file in DirAccess.get_files_at(directory):
		if region_name.search(file) != null:
			existing.append(file)
	if not existing.is_empty():
		if not OS.get_cmdline_user_args().has("--replace"):
			push_error("Refusing to overwrite Act I terrain. Pass --replace.")
			quit(1)
			return
		for file in existing:
			if DirAccess.remove_absolute(directory.path_join(file)) != OK:
				push_error("Cannot remove " + file)
				quit(1)
				return

	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.current = true
	var terrain := ClassDB.instantiate("Terrain3D") as Node
	terrain.set("clipmap_target", _camera.get_path())
	terrain.set("free_editor_textures", false)
	terrain.set("data_directory", DATA_DIR)
	root.add_child(terrain)
	await process_frame
	terrain.set("region_size", REGION)
	terrain.set("vertex_spacing", 1.0)
	var data = terrain.get("data")
	if data == null:
		push_error("Terrain3D did not initialize.")
		quit(1)
		return
	var images: Array[Image] = []
	images.resize(Terrain3DRegion.TYPE_MAX)
	var heights := Image.create(WIDTH, DEPTH, false, Image.FORMAT_RF)
	var controls := Image.create(WIDTH, DEPTH, false, Image.FORMAT_RF)
	# Terrain3D stores the base texture ID in bits 27..31 of a float.
	var colors: Array[Color] = []
	for id in 3:
		var bits := PackedInt32Array([id << 27]).to_byte_array()
		colors.append(Color(bits.decode_float(0), 0, 0, 1))
	for iz in DEPTH:
		for ix in WIDTH:
			var p := Vector2(MIN_X + ix, -(MIN_Z + iz))
			var creek := _nearest(p, CREEK)
			var drive := _nearest(p, DRIVE).x
			var walk := _nearest(p, WALK).x
			var trail := _nearest(p, TRAIL).x
			var h := _height(p, creek, drive, walk, trail)
			var lake_q := Vector2((p.x + 112.0) / 46.0, p.y / 44.0).length()
			var texture_id := 0
			if drive < 3.5 or walk < 1.1 or trail < 1.4:
				texture_id = 1
			if lake_q < 1.06 or creek.x < 3.4:
				texture_id = 2
			heights.set_pixel(ix, iz, Color(h, 0, 0, 1))
			controls.set_pixel(ix, iz, colors[texture_id])
	images[Terrain3DRegion.TYPE_HEIGHT] = heights
	images[Terrain3DRegion.TYPE_CONTROL] = controls
	data.import_images(images, Vector3(MIN_X, 0, MIN_Z))
	data.update_maps()
	data.calc_height_range(true)
	print("Act I terrain regions: ", data.get_regions_active().size())
	data.save_directory(DATA_DIR)
	terrain.free()
	await process_frame
	var reopened := ClassDB.instantiate("Terrain3D") as Node
	reopened.set("clipmap_target", _camera.get_path())
	reopened.set("free_editor_textures", false)
	reopened.set("data_directory", DATA_DIR)
	root.add_child(reopened)
	await process_frame
	var loaded = reopened.get("data")
	var valid: bool = loaded.get_regions_active().size() == (WIDTH / REGION) * (DEPTH / REGION)
	for sample in [
		Vector3(3, -0.45, 0), Vector3(42, 0, 0.5), Vector3(-112, -3.2, 0),
		Vector3(211, 0, -79), Vector3(215, -4.0 / 3.0, -79),
		Vector3(216, -5.0 / 3.0, -79), Vector3(217, -2, -79)]:
		var actual: float = loaded.get_height(Vector3(sample.x, 0, sample.z))
		print("Act I terrain ", Vector2(sample.x, -sample.z), " height ", actual)
		if not is_finite(actual) or absf(actual - sample.y) > 0.04:
			valid = false
	reopened.free()
	if not valid:
		push_error("Act I terrain failed save and reopen checks.")
	quit(0 if valid else 1)


## Return distance and progress along the closest point, as a fraction of length.
func _nearest(p: Vector2, line: Array) -> Vector2:
	var best := INF
	var along := 0.0
	var walked := 0.0
	for i in range(1, line.size()):
		var a: Vector2 = line[i - 1]
		var b: Vector2 = line[i]
		var delta := b - a
		var length := delta.length()
		var t := clampf((p - a).dot(delta) / delta.length_squared(), 0.0, 1.0)
		var distance := p.distance_to(a + delta * t)
		if distance < best:
			best = distance
			along = walked + t * length
		walked += length
	return Vector2(best, along / walked)


func _height(p: Vector2, creek: Vector2, drive: float, walk: float, trail: float) -> float:
	# Overlapping, winding ridges rise toward the edge of the survey. Their
	# shared height field keeps the corners continuous.
	var east := float(MIN_X + WIDTH - 1) - p.x
	var west := p.x - float(MIN_X)
	var north := float(-MIN_Z) - p.y
	var south := p.y + float(MIN_Z + DEPTH - 1)
	var west_ridge := 1.0 - smoothstep(14.0, 72.0 + 10.0 * sin(p.y * 0.033), west)
	var east_ridge := 1.0 - smoothstep(14.0, 72.0 + 10.0 * cos(p.y * 0.037), east)
	# Beyond the slip, keep a low basin before the distant rise so the
	# landing looks into receding woodland. Feather it into the side ridges.
	var landing_corridor := 1.0 - smoothstep(16.0, 65.0, absf(p.y - 79.0))
	east_ridge = lerpf(east_ridge, 0.27 * (1.0 - smoothstep(0.0, 30.0, east)),
		landing_corridor)
	var north_ridge := 1.0 - smoothstep(16.0, 76.0 + 12.0 * sin(p.x * 0.028), north)
	var south_ridge := 1.0 - smoothstep(16.0, 80.0 + 10.0 * cos(p.x * 0.031), south)
	var ridge := 1.0 - (1.0 - west_ridge) * (1.0 - east_ridge) \
		* (1.0 - north_ridge) * (1.0 - south_ridge)
	var noise := _noise.get_noise_2d(p.x, p.y)
	var hills := ridge * (19.0 + 5.0 * noise + 2.0 * sin(p.x * 0.046 + p.y * 0.039))
	# Smaller, uneven rises and low trail banks break up the forest floor.
	var floor_height := 1.0 + 1.35 * noise + 0.35 * sin(p.x * 0.063 + p.y * 0.044)
	var bank := smoothstep(3.0, 10.0, trail) * (1.0 - smoothstep(17.0, 30.0, trail))
	var h := floor_height + hills + bank * (0.8 + 0.55 * noise)
	var home_field := Vector2(maxf(absf(p.x - 27.0) - 60.0, 0.0),
		maxf(absf(p.y - 8.5) - 29.5, 0.0)).length()
	h *= smoothstep(0.0, 26.0, home_field)
	var route_distance := minf(drive, minf(walk, trail))
	h *= smoothstep(3.5, 34.0, route_distance)
	var q := Vector2((p.x + 112.0) / 46.0, p.y / 44.0).length()
	h *= smoothstep(1.1, 1.65, q)
	h = lerpf(-3.2, h, smoothstep(0.82, 1.13, q))
	# Bed and banks rise gently from the lake to the wooded head.
	var water := lerpf(-1.2, 0.8, creek.y)
	var bed := water - 0.8 + 0.8 * smoothstep(1.0, 2.5, creek.x)
	h = lerpf(bed, h, smoothstep(2.5, maxf(6.0, 2.5 + absf(h - bed) * 3.0), creek.x))
	# Preserve the measured straight bank and its landing.
	var bank_x := smoothstep(207.0, 211.0, p.x) * (1.0 - smoothstep(220.0, 224.0, p.x))
	var bank_z := 1.0 - smoothstep(3.0, 9.0, absf(p.y - 79.0))
	var grade := -clampf(p.x - 211.0, 0.0, 6.0) / 3.0
	h = lerpf(h, grade, bank_x * bank_z)
	# Keep the clearing and seat contacts level beyond the slip. The distant
	# rise has short eased ends and a near-constant, gentle middle grade.
	var distance := clampf(p.x - 229.0, 0.0, 26.0)
	var rise: float
	if distance < 3.0:
		rise = distance * distance / 6.0
	elif distance > 23.0:
		var remaining := 26.0 - distance
		rise = 23.0 - remaining * remaining / 6.0
	else:
		rise = distance - 1.5
	var clearing := -2.0 + 7.0 * rise / 23.0
	var clearing_x := smoothstep(217.0, 219.0, p.x)
	var clearing_z := 1.0 - smoothstep(3.0, 36.0, absf(p.y - 79.0))
	h = lerpf(h, clearing, clearing_x * clearing_z)
	# The cottage sits above a level garden 450 mm below its threshold.
	# Feather the small garden cut into the existing survey outside the lot.
	var lot_distance := Vector2(maxf(absf(p.x) - 6.0, 0.0),
		maxf(maxf(-10.0 - p.y, p.y - 9.0), 0.0)).length()
	var lot_weight := 1.0 - smoothstep(0.0, 3.0, lot_distance)
	return lerpf(h, -0.45, lot_weight)


## Raw little-endian float32, one metre per sample. Rows follow Godot +Z.
func _write_height_grid(path: String) -> bool:
	var values := PackedFloat32Array()
	values.resize(WIDTH * DEPTH)
	for iz in DEPTH:
		for ix in WIDTH:
			var p := Vector2(MIN_X + ix, -(MIN_Z + iz))
			values[iz * WIDTH + ix] = _height(p, _nearest(p, CREEK),
				_nearest(p, DRIVE).x, _nearest(p, WALK).x, _nearest(p, TRAIL).x)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(values.to_byte_array())
	file.close()
	print("Act I height grid: ", path, " ", WIDTH, "x", DEPTH)
	return true
