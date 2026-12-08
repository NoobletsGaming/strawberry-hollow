@tool
extends EditorScenePostImport

## Post-import material binder for the Life Oak asset family.
## Assigns shared tileable PBR textures cleanly so multiple GLBs reuse one texture set.

const LIFE_OAK_TEX := "res://assets/environment/woodland/life_oak/textures/"

const MATERIAL_SPECS := {
	"M_LifeOakBarkBroad": {
		"prefix": "T_LifeOakBarkBroad",
		"roughness": 0.91,
		"normal_scale": 0.78,
		"albedo_tint": Color(1.0, 1.0, 1.0, 1.0),
	},
	"M_LifeOakBarkNear": {
		"prefix": "T_LifeOakBarkNear",
		"roughness": 0.87,
		"normal_scale": 0.72,
		"albedo_tint": Color(1.0, 1.0, 1.0, 1.0),
	},
	"M_LifeOakBarkWorn": {
		"prefix": "T_LifeOakBarkWorn",
		"roughness": 0.72,
		"normal_scale": 0.65,
		"albedo_tint": Color(1.0, 1.0, 1.0, 1.0),
	},
	"M_LifeOakMoss": {
		"prefix": "T_LifeOakMoss",
		"roughness": 0.94,
		"normal_scale": 0.62,
		"albedo_tint": Color(1.0, 1.0, 1.0, 1.0),
	},
	"M_LifeOakCanopy": {
		"prefix": "T_LifeOakCanopy",
		"roughness": 0.86,
		"normal_scale": 0.56,
		"albedo_tint": Color(1.0, 1.0, 1.0, 1.0),
	},
	"M_LifeOakDistant": {
		"prefix": "",
		"roughness": 0.95,
		"normal_scale": 0.0,
		"albedo_tint": Color(0.34, 0.40, 0.37, 1.0),
	},
	"M_LifeOakVeinWarm": {
		"prefix": "",
		"roughness": 0.68,
		"normal_scale": 0.0,
		"albedo_tint": Color(0.76, 0.56, 0.28, 1.0),
	},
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
	m.albedo_color = spec["albedo_tint"]
	m.roughness = float(spec["roughness"])
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.metallic_specular = 0.24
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
	var path := LIFE_OAK_TEX + file_name
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		push_warning("Missing Life Oak texture: %s" % path)
		return null
	img.generate_mipmaps(is_normal)
	var tex := ImageTexture.create_from_image(img)
	tex.resource_path = path
	return tex
