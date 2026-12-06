extends MeshInstance3D
class_name RiverRuntimeSurface3D

const RIVER_SECTION_SCRIPT: Script = preload("res://features/water/river/river_section_3d.gd")
const WaterSurfaceMeshBuilder := preload("res://features/water/scripts/water_surface_mesh_builder.gd")
const INVALID_TERRAIN_HEIGHT: float = 1.0e20
const JOIN_SURFACE_BLEND_DISTANCE: float = 0.85
const JOIN_CURRENT_BLEND_DISTANCE: float = 1.35
const BANK_CURRENT_BLEND_DISTANCE: float = 0.62
const EXIT_CURRENT_BLEND_DISTANCE: float = 1.2
const JOIN_CONNECTOR_LENGTH: float = 2.1
const POINT_EPSILON: float = 0.0001

var _placement: Node3D
var _water_body: Node3D
var _base_outline: PackedVector2Array = PackedVector2Array()
var _river_only: bool = false
var _fallback_depth: float = 1.2
var _triangles: Array[Dictionary] = []
var _mesh_triangles: Array[Dictionary] = []
var _river_outline_local: PackedVector2Array = PackedVector2Array()
var _river_outline_world_xz: PackedVector2Array = PackedVector2Array()
var _waterfalls: Array[Node] = []
var _waterfall_gap_bounds: Array[Rect2] = []


## Rebuilds the visible strip and query triangles from the designer's sampled path.
## Hybrid mode clips the strip against the flat body and eases the join to its
## waterline. River-only mode uses the complete authored path with no connector.
func rebuild(placement: Node3D, water_body: Node3D, flat_outline: PackedVector2Array,
		fallback_depth: float, vertex_wave_amplitude: float = 0.0, river_only: bool = false) -> void:
	_placement = placement
	_water_body = water_body
	_river_only = river_only
	_base_outline = PackedVector2Array() if _river_only else flat_outline.duplicate()
	_fallback_depth = maxf(fallback_depth, 0.0)
	_triangles.clear()
	_mesh_triangles.clear()
	_river_outline_local.clear()
	_river_outline_world_xz.clear()
	_waterfalls.clear()
	_waterfall_gap_bounds.clear()
	mesh = null
	visible = false
	var wave_amplitude := maxf(vertex_wave_amplitude, 0.0)
	var enable_vertex_waves := wave_amplitude > 0.0
	extra_cull_margin = wave_amplitude + 0.01 if enable_vertex_waves else 0.0

	if not is_instance_valid(_placement) or not is_instance_valid(_water_body):
		return
	if not _placement.has_method("get_sections") or not _placement.has_method("get_bank_positions"):
		return

	var sections := _get_sections()
	if sections.size() < 2:
		return
	_waterfalls = _collect_valid_waterfalls()
	for waterfall in _waterfalls:
		var bounds := Rect2()
		if waterfall.has_method("get_projected_gap_outline"):
			var outline: PackedVector2Array = waterfall.call("get_projected_gap_outline")
			if outline.size() >= 3:
				bounds = Rect2(outline[0], Vector2.ZERO)
				for point in outline:
					bounds = bounds.expand(point)
				bounds = bounds.grow(POINT_EPSILON * 2.0)
		_waterfall_gap_bounds.append(bounds)

	var left_banks: Array[Vector3] = []
	var right_banks: Array[Vector3] = []
	var centers: Array[Vector3] = []
	for index in sections.size():
		var sides: Array = _placement.call("get_bank_positions", index)
		if sides.size() < 2:
			return
		var left: Vector3 = sides[0]
		var right: Vector3 = sides[1]
		left_banks.append(left)
		right_banks.append(right)
		centers.append(sections[index].global_position)
	var connector_left := left_banks[0]
	var connector_right := right_banks[0]
	var connector_valid := false
	var first_tangent := Vector2(centers[1].x - centers[0].x, centers[1].z - centers[0].z)
	if not _river_only and first_tangent.length_squared() > POINT_EPSILON * POINT_EPSILON:
		first_tangent = first_tangent.normalized()
		connector_left = left_banks[0] - Vector3(first_tangent.x * JOIN_CONNECTOR_LENGTH, 0.0, first_tangent.y * JOIN_CONNECTOR_LENGTH)
		connector_right = right_banks[0] - Vector3(first_tangent.x * JOIN_CONNECTOR_LENGTH, 0.0, first_tangent.y * JOIN_CONNECTOR_LENGTH)
		connector_left.y = float(_water_body.call("get_surface_height"))
		connector_right.y = connector_left.y
		connector_valid = true
	if connector_valid:
		_append_outline_point(connector_left)
	for left in left_banks:
		_append_outline_point(left)
	for index in range(right_banks.size() - 1, -1, -1):
		var right := right_banks[index]
		_append_outline_point(right)
	if connector_valid:
		_append_outline_point(connector_right)

	var station_currents := _station_currents(sections, centers)
	var entry_distances := _distances_from_entry(centers, sections)
	var exit_distances := _distances_to_exit(centers, sections)
	var surface: SurfaceTool = null
	if not enable_vertex_waves:
		surface = SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if connector_valid:
		var connector_exit_distance := exit_distances[0] + JOIN_CONNECTOR_LENGTH
		var connector_current := Vector3.ZERO
		var connector_left_source := _make_source_vertex(connector_left, sections[0], connector_current, entry_distances[0], connector_exit_distance)
		var connector_right_source := _make_source_vertex(connector_right, sections[0], connector_current, entry_distances[0], connector_exit_distance)
		var join_left_source := _make_source_vertex(left_banks[0], sections[0], station_currents[0], entry_distances[0], exit_distances[0])
		var join_right_source := _make_source_vertex(right_banks[0], sections[0], station_currents[0], entry_distances[0], exit_distances[0])
		_append_clipped_triangle(surface, [connector_left_source, connector_right_source, join_left_source])
		_append_clipped_triangle(surface, [connector_right_source, join_right_source, join_left_source])
	for index in sections.size() - 1:
		if _has_waterfall_between(sections[index], sections[index + 1]):
			continue
		var start_left := _make_source_vertex(left_banks[index], sections[index], station_currents[index], entry_distances[index], exit_distances[index])
		var start_right := _make_source_vertex(right_banks[index], sections[index], station_currents[index], entry_distances[index], exit_distances[index])
		var end_left := _make_source_vertex(left_banks[index + 1], sections[index + 1], station_currents[index + 1], entry_distances[index + 1], exit_distances[index + 1])
		var end_right := _make_source_vertex(right_banks[index + 1], sections[index + 1], station_currents[index + 1], entry_distances[index + 1], exit_distances[index + 1])
		_append_clipped_triangle(surface, [start_left, start_right, end_left])
		_append_clipped_triangle(surface, [start_right, end_right, end_left])
	var rebuilt: ArrayMesh
	if enable_vertex_waves:
		rebuilt = WaterSurfaceMeshBuilder.build(_mesh_triangles, _water_body.global_transform.basis,
			Callable(self, "_surface_vertex_wave_weight"))
	else:
		rebuilt = surface.commit() as ArrayMesh
	if rebuilt == null or rebuilt.get_surface_count() == 0:
		return
	mesh = rebuilt
	visible = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func has_water_volume() -> bool:
	return not _triangles.is_empty()


func contains_horizontal(world_point: Vector3) -> bool:
	return _triangle_at(world_point).size() > 0


## Returns NaN outside this runtime strip; WaterBody3D owns the flat fallback.
func get_surface_height_at(world_point: Vector3) -> float:
	var sample := _triangle_at(world_point)
	if sample.is_empty():
		return NAN
	var local_position: Vector3 = sample["local_position"]
	return _water_body.to_global(local_position).y


## Returns the terrain-derived local water depth or the legacy body depth when
## the Terrain3D data API has no sample for one or more generated vertices.
func get_max_depth_at(world_point: Vector3) -> float:
	var sample := _triangle_at(world_point)
	if sample.is_empty():
		return 0.0
	var local_position: Vector3 = sample["local_position"]
	var world_position: Vector3 = _water_body.to_global(local_position)
	return _sample_depth(world_position, world_position.y, float(sample["bed_offset"]))


## Current is world-space horizontal velocity. Entry, bank and downstream edge
## weights approach zero smoothly so swimming out of the reach has no impulse.
func get_current_at(world_point: Vector3) -> Vector3:
	var sample := _triangle_at(world_point)
	if sample.is_empty():
		return Vector3.ZERO
	var local_position: Vector3 = sample["local_position"]
	var point_xz := Vector2(local_position.x, local_position.z)
	var current: Vector3 = sample["current"]
	var entry_weight := smoothstep(0.0, JOIN_CURRENT_BLEND_DISTANCE, float(sample["entry_distance"]))
	if not _river_only:
		entry_weight = smoothstep(0.0, JOIN_CURRENT_BLEND_DISTANCE, _distance_to_outline(point_xz, _base_outline))
	var bank_weight := smoothstep(0.0, BANK_CURRENT_BLEND_DISTANCE, _distance_to_outline(point_xz, _river_outline_local))
	var exit_weight := smoothstep(0.0, EXIT_CURRENT_BLEND_DISTANCE, float(sample["exit_distance"]))
	return current * entry_weight * bank_weight * exit_weight


func get_surface_normal_at(world_point: Vector3) -> Vector3:
	var sample := _triangle_at(world_point)
	if sample.is_empty():
		return Vector3.UP
	var normal: Vector3 = sample["normal"]
	return normal if normal.y >= 0.0 else -normal


func get_outline_world_xz() -> PackedVector2Array:
	return _river_outline_world_xz.duplicate()


## Returns the authored query triangles as world-space vertex triplets.
## The array is [a, b, c, a, b, c, ...] in the same order used for water queries.
func get_river_surface_triangles_world() -> PackedVector3Array:
	var result := PackedVector3Array()
	if not is_instance_valid(_water_body):
		return result
	for triangle in _triangles:
		var a: Vector3 = triangle["a"]
		var b: Vector3 = triangle["b"]
		var c: Vector3 = triangle["c"]
		result.append(_water_body.to_global(a))
		result.append(_water_body.to_global(b))
		result.append(_water_body.to_global(c))
	return result


func _append_outline_point(world_position: Vector3) -> void:
	var local_position: Vector3 = _water_body.to_local(world_position)
	_river_outline_local.append(Vector2(local_position.x, local_position.z))
	_river_outline_world_xz.append(Vector2(world_position.x, world_position.z))


func _get_sections() -> Array[Node3D]:
	var result: Array[Node3D] = []
	var candidates: Array = _placement.call("get_sections")
	for candidate in candidates:
		if candidate is Node3D and candidate.get_script() == RIVER_SECTION_SCRIPT:
			result.append(candidate as Node3D)
	return result


func _collect_valid_waterfalls() -> Array[Node]:
	var result: Array[Node] = []
	if not is_instance_valid(_placement) or not _placement.has_method("has_waterfall_between"):
		return result
	for child in _placement.get_children():
		if not child.has_method("get_upstream_section") \
			or not child.has_method("get_downstream_section") \
			or not child.has_method("contains_projected_gap_xz"):
			continue
		var upstream: Variant = child.call("get_upstream_section")
		var downstream: Variant = child.call("get_downstream_section")
		if upstream is Node3D and downstream is Node3D \
			and bool(_placement.call("has_waterfall_between", upstream, downstream)):
			result.append(child)
	return result


func _has_waterfall_between(upstream: Node3D, downstream: Node3D) -> bool:
	return is_instance_valid(_placement) and _placement.has_method("has_waterfall_between") \
		and bool(_placement.call("has_waterfall_between", upstream, downstream))


## True when a valid saved fall occupies this world point's horizontal footprint.
## WaterBody3D uses this even in hybrid mode so its flat fallback cannot turn the
## cascade into an invisible swim volume.
func is_waterfall_gap_at(world_point: Vector3) -> bool:
	var point_xz := Vector2(world_point.x, world_point.z)
	for index in _waterfalls.size():
		var waterfall := _waterfalls[index]
		if not is_instance_valid(waterfall) or not waterfall.has_method("contains_projected_gap_xz"):
			continue
		if index >= _waterfall_gap_bounds.size() or not _waterfall_gap_bounds[index].has_point(point_xz):
			continue
		if bool(waterfall.call("contains_projected_gap_xz", world_point)):
			return true
	return false


func _station_currents(sections: Array[Node3D], centers: Array[Vector3]) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for index in sections.size():
		var before_index := index
		var after_index := index
		if index > 0 and not _has_waterfall_between(sections[index - 1], sections[index]):
			before_index = index - 1
		if index < sections.size() - 1 and not _has_waterfall_between(sections[index], sections[index + 1]):
			after_index = index + 1
		var before := centers[before_index]
		var after := centers[after_index]
		var tangent := Vector2(after.x - before.x, after.z - before.z)
		if tangent.length_squared() <= POINT_EPSILON * POINT_EPSILON:
			if after_index > index:
				var next := centers[after_index]
				tangent = Vector2(next.x - centers[index].x, next.z - centers[index].z)
			elif before_index < index:
				var previous := centers[before_index]
				tangent = Vector2(centers[index].x - previous.x, centers[index].z - previous.z)
		var speed := maxf(float(sections[index].get("speed")), 0.0)
		var direction := tangent.normalized() if tangent.length_squared() > POINT_EPSILON * POINT_EPSILON else Vector2.ZERO
		result.append(Vector3(direction.x * speed, 0.0, direction.y * speed))
	return result


func _distances_to_exit(centers: Array[Vector3], sections: Array[Node3D]) -> Array[float]:
	var result: Array[float] = []
	result.resize(centers.size())
	if centers.is_empty():
		return result
	result[centers.size() - 1] = 0.0
	for index in range(centers.size() - 2, -1, -1):
		if _has_waterfall_between(sections[index], sections[index + 1]):
			result[index] = 0.0
			continue
		var current := centers[index]
		var next := centers[index + 1]
		var segment_length := Vector2(next.x - current.x, next.z - current.z).length()
		result[index] = result[index + 1] + segment_length
	return result


func _distances_from_entry(centers: Array[Vector3], sections: Array[Node3D]) -> Array[float]:
	var result: Array[float] = []
	result.resize(centers.size())
	if centers.is_empty():
		return result
	result[0] = 0.0
	for index in range(1, centers.size()):
		if _has_waterfall_between(sections[index - 1], sections[index]):
			result[index] = 0.0
			continue
		var previous := centers[index - 1]
		var current := centers[index]
		var segment_length := Vector2(current.x - previous.x, current.z - previous.z).length()
		result[index] = result[index - 1] + segment_length
	return result


func _make_source_vertex(world_position: Vector3, section: Node3D, current: Vector3,
		entry_distance: float, exit_distance: float) -> Dictionary:
	return {
		"local": _water_body.to_local(world_position),
		"bed_offset": float(section.get("bed_offset")),
		"current": current,
		"entry_distance": entry_distance,
		"exit_distance": exit_distance,
	}


func _append_clipped_triangle(surface: SurfaceTool, source: Array[Dictionary]) -> void:
	var subject := PackedVector2Array()
	for vertex in source:
		var local: Vector3 = vertex["local"]
		subject.append(Vector2(local.x, local.z))
	var polygons: Array = [subject]
	if _base_outline.size() >= 3:
		polygons = Geometry2D.clip_polygons(subject, _base_outline)
	for polygon_variant in polygons:
		var polygon: PackedVector2Array = polygon_variant
		if polygon.size() < 3:
			continue
		var indices := Geometry2D.triangulate_polygon(polygon)
		for index in range(0, indices.size(), 3):
			var a := _make_clipped_vertex(polygon[indices[index]], source)
			var b := _make_clipped_vertex(polygon[indices[index + 1]], source)
			var c := _make_clipped_vertex(polygon[indices[index + 2]], source)
			var world_a: Vector3 = a["world"]
			var world_b: Vector3 = b["world"]
			var world_c: Vector3 = c["world"]
			var world_normal := (world_b - world_a).cross(world_c - world_a)
			if world_normal.length_squared() <= POINT_EPSILON * POINT_EPSILON:
				continue
			if world_normal.y > 0.0:
				var swap := b
				b = c
				c = swap
				world_normal = -world_normal
			var surface_normal := -world_normal.normalized()
			var local_normal: Vector3 = (_water_body.global_transform.basis.inverse() * surface_normal).normalized()
			var local_a: Vector3 = a["local"]
			var local_b: Vector3 = b["local"]
			var local_c: Vector3 = c["local"]
			if surface != null:
				for vertex in [a, b, c]:
					var local: Vector3 = vertex["local"]
					surface.set_normal(local_normal)
					surface.set_uv(Vector2(local.x, local.z))
					surface.add_vertex(local)
			else:
				_mesh_triangles.append({"a": local_a, "b": local_b, "c": local_c, "normal": local_normal})
			_triangles.append({
				"a": local_a,
				"b": local_b,
				"c": local_c,
				"bed_offset_a": float(a["bed_offset"]),
				"bed_offset_b": float(b["bed_offset"]),
				"bed_offset_c": float(c["bed_offset"]),
				"current_a": a["current"],
				"current_b": b["current"],
				"current_c": c["current"],
				"entry_a": float(a["entry_distance"]),
				"entry_b": float(b["entry_distance"]),
				"entry_c": float(c["entry_distance"]),
				"exit_a": float(a["exit_distance"]),
				"exit_b": float(b["exit_distance"]),
				"exit_c": float(c["exit_distance"]),
				"normal": surface_normal,
			})


func _surface_vertex_wave_weight(local_position: Vector3) -> float:
	var point := Vector2(local_position.x, local_position.z)
	var join_weight := smoothstep(0.0, WaterSurfaceMeshBuilder.WAVE_EDGE_TAPER_DISTANCE,
		_distance_to_outline(point, _base_outline))
	var bank_weight := smoothstep(0.0, WaterSurfaceMeshBuilder.WAVE_EDGE_TAPER_DISTANCE,
		_distance_to_outline(point, _river_outline_local))
	return minf(join_weight, bank_weight)


func _make_clipped_vertex(point: Vector2, source: Array[Dictionary]) -> Dictionary:
	var a: Vector3 = source[0]["local"]
	var b: Vector3 = source[1]["local"]
	var c: Vector3 = source[2]["local"]
	var weights := _barycentric(point, Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z))
	var original_local_y := a.y * weights.x + b.y * weights.y + c.y * weights.z
	var flat_world_y := _water_body.to_global(Vector3(point.x, 0.0, point.y)).y
	var original_world_y := _water_body.to_global(Vector3(point.x, original_local_y, point.y)).y
	var seam_weight := 1.0
	if _base_outline.size() >= 3:
		seam_weight = smoothstep(0.0, JOIN_SURFACE_BLEND_DISTANCE, _distance_to_outline(point, _base_outline))
		if Geometry2D.is_point_in_polygon(point, _base_outline):
			seam_weight = 0.0
	var world_y := lerpf(flat_world_y, original_world_y, seam_weight)
	var local_y_per_world_y := _water_body.global_transform.basis.y.y
	var local_y := original_local_y
	if absf(local_y_per_world_y) > POINT_EPSILON:
		local_y = (world_y - flat_world_y) / local_y_per_world_y
	var local_position := Vector3(point.x, local_y, point.y)
	var world_position: Vector3 = _water_body.to_global(local_position)
	var bed_offset := _interpolate_float(source, "bed_offset", weights)
	return {
		"local": local_position,
		"world": world_position,
		"bed_offset": bed_offset,
		"current": _interpolate_vector3(source, "current", weights),
		"entry_distance": _interpolate_float(source, "entry_distance", weights),
		"exit_distance": _interpolate_float(source, "exit_distance", weights),
	}


func _sample_depth(world_position: Vector3, water_y: float, bed_offset: float) -> float:
	if is_instance_valid(_placement):
		var terrain_path: NodePath = _placement.get("terrain_path")
		var terrain := _placement.get_node_or_null(terrain_path) as Node3D if not terrain_path.is_empty() else null
		if terrain != null:
			var data: Object = terrain.get("data")
			if data != null and is_instance_valid(data) and data.has_method("get_surface_height"):
				var sample_point := Vector3(world_position.x, 0.0, world_position.z)
				var terrain_y := float(data.call("get_surface_height", sample_point))
				if not is_nan(terrain_y) and not is_inf(terrain_y) and absf(terrain_y) < INVALID_TERRAIN_HEIGHT:
					return maxf(water_y - terrain_y - bed_offset, 0.0)
	return _fallback_depth


func _triangle_at(world_point: Vector3) -> Dictionary:
	if not is_instance_valid(_water_body):
		return {}
	if is_waterfall_gap_at(world_point):
		return {}
	var local_point: Vector3 = _water_body.to_local(world_point)
	var point := Vector2(local_point.x, local_point.z)
	for triangle in _triangles:
		var a: Vector3 = triangle["a"]
		var b: Vector3 = triangle["b"]
		var c: Vector3 = triangle["c"]
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var c2 := Vector2(c.x, c.z)
		if absf(_cross(b2 - a2, c2 - a2)) <= POINT_EPSILON:
			continue
		var weights := _barycentric(point, a2, b2, c2)
		if weights.x < -POINT_EPSILON or weights.y < -POINT_EPSILON or weights.z < -POINT_EPSILON \
			or weights.x > 1.0 + POINT_EPSILON or weights.y > 1.0 + POINT_EPSILON or weights.z > 1.0 + POINT_EPSILON:
			continue
		var surface_local_y := a.y * weights.x + b.y * weights.y + c.y * weights.z
		var bed_offset := float(triangle["bed_offset_a"]) * weights.x + float(triangle["bed_offset_b"]) * weights.y + float(triangle["bed_offset_c"]) * weights.z
		var current_a: Vector3 = triangle["current_a"]
		var current_b: Vector3 = triangle["current_b"]
		var current_c: Vector3 = triangle["current_c"]
		var current := current_a * weights.x + current_b * weights.y + current_c * weights.z
		var entry_distance := float(triangle["entry_a"]) * weights.x + float(triangle["entry_b"]) * weights.y + float(triangle["entry_c"]) * weights.z
		return {
			"local_position": Vector3(local_point.x, surface_local_y, local_point.z),
			"bed_offset": bed_offset,
			"current": current,
			"entry_distance": entry_distance,
			"exit_distance": float(triangle["exit_a"]) * weights.x + float(triangle["exit_b"]) * weights.y + float(triangle["exit_c"]) * weights.z,
			"normal": triangle["normal"],
		}
	return {}


func _barycentric(point: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var ab := b - a
	var ac := c - a
	var denominator := _cross(ab, ac)
	if absf(denominator) <= POINT_EPSILON:
		return Vector3(1.0, 0.0, 0.0)
	var weight_b := _cross(point - a, ac) / denominator
	var weight_c := _cross(ab, point - a) / denominator
	return Vector3(1.0 - weight_b - weight_c, weight_b, weight_c)


func _interpolate_float(source: Array[Dictionary], key: StringName, weights: Vector3) -> float:
	return float(source[0][key]) * weights.x + float(source[1][key]) * weights.y + float(source[2][key]) * weights.z


func _interpolate_vector3(source: Array[Dictionary], key: StringName, weights: Vector3) -> Vector3:
	var a: Vector3 = source[0][key]
	var b: Vector3 = source[1][key]
	var c: Vector3 = source[2][key]
	return a * weights.x + b * weights.y + c * weights.z


func _distance_to_outline(point: Vector2, polygon: PackedVector2Array) -> float:
	if polygon.size() < 2:
		return 0.0
	var minimum_distance := INF
	for index in polygon.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, polygon[index], polygon[(index + 1) % polygon.size()])
		minimum_distance = minf(minimum_distance, closest.distance_to(point))
	return minimum_distance


func _cross(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x
