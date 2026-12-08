@tool
extends EditorScenePostImport

## Post-import material binder for the Handmade Grove Props asset family (SET01-07).

const PROPS_TEX := "res://assets/environment/grove_props/textures/"

const MATERIAL_SPECS := {
	"M_GrovePropsWood": {"prefix": "T_GrovePropsWood", "roughness": 0.80, "normal_scale": 0.68, "albedo": Color(1, 1, 1, 1)},
	"M_GrovePropsWeave": {"prefix": "T_GrovePropsWeave", "roughness": 0.86, "normal_scale": 0.72, "albedo": Color(1, 1, 1, 1)},
	"M_GrovePropsKnit": {"prefix": "T_GrovePropsKnit", "roughness": 0.92, "normal_scale": 0.60, "albedo": Color(1, 1, 1, 1)},
	"M_GrovePropsKnitSage": {"prefix": "", "roughness": 0.92, "normal_scale": 0.0, "albedo": Color(0.48, 0.58, 0.42, 1)},
	"M_GrovePropsWetMark": {"prefix": "", "roughness": 0.14, "normal_scale": 0.0, "albedo": Color(0.20, 0.14, 0.10, 1), "spec": 0.52},
	"M_GrovePropsSilk": {"prefix": "", "roughness": 0.42, "normal_scale": 0.0, "albedo": Color(0.76, 0.80, 0.78, 1), "spec": 0.32},
	"M_GrovePropsDew": {"prefix": "", "roughness": 0.06, "normal_scale": 0.0, "albedo": Color(0.76, 0.90, 0.94, 1), "spec": 0.62},
}


func _post_import(scene: Node) -> Object:
	var cache := {}
	for slot_name: String in MATERIAL_SPECS:
		cache[slot_name] = _build_material(slot_name, MATERIAL_SPECS[slot_name])
	_apply(scene, cache)
	return scene


func _apply(node: Node, cache: Dictionary) -> void:
	if node is MeshInstance3D and node.mesh is ArrayMesh:
		var mesh := node.mesh as ArrayMesh
		for idx in mesh.get_surface_count():
			var mat := mesh.surface_get_material(idx)
			if mat != null and cache.has(mat.resource_name):
				mesh.surface_set_material(idx, cache[mat.resource_name])
	for child in node.get_children():
		_apply(child, cache)


func _build_material(slot_name: String, spec: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = slot_name
	m.albedo_color = spec["albedo"]
	m.roughness = float(spec["roughness"])
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.metallic_specular = float(spec.get("spec", 0.24))
	var prefix: String = spec["prefix"]
	if not prefix.is_empty():
		m.albedo_texture = _load_tex("%s_BaseColor.png" % prefix, false)
		var norm := _load_tex("%s_NormalGL.png" % prefix, true)
		if norm != null:
			m.normal_enabled = true
			m.normal_texture = norm
			m.normal_scale = float(spec["normal_scale"])
		var rough := _load_tex("%s_Roughness.png" % prefix, false)
		if rough != null:
			m.roughness_texture = rough
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return m


func _load_tex(file_name: String, is_normal: bool) -> Texture2D:
	var path := PROPS_TEX + file_name
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	img.generate_mipmaps(is_normal)
	return ImageTexture.create_from_image(img)
