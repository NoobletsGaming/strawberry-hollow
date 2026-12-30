extends RefCounted
## Apply after the fairy has entered the tree and its palette has been set.
## Geometry, skinning, blend shapes, textures and animation remain native.

const LEAF_SHADER := preload("res://features/character/finishes/pip_leaf.gdshader")

static func apply(fairy: Node) -> void:
	var finishes: Dictionary = {}
	for child in fairy.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or part.material_override != null:
			continue
		for surface in part.mesh.get_surface_count():
			var source := part.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var id := source.get_instance_id()
			if not finishes.has(id):
				finishes[id] = _finish(source)
			var result := finishes[id] as Material
			if result != null and result != source:
				part.set_surface_override_material(surface, result)

static func _finish(source: StandardMaterial3D) -> Material:
	var label := source.resource_name.to_lower()
	if "forest_fairywings" in label and source.albedo_texture != null:
		var wing := ShaderMaterial.new()
		wing.resource_name = source.resource_name
		wing.shader = LEAF_SHADER
		wing.set_shader_parameter("leaf_texture", source.albedo_texture)
		wing.set_shader_parameter("base_color", source.albedo_color)
		return wing
	var hair := "hairsage" in label
	var skin := "pip_skin" in label
	var eye := "eyedark" in label or "amethyst" in label or "skylight" in label
	var silk := "dresscream" in label or "lemon silk" in label or "woven leaves" in label
	var veins := "leaf veins" in label
	if not (hair or skin or eye or silk or veins):
		return source
	var result := source.duplicate() as StandardMaterial3D
	result.resource_name = source.resource_name
	if hair:
		# Pip uses a palette row for UVs. Its sculpted locks carry the form.
		result.roughness = 0.57
		result.metallic_specular = 0.23
		result.anisotropy_enabled = false
		result.clearcoat_enabled = true
		result.clearcoat = 0.025
		result.clearcoat_roughness = 0.52
	elif skin:
		result.roughness = 0.56
	elif eye:
		result.roughness = 0.19
		result.clearcoat_enabled = true
		result.clearcoat = 0.26
		result.clearcoat_roughness = 0.15
	elif silk:
		# Soft petal highlights retain the painted palette and native relief.
		result.roughness = 0.72 if "lemon silk" in label else 0.82
		result.metallic_specular = 0.24
		result.backlight_enabled = true
		result.backlight = Color(0.12, 0.075, 0.025) if "lemon silk" in label else Color(0.06, 0.08, 0.025)
	elif veins:
		result.roughness = 0.64
	return result
