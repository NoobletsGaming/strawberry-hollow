@tool
extends Node3D
class_name RiverWaterfall3D

const DEFAULT_PROFILE: WaterProfile = preload("res://features/water/profiles/default_water_profile.tres")
const CURTAIN_SHADER: Shader = preload("res://features/water/shaders/river_waterfall.gdshader")
const PREVIEW_ROOT_NAME: StringName = &"RiverWaterfallPreview"
const MINIMUM_DROP: float = 0.35
const MINIMUM_XZ_SPAN: float = 0.01
const CURTAIN_COLUMNS: int = 8
const CURTAIN_ROWS: int = 12
const IMPACT_LENGTH: float = 0.55
const POINT_EPSILON: float = 0.0001

## Ordered river section at the waterfall lip. Paths are relative to this node.
@export var upstream_path: NodePath

## Immediately following river section at the landing waterline. Paths are relative to this node.
@export var downstream_path: NodePath

## Scales the curtain's fullness through its middle while keeping both bank edges joined.
@export_range(0.5, 1.5, 0.01, "or_greater") var width_scale: float = 1.0:
	set(value):
		width_scale = maxf(value, 0.5)
		_request_preview_refresh()

var _preview_root: Node3D
var _last_signature: String = ""
static var _spray_texture: ImageTexture


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		set_process(true)


func _ready() -> void:
	refresh_preview()
	set_process(Engine.is_editor_hint())


func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		return
	var signature := _make_signature()
	if signature != _last_signature:
		refresh_preview()


## Returns the selected upper section when it is a RiverSection3D sibling.
func get_upstream_section() -> RiverSection3D:
	if upstream_path.is_empty():
		return null
	var section := get_node_or_null(upstream_path) as RiverSection3D
	return section if is_instance_valid(section) and section.get_parent() == get_parent() else null


## Returns the selected lower section when it is a RiverSection3D sibling.
func get_downstream_section() -> RiverSection3D:
	if downstream_path.is_empty():
		return null
	var section := get_node_or_null(downstream_path) as RiverSection3D
	return section if is_instance_valid(section) and section.get_parent() == get_parent() else null


## True only when the saved sections form a descending, adjacent, measurable drop.
func is_valid_drop() -> bool:
	return get_validation_message().is_empty()


## Empty when valid; otherwise describes why the editor preview is unavailable.
func get_validation_message() -> String:
	var upstream := get_upstream_section()
	var downstream := get_downstream_section()
	if upstream == null or downstream == null:
		return "Choose upstream and downstream RiverSection3D siblings."
	if upstream == downstream:
		return "The waterfall needs two different river sections."
	var placement := get_parent()
	if placement == null or not placement.has_method("get_sections") or not placement.has_method("get_bank_positions"):
		return "The waterfall must be a direct child of a river placement."
	var sections: Array = placement.call("get_sections")
	var upstream_index := sections.find(upstream)
	var downstream_index := sections.find(downstream)
	if upstream_index < 0 or downstream_index != upstream_index + 1:
		return "The selected river sections must be adjacent and ordered downstream."
	if upstream_index == 0 or downstream_index >= sections.size() - 1:
		return "Add a river section before the lip and after the landing so both reaches remain connected."
	var drop_height := upstream.global_position.y - downstream.global_position.y
	if not is_finite(drop_height) or drop_height < MINIMUM_DROP:
		return "The upper waterline must be at least %.2f m above the landing." % MINIMUM_DROP
	var horizontal_span := _horizontal_distance(upstream.global_position, downstream.global_position)
	if not is_finite(horizontal_span) or horizontal_span <= MINIMUM_XZ_SPAN:
		return "Give the lip and landing a small, non-zero XZ span so the water footprint is resolvable."
	var upstream_edges := _section_edges(placement, upstream_index, upstream)
	var downstream_edges := _section_edges(placement, downstream_index, downstream)
	if upstream_edges.size() < 2 or downstream_edges.size() < 2:
		return "The river placement could not resolve both bank pairs."
	if _edge_width(upstream_edges) <= POINT_EPSILON or _edge_width(downstream_edges) <= POINT_EPSILON:
		return "The waterfall needs a non-zero width at both sections."
	return ""


## Compatible with RiverPlacement3D's diagnostics hook.
func get_drop_validation_error() -> String:
	return get_validation_message()


## World-space lip and landing corners. The names preserve the path's left/right banks.
func get_face_corners() -> Dictionary:
	if not get_validation_message().is_empty():
		return {}
	var placement := get_parent()
	var sections: Array = placement.call("get_sections")
	var upstream := get_upstream_section()
	var downstream := get_downstream_section()
	var upstream_index := sections.find(upstream)
	var downstream_index := sections.find(downstream)
	var upstream_edges := _section_edges(placement, upstream_index, upstream)
	var downstream_edges := _section_edges(placement, downstream_index, downstream)
	return {
		"upstream_left": Vector3(upstream_edges[0].x, upstream.global_position.y, upstream_edges[0].z),
		"upstream_right": Vector3(upstream_edges[1].x, upstream.global_position.y, upstream_edges[1].z),
		"downstream_left": Vector3(downstream_edges[0].x, downstream.global_position.y, downstream_edges[0].z),
		"downstream_right": Vector3(downstream_edges[1].x, downstream.global_position.y, downstream_edges[1].z),
	}


## Projected river strip between the lip and landing, shared with water-query masking.
func get_projected_gap_outline() -> PackedVector2Array:
	var corners := get_face_corners()
	if corners.is_empty():
		return PackedVector2Array()
	var result := PackedVector2Array()
	for key in [&"upstream_left", &"upstream_right", &"downstream_right", &"downstream_left"]:
		var point: Vector3 = corners[key]
		result.append(Vector2(point.x, point.z))
	return result


## True inside or on the projected waterfall gap, allowing water queries to skip it.
func contains_projected_gap_xz(world_position: Vector3) -> bool:
	var polygon := get_projected_gap_outline()
	if polygon.size() < 3:
		return false
	var point := Vector2(world_position.x, world_position.z)
	if Geometry2D.is_point_in_polygon(point, polygon):
		return true
	for index in polygon.size():
		var start := polygon[index]
		var finish := polygon[(index + 1) % polygon.size()]
		if Geometry2D.get_closest_point_to_segment(point, start, finish).distance_to(point) <= POINT_EPSILON:
			return true
	return false


## Editor and runtime use the same derived mesh. Generated children are transient and collider-free.
func refresh_preview() -> void:
	_last_signature = _make_signature()
	_clear_preview()
	if not is_valid_drop():
		return
	var corners := get_face_corners()
	if corners.is_empty():
		return
	_preview_root = Node3D.new()
	_preview_root.name = PREVIEW_ROOT_NAME
	add_child(_preview_root)
	_preview_root.owner = null
	_build_curtain(corners)
	_build_impact_foam(corners)
	_build_spray(corners)


## Stable lightweight editor status for a placement dock or inspector plugin.
func get_preview_state() -> Dictionary:
	var reason := get_validation_message()
	var result: Dictionary = {"valid": reason.is_empty(), "message": reason}
	if not reason.is_empty():
		return result
	var corners := get_face_corners()
	var upstream := get_upstream_section()
	var downstream := get_downstream_section()
	result["corners"] = corners
	result["drop_height"] = upstream.global_position.y - downstream.global_position.y
	result["horizontal_span"] = _horizontal_distance(upstream.global_position, downstream.global_position)
	result["width_scale"] = width_scale
	return result


func _request_preview_refresh() -> void:
	if Engine.is_editor_hint() and is_inside_tree():
		refresh_preview()


func _clear_preview() -> void:
	if is_instance_valid(_preview_root):
		remove_child(_preview_root)
		_preview_root.free()
	_preview_root = null


func _section_edges(placement: Node, section_index: int, section: RiverSection3D) -> Array[Vector3]:
	var edges: Array[Vector3] = []
	if placement.has_method("get_bank_positions"):
		var supplied: Array = placement.call("get_bank_positions", section_index)
		if supplied.size() >= 2 and supplied[0] is Vector3 and supplied[1] is Vector3:
			edges.append(supplied[0])
			edges.append(supplied[1])
			return edges
	var upstream := get_upstream_section()
	var downstream := get_downstream_section()
	if upstream == null or downstream == null:
		return edges
	var direction := Vector2(downstream.global_position.x - upstream.global_position.x,
		downstream.global_position.z - upstream.global_position.z)
	if direction.length_squared() <= POINT_EPSILON * POINT_EPSILON:
		return edges
	direction = direction.normalized()
	var left_normal := Vector2(direction.y, -direction.x)
	var point := section.global_position
	edges.append(point + Vector3(left_normal.x * section.left_width, 0.0, left_normal.y * section.left_width))
	edges.append(point - Vector3(left_normal.x * section.right_width, 0.0, left_normal.y * section.right_width))
	return edges


func _edge_width(edges: Array[Vector3]) -> float:
	if edges.size() < 2:
		return 0.0
	return Vector2(edges[0].x - edges[1].x, edges[0].z - edges[1].z).length()


func _horizontal_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(b.x - a.x, b.z - a.z).length()


func _build_curtain(corners: Dictionary) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(CURTAIN_ROWS):
		var v0 := float(row) / float(CURTAIN_ROWS)
		var v1 := float(row + 1) / float(CURTAIN_ROWS)
		for column in range(CURTAIN_COLUMNS):
			var u0 := float(column) / float(CURTAIN_COLUMNS)
			var u1 := float(column + 1) / float(CURTAIN_COLUMNS)
			var a := _curtain_point(corners, u0, v0)
			var b := _curtain_point(corners, u1, v0)
			var c := _curtain_point(corners, u0, v1)
			var d := _curtain_point(corners, u1, v1)
			_add_uv_triangle(surface, a, Vector2(u0, v0), b, Vector2(u1, v0), c, Vector2(u0, v1))
			_add_uv_triangle(surface, b, Vector2(u1, v0), d, Vector2(u1, v1), c, Vector2(u0, v1))
	surface.generate_normals()
	var mesh := surface.commit() as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var instance := MeshInstance3D.new()
	instance.name = "WaterCurtain"
	instance.mesh = mesh
	instance.material_override = _make_material(false, 1.3)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.extra_cull_margin = 2.0
	_preview_root.add_child(instance)
	instance.owner = null


func _curtain_point(corners: Dictionary, u: float, v: float) -> Vector3:
	var top_left: Vector3 = corners["upstream_left"]
	var top_right: Vector3 = corners["upstream_right"]
	var bottom_left: Vector3 = corners["downstream_left"]
	var bottom_right: Vector3 = corners["downstream_right"]
	var left := top_left.lerp(bottom_left, v)
	var right := top_right.lerp(bottom_right, v)
	var point := left.lerp(right, u)
	var center := left.lerp(right, 0.5)
	var interior_fullness := 1.0 + (width_scale - 1.0) * sin(PI * v)
	point = center + (point - center) * interior_fullness
	return to_local(point)


func _build_impact_foam(corners: Dictionary) -> void:
	var upstream := get_upstream_section()
	var downstream := get_downstream_section()
	var direction := Vector2(downstream.global_position.x - upstream.global_position.x,
		downstream.global_position.z - upstream.global_position.z).normalized()
	var flow := Vector3(direction.x, 0.0, direction.y)
	var left: Vector3 = corners["downstream_left"]
	var right: Vector3 = corners["downstream_right"]
	var left_end := left + flow * IMPACT_LENGTH
	var right_end := right + flow * IMPACT_LENGTH
	left.y += 0.05
	right.y += 0.05
	left_end.y += 0.05
	right_end.y += 0.05
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_uv_triangle(surface, to_local(left), Vector2(0.0, 0.0), to_local(right), Vector2(1.0, 0.0),
		to_local(left_end), Vector2(0.0, 1.0))
	_add_uv_triangle(surface, to_local(right), Vector2(1.0, 0.0), to_local(right_end), Vector2(1.0, 1.0),
		to_local(left_end), Vector2(0.0, 1.0))
	surface.generate_normals()
	var mesh := surface.commit() as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var instance := MeshInstance3D.new()
	instance.name = "ImpactFoam"
	instance.mesh = mesh
	instance.material_override = _make_material(true, 1.8)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.extra_cull_margin = 0.5
	_preview_root.add_child(instance)
	instance.owner = null


func _build_spray(corners: Dictionary) -> void:
	var left: Vector3 = corners["downstream_left"]
	var right: Vector3 = corners["downstream_right"]
	var landing_center := (left + right) * 0.5
	landing_center.y += 0.055
	var particles := GPUParticles3D.new()
	particles.name = "BoundedSpray"
	particles.amount = 28
	particles.lifetime = 0.90
	particles.preprocess = 0.90
	particles.randomness = 0.88
	particles.explosiveness = 0.0
	particles.emitting = true
	particles.position = to_local(landing_center)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var local_center: Vector3 = particles.position
	particles.visibility_aabb = AABB(local_center - Vector3(3.0, 2.0, 3.0), Vector3(6.0, 4.0, 6.0))
	particles.draw_pass_1 = _make_spray_mesh()
	particles.process_material = _make_spray_process_material()
	_preview_root.add_child(particles)
	particles.owner = null


func _make_spray_mesh() -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.15, 0.15)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	material.albedo_texture = _get_spray_texture()
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.90)
	material.emission_enabled = true
	material.emission = DEFAULT_PROFILE.foam_color
	material.emission_energy_multiplier = 0.08
	mesh.material = material
	return mesh


func _get_spray_texture() -> ImageTexture:
	if is_instance_valid(_spray_texture):
		return _spray_texture
	const texture_size: int = 32
	var image := Image.create(texture_size, texture_size, true, Image.FORMAT_RGBA8)
	for y in texture_size:
		for x in texture_size:
			var point := Vector2((float(x) + 0.5) / float(texture_size) * 2.0 - 1.0,
				(float(y) + 0.5) / float(texture_size) * 2.0 - 1.0)
			var radius := point.length()
			var alpha := 1.0 - smoothstep(0.50, 0.98, radius)
			alpha *= 0.92 + 0.08 * smoothstep(0.10, 0.62, 1.0 - radius)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	image.generate_mipmaps()
	_spray_texture = ImageTexture.create_from_image(image)
	return _spray_texture


func _make_spray_process_material() -> ParticleProcessMaterial:
	var material := ParticleProcessMaterial.new()
	material.direction = Vector3.UP
	material.spread = 50.0
	material.initial_velocity_min = 0.55
	material.initial_velocity_max = 1.25
	material.gravity = Vector3(0.0, -1.35, 0.0)
	material.scale_min = 0.70
	material.scale_max = 1.35
	material.color = DEFAULT_PROFILE.foam_color
	return material


func _make_material(impact_mode: bool, speed: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = CURTAIN_SHADER
	material.resource_local_to_scene = true
	material.set_shader_parameter("impact_mode", impact_mode)
	material.set_shader_parameter("spray_mode", false)
	material.set_shader_parameter("flow_speed", speed)
	material.set_shader_parameter("shallow_color", DEFAULT_PROFILE.shallow_color)
	material.set_shader_parameter("deep_color", DEFAULT_PROFILE.deep_color)
	material.set_shader_parameter("foam_color", DEFAULT_PROFILE.foam_color)
	return material


func _add_uv_triangle(surface: SurfaceTool, a: Vector3, uv_a: Vector2, b: Vector3, uv_b: Vector2,
		c: Vector3, uv_c: Vector2) -> void:
	surface.set_uv(uv_a)
	surface.add_vertex(a)
	surface.set_uv(uv_b)
	surface.add_vertex(b)
	surface.set_uv(uv_c)
	surface.add_vertex(c)


func _make_signature() -> String:
	var parts := PackedStringArray([str(upstream_path), str(downstream_path), str(width_scale)])
	var upstream := get_upstream_section()
	var downstream := get_downstream_section()
	if upstream != null:
		parts.append("up:%s:%s:%s" % [upstream.global_transform, upstream.left_width, upstream.right_width])
	if downstream != null:
		parts.append("down:%s:%s:%s" % [downstream.global_transform, downstream.left_width, downstream.right_width])
	var placement := get_parent()
	if placement != null:
		parts.append("parent:%s" % placement.global_transform)
	return "|".join(parts)
