extends StaticBody3D
## The imported root stays rigid. Only the free cloth tails receive flutter.

const BARK := preload("res://features/environment/catching_root/bark_grain.gdshader")
const FLUTTER := preload("res://features/environment/catching_root/ribbon_flutter.gdshader")

@export_range(0.0, 1.0) var grain_strength := 0.55
@export_range(0.0, 0.003, 0.00005, "suffix:m") var relief_m := 0.0012

# Keep the shared overrides alive for the lifetime of the scene. All bark
# meshes using the same imported material share one shader material.
var _materials: Dictionary = {}


func _ready() -> void:
	for child in find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var is_tail := "Ribbon_LongTail" in str(mesh.name) or "Ribbon_ShortTail" in str(mesh.name)
		for surface in mesh.get_surface_override_material_count():
			var original := mesh.get_active_material(surface) as BaseMaterial3D
			if original == null:
				continue
			if not is_tail and not ("weathered oak bark" in original.resource_name.to_lower()):
				continue
			var key := original.get_instance_id()
			if not _materials.has(key):
				_materials[key] = _make_material(original, is_tail)
			mesh.set_surface_override_material(surface, _materials[key] as ShaderMaterial)


func _make_material(original: BaseMaterial3D, is_tail: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FLUTTER if is_tail else BARK
	material.set_shader_parameter("base_color", original.albedo_color)
	material.set_shader_parameter("use_vertex_color", original.vertex_color_use_as_albedo)
	material.set_shader_parameter("roughness", original.roughness)
	if is_tail:
		material.set_shader_parameter("metallic", original.metallic)
		if original.albedo_texture != null:
			material.set_shader_parameter("has_texture", true)
			material.set_shader_parameter("base_texture", original.albedo_texture)
	else:
		material.set_shader_parameter("grain_strength", grain_strength)
		material.set_shader_parameter("relief_m", relief_m)
	return material
