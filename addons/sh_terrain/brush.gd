class_name SHTerrainBrush
extends RefCounted
## Pure-data stroke math for signed 64 m terrain cells.

const CELL_SIZE_M := 64.0
const REGION_SIZE := 64
const SAMPLE_COUNT := REGION_SIZE * REGION_SIZE
const CONTROL_BASE_SHIFT := 27
const CONTROL_OVERLAY_SHIFT := 22
const CONTROL_BLEND_SHIFT := 14
const CONTROL_TEXTURE_MASK := 0x1F
const CONTROL_BLEND_MASK := 0xFF
const CONTROL_AUTO_MASK := 0x1
const MAX_RADIUS_M := 64.0
const MAX_PATH_POINTS := 256
const MAX_WORLD_COORD_M := 1000000.0
const MAX_STROKE_LENGTH_M := 4096.0
const MAX_STROKE_STAMPS := 4096
const MAX_STROKE_WORK := 500000
const MAX_PATH_DISTANCE_WORK := 8000000
const MAX_HEIGHT_M := 100000.0

const RAISE := &"raise"
const LOWER := &"lower"
const SMOOTH := &"smooth"
const FLATTEN := &"flatten"
const RESTORE_HEIGHT := &"restore_height"
const PAINT := &"paint"
const RESTORE_MATERIAL := &"restore_material"


class Result:
	extends RefCounted
	var ok := false
	var code: StringName = &"invalid"
	var detail := ""
	var data: Dictionary = {}

	static func success(value: Dictionary) -> Result:
		var result := Result.new()
		result.ok = true
		result.code = &"ok"
		result.data = value
		return result

	static func failure(error_code: StringName, message: String) -> Result:
		var result := Result.new()
		result.code = error_code
		result.detail = message
		return result


## Builds complete changed chunks without mutating either input snapshot.
## Settings contain radius_m, strength, and soft_edge plus the operation's
## target fields. Points are world-space Vector3 values; Y is ignored.
static func build_patch(snapshot: Dictionary, baseline: Dictionary,
		operation: Variant, points: Array, settings: Dictionary) -> Result:
	var operation_name := StringName(str(operation))
	if not operation_name in [RAISE, LOWER, SMOOTH, FLATTEN,
			RESTORE_HEIGHT, PAINT, RESTORE_MATERIAL]:
		return Result.failure(&"unsupported_operation", "Terrain brush operation is not supported.")
	var chunks: Variant = snapshot.get("chunks")
	if not chunks is Dictionary or chunks.is_empty():
		return Result.failure(&"invalid_snapshot", "Brush requires a chunk snapshot.")
	if points.is_empty() or points.size() > MAX_PATH_POINTS:
		return Result.failure(&"invalid_path", "Brush stroke must contain 1 to %d world points." % MAX_PATH_POINTS)
	var path: Array[Vector2] = []
	for point_variant: Variant in points:
		if not point_variant is Vector3 or not point_variant.is_finite():
			return Result.failure(&"invalid_path", "Every brush point must be a finite world-space Vector3.")
		path.append(Vector2(point_variant.x, point_variant.z))
	var radius_value: Variant = settings.get("radius_m", 6.0)
	var strength_value: Variant = settings.get("strength", 0.5)
	if not _is_finite_number(radius_value) or not _is_finite_number(strength_value):
		return Result.failure(&"invalid_settings", "Brush radius and strength must be finite numbers.")
	var radius := float(radius_value)
	var strength := float(strength_value)
	if radius <= 0.0 or radius > MAX_RADIUS_M or strength <= 0.0 or strength > 1.0:
		return Result.failure(&"invalid_settings", "Brush radius must be in (0, %s] and strength in (0, 1]." % str(MAX_RADIUS_M))
	var soft_edge := bool(settings.get("soft_edge", true))
	var baseline_chunks: Dictionary = baseline.get("chunks", {}) if baseline.get("chunks", {}) is Dictionary else {}
	if operation_name in [RESTORE_HEIGHT, RESTORE_MATERIAL] and baseline_chunks.is_empty():
		return Result.failure(&"baseline_unavailable", "Restore brushes require an immutable baseline snapshot.")
	if operation_name == FLATTEN and not _is_finite_number(settings.get("target_height_m")):
		return Result.failure(&"invalid_settings", "Flatten requires a finite sampled target_height_m.")
	var height_rate := 0.1
	if settings.has("height_rate_m_per_m"):
		if not _is_finite_number(settings.height_rate_m_per_m) \
				or float(settings.height_rate_m_per_m) <= 0.0 \
				or float(settings.height_rate_m_per_m) > 10.0:
			return Result.failure(&"invalid_settings", "Height rate must be in (0, 10] metres per metre.")
		height_rate = float(settings.height_rate_m_per_m)
	var allowed_ids_variant: Variant = settings.get("allowed_texture_ids", [])
	if operation_name == PAINT and not allowed_ids_variant is Array:
		return Result.failure(&"invalid_settings", "Paint requires an allowed_texture_ids array.")
	var allowed_ids: Array = allowed_ids_variant if allowed_ids_variant is Array else []
	var target_texture_id := -1
	if operation_name == PAINT:
		if not _is_integral(settings.get("texture_id")):
			return Result.failure(&"invalid_settings", "Paint requires an integer texture_id.")
		target_texture_id = int(settings.texture_id)
		if not allowed_ids.has(target_texture_id):
			return Result.failure(&"texture_not_allowed", "Paint texture is not in the caller's allowed palette.")
		if target_texture_id < 0 or target_texture_id > CONTROL_TEXTURE_MASK:
			return Result.failure(&"invalid_settings", "Terrain texture IDs must fit the 5-bit Terrain3D field.")
	var world_bounds := _world_sample_bounds(chunks)
	if world_bounds.size.x <= 0 or world_bounds.size.y <= 0:
		return Result.failure(&"invalid_snapshot", "Brush snapshot has no signed sample bounds.")
	for point in path:
		if absf(point.x) > MAX_WORLD_COORD_M or absf(point.y) > MAX_WORLD_COORD_M \
				or point.x < float(world_bounds.position.x) - radius \
				or point.x > float(world_bounds.position.x + world_bounds.size.x - 1) + radius \
				or point.y < float(world_bounds.position.y) - radius \
				or point.y > float(world_bounds.position.y + world_bounds.size.y - 1) + radius:
			return Result.failure(&"path_outside_world", "Brush stroke exceeds the resident world bounds.")
	var stroke_length := _path_length(path)
	if stroke_length > MAX_STROKE_LENGTH_M:
		return Result.failure(&"stroke_too_long", "Brush path exceeds the %d m work limit." % int(MAX_STROKE_LENGTH_M))
	var raw_bounds := _sample_bounds(path, radius)
	var min_x := maxi(raw_bounds.position.x, world_bounds.position.x)
	var min_z := maxi(raw_bounds.position.y, world_bounds.position.y)
	var max_x := mini(raw_bounds.position.x + raw_bounds.size.x - 1,
		world_bounds.position.x + world_bounds.size.x - 1)
	var max_z := mini(raw_bounds.position.y + raw_bounds.size.y - 1,
		world_bounds.position.y + world_bounds.size.y - 1)
	if min_x > max_x or min_z > max_z:
		return Result.failure(&"path_outside_world", "Brush stroke does not overlap resident terrain samples.")
	var bounded_sample_count := (max_x - min_x + 1) * (max_z - min_z + 1)
	if operation_name in [RAISE, LOWER]:
		var stamp_count := _estimated_stamp_count(path, radius)
		var stamp_side := ceili(radius * 2.0) + 3
		if stamp_count > MAX_STROKE_STAMPS \
				or stamp_count * stamp_side * stamp_side > MAX_STROKE_WORK:
			return Result.failure(&"stroke_work_limit", "Raise/lower stroke exceeds its bounded sample work limit.")
	elif bounded_sample_count * maxi(1, path.size() - 1) > MAX_PATH_DISTANCE_WORK \
			or bounded_sample_count * (10 if operation_name == SMOOTH else 1) > MAX_STROKE_WORK:
		return Result.failure(&"stroke_work_limit", "Brush stroke exceeds its bounded sample work limit.")
	var deltas: Dictionary = {}
	var weights: Dictionary = {}
	var reads: Dictionary = {}
	var height_rate_sign := -1.0 if operation_name == LOWER else 1.0
	if operation_name in [RAISE, LOWER]:
		var stamps := _resample_path(path, radius)
		for stamp: Dictionary in stamps:
			var stamp_x: float = stamp.position.x
			var stamp_z: float = stamp.position.y
			var stamp_length: float = stamp.length
			for sample_z in range(maxi(world_bounds.position.y, floori(stamp_z - radius)),
					mini(world_bounds.position.y + world_bounds.size.y - 1, ceili(stamp_z + radius)) + 1):
				for sample_x in range(maxi(world_bounds.position.x, floori(stamp_x - radius)),
						mini(world_bounds.position.x + world_bounds.size.x - 1, ceili(stamp_x + radius)) + 1):
					var owner := _cell_for_sample(sample_x, sample_z)
					if not chunks.has(owner):
						continue
					var falloff := _falloff(Vector2(sample_x, sample_z).distance_to(stamp.position), radius, soft_edge)
					if falloff <= 0.0:
						continue
					var sample := Vector2i(sample_x, sample_z)
					deltas[sample] = float(deltas.get(sample, 0.0)) \
						+ height_rate_sign * height_rate * strength * falloff * stamp_length
					reads[owner] = true
	else:
		for sample_z in range(min_z, max_z + 1):
			for sample_x in range(min_x, max_x + 1):
				var owner := _cell_for_sample(sample_x, sample_z)
				if not chunks.has(owner):
					continue
				var distance := _distance_to_path(Vector2(sample_x, sample_z), path)
				var falloff := _falloff(distance, radius, soft_edge)
				if falloff <= 0.0:
					continue
				var sample := Vector2i(sample_x, sample_z)
				weights[sample] = strength * falloff
				reads[owner] = true
				if operation_name == SMOOTH:
					for offset_z in range(-1, 2):
						for offset_x in range(-1, 2):
							var neighbour := _clamp_to_world_bounds(snapshot, sample_x + offset_x, sample_z + offset_z)
							reads[_cell_for_sample(neighbour.x, neighbour.y)] = true
				elif operation_name == RESTORE_HEIGHT:
					var baseline_sample := _clamp_to_world_bounds(baseline, sample_x, sample_z)
					reads[_cell_for_sample(baseline_sample.x, baseline_sample.y)] = true
				elif operation_name == RESTORE_MATERIAL:
					reads[owner] = true

	var changed_chunks: Dictionary = {}
	var control_buffers: Dictionary = {}
	var smooth_targets: Dictionary = {}
	var flat_target := float(settings.get("target_height_m", 0.0))
	for sample_variant: Variant in deltas.keys():
		var sample: Vector2i = sample_variant
		var owner := _cell_for_sample(sample.x, sample.y)
		var before_height := _height_at(chunks, sample.x, sample.y)
		var after_height := clampf(before_height + float(deltas[sample]), -MAX_HEIGHT_M, MAX_HEIGHT_M)
		if is_equal_approx(before_height, after_height):
			continue
		var chunk := _mutable_chunk(changed_chunks, chunks, owner)
		var heights: Array = chunk.height_samples_m
		var index := _sample_index(sample.x, sample.y, owner)
		heights[index] = after_height
	for sample_variant: Variant in weights.keys():
		var sample: Vector2i = sample_variant
		var owner := _cell_for_sample(sample.x, sample.y)
		var weight: float = weights[sample]
		var index := _sample_index(sample.x, sample.y, owner)
		var before_height := _height_at(chunks, sample.x, sample.y)
		var changed_height := before_height
		match operation_name:
			SMOOTH:
				if not smooth_targets.has(sample):
					smooth_targets[sample] = _neighbour_average(snapshot, sample.x, sample.y)
				changed_height = lerpf(before_height, float(smooth_targets[sample]), weight)
			FLATTEN:
				changed_height = lerpf(before_height, flat_target, weight)
			RESTORE_HEIGHT:
				var baseline_sample := _clamp_to_world_bounds(baseline, sample.x, sample.y)
				changed_height = lerpf(before_height,
					_height_at(baseline_chunks, baseline_sample.x, baseline_sample.y), weight)
		if not is_equal_approx(before_height, changed_height):
			var chunk := _mutable_chunk(changed_chunks, chunks, owner)
			var heights: Array = chunk.height_samples_m
			heights[index] = clampf(changed_height, -MAX_HEIGHT_M, MAX_HEIGHT_M)
		if operation_name in [PAINT, RESTORE_MATERIAL]:
			if not control_buffers.has(owner):
				control_buffers[owner] = _effective_controls(chunks, baseline_chunks, owner)
			var controls: Array = control_buffers[owner]
			var current_word := int(controls[index])
			var next_word := current_word
			if operation_name == PAINT:
				next_word = paint_control_word(current_word, target_texture_id, weight)
			else:
				var baseline_word := _control_at(baseline_chunks, baseline_chunks, owner, index)
				next_word = mix_control_words(current_word, baseline_word, weight)
			if next_word != current_word:
				controls[index] = next_word
				_mutable_chunk(changed_chunks, chunks, owner)
	for owner_variant: Variant in control_buffers.keys():
		var owner: Vector2i = owner_variant
		var controls: Array = control_buffers[owner]
		var baseline_controls := _effective_controls(baseline_chunks, baseline_chunks, owner)
		var matches_baseline := controls == baseline_controls
		var chunk := _mutable_chunk(changed_chunks, chunks, owner)
		if matches_baseline:
			chunk.erase("control_samples_u32")
		else:
			chunk["control_samples_u32"] = controls
	for owner_variant: Variant in changed_chunks.keys():
		var owner: Vector2i = owner_variant
		var changed: Dictionary = changed_chunks[owner]
		var original: Dictionary = chunks[owner]
		if changed == original:
			changed_chunks.erase(owner)
	var read_cells: Array[Vector2i] = []
	for cell_variant: Variant in reads.keys():
		var cell: Vector2i = cell_variant
		if chunks.has(cell) and not changed_chunks.has(cell):
			read_cells.append(cell)
	read_cells.sort_custom(_cell_less)
	var bounds := AABB(Vector3(float(min_x), 0.0, float(min_z)),
		Vector3(float(max_x - min_x), 0.0, float(max_z - min_z)))
	return Result.success({
		"changed_chunks": changed_chunks,
		"read_cells": read_cells,
		"bounds": [bounds],
		"diagnostics": {"operation": operation_name, "changed_cells": changed_chunks.size(),
			"sample_count": deltas.size() + weights.size()},
	})


## Bilinearly samples a height from the portable integer lattice.
static func sample_height(snapshot: Dictionary, world_xz: Vector2) -> Result:
	if not world_xz.is_finite() or not snapshot.get("chunks", {}) is Dictionary:
		return Result.failure(&"invalid_sample", "Height sampling requires finite world X/Z and a chunk snapshot.")
	if absf(world_xz.x) > MAX_WORLD_COORD_M or absf(world_xz.y) > MAX_WORLD_COORD_M:
		return Result.failure(&"sample_outside_world", "Height sample exceeds the supported world-coordinate limit.")
	var bounds := _world_sample_bounds(snapshot.chunks)
	if world_xz.x < float(bounds.position.x) - 1.0 \
			or world_xz.x > float(bounds.position.x + bounds.size.x) \
			or world_xz.y < float(bounds.position.y) - 1.0 \
			or world_xz.y > float(bounds.position.y + bounds.size.y):
		return Result.failure(&"sample_outside_world", "Height sample lies outside resident terrain cells.")
	var x0 := floori(world_xz.x)
	var z0 := floori(world_xz.y)
	var x1 := x0 + 1
	var z1 := z0 + 1
	var tx := world_xz.x - float(x0)
	var tz := world_xz.y - float(z0)
	var a := _height_at_bounded(snapshot, x0, z0)
	var b := _height_at_bounded(snapshot, x1, z0)
	var c := _height_at_bounded(snapshot, x0, z1)
	var d := _height_at_bounded(snapshot, x1, z1)
	if not a.ok or not b.ok or not c.ok or not d.ok:
		return Result.failure(&"sample_outside_world", "Height sample lies outside resident terrain cells.")
	var top := lerpf(float(a.value), float(b.value), tx)
	var bottom := lerpf(float(c.value), float(d.value), tx)
	return Result.success({"height_m": lerpf(top, bottom, tz)})


## Reads the nearest packed material word, using the supplied seed baseline
## when a local v2 chunk omits its material override.
static func sample_control(snapshot: Dictionary, baseline: Dictionary, world_xz: Vector2) -> Result:
	if not world_xz.is_finite() or absf(world_xz.x) > MAX_WORLD_COORD_M \
			or absf(world_xz.y) > MAX_WORLD_COORD_M:
		return Result.failure(&"invalid_sample", "Control sampling requires finite world X/Z.")
	var chunks: Variant = snapshot.get("chunks")
	var baseline_chunks: Variant = baseline.get("chunks", {})
	if not chunks is Dictionary or not baseline_chunks is Dictionary:
		return Result.failure(&"invalid_snapshot", "Control sampling requires chunk snapshots.")
	var sample_x := roundi(world_xz.x)
	var sample_z := roundi(world_xz.y)
	var owner := _cell_for_sample(sample_x, sample_z)
	if not chunks.has(owner):
		return Result.failure(&"sample_outside_world", "Control sample lies outside resident terrain cells.")
	var index := _sample_index(sample_x, sample_z, owner)
	return Result.success({"control_u32": _control_at(chunks, baseline_chunks, owner, index)})


## Mixes two supported control words while retaining only terrain texture
## channels and the auto-texture bit.
static func mix_control_words(current: int, target: int, weight: float) -> int:
	var alpha := clampf(weight, 0.0, 1.0)
	if alpha <= 0.0:
		return current
	if alpha >= 1.0:
		return target
	var totals: Dictionary = {}
	_add_texture_weights(totals, current, 1.0 - alpha)
	_add_texture_weights(totals, target, alpha)
	var texture_ids: Array[int] = []
	for id_variant: Variant in totals.keys():
		texture_ids.append(int(id_variant))
	var current_base_id := (current >> CONTROL_BASE_SHIFT) & CONTROL_TEXTURE_MASK
	texture_ids.sort_custom(func(left: int, right: int) -> bool:
		var left_weight: float = totals[left]
		var right_weight: float = totals[right]
		if not is_equal_approx(left_weight, right_weight):
			return left_weight > right_weight
		if left == current_base_id or right == current_base_id:
			return left == current_base_id and right != current_base_id
		return left < right
	)
	var base_id := texture_ids[0]
	var overlay_id := base_id if texture_ids.size() == 1 else texture_ids[1]
	var blend := 0
	if overlay_id != base_id:
		var total_weight: float = float(totals[base_id]) + float(totals[overlay_id])
		blend = clampi(roundi(float(totals[overlay_id]) / total_weight * 255.0), 0, 255)
	var auto_flag := current & CONTROL_AUTO_MASK
	return (base_id << CONTROL_BASE_SHIFT) | (overlay_id << CONTROL_OVERLAY_SHIFT) \
		| (blend << CONTROL_BLEND_SHIFT) | auto_flag


## Paints one texture while preserving existing auto-texture behaviour.
static func paint_control_word(current: int, texture_id: int, weight: float) -> int:
	var selected := (texture_id << CONTROL_BASE_SHIFT) | (texture_id << CONTROL_OVERLAY_SHIFT) \
		| (current & CONTROL_AUTO_MASK)
	return mix_control_words(current, selected, weight)


static func _effective_controls(chunks: Dictionary, baseline_chunks: Dictionary,
		cell: Vector2i) -> Array:
	var source: Dictionary = chunks.get(cell, {})
	if source.has("control_samples_u32"):
		return source.control_samples_u32.duplicate()
	var baseline_chunk: Dictionary = baseline_chunks.get(cell, {})
	if baseline_chunk.has("control_samples_u32"):
		return baseline_chunk.control_samples_u32.duplicate()
	var controls: Array[int] = []
	controls.resize(SAMPLE_COUNT)
	controls.fill(0)
	return controls


static func _control_at(chunks: Dictionary, baseline_chunks: Dictionary,
		cell: Vector2i, index: int) -> int:
	var source: Dictionary = chunks.get(cell, {})
	var controls: Variant = source.get("control_samples_u32")
	if controls is Array and controls.size() == SAMPLE_COUNT:
		return int(controls[index])
	var baseline_chunk: Dictionary = baseline_chunks.get(cell, {})
	var baseline_controls: Variant = baseline_chunk.get("control_samples_u32")
	if baseline_controls is Array and baseline_controls.size() == SAMPLE_COUNT:
		return int(baseline_controls[index])
	return 0


static func _height_at(chunks: Dictionary, sample_x: int, sample_z: int) -> float:
	var cell := _cell_for_sample(sample_x, sample_z)
	var chunk_variant: Variant = chunks.get(cell)
	if not chunk_variant is Dictionary:
		return 0.0
	var heights: Variant = chunk_variant.get("height_samples_m")
	if not heights is Array or heights.size() != SAMPLE_COUNT:
		return 0.0
	return float(heights[_sample_index(sample_x, sample_z, cell)])


static func _height_at_bounded(snapshot: Dictionary, sample_x: int, sample_z: int) -> Dictionary:
	var sample := _clamp_to_world_bounds(snapshot, sample_x, sample_z)
	var chunks: Dictionary = snapshot.get("chunks", {})
	var cell := _cell_for_sample(sample.x, sample.y)
	var chunk_variant: Variant = chunks.get(cell)
	if not chunk_variant is Dictionary:
		return {"ok": false}
	var heights: Variant = chunk_variant.get("height_samples_m")
	if not heights is Array or heights.size() != SAMPLE_COUNT:
		return {"ok": false}
	return {"ok": true, "value": heights[_sample_index(sample.x, sample.y, cell)]}


static func _neighbour_average(snapshot: Dictionary, sample_x: int, sample_z: int) -> float:
	var chunks: Dictionary = snapshot.get("chunks", {})
	var total := 0.0
	var count := 0
	for offset_z in range(-1, 2):
		for offset_x in range(-1, 2):
			var sample := _clamp_to_world_bounds(snapshot, sample_x + offset_x, sample_z + offset_z)
			var cell := _cell_for_sample(sample.x, sample.y)
			if not chunks.has(cell):
				continue
			total += _height_at(chunks, sample.x, sample.y)
			count += 1
	return total / float(count) if count > 0 else _height_at(chunks, sample_x, sample_z)


static func _mutable_chunk(changed_chunks: Dictionary, source_chunks: Dictionary,
		cell: Vector2i) -> Dictionary:
	if not changed_chunks.has(cell):
		var chunk: Dictionary = source_chunks[cell].duplicate(true)
		changed_chunks[cell] = chunk
	return changed_chunks[cell]


static func _sample_bounds(path: Array[Vector2], radius: float) -> Rect2i:
	var min_x := path[0].x
	var max_x := path[0].x
	var min_z := path[0].y
	var max_z := path[0].y
	for point in path:
		min_x = minf(min_x, point.x)
		max_x = maxf(max_x, point.x)
		min_z = minf(min_z, point.y)
		max_z = maxf(max_z, point.y)
	return Rect2i(floori(min_x - radius), floori(min_z - radius),
		ceili(max_x + radius) - floori(min_x - radius) + 1,
		ceili(max_z + radius) - floori(min_z - radius) + 1)


static func _world_sample_bounds(chunks: Dictionary) -> Rect2i:
	if chunks.is_empty():
		return Rect2i()
	var min_cell_x := 2147483647
	var max_cell_x := -2147483648
	var min_cell_z := 2147483647
	var max_cell_z := -2147483648
	for cell_variant: Variant in chunks.keys():
		if not cell_variant is Vector2i:
			return Rect2i()
		var cell: Vector2i = cell_variant
		min_cell_x = mini(min_cell_x, cell.x)
		max_cell_x = maxi(max_cell_x, cell.x)
		min_cell_z = mini(min_cell_z, cell.y)
		max_cell_z = maxi(max_cell_z, cell.y)
	return Rect2i(min_cell_x * REGION_SIZE, min_cell_z * REGION_SIZE,
		(max_cell_x - min_cell_x + 1) * REGION_SIZE,
		(max_cell_z - min_cell_z + 1) * REGION_SIZE)


static func _path_length(path: Array[Vector2]) -> float:
	var total := 0.0
	for index in range(path.size() - 1):
		total += path[index].distance_to(path[index + 1])
	return total


static func _estimated_stamp_count(path: Array[Vector2], radius: float) -> int:
	var step := maxf(0.5, radius * 0.25)
	var count := 0
	for index in range(path.size() - 1):
		var length := path[index].distance_to(path[index + 1])
		if length > 0.0001:
			count += ceili(length / step) + 1
	return maxi(count, 1)


static func _resample_path(path: Array[Vector2], radius: float) -> Array[Dictionary]:
	var stamps: Array[Dictionary] = []
	var step := maxf(0.5, radius * 0.25)
	for segment_index in range(path.size() - 1):
		var start: Vector2 = path[segment_index]
		var finish: Vector2 = path[segment_index + 1]
		var segment_length := start.distance_to(finish)
		if segment_length <= 0.0001:
			continue
		var steps := maxi(1, ceili(segment_length / step))
		var step_length := segment_length / float(steps)
		for index in range(steps + 1):
			var factor := float(index) / float(steps)
			var endpoint_factor := 0.5 if index == 0 or index == steps else 1.0
			stamps.append({"position": start.lerp(finish, factor), "length": step_length * endpoint_factor})
	if stamps.is_empty():
		stamps.append({"position": path[0], "length": maxf(0.25, radius * 0.25)})
	return stamps


static func _distance_to_path(point: Vector2, path: Array[Vector2]) -> float:
	if path.size() == 1:
		return point.distance_to(path[0])
	var closest := INF
	for index in range(path.size() - 1):
		var start: Vector2 = path[index]
		var segment := path[index + 1] - start
		var length_squared := segment.length_squared()
		var factor := 0.0 if length_squared <= 0.000001 else clampf((point - start).dot(segment) / length_squared, 0.0, 1.0)
		closest = minf(closest, point.distance_to(start + segment * factor))
	return closest


static func _falloff(distance: float, radius: float, soft_edge: bool) -> float:
	if distance > radius:
		return 0.0
	if not soft_edge:
		return 1.0
	var unit := clampf(1.0 - distance / radius, 0.0, 1.0)
	return unit * unit * (3.0 - 2.0 * unit)


static func _clamp_to_world_bounds(snapshot: Dictionary, sample_x: int,
		sample_z: int) -> Vector2i:
	var chunks: Dictionary = snapshot.get("chunks", {})
	if chunks.is_empty():
		return Vector2i(sample_x, sample_z)
	var min_cell_x := 2147483647
	var max_cell_x := -2147483648
	var min_cell_z := 2147483647
	var max_cell_z := -2147483648
	for cell_variant: Variant in chunks.keys():
		var cell: Vector2i = cell_variant
		min_cell_x = mini(min_cell_x, cell.x)
		max_cell_x = maxi(max_cell_x, cell.x)
		min_cell_z = mini(min_cell_z, cell.y)
		max_cell_z = maxi(max_cell_z, cell.y)
	return Vector2i(clampi(sample_x, min_cell_x * REGION_SIZE, (max_cell_x + 1) * REGION_SIZE - 1),
		clampi(sample_z, min_cell_z * REGION_SIZE, (max_cell_z + 1) * REGION_SIZE - 1))


static func _cell_for_sample(sample_x: int, sample_z: int) -> Vector2i:
	return Vector2i(floori(float(sample_x) / CELL_SIZE_M), floori(float(sample_z) / CELL_SIZE_M))


static func _sample_index(sample_x: int, sample_z: int, cell: Vector2i) -> int:
	var local_x := sample_x - cell.x * REGION_SIZE
	var local_z := sample_z - cell.y * REGION_SIZE
	return local_z * REGION_SIZE + local_x


static func _add_texture_weights(totals: Dictionary, word: int, factor: float) -> void:
	var base_id := (word >> CONTROL_BASE_SHIFT) & CONTROL_TEXTURE_MASK
	var overlay_id := (word >> CONTROL_OVERLAY_SHIFT) & CONTROL_TEXTURE_MASK
	var blend := float((word >> CONTROL_BLEND_SHIFT) & CONTROL_BLEND_MASK) / 255.0
	totals[base_id] = float(totals.get(base_id, 0.0)) + (1.0 - blend) * factor
	totals[overlay_id] = float(totals.get(overlay_id, 0.0)) + blend * factor


static func _cell_less(left: Vector2i, right: Vector2i) -> bool:
	return left.x < right.x if left.x != right.x else left.y < right.y


static func _is_finite_number(value: Variant) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(float(value))


static func _is_integral(value: Variant) -> bool:
	return _is_finite_number(value) and floorf(float(value)) == float(value)
