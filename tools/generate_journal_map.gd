extends SceneTree

## Generates a small static map mesh from authored scene data.
##
##   godot --headless --path . --script res://tools/generate_journal_map.gd -- \
##     --scene res://levels/rooftop_gym/rooftop_parkour_gym.tscn
##
## Optional: --chunks res://path/to/chunk-index.json, --config path.json,
## and --output /tmp/map.res. By default it uses a sibling journal_map.json.

const TERRAIN_LOD := 1
const MAX_TOTAL_TRIANGLES := 125000
const MAX_TRIANGLES_PER_SURFACE := 12000
const ROOT_TRIANGLE_BUDGET := 16000
const DECK_TRIANGLE_BUDGET := 12000
const TOWER_TRIANGLE_BUDGET := 7000
const MEADOW_TRIANGLE_BUDGET := 3000
const CHUNK_TRIANGLE_BUDGET := 12000
const WATER_TRIANGLE_BUDGET := 6000
const DEFAULT_PALETTE := [Color("#66895d"), Color("#78996a"), Color("#8ca574"), Color("#a4ae7c")]
const WATER_COLOR := Color("#73b5b4")
const WATER_LIFT := 0.24
const ROOFTOP_DECK_COLOR := Color("#e6ddd5")
const RESOURCE_SCRIPT := preload("res://ui/menu/journal/level_map_geometry.gd")

var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()
var _triangles_added := 0
var _triangle_budget := MAX_TOTAL_TRIANGLES
var _bounds := Rect2()
var _has_bounds := false
var _source_scene := ""
var _landmarks: Array[Dictionary] = []
var _terrain_data: Object


func _initialize() -> void:
	call_deferred("_generate")


func _generate() -> void:
	var options := _parse_args(OS.get_cmdline_user_args())
	_source_scene = String(options.get("scene", ""))
	if _source_scene.is_empty():
		_fail("Usage: --scene res://path/to/level.tscn [--chunks res://path/to/index.json] [--output path.res]")
		return
	var scene := load(_source_scene) as PackedScene
	if scene == null:
		_fail("Could not load scene: " + _source_scene)
		return
	var level := scene.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED) as Node3D
	if level == null:
		_fail("Map generation requires a Node3D scene root: " + _source_scene)
		return

	var override_path := String(options.get("config", _default_config_path(_source_scene)))
	var overrides := _load_overrides(override_path)
	var chunk_data := _chunk_data(String(options.get("chunks", String(overrides.get("chunks_index", "")))))
	var chunk_roots: Array[Dictionary] = []
	var chunk_size := float(chunk_data.get("cell_size_m", 64.0))
	for chunk_entry: Dictionary in chunk_data.get("entries", []):
		var chunk_scene := load(String(chunk_entry.path)) as PackedScene
		if chunk_scene == null:
			push_warning("Skipping unreadable map chunk: " + String(chunk_entry.path))
			continue
		var chunk := chunk_scene.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED) as Node3D
		if chunk != null:
			var offset := Vector3(float(chunk_entry.cell.x) * chunk_size, 0.0, float(chunk_entry.cell.y) * chunk_size)
			chunk_roots.append({"root": chunk, "transform": Transform3D(chunk.transform.basis, offset), "cell": chunk_entry.cell})

	_triangle_budget = MAX_TOTAL_TRIANGLES
	_triangles_added = 0
	var terrain_count := await _append_terrain_meshes(level)
	var rooftop_tower := _prepare_rooftop_tower(level)
	_triangle_budget = ROOT_TRIANGLE_BUDGET
	_triangles_added = 0
	_append_authored_nodes(level, Transform3D.IDENTITY, true)
	_append_authored_pools(level)
	var rooftop_deck := level.get_node_or_null("RooftopDeck") as Node3D
	if rooftop_deck != null:
		_triangle_budget = DECK_TRIANGLE_BUDGET
		_triangles_added = 0
		_append_authored_nodes(rooftop_deck, _transform_to_level(rooftop_deck, level), true)
	# Build runtime equipment in isolation so the map includes the practice
	# lanes without starting the level, player, LAN session or world clock.
	var lab := level.get_node_or_null("MovementLab") as Node3D
	if lab != null:
		var lab_transform := _transform_to_level(lab, level)
		lab.owner = null
		lab.get_parent().remove_child(lab)
		root.add_child(lab)
		_triangle_budget = DECK_TRIANGLE_BUDGET
		_triangles_added = 0
		_append_authored_nodes(lab, lab_transform, true)
		lab.free()
	var raised_meadow := level.get_node_or_null("RaisedMeadow") as Node3D
	if raised_meadow != null:
		_triangle_budget = MEADOW_TRIANGLE_BUDGET
		_triangles_added = 0
		_append_authored_nodes(raised_meadow, _transform_to_level(raised_meadow, level), true)
	if rooftop_tower != null:
		_triangle_budget = TOWER_TRIANGLE_BUDGET
		_triangles_added = 0
		_append_authored_nodes(rooftop_tower, _transform_to_level(rooftop_tower, level), true)
	for chunk_info: Dictionary in chunk_roots:
		_triangle_budget = CHUNK_TRIANGLE_BUDGET
		_triangles_added = 0
		_append_authored_nodes(chunk_info.root, chunk_info.transform, true)
	_triangle_budget = WATER_TRIANGLE_BUDGET
	_triangles_added = 0
	_append_creek_ribbon(level)
	_collect_landmarks(level, chunk_roots, overrides.get("landmarks", []))

	if _indices.is_empty():
		_fail("No map geometry was found in " + _source_scene)
		return
	var geometry := RESOURCE_SCRIPT.new() as LevelMapGeometry
	geometry.mesh = _make_mesh()
	geometry.bounds_xz = _choose_bounds(overrides)
	geometry.area_name = String(overrides.get("area_name", _area_name(level)))
	geometry.landmarks = _landmarks
	var output_path := String(options.get("output", RESOURCE_SCRIPT.path_for_scene(_source_scene)))
	var save_error := ResourceSaver.save(geometry, output_path)
	if save_error != OK:
		_fail("Could not save map resource %s (error %d)" % [output_path, save_error])
		return
	print("[JournalMap] Source: %s" % _source_scene)
	print("[JournalMap] Saved: %s (%d bytes)" % [output_path, FileAccess.get_file_as_bytes(output_path).size()])
	print("[JournalMap] Vertices: %d; triangles: %d; terrain surfaces: %d; landmarks: %d" % [_vertices.size(), _indices.size() / 3, terrain_count, _landmarks.size()])
	print("[JournalMap] Bounds XZ: origin %s, size %s; area: %s" % [geometry.bounds_xz.position, geometry.bounds_xz.size, geometry.area_name])
	for chunk_info: Dictionary in chunk_roots:
		(chunk_info.root as Node).free()
	level.free()
	quit(0)


func _parse_args(args: PackedStringArray) -> Dictionary:
	var result := {}
	var index := 0
	while index < args.size():
		var arg := args[index]
		if arg in ["--scene", "--chunks", "--config", "--output"]:
			if index + 1 >= args.size():
				_fail("Missing value after " + arg)
				return {}
			var key := arg.trim_prefix("--")
			result[key] = args[index + 1]
			index += 2
		else:
			index += 1
	return result


func _chunk_data(config_path: String) -> Dictionary:
	var result := {"cell_size_m": 64.0, "entries": []}
	if config_path.is_empty():
		return result
	var file := FileAccess.open(config_path, FileAccess.READ)
	if file == null:
		push_warning("Could not open chunk index: " + config_path)
		return result
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_warning("Chunk index is not a JSON object: " + config_path)
		return result
	result.cell_size_m = float(parsed.get("cell_size_m", 64.0))
	var chunks: Variant = parsed.get("gameplay_chunks", {})
	if not chunks is Dictionary:
		return result
	for key: String in chunks:
		var parts := key.split(",")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			push_warning("Ignoring invalid chunk grid coordinate: " + key)
			continue
		var chunk_path := String(chunks[key])
		if not chunk_path.begins_with("res://") and not chunk_path.is_absolute_path():
			chunk_path = config_path.get_base_dir().path_join(chunk_path).simplify_path()
		result.entries.append({"path": chunk_path, "cell": Vector2i(parts[0].to_int(), parts[1].to_int())})
	return result


func _default_config_path(scene_path: String) -> String:
	return scene_path.get_base_dir().path_join("journal_map.json")


func _load_overrides(config_path: String) -> Dictionary:
	if config_path.is_empty() or not FileAccess.file_exists(config_path):
		return {}
	var file := FileAccess.open(config_path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text()) if file != null else null
	return parsed if parsed is Dictionary else {}


func _append_terrain_meshes(root_node: Node3D) -> int:
	var count := 0
	for node in _all_nodes(root_node):
		if node.get_class() != "Terrain3D":
			continue
		if not node.has_method("bake_mesh"):
			continue
		var terrain_node := node as Node3D
		var original_parent := terrain_node.get_parent()
		var original_owner := terrain_node.owner
		# Terrain3D loads its directory data on tree entry. Only the native terrain
		# node enters the tree; gameplay scenes and their controllers stay inert.
		if not terrain_node.is_inside_tree():
			original_parent.remove_child(terrain_node)
			terrain_node.owner = null
			terrain_node.set("collision_mode", 0)
			root.add_child(terrain_node)
			await process_frame
		var terrain_data: Object = terrain_node.get("data")
		if terrain_data == null or not terrain_data.has_method("get_region_count") or int(terrain_data.call("get_region_count")) <= 0:
			if terrain_node.get_parent() == root:
				root.remove_child(terrain_node)
				original_parent.add_child(terrain_node)
				terrain_node.owner = original_owner
			continue
		var mesh := node.call("bake_mesh", TERRAIN_LOD, 0) as Mesh
		if mesh == null:
			push_warning("Terrain3D map bake returned no mesh for %s" % node.get_path())
			if terrain_node.get_parent() == root:
				root.remove_child(terrain_node)
				original_parent.add_child(terrain_node)
				terrain_node.owner = original_owner
			continue
		_append_mesh(mesh, terrain_node.transform, Color.WHITE, true, null, terrain_data)
		_terrain_data = terrain_data
		count += 1
		if terrain_node.get_parent() == root:
			root.remove_child(terrain_node)
			original_parent.add_child(terrain_node)
			terrain_node.owner = original_owner
	return count


func _prepare_rooftop_tower(level: Node3D) -> Node3D:
	for node in _all_nodes(level):
		if not (node is Node3D):
			continue
		var script := node.get_script() as Script
		if script == null or not script.resource_path.ends_with("/rooftop_climb_tower.gd"):
			continue
		if node.has_method("_build_tower"):
			node.call("_build_tower")
		return node as Node3D
	return null


func _all_nodes(root_node: Node) -> Array[Node]:
	var result: Array[Node] = []
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		result.append(node)
		for child in node.get_children():
			stack.append(child)
	return result


func _append_authored_nodes(node: Node, parent_transform: Transform3D, scene_root: bool) -> void:
	if not scene_root and node is Node3D:
		if node.name in ["RooftopDeck", "RaisedMeadow", "MovementLab"]:
			return
		var script := node.get_script() as Script
		if script != null and script.resource_path.ends_with("/rooftop_climb_tower.gd"):
			return
	var local_transform := parent_transform
	if node is Node3D and not scene_root:
		local_transform = parent_transform * (node as Node3D).transform
	if node is MeshInstance3D:
		var instance := node as MeshInstance3D
		if _include_node(instance):
			_append_mesh(instance.mesh, local_transform, _node_color(instance), false, instance)
	for child in node.get_children():
		if child is Node and not (child as Node).is_queued_for_deletion():
			_append_authored_nodes(child, local_transform, false)


func _include_node(instance: MeshInstance3D) -> bool:
	if instance.mesh == null:
		return false
	var name_lower := String(instance.name).to_lower()
	for token in ["runner", "fairy", "pickup", "particle", "foam", "label", "collision", "trigger", "preview", "grass", "flower", "clover", "bloom"]:
		if token in name_lower:
			return false
	var footprint := instance.mesh.get_aabb().size
	if footprint.x < 0.62 and footprint.z < 0.62 and footprint.y < 4.0:
		return false
	return true


func _node_color(instance: MeshInstance3D) -> Color:
	var ancestry := ""
	var ancestor: Node = instance
	while ancestor != null:
		ancestry += "/" + String(ancestor.name).to_lower()
		ancestor = ancestor.get_parent()
	if "rooftopdeck" in ancestry:
		return ROOFTOP_DECK_COLOR
	var material: Material = instance.material_override
	if material == null and instance.mesh.get_surface_count() > 0:
		material = instance.get_surface_override_material(0)
	if material == null and instance.mesh.get_surface_count() > 0:
		material = instance.mesh.surface_get_material(0)
	if material is StandardMaterial3D:
		var standard_color := (material as StandardMaterial3D).albedo_color
		if standard_color != Color.WHITE:
			return standard_color
	if material is ORMMaterial3D:
		var orm_color := (material as ORMMaterial3D).albedo_color
		if orm_color != Color.WHITE:
			return orm_color
	if material is ShaderMaterial:
		var shader_color: Variant = (material as ShaderMaterial).get_shader_parameter("base_color")
		if shader_color is Color:
			return shader_color
	if "climbtower" in ancestry or "towerdropcourse" in ancestry:
		return Color("#b5b0a5")
	if "raisedmeadow" in ancestry:
		return Color("#a98f72")
	if "zone5_slopedswimpool" in ancestry or "pool" in ancestry:
		return WATER_COLOR
	return _name_palette_color(String(instance.name))


func _name_palette_color(node_name: String) -> Color:
	var value := node_name.to_lower()
	if "water" in value or "river" in value or "creek" in value or "pool" in value:
		return WATER_COLOR
	if "roof" in value or "deck" in value or "platform" in value:
		return Color("#877c70")
	if "wood" in value or "log" in value or "bridge" in value or "root" in value:
		return Color("#98694e")
	if "stone" in value or "rock" in value or "boulder" in value:
		return Color("#777a71")
	return DEFAULT_PALETTE[1]


func _append_mesh(mesh: Mesh, transform: Transform3D, base_color: Color, terrain: bool, instance: MeshInstance3D = null, terrain_data: Object = null) -> void:
	if mesh == null:
		return
	for surface_index in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface_index)
		if arrays.size() <= Mesh.ARRAY_VERTEX or arrays[Mesh.ARRAY_VERTEX] == null:
			continue
		var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var source_indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
			source_indices = arrays[Mesh.ARRAY_INDEX]
		if verts.is_empty():
			continue
		var surface_material := mesh.surface_get_material(surface_index)
		if instance != null:
			var override := instance.get_surface_override_material(surface_index)
			if override != null:
				surface_material = override
		var color := base_color
		var preserve_base_color := instance != null and base_color.is_equal_approx(ROOFTOP_DECK_COLOR)
		if not preserve_base_color and surface_material is StandardMaterial3D:
			var albedo := (surface_material as StandardMaterial3D).albedo_color
			if albedo != Color.WHITE:
				color = albedo
		elif not preserve_base_color and surface_material is ORMMaterial3D:
			var albedo := (surface_material as ORMMaterial3D).albedo_color
			if albedo != Color.WHITE:
				color = albedo
		var triangle_count := source_indices.size() / 3 if not source_indices.is_empty() else verts.size() / 3
		var remaining := _triangle_budget - _triangles_added
		if remaining <= 0:
			return
		var surface_budget := mini(MAX_TRIANGLES_PER_SURFACE, remaining)
		var stride := maxi(1, ceili(float(triangle_count) / float(surface_budget)))
		for triangle in range(0, triangle_count, stride):
			if _triangles_added >= _triangle_budget:
				return
			var a_idx := source_indices[triangle * 3] if not source_indices.is_empty() else triangle * 3
			var b_idx := source_indices[triangle * 3 + 1] if not source_indices.is_empty() else triangle * 3 + 1
			var c_idx := source_indices[triangle * 3 + 2] if not source_indices.is_empty() else triangle * 3 + 2
			if a_idx >= verts.size() or b_idx >= verts.size() or c_idx >= verts.size():
				continue
			var a := transform * verts[a_idx]
			var b := transform * verts[b_idx]
			var c := transform * verts[c_idx]
			var face_color := _terrain_color(a, b, c, terrain_data) if terrain else color
			_append_triangle(a, b, c, face_color)
			_triangles_added += 1


func _append_creek_ribbon(root_node: Node3D) -> void:
	for placement in root_node.find_children("*", "Node3D", true, false):
		if placement.get_script() == null or placement.get_script().get_global_name() != "RiverPlacement3D":
			continue
		var sections: Array[Node3D] = []
		for child in placement.get_children():
			if child is Node3D and child.get_script() != null and child.get_script().get_global_name() == "RiverSection3D":
				sections.append(child as Node3D)
		for index in range(sections.size() - 1):
			var first := sections[index]
			var second := sections[index + 1]
			var p0 := first.transform.origin
			var p1 := second.transform.origin
			var direction := Vector2(p1.x - p0.x, p1.z - p0.z).normalized()
			if direction.length_squared() < 0.001:
				continue
			var perpendicular := Vector2(-direction.y, direction.x)
			var left0 := float(first.get("left_width"))
			var right0 := float(first.get("right_width"))
			var left1 := float(second.get("left_width"))
			var right1 := float(second.get("right_width"))
			var span_length := Vector2(p1.x - p0.x, p1.z - p0.z).length()
			var subdivisions := maxi(1, ceili(span_length / 1.0))
			var placement_transform := _transform_to_level(placement, root_node)
			for step in subdivisions:
				var t0 := float(step) / float(subdivisions)
				var t1 := float(step + 1) / float(subdivisions)
				var center0 := p0.lerp(p1, t0)
				var center1 := p0.lerp(p1, t1)
				center0.y = maxf(center0.y, _sample_terrain_height(center0)) + WATER_LIFT
				center1.y = maxf(center1.y, _sample_terrain_height(center1)) + WATER_LIFT
				var left_edge0 := center0 + Vector3(perpendicular.x * lerpf(left0, left1, t0), 0.0, perpendicular.y * lerpf(left0, left1, t0))
				var right_edge0 := center0 - Vector3(perpendicular.x * lerpf(right0, right1, t0), 0.0, perpendicular.y * lerpf(right0, right1, t0))
				var left_edge1 := center1 + Vector3(perpendicular.x * lerpf(left0, left1, t1), 0.0, perpendicular.y * lerpf(left0, left1, t1))
				var right_edge1 := center1 - Vector3(perpendicular.x * lerpf(right0, right1, t1), 0.0, perpendicular.y * lerpf(right0, right1, t1))
				_append_triangle(placement_transform * left_edge0, placement_transform * right_edge0, placement_transform * left_edge1, WATER_COLOR)
				_append_triangle(placement_transform * right_edge0, placement_transform * right_edge1, placement_transform * left_edge1, WATER_COLOR)
				_triangles_added += 2


func _append_authored_pools(root_node: Node3D) -> void:
	for node in _all_nodes(root_node):
		if not (node is Node3D) or node.get_script() == null or node.get_script().get_global_name() != "ChibiPool":
			continue
		var outline: PackedVector2Array = ChibiPool.shoreline()
		var triangles := Geometry2D.triangulate_polygon(outline)
		if triangles.is_empty():
			push_warning("ChibiPool shoreline could not be triangulated.")
			continue
		var transform := _transform_to_level(node, root_node)
		var water_y := ChibiPool.WATER_Y + 0.04
		for i in range(0, triangles.size(), 3):
			var a := outline[triangles[i]]
			var b := outline[triangles[i + 1]]
			var c := outline[triangles[i + 2]]
			_append_triangle(transform * Vector3(a.x, water_y, a.y), transform * Vector3(b.x, water_y, b.y), transform * Vector3(c.x, water_y, c.y), WATER_COLOR)


func _transform_to_level(node: Node3D, level_root: Node3D) -> Transform3D:
	var transform := Transform3D.IDENTITY
	var path: Node = node
	while path is Node3D and path != level_root:
		transform = (path as Node3D).transform * transform
		path = path.get_parent()
	return transform


func _sample_terrain_height(position: Vector3) -> float:
	if _terrain_data != null and _terrain_data.has_method("get_height"):
		var height := float(_terrain_data.call("get_height", position))
		if is_finite(height) and absf(height) < 100000.0:
			return height
	return position.y


func _terrain_color(a: Vector3, b: Vector3, c: Vector3, terrain_data: Object) -> Color:
	if terrain_data != null and terrain_data.has_method("get_texture_id"):
		var sample: Vector3 = terrain_data.call("get_texture_id", (a + b + c) / 3.0)
		# Woodland terrain texture list: Meadow Grass=0, Warm Path=1,
		# Creek Earth=2, Mossy Stone=3, Interactive Meadow=4.
		if int(sample.x) == 1 or (int(sample.y) == 1 and sample.z > 0.22):
			return Color("#bb9167")
		if int(sample.x) == 2 or (int(sample.y) == 2 and sample.z > 0.22):
			return Color("#827b64")
		if int(sample.x) == 3 or (int(sample.y) == 3 and sample.z > 0.22):
			return Color("#758b67")
	var normal := (b - a).cross(c - a).normalized()
	var upness := absf(normal.y)
	var mean_height := (a.y + b.y + c.y) / 3.0
	var shade_index := 1
	if mean_height < 1.0:
		shade_index = 0
	elif mean_height >= 6.0:
		shade_index = 3
	elif mean_height >= 3.5:
		shade_index = 2
	if upness < 0.72:
		shade_index = maxi(0, shade_index - 1)
	return DEFAULT_PALETTE[shade_index]


func _append_triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var offset := _vertices.size()
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	var facet_color := color
	var upness := absf((b - a).cross(c - a).normalized().y)
	if upness < 0.75 and color != WATER_COLOR:
		facet_color = color.darkened(0.13)
	for _i in 3:
		_colors.append(facet_color)
	_indices.append(offset)
	_indices.append(offset + 1)
	_indices.append(offset + 2)
	for point in [a, b, c]:
		var p := Vector2(point.x, point.z)
		if not _has_bounds:
			_bounds = Rect2(p, Vector2.ZERO)
			_has_bounds = true
		else:
			var max_point := _bounds.end
			_bounds.position = Vector2(minf(_bounds.position.x, p.x), minf(_bounds.position.y, p.y))
			max_point = Vector2(maxf(max_point.x, p.x), maxf(max_point.y, p.y))
			_bounds.size = max_point - _bounds.position


func _make_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


func _choose_bounds(overrides: Dictionary) -> Rect2:
	var bounds_value: Variant = overrides.get("bounds_xz", null)
	if bounds_value is Array and bounds_value.size() == 4:
		return Rect2(Vector2(float(bounds_value[0]), float(bounds_value[1])), Vector2(float(bounds_value[2]), float(bounds_value[3])))
	var margin := Vector2(3.0, 3.0)
	return Rect2(_bounds.position - margin, _bounds.size + margin * 2.0)


func _area_name(level: Node3D) -> String:
	return String(level.name).replace("_", " ")


func _collect_landmarks(level: Node3D, chunk_roots: Array[Dictionary], entries: Variant) -> void:
	if not entries is Array:
		return
	for entry: Dictionary in entries:
		var anchor: Node3D
		var anchor_root: Node3D = level
		var root_transform := Transform3D.IDENTITY
		if entry.has("chunk_cell"):
			var cell_value: Array = entry.chunk_cell
			var wanted := Vector2i(int(cell_value[0]), int(cell_value[1]))
			for chunk_info: Dictionary in chunk_roots:
				if chunk_info.cell == wanted:
					anchor_root = chunk_info.root as Node3D
					anchor = anchor_root.get_node_or_null(String(entry.path)) as Node3D
					root_transform = chunk_info.transform
					break
		else:
			anchor = level.get_node_or_null(String(entry.path)) as Node3D
		if anchor == null:
			push_warning("Journal map landmark anchor missing: " + String(entry.get("id", "")))
			continue
		var anchor_transform := anchor.transform
		var parent := anchor.get_parent()
		while parent is Node3D and parent != anchor_root and parent != null:
			anchor_transform = (parent as Node3D).transform * anchor_transform
			parent = parent.get_parent()
		var landmark := entry.duplicate(true)
		landmark["position"] = (root_transform * anchor_transform).origin
		if not landmark.has("kind"):
			landmark["kind"] = &"landmark"
		_landmarks.append(landmark)


func _fail(message: String) -> void:
	push_error("[JournalMap] " + message)
	quit(1)
