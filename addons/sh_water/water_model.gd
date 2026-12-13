class_name SHWaterModel
extends RefCounted
## Portable, deterministic water volumes on a bounded terrain sample lattice.

const CELL_SIZE_M := 64
const REGION_SIZE := 64
const SAMPLE_COUNT := REGION_SIZE * REGION_SIZE
const MAX_DOMAIN_CELLS := 16
const MAX_DOMAIN_SAMPLES := MAX_DOMAIN_CELLS * SAMPLE_COUNT
const MAX_VOLUME_PER_SAMPLE_M3 := 10000.0
const MAX_LEVEL_DELTA_M := 20.0
const MAX_SETTLE_WORK := 750_000
const MAX_PATH_WORK := 1_000_000
const WATER_EPSILON_M := 0.0000001
const MIN_WET_VOLUME_M3 := 0.000001
const SURFACE_EPSILON_M := 0.001
const FILL_HEADROOM_M := 0.01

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
	var domain_result := _build_domain(snapshot)
	if not domain_result.ok:
		return domain_result
	var domain: Dictionary = domain_result.data.domain
	var selected := Vector2i(roundi(world_xz.x), roundi(world_xz.y))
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
	var patch := _patch_result(snapshot, domain, target_volumes, before_volumes,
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
		after_snapshot: Dictionary) -> Result:
	var before_domain_result := _build_domain(before_snapshot)
	if not before_domain_result.ok:
		return before_domain_result
	var before_domain: Dictionary = before_domain_result.data.domain
	var any_water := false
	for sample: Vector2i in before_domain.samples:
		if float(before_domain.samples[sample].volume_m3) > WATER_EPSILON_M:
			any_water = true
			break
	if not any_water:
		return Result.success({"changed_chunks": {}, "read_cells": [],
			"bounds": [], "diagnostics": {"operation": &"reconcile", "volume_before_m3": 0.0,
			"volume_after_m3": 0.0, "passes": 0}})
	var after_domain_result := _build_domain(after_snapshot, before_snapshot)
	if not after_domain_result.ok:
		return after_domain_result
	var after_domain: Dictionary = after_domain_result.data.domain
	var volumes := _volume_map(after_domain)
	var settled := _settle(after_domain, volumes)
	if not settled.ok:
		return settled
	var after_volumes: Dictionary = settled.data.volumes
	var total_before := _total_volume(_volume_map(before_domain), before_domain.samples.keys())
	var total_after := _total_volume(after_volumes, after_domain.samples.keys())
	if absf(total_before - total_after) > maxf(0.0001, total_before * 0.000001):
		return Result.failure(&"conservation_error", "Terrain reconciliation did not conserve water volume within tolerance.")
	var patch := _patch_result(after_snapshot, after_domain, after_volumes,
		_volume_map(before_domain), {"operation": &"reconcile",
		"volume_before_m3": total_before, "volume_after_m3": total_after,
		"passes": int(settled.data.passes), "edge_work": int(settled.data.edge_work)})
	if not patch.ok:
		return patch
	return patch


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
	if not world_xz.is_finite():
		return Result.failure(&"invalid_position", "Surface query must be finite.")
	var domain_result := _build_domain(snapshot)
	if not domain_result.ok:
		return domain_result
	var samples: Dictionary = domain_result.data.domain.samples
	var sample := Vector2i(roundi(world_xz.x), roundi(world_xz.y))
	if not samples.has(sample):
		return Result.failure(&"unavailable_bounds", "Water surface query is outside the authored terrain bounds.")
	var record: Dictionary = samples[sample]
	var volume := float(record.volume_m3)
	return Result.success({"wet": volume >= MIN_WET_VOLUME_M3,
		"surface_height_m": float(record.height_m) + volume,
		"depth_m": volume, "volume_m3": volume, "sample": sample})


## Builds the immutable lookup used by a game's water renderer and physics body.
static func build_surface_map(snapshot: Dictionary) -> Result:
	var domain_result := _build_domain(snapshot)
	if not domain_result.ok:
		return domain_result
	var domain: Dictionary = domain_result.data.domain
	var surface_map := {}
	for sample: Vector2i in domain.ordered_samples:
		var record: Dictionary = domain.samples[sample]
		var volume := float(record.volume_m3)
		surface_map[sample] = {"wet": volume >= MIN_WET_VOLUME_M3,
			"surface_height_m": float(record.height_m) + volume,
			"depth_m": volume, "volume_m3": volume}
	return Result.success({"surface_map": surface_map,
		"sample_count": domain.ordered_samples.size()})


## O(1) nearest-sample query for a map previously returned by build_surface_map.
static func sample_surface_from_map(surface_map: Dictionary, world_xz: Vector2) -> Result:
	if not world_xz.is_finite() or absf(world_xz.x) > 1_000_000.0 \
			or absf(world_xz.y) > 1_000_000.0:
		return Result.failure(&"invalid_position", "Surface query must be finite and bounded.")
	var sample := Vector2i(roundi(world_xz.x), roundi(world_xz.y))
	if not surface_map.has(sample):
		return Result.failure(&"unavailable_bounds", "Water surface query is outside the authored terrain bounds.")
	var record: Dictionary = surface_map[sample]
	return Result.success({"wet": bool(record.get("wet", false)),
		"surface_height_m": float(record.get("surface_height_m", NAN)),
		"depth_m": float(record.get("depth_m", 0.0)),
		"volume_m3": float(record.get("volume_m3", 0.0)), "sample": sample})


static func total_volume_m3(snapshot: Dictionary) -> Result:
	var domain_result := _build_domain(snapshot)
	if not domain_result.ok:
		return domain_result
	var domain: Dictionary = domain_result.data.domain
	var volumes := _volume_map(domain)
	return Result.success({"volume_m3": _total_volume(volumes, domain.samples.keys())})


static func _build_domain(snapshot: Dictionary, volume_source: Dictionary = {}) -> Result:
	var chunks: Variant = snapshot.get("chunks")
	if not chunks is Dictionary or chunks.is_empty() or chunks.size() > MAX_DOMAIN_CELLS:
		return Result.failure(&"unavailable_bounds", "Water requires 1 to %d complete authored terrain cells." % MAX_DOMAIN_CELLS)
	var samples: Dictionary = {}
	for cell_variant: Variant in chunks.keys():
		if not cell_variant is Vector2i or not chunks[cell_variant] is Dictionary:
			return Result.failure(&"invalid_snapshot", "Water snapshot cells must be Vector2i chunk records.")
		var cell: Vector2i = cell_variant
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
	ordered_samples.assign(samples.keys())
	ordered_samples.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.y == right.y:
			return left.x < right.x
		return left.y < right.y)
	var edges: Array[Dictionary] = []
	for sample in ordered_samples:
		var east := sample + Vector2i.RIGHT
		var south := sample + Vector2i.DOWN
		if samples.has(east):
			edges.append({"a": sample, "b": east})
		if samples.has(south):
			edges.append({"a": sample, "b": south})
	edges.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var left_a: Vector2i = left.a
		var right_a: Vector2i = right.a
		if left_a.y == right_a.y:
			if left_a.x == right_a.x:
				var left_b: Vector2i = left.b
				var right_b: Vector2i = right.b
				return left_b.y < right_b.y or (left_b.y == right_b.y and left_b.x < right_b.x)
			return left_a.x < right_a.x
		return left_a.y < right_a.y)
	var edge_adjacency := {}
	for sample in ordered_samples:
		edge_adjacency[sample] = []
	for edge_index in edges.size():
		var edge: Dictionary = edges[edge_index]
		edge_adjacency[edge.a].append(edge_index)
		edge_adjacency[edge.b].append(edge_index)
	return Result.success({"domain": {"snapshot": snapshot, "chunks": chunks,
		"samples": samples, "ordered_samples": ordered_samples, "edges": edges,
		"edge_adjacency": edge_adjacency}})


static func _spill_basin(domain: Dictionary, selected: Vector2i) -> Result:
	var samples: Dictionary = domain.samples
	var start_height := float(samples[selected].height_m)
	var costs: Dictionary = {selected: start_height}
	var heap: Array[Dictionary] = []
	_heap_push(heap, {"cost": start_height, "sample": selected})
	var work := 0
	while not heap.is_empty():
		var entry := _heap_pop(heap)
		var sample: Vector2i = entry.sample
		var cost := float(entry.cost)
		if cost > float(costs.get(sample, INF)) + WATER_EPSILON_M:
			continue
		if _is_boundary_sample(samples, sample):
			var basin_result := _catchment(domain, selected, cost - FILL_HEADROOM_M, work)
			if not basin_result.ok:
				return basin_result
			return Result.success({"spill_level_m": cost,
				"samples": basin_result.data.samples, "path_work": work})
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
	return Result.failure(&"unavailable_bounds", "Water could not reach a known boundary in the bounded terrain map.")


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
	var edges: Array[Dictionary] = domain.edges
	var edge_adjacency: Dictionary = domain.edge_adjacency
	var volumes := input_volumes.duplicate()
	var total_before := _total_volume(volumes, samples.keys())
	for sample: Vector2i in samples:
		if float(volumes.get(sample, 0.0)) > WATER_EPSILON_M \
				and _is_boundary_sample(samples, sample):
			return Result.failure(&"unavailable_bounds", "Water touches an unknown edge of the authored area.")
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
			if float(volumes.get(sample, 0.0)) > WATER_EPSILON_M \
					and _is_boundary_sample(samples, sample):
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
