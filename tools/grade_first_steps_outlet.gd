extends SceneTree

const TERRAIN := preload("res://levels/first_steps/terrain/creek_terrain.tscn")
const REGION := Vector2i(0, -1)
const REGION_SIZE: int = 64
const START_X: float = 19.0
const FULL_GRADE_X: float = 23.0
const BED_DEPTH: float = 0.66
const BANK_BLEND_WIDTH: float = 4.5
const WATERFALL_DROP: float = 1.25
const WATERFALL_GRADE_START: float = 47.45
const WATERFALL_GRADE_END: float = 49.15
const WATERFALL_LIP: Vector3 = Vector3(48.0, 0.28, -52.125)
const WATERFALL_PAINT_MIN_X: float = 42.0
const WATERFALL_PAINT_MAX_X: float = 64.0
const WATERFALL_PAINT_MIN_Z: float = -64.0
const WATERFALL_PAINT_MAX_Z: float = -42.0
const WATERFALL_CENTER_Z_AT_X46: float = -51.0
const WATERFALL_CENTER_SLOPE: float = 0.5625
const WATERFALL_NORMALIZER: float = 1.1473474844178637

# XZ center, waterline and wet half-width through the ridge beyond the swim area.
const COURSE: Array[Vector4] = [
	Vector4(16.5, -29.05, 0.69, 2.8),
	Vector4(20.0, -32.2, 0.61, 2.4),
	Vector4(24.0, -36.0, 0.54, 2.2),
	Vector4(28.0, -39.0, 0.48, 2.0),
	Vector4(32.0, -43.0, 0.41, 1.8),
	Vector4(38.0, -46.0, 0.35, 1.7),
	Vector4(46.0, -51.0, 0.29, 1.5),
	Vector4(54.0, -55.5, 0.24, 1.3),
	Vector4(62.0, -60.0, 0.20, 1.1),
	# Carry the graded bed from the last saved water section to the region edge.
	Vector4(64.0, -61.125, 0.19, 1.1),
]


func _initialize() -> void:
	call_deferred("_grade_region")


## The existing paint, collision layout and terrain outside this corridor are retained.
static func grade_height(point: Vector2, original: float) -> float:
	if point.x <= START_X or point.y > -23.0:
		return original

	var nearest_distance_squared := INF
	var waterline := 0.0
	var wet_width := 0.0
	for index in range(COURSE.size() - 1):
		var a := COURSE[index]
		var b := COURSE[index + 1]
		var start := Vector2(a.x, a.y)
		var direction := Vector2(b.x, b.y) - start
		var weight := clampf((point - start).dot(direction) / direction.length_squared(), 0.0, 1.0)
		var distance_squared := point.distance_squared_to(start + direction * weight)
		if distance_squared < nearest_distance_squared:
			nearest_distance_squared = distance_squared
			waterline = lerpf(a.z, b.z, weight)
			wet_width = lerpf(a.w, b.w, weight)

	var from_center := sqrt(nearest_distance_squared)
	if from_center >= wet_width + BANK_BLEND_WIDTH:
		return original
	var narrow_tail := smoothstep(49.0, 54.0, point.x)
	var relative_width := minf(from_center / (wet_width + 0.30 * narrow_tail), 1.0)
	var depth := lerpf(BED_DEPTH, 0.90, narrow_tail)
	# A flatter bed prevents the one-metre terrain grid from pinching the narrow outlet.
	var bed := waterline - depth + (depth + 0.15) * pow(relative_width, lerpf(2.0, 4.0, narrow_tail))
	bed += maxf(from_center - wet_width, 0.0) * 0.47
	var bank_blend := 1.0 - smoothstep(wet_width + 0.25, wet_width + BANK_BLEND_WIDTH, from_center)
	var entry_blend := smoothstep(START_X, FULL_GRADE_X, point.x)
	# Blend the cut depth at the margins so the grade is safe to reapply.
	var cut_ceiling := bed + (1.0 - bank_blend * entry_blend) * 12.0
	return minf(original, cut_ceiling)


## Absolute approved southeast outlet profile, evaluated from the regenerated
## pre-waterfall terrain height so rerunning it cannot subtract the drop again.
static func grade_waterfall_outlet_height(point: Vector2, base_height: float) -> float:
	if point.x < WATERFALL_PAINT_MIN_X or point.x >= WATERFALL_PAINT_MAX_X \
		or point.y < WATERFALL_PAINT_MIN_Z or point.y >= WATERFALL_PAINT_MAX_Z:
		return base_height
	var center_z := WATERFALL_CENTER_Z_AT_X46 - WATERFALL_CENTER_SLOPE * (point.x - 46.0)
	var distance := absf(point.y - center_z) / WATERFALL_NORMALIZER
	var wet_bed := 1.0 - smoothstep(1.25, 3.0, distance)
	var upper_swim := 0.57 * smoothstep(43.9, 45.1, point.x) * (1.0 - smoothstep(47.1, 48.0, point.x))
	var lower_swim := 0.48 * smoothstep(49.1, 51.4, point.x) * (1.0 - smoothstep(55.4, 57.0, point.x))
	var cut := (WATERFALL_DROP * smoothstep(WATERFALL_GRADE_START, WATERFALL_GRADE_END, point.x) \
		+ upper_swim + lower_swim) * wet_bed
	var bed := base_height - cut
	var terrace := smoothstep(42.0, 45.2, point.x) * (1.0 - smoothstep(55.5, 61.0, point.x))
	var bank := smoothstep(1.38, 2.05, distance) * (1.0 - smoothstep(4.8, 6.5, distance))
	var ground_waterline := WATERFALL_LIP.y - WATERFALL_DROP * smoothstep(
		WATERFALL_GRADE_START, WATERFALL_GRADE_END, point.x)
	var bank_height := ground_waterline + 0.38 + maxf(distance - 1.45, 0.0) * 0.37
	bank_height += sin(point.x * 0.9 + point.y * 0.81) * 0.14
	var shaped_height := lerpf(bed, minf(bed, bank_height), terrace * bank)
	if point.y > center_z:
		var exit_length := smoothstep(52.0, 53.8, point.x) * (1.0 - smoothstep(57.8, 60.2, point.x))
		var exit_width := smoothstep(0.70, 1.15, distance) * (1.0 - smoothstep(3.35, 4.15, distance))
		var exit_height := ground_waterline - 0.87 + maxf(distance - 0.80, 0.0) * 0.45
		shaped_height = lerpf(shaped_height, minf(shaped_height, exit_height), exit_length * exit_width)
	var lip_edge_distance := point.distance_to(Vector2(48.89, -50.48))
	var lip_bank := 1.0 - smoothstep(0.48, 1.47, lip_edge_distance)
	shaped_height = lerpf(shaped_height, maxf(shaped_height, 0.57), lip_bank)
	return shaped_height if absf(shaped_height - base_height) > 0.001 else base_height


## Applies the approved feathered Creek Earth bank paint to the scoped outlet.
## The assignments are absolute, so repeated generation preserves the same map.
static func apply_waterfall_outlet_paint(data: Object, point: Vector2) -> bool:
	if point.x < WATERFALL_PAINT_MIN_X or point.x >= WATERFALL_PAINT_MAX_X \
		or point.y < WATERFALL_PAINT_MIN_Z or point.y >= WATERFALL_PAINT_MAX_Z:
		return false
	var center_z := WATERFALL_CENTER_Z_AT_X46 - WATERFALL_CENTER_SLOPE * (point.x - 46.0)
	var distance := absf(point.y - center_z) / WATERFALL_NORMALIZER
	var terrace := smoothstep(42.0, 45.2, point.x) * (1.0 - smoothstep(55.5, 61.0, point.x))
	if terrace <= 0.55 or distance <= 1.65 or distance >= 5.1:
		return false
	var grass_blend := smoothstep(1.55, 4.4, distance) * terrace
	var blend := clampf(grass_blend + 0.16 + sin(point.x * 0.72 - point.y * 0.58) * 0.11, 0.0, 1.0)
	var world_position := Vector3(point.x, 0.0, point.y)
	if int(data.call("get_control_base_id", world_position)) == 2 \
		and int(data.call("get_control_overlay_id", world_position)) == 0 \
		and absf(float(data.call("get_control_blend", world_position)) - blend) <= 0.0021:
		return false
	data.call("set_control_base_id", world_position, 2)
	data.call("set_control_overlay_id", world_position, 0)
	data.call("set_control_blend", world_position, blend)
	return true


func _grade_region() -> void:
	var user_args := OS.get_cmdline_user_args()
	var write := user_args.has("--write-outlet")
	var data_directory := "res://levels/first_steps/terrain/valley_data"
	for argument in user_args:
		if argument.begins_with("--outlet-data-dir="):
			data_directory = argument.trim_prefix("--outlet-data-dir=")
	var generator_script := load("res://tools/generate_terrain_data.gd") as GDScript
	if generator_script == null:
		push_error("Could not load the valley generator to resolve the absolute outlet grade.")
		quit(1)
		return
	var generator: Object = generator_script.new()
	if not generator.has_method("get_base_valley_height"):
		push_error("The valley generator has no base-height sampler for the approved outlet grade.")
		quit(1)
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	var terrain := TERRAIN.instantiate() as Terrain3D
	terrain.data_directory = data_directory
	root.add_child(terrain)
	await physics_frame
	var data := terrain.data
	var region := data.get_region(REGION)
	if region == null:
		generator.free()
		push_error("Cannot find the First Steps outlet terrain region.")
		quit(1)
		return
	var control_before: Image = region.get_map(Terrain3DRegion.TYPE_CONTROL).duplicate()
	var colors := region.get_map(Terrain3DRegion.TYPE_COLOR).get_data()
	var changed := 0
	var painted := 0
	var largest_change := 0.0
	for z in range(-REGION_SIZE, 0):
		for x in range(int(START_X) + 1, REGION_SIZE):
			var world := Vector3(x, 0.0, z)
			var height := data.get_height(world)
			if not is_finite(height):
				continue
			var point := Vector2(x, z)
			var graded := grade_height(point, height)
			if _is_waterfall_outlet_point(point):
				var base_height := float(generator.call("get_base_valley_height", float(x), float(z)))
				graded = grade_waterfall_outlet_height(point, base_height)
			if absf(graded - height) > 0.00001:
				changed += 1
				largest_change = maxf(largest_change, absf(graded - height))
				if write:
					data.set_height(world, graded)
			if write and apply_waterfall_outlet_paint(data, point):
				painted += 1
	if write and (changed > 0 or painted > 0):
		var control_after: Image = region.get_map(Terrain3DRegion.TYPE_CONTROL)
		for map_y in control_before.get_height():
			for map_x in control_before.get_width():
				if control_before.get_pixel(map_x, map_y) == control_after.get_pixel(map_x, map_y):
					continue
				var world_x := float(map_x)
				var world_z := WATERFALL_PAINT_MIN_Z + float(map_y)
				if not _is_waterfall_outlet_point(Vector2(world_x, world_z)):
					generator.free()
					push_error("Outlet grading changed control paint outside the approved southeast corridor. The terrain was not saved.")
					quit(1)
					return
		if region.get_map(Terrain3DRegion.TYPE_COLOR).get_data() != colors:
			generator.free()
			push_error("Outlet grading changed the vertex color map. The terrain was not saved.")
			quit(1)
			return
		data.calc_height_range(true)
		data.set_region_modified(REGION, true)
		data.save_region(REGION, data_directory)
	generator.free()
	print("OUTLET GRADE write=", write, " height vertices=", changed, " bank paint cells=", painted,
		" largest height change=", largest_change, " m")
	quit(0)


static func _is_waterfall_outlet_point(point: Vector2) -> bool:
	return point.x >= WATERFALL_PAINT_MIN_X and point.x < WATERFALL_PAINT_MAX_X \
		and point.y >= WATERFALL_PAINT_MIN_Z and point.y < WATERFALL_PAINT_MAX_Z
