extends RefCounted

const BASE_MATERIAL := preload("res://addons/simplegrasstextured/materials/grass.tres")
const TINT_SHADER: Shader = preload("res://features/vegetation/reactive_grass/reactive_grass_tinted.gdshader")
const MATERIAL_SETTINGS: Array[StringName] = [
	&"albedo",
	&"texture_albedo",
	&"alpha_scissor_threshold",
	&"light_mode",
	&"specular",
	&"scale_h",
	&"scale_w",
	&"scale_var",
	&"grass_strength",
	&"interactive_level_xz",
	&"interactive_level_y",
]


static func make_tinted_material(style: Object) -> ShaderMaterial:
	var material := BASE_MATERIAL.duplicate() as ShaderMaterial
	for setting in MATERIAL_SETTINGS:
		material.set_shader_parameter(setting, style.get(setting))
	return _replace_shader(material)


static func apply_tint(grass: MultiMeshInstance3D) -> ShaderMaterial:
	var material := grass.material_override as ShaderMaterial
	if material == null:
		material = BASE_MATERIAL.duplicate() as ShaderMaterial
	else:
		material = material.duplicate() as ShaderMaterial
	if material.shader != TINT_SHADER:
		material = _replace_shader(material)
	else:
		material.set_shader_parameter("interactive_mode", grass.get("interactive"))
	grass.material_override = material
	# SimpleGrassTextured writes its uniforms through this private material.
	# Point it at the same resource so its interactive toggle updates our shader.
	if grass.get_script() != null:
		grass.set("_material", material)
	return material


static func _replace_shader(material: ShaderMaterial) -> ShaderMaterial:
	var values: Dictionary[StringName, Variant] = {}
	for property in material.shader.get_shader_uniform_list():
		var uniform_name := StringName(property["name"])
		values[uniform_name] = material.get_shader_parameter(uniform_name)
	material.shader = TINT_SHADER
	for uniform_name in values:
		material.set_shader_parameter(uniform_name, values[uniform_name])
	material.set_shader_parameter("interactive_mode", false)
	return material
