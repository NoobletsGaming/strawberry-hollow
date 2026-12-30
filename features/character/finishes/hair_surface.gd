extends RefCounted
## Keep the native painted hair palette on UV1. A second, rest-space projection
## carries a gentle strand and copper arc finish with the moving head and tuft.

const SURFACES := preload("res://features/character/finishes/garment_weave.gd")
static var _meshes: Dictionary = {}

static func apply(visual: Node3D) -> void:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty(): return
	var rig := rigs[0] as Skeleton3D
	if rig == null: return
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or not part.mesh is ArrayMesh or part.material_override != null: continue
		var source := part.mesh as ArrayMesh
		if source.get_blend_shape_count() != 0: continue
		var selected: Dictionary = {}
		var overrides: Array[Material] = []
		for surface in source.get_surface_count():
			overrides.append(part.get_surface_override_material(surface))
			var mat := part.get_active_material(surface) as StandardMaterial3D
			if mat == null or not "hero chestnut" in mat.resource_name.to_lower(): continue
			if mat.normal_enabled or mat.detail_enabled: continue
			var arrays := source.surface_get_arrays(surface)
			if not SURFACES._has_uv2(arrays): selected[surface] = 3
		if selected.is_empty(): continue
		var to_rig := SURFACES.relative_to(rig, visual).affine_inverse() * SURFACES.relative_to(part, visual)
		var key := "%s:%s:%s" % [source.get_instance_id(), to_rig, selected]
		var mesh: ArrayMesh = _meshes.get(key)
		if mesh == null:
			mesh = SURFACES.project(source, selected, to_rig)
			if mesh == null: continue
			_meshes[key] = mesh
		part.mesh = mesh
		for surface in overrides.size():
			if overrides[surface] != null: part.set_surface_override_material(surface, overrides[surface])
