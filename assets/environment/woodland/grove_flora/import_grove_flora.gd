@tool
extends EditorScenePostImport

## Post-import material binder for the Grove Flora asset family (PLANT01-06, 09-12).

const FLORA_TEX := "res://assets/environment/woodland/grove_flora/textures/"

const MATERIAL_SPECS := {
	"M_GroveFloraLeaf": {"prefix": "T_GroveFloraLeaf", "roughness": 0.72, "normal_scale": 0.65, "albedo": Color(1, 1, 1, 1), "cull_disabled": true},
	"M_GroveFloraLeafDry": {"prefix": "T_GroveFloraLeafDry", "roughness": 0.86, "normal_scale": 0.70, "albedo": Color(1, 1, 1, 1), "cull_disabled": true},
	"M_GroveFloraBerry": {"prefix": "T_GroveFloraBerry", "roughness": 0.50, "normal_scale": 0.78, "albedo": Color(1, 1, 1, 1), "cull_disabled": false},
	"M_GroveFloraHusk": {"prefix": "T_GroveFloraHusk", "roughness": 0.84, "normal_scale": 0.72, "albedo": Color(1, 1, 1, 1), "cull_disabled": false},
	"M_GroveFloraHuskInner": {"prefix": "", "roughness": 0.58, "normal_scale": 0.0, "albedo": Color(0.88, 0.80, 0.65, 1), "cull_disabled": false},
	"M_GroveFloraFungi": {"prefix": "T_GroveFloraFungi", "roughness": 0.68, "normal_scale": 0.55, "albedo": Color(1, 1, 1, 1), "cull_disabled": false},
	"M_GroveFloraGills": {"prefix": "", "roughness": 0.84, "normal_scale": 0.0, "albedo": Color(0.90, 0.84, 0.72, 1), "cull_disabled": false},
	"M_GroveFloraBud": {"prefix": "T_GroveFloraBud", "roughness": 0.86, "normal_scale": 0.68, "albedo": Color(1, 1, 1, 1), "cull_disabled": false},
	"M_GroveFloraBudInner": {"prefix": "", "roughness": 0.88, "normal_scale": 0.0, "albedo": Color(0.94, 0.89, 0.83, 1), "cull_disabled": false},
	"M_GroveFloraPetalWhite": {"prefix": "", "roughness": 0.62, "normal_scale": 0.0, "albedo": Color(0.96, 0.94, 0.88, 1), "cull_disabled": true},
	"M_GroveFloraTassel": {"prefix": "", "roughness": 0.78, "normal_scale": 0.0, "albedo": Color(0.83, 0.75, 0.36, 1), "cull_disabled": false},
	"M_GroveFloraBellLav": {"prefix": "", "roughness": 0.68, "normal_scale": 0.0, "albedo": Color(0.64, 0.54, 0.82, 1), "cull_disabled": true},
	"M_GroveFloraBellLining": {"prefix": "", "roughness": 0.74, "normal_scale": 0.0, "albedo": Color(0.88, 0.84, 0.95, 1), "cull_disabled": true},
	"M_GroveFloraDew": {"prefix": "", "roughness": 0.06, "normal_scale": 0.0, "albedo": Color(0.76, 0.90, 0.94, 1), "cull_disabled": false, "spec": 0.62},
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
	if bool(spec.get("cull_disabled", false)):
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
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
	var path := FLORA_TEX + file_name
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		return null
	img.generate_mipmaps(is_normal)
	return ImageTexture.create_from_image(img)
