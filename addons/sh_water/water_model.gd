class_name SHWaterModel
extends RefCounted
## Portable, deterministic water volumes on a bounded terrain sample lattice.

const CELL_SIZE_M := 64
const REGION_SIZE := 64
const SAMPLE_COUNT := REGION_SIZE * REGION_SIZE
const MAX_DOMAIN_CELLS := 16
const MAX_DOMAIN_SAMPLES := MAX_DOMAIN_CELLS * SAMPLE_COUNT
const MAX_RUNTIME_WET_SAMPLES := MAX_DOMAIN_SAMPLES * 4
const MAX_SURFACE_UPDATE_CELLS := 64
const MAX_VOLUME_PER_SAMPLE_M3 := 10000.0
const MAX_LEVEL_DELTA_M := 20.0
const MAX_SETTLE_WORK := 750_000
const MAX_PATH_WORK := 1_000_000
const WATER_EPSILON_M := 0.0000001
const MIN_WET_VOLUME_M3 := 0.000001
const SURFACE_EPSILON_M := 0.001
const FILL_HEADROOM_M := 0.01
const DOMAIN_EXPANSION_REQUIRED := &"domain_expand_required"

const FILL := &"fill"
const RAISE := &"raise"
const LOWER := &"lower"
const DRAIN := &"drain"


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


## Produces complete changed chunk replacements for a bounded water operation.
## One sample is a 1 m² control area, so stored m³ is also its water depth in m.
static func build_patch(snapshot: Dictionary, operation: Variant, world_xz: Vector2,
		settings: Dictionary = {}) -> Result:
	var operation_name := StringName(str(operation))
	if operation_name not in [FILL, RAISE, LOWER, DRAIN]:
		return Result.failure(&"unsupported_operation", "Water operation is not supported.")
	if not world_xz.is_finite() or absf(world_xz.x) > 1_000_000.0 \
			or absf(world_xz.y) > 1_000_000.0:
		return Result.failure(&"invalid_position", "Water sample position must be finite and bounded.")
	var selected := Vector2i(roundi(world_xz.x), roundi(world_xz.y))
	var chunks: Variant = snapshot.get("chunks")
	if not chunks is Dictionary or chunks.is_empty() or chunks.size() > 4096:
		return Result.failure(&"invalid_snapshot", "Water operations require 1 to 4,096 authored cells.")
	var selected_cell := Vector2i(floori(float(selected.x) / CELL_SIZE_M),
		floori(float(selected.y) / CELL_SIZE_M))
	if not chunks.has(selected_cell):
		return Result.failure(&"unavailable_bounds", "The selected terrain sample is outside the available authored area.")
	var selected_cells := {selected_cell: true}
	var available_cells: Dictionary = {}
	for cell_variant: Variant in chunks.keys():
		if not cell_variant is Vector2i:
			return Result.failure(&"invalid_snapshot", "Water chunk keys must be signed Vector2i cells.")
		available_cells[cell_variant] = true
	for _attempt in MAX_DOMAIN_CELLS:
		var domain_snapshot := _snapshot_subset(snapshot, selected_cells, false)
		domain_snapshot["_available_cells"] = available_cells
		domain_snapshot["_source_chunks"] = chunks
		var patch := _build_patch_in_domain(domain_snapshot, operation_name,
			world_xz, settings)
		if patch.code != DOMAIN_EXPANSION_REQUIRED:
			return patch
		var additions: Array[Vector2i] = []
		additions.assign(patch.data.get("expand_cells", []))
		additions = _sorted_unique_cells(additions)
		if additions.is_empty():
			return Result.failure(&"unavailable_bounds", "Water reaches authored terrain that is unavailable beyond the bounded query.")
		for cell in additions:
			if not available_cells.has(cell):
				return Result.failure(&"unavailable_bounds", "Water reaches authored terrain that is unavailable beyond the bounded query.")
			selected_cells[cell] = true
		if selected_cells.size() > MAX_DOMAIN_CELLS:
			return Result.failure(&"work_limit", "Water operation affects more than %d terrain cells." % MAX_DOMAIN_CELLS)
	return Result.failure(&"work_limit", "Water domain expansion exceeded its bounded cell budget.")


static func _build_patch_in_domain(snapshot: Dictionary, operation_name: StringName,
		world_xz: Vector2, settings: Dictionary) -> Result:
	var selected := Vector2i(roundi(world_xz.x), roundi(world_xz.y))
	var domain_snapshot := snapshot
	var domain_result := _build_domain(domain_snapshot)
	if not domain_result.ok:
		return domain_result
	var domain: Dictionary = domain_result.data.domain
	if not domain.samples.has(selected):
		return Result.failure(&"unavailable_bounds", "The selected terrain sample is outside the available authored area.")
	var spill_result := _spill_basin(domain, selected)
	if not spill_result.ok:
		return spill_result
	var spill_level := float(spill_result.data.spill_level_m)
	var basin: Array[Vector2i] = []
	basin.assign(spill_result.data.samples)
	var source_volumes: Dictionary = _volume_map(domain)
	var settled := _settle(domain, source_volumes)
	if not settled.ok:
		return settled
	var before_volumes: Dictionary = source_volumes
	var working_volumes: Dictionary = settled.data.volumes
	var working_domain := _domain_with_volumes(domain, working_volumes)
	var samples: Dictionary = working_domain.samples
	var target_volumes := working_volumes.duplicate()
	var changed_basin := 0
	match operation_name:
		FILL:
			if basin.is_empty():
				return Result.failure(&"sealed_dry_ground", "No bounded terrain depression is available at this point.")
			var target_level := spill_level - FILL_HEADROOM_M
			if target_level <= float(samples[selected].height_m) + SURFACE_EPSILON_M:
				return Result.failure(&"sealed_dry_ground", "Ground at the brush point has no fillable depression.")
			var current_total := _total_volume(working_volumes, basin)
			var desired_total := 0.0
			var proposed: Dictionary = {}
			for sample in basin:
				var height := float(samples[sample].height_m)
				var volume := maxf(0.0, target_level - height)
				if volume > MAX_VOLUME_PER_SAMPLE_M3:
					return Result.failure(&"volume_limit", "Filling this terrain basin exceeds the per-sample water bound.")
				proposed[sample] = volume
				desired_total += volume
			if current_total > desired_total + WATER_EPSILON_M:
				return Result.failure(&"water_above_spill", "Existing water is already above this basin's bounded fill level.")
			target_volumes = _replace_basin_volumes(working_volumes, proposed, basin)
			changed_basin = basin.size()
		RAISE, LOWER, DRAIN:
			var water_basin := _water_component(working_domain, selected)
			if water_basin.is_empty():
				return Result.failure(&"no_water", "There is no connected water at the selected point to adjust.")
			var current_total := _total_volume(working_volumes, water_basin)
			if current_total <= WATER_EPSILON_M:
				return Result.failure(&"no_water", "There is no water in this bounded basin to adjust.")
			var current_level := _waterline(working_domain, water_basin, current_total)
			if not is_finite(current_level):
				return Result.failure(&"solver_invalid", "Waterline could not be resolved for this basin.")
			var proposed: Dictionary = {}
			var adjusted_samples := water_basin.duplicate()
			if operation_name == DRAIN:
				for sample in water_basin:
					proposed[sample] = 0.0
			else:
				var delta_variant: Variant = settings.get("level_delta_m", 0.1)
				if not _is_finite_number(delta_variant) or float(delta_variant) <= 0.0 \
						or float(delta_variant) > MAX_LEVEL_DELTA_M:
					return Result.failure(&"invalid_settings", "level_delta_m must be greater than zero and within the supported limit.")
				var delta := float(delta_variant)
				var target_level := current_level + delta if operation_name == RAISE else current_level - delta
				if operation_name == RAISE and target_level >= spill_level - SURFACE_EPSILON_M:
					return Result.failure(&"unavailable_bounds", "Raising water would cross the bounded basin's first spill edge.")
				if operation_name == RAISE:
					var expanded := _catchment(working_domain, selected, target_level)
					if not expanded.ok:
						return expanded
					for sample_variant: Variant in expanded.data.samples:
						var sample: Vector2i = sample_variant
						if not adjusted_samples.has(sample):
							adjusted_samples.append(sample)
				for sample in adjusted_samples:
					proposed[sample] = maxf(0.0, target_level - float(samples[sample].height_m))
			target_volumes = _replace_basin_volumes(working_volumes, proposed,
				water_basin if operation_name == DRAIN else adjusted_samples)
			changed_basin = water_basin.size()
	for sample_variant: Variant in domain.ordered_samples:
		var sample: Vector2i = sample_variant
		var volume := float(target_volumes.get(sample, 0.0))
		if volume <= WATER_EPSILON_M or not _is_boundary_sample(domain.samples, sample):
			continue
		var expansion := _expansion_for_water(domain, sample, volume)
		if not bool(expansion.get("ok", false)):
			return Result.failure(&"invalid_snapshot", "Water edit boundary samples are invalid.")
		var expand_cells: Array[Vector2i] = []
		expand_cells.assign(expansion.get("cells", []))
		if not expand_cells.is_empty():
			return _domain_expand_result(expand_cells,
				"Water edit connects to another authored terrain cell.")
		if bool(expansion.get("unknown", false)):
			return Result.failure(&"unavailable_bounds", "Water edit reaches an unavailable world edge.")
	var patch := _patch_result(domain_snapshot, domain, target_volumes, before_volumes,
		{"operation": operation_name, "spill_level_m": spill_level,
		"changed_basin_samples": changed_basin})
	if not patch.ok:
		return patch
	if patch.data.changed_chunks.is_empty():
		return Result.failure(&"no_change", "Water is already at the requested level.")
	return patch


static func _domain_with_volumes(domain: Dictionary, volumes: Dictionary) -> Dictionary:
	var result := domain.duplicate(false)
	var samples: Dictionary = {}
	for sample_variant: Variant in domain.samples.keys():
		var sample: Vector2i = sample_variant
		var record: Dictionary = domain.samples[sample].duplicate(false)
		record["volume_m3"] = float(volumes.get(sample, 0.0))
		samples[sample] = record
	result["samples"] = samples
	return result


static func _water_component(domain: Dictionary, selected: Vector2i) -> Array[Vector2i]:
	var samples: Dictionary = domain.samples
	if not samples.has(selected) or float(samples[selected].volume_m3) < MIN_WET_VOLUME_M3:
		return []
	var reached := {selected: true}
	var queue: Array[Vector2i] = [selected]
	var cursor := 0
	var work := 0
	while cursor < queue.size():
		var sample := queue[cursor]
		cursor += 1
		var current: Dictionary = samples[sample]
		var current_level := float(current.height_m) + float(current.volume_m3)
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			work += 1
			if work > MAX_PATH_WORK:
				return []
			var neighbour: Vector2i = sample + offset
			if not samples.has(neighbour) or reached.has(neighbour):
				continue
			var next: Dictionary = samples[neighbour]
			var sill := maxf(float(current.height_m), float(next.height_m))
			var next_level := float(next.height_m) + float(next.volume_m3)
			if maxf(current_level, next_level) <= sill + WATER_EPSILON_M:
				continue
			if float(next.volume_m3) < MIN_WET_VOLUME_M3 and current_level <= sill + WATER_EPSILON_M:
				continue
			reached[neighbour] = true
			queue.append(neighbour)
	queue.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.y == right.y:
			return left.x < right.x
		return left.y < right.y)
	return queue


## Rebalances exact stored volume over changed terrain. Returns only water-bearing
## chunk replacements; the caller merges these with the terrain's replacement chunks.
static func reconcile_terrain_patch(before_snapshot: Dictionary,
		after_snapshot: Dictionary,
		changed_cells: Array[Vector2i] = []) -> Result:
	var before_chunks: Variant = before_snapshot.get("chunks")
	var after_chunks: Variant = after_snapshot.get("chunks")
	if not before_chunks is Dictionary or not after_chunks is Dictionary \
			or before_chunks.size() != after_chunks.size():
		return Result.failure(&"invalid_snapshot", "Terrain reconciliation requires matching before and after cell maps.")
	var changed_samples: Dictionary = {}
	var candidate_cells := changed_cells.duplicate()
	if candidate_cells.is_empty():
		if before_chunks.size() > MAX_DOMAIN_CELLS:
			return Result.failure(&"work_limit", "Large worlds require the changed terrain cells to be supplied.")
		for cell_variant: Variant in before_chunks.keys():
			if cell_variant is Vector2i:
				candidate_cells.append(cell_variant)
	candidate_cells = _sorted_unique_cells(candidate_cells)
	for cell in candidate_cells:
		if not after_chunks.has(cell) or not before_chunks[cell] is Dictionary \
				or not after_chunks[cell] is Dictionary:
			return Result.failure(&"invalid_snapshot", "Terrain reconciliation cell maps do not match.")
		if before_chunks[cell] == after_chunks[cell]:
			continue
		var before_heights: Variant = before_chunks[cell].get("height_samples_m")
		var after_heights: Variant = after_chunks[cell].get("height_samples_m")
		if not before_heights is Array or not after_heights is Array \
				or before_heights.size() != SAMPLE_COUNT or after_heights.size() != SAMPLE_COUNT:
			return Result.failure(&"invalid_snapshot", "Terrain reconciliation height samples are invalid.")
		for index in SAMPLE_COUNT:
			if before_heights[index] == after_heights[index]:
				continue
			var local_x := index % REGION_SIZE
			var local_z := int(index / REGION_SIZE)
			changed_samples[Vector2i(cell.x * CELL_SIZE_M + local_x,
				cell.y * CELL_SIZE_M + local_z)] = true
			if changed_samples.size() > MAX_DOMAIN_SAMPLES:
				return Result.failure(&"work_limit", "Terrain-water reconciliation changed too many samples.")
	if changed_samples.is_empty():
		return _empty_patch(&"reconcile")
	var scan_cells: Dictionary = {}
	for sample: Vector2i in changed_samples:
		for point in [sample, sample + Vector2i.LEFT, sample + Vector2i.RIGHT,
			sample + Vector2i.UP, sample + Vector2i.DOWN]:
			var owner := Vector2i(floori(float(point.x) / CELL_SIZE_M),
				floori(float(point.y) / CELL_SIZE_M))
			if before_chunks.has(owner):
				scan_cells[owner] = true
	if scan_cells.is_empty():
		return _empty_patch(&"reconcile")
	if scan_cells.size() > MAX_DOMAIN_CELLS:
		return Result.failure(&"work_limit", "Terrain-water reconciliation begins in more than %d nearby cells." % MAX_DOMAIN_CELLS)
	var wet_samples: Dictionary = {}
	var relevant_samples: Dictionary = {}
	while true:
		var local_snapshot := _snapshot_subset(before_snapshot, scan_cells)
		var wet_samples_result := _water_bearing_samples(local_snapshot.chunks)
		if not wet_samples_result.ok:
			return wet_samples_result
		wet_samples = wet_samples_result.data.samples
		var seeds: Dictionary = {}
		for changed_sample: Vector2i in changed_samples:
			for candidate in [changed_sample, changed_sample + Vector2i.LEFT,
				changed_sample + Vector2i.RIGHT, changed_sample + Vector2i.UP,
				changed_sample + Vector2i.DOWN]:
				if wet_samples.has(candidate):
					seeds[candidate] = true
		if seeds.is_empty():
			return _empty_patch(&"reconcile")
		var components := _connected_wet_samples(wet_samples, seeds)
		if not bool(components.get("ok", false)):
			return Result.failure(&"work_limit", "Terrain-water component search exceeded its bounded work budget.")
		relevant_samples = components.samples
		if relevant_samples.is_empty():
			return _empty_patch(&"reconcile")
		var additions: Dictionary = {}
		for sample: Vector2i in relevant_samples:
			var current: Dictionary = wet_samples[sample]
			var current_level := float(current.height_m) + float(current.volume_m3)
			var offsets: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT,
				Vector2i.UP, Vector2i.DOWN]
			for offset in offsets:
				var neighbour := sample + offset
				if wet_samples.has(neighbour):
					continue
				var neighbor_cell := Vector2i(floori(float(neighbour.x) / CELL_SIZE_M),
					floori(float(neighbour.y) / CELL_SIZE_M))
				if scan_cells.has(neighbor_cell):
					continue
				if not before_chunks.has(neighbor_cell):
					return Result.failure(&"unavailable_bounds", "Connected water reaches an unavailable world edge.")
				var neighbor_record := _sample_record(before_chunks, neighbour)
				if not bool(neighbor_record.get("ok", false)):
					return Result.failure(&"invalid_snapshot", "Water boundary sample data is invalid.")
				var neighbor_level := float(neighbor_record.height_m) \
					+ float(neighbor_record.volume_m3)
				var sill := maxf(float(current.height_m), float(neighbor_record.height_m))
				if maxf(current_level, neighbor_level) > sill + WATER_EPSILON_M:
					additions[neighbor_cell] = true
		if not additions.is_empty():
			for cell_variant: Variant in additions.keys():
				scan_cells[cell_variant] = true
			if scan_cells.size() > MAX_DOMAIN_CELLS:
				return Result.failure(&"work_limit", "Affected water component exceeds the %d-cell reconciliation budget." % MAX_DOMAIN_CELLS)
			continue
		var selected_cells: Dictionary = scan_cells.duplicate()
		if selected_cells.size() > MAX_DOMAIN_CELLS:
			return Result.failure(&"work_limit", "Terrain-water reconciliation affects more than %d cells." % MAX_DOMAIN_CELLS)
		var bounded_before := _snapshot_subset(before_snapshot, selected_cells)
		var bounded_after := _snapshot_subset(after_snapshot, selected_cells)
		_filter_water_samples(bounded_before, relevant_samples)
		var available_cells: Dictionary = {}
		for cell_variant: Variant in before_chunks.keys():
			if cell_variant is Vector2i:
				available_cells[cell_variant] = true
		bounded_after["_available_cells"] = available_cells
		bounded_after["_source_chunks"] = after_chunks
		var before_domain_result := _build_domain(bounded_before)
		if not before_domain_result.ok:
			return before_domain_result
		var before_domain: Dictionary = before_domain_result.data.domain
		var after_domain_result := _build_domain(bounded_after, bounded_before)
		if not after_domain_result.ok:
			return after_domain_result
		var after_domain: Dictionary = after_domain_result.data.domain
		var volumes := _volume_map(after_domain)
		var settled := _settle(after_domain, volumes)
		if not settled.ok and settled.code == DOMAIN_EXPANSION_REQUIRED:
			var expand_cells: Array[Vector2i] = []
			expand_cells.assign(settled.data.get("expand_cells", []))
			if expand_cells.is_empty():
				return Result.failure(&"unavailable_bounds", "Terrain change reaches water outside available cells.")
			for cell in expand_cells:
				if not before_chunks.has(cell):
					return Result.failure(&"unavailable_bounds", "Terrain change reaches water outside available cells.")
				scan_cells[cell] = true
			if scan_cells.size() > MAX_DOMAIN_CELLS:
				return Result.failure(&"work_limit", "Affected water component exceeds the %d-cell reconciliation budget." % MAX_DOMAIN_CELLS)
			continue
		if not settled.ok:
			return settled
		var after_volumes: Dictionary = settled.data.volumes
		var total_before := _total_volume(_volume_map(before_domain), before_domain.samples.keys())
		var total_after := _total_volume(after_volumes, after_domain.samples.keys())
		if absf(total_before - total_after) > maxf(0.0001, total_before * 0.000001):
			return Result.failure(&"conservation_error", "Terrain reconciliation did not conserve water volume within tolerance.")
		var patch := _patch_result(bounded_after, after_domain, after_volumes,
			_volume_map(before_domain), {"operation": &"reconcile",
			"volume_before_m3": total_before, "volume_after_m3": total_after,
			"passes": int(settled.data.passes), "edge_work": int(settled.data.edge_work)})
		return patch
	return Result.failure(&"work_limit", "Terrain-water domain expansion exceeded its bounded cell budget.")


## Settles one complete bounded snapshot and reports exact surface queries from
## the same volume arrays used by build_patch and reconcile_terrain_patch.
static func settle_snapshot(snapshot: Dictionary) -> Result:
	var domain_result := _build_domain(snapshot)
	if not domain_result.ok:
		return domain_result
	var domain: Dictionary = domain_result.data.domain
	var volumes := _volume_map(domain)
	var settled := _settle(domain, volumes)
	if not settled.ok:
		return settled
	return _patch_result(snapshot, domain, settled.data.volumes, volumes,
		{"operation": &"settle", "passes": int(settled.data.passes),
		"edge_work": int(settled.data.edge_work)})


## Nearest-sample surface query used by both the rendered water mask and swimmer.
static func sample_surface(snapshot: Dictionary, world_xz: Vector2) -> Result:
	var surface_map := build_surface_map(snapshot)
	if not surface_map.ok:
		return surface_map
	return sample_surface_from_map(surface_map.data.surface_map, world_xz)


## Builds the immutable lookup used by a game's water renderer and physics body.
static func build_surface_map(snapshot: Dictionary) -> Result:
	var chunks: Variant = snapshot.get("chunks")
	if not chunks is Dictionary or chunks.size() > 4096:
		return Result.failure(&"invalid_snapshot", "Water surface map requires at most 4,096 chunk records.")
	var surface_cells := {}
	var sample_count := 0
	for cell_variant: Variant in chunks.keys():
		if not cell_variant is Vector2i or not chunks[cell_variant] is Dictionary:
			return Result.failure(&"invalid_snapshot", "Water surface map requires signed Vector2i chunk keys.")
		var cell: Vector2i = cell_variant
		var chunk: Dictionary = chunks[cell]
		var cell_result := _surface_cell_map(cell, chunk)
		if not cell_result.ok:
			return cell_result
		var cell_map: Dictionary = cell_result.data.samples
		if cell_map.is_empty():
			continue
		surface_cells[cell] = cell_map
		sample_count += cell_map.size()
		if sample_count > MAX_RUNTIME_WET_SAMPLES:
			return Result.failure(&"work_limit", "Water surface map exceeds the bounded runtime wet-sample limit.")
	return Result.success({"surface_map": {"cells": surface_cells,
		"sample_count": sample_count}, "sample_count": sample_count})


## Replaces only explicitly changed cell views, preserving all sparse water
## elsewhere in a larger authored world.
static func update_surface_map(surface_map: Dictionary, snapshot: Dictionary,
		changed_cells: Array[Vector2i]) -> Result:
	if not surface_map.get("cells", {}) is Dictionary \
			or not snapshot.get("chunks", {}) is Dictionary \
			or changed_cells.size() > MAX_SURFACE_UPDATE_CELLS:
		return Result.failure(&"invalid_snapshot", "Sparse water map updates require a bounded cell list.")
	var chunks: Dictionary = snapshot.chunks
	var cells: Dictionary = surface_map.cells.duplicate(false)
	var sample_count := int(surface_map.get("sample_count", 0))
	for cell in _sorted_unique_cells(changed_cells):
		var previous: Dictionary = cells.get(cell, {})
		sample_count -= previous.size()
		cells.erase(cell)
		if not chunks.has(cell):
			continue
		var chunk: Variant = chunks[cell]
		if not chunk is Dictionary:
			return Result.failure(&"invalid_snapshot", "Changed water chunk must be an object.")
		var cell_result := _surface_cell_map(cell, chunk)
		if not cell_result.ok:
			return cell_result
		var cell_map: Dictionary = cell_result.data.samples
		if cell_map.is_empty():
			continue
		cells[cell] = cell_map
		sample_count += cell_map.size()
		if sample_count > MAX_RUNTIME_WET_SAMPLES:
			return Result.failure(&"work_limit", "Water surface map exceeds the bounded runtime wet-sample limit.")
	return Result.success({"surface_map": {"cells": cells,
		"sample_count": sample_count}, "sample_count": sample_count})


## O(1) nearest-sample query for a map previously returned by build_surface_map.
static func sample_surface_from_map(surface_map: Dictionary, world_xz: Vector2) -> Result:
	if not world_xz.is_finite() or absf(world_xz.x) > 1_000_000.0 \
			or absf(world_xz.y) > 1_000_000.0:
		return Result.failure(&"invalid_position", "Surface query must be finite and bounded.")
	var sample := Vector2i(roundi(world_xz.x), roundi(world_xz.y))
	var cell := Vector2i(floori(float(sample.x) / CELL_SIZE_M),
		floori(float(sample.y) / CELL_SIZE_M))
	var local_x := sample.x - cell.x * CELL_SIZE_M
	var local_z := sample.y - cell.y * CELL_SIZE_M
	var index := local_z * REGION_SIZE + local_x
	var cells_value: Variant = surface_map.get("cells", {})
	var record_value: Variant = {}
	if cells_value is Dictionary:
		var cell_map: Variant = cells_value.get(cell, {})
		if cell_map is Dictionary:
			record_value = cell_map.get(index, {})
	else:
		record_value = surface_map.get(sample, {})
	if not record_value is Dictionary or record_value.is_empty():
		return Result.success({"wet": false, "surface_height_m": NAN,
			"depth_m": 0.0, "volume_m3": 0.0, "sample": sample})
	var record: Dictionary = record_value
	return Result.success({"wet": bool(record.get("wet", false)),
		"surface_height_m": float(record.get("surface_height_m", NAN)),
		"depth_m": float(record.get("depth_m", 0.0)),
		"volume_m3": float(record.get("volume_m3", 0.0)), "sample": sample})


static func _surface_cell_map(cell: Vector2i, chunk: Dictionary) -> Result:
	var volumes: Variant = chunk.get("water_volume_samples_m3", [])
	if not volumes is Array or (not volumes.is_empty() and volumes.size() != SAMPLE_COUNT):
		return Result.failure(&"invalid_snapshot", "Water render chunk has an invalid volume sample count.")
	if volumes.is_empty():
		return Result.success({"samples": {}})
	var heights: Variant = chunk.get("height_samples_m")
	if not heights is Array or heights.size() != SAMPLE_COUNT:
		return Result.failure(&"invalid_snapshot", "Wet water chunks require a complete terrain height map.")
	var cell_map := {}
	for index in SAMPLE_COUNT:
		var volume_variant: Variant = volumes[index]
		if not _is_finite_number(volume_variant) or float(volume_variant) < 0.0 \
				or float(volume_variant) > MAX_VOLUME_PER_SAMPLE_M3:
			return Result.failure(&"invalid_snapshot", "Water render volumes are outside their finite bounds.")
		var volume := float(volume_variant)
		if volume < MIN_WET_VOLUME_M3:
			continue
		var height_variant: Variant = heights[index]
		if not _is_finite_number(height_variant) or absf(float(height_variant)) > 100000.0:
			return Result.failure(&"invalid_snapshot", "Wet water render heights are outside their finite bounds.")
		cell_map[index] = {"wet": true,
			"surface_height_m": float(height_variant) + volume,
			"depth_m": volume, "volume_m3": volume}
	return Result.success({"samples": cell_map})


static func total_volume_m3(snapshot: Dictionary) -> Result:
	var chunks: Variant = snapshot.get("chunks")
	if not chunks is Dictionary or chunks.size() > 4096:
		return Result.failure(&"invalid_snapshot", "Water volume requires at most 4,096 chunk records.")
	var total := 0.0
	for chunk_variant: Variant in chunks.values():
		if not chunk_variant is Dictionary:
			return Result.failure(&"invalid_snapshot", "Water volume chunk must be an object.")
		var values: Variant = chunk_variant.get("water_volume_samples_m3", [])
		if not values is Array or (not values.is_empty() and values.size() != SAMPLE_COUNT):
			return Result.failure(&"invalid_snapshot", "Water volume sample count is invalid.")
		for value_variant: Variant in values:
			if not _is_finite_number(value_variant) or float(value_variant) < 0.0 \
					or float(value_variant) > MAX_VOLUME_PER_SAMPLE_M3:
				return Result.failure(&"invalid_snapshot", "Water volume sample is outside its finite bound.")
			total += float(value_variant)
	return Result.success({"volume_m3": total})


static func _empty_patch(operation: StringName) -> Result:
	return Result.success({"changed_chunks": {}, "read_cells": [], "bounds": [],
		"diagnostics": {"operation": operation, "volume_before_m3": 0.0,
		"volume_after_m3": 0.0, "passes": 0, "edge_work": 0}})


static func _snapshot_subset(snapshot: Dictionary, selected_cells: Dictionary,
		deep_copy_chunks: bool = true) -> Dictionary:
	var subset := snapshot.duplicate(false)
	var chunks: Dictionary = {}
	var source_chunks: Dictionary = snapshot.get("chunks", {})
	for cell_variant: Variant in selected_cells.keys():
		var cell: Vector2i = cell_variant
		if source_chunks.has(cell):
			var chunk: Variant = source_chunks[cell]
			if chunk is Dictionary:
				chunks[cell] = chunk.duplicate(deep_copy_chunks)
	subset["chunks"] = chunks
	return subset


static func _sorted_unique_cells(cells: Array[Vector2i]) -> Array[Vector2i]:
	var unique: Dictionary = {}
	for cell in cells:
		unique[cell] = true
	var ordered: Array[Vector2i] = []
	for cell_variant: Variant in unique.keys():
		ordered.append(cell_variant)
	ordered.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x)
	return ordered


static func _sorted_unique_cell_keys(values: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for value: Variant in values:
		if value is Vector2i:
			cells.append(value)
	return _sorted_unique_cells(cells)


static func _water_bearing_samples(chunks: Dictionary) -> Result:
	var samples := {}
	for cell_variant: Variant in chunks.keys():
		if not cell_variant is Vector2i or not chunks[cell_variant] is Dictionary:
			return Result.failure(&"invalid_snapshot", "Water chunk keys must be signed Vector2i cells.")
		var cell: Vector2i = cell_variant
		var chunk: Dictionary = chunks[cell]
		var heights: Variant = chunk.get("height_samples_m")
		var volumes: Variant = chunk.get("water_volume_samples_m3", [])
		if not heights is Array or heights.size() != SAMPLE_COUNT \
				or not volumes is Array or (not volumes.is_empty() and volumes.size() != SAMPLE_COUNT):
			return Result.failure(&"invalid_snapshot", "Water component source has invalid sample counts.")
		if volumes.is_empty():
			continue
		for index in SAMPLE_COUNT:
			var height_variant: Variant = heights[index]
			var volume_variant: Variant = volumes[index]
			if not _is_finite_number(height_variant) or absf(float(height_variant)) > 100000.0 \
					or not _is_finite_number(volume_variant) or float(volume_variant) < 0.0 \
					or float(volume_variant) > MAX_VOLUME_PER_SAMPLE_M3:
				return Result.failure(&"invalid_snapshot", "Water component source contains an invalid sample.")
			var volume := float(volume_variant)
			if volume < MIN_WET_VOLUME_M3:
				continue
			var local_x := index % REGION_SIZE
			var local_z := int(index / REGION_SIZE)
			var sample := Vector2i(cell.x * CELL_SIZE_M + local_x,
				cell.y * CELL_SIZE_M + local_z)
			samples[sample] = {"cell": cell, "index": index,
				"height_m": float(height_variant), "volume_m3": volume}
			if samples.size() > MAX_DOMAIN_SAMPLES:
				return Result.failure(&"work_limit", "Wet components exceed the bounded sample limit.")
	return Result.success({"samples": samples})


static func _sample_record(chunks: Dictionary, world_sample: Vector2i) -> Dictionary:
	var cell := Vector2i(floori(float(world_sample.x) / CELL_SIZE_M),
		floori(float(world_sample.y) / CELL_SIZE_M))
	var chunk: Variant = chunks.get(cell)
	if not chunk is Dictionary:
		return {"ok": false}
	var local_x := world_sample.x - cell.x * CELL_SIZE_M
	var local_z := world_sample.y - cell.y * CELL_SIZE_M
	var index := local_z * REGION_SIZE + local_x
	var heights: Variant = chunk.get("height_samples_m")
	var volumes: Variant = chunk.get("water_volume_samples_m3", [])
	if not heights is Array or heights.size() != SAMPLE_COUNT \
			or not volumes is Array or (not volumes.is_empty() and volumes.size() != SAMPLE_COUNT):
		return {"ok": false}
	var height: Variant = heights[index]
	var volume: Variant = 0.0 if volumes.is_empty() else volumes[index]
	if not _is_finite_number(height) or absf(float(height)) > 100000.0 \
			or not _is_finite_number(volume) or float(volume) < 0.0 \
			or float(volume) > MAX_VOLUME_PER_SAMPLE_M3:
		return {"ok": false}
	return {"ok": true, "cell": cell, "index": index,
		"height_m": float(height), "volume_m3": float(volume)}


static func _connected_wet_samples(wet_samples: Dictionary, seeds: Dictionary) -> Dictionary:
	var visited := {}
	var work := 0
	for seed_variant: Variant in seeds.keys():
		var seed: Vector2i = seed_variant
		if visited.has(seed) or not wet_samples.has(seed):
			continue
		var queue: Array[Vector2i] = [seed]
		visited[seed] = true
		var cursor := 0
		while cursor < queue.size():
			var sample := queue[cursor]
			cursor += 1
			var current: Dictionary = wet_samples[sample]
			var current_level := float(current.height_m) + float(current.volume_m3)
			for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				work += 1
				if work > MAX_PATH_WORK:
					return {"ok": false, "samples": {}}
				var neighbour: Vector2i = sample + Vector2i(offset)
				if visited.has(neighbour) or not wet_samples.has(neighbour):
					continue
				var next: Dictionary = wet_samples[neighbour]
				var next_level := float(next.height_m) + float(next.volume_m3)
				var sill := maxf(float(current.height_m), float(next.height_m))
				if maxf(current_level, next_level) <= sill + WATER_EPSILON_M:
					continue
				visited[neighbour] = true
				queue.append(neighbour)
	return {"ok": true, "samples": visited, "edge_work": work}


static func _filter_water_samples(snapshot: Dictionary, included: Dictionary) -> void:
	var chunks: Dictionary = snapshot.get("chunks", {})
	for cell_variant: Variant in chunks.keys():
		var cell: Vector2i = cell_variant
		var chunk: Dictionary = chunks[cell]
		var values: Variant = chunk.get("water_volume_samples_m3", [])
		if not values is Array or values.is_empty():
			continue
		var has_included_sample := false
		for index in values.size():
			var sample := Vector2i(cell.x * CELL_SIZE_M + index % REGION_SIZE,
				cell.y * CELL_SIZE_M + int(index / REGION_SIZE))
			if included.has(sample):
				has_included_sample = true
			else:
				values[index] = 0.0
		if has_included_sample:
			chunk["water_volume_samples_m3"] = values
		else:
			chunk.erase("water_volume_samples_m3")


static func _build_domain(snapshot: Dictionary, volume_source: Dictionary = {}) -> Result:
	var chunks: Variant = snapshot.get("chunks")
	if not chunks is Dictionary or chunks.is_empty() or chunks.size() > MAX_DOMAIN_CELLS:
		return Result.failure(&"unavailable_bounds", "Water requires 1 to %d complete authored terrain cells." % MAX_DOMAIN_CELLS)
	var source_chunks_value: Variant = snapshot.get("_source_chunks", chunks)
	if not source_chunks_value is Dictionary:
		return Result.failure(&"invalid_snapshot", "Water source chunk map is invalid.")
	var source_chunks: Dictionary = source_chunks_value
	var available_cells: Dictionary = {}
	var available_value: Variant = snapshot.get("_available_cells", chunks.keys())
	if available_value is Dictionary:
		available_cells = available_value.duplicate()
	elif available_value is Array:
		for cell_variant: Variant in available_value:
			if cell_variant is Vector2i:
				available_cells[cell_variant] = true
	else:
		return Result.failure(&"invalid_snapshot", "Available water cell bounds are invalid.")
	if available_cells.is_empty():
		for cell_variant: Variant in chunks.keys():
			available_cells[cell_variant] = true
	var ordered_cells: Array[Vector2i] = []
	for cell_variant: Variant in chunks.keys():
		if not cell_variant is Vector2i or not chunks[cell_variant] is Dictionary:
			return Result.failure(&"invalid_snapshot", "Water snapshot cells must be Vector2i chunk records.")
		ordered_cells.append(cell_variant)
	ordered_cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.y == right.y:
			return left.x < right.x
		return left.y < right.y)
	var samples: Dictionary = {}
	for cell in ordered_cells:
		var chunk: Dictionary = chunks[cell]
		var heights: Variant = chunk.get("height_samples_m")
		if not heights is Array or heights.size() != SAMPLE_COUNT:
			return Result.failure(&"invalid_snapshot", "Each water cell must contain exactly %d terrain heights." % SAMPLE_COUNT)
		var source_chunk: Dictionary = volume_source.chunks.get(cell, {}) if not volume_source.is_empty() else chunk
		var volume_values: Variant = source_chunk.get("water_volume_samples_m3", [])
		if not volume_values is Array:
			return Result.failure(&"invalid_snapshot", "water_volume_samples_m3 must be an array.")
		if volume_values is Array and not volume_values.is_empty() and volume_values.size() != SAMPLE_COUNT:
			return Result.failure(&"invalid_snapshot", "Each water volume map must contain exactly %d values." % SAMPLE_COUNT)
		for index in SAMPLE_COUNT:
			var height_value: Variant = heights[index]
			var volume_value: Variant = 0.0
			if volume_values is Array and not volume_values.is_empty():
				volume_value = volume_values[index]
			if not _is_finite_number(height_value) or absf(float(height_value)) > 100000.0 \
					or not _is_finite_number(volume_value) or float(volume_value) < 0.0 \
					or float(volume_value) > MAX_VOLUME_PER_SAMPLE_M3:
				return Result.failure(&"invalid_snapshot", "Terrain and water sample values must be finite and within their bounds.")
			var local_x := index % REGION_SIZE
			var local_z := int(index / REGION_SIZE)
			var world_sample := Vector2i(cell.x * CELL_SIZE_M + local_x,
				cell.y * CELL_SIZE_M + local_z)
			if samples.has(world_sample):
				return Result.failure(&"invalid_snapshot", "Water cells overlap the signed sample grid.")
			samples[world_sample] = {"cell": cell, "index": index,
				"height_m": float(height_value), "volume_m3": float(volume_value)}
	if samples.size() > MAX_DOMAIN_SAMPLES:
		return Result.failure(&"work_limit", "Water domain exceeds the bounded sample limit.")
	var ordered_samples: Array[Vector2i] = []
	var cells_by_row := {}
	for cell in ordered_cells:
		var row_cells: Array[Vector2i] = []
		if cells_by_row.has(cell.y):
			row_cells.assign(cells_by_row[cell.y])
		row_cells.append(cell)
		cells_by_row[cell.y] = row_cells
	var cell_rows: Array[int] = []
	for row_variant: Variant in cells_by_row.keys():
		cell_rows.append(int(row_variant))
	cell_rows.sort()
	for cell_y in cell_rows:
		var row_cells: Array[Vector2i] = []
		row_cells.assign(cells_by_row[cell_y])
		for local_z in REGION_SIZE:
			for cell in row_cells:
				for local_x in REGION_SIZE:
					ordered_samples.append(Vector2i(cell.x * CELL_SIZE_M + local_x,
						cell.y * CELL_SIZE_M + local_z))
	return Result.success({"domain": {"snapshot": snapshot, "chunks": chunks,
		"samples": samples, "ordered_samples": ordered_samples,
		"available_cells": available_cells, "source_chunks": source_chunks,
		"edges": [], "edge_adjacency": {}, "edges_ready": false}})


static func _ensure_edges(domain: Dictionary) -> void:
	if bool(domain.get("edges_ready", false)):
		return
	var samples: Dictionary = domain.samples
	var edges: Array[Dictionary] = []
	var edge_adjacency := {}
	for sample_variant: Variant in domain.ordered_samples:
		var sample: Vector2i = sample_variant
		edge_adjacency[sample] = []
	for sample_variant: Variant in domain.ordered_samples:
		var sample: Vector2i = sample_variant
		var east := sample + Vector2i.RIGHT
		var south := sample + Vector2i.DOWN
		if samples.has(east):
			var edge_index := edges.size()
			edges.append({"a": sample, "b": east})
			edge_adjacency[sample].append(edge_index)
			edge_adjacency[east].append(edge_index)
		if samples.has(south):
			var edge_index := edges.size()
			edges.append({"a": sample, "b": south})
			edge_adjacency[sample].append(edge_index)
			edge_adjacency[south].append(edge_index)
	domain["edges"] = edges
	domain["edge_adjacency"] = edge_adjacency
	domain["edges_ready"] = true


static func _neighbor_record(domain: Dictionary, sample: Vector2i) -> Dictionary:
	var cell := Vector2i(floori(float(sample.x) / CELL_SIZE_M),
		floori(float(sample.y) / CELL_SIZE_M))
	var available_cells: Dictionary = domain.available_cells
	if not available_cells.has(cell):
		return {"ok": true, "available": false, "cell": cell}
	var source_chunks: Dictionary = domain.source_chunks
	var chunk: Variant = source_chunks.get(cell)
	if not chunk is Dictionary:
		return {"ok": false, "available": true, "cell": cell}
	var heights: Variant = chunk.get("height_samples_m")
	var volumes: Variant = chunk.get("water_volume_samples_m3", [])
	if not heights is Array or heights.size() != SAMPLE_COUNT \
			or not volumes is Array or (not volumes.is_empty() and volumes.size() != SAMPLE_COUNT):
		return {"ok": false, "available": true, "cell": cell}
	var local_x := sample.x - cell.x * CELL_SIZE_M
	var local_z := sample.y - cell.y * CELL_SIZE_M
	var index := local_z * REGION_SIZE + local_x
	var height_variant: Variant = heights[index]
	var volume_variant: Variant = 0.0
	if not volumes.is_empty():
		volume_variant = volumes[index]
	if not _is_finite_number(height_variant) or absf(float(height_variant)) > 100000.0 \
			or not _is_finite_number(volume_variant) \
			or float(volume_variant) < 0.0 \
			or float(volume_variant) > MAX_VOLUME_PER_SAMPLE_M3:
		return {"ok": false, "available": true, "cell": cell}
	return {"ok": true, "available": true, "cell": cell,
		"height_m": float(height_variant), "volume_m3": float(volume_variant)}


static func _expansion_for_spill(domain: Dictionary, sample: Vector2i,
		spill_cost: float) -> Dictionary:
	var additions: Dictionary = {}
	var samples: Dictionary = domain.samples
	for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var neighbour: Vector2i = sample + offset
		if samples.has(neighbour):
			continue
		var record := _neighbor_record(domain, neighbour)
		if not bool(record.get("ok", false)):
			return {"ok": false, "cells": []}
		if bool(record.get("available", false)) \
				and float(record.height_m) <= spill_cost + WATER_EPSILON_M:
			additions[record.cell] = true
	return {"ok": true, "cells": _sorted_unique_cell_keys(additions.keys())}


static func _expansion_for_level(domain: Dictionary, sample: Vector2i,
		level: float) -> Dictionary:
	var additions: Dictionary = {}
	var samples: Dictionary = domain.samples
	var current_height := float(samples[sample].height_m)
	var unknown := false
	for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var neighbour: Vector2i = sample + offset
		if samples.has(neighbour):
			continue
		var record := _neighbor_record(domain, neighbour)
		if not bool(record.get("ok", false)):
			return {"ok": false, "cells": [], "unknown": false}
		if not bool(record.get("available", false)):
			if current_height < level - WATER_EPSILON_M:
				unknown = true
			continue
		var sill := maxf(current_height, float(record.height_m))
		if sill < level - WATER_EPSILON_M:
			additions[record.cell] = true
	return {"ok": true, "cells": _sorted_unique_cell_keys(additions.keys()),
		"unknown": unknown}


static func _expansion_for_water(domain: Dictionary, sample: Vector2i,
		local_volume: float) -> Dictionary:
	var additions: Dictionary = {}
	var samples: Dictionary = domain.samples
	var current: Dictionary = samples[sample]
	var current_height := float(current.height_m)
	var current_level := current_height + local_volume
	var unknown := false
	for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var neighbour: Vector2i = sample + offset
		if samples.has(neighbour):
			continue
		var record := _neighbor_record(domain, neighbour)
		if not bool(record.get("ok", false)):
			return {"ok": false, "cells": [], "unknown": false}
		if not bool(record.get("available", false)):
			unknown = true
			continue
		var neighbour_height := float(record.height_m)
		var neighbour_volume := float(record.volume_m3)
		var neighbour_level := neighbour_height + neighbour_volume
		var sill := maxf(current_height, neighbour_height)
		if maxf(current_level, neighbour_level) > sill + WATER_EPSILON_M:
			additions[record.cell] = true
	return {"ok": true, "cells": _sorted_unique_cell_keys(additions.keys()),
		"unknown": unknown}


static func _domain_expand_result(cells: Array[Vector2i], detail: String) -> Result:
	var result := Result.failure(DOMAIN_EXPANSION_REQUIRED, detail)
	result.data["expand_cells"] = cells
	return result


static func _spill_basin(domain: Dictionary, selected: Vector2i) -> Result:
	var samples: Dictionary = domain.samples
	var start_height := float(samples[selected].height_m)
	var costs: Dictionary = {selected: start_height}
	var heap: Array[Dictionary] = []
	_heap_push(heap, {"cost": start_height, "sample": selected})
	var work := 0
	var spill_level := INF
	while not heap.is_empty():
		var entry := _heap_pop(heap)
		var sample: Vector2i = entry.sample
		var cost := float(entry.cost)
		if cost > float(costs.get(sample, INF)) + WATER_EPSILON_M:
			continue
		if cost >= spill_level - WATER_EPSILON_M:
			break
		if _is_boundary_sample(samples, sample):
			var adjacent := _expansion_for_spill(domain, sample, cost)
			if not bool(adjacent.get("ok", false)):
				return Result.failure(&"invalid_snapshot", "Water spill expansion samples are invalid.")
			var adjacent_cells: Array[Vector2i] = []
			adjacent_cells.assign(adjacent.get("cells", []))
			if not adjacent_cells.is_empty():
				return _domain_expand_result(adjacent_cells,
					"The selected dry basin connects into another authored terrain cell.")
			var boundary_candidate := INF
			for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var neighbour: Vector2i = sample + offset
				if samples.has(neighbour):
					continue
				var record := _neighbor_record(domain, neighbour)
				if not bool(record.get("ok", false)):
					return Result.failure(&"invalid_snapshot", "Water spill boundary samples are invalid.")
				if not bool(record.get("available", false)):
					boundary_candidate = minf(boundary_candidate, cost)
					continue
				var local: Dictionary = samples[sample]
				var local_level := float(local.height_m) + float(local.volume_m3)
				var neighbour_level := float(record.height_m) + float(record.volume_m3)
				var sill := maxf(float(local.height_m), float(record.height_m))
				if maxf(local_level, neighbour_level) > sill + WATER_EPSILON_M:
					return _domain_expand_result([record.cell],
						"Existing water continues into another authored terrain cell.")
				boundary_candidate = minf(boundary_candidate,
					maxf(cost, float(record.height_m)))
			if is_finite(boundary_candidate):
				spill_level = minf(spill_level, boundary_candidate)
			continue
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			work += 1
			if work > MAX_PATH_WORK:
				return Result.failure(&"work_limit", "Water spill search exceeded its bounded work budget.")
			var neighbour: Vector2i = sample + offset
			if not samples.has(neighbour):
				continue
			var next_cost := maxf(cost, float(samples[neighbour].height_m))
			if next_cost + WATER_EPSILON_M < float(costs.get(neighbour, INF)):
				costs[neighbour] = next_cost
				_heap_push(heap, {"cost": next_cost, "sample": neighbour})
	if not is_finite(spill_level):
		return Result.failure(&"unavailable_bounds", "Water could not reach a known boundary in the bounded terrain map.")
	var basin_result := _catchment(domain, selected,
		spill_level - FILL_HEADROOM_M, work)
	if not basin_result.ok:
		return basin_result
	return Result.success({"spill_level_m": spill_level,
		"samples": basin_result.data.samples, "path_work": work})


static func _catchment(domain: Dictionary, selected: Vector2i, level: float,
		path_work: int = 0) -> Result:
	if level <= float(domain.samples[selected].height_m) + WATER_EPSILON_M:
		return Result.success({"samples": []})
	var samples: Dictionary = domain.samples
	var reached: Dictionary = {selected: true}
	var queue: Array[Vector2i] = [selected]
	var cursor := 0
	var work := path_work
	while cursor < queue.size():
		var sample := queue[cursor]
		cursor += 1
		if _is_boundary_sample(samples, sample):
			var expansion := _expansion_for_level(domain, sample, level)
			if not bool(expansion.get("ok", false)):
				return Result.failure(&"invalid_snapshot", "Water catchment boundary samples are invalid.")
			var expand_cells: Array[Vector2i] = []
			expand_cells.assign(expansion.get("cells", []))
			if not expand_cells.is_empty():
				return _domain_expand_result(expand_cells,
					"Water catchment continues into another authored terrain cell.")
			if bool(expansion.get("unknown", false)):
				return Result.failure(&"unavailable_bounds", "Water catchment reaches an unavailable world edge.")
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			work += 1
			if work > MAX_PATH_WORK:
				return Result.failure(&"work_limit", "Water basin search exceeded its bounded work budget.")
			var neighbour: Vector2i = sample + offset
			if not samples.has(neighbour) or reached.has(neighbour):
				continue
			var sill := maxf(float(samples[sample].height_m), float(samples[neighbour].height_m))
			if sill < level - WATER_EPSILON_M:
				reached[neighbour] = true
				queue.append(neighbour)
	var ordered: Array[Vector2i] = []
	ordered.assign(reached.keys())
	ordered.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.y == right.y:
			return left.x < right.x
		return left.y < right.y)
	return Result.success({"samples": ordered})


static func _settle(domain: Dictionary, input_volumes: Dictionary) -> Result:
	var samples: Dictionary = domain.samples
	var volumes := input_volumes.duplicate()
	var total_before := _total_volume(volumes, samples.keys())
	var has_water := false
	for sample: Vector2i in samples:
		if float(volumes.get(sample, 0.0)) <= WATER_EPSILON_M:
			continue
		has_water = true
		if _is_boundary_sample(samples, sample):
			var expansion := _expansion_for_water(domain, sample,
				float(volumes.get(sample, 0.0)))
			if not bool(expansion.get("ok", false)):
				return Result.failure(&"invalid_snapshot", "Water component boundary samples are invalid.")
			var expand_cells: Array[Vector2i] = []
			expand_cells.assign(expansion.get("cells", []))
			if not expand_cells.is_empty():
				return _domain_expand_result(expand_cells,
					"Connected water reaches another authored terrain cell.")
			if bool(expansion.get("unknown", false)):
				return Result.failure(&"unavailable_bounds", "Water touches an unavailable edge of the authored area.")
	if not has_water:
		return Result.success({"volumes": volumes, "passes": 0, "edge_work": 0})
	_ensure_edges(domain)
	var edges: Array[Dictionary] = domain.edges
	var edge_adjacency: Dictionary = domain.edge_adjacency
	if edges.is_empty():
		return Result.success({"volumes": volumes, "passes": 0, "edge_work": 0})
	var queue: Array[int] = []
	var queued := {}
	for sample: Vector2i in domain.ordered_samples:
		if float(volumes.get(sample, 0.0)) > WATER_EPSILON_M:
			_enqueue_sample_edges(sample, edge_adjacency, queue, queued)
	var cursor := 0
	var edge_work := 0
	while cursor < queue.size():
		if edge_work >= MAX_SETTLE_WORK:
			return Result.failure(&"solver_work_limit", "Water redistribution did not reach equilibrium within the bounded edge-event budget.")
		var edge_index := queue[cursor]
		cursor += 1
		queued.erase(edge_index)
		var edge: Dictionary = edges[edge_index]
		var transfer := _settle_edge(samples, volumes, edge)
		edge_work += 1
		if transfer <= WATER_EPSILON_M:
			continue
		for sample in [edge.a, edge.b]:
			var volume := float(volumes.get(sample, 0.0))
			if volume > WATER_EPSILON_M and _is_boundary_sample(samples, sample):
				var expansion := _expansion_for_water(domain, sample, volume)
				if not bool(expansion.get("ok", false)):
					return Result.failure(&"invalid_snapshot", "Settled water boundary samples are invalid.")
				var expand_cells: Array[Vector2i] = []
				expand_cells.assign(expansion.get("cells", []))
				if not expand_cells.is_empty():
					return _domain_expand_result(expand_cells,
						"Terrain change connects water to another authored cell.")
				if bool(expansion.get("unknown", false)):
					return Result.failure(&"unavailable_bounds", "Terrain change lets water reach an unknown world edge.")
			_enqueue_sample_edges(edge.a, edge_adjacency, queue, queued)
			_enqueue_sample_edges(edge.b, edge_adjacency, queue, queued)
	var total_after := _total_volume(volumes, samples.keys())
	if absf(total_before - total_after) > maxf(0.0001, total_before * 0.000001):
		return Result.failure(&"conservation_error", "Water edge transfers exceeded the conservation tolerance.")
	for sample: Vector2i in samples:
		var volume := float(volumes.get(sample, 0.0))
		if not is_finite(volume) or volume < -WATER_EPSILON_M \
				or volume > MAX_VOLUME_PER_SAMPLE_M3:
			return Result.failure(&"volume_limit", "Water redistribution exceeded the normalized per-sample volume range.")
	return Result.success({"volumes": volumes, "passes": 1, "edge_work": edge_work})


static func _enqueue_sample_edges(sample: Vector2i, adjacency: Dictionary,
		queue: Array[int], queued: Dictionary) -> void:
	for edge_index_variant: Variant in adjacency.get(sample, []):
		var edge_index := int(edge_index_variant)
		if queued.has(edge_index):
			continue
		queued[edge_index] = true
		queue.append(edge_index)


static func _settle_edge(samples: Dictionary, volumes: Dictionary, edge: Dictionary) -> float:
	var sample: Vector2i = edge.a
	var neighbour: Vector2i = edge.b
	if not samples.has(sample) or not samples.has(neighbour):
		return 0.0
	var record_a: Dictionary = samples[sample]
	var record_b: Dictionary = samples[neighbour]
	var height_a := float(record_a.height_m)
	var height_b := float(record_b.height_m)
	var volume_a := float(volumes.get(sample, 0.0))
	var volume_b := float(volumes.get(neighbour, 0.0))
	var level_a := height_a + volume_a
	var level_b := height_b + volume_b
	var sill := maxf(height_a, height_b)
	if maxf(level_a, level_b) <= sill + WATER_EPSILON_M:
		return 0.0
	var total := volume_a + volume_b
	var required_at_sill := (sill - height_a) + (sill - height_b)
	var next_a := 0.0
	var next_b := 0.0
	if total <= required_at_sill + WATER_EPSILON_M:
		if height_a < height_b:
			next_a = total
		else:
			next_b = total
	else:
		var level := (total + height_a + height_b) * 0.5
		next_a = maxf(0.0, level - height_a)
		next_b = maxf(0.0, level - height_b)
	volumes[sample] = next_a
	volumes[neighbour] = next_b
	return maxf(absf(volume_a - next_a), absf(volume_b - next_b))


static func _waterline(domain: Dictionary, basin: Array[Vector2i], total: float) -> float:
	if total <= WATER_EPSILON_M or basin.is_empty():
		return NAN
	var heights: Array[float] = []
	for sample in basin:
		heights.append(float(domain.samples[sample].height_m))
	heights.sort()
	var sum_heights := 0.0
	for index in heights.size():
		sum_heights += heights[index]
		var level := (total + sum_heights) / float(index + 1)
		if index == heights.size() - 1 or level <= heights[index + 1] + WATER_EPSILON_M:
			return level
	return NAN


static func _patch_result(snapshot: Dictionary, domain: Dictionary,
		after_volumes: Dictionary, before_volumes: Dictionary,
		diagnostics: Dictionary) -> Result:
	var chunks: Dictionary = snapshot.get("chunks", {})
	var changed_chunks: Dictionary = {}
	var changed_cells: Dictionary = {}
	var min_x := 2147483647
	var min_z := 2147483647
	var max_x := -2147483648
	var max_z := -2147483648
	for sample: Vector2i in domain.ordered_samples:
		var before := float(before_volumes.get(sample, 0.0))
		var after := float(after_volumes.get(sample, 0.0))
		if absf(before - after) <= WATER_EPSILON_M:
			continue
		var cell: Vector2i = domain.samples[sample].cell
		var chunk: Dictionary = changed_chunks.get(cell, chunks[cell].duplicate(true))
		if not changed_chunks.has(cell):
			changed_chunks[cell] = chunk
		var volumes: Array = chunk.get("water_volume_samples_m3", [])
		if volumes.is_empty():
			volumes.resize(SAMPLE_COUNT)
			volumes.fill(0.0)
		var index := int(domain.samples[sample].index)
		volumes[index] = maxf(0.0, after)
		chunk["water_volume_samples_m3"] = volumes
		changed_cells[cell] = true
		min_x = mini(min_x, sample.x)
		min_z = mini(min_z, sample.y)
		max_x = maxi(max_x, sample.x)
		max_z = maxi(max_z, sample.y)
	for cell_variant: Variant in changed_chunks.keys():
		var cell: Vector2i = cell_variant
		var chunk: Dictionary = changed_chunks[cell]
		var volumes: Array = chunk.water_volume_samples_m3
		var any_wet := false
		for value in volumes:
			if float(value) > WATER_EPSILON_M:
				any_wet = true
				break
		if not any_wet:
			chunk.erase("water_volume_samples_m3")
	var read_cells: Array[Vector2i] = []
	for cell_variant: Variant in chunks.keys():
		var cell: Vector2i = cell_variant
		if not changed_cells.has(cell):
			read_cells.append(cell)
	read_cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x)
	var bounds: Array[AABB] = []
	if min_x <= max_x and min_z <= max_z:
		bounds.append(AABB(Vector3(float(min_x) - 0.5, -100000.0,
			float(min_z) - 0.5), Vector3(float(max_x - min_x + 1), 200000.0,
			float(max_z - min_z + 1))))
	var changed := {}
	for cell: Vector2i in changed_chunks:
		changed[cell] = changed_chunks[cell]
	var output_diagnostics := diagnostics.duplicate(true)
	output_diagnostics["changed_sample_count"] = 0
	output_diagnostics["domain_cell_count"] = domain.chunks.size()
	output_diagnostics["domain_sample_count"] = domain.samples.size()
	for sample: Vector2i in domain.ordered_samples:
		if absf(float(before_volumes.get(sample, 0.0)) - float(after_volumes.get(sample, 0.0))) > WATER_EPSILON_M:
			output_diagnostics.changed_sample_count += 1
	return Result.success({"changed_chunks": changed, "read_cells": read_cells,
		"bounds": bounds, "diagnostics": output_diagnostics})


static func _replace_basin_volumes(before: Dictionary, proposed: Dictionary,
		basin: Array[Vector2i]) -> Dictionary:
	var result := before.duplicate()
	for sample in basin:
		result[sample] = float(proposed.get(sample, 0.0))
	return result


static func _total_volume(volumes: Dictionary, samples: Array) -> float:
	var total := 0.0
	for sample_variant: Variant in samples:
		total += float(volumes.get(sample_variant, 0.0))
	return total


static func _volume_map(domain: Dictionary) -> Dictionary:
	var result := {}
	for sample: Vector2i in domain.samples:
		result[sample] = float(domain.samples[sample].volume_m3)
	return result


static func _is_boundary_sample(samples: Dictionary, sample: Vector2i) -> bool:
	for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		if not samples.has(sample + offset):
			return true
	return false


static func _heap_push(heap: Array[Dictionary], entry: Dictionary) -> void:
	heap.append(entry)
	var index := heap.size() - 1
	while index > 0:
		var parent := int((index - 1) / 2)
		if not _heap_less(entry, heap[parent]):
			break
		heap[index] = heap[parent]
		index = parent
	heap[index] = entry


static func _heap_pop(heap: Array[Dictionary]) -> Dictionary:
	var first: Dictionary = heap[0]
	var last: Dictionary = heap.pop_back()
	if heap.is_empty():
		return first
	var index := 0
	while true:
		var left := index * 2 + 1
		if left >= heap.size():
			break
		var right := left + 1
		var child := left
		if right < heap.size() and _heap_less(heap[right], heap[left]):
			child = right
		if not _heap_less(heap[child], last):
			break
		heap[index] = heap[child]
		index = child
	heap[index] = last
	return first


static func _heap_less(left: Dictionary, right: Dictionary) -> bool:
	var left_cost := float(left.cost)
	var right_cost := float(right.cost)
	if not is_equal_approx(left_cost, right_cost):
		return left_cost < right_cost
	var left_sample: Vector2i = left.sample
	var right_sample: Vector2i = right.sample
	if left_sample.y == right_sample.y:
		return left_sample.x < right_sample.x
	return left_sample.y < right_sample.y


static func _is_finite_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value))
