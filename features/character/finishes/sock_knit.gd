extends RefCounted
## Supply cylindrical UVs for the imported socks. The original mesh has no
## UVs, so a triplanar weave changes direction on the side of the ankle.

const FIBRES := preload("res://features/character/finishes/fibre_maps.gd")
static var _meshes: Dictionary = {}

static func apply(visual: Node3D) -> void:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty(): return
	var rig := rigs[0] as Skeleton3D
	if rig == null: return
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or not part.mesh is ArrayMesh: continue
		var source := part.mesh as ArrayMesh
		if source.get_blend_shape_count() != 0: continue
		var is_sock := false
		var materials: Array[Material] = []
		for surface in source.get_surface_count():
			var mat := part.get_active_material(surface)
			materials.append(mat)
			if mat != null and "everyday socks" in mat.resource_name.to_lower(): is_sock = true
		if not is_sock: continue
		var to_rig := rig.global_transform.affine_inverse() * part.global_transform
		var key := "%s:%s" % [source.get_instance_id(), to_rig]
		var mesh: ArrayMesh = _meshes.get(key)
		if mesh == null:
			mesh = _cylindrical_mesh(source, to_rig)
			if mesh == null: continue
			_meshes[key] = mesh
		part.mesh = mesh
		for surface in materials.size():
			var mat := materials[surface] as StandardMaterial3D
			if mat == null or not "everyday socks" in mat.resource_name.to_lower():
				if mat != null: part.set_surface_override_material(surface, mat)
				continue
			var knit := mat.duplicate() as StandardMaterial3D
			knit.resource_name = mat.resource_name
			knit.uv1_triplanar = false
			knit.normal_enabled = true
			knit.normal_texture = FIBRES.rib_normal()
			knit.normal_scale = .65
			knit.albedo_texture = FIBRES.rib_colour()
			part.set_surface_override_material(surface, knit)

static func _cylindrical_mesh(source: ArrayMesh, to_rig: Transform3D) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	var to_mesh := to_rig.basis.inverse()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: return null
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals := PackedVector3Array()
		if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array: normals = arrays[Mesh.ARRAY_NORMAL]
		var uv := PackedVector2Array()
		var tangents := PackedFloat32Array()
		for i in vertices.size():
			var p := to_rig * vertices[i]
			var center_x := .092 if p.x >= 0. else -.092
			# The seam is at the front, underneath the tongue.
			var angle := atan2(p.x - center_x, -(p.z + .005))
			uv.append(Vector2(angle / TAU * 2., p.y * 12.))
			var tangent := (to_mesh * Vector3(cos(angle), 0., sin(angle))).normalized()
			var handed := -1.
			if i < normals.size():
				tangent = tangent.slide(normals[i]).normalized()
				var up := (to_mesh * Vector3.UP).normalized()
				handed = 1. if normals[i].cross(tangent).dot(up) >= 0. else -1.
			tangents.append(tangent.x)
			tangents.append(tangent.y)
			tangents.append(tangent.z)
			tangents.append(handed)
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TANGENT] = tangents
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	return result
