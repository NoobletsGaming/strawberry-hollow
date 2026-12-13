class_name SHTerrain3DAdapter
extends RefCounted
## Injected adapter for Terrain3D region resources and collision refresh.

const REGION_SIZE := 64
const SAMPLE_COUNT := REGION_SIZE * REGION_SIZE


## Stage replacement regions before the caller commits its authoring receipt.
## The returned lease retains the old Resource instances for exact rollback.
static func stage_patch(terrain: Node, _before_snapshot: Dictionary,
		after_snapshot: Dictionary, cells: Array[Vector2i],
		region_factory: Callable = Callable()) -> Dictionary:
	if not is_instance_valid(terrain) or not terrain.has_method("get"):
		return {}
	var data: Variant = terrain.get("data")
	if data == null or not data.has_method("get_region") \
			or not data.has_method("remove_regionl") or not data.has_method("add_region"):
		return {}
	var after_chunks: Variant = after_snapshot.get("chunks")
	if not after_chunks is Dictionary or cells.is_empty():
		return {}
	var lease := {
		"terrain": weakref(terrain),
		"data": weakref(data),
		"before_regions": {},
		"after_regions": {},
		"active": false,
		"committed": false,
		"closed": false,
	}
	var seen_cells: Dictionary = {}
	for cell in cells:
		if seen_cells.has(cell) or not after_chunks.has(cell):
			return {}
		seen_cells[cell] = true
		var before_region: Variant = data.call("get_region", cell)
		if before_region == null or not before_region is Resource:
			return {}
		var replacement: Variant = region_factory.call(cell, after_chunks[cell], before_region) \
			if region_factory.is_valid() else region_from_chunk(cell, after_chunks[cell], before_region)
		if replacement == null or not replacement is Resource:
			return {}
		lease.before_regions[cell] = before_region
		lease.after_regions[cell] = replacement
	return lease


static func commit_patch(lease: Dictionary) -> bool:
	if not _lease_is_prepared(lease) or bool(lease.get("active", false)) \
			or bool(lease.get("closed", false)):
		return false
	var terrain_ref: WeakRef = lease.get("terrain")
	var data_ref: WeakRef = lease.get("data")
	var terrain := terrain_ref.get_ref() as Node if terrain_ref != null else null
	var data := data_ref.get_ref() as Object if data_ref != null else null
	if not is_instance_valid(terrain) or not is_instance_valid(data):
		return false
	var before_regions: Dictionary = lease.before_regions
	for cell_variant: Variant in before_regions.keys():
		var cell: Vector2i = cell_variant
		if data.call("get_region", cell) != before_regions[cell]:
			return false
	lease["active"] = true
	var cells: Array[Vector2i] = []
	for cell_variant: Variant in before_regions.keys():
		cells.append(cell_variant)
	cells.sort_custom(_cell_less)
	for cell in cells:
		data.call("remove_regionl", cell, false)
		var add_error: Variant = data.call("add_region", lease.after_regions[cell], false)
		if (typeof(add_error) == TYPE_INT and int(add_error) != OK) \
				or data.call("get_region", cell) != lease.after_regions[cell]:
			rollback_patch(lease)
			return false
	if not _refresh_maps_and_collision(terrain, data):
		rollback_patch(lease)
		return false
	lease["committed"] = true
	return true


static func rollback_patch(lease: Dictionary) -> bool:
	if not _lease_is_prepared(lease):
		return false
	if bool(lease.get("closed", false)):
		return not bool(lease.get("committed", false))
	if not bool(lease.get("active", false)):
		lease["before_regions"] = {}
		lease["after_regions"] = {}
		lease["closed"] = true
		return true
	var terrain_ref: WeakRef = lease.get("terrain")
	var data_ref: WeakRef = lease.get("data")
	var terrain := terrain_ref.get_ref() as Node if terrain_ref != null else null
	var data := data_ref.get_ref() as Object if data_ref != null else null
	if not is_instance_valid(terrain) or not is_instance_valid(data):
		return false
	var before_regions: Dictionary = lease.get("before_regions", {})
	var cells: Array[Vector2i] = []
	for cell_variant: Variant in before_regions.keys():
		cells.append(cell_variant)
	cells.sort_custom(_cell_less)
	var restored := true
	for cell in cells:
		data.call("remove_regionl", cell, false)
		var add_error: Variant = data.call("add_region", before_regions[cell], false)
		if typeof(add_error) == TYPE_INT and int(add_error) != OK:
			restored = false
		if data.call("get_region", cell) != before_regions[cell]:
			restored = false
	if not _refresh_maps_and_collision(terrain, data):
		restored = false
	if restored:
		lease["active"] = false
		lease["closed"] = true
		lease["before_regions"] = {}
		lease["after_regions"] = {}
	return restored


static func finalize_patch(lease: Dictionary) -> bool:
	if not _lease_is_prepared(lease):
		return false
	if bool(lease.get("closed", false)):
		return bool(lease.get("committed", false))
	if not bool(lease.get("active", false)) or not bool(lease.get("committed", false)):
		return false
	lease["before_regions"] = {}
	lease["after_regions"] = {}
	lease["active"] = false
	lease["closed"] = true
	return true


## Build a region from a complete chunk. When a template is supplied, other
## Terrain3D region maps remain copied from the current region.
static func region_from_chunk(cell: Vector2i, chunk: Dictionary,
		template: Resource = null) -> Resource:
	if not ClassDB.class_exists("Terrain3DRegion"):
		return null
	var heights: Variant = chunk.get("height_samples_m")
	if not heights is Array or heights.size() != SAMPLE_COUNT:
		return null
	var region: Resource = template.duplicate(true) if template != null else \
		(ClassDB.instantiate("Terrain3DRegion") as Resource)
	if region == null:
		return null
	region.set("region_size", REGION_SIZE)
	region.set("location", cell)
	region.set("vertex_spacing", 1.0)
	var height_map := Image.create(REGION_SIZE, REGION_SIZE, false, Image.FORMAT_RF)
	for sample_z in REGION_SIZE:
		for sample_x in REGION_SIZE:
			var sample_index := sample_z * REGION_SIZE + sample_x
			var sample_height: Variant = heights[sample_index]
			if (typeof(sample_height) != TYPE_INT and typeof(sample_height) != TYPE_FLOAT) \
					or not is_finite(float(sample_height)):
				return null
			height_map.set_pixel(sample_x, sample_z, Color(float(sample_height), 0.0, 0.0, 1.0))
	region.set("height_map", height_map)
	if chunk.has("control_samples_u32"):
		var control_map := control_image_from_samples(chunk.control_samples_u32)
		if control_map == null:
			return null
		region.set("control_map", control_map)
	return region


## Preserve uint32 control bits exactly in the raw RF image bytes.
static func control_image_from_samples(samples: Variant) -> Image:
	if not samples is Array or samples.size() != SAMPLE_COUNT:
		return null
	var raw_words := PackedByteArray()
	raw_words.resize(SAMPLE_COUNT * 4)
	for index in SAMPLE_COUNT:
		var word: Variant = samples[index]
		if (typeof(word) != TYPE_INT and typeof(word) != TYPE_FLOAT) \
				or not is_finite(float(word)) or floorf(float(word)) != float(word) \
				or float(word) < 0.0 or float(word) > 4294967295.0:
			return null
		raw_words.encode_u32(index * 4, int(word))
	return Image.create_from_data(REGION_SIZE, REGION_SIZE, false,
		Image.FORMAT_RF, raw_words)


## Extract the packed uint32 field without passing through a Color float.
static func control_samples_from_image(image: Image) -> Array[int]:
	if image == null or image.is_empty() or image.get_width() != REGION_SIZE \
			or image.get_height() != REGION_SIZE or image.get_format() != Image.FORMAT_RF:
		return []
	var raw_words := image.get_data()
	if raw_words.size() != SAMPLE_COUNT * 4:
		return []
	var samples: Array[int] = []
	samples.resize(SAMPLE_COUNT)
	for index in SAMPLE_COUNT:
		samples[index] = raw_words.decode_u32(index * 4)
	return samples


static func _refresh_maps_and_collision(terrain: Node, data: Object) -> bool:
	if data.has_method("update_maps"):
		data.call("update_maps")
	else:
		return false
	if data.has_method("calc_height_range"):
		data.call("calc_height_range", true)
	var collision: Variant = terrain.get("collision")
	if collision == null or not collision.has_method("destroy") \
			or not collision.has_method("build"):
		return false
	collision.call("destroy")
	collision.call("build")
	return true


static func _lease_is_prepared(lease: Dictionary) -> bool:
	if lease.is_empty():
		return false
	var terrain_ref: Variant = lease.get("terrain")
	var data_ref: Variant = lease.get("data")
	return terrain_ref is WeakRef and data_ref is WeakRef \
		and is_instance_valid(terrain_ref.get_ref()) and is_instance_valid(data_ref.get_ref())


static func _cell_less(left: Vector2i, right: Vector2i) -> bool:
	return left.x < right.x if left.x != right.x else left.y < right.y
