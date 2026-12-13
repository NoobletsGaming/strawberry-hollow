@tool
extends EditorScenePostImport

const VERTEX_COLORED_MATERIALS := ["Chibi Skin", "Hazelnut satin"]


func _post_import(scene: Node) -> Object:
	# Godot 4.7 imports glTF vertex colors without enabling their albedo contribution.
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh as ArrayMesh
		if mesh == null:
			continue
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface) as StandardMaterial3D
			if material != null and material.resource_name in VERTEX_COLORED_MATERIALS:
				if mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR:
					material.vertex_color_use_as_albedo = true
					material.vertex_color_is_srgb = false
	return scene
