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


func _initialize() -> void:
	call_deferred("_build")


func _build() -> void:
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
		Vector3(3, 0, 0), Vector3(42, 0, 0.5), Vector3(-112, -3.2, 0),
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
	# Low rolling ground outside the surveyed routes.
	var h := 0.35 * sin(p.x * 0.035) * cos(p.y * 0.029) + 0.18 * sin(p.y * 0.065)
	var home_field := Vector2(maxf(absf(p.x - 27.0) - 60.0, 0.0),
		maxf(absf(p.y - 8.5) - 29.5, 0.0)).length()
	h = lerpf(0.0, h, smoothstep(0.0, 8.0, home_field))
	var route := minf(drive / 4.0, minf(walk / 1.2, trail / 1.5))
	h = lerpf(0.0, h, smoothstep(1.0, 3.0, route))
	var q := Vector2((p.x + 112.0) / 46.0, p.y / 44.0).length()
	h = lerpf(-3.2, h, smoothstep(0.82, 1.13, q))
	# Bed and banks rise gently from the lake to the wooded head.
	var water := lerpf(-1.2, 0.8, creek.y)
	var bed := water - 0.8 + 0.8 * smoothstep(1.0, 2.5, creek.x)
	h = lerpf(bed, h, smoothstep(2.5, 6.0, creek.x))
	# Preserve the measured straight bank and its landing.
	var bank_x := smoothstep(207.0, 211.0, p.x) * (1.0 - smoothstep(220.0, 228.0, p.x))
	var bank_z := 1.0 - smoothstep(3.0, 9.0, absf(p.y - 79.0))
	var grade := -clampf(p.x - 211.0, 0.0, 6.0) / 3.0
	return lerpf(h, grade, bank_x * bank_z)
