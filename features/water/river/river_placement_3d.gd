@tool
@icon("res://features/water/editor/water.svg")
extends Node3D
class_name RiverPlacement3D

const PREVIEW_NODE_NAME: StringName = &"RiverPreview"
const HEIGHT_INVALID_LIMIT: float = 1.0e20
const POSITION_EPSILON: float = 0.01

## Path to the Terrain3D node used for fitting and diagnostics.
@export var terrain_path: NodePath:
	set(value):
		terrain_path = value
		notify_path_changed()

## Water depth above the authored bed offset when **Refit to Terrain** is used.
## Refit changes the section's saved world Y only when explicitly requested.
@export_range(0.01, 10.0, 0.01, "or_greater") var terrain_fit_water_depth: float = 0.32:
	set(value):
		terrain_fit_water_depth = maxf(value, 0.01)
		notify_path_changed()

@export_range(0.01, 5.0, 0.01, "or_greater") var minimum_water_depth: float = 0.16:
	set(value):
		minimum_water_depth = maxf(value, 0.01)
		notify_path_changed()

@export_range(0.0, 2.0, 0.01, "or_greater") var bank_clearance: float = 0.04:
	set(value):
		bank_clearance = maxf(value, 0.0)
		notify_path_changed()

@export_range(0.5, 50.0, 0.5, "or_greater") var maximum_point_gap: float = 8.0:
	set(value):
		maximum_point_gap = maxf(value, 0.5)
		notify_path_changed()

var _preview: MeshInstance3D
var _preview_material: StandardMaterial3D
var _preview_is_dirty: bool = true
var _last_preview_signature: String = ""
var _connected_terrain_data: Object
var _connected_terrain_signals: PackedStringArray = PackedStringArray()


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		set_process(true)


func _ready() -> void:
	if not Engine.is_editor_hint():
		set_process(false)
		return
	_ensure_preview()
	_connect_terrain_data()
	_preview_is_dirty = true
	_refresh_editor_preview()
	set_process(true)


func _exit_tree() -> void:
	_disconnect_terrain_data()


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return
	_connect_terrain_data()
	var signature := _make_preview_signature()
	if _preview_is_dirty or signature != _last_preview_signature:
		_refresh_editor_preview(signature)


## Marks path data dirty after an editor operation such as a handle move.
func notify_path_changed() -> void:
	_preview_is_dirty = true
	if Engine.is_editor_hint() and is_inside_tree():
		_refresh_editor_preview()


## Returns the ordered RiverSection3D children.
func get_sections() -> Array[RiverSection3D]:
	var result: Array[RiverSection3D] = []
	for child in get_children():
		if child is RiverSection3D:
			result.append(child as RiverSection3D)
	return result


## Returns the ordered section centers in world space. Each center's Y is its waterline.
func get_section_points() -> PackedVector3Array:
	var result := PackedVector3Array()
	for section in get_sections():
		result.append(section.global_position)
	return result


## Returns world-space left and right waterline edges for a section index.
## Left is defined while facing downstream along increasing child order.
func get_bank_positions(index: int) -> Array[Vector3]:
	var sections := get_sections()
	if index < 0 or index >= sections.size():
		return []
	return _bank_positions(sections, index)


## Computes a section waterline from Terrain3D without changing any saved data.
## Returns NaN when the terrain sample is missing or lies in a hole.
func get_fitted_waterline(world_position: Vector3, bed_offset: float = 0.0) -> float:
	var terrain := _get_terrain()
	var sample := _sample_terrain(terrain, world_position)
	if not bool(sample.get("valid", false)):
		return NAN
	return float(sample["height"]) + bed_offset + terrain_fit_water_depth


## Inserts an existing section at the requested point index without changing its data.
## This keeps a detached node available to the editor's undo stack.
func insert_section(index: int, section: RiverSection3D) -> RiverSection3D:
	if not is_instance_valid(section):
		return null
	if section.get_parent() != null:
		section.get_parent().remove_child(section)
	add_child(section, true)
	var final_index := clampi(index, 0, get_sections().size() - 1)
	move_child(section, final_index)
	if owner != null:
		section.owner = owner
	notify_path_changed()
	return section


## Returns the section's order, or -1 when it is not a direct section child.
func get_section_index(section: RiverSection3D) -> int:
	var sections := get_sections()
	return sections.find(section)


## Returns true when any saved waterfall references these endpoints, even when
## it is currently invalid. The editor uses this to prevent duplicate records.
func has_waterfall_record_between(upstream: RiverSection3D, downstream: RiverSection3D) -> bool:
	if not is_instance_valid(upstream) or not is_instance_valid(downstream):
		return false
	for child in get_children():
		if not child.has_method("get_upstream_section") \
			or not child.has_method("get_downstream_section"):
			continue
		if child.call("get_upstream_section") == upstream \
			and child.call("get_downstream_section") == downstream:
			return true
	return false


## Returns true when a valid saved waterfall bridges adjacent sections.
## Preview and runtime use this to omit only a playable, ordered river segment.
func has_waterfall_between(upstream: RiverSection3D, downstream: RiverSection3D) -> bool:
	if not is_instance_valid(upstream) or not is_instance_valid(downstream):
		return false
	var upstream_index := get_section_index(upstream)
	if upstream_index < 0 or get_section_index(downstream) != upstream_index + 1:
		return false
	for child in get_children():
		if not child.has_method("is_valid_drop") \
			or not child.has_method("get_upstream_section") \
			or not child.has_method("get_downstream_section"):
			continue
		if child.call("get_upstream_section") != upstream \
			or child.call("get_downstream_section") != downstream:
			continue
		if bool(child.call("is_valid_drop")):
			return true
	return false


## Detaches a section without freeing it, for undoable editor removal.
func remove_section(section: RiverSection3D) -> RiverSection3D:
	if not is_instance_valid(section) or section.get_parent() != self:
		return null
	section.owner = null
	remove_child(section)
	notify_path_changed()
	return section


## Explicitly fits waterlines to Terrain3D. Invalid or missing samples are skipped.
## Returns counts and messages so the editor can wrap the operation in undo/redo.
func refit_to_terrain() -> Dictionary:
	var report: Dictionary = {"fitted": 0, "skipped": 0, "messages": PackedStringArray()}
	var terrain := _get_terrain()
	if terrain == null:
		report["skipped"] = get_sections().size()
		report["messages"].append("ERROR: Choose a valid Terrain3D node before fitting.")
		return report
	for section in get_sections():
		var sample := _sample_terrain(terrain, section.global_position)
		if not bool(sample.get("valid", false)):
			report["skipped"] += 1
			report["messages"].append("ERROR: %s was not fitted: %s." % [section.name, sample.get("reason", "terrain height unavailable")])
			continue
		var fitted_position := section.global_position
		fitted_position.y = float(sample["height"]) + section.bed_offset + terrain_fit_water_depth
		section.global_position = fitted_position
		report["fitted"] += 1
	if int(report["fitted"]) > 0:
		report["messages"].append("OK: Fitted %d section(s) to Terrain3D." % int(report["fitted"]))
	notify_path_changed()
	return report


## Returns current terrain and river-bank errors and warnings.
func get_diagnostics() -> PackedStringArray:
	var diagnostics := PackedStringArray()
	var sections := get_sections()
	var terrain := _get_terrain()
	if sections.size() < 2:
		diagnostics.append("ERROR: Add at least two river sections.")
	if terrain == null:
		diagnostics.append("ERROR: Terrain Path must reference a Terrain3D node.")
	_append_waterfall_diagnostics(diagnostics)
	if sections.size() < 2:
		return diagnostics

	var left_bank: Array[Vector2] = []
	var right_bank: Array[Vector2] = []
	for index in sections.size():
		var section := sections[index]
		var point := section.global_position
		var sides := get_bank_positions(index)
		left_bank.append(Vector2(sides[0].x, sides[0].z))
		right_bank.append(Vector2(sides[1].x, sides[1].z))
		if section.left_width <= 0.01 or section.right_width <= 0.01:
			diagnostics.append("ERROR: %s has a zero or invalid bank width." % section.name)
		if index > 0:
			var previous := sections[index - 1].global_position
			var segment_length := Vector2(point.x - previous.x, point.z - previous.z).length()
			if segment_length <= POSITION_EPSILON:
				diagnostics.append("ERROR: %s overlaps the previous section; the river path is broken here." % section.name)
			elif segment_length > maximum_point_gap:
				diagnostics.append("WARNING: The gap before %s is %.1f m; add a section to keep the river fit continuous." % [section.name, segment_length])

		if terrain == null:
			continue
		var center_sample := _sample_terrain(terrain, point)
		if not bool(center_sample.get("valid", false)):
			diagnostics.append("ERROR: %s has no terrain floor sample (%s)." % [section.name, center_sample.get("reason", "missing height")])
			continue
		var bed_height := float(center_sample["height"]) + section.bed_offset
		var water_depth := point.y - bed_height
		if water_depth <= 0.0:
			diagnostics.append("ERROR: %s waterline is %.2f m below its river bed." % [section.name, absf(water_depth)])
		elif water_depth < minimum_water_depth:
			diagnostics.append("WARNING: %s has only %.2f m of water depth." % [section.name, water_depth])

		for bank_sample in [
			{"position": sides[0], "label": "left"},
			{"position": sides[1], "label": "right"},
		]:
			var bank_position: Vector3 = bank_sample["position"]
			var bank_height := _sample_terrain(terrain, bank_position)
			if not bool(bank_height.get("valid", false)):
				diagnostics.append("WARNING: %s %s bank has no terrain sample (%s)." % [section.name, bank_sample["label"], bank_height.get("reason", "missing height")])
			elif float(bank_height["height"]) < point.y + bank_clearance:
				diagnostics.append("WARNING: %s waterline spills past the %s bank." % [section.name, bank_sample["label"]])

	if _banks_cross(left_bank, right_bank):
		diagnostics.append("ERROR: River banks cross; reduce widths or move the sections.")
	if diagnostics.is_empty():
		diagnostics.append("OK: Terrain samples and river banks are clear.")
	return _unique_messages(diagnostics)


func _append_waterfall_diagnostics(diagnostics: PackedStringArray) -> void:
	var waterfalls: Array[Node] = []
	_collect_waterfall_candidates(self, waterfalls)
	for waterfall in waterfalls:
		if waterfall.get_parent() != self:
			diagnostics.append("ERROR: %s waterfall must be a direct child of RiverPlacement3D." % waterfall.name)
			continue
		var problem := _waterfall_validation_problem(waterfall)
		if not problem.is_empty():
			diagnostics.append("ERROR: %s waterfall %s." % [waterfall.name, problem])


func _collect_waterfall_candidates(parent_node: Node, results: Array[Node]) -> void:
	for child in parent_node.get_children():
		if _is_waterfall_candidate(child):
			results.append(child)
		else:
			_collect_waterfall_candidates(child, results)


func _waterfall_validation_problem(waterfall: Node) -> String:
	if not waterfall.has_method("is_valid_drop") \
		or not waterfall.has_method("get_upstream_section") \
		or not waterfall.has_method("get_downstream_section"):
		return "is missing its RiverWaterfall3D validation script"
	if bool(waterfall.call("is_valid_drop")):
		var upstream: Variant = waterfall.call("get_upstream_section")
		var downstream: Variant = waterfall.call("get_downstream_section")
		if not upstream is RiverSection3D or not downstream is RiverSection3D:
			return "does not resolve both river sections"
		var upstream_index := get_section_index(upstream as RiverSection3D)
		if upstream_index < 0 or get_section_index(downstream as RiverSection3D) != upstream_index + 1:
			return "does not target adjacent sections in downstream order"
		return ""
	if waterfall.has_method("get_drop_validation_error"):
		var detail := str(waterfall.call("get_drop_validation_error"))
		if not detail.is_empty():
			return detail.trim_suffix(".")
	return "is invalid or orphaned; it needs adjacent ordered sections and a separated drop"


func _is_waterfall_candidate(node: Node) -> bool:
	return node.has_method("is_valid_drop") or node.has_method("get_upstream_section") \
		or node.has_method("get_downstream_section") or node.has_method("contains_projected_gap_xz")


func _ensure_preview() -> void:
	if is_instance_valid(_preview):
		return
	_preview = get_node_or_null(^"RiverPreview") as MeshInstance3D
	if not is_instance_valid(_preview):
		_preview = MeshInstance3D.new()
		_preview.name = PREVIEW_NODE_NAME
		_preview.top_level = true
		_preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_preview)
		# Keep the editable path but never pack the generated preview surface.
		_preview.owner = null
	_preview.global_transform = Transform3D.IDENTITY
	if _preview_material == null:
		_preview_material = StandardMaterial3D.new()
		_preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_preview_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_preview_material.vertex_color_use_as_albedo = true
		_preview_material.albedo_color = Color.WHITE
		_preview_material.render_priority = 1
	_preview.material_override = _preview_material


func _refresh_editor_preview(signature: String = "") -> void:
	if not Engine.is_editor_hint():
		return
	_ensure_preview()
	if signature.is_empty():
		signature = _make_preview_signature()
	_last_preview_signature = signature
	_preview_is_dirty = false
	var sections := get_sections()
	if sections.size() < 2:
		_preview.mesh = null
		return
	var mesh := _build_preview_mesh(sections)
	_preview.mesh = mesh
	var diagnostics := get_diagnostics()
	_preview_material.albedo_color = _preview_color(diagnostics)


func _build_preview_mesh(sections: Array[RiverSection3D]) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water_color := Color(0.32, 0.78, 0.94, 0.66)
	for index in sections.size() - 1:
		if has_waterfall_between(sections[index], sections[index + 1]):
			continue
		var current_sides := _bank_positions(sections, index)
		var next_sides := _bank_positions(sections, index + 1)
		var current_left: Vector3 = current_sides[0] + Vector3.UP * 0.025
		var current_right: Vector3 = current_sides[1] + Vector3.UP * 0.025
		var next_left: Vector3 = next_sides[0] + Vector3.UP * 0.025
		var next_right: Vector3 = next_sides[1] + Vector3.UP * 0.025
		_add_triangle(surface, current_left, current_right, next_left, water_color)
		_add_triangle(surface, current_right, next_right, next_left, water_color)
		var flow_speed := (sections[index].speed + sections[index + 1].speed) * 0.5
		if flow_speed > 0.01:
			_add_flow_arrow(surface, sections[index].global_position, sections[index + 1].global_position)
	var mesh := surface.commit() as ArrayMesh
	if mesh != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, _preview_material)
	return mesh


func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	surface.set_color(color)
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)


func _add_flow_arrow(surface: SurfaceTool, start: Vector3, finish: Vector3) -> void:
	var direction := Vector2(finish.x - start.x, finish.z - start.z)
	var segment_length := direction.length()
	if segment_length <= POSITION_EPSILON:
		return
	direction /= segment_length
	var side := Vector2(-direction.y, direction.x)
	var center := (start + finish) * 0.5 + Vector3.UP * 0.055
	var size := minf(segment_length * 0.16, 0.34)
	var tip := center + Vector3(direction.x, 0.0, direction.y) * size
	var base := center - Vector3(direction.x, 0.0, direction.y) * size * 0.72
	var left := center + Vector3(side.x, 0.0, side.y) * size * 0.66
	var right := center - Vector3(side.x, 0.0, side.y) * size * 0.66
	_add_triangle(surface, tip, left, right, Color(0.94, 1.0, 1.0, 0.95))
	_add_triangle(surface, left, base, right, Color(0.94, 1.0, 1.0, 0.95))


func _bank_positions(sections: Array[RiverSection3D], index: int) -> Array[Vector3]:
	var point := sections[index].global_position
	var before := sections[maxi(index - 1, 0)].global_position
	var after := sections[mini(index + 1, sections.size() - 1)].global_position
	var tangent := Vector2(after.x - before.x, after.z - before.z)
	if tangent.length_squared() <= POSITION_EPSILON * POSITION_EPSILON:
		tangent = Vector2(after.x - point.x, after.z - point.z)
	if tangent.length_squared() <= POSITION_EPSILON * POSITION_EPSILON:
		tangent = Vector2(point.x - before.x, point.z - before.z)
	if tangent.length_squared() <= POSITION_EPSILON * POSITION_EPSILON:
		tangent = Vector2(0.0, -1.0)
	tangent = tangent.normalized()
	var left_normal := Vector2(tangent.y, -tangent.x)
	var left_width := sections[index].left_width
	var right_width := sections[index].right_width
	var left := point + Vector3(left_normal.x * left_width, 0.0, left_normal.y * left_width)
	var right := point - Vector3(left_normal.x * right_width, 0.0, left_normal.y * right_width)
	return [left, right]


func _banks_cross(left_bank: Array[Vector2], right_bank: Array[Vector2]) -> bool:
	if left_bank.size() < 2:
		return false
	var outline: Array[Vector2] = []
	outline.append_array(left_bank)
	for index in range(right_bank.size() - 1, -1, -1):
		outline.append(right_bank[index])
	for first_index in outline.size():
		var first_next := (first_index + 1) % outline.size()
		for second_index in range(first_index + 1, outline.size()):
			var second_next := (second_index + 1) % outline.size()
			if first_index == second_index or first_next == second_index or second_next == first_index:
				continue
			if _segments_intersect(outline[first_index], outline[first_next], outline[second_index], outline[second_next]):
				return true
	return false


func _segments_intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var ab_c := _cross_2d(b - a, c - a)
	var ab_d := _cross_2d(b - a, d - a)
	var cd_a := _cross_2d(d - c, a - c)
	var cd_b := _cross_2d(d - c, b - c)
	const epsilon := 0.0001
	if absf(ab_c) <= epsilon and _point_on_segment(c, a, b):
		return true
	if absf(ab_d) <= epsilon and _point_on_segment(d, a, b):
		return true
	if absf(cd_a) <= epsilon and _point_on_segment(a, c, d):
		return true
	if absf(cd_b) <= epsilon and _point_on_segment(b, c, d):
		return true
	return (ab_c > 0.0) != (ab_d > 0.0) and (cd_a > 0.0) != (cd_b > 0.0)


func _point_on_segment(point: Vector2, start: Vector2, finish: Vector2) -> bool:
	return point.x >= minf(start.x, finish.x) - POSITION_EPSILON \
		and point.x <= maxf(start.x, finish.x) + POSITION_EPSILON \
		and point.y >= minf(start.y, finish.y) - POSITION_EPSILON \
		and point.y <= maxf(start.y, finish.y) + POSITION_EPSILON


func _cross_2d(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x


func _sample_terrain(terrain: Node3D, world_position: Vector3) -> Dictionary:
	if terrain == null or not is_instance_valid(terrain):
		return {"valid": false, "reason": "missing terrain"}
	var data: Object = terrain.get("data")
	if data == null or not is_instance_valid(data):
		return {"valid": false, "reason": "Terrain3D data is unavailable"}
	if not data.has_method("has_regionp") or not bool(data.call("has_regionp", world_position)):
		return {"valid": false, "reason": "missing terrain region"}
	if data.has_method("get_control_hole") and bool(data.call("get_control_hole", world_position)):
		return {"valid": false, "reason": "terrain hole"}
	if not data.has_method("get_surface_height"):
		return {"valid": false, "reason": "Terrain3D has no surface-height API"}
	var height := float(data.call("get_surface_height", world_position))
	if is_nan(height) or is_inf(height) or absf(height) >= HEIGHT_INVALID_LIMIT:
		return {"valid": false, "reason": "terrain height unavailable"}
	return {"valid": true, "height": height}


func _get_terrain() -> Node3D:
	if terrain_path.is_empty():
		return null
	var terrain := get_node_or_null(terrain_path) as Node3D
	if terrain == null or terrain.get_class() != "Terrain3D":
		return null
	return terrain


func _connect_terrain_data() -> void:
	var terrain := _get_terrain()
	var data: Object = terrain.get("data") if terrain != null else null
	if data == _connected_terrain_data:
		return
	_disconnect_terrain_data()
	if data == null or not is_instance_valid(data) or not data.has_signal("maps_edited"):
		return
	for signal_name in [&"maps_edited", &"height_maps_changed", &"control_maps_changed", &"maps_changed", &"region_map_changed"]:
		if not data.has_signal(signal_name):
			continue
		var callback := _terrain_callback(signal_name)
		if not data.is_connected(signal_name, callback):
			data.connect(signal_name, callback)
		_connected_terrain_signals.append(signal_name)
	_connected_terrain_data = data


func _disconnect_terrain_data() -> void:
	if _connected_terrain_data != null and is_instance_valid(_connected_terrain_data):
		for signal_name in _connected_terrain_signals:
			var callback := _terrain_callback(signal_name)
			if _connected_terrain_data.has_signal(signal_name) and _connected_terrain_data.is_connected(signal_name, callback):
				_connected_terrain_data.disconnect(signal_name, callback)
	_connected_terrain_signals.clear()
	_connected_terrain_data = null


func _terrain_callback(signal_name: StringName) -> Callable:
	if signal_name == &"maps_edited":
		return Callable(self, "_on_terrain_maps_edited")
	return Callable(self, "_on_terrain_data_changed")


func _on_terrain_maps_edited(_edited_aabb: AABB) -> void:
	notify_path_changed()


func _on_terrain_data_changed() -> void:
	notify_path_changed()


func _make_preview_signature() -> String:
	var parts := PackedStringArray()
	parts.append(str(terrain_path))
	parts.append(str(terrain_fit_water_depth, ":", minimum_water_depth, ":", bank_clearance, ":", maximum_point_gap))
	var sections := get_sections()
	for section in sections:
		var position := section.global_position
		parts.append("%s:%s:%s:%s:%s:%s" % [section.name, position, section.left_width, section.right_width, section.bed_offset, section.speed])
	for child in get_children():
		if not _is_waterfall_candidate(child):
			continue
		parts.append("waterfall:%s:%s:%s:%s:%s" % [child.name, child.global_transform,
			_property_signature(child, &"upstream_path"), _property_signature(child, &"downstream_path"),
			_property_signature(child, &"width_scale")])
	return "|".join(parts)


func _property_signature(node: Node, property_name: StringName) -> String:
	for property in node.get_property_list():
		if StringName(property.get("name", "")) == property_name:
			return str(node.get(property_name))
	return ""


func _preview_color(diagnostics: PackedStringArray) -> Color:
	for message in diagnostics:
		if message.begins_with("ERROR:"):
			return Color(0.97, 0.32, 0.24, 0.76)
	for message in diagnostics:
		if message.begins_with("WARNING:"):
			return Color(1.0, 0.67, 0.2, 0.72)
	return Color(0.32, 0.78, 0.94, 0.68)


func _unique_messages(messages: PackedStringArray) -> PackedStringArray:
	var result := PackedStringArray()
	var seen: Dictionary = {}
	for message in messages:
		if seen.has(message):
			continue
		seen[message] = true
		result.append(message)
	return result
