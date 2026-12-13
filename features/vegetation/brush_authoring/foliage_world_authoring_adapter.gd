class_name FoliageWorldAuthoringAdapter
extends "res://features/world_authoring/world_authoring_feature_adapter.gd"
## Deterministic, bounded brush strokes over the shared authored-world workspace.

const FEATURE_KIND: StringName = &"foliage"
const PAINTED_OVERRIDE := "brush_origin"
const PAINTED_VALUE := 1.0
const MAX_PATH_POINTS := 512
const MAX_STROKE_SPAN_M := 128.0
const MAX_CANDIDATE_SITES := 40000
const MAX_PATH_SITE_TESTS := 3000000
const MAX_PLACEMENTS_PER_STROKE := 1600
const MAX_PREVIEW_VISUALS := 64
const MAX_DENSITY := 5
const MAX_SPACING_M := 12.0
const MIN_SPACING_M := 0.35

const WorldFormatScript := preload("res://addons/sh_world_format/world_format.gd")
const TerrainBrushScript := preload("res://addons/sh_terrain/brush.gd")
const CatalogScript := preload("res://features/world_loading/authored_world_catalog.gd")
const IntentScript := preload("res://features/vegetation/brush_authoring/foliage_stroke_intent.gd")
const PreviewScript := preload("res://addons/sh_placement/scripts/sh_placement_preview.gd")

var _last_build_code: StringName = &""
var _last_build_detail := ""


func _init() -> void:
	super(FEATURE_KIND)


func accepts_intent(intent: Variant) -> bool:
	return intent is RefCounted and intent.get_script() == IntentScript


func last_build_code() -> StringName:
	return _last_build_code


func last_build_detail() -> String:
	return _last_build_detail


func build_patch_plan(
	intent: Variant,
	snapshot: Dictionary
) -> WorldAuthoringEdits.PatchPlan:
	_last_build_code = &""
	_last_build_detail = ""
	if not accepts_intent(intent) or not _valid_snapshot(snapshot):
		return _fail(&"invalid_foliage_request", "The foliage brush request is incomplete.")
	var stroke := intent as FoliageStrokeIntent
	if not _valid_stroke(stroke):
		return _fail(&"invalid_foliage_stroke", "The foliage brush settings or path are invalid.")
	var chunks: Dictionary = snapshot.chunks
	var bounds := _stroke_bounds(stroke)
	var replacements: Dictionary = {}
	var mutable_chunks: Dictionary = {}
	var reads: Array[Vector2i] = []
	var existing_ids: Dictionary = {}
	var occupied := _build_occupancy(snapshot, bounds, stroke.spacing_m, existing_ids)
	var changed_count := 0
	if stroke.operation == IntentScript.Operation.PAINT:
		var result := _paint(stroke, snapshot, occupied, existing_ids, mutable_chunks, reads)
		if not bool(result.get("ok", false)):
			return _fail(StringName(str(result.get("code", &"paint_failed"))),
				str(result.get("detail", "The brush could not paint these cells.")))
		changed_count = int(result.get("count", 0))
	else:
		var result := _erase(stroke, snapshot, mutable_chunks, reads)
		if not bool(result.get("ok", false)):
			return _fail(StringName(str(result.get("code", &"erase_failed"))),
				str(result.get("detail", "The brush could not erase these cells.")))
		changed_count = int(result.get("count", 0))
	if changed_count == 0:
		return _fail(&"no_foliage_changes", "No open foliage sites were found in this stroke.")
	for cell: Vector2i in mutable_chunks:
		var chunk: Dictionary = mutable_chunks[cell]
		var placements: Array = chunk.placements
		placements.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
			return str(left.get("placement_id", "")) < str(right.get("placement_id", ""))
		)
		chunk["placements"] = placements
		replacements[cell] = chunk
	var plan := WorldAuthoringEdits.PatchPlan.new(FEATURE_KIND,
		replacements, _reads_excluding_changed(reads, replacements.keys()), [bounds], {
			"operation": "paint" if stroke.operation == IntentScript.Operation.PAINT else "erase",
			"stroke_id": stroke.stroke_id,
			"seed": stroke.seed,
			"placement_count": changed_count,
		})
	plan._bind_adapter(self)
	return plan


func validate_patch(
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan
) -> StringName:
	if plan == null or plan.feature_kind != FEATURE_KIND \
			or plan.adapter_instance_id != get_instance_id() \
			or not _valid_snapshot(before_snapshot) or not _valid_snapshot(after_snapshot):
		return &"invalid_foliage_snapshot"
	if plan.changed_cells.is_empty() or plan.changed_cells.size() > 64:
		return &"invalid_foliage_cells"
	for cell: Vector2i in plan.changed_cells:
		var before_chunk: Variant = before_snapshot.chunks.get(cell)
		var after_chunk: Variant = after_snapshot.chunks.get(cell)
		if not before_chunk is Dictionary or not after_chunk is Dictionary \
				or before_chunk.get("cell") != after_chunk.get("cell"):
			return &"invalid_foliage_chunk"
		for field: Variant in before_chunk.keys():
			if field != "placements" and before_chunk[field] != after_chunk.get(field):
				return &"foliage_changed_non_placement_data"
		var before_records := _records_by_id(before_chunk.get("placements", []))
		var after_records := _records_by_id(after_chunk.get("placements", []))
		if before_records.is_empty() and not before_chunk.get("placements", []).is_empty():
			return &"invalid_foliage_before_records"
		if after_records.is_empty() and not after_chunk.get("placements", []).is_empty():
			return &"invalid_foliage_after_records"
		for id_value: Variant in before_records.keys():
			var before_record: Dictionary = before_records[id_value]
			if not after_records.has(id_value):
				if not _is_painted_record(before_record):
					return &"foliage_removed_hand_placement"
				continue
			if before_record != after_records[id_value]:
				return &"foliage_changed_existing_placement"
		for id_value: Variant in after_records.keys():
			if before_records.has(id_value):
				continue
			var added: Dictionary = after_records[id_value]
			if not _is_painted_record(added) or not _is_supported_asset(str(added.get("asset_id", ""))) \
					or not WorldFormatScript.is_canonical_uuid(str(id_value)):
				return &"foliage_added_unregistered_placement"
	return &""


## Create the bounded, disposable view from the exact proposed records. The
## workspace owns this lease alongside the chunk replacement lease, so Cancel,
## a failed handoff, and a successful commit all clear it through one path.
func stage_patch(
	root: Node,
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan
) -> Variant:
	if not root is Node3D or not is_instance_valid(root) or plan == null \
			or plan.feature_kind != FEATURE_KIND \
			or after_snapshot.get("chunks") is not Dictionary:
		return false
	var visual_result := preview_visuals(before_snapshot, plan)
	var placements: Array = visual_result.get("placements", [])
	if placements.is_empty():
		return null
	var scene_ids: Array[String] = []
	for placement_value: Variant in placements:
		if not placement_value is Dictionary:
			return false
		var asset_id := str(placement_value.get("asset_id", ""))
		if not _is_supported_asset(asset_id):
			return false
		if not scene_ids.has(asset_id):
			scene_ids.append(asset_id)
	var resolved := CatalogScript.resolve_asset_scenes(scene_ids)
	if not bool(resolved.get("ok", false)):
		return false
	var sibling_parent := root.get_parent()
	if sibling_parent == null:
		return false
	var container := Node3D.new()
	container.name = "DesignerFoliagePreviews"
	container.set_as_top_level(true)
	container.process_mode = Node.PROCESS_MODE_DISABLED
	container.set_meta(&"authoring_preview", true)
	sibling_parent.add_child(container)
	container.global_transform = (root as Node3D).global_transform
	var scenes: Dictionary = resolved.get("assets", {})
	for placement: Dictionary in placements:
		var scene: PackedScene = scenes.get(str(placement.asset_id)) as PackedScene
		var world_position: Variant = placement.get("world_position")
		var rotation_values: Variant = placement.get("rotation_xyzw", [])
		var scale := float(placement.get("scale", 1.0))
		if scene == null or not world_position is Vector3 \
				or not world_position.is_finite() \
				or not rotation_values is Array or rotation_values.size() != 4 \
				or not is_finite(scale) or scale <= 0.0:
			container.queue_free()
			return false
		var rotation := Quaternion(float(rotation_values[0]), float(rotation_values[1]),
			float(rotation_values[2]), float(rotation_values[3])).normalized()
		var transform := Transform3D(Basis(rotation).scaled(Vector3.ONE * scale),
			world_position)
		var preview := PreviewScript.new() as ShPlacementPreview
		if preview == null:
			container.queue_free()
			return false
		container.add_child(preview)
		if not preview.show_scene(scene, transform):
			container.queue_free()
			return false
	return {
		"container": container,
		"owner_id": root.get_instance_id(),
		"adapter_id": get_instance_id(),
		"committed": false,
		"total_count": int(visual_result.get("total_count", placements.size())),
		"shown_count": placements.size(),
	}


func commit_patch(root: Node, lease: Variant) -> bool:
	if not _preview_lease_matches(root, lease):
		return false
	var value: Dictionary = lease
	value["committed"] = true
	return true


func rollback_patch(root: Node, lease: Variant) -> bool:
	return _release_preview_lease(root, lease)


func finalize_patch(root: Node, lease: Variant) -> void:
	_release_preview_lease(root, lease)


func _preview_lease_matches(root: Node, lease: Variant) -> bool:
	if not lease is Dictionary or not is_instance_valid(root):
		return false
	var value: Dictionary = lease
	return int(value.get("owner_id", 0)) == root.get_instance_id() \
		and int(value.get("adapter_id", 0)) == get_instance_id() \
		and is_instance_valid(value.get("container") as Node3D)


func _release_preview_lease(root: Node, lease: Variant) -> bool:
	if not lease is Dictionary or not is_instance_valid(root):
		return false
	var value: Dictionary = lease
	if int(value.get("owner_id", 0)) != root.get_instance_id() \
			or int(value.get("adapter_id", 0)) != get_instance_id():
		return false
	var container := value.get("container") as Node3D
	if is_instance_valid(container):
		container.queue_free()
	return true


## Derive a deterministic visual sample from the same proposed chunks that the
## workspace will stage. Dense strokes keep the count but cap instantiated
## preview scenes so preview cost stays bounded.
func preview_visuals(
	before_snapshot: Dictionary,
	plan: WorldAuthoringEdits.PatchPlan,
	limit: int = MAX_PREVIEW_VISUALS
) -> Dictionary:
	if plan == null or plan.feature_kind != FEATURE_KIND \
			or not _valid_snapshot(before_snapshot) or limit <= 0:
		return {"placements": [], "total_count": 0}
	var before_chunks: Dictionary = before_snapshot.chunks
	var candidates: Array[Dictionary] = []
	for cell: Vector2i in plan.changed_cells:
		var after_chunk: Variant = plan.changed_chunks.get(cell)
		if not after_chunk is Dictionary:
			continue
		var before_chunk: Variant = before_chunks.get(cell, {})
		var before_records := _records_by_id(before_chunk.get("placements", []) \
			if before_chunk is Dictionary else [])
		for record_value: Variant in after_chunk.get("placements", []):
			if not record_value is Dictionary:
				continue
			var record: Dictionary = record_value
			var placement_id := str(record.get("placement_id", ""))
			var asset_id := str(record.get("asset_id", ""))
			if before_records.has(placement_id) or not _is_painted_record(record) \
					or not CatalogScript.is_foliage_brush_asset(asset_id):
				continue
			var position_values: Variant = record.get("position_m", [])
			var rotation_values: Variant = record.get("rotation_xyzw", [])
			if not position_values is Array or position_values.size() != 3 \
					or not rotation_values is Array or rotation_values.size() != 4:
				continue
			var local_position := Vector3(float(position_values[0]),
				float(position_values[1]), float(position_values[2]))
			var world_position := WorldFormatScript.world_for_position(cell, local_position)
			if not world_position.is_finite():
				continue
			candidates.append({
				"placement_id": placement_id,
				"asset_id": asset_id,
				"world_position": world_position,
				"rotation_xyzw": rotation_values.duplicate(),
				"scale": float(record.get("scale", 1.0)),
			})
	candidates.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return str(left.placement_id) < str(right.placement_id)
	)
	var total_count := candidates.size()
	var sample: Array[Dictionary] = []
	if total_count <= limit:
		for candidate: Dictionary in candidates:
			sample.append(candidate.duplicate(true))
	else:
		for sample_index in limit:
			var candidate_index := floori(float(total_count) * 0.5)
			if limit > 1:
				candidate_index = floori(float(sample_index) * float(total_count - 1) \
					/ float(limit - 1))
			sample.append(candidates[candidate_index].duplicate(true))
	return {"placements": sample, "total_count": total_count}


func _paint(
	stroke: FoliageStrokeIntent,
	snapshot: Dictionary,
	occupied: Dictionary,
	existing_ids: Dictionary,
	mutable_chunks: Dictionary,
	reads: Array[Vector2i]
) -> Dictionary:
	var bounds := _stroke_bounds(stroke)
	var min_site_x := floori(bounds.position.x / stroke.spacing_m)
	var min_site_z := floori(bounds.position.z / stroke.spacing_m)
	var max_site_x := floori(bounds.end.x / stroke.spacing_m)
	var max_site_z := floori(bounds.end.z / stroke.spacing_m)
	var site_count := (max_site_x - min_site_x + 1) * (max_site_z - min_site_z + 1)
	if site_count <= 0 or site_count > MAX_CANDIDATE_SITES:
		return {"ok": false, "code": &"foliage_stroke_too_large",
			"detail": "Reduce the brush size or shorten this stroke."}
	if site_count * stroke.points.size() > MAX_PATH_SITE_TESTS:
		return {"ok": false, "code": &"foliage_path_too_detailed",
			"detail": "Shorten this path or make a few smaller strokes."}
	var species: Array = stroke.recipe.get("species", [])
	var placed := 0
	var seen_sites: Dictionary = {}
	for site_z in range(min_site_z, max_site_z + 1):
		for site_x in range(min_site_x, max_site_x + 1):
			var site_key := Vector2i(site_x, site_z)
			var jitter := _site_jitter(stroke.seed, site_x, site_z, stroke.spacing_m)
			var xz := Vector2(float(site_x) * stroke.spacing_m + jitter.x,
				float(site_z) * stroke.spacing_m + jitter.y)
			var distance := _distance_to_path(xz, stroke.points)
			if distance > stroke.brush_radius_m:
				continue
			var falloff := _coverage_probability(distance, stroke.brush_radius_m, stroke.feathered)
			if float(_random_01(stroke.seed, site_x, site_z, 11)) > falloff:
				continue
			var site_cell := WorldFormatScript.cell_for_position(Vector3(xz.x, 0.0, xz.y))
			if not snapshot.chunks.has(site_cell):
				continue
			var site_id := _site_id(stroke.stroke_id, site_x, site_z)
			if seen_sites.has(site_id):
				continue
			seen_sites[site_id] = true
			if _is_near_occupied(occupied, xz, stroke.spacing_m * 0.72,
					stroke.spacing_m):
				continue
			var choice := _choose_species(species, _random_01(stroke.seed, site_x, site_z, 13))
			if choice.is_empty():
				continue
			var asset_id := str(choice.get("asset_id", ""))
			if not _is_supported_asset(asset_id):
				return {"ok": false, "code": &"unsupported_foliage_asset",
					"detail": "The selected plant is not registered for the foliage brush."}
			var group_count := clampi(stroke.density, 1, MAX_DENSITY)
			var added_to_site := false
			var site_positions: Array[Vector2] = []
			for member_index in group_count:
				if placed >= MAX_PLACEMENTS_PER_STROKE:
					return {"ok": false, "code": &"foliage_stroke_too_dense",
						"detail": "This stroke would add too many plants. Reduce size or density."}
				var item_offset := _group_offset(stroke.seed, site_x, site_z,
					member_index, stroke.spacing_m, group_count)
				var world_xz := xz + item_offset
				if _is_near_occupied(occupied, world_xz, stroke.spacing_m * 0.72,
						stroke.spacing_m):
					continue
				var overlaps_group := false
				for group_position: Vector2 in site_positions:
					if group_position.distance_to(world_xz) < 0.1:
						overlaps_group = true
						break
				if overlaps_group:
					continue
				var position := Vector3(world_xz.x, 0.0, world_xz.y)
				var placement_cell := WorldFormatScript.cell_for_position(position)
				if not snapshot.chunks.has(placement_cell):
					continue
				var sample := TerrainBrushScript.sample_height(snapshot, world_xz)
				if sample == null or not sample.ok:
					return {"ok": false, "code": &"terrain_support_unavailable",
						"detail": "Every painted plant needs a ready terrain support sample."}
				position.y = float(sample.data.height_m)
				var id := _placement_id(stroke.stroke_id, site_x, site_z, member_index)
				if existing_ids.has(id):
					continue
				var mutable_value: Variant = mutable_chunks.get(placement_cell)
				var mutable_chunk: Dictionary
				if mutable_value is Dictionary:
					mutable_chunk = mutable_value
				else:
					mutable_chunk = (snapshot.chunks[placement_cell] as Dictionary).duplicate(true)
					mutable_chunks[placement_cell] = mutable_chunk
				var placements: Array = mutable_chunk.get("placements", [])
				var local_position := WorldFormatScript.local_for_position(position)
				var yaw := _random_01(stroke.seed, site_x, site_z, 31 + member_index) * TAU
				var q_y := sin(yaw * 0.5)
				var q_w := cos(yaw * 0.5)
				var scale := 0.9 + _random_01(stroke.seed, site_x, site_z, 47 + member_index) * 0.2
				placements.append({
					"placement_id": id,
					"asset_id": asset_id,
					"position_m": [local_position.x, position.y, local_position.z],
					"rotation_xyzw": [0.0, q_y, 0.0, q_w],
					"scale": scale,
					"overrides": {PAINTED_OVERRIDE: PAINTED_VALUE},
				})
				mutable_chunk["placements"] = placements
				existing_ids[id] = true
				placed += 1
				reads.append(placement_cell)
				added_to_site = true
				site_positions.append(world_xz)
			if added_to_site:
				for group_position: Vector2 in site_positions:
					_add_occupied(occupied, group_position, stroke.spacing_m)
	if placed == 0:
		return {"ok": true, "count": 0}
	_append_neighbour_reads(reads, mutable_chunks.keys(), snapshot.chunks)
	return {"ok": true, "count": placed}


func _erase(
	stroke: FoliageStrokeIntent,
	snapshot: Dictionary,
	mutable_chunks: Dictionary,
	reads: Array[Vector2i]
) -> Dictionary:
	var bounds := _stroke_bounds(stroke)
	var removed := 0
	for cell_value: Variant in snapshot.chunks.keys():
		if not cell_value is Vector2i:
			continue
		var cell: Vector2i = cell_value
		if not _cell_intersects_bounds(cell, bounds):
			continue
		var chunk: Dictionary = snapshot.chunks[cell]
		var placements: Array = chunk.get("placements", [])
		var changed_chunk: Dictionary = {}
		var after_placements: Array = []
		for record_value: Variant in placements:
			if not record_value is Dictionary:
				return {"ok": false, "code": &"invalid_foliage_record"}
			var record: Dictionary = record_value
			var overrides_value: Variant = record.get("overrides", {})
			if overrides_value is Dictionary and overrides_value.get(PAINTED_OVERRIDE) == PAINTED_VALUE:
				var position := _world_position(cell, record)
				if not position.is_finite():
					return {"ok": false, "code": &"invalid_foliage_position"}
				if _distance_to_path(Vector2(position.x, position.z), stroke.points) <= stroke.brush_radius_m:
					removed += 1
					if changed_chunk.is_empty():
						changed_chunk = chunk.duplicate(true)
						after_placements = changed_chunk.get("placements", []).duplicate(true)
					var index := after_placements.find(record)
					if index >= 0:
						after_placements.remove_at(index)
					changed_chunk["placements"] = after_placements
					continue
		if not changed_chunk.is_empty():
			mutable_chunks[cell] = changed_chunk
			reads.append(cell)
	if removed == 0:
		return {"ok": true, "count": 0}
	_append_neighbour_reads(reads, mutable_chunks.keys(), snapshot.chunks)
	return {"ok": true, "count": removed}


func _build_occupancy(
	snapshot: Dictionary,
	bounds: AABB,
	spacing: float,
	existing_ids: Dictionary
) -> Dictionary:
	var occupied: Dictionary = {}
	var expanded := bounds.grow(spacing)
	for cell_value: Variant in snapshot.chunks.keys():
		if not cell_value is Vector2i or not _cell_intersects_bounds(cell_value, expanded):
			continue
		var cell: Vector2i = cell_value
		for record_value: Variant in snapshot.chunks[cell].get("placements", []):
			if not record_value is Dictionary:
				continue
			var record: Dictionary = record_value
			existing_ids[str(record.get("placement_id", ""))] = true
			var position := _world_position(cell, record)
			if position.is_finite():
				_add_occupied(occupied, Vector2(position.x, position.z), spacing)
	return occupied


func _append_neighbour_reads(
	reads: Array[Vector2i],
	changed_cells: Array,
	chunks: Dictionary
) -> void:
	var seen: Dictionary = {}
	for cell: Vector2i in reads:
		seen[cell] = true
	for cell_value: Variant in changed_cells:
		if not cell_value is Vector2i:
			continue
		var cell: Vector2i = cell_value
		for offset_z in range(-1, 2):
			for offset_x in range(-1, 2):
				var neighbour := cell + Vector2i(offset_x, offset_z)
				if chunks.has(neighbour) and not seen.has(neighbour):
					seen[neighbour] = true
					reads.append(neighbour)


func _valid_stroke(stroke: FoliageStrokeIntent) -> bool:
	if stroke.operation not in [IntentScript.Operation.PAINT, IntentScript.Operation.ERASE] \
			or stroke.points.is_empty() or stroke.points.size() > MAX_PATH_POINTS \
			or stroke.seed < 0 or stroke.seed >= 2147483647 \
			or not WorldFormatScript.is_canonical_uuid(stroke.stroke_id) \
			or not is_finite(stroke.brush_radius_m) or stroke.brush_radius_m < 1.0 \
			or stroke.brush_radius_m > 12.0 or not is_finite(stroke.spacing_m) \
			or stroke.spacing_m < MIN_SPACING_M or stroke.spacing_m > MAX_SPACING_M \
			or stroke.density < 1 or stroke.density > MAX_DENSITY:
		return false
	for point: Vector3 in stroke.points:
		if not point.is_finite() or absf(point.x) > WorldFormatScript.MAX_POSITION_METERS \
				or absf(point.y) > WorldFormatScript.MAX_POSITION_METERS \
				or absf(point.z) > WorldFormatScript.MAX_POSITION_METERS:
			return false
	var bounds := _stroke_bounds(stroke)
	if bounds.size.x > MAX_STROKE_SPAN_M + stroke.brush_radius_m * 2.0 \
			or bounds.size.z > MAX_STROKE_SPAN_M + stroke.brush_radius_m * 2.0:
		return false
	if stroke.operation == IntentScript.Operation.PAINT:
		if not MyBrushesLibrary.validate_recipe_data(stroke.recipe):
			return false
		for entry: Dictionary in stroke.recipe.get("species", []):
			if not _is_supported_asset(str(entry.get("asset_id", ""))):
				return false
	return true


func _valid_snapshot(snapshot: Dictionary) -> bool:
	return snapshot.get("chunks") is Dictionary and snapshot.get("manifest") is Dictionary


func _is_supported_asset(asset_id: String) -> bool:
	return CatalogScript.is_foliage_brush_asset(asset_id)


func _is_painted_record(record: Dictionary) -> bool:
	var overrides_value: Variant = record.get("overrides", {})
	return overrides_value is Dictionary \
		and overrides_value.get(PAINTED_OVERRIDE) == PAINTED_VALUE


func _records_by_id(placements: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not placements is Array:
		return result
	for record_value: Variant in placements:
		if not record_value is Dictionary:
			return {}
		var id := str(record_value.get("placement_id", ""))
		if id.is_empty() or result.has(id):
			return {}
		result[id] = record_value
	return result


func _choose_species(species: Array, roll: float) -> Dictionary:
	var cursor := 0.0
	for entry_value: Variant in species:
		if not entry_value is Dictionary:
			continue
		var entry: Dictionary = entry_value
		cursor += float(entry.get("share", 0)) / 100.0
		if roll < cursor:
			return entry
	return {}


func _stroke_bounds(stroke: FoliageStrokeIntent) -> AABB:
	var min_x := INF
	var min_z := INF
	var max_x := -INF
	var max_z := -INF
	for point: Vector3 in stroke.points:
		min_x = minf(min_x, point.x)
		min_z = minf(min_z, point.z)
		max_x = maxf(max_x, point.x)
		max_z = maxf(max_z, point.z)
	var radius := stroke.brush_radius_m
	var min_y := stroke.points[0].y - 1.0
	var max_y := stroke.points[0].y + 16.0
	for point: Vector3 in stroke.points:
		min_y = minf(min_y, point.y - 1.0)
		max_y = maxf(max_y, point.y + 16.0)
	return AABB(Vector3(min_x - radius, min_y, min_z - radius),
		Vector3(max_x - min_x + radius * 2.0, max_y - min_y, max_z - min_z + radius * 2.0))


func _distance_to_path(point: Vector2, path: Array[Vector3]) -> float:
	if path.size() == 1:
		return point.distance_to(Vector2(path[0].x, path[0].z))
	var closest := INF
	for index in range(path.size() - 1):
		var start := Vector2(path[index].x, path[index].z)
		var finish := Vector2(path[index + 1].x, path[index + 1].z)
		var segment := finish - start
		var denominator := segment.length_squared()
		var t := clampf((point - start).dot(segment) / denominator, 0.0, 1.0) \
			if denominator > 0.000001 else 0.0
		closest = minf(closest, point.distance_to(start + segment * t))
	return closest


func _coverage_probability(distance: float, radius: float, feathered: bool) -> float:
	if not feathered:
		return 1.0
	var inner := radius * 0.52
	var t := clampf((distance - inner) / maxf(radius - inner, 0.001), 0.0, 1.0)
	return 1.0 - t * t * (3.0 - 2.0 * t)


func _site_jitter(seed: int, site_x: int, site_z: int, spacing: float) -> Vector2:
	return Vector2((_random_01(seed, site_x, site_z, 3) - 0.5) * spacing * 0.24,
		(_random_01(seed, site_x, site_z, 7) - 0.5) * spacing * 0.24)


func _group_offset(seed: int, site_x: int, site_z: int, member: int,
		spacing: float, group_count: int) -> Vector2:
	if group_count <= 1:
		return Vector2.ZERO
	var angle := TAU * float(member) / float(group_count) \
		+ _random_01(seed, site_x, site_z, 101) * 0.35
	var radius := minf(0.34, spacing * 0.20) * (0.45 + _random_01(seed, site_x, site_z, 127 + member) * 0.55)
	return Vector2(cos(angle), sin(angle)) * radius


func _random_01(seed: int, site_x: int, site_z: int, salt: int) -> float:
	var value := int(posmod(seed + (site_x + 10000000) * 104729 \
		+ (site_z + 10000000) * 130363 + salt * 15485863, 2147483647))
	value = int(posmod(value * 48271, 2147483647))
	value = int(posmod(value * 48271, 2147483647))
	return float(value) / 2147483647.0


func _site_id(stroke_id: String, site_x: int, site_z: int) -> String:
	return "%s:%d:%d" % [stroke_id, site_x, site_z]


func _placement_id(stroke_id: String, site_x: int, site_z: int, member: int) -> String:
	var source := "%s|%d|%d|%d" % [stroke_id, site_x, site_z, member]
	var bytes := source.to_utf8_buffer()
	var parts: PackedStringArray = []
	for salt in range(4):
		var value := 2166136261 + salt * 16777619
		for byte_value: int in bytes:
			value = int((value ^ byte_value) * 16777619) & 0xffffffff
		parts.append("%08x" % value)
	var hex := "".join(parts)
	hex = hex.substr(0, 12) + "5" + hex.substr(13, 3) + "8" + hex.substr(17)
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4),
		hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]


func _world_position(cell: Vector2i, record: Dictionary) -> Vector3:
	var values: Variant = record.get("position_m", [])
	if not values is Array or values.size() != 3:
		return Vector3(INF, INF, INF)
	return WorldFormatScript.world_for_position(cell,
		Vector3(float(values[0]), float(values[1]), float(values[2])))


func _occupied_key(position: Vector2, spacing: float) -> Vector2i:
	return Vector2i(floori(position.x / spacing), floori(position.y / spacing))


func _add_occupied(occupied: Dictionary, position: Vector2, spacing: float) -> void:
	var key := _occupied_key(position, spacing)
	var points: Array = occupied.get(key, [])
	points.append(position)
	occupied[key] = points


func _is_near_occupied(
	occupied: Dictionary,
	position: Vector2,
	distance: float,
	spacing: float
) -> bool:
	var range_cells := ceili(distance / spacing)
	var center := _occupied_key(position, spacing)
	for offset_z in range(-range_cells, range_cells + 1):
		for offset_x in range(-range_cells, range_cells + 1):
			var points: Array = occupied.get(center + Vector2i(offset_x, offset_z), [])
			for existing: Variant in points:
				if existing is Vector2 \
						and (existing as Vector2).distance_to(position) < distance:
					return true
	return false


func _reads_excluding_changed(
	reads: Array[Vector2i],
	changed_cells: Array
) -> Array[Vector2i]:
	var changed: Dictionary = {}
	for value: Variant in changed_cells:
		if value is Vector2i:
			changed[value] = true
	var result: Array[Vector2i] = []
	for cell: Vector2i in reads:
		if not changed.has(cell) and not result.has(cell):
			result.append(cell)
	return result


func _cell_intersects_bounds(cell: Vector2i, bounds: AABB) -> bool:
	var cell_min := Vector3(float(cell.x) * WorldFormatScript.CELL_SIZE_M, bounds.position.y,
		float(cell.y) * WorldFormatScript.CELL_SIZE_M)
	var cell_bounds := AABB(cell_min, Vector3(WorldFormatScript.CELL_SIZE_M,
		bounds.size.y, WorldFormatScript.CELL_SIZE_M))
	return cell_bounds.intersects(bounds)


func _fail(code: StringName, detail: String) -> WorldAuthoringEdits.PatchPlan:
	_last_build_code = code
	_last_build_detail = detail
	return null
