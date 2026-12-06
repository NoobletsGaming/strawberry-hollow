@tool
@icon("res://features/water/editor/water.svg")
extends Node3D
class_name WaterBody3D

## Reusable, local-XZ polygon water volume. Public point arguments are in world space.
const WATER_GROUP: StringName = &"water_bodies"
const MAX_SHADER_OUTLINE_POINTS: int = 32
const EDITOR_SURFACE_NAME: StringName = &"EditorWaterSurface"
const DEFAULT_PROFILE: WaterProfile = preload("res://features/water/profiles/default_water_profile.tres")
const WATER_SURFACE_SHADER: Shader = preload("res://features/water/shaders/water_surface.gdshader")
const RIPPLE_SHADER: Shader = preload("res://features/water/shaders/water_ripple.gdshader")
const BUBBLE_SHADER: Shader = preload("res://features/water/shaders/water_bubble.gdshader")
const CAUSTIC_RECEIVER_SHADER: Shader = preload("res://features/water/shaders/water_caustic_receiver.gdshader")
const RiverSurface := preload("res://features/water/river/river_runtime_surface_3d.gd")
const RiverFoamMarker := preload("res://features/water/river/river_foam_marker_3d.gd")
const WaterSurfaceMeshBuilder := preload("res://features/water/scripts/water_surface_mesh_builder.gd")
const MAX_FOAM_MARKERS: int = 6
const RiverSurfaceMap := preload("res://features/water/river/river_surface_map.gd")

## Simple shoreline polygon in local XZ, with 3–32 points. Keep the surface level.
@export var outline: PackedVector2Array = PackedVector2Array([
	Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(1.0, 1.0), Vector2(-1.0, 1.0)
])
@export_range(0.01, 50.0, 0.01, "or_greater") var max_depth: float = 1.2
## Vertical space below the nominal surface that is blocked by a sealed ceiling.
## The volume still uses the same surface reference for depth and caustics, but
## point selection is capped at this offset and no surface plane is rendered.
@export_range(0.0, 20.0, 0.01, "or_greater") var ceiling_below_surface: float = 0.0
@export var profile: WaterProfile
@export var selection_priority: int = 0
## Optional authored reach continuing the open shoreline.
@export var river_placement_path: NodePath
## Uses only the authored reach, without the flat outline plane or join connector.
@export var river_only: bool = false
## Fixed waterline footprints for obstacle foam.
@export var obstacle_foam_markers: Array[NodePath] = []
## Directional light used by the sun sparkle effect.
@export_node_path("DirectionalLight3D") var surface_sun_path: NodePath

static var _next_registration_serial: int = 1

var _registration_serial: int = 0
var _is_registered: bool = false
var _surface: MeshInstance3D
var _surface_material: ShaderMaterial
var _river_surface: RiverSurface
var _editor_surface: MeshInstance3D
var _editor_outline_snapshot: PackedVector2Array = PackedVector2Array()
var _editor_depth_snapshot: float = -1.0
var _editor_ceiling_snapshot: float = -1.0
var _editor_river_only_snapshot: bool = false
var _outline_snapshot: PackedVector2Array = PackedVector2Array()
var _last_transform: Transform3D
var _river_placement_snapshot: Node3D
var _river_placement_transform_snapshot: Transform3D = Transform3D.IDENTITY
var _depth_snapshot: float = -1.0
var _ceiling_snapshot: float = -1.0
var _river_only_snapshot: bool = false
var _ripple_mesh: ArrayMesh
var _receiver_refs: Array[WeakRef] = []
var _mapped_river_mesh: Mesh
var _river_map: Dictionary = {}
var _ripple_effects: Array[Dictionary] = []
var _bubble_effects: Array[Dictionary] = []
var _bubble_mesh: SphereMesh
var _bubble_material: ShaderMaterial


func _ready() -> void:
	if Engine.is_editor_hint():
		_initialize_editor_preview()
		set_process(true)
		return
	_surface = get_node_or_null("Surface") as MeshInstance3D
	if _surface == null:
		_surface = MeshInstance3D.new()
		_surface.name = "Surface"
		add_child(_surface)
	_initialize_surface_material()
	_rebuild_river_surface()
	_rebuild_surface()
	_register_if_valid()
	_last_transform = global_transform
	_depth_snapshot = max_depth
	_ceiling_snapshot = ceiling_below_surface
	_river_only_snapshot = river_only
	_river_placement_snapshot = _get_river_placement()
	_river_placement_transform_snapshot = _river_placement_snapshot.global_transform if _river_placement_snapshot != null else Transform3D.IDENTITY
	_sync_surface_visibility()
	set_process(true)


func _exit_tree() -> void:
	if _is_registered:
		remove_from_group(WATER_GROUP)
		_is_registered = false
	for effect in _ripple_effects:
		var node: Node = effect.get("node")
		if is_instance_valid(node):
			node.queue_free()
	for effect in _bubble_effects:
		var node: Node = effect.get("node")
		if is_instance_valid(node):
			node.queue_free()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		_update_editor_preview()
		return
	var depth_changed := not is_equal_approx(max_depth, _depth_snapshot)
	var ceiling_changed := not is_equal_approx(ceiling_below_surface, _ceiling_snapshot)
	var river_only_changed := river_only != _river_only_snapshot
	var outline_changed := outline != _outline_snapshot or depth_changed or ceiling_changed or river_only_changed
	var transform_changed := global_transform != _last_transform
	var placement := _get_river_placement()
	var placement_changed := placement != _river_placement_snapshot or (
		placement != null and placement.global_transform != _river_placement_transform_snapshot)
	if outline_changed or transform_changed or placement_changed:
		_rebuild_river_surface()
		if outline_changed:
			_rebuild_surface()
			_register_if_valid()
			_depth_snapshot = max_depth
			_ceiling_snapshot = ceiling_below_surface
			_river_only_snapshot = river_only
			_sync_surface_visibility()
		elif placement_changed:
			_register_if_valid()
		_last_transform = global_transform
		_river_placement_snapshot = placement
		_river_placement_transform_snapshot = placement.global_transform if placement != null else Transform3D.IDENTITY
		_update_receiver_uniforms()
	_update_effects(delta)


## Returns the world-space Y of the local y=0 water plane.
func get_surface_height() -> float:
	return to_global(Vector3.ZERO).y


## Returns the highest world-space Y included in this water volume.
func get_volume_ceiling_height() -> float:
	return get_surface_height() - ceiling_below_surface * absf(global_transform.basis.y.y)


## Returns the world-space surface at this position, using the flat plane elsewhere
## unless this body is configured to use the authored river alone.
func get_surface_height_at(point: Vector3) -> float:
	if _is_waterfall_gap(point):
		return NAN
	if _river_surface != null:
		var height := _river_surface.get_surface_height_at(point)
		if is_finite(height):
			return height
	if river_only:
		return NAN
	return get_surface_height()


func get_volume_ceiling_height_at(point: Vector3) -> float:
	return get_surface_height_at(point) - ceiling_below_surface * absf(global_transform.basis.y.y)


## Maximum usable water depth in world metres at a position.
func get_max_depth_at(point: Vector3) -> float:
	if _is_waterfall_gap(point):
		return 0.0
	if river_only:
		return _river_surface.get_max_depth_at(point) if _river_surface != null else 0.0
	if _river_surface != null and not _contains_flat_outline(point):
		return _river_surface.get_max_depth_at(point)
	return max_depth * absf(global_transform.basis.y.y)


## Horizontal world-space water velocity in metres per second.
func get_current_at(point: Vector3) -> Vector3:
	if _is_waterfall_gap(point):
		return Vector3.ZERO
	return _river_surface.get_current_at(point) if _river_surface != null else Vector3.ZERO


func contains_horizontal(point: Vector3) -> bool:
	if _is_waterfall_gap(point):
		return false
	if river_only:
		return _river_surface != null and _river_surface.contains_horizontal(point)
	return _contains_flat_outline(point) or (_river_surface != null and _river_surface.contains_horizontal(point))


func _is_waterfall_gap(point: Vector3) -> bool:
	return _river_surface != null and _river_surface.has_method("is_waterfall_gap_at") \
		and bool(_river_surface.call("is_waterfall_gap_at", point))


func _contains_flat_outline(point: Vector3) -> bool:
	if outline.size() < 3:
		return false
	var local_point := to_local(point)
	var p := Vector2(local_point.x, local_point.z)
	if Geometry2D.is_point_in_polygon(p, outline):
		return true
	# Treat points on the polygon boundary as inside for stable edge detection.
	for i in range(outline.size()):
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) <= 0.0001:
			return true
	return false


## Starts a small expanding surface ring at a world-space point. Diameter is in world units.
func emit_ripple(point: Vector3, diameter: float) -> void:
	if ceiling_below_surface > 0.0 or diameter <= 0.01 or not is_inside_tree() or not contains_horizontal(point):
		return
	var surface_y := get_surface_height_at(point)
	var local := to_local(Vector3(point.x, surface_y, point.z))
	local.y += 0.018
	var node := MeshInstance3D.new()
	node.name = "Ripple"
	if _river_surface != null and (river_only or not _contains_flat_outline(point)):
		var local_normal := (global_transform.basis.inverse() * _river_surface.get_surface_normal_at(point)).normalized()
		node.quaternion = Quaternion(Vector3.UP, local_normal)
	node.mesh = _get_ring_mesh()
	var material := ShaderMaterial.new()
	material.shader = RIPPLE_SHADER
	material.set_shader_parameter("ripple_color", get_profile().ripple_color)
	material.set_shader_parameter("ring_alpha", 1.0)
	node.material_override = material
	node.position = local
	add_child(node)
	if _ripple_effects.size() >= 12:
		var oldest: Dictionary = _ripple_effects.pop_front()
		var old_node: Node = oldest.get("node")
		if is_instance_valid(old_node):
			old_node.queue_free()
	_ripple_effects.append({"node": node, "material": material, "age": 0.0, "diameter": diameter})


## Emits a short cluster and returns whether the source is underwater.
func emit_bubble(point: Vector3) -> bool:
	if not is_inside_tree() or not contains_horizontal(point):
		return false
	var local := to_local(point)
	var local_surface := to_local(Vector3(point.x, get_volume_ceiling_height_at(point), point.z))
	if local.y >= local_surface.y - 0.025:
		return false
	var settings := get_profile()
	for i in range(3):
		if _bubble_effects.size() >= 36:
			var oldest: Dictionary = _bubble_effects.pop_front()
			var old_node: Node = oldest.get("node")
			if is_instance_valid(old_node):
				old_node.queue_free()
		var phase := float(_bubble_effects.size()) * 2.399963
		var node := MeshInstance3D.new()
		node.name = "Bubble"
		node.mesh = _get_bubble_mesh()
		var material := _get_bubble_material().duplicate(true) as ShaderMaterial
		material.set_shader_parameter("bubble_color", settings.bubble_color)
		material.set_shader_parameter("bubble_opacity", 0.0)
		node.material_override = material
		node.position = local
		node.scale = Vector3.ONE * (0.045 + 0.02 * float(i))
		add_child(node)
		_bubble_effects.append({
			"node": node,
			"material": material,
			"age": 0.0,
			"origin": node.position,
			"phase": phase,
			"speed": settings.bubble_rise_speed * (0.88 + 0.12 * float(i)),
			"size": 0.045 + 0.02 * float(i),
		})
	return true


## Registers a ShaderMaterial or a custom material exposing set_shader_param().
## Custom shaders must declare the water_* caustic uniforms they use.
func register_caustic_receiver(receiver: Object) -> void:
	if not is_instance_valid(receiver):
		return
	if receiver is ShaderMaterial:
		if (receiver as ShaderMaterial).shader == null:
			return
	elif not receiver.has_method("set_shader_param"):
		return
	_remember_receiver(receiver)
	_apply_caustic_parameters(receiver)


## Keeps the reusable receiver setup for existing mesh callers.
## ShaderMaterials are duplicated per receiver; standard materials are adapted
## to the shared receiver shader while preserving their visible surface values.
func configure_caustic_receiver(mesh: MeshInstance3D) -> void:
	if not is_instance_valid(mesh):
		return
	var source: Material = mesh.material_override
	if source == null and mesh.mesh != null and mesh.mesh.get_surface_count() > 0:
		source = mesh.get_surface_override_material(0)
		if source == null:
			source = mesh.mesh.surface_get_material(0)
	var receiver: ShaderMaterial
	if source is ShaderMaterial:
		receiver = (source as ShaderMaterial).duplicate(true) as ShaderMaterial
	elif source is StandardMaterial3D:
		receiver = ShaderMaterial.new()
		receiver.shader = CAUSTIC_RECEIVER_SHADER
		var standard := source as StandardMaterial3D
		receiver.set_shader_parameter("base_color", standard.albedo_color)
		if standard.albedo_texture != null:
			receiver.set_shader_parameter("base_texture", standard.albedo_texture)
		receiver.set_shader_parameter("has_base_texture", standard.albedo_texture != null)
		receiver.set_shader_parameter("use_vertex_color", standard.vertex_color_use_as_albedo)
		receiver.set_shader_parameter("roughness", standard.roughness)
		receiver.set_shader_parameter("metallic", standard.metallic)
	else:
		receiver = ShaderMaterial.new()
		receiver.shader = CAUSTIC_RECEIVER_SHADER
	mesh.material_override = receiver
	register_caustic_receiver(receiver)


static func find_at(anchor: Node3D, point: Vector3, previous: WaterBody3D = null, upper_tolerance: float = 0.0) -> WaterBody3D:
	if not is_instance_valid(anchor) or not anchor.is_inside_tree():
		return null
	var target_world: World3D = anchor.get_world_3d()
	if target_world == null:
		return null
	var tree := anchor.get_tree()
	var best: WaterBody3D
	for node in tree.get_nodes_in_group(WATER_GROUP):
		if not node is WaterBody3D:
			continue
		var body := node as WaterBody3D
		if not body._is_registered or body.max_depth <= 0.0 or not body.is_inside_tree():
			continue
		if body.get_world_3d() != target_world or not body.contains_horizontal(point):
			continue
		var ceiling_y := body.get_volume_ceiling_height_at(point)
		# Preserve the old exposed-water camera tolerance, while never allowing it
		# to extend a roofed volume through its physical ceiling.
		var allowed_above_ceiling := maxf(upper_tolerance, 0.0) if body.ceiling_below_surface <= 0.0 else 0.0
		if point.y > ceiling_y + allowed_above_ceiling:
			continue
		var depth := body.get_max_depth_at(point)
		var floor_y := body.get_surface_height_at(point) - depth
		if depth <= 0.0 or point.y < floor_y - 0.02:
			continue
		if best == null or _is_better_candidate(body, best, previous, point):
			best = body
	return best


static func _is_better_candidate(candidate: WaterBody3D, current: WaterBody3D, previous: WaterBody3D, point: Vector3) -> bool:
	if candidate.selection_priority != current.selection_priority:
		return candidate.selection_priority > current.selection_priority
	if candidate == previous and current != previous:
		return true
	if current == previous and candidate != previous:
		return false
	var candidate_surface := candidate.get_surface_height_at(point)
	var current_surface := current.get_surface_height_at(point)
	if not is_equal_approx(candidate_surface, current_surface):
		return candidate_surface > current_surface
	return candidate._registration_serial > current._registration_serial


func _register_if_valid() -> void:
	if not is_inside_tree():
		return
	var has_valid_volume := false
	if river_only:
		has_valid_volume = max_depth > 0.0 and _river_surface != null and _river_surface.has_water_volume()
	else:
		has_valid_volume = not _triangulate_surface_outline().is_empty()
	if has_valid_volume:
		if not _is_registered:
			add_to_group(WATER_GROUP)
			_registration_serial = _next_registration_serial
			_next_registration_serial += 1
			_is_registered = true
	elif _is_registered:
		remove_from_group(WATER_GROUP)
		_is_registered = false


func _triangulate_surface_outline() -> PackedInt32Array:
	if max_depth <= 0.0 or outline.size() < 3 or outline.size() > MAX_SHADER_OUTLINE_POINTS:
		return PackedInt32Array()
	if absf(_polygon_area(outline)) <= 0.0001:
		return PackedInt32Array()
	return Geometry2D.triangulate_polygon(outline)


func _polygon_area(points: PackedVector2Array) -> float:
	var area := 0.0
	for i in range(points.size()):
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		area += a.x * b.y - b.x * a.y
	return area * 0.5


func _initialize_surface_material() -> void:
	var existing := _surface.material_override as ShaderMaterial
	if existing != null and existing.shader == WATER_SURFACE_SHADER:
		_surface_material = existing.duplicate(true) as ShaderMaterial
	else:
		_surface_material = ShaderMaterial.new()
		_surface_material.shader = WATER_SURFACE_SHADER
	_surface.material_override = _surface_material
	_apply_surface_profile()


func _apply_surface_profile() -> void:
	if _surface_material == null:
		return
	var settings := get_profile()
	_surface_material.set_shader_parameter("shallow_color", settings.shallow_color)
	_surface_material.set_shader_parameter("deep_color", settings.deep_color)
	_surface_material.set_shader_parameter("mid_depth_color", settings.mid_depth_color)
	_surface_material.set_shader_parameter("depth_band_strength", settings.depth_band_strength)
	_surface_material.set_shader_parameter("depth_band_near", settings.depth_band_near)
	_surface_material.set_shader_parameter("depth_band_far", settings.depth_band_far)
	_surface_material.set_shader_parameter("foam_color", settings.foam_color)
	_surface_material.set_shader_parameter("surface_opacity", settings.surface_opacity)
	_surface_material.set_shader_parameter("wave_height", settings.wave_height)
	_surface_material.set_shader_parameter("vertex_wave_amplitude", settings.vertex_wave_amplitude)
	_apply_sun_sparkles(settings)
	_surface_material.set_shader_parameter("refraction_strength", settings.refraction_strength)
	_surface_material.set_shader_parameter("shoreline_width", settings.shoreline_width)
	_surface_material.set_shader_parameter("water_depth", max_depth)
	_apply_caustic_parameters(_surface_material)
	_apply_river_shoreline()
	_apply_river_accents(settings)


func _apply_sun_sparkles(settings: WaterProfile) -> void:
	var direction := Vector3.ZERO
	var sparkle_strength := 0.0
	if settings.sun_sparkle_strength > 0.0 and not surface_sun_path.is_empty():
		var sun := get_node_or_null(surface_sun_path) as DirectionalLight3D
		if sun != null and sun.is_visible_in_tree() and sun.sky_mode != DirectionalLight3D.SKY_MODE_SKY_ONLY:
			direction = sun.global_basis.z.normalized()
			sparkle_strength = settings.sun_sparkle_strength * clampf(sun.light_energy, 0.0, 1.0)
	_surface_material.set_shader_parameter("water_sun_direction", direction)
	_surface_material.set_shader_parameter("sun_sparkle_strength", sparkle_strength)


func _apply_river_accents(settings: WaterProfile) -> void:
	var river_active := _river_surface != null and _river_surface.has_water_volume()
	_surface_material.set_shader_parameter("shore_wave_strength", settings.shore_wave_strength if river_active else 0.0)
	_surface_material.set_shader_parameter("shore_wave_scale", settings.shore_wave_scale)
	_surface_material.set_shader_parameter("shore_wave_speed", settings.shore_wave_speed)
	var foam_strength := settings.obstacle_foam_strength if river_active else 0.0
	_surface_material.set_shader_parameter("obstacle_foam_strength", foam_strength)
	_surface_material.set_shader_parameter("foam_detail_strength", settings.foam_detail_strength if river_active else 0.0)
	_surface_material.set_shader_parameter("obstacle_foam_decay", settings.obstacle_foam_decay)
	_surface_material.set_shader_parameter("obstacle_foam_marker_count", 0)
	if foam_strength <= 0.0 or obstacle_foam_markers.is_empty():
		return

	var marker_values := PackedVector4Array()
	var flow_values := PackedVector4Array()
	for path in obstacle_foam_markers:
		if marker_values.size() >= MAX_FOAM_MARKERS:
			break
		var marker := get_node_or_null(path) as RiverFoamMarker
		if marker == null or marker.strength <= 0.0:
			continue
		var center := marker.global_position
		if not contains_horizontal(center):
			continue
		var current := get_current_at(center)
		var direction := Vector2(current.x, current.z).normalized()
		marker_values.append(Vector4(center.x, center.z, marker.radius, marker.wake_length))
		flow_values.append(Vector4(direction.x, direction.y, current.length(), marker.strength))
	var count := marker_values.size()
	marker_values.resize(MAX_FOAM_MARKERS)
	flow_values.resize(MAX_FOAM_MARKERS)
	_surface_material.set_shader_parameter("obstacle_foam_markers", marker_values)
	_surface_material.set_shader_parameter("obstacle_foam_flows", flow_values)
	_surface_material.set_shader_parameter("obstacle_foam_marker_count", count)


func _get_river_placement() -> Node3D:
	if river_placement_path.is_empty():
		return null
	return get_node_or_null(river_placement_path) as Node3D


func _rebuild_river_surface() -> void:
	var placement := _get_river_placement()
	if placement == null or ceiling_below_surface > 0.0:
		if _river_surface != null:
			_river_surface.queue_free()
			_river_surface = null
		return
	if _river_surface == null:
		_river_surface = RiverSurface.new()
		_river_surface.name = "RiverSurface"
		_river_surface.material_override = _surface_material
		add_child(_river_surface)
	_river_surface.rebuild(placement, self, outline, max_depth * absf(global_transform.basis.y.y),
		get_profile().vertex_wave_amplitude, river_only)


func _apply_river_shoreline() -> void:
	if river_only or _river_surface == null or not _river_surface.has_water_volume():
		return
	var creek_world := PackedVector2Array()
	for point in outline:
		var world := to_global(Vector3(point.x, 0.0, point.y))
		creek_world.append(Vector2(world.x, world.z))
	var connected := Geometry2D.merge_polygons(creek_world, _river_surface.get_outline_world_xz())
	if connected.size() != 1 or connected[0].size() > MAX_SHADER_OUTLINE_POINTS:
		# Use scene depth for shoreline blending on a reach with a complex outline.
		_surface_material.set_shader_parameter("water_outline_count", 0)
		return
	var combined_outline: PackedVector2Array = connected[0]
	var count := combined_outline.size()
	combined_outline.resize(MAX_SHADER_OUTLINE_POINTS)
	# Surface shading uses the connected outline. The terrain keeps its flat caustic region.
	_surface_material.set_shader_parameter("water_outline_points", combined_outline)
	_surface_material.set_shader_parameter("water_outline_count", count)


func _rebuild_surface() -> void:
	_outline_snapshot = outline.duplicate()
	if _surface == null:
		return
	if river_only:
		_surface.mesh = null
		_surface.visible = false
		_apply_surface_profile()
		return
	var wave_amplitude := maxf(get_profile().vertex_wave_amplitude, 0.0)
	_surface.extra_cull_margin = wave_amplitude + 0.01 if wave_amplitude > 0.0 else 0.0
	_surface.mesh = _build_surface_mesh(wave_amplitude > 0.0)
	if _surface.mesh == null:
		return
	_sync_surface_visibility()
	_apply_surface_profile()


func _build_surface_mesh(enable_vertex_waves: bool = false) -> ArrayMesh:
	var triangulated := _triangulate_surface_outline()
	if triangulated.is_empty():
		return null
	var vertices := PackedVector3Array()
	for point in outline:
		vertices.append(Vector3(point.x, 0.0, point.y))
	var indices := PackedInt32Array()
	for i in range(0, triangulated.size(), 3):
		var a := triangulated[i]
		var b := triangulated[i + 1]
		var c := triangulated[i + 2]
		var normal := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		if normal.y > 0.0:
			var swap := b
			b = c
			c = swap
		indices.append(a)
		indices.append(b)
		indices.append(c)
	if not enable_vertex_waves:
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		for point in outline:
			normals.append(Vector3.UP)
			uvs.append(Vector2(point.x, point.y))
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh
	var render_triangles: Array[Dictionary] = []
	for i in range(0, indices.size(), 3):
		render_triangles.append({
			"a": vertices[indices[i]],
			"b": vertices[indices[i + 1]],
			"c": vertices[indices[i + 2]],
			"normal": Vector3.UP,
		})
	return WaterSurfaceMeshBuilder.build(
		render_triangles,
		global_transform.basis,
		Callable(self, "_surface_vertex_wave_weight"))


func _surface_vertex_wave_weight(local_position: Vector3) -> float:
	return smoothstep(0.0, WaterSurfaceMeshBuilder.WAVE_EDGE_TAPER_DISTANCE,
		_distance_to_surface_outline(Vector2(local_position.x, local_position.z)))


func _distance_to_surface_outline(point: Vector2) -> float:
	if outline.size() < 2:
		return 0.0
	var minimum_distance := INF
	for index in outline.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, outline[index], outline[(index + 1) % outline.size()])
		minimum_distance = minf(minimum_distance, closest.distance_to(point))
	return minimum_distance


func _initialize_editor_preview() -> void:
	_editor_surface = get_node_or_null(^"EditorWaterSurface") as MeshInstance3D
	if _editor_surface == null:
		_editor_surface = MeshInstance3D.new()
		_editor_surface.name = EDITOR_SURFACE_NAME
		add_child(_editor_surface)
	var preview_material := _editor_surface.material_override as StandardMaterial3D
	if preview_material == null:
		preview_material = StandardMaterial3D.new()
		preview_material.albedo_color = Color(0.08, 0.48, 0.66, 0.48)
		preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		preview_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_editor_surface.material_override = preview_material
	_editor_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_editor_surface.owner = null
	_editor_surface.mesh = null if river_only else _build_surface_mesh()
	_editor_outline_snapshot = outline.duplicate()
	_editor_depth_snapshot = max_depth
	_editor_ceiling_snapshot = ceiling_below_surface
	_editor_river_only_snapshot = river_only
	_sync_editor_preview_visibility()


func _update_editor_preview() -> void:
	if not is_instance_valid(_editor_surface):
		_initialize_editor_preview()
		return
	var depth_changed := not is_equal_approx(max_depth, _editor_depth_snapshot)
	var ceiling_changed := not is_equal_approx(ceiling_below_surface, _editor_ceiling_snapshot)
	var river_only_changed := river_only != _editor_river_only_snapshot
	if outline != _editor_outline_snapshot or depth_changed or ceiling_changed or river_only_changed:
		_editor_surface.mesh = null if river_only else _build_surface_mesh()
		_editor_outline_snapshot = outline.duplicate()
		_editor_depth_snapshot = max_depth
		_editor_ceiling_snapshot = ceiling_below_surface
		_editor_river_only_snapshot = river_only
		_sync_editor_preview_visibility()


func _sync_editor_preview_visibility() -> void:
	if _editor_surface != null:
		_editor_surface.visible = not river_only and ceiling_below_surface <= 0.0 and _editor_surface.mesh != null


func _sync_surface_visibility() -> void:
	if _surface != null:
		_surface.visible = not river_only and ceiling_below_surface <= 0.0


func get_profile() -> WaterProfile:
	return profile if profile != null else DEFAULT_PROFILE


func _remember_receiver(material: Object) -> void:
	for existing_ref in _receiver_refs:
		if existing_ref.get_ref() == material:
			return
	_receiver_refs.append(weakref(material))


func _update_receiver_uniforms() -> void:
	var retained: Array[WeakRef] = []
	for receiver_ref in _receiver_refs:
		var receiver: Object = receiver_ref.get_ref()
		if is_instance_valid(receiver) and (receiver is ShaderMaterial or receiver.has_method("set_shader_param")):
			_apply_caustic_parameters(receiver)
			retained.append(receiver_ref)
	_receiver_refs = retained
	if _surface_material != null:
		_apply_surface_profile()


func _apply_caustic_parameters(receiver: Object) -> void:
	var settings := get_profile()
	var point_count := 0 if river_only else mini(outline.size(), MAX_SHADER_OUTLINE_POINTS)
	var world_outline := PackedVector2Array()
	world_outline.resize(MAX_SHADER_OUTLINE_POINTS)
	var bounds := Vector4(INF, INF, -INF, -INF)
	for i in range(point_count):
		var local_point := outline[i]
		var world_point := global_transform * Vector3(local_point.x, 0.0, local_point.y)
		var point_xz := Vector2(world_point.x, world_point.z)
		world_outline[i] = point_xz
		bounds.x = minf(bounds.x, point_xz.x)
		bounds.y = minf(bounds.y, point_xz.y)
		bounds.z = maxf(bounds.z, point_xz.x)
		bounds.w = maxf(bounds.w, point_xz.y)
	if point_count < 1:
		bounds = Vector4.ZERO
	var parameters := {
		"water_outline_points": world_outline,
		"water_outline_count": point_count,
		"water_caustic_bounds": bounds,
		"water_plane_y": get_volume_ceiling_height(),
		"water_depth": maxf(max_depth - ceiling_below_surface, 0.01) * absf(global_transform.basis.y.y),
		"water_caustic_color": settings.caustic_color,
		"water_caustic_strength": settings.caustic_strength,
		"water_caustic_fringe_strength": settings.caustic_fringe_strength,
		"water_caustic_scale": settings.caustic_scale,
		"water_caustic_speed": settings.caustic_speed,
		"water_caustic_shore_fade": settings.caustic_shore_fade,
	}
	var river_map := _get_river_surface_map()
	parameters["water_uses_river_surface_map"] = not river_map.is_empty()
	if not river_map.is_empty():
		var rect: Rect2 = river_map["rect"]
		parameters["water_river_surface_rect"] = Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y)
		parameters["water_river_surface_map"] = river_map["texture"]
	for parameter_name in parameters:
		if receiver is ShaderMaterial:
			(receiver as ShaderMaterial).set_shader_parameter(parameter_name, parameters[parameter_name])
		else:
			receiver.call("set_shader_param", parameter_name, parameters[parameter_name])


func _get_river_surface_map() -> Dictionary:
	if not river_only or _river_surface == null or not _river_surface.has_water_volume():
		_mapped_river_mesh = null
		_river_map.clear()
		return _river_map
	if _mapped_river_mesh != _river_surface.mesh:
		_mapped_river_mesh = _river_surface.mesh
		_river_map = RiverSurfaceMap.build(
			_river_surface.get_river_surface_triangles_world(), _river_surface.get_outline_world_xz())
	return _river_map


func _get_ring_mesh() -> ArrayMesh:
	if _ripple_mesh == null:
		_ripple_mesh = _make_ring_mesh()
	return _ripple_mesh


func _make_ring_mesh() -> ArrayMesh:
	const SEGMENTS := 48
	const INNER_RADIUS := 0.965
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(SEGMENTS):
		var angle := TAU * float(i) / float(SEGMENTS)
		var direction := Vector2(cos(angle), sin(angle))
		vertices.append(Vector3(direction.x, 0.0, direction.y))
		vertices.append(Vector3(direction.x * INNER_RADIUS, 0.0, direction.y * INNER_RADIUS))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(Vector2(direction.x * 0.5 + 0.5, direction.y * 0.5 + 0.5))
		uvs.append(Vector2(direction.x * INNER_RADIUS * 0.5 + 0.5, direction.y * INNER_RADIUS * 0.5 + 0.5))
	for i in range(SEGMENTS):
		var a := i * 2
		var b := ((i + 1) % SEGMENTS) * 2
		indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var ring := ArrayMesh.new()
	ring.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return ring


func _get_bubble_mesh() -> SphereMesh:
	if _bubble_mesh == null:
		_bubble_mesh = SphereMesh.new()
		_bubble_mesh.radius = 0.5
		_bubble_mesh.height = 1.0
		_bubble_mesh.radial_segments = 8
		_bubble_mesh.rings = 4
	return _bubble_mesh


func _get_bubble_material() -> ShaderMaterial:
	if _bubble_material == null:
		_bubble_material = ShaderMaterial.new()
		_bubble_material.shader = BUBBLE_SHADER
	return _bubble_material


func _update_effects(delta: float) -> void:
	var ripple_kept: Array[Dictionary] = []
	for effect in _ripple_effects:
		var node := effect.get("node") as MeshInstance3D
		if not is_instance_valid(node):
			continue
		var age := float(effect.get("age", 0.0)) + delta
		var lifetime := 0.95
		if age >= lifetime:
			node.queue_free()
			continue
		var progress := age / lifetime
		var radius := float(effect.get("diameter", 1.0)) * 0.5 * (0.16 + 0.84 * progress)
		node.scale = Vector3(radius, 1.0, radius)
		var material := effect.get("material") as ShaderMaterial
		if material != null:
			material.set_shader_parameter("ring_alpha", 1.0 - progress)
		effect["age"] = age
		ripple_kept.append(effect)
	_ripple_effects = ripple_kept
	var bubble_kept: Array[Dictionary] = []
	for effect in _bubble_effects:
		var node := effect.get("node") as MeshInstance3D
		if not is_instance_valid(node):
			continue
		var age := float(effect.get("age", 0.0)) + delta
		var lifetime := 1.65
		var material := effect.get("material") as ShaderMaterial

		var progress := clampf(age / lifetime, 0.0, 1.0)
		var origin: Vector3 = effect.get("origin", Vector3.ZERO)
		var phase := float(effect.get("phase", 0.0))
		var speed := float(effect.get("speed", 1.0))
		var spread := smoothstep(0.0, 0.24, age)
		node.position = origin + Vector3(sin(phase + age * 2.1) * 0.055 * spread,
			age * speed, cos(phase + age * 1.8) * 0.045 * spread)
		var world := node.global_position
		var surface_y := get_surface_height_at(world)
		if not is_finite(surface_y):
			node.queue_free()
			continue
		var local_surface_y := to_local(Vector3(world.x, surface_y, world.z)).y
		var bubble_top := local_surface_y - ceiling_below_surface
		if age >= lifetime or node.position.y >= bubble_top - 0.012:
			node.queue_free()
			continue
		var pop := 1.0 - smoothstep(0.78, 1.0, progress)
		node.scale = Vector3.ONE * float(effect.get("size", 0.05)) * (1.0 + 0.25 * sin(age * 5.0)) * pop
		if material != null:
			material.set_shader_parameter("bubble_opacity", (1.0 - progress) * pop * smoothstep(0.015, 0.10, local_surface_y - node.position.y))
		effect["age"] = age
		bubble_kept.append(effect)
	_bubble_effects = bubble_kept





