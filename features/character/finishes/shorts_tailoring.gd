extends RefCounted
## Side seams and a stitched turned hem on the approved lavender shorts.
## UV1, skin weights and the original cloth geometry are preserved.

const SURFACES := preload("res://features/character/finishes/garment_weave.gd")
static var _meshes: Dictionary = {}
static var _normal: Texture2D
static var _colour: Texture2D

static func apply(visual: Node3D) -> void:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty(): return
	var rig := rigs[0] as Skeleton3D
	if rig == null: return
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or not part.mesh is ArrayMesh or part.material_override != null: continue
		var source := part.mesh as ArrayMesh
		if source.get_blend_shape_count() != 0 or source.has_meta("shorts_tailored"): continue
		var selected: Dictionary = {}
		var overrides: Array[Material] = []
		for surface in source.get_surface_count():
			overrides.append(part.get_surface_override_material(surface))
			var mat := part.get_active_material(surface)
			if mat == null: continue
			var label := mat.resource_name.to_lower()
			if label == "shorts | lavender" or label == "shorts | turned lavender hem": selected[surface] = true
		if selected.is_empty(): continue
		var to_rig := SURFACES.relative_to(rig, visual).affine_inverse() * SURFACES.relative_to(part, visual)
		var key := "%s:%s:%s" % [source.get_instance_id(), to_rig, selected]
		var mesh: ArrayMesh = _meshes.get(key)
		if mesh == null:
			mesh = _project(source, to_rig, selected)
			if mesh == null: continue
			_meshes[key] = mesh
		var skin := part.skin
		var skeleton := part.skeleton
		part.mesh = mesh
		part.skin = skin
		part.skeleton = skeleton
		for surface in overrides.size():
			if overrides[surface] != null: part.set_surface_override_material(surface, overrides[surface])

static func uses_detail(part: MeshInstance3D, surface: int) -> bool:
	if part.mesh == null or not part.mesh.has_meta("shorts_tailored"): return false
	var selected: Dictionary = part.mesh.get_meta("shorts_tailored")
	return selected.has(surface)

static func normal_map() -> Texture2D:
	_build_maps()
	return _normal

static func colour_map() -> Texture2D:
	_build_maps()
	return _colour

static func _project(source: ArrayMesh, to_rig: Transform3D, selected: Dictionary) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	for meta in source.get_meta_list(): result.set_meta(meta, source.get_meta(meta))
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if selected.has(surface):
			if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array:
				return null
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv := PackedVector2Array()
			var tangent := PackedFloat32Array()
			for i in vertices.size():
				var p := to_rig * vertices[i]
				var x := absf(p.x) - .074
				var z := p.z + .003
				uv.append(Vector2(atan2(z, x) / TAU, (p.y - .245) / .115))
				var du := to_rig.basis.transposed() * Vector3(-z * signf(p.x), 0., x)
				var dv := to_rig.basis.transposed() * Vector3.UP
				var n := normals[i]
				var t := du - n * n.dot(du)
				if t.length_squared() < .000001: t = n.cross(dv)
				if t.length_squared() < .000001: t = Vector3.RIGHT
				t = t.normalized()
				var sign := 1. if n.cross(t).dot(dv) >= 0. else -1.
				tangent.append_array(PackedFloat32Array([t.x, t.y, t.z, sign]))
			arrays[Mesh.ARRAY_TEX_UV2] = uv
			arrays[Mesh.ARRAY_TANGENT] = tangent
		var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, flags)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	result.set_meta("shorts_tailored", selected)
	return result

static func _build_maps() -> void:
	if _normal != null: return
	const N := 256
	var heights := PackedFloat32Array()
	heights.resize(N * N)
	var colour := Image.create_empty(N, N, false, Image.FORMAT_RGB8)
	var normal := Image.create_empty(N, N, false, Image.FORMAT_RGB8)
	for y in N:
		var v := float(y) / float(N)
		for x in N:
			var u := float(x) / float(N)
			# The side seam bows slightly around the hip. Two short rows of
			# thread hold the turned hem without making a painted outline.
			var side := absf(fposmod(u - .012 * sin(PI * v) + .5, 1.) - .5)
			var hem := absf(v - .18)
			var seam := exp(-side * side * 22000.)
			var edge := exp(-hem * hem * 6500.)
			var side_thread := exp(-pow((side - .012) / .005, 2.)) * smoothstep(.1, .6, cos(TAU * v * 18.))
			var hem_thread := exp(-pow((hem - .021) / .008, 2.)) * smoothstep(.0, .6, cos(TAU * u * 42.))
			var weave := sin(TAU * (u * 94. + v * 73.))
			var thread := maxf(side_thread, hem_thread)
			heights[y * N + x] = -.65 * maxf(seam, edge) + .48 * thread + .025 * weave
			var shade := clampf(.982 - .075 * maxf(seam, edge) + .017 * thread + .006 * weave, .85, 1.)
			colour.set_pixel(x, y, Color(shade, shade, shade))
	for y in N:
		for x in N:
			var dx := heights[y * N + (x + N - 1) % N] - heights[y * N + (x + 1) % N]
			var dy := heights[maxi(y - 1, 0) * N + x] - heights[mini(y + 1, N - 1) * N + x]
			var n := Vector3(dx * .62, dy * .48, 1.).normalized()
			normal.set_pixel(x, y, Color(n.x * .5 + .5, n.y * .5 + .5, n.z * .5 + .5))
	colour.generate_mipmaps()
	normal.generate_mipmaps()
	_colour = ImageTexture.create_from_image(colour)
	_normal = ImageTexture.create_from_image(normal)
