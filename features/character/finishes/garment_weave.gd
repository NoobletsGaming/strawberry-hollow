extends RefCounted
## Supply stable UVs to the native hoodie and shorts. The rest-space projection
## lives on a private mesh, so the knit follows the skin. Palette UVs stay on
## UV1 and the weave uses UV2. No vertex or skin data is changed.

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
		# Facial blend shapes are never changed by this finish.
		if source.get_blend_shape_count() != 0: continue
		var selected: Dictionary = {}
		var overrides: Array[Material] = []
		for surface in source.get_surface_count():
			overrides.append(part.get_surface_override_material(surface))
			var mat := part.get_active_material(surface) as StandardMaterial3D
			if mat == null: continue
			var label := mat.resource_name.to_lower()
			if not ("hoodie" in label or "shorts | lavender" in label or "shorts | turned lavender hem" in label): continue
			var arrays := source.surface_get_arrays(surface)
			if mat.albedo_texture != null:
				# A one-row palette can carry painted shadows. Keep those coordinates
				# and place the knit on the otherwise unused second UV channel.
				if not mat.detail_enabled and not mat.normal_enabled and not _has_uv2(arrays):
					selected[surface] = 2
			elif not _has_uv(arrays):
				selected[surface] = 1
		if selected.is_empty(): continue
		var to_rig := relative_to(rig, visual).affine_inverse() * relative_to(part, visual)
		var key := "%s:%s:%s" % [source.get_instance_id(), to_rig, selected]
		var mesh: ArrayMesh = _meshes.get(key)
		if mesh == null:
			mesh = project(source, selected, to_rig)
			if mesh == null: continue
			_meshes[key] = mesh
		part.mesh = mesh
		for surface in overrides.size():
			if overrides[surface] != null: part.set_surface_override_material(surface, overrides[surface])

static func uses_detail(part: MeshInstance3D, surface: int) -> bool:
	if part.mesh == null or not part.mesh.has_meta("weave_detail"):
		return false
	var surfaces: Dictionary = part.mesh.get_meta("weave_detail")
	return surfaces.has(surface)

## Use the imported scene's local hierarchy rather than world coordinates.
## Far from the origin, world-space cancellation can change the cache key and
## introduce small differences in the projected UVs between identical actors.
static func relative_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != ancestor:
		if current is Node3D: result = (current as Node3D).transform * result
		current = current.get_parent()
	return result

static func _has_uv2(arrays: Array) -> bool:
	return arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array and arrays[Mesh.ARRAY_TEX_UV2].size() > 0

static func _has_uv(arrays: Array) -> bool:
	if not arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array: return false
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if uv.size() < 3: return false
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var sum := Vector2.ZERO
	var square := Vector2.ZERO
	var cross := 0.0
	for p in uv:
		low = low.min(p)
		high = high.max(p)
		sum += p
		square += p * p
		cross += p.x * p.y
	if (high - low).x < .015 or (high - low).y < .015: return false
	var mean := sum / float(uv.size())
	var variance := square / float(uv.size()) - mean * mean
	var covariance := cross / float(uv.size()) - mean.x * mean.y
	return variance.x * variance.y - covariance * covariance > .012 * variance.x * variance.y

## Project UVs onto a private mesh. Modes 1 and 2 are cloth on UV1 and UV2.
## Mode 3 preserves painted hair on UV1 and projects strand detail onto UV2.
static func project(source: ArrayMesh, selected: Dictionary, to_rig: Transform3D) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	result.blend_shape_mode = source.blend_shape_mode
	var detail_surfaces: Dictionary = {}
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if selected.has(surface):
			if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
				return null
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			if vertices.size() != normals.size(): return null
			var uv := PackedVector2Array()
			var tangent := PackedFloat32Array()
			# An oblique projection keeps the weave continuous across the sides.
			# Both gradients are in the mesh's local rest space.
			var hair: bool = selected[surface] == 3
			var grad_u := to_rig.basis.transposed() * (Vector3(1, .30, .75) if hair else Vector3(1, 0, .75))
			var grad_v := to_rig.basis.transposed() * Vector3.UP
			for i in vertices.size():
				var p := to_rig * vertices[i]
				if hair:
					uv.append(Vector2((p.x + .75 * p.z + .30 * (p.y - .94)) / .18, (p.y - .62) / .62))
				else:
					uv.append(Vector2((p.x + .75 * p.z) / .105, p.y / .105))
				var n := normals[i].normalized()
				var t := grad_u - n * grad_u.dot(n)
				if t.length_squared() < .000001: t = n.cross(grad_v)
				if t.length_squared() < .000001: t = Vector3.RIGHT
				t = t.normalized()
				var handed := 1.0 if n.cross(t).dot(grad_v) >= 0.0 else -1.0
				tangent.append_array(PackedFloat32Array([t.x, t.y, t.z, handed]))
			if selected[surface] == 2 or hair:
				arrays[Mesh.ARRAY_TEX_UV2] = uv
				# Detail normals and the anisotropic glint follow the projected
				# strands as the head turns.
				if hair: arrays[Mesh.ARRAY_TANGENT] = tangent
				detail_surfaces[surface] = true
			else:
				arrays[Mesh.ARRAY_TEX_UV] = uv
			arrays[Mesh.ARRAY_TANGENT] = tangent
		var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, flags)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	if not detail_surfaces.is_empty(): result.set_meta("weave_detail", detail_surfaces)
	return result
