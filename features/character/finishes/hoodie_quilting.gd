extends RefCounted
## Rest-space quilting and cable knit for the existing Chibi outfit. The first
## UV channel keeps its painted palette. The second follows the moving cloth.

const SURFACES := preload("res://features/character/finishes/garment_weave.gd")
static var _meshes: Dictionary = {}
static var _hood_normal: Texture2D
static var _hood_colour: Texture2D
static var _scarf_normal: Texture2D
static var _scarf_colour: Texture2D

## Called after the garment UV projection and before the material finishes.
static func apply(visual: Node3D) -> void:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty(): return
	var rig := rigs[0] as Skeleton3D
	if rig == null: return
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or not part.mesh is ArrayMesh or part.material_override != null: continue
		var source := part.mesh as ArrayMesh
		if source.get_blend_shape_count() != 0 or source.has_meta("quilt_tangents"): continue
		var scarf := "scarf" in str(part.name).to_lower()
		var selected: Dictionary = {}
		var overrides: Array[Material] = []
		for surface in source.get_surface_count():
			overrides.append(part.get_surface_override_material(surface))
			var mat := part.get_active_material(surface)
			if mat == null: continue
			var label := mat.resource_name.to_lower()
			if "hoodie" in label and SURFACES.uses_detail(part, surface): selected[surface] = 2
			elif (scarf and "scarf" in label or "coral knit" in label) and not "embroider" in label:
				selected[surface] = 4
		if selected.is_empty(): continue
		var to_rig := SURFACES.relative_to(rig, visual).affine_inverse() * SURFACES.relative_to(part, visual)
		var key := "%s:%s:%s" % [source.get_instance_id(), to_rig, selected]
		var finished: ArrayMesh = _meshes.get(key)
		if finished == null:
			var projected := selected.values().has(4)
			if projected:
				var uv_surfaces: Dictionary = {}
				for surface: int in selected:
					if selected[surface] == 4: uv_surfaces[surface] = 2
				var projected_mesh := SURFACES.project(source, uv_surfaces, to_rig)
				if projected_mesh == null: continue
				if source.has_meta("weave_detail"):
					var details: Dictionary = projected_mesh.get_meta("weave_detail", {})
					details.merge(source.get_meta("weave_detail"), false)
					projected_mesh.set_meta("weave_detail", details)
				finished = _tangents(projected_mesh, selected, to_rig)
			else:
				finished = _tangents(source, selected, to_rig)
			if finished == null: continue
			_meshes[key] = finished
		var skin := part.skin
		var skeleton := part.skeleton
		part.mesh = finished
		part.skin = skin
		part.skeleton = skeleton
		for surface in overrides.size():
			if overrides[surface] != null: part.set_surface_override_material(surface, overrides[surface])

## Detail normals use UV2. Rebuild only their tangent frames so highlights
## follow the same projection as the stitches, including on the sleeve sides.
static func _tangents(source: ArrayMesh, selected: Dictionary, to_rig: Transform3D) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	for meta in source.get_meta_list(): result.set_meta(meta, source.get_meta(meta))
	var gu := to_rig.basis.transposed() * Vector3(1, 0, .75)
	var gv := to_rig.basis.transposed() * Vector3.UP
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if selected.has(surface):
			if not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array or not arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:
				return null
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var tangents := PackedFloat32Array()
			for n: Vector3 in normals:
				var t := gu - n * gu.dot(n)
				if t.length_squared() < .000001: t = n.cross(gv)
				if t.length_squared() < .000001: t = Vector3.RIGHT
				t = t.normalized()
				var sign := 1. if n.cross(t).dot(gv) >= 0. else -1.
				tangents.append_array(PackedFloat32Array([t.x, t.y, t.z, sign]))
			arrays[Mesh.ARRAY_TANGENT] = tangents
		var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, flags)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	result.set_meta("quilt_tangents", true)
	return result

static func hood_normal() -> Texture2D:
	_build_hood()
	return _hood_normal

static func hood_colour() -> Texture2D:
	_build_hood()
	return _hood_colour

static func scarf_normal() -> Texture2D:
	_build_scarf()
	return _scarf_normal

static func scarf_colour() -> Texture2D:
	_build_scarf()
	return _scarf_colour

static func _normal_colour(x: float, y: float) -> Color:
	var n := Vector3(x, y, 1.).normalized()
	return Color(n.x * .5 + .5, n.y * .5 + .5, n.z * .5 + .5)

static func _build_hood() -> void:
	if _hood_normal != null: return
	var normal := Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	var colour := Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		var v := TAU * float(y) / 256.
		for x in 256:
			var u := TAU * float(x) / 256.
			# Slightly curved crossing seams give the padded cloth its soft cells.
			var a := u + v + .20 * sin(u - v)
			var b := u - v + .20 * sin(u + v)
			var sa := sin(a)
			var sb := sin(b)
			var ea := exp(-6. * sa * sa)
			var eb := exp(-6. * sb * sb)
			var da := 12. * sa * cos(a) * ea * (1. - eb)
			var db := 12. * sb * cos(b) * eb * (1. - ea)
			var ca := .20 * cos(u - v)
			var cb := .20 * cos(u + v)
			var dx := da * (1. + ca) + db * (1. + cb)
			var dy := da * (1. - ca) + db * (-1. + cb)
			var yarn := sin(48. * u + .7 * sin(24. * v))
			var weft := cos(48. * v + .7 * sin(24. * u))
			normal.set_pixel(x, y, _normal_colour(-.125 * dx + .018 * yarn, -.125 * dy + .018 * weft))
			var seam := maxf(ea, eb)
			var pad := (1. - ea) * (1. - eb)
			var shade := .937 + .038 * pad - .058 * seam + .009 * yarn + .007 * weft
			colour.set_pixel(x, y, Color(shade, shade, shade))
	normal.generate_mipmaps()
	colour.generate_mipmaps()
	_hood_normal = ImageTexture.create_from_image(normal)
	_hood_colour = ImageTexture.create_from_image(colour)

static func _build_scarf() -> void:
	if _scarf_normal != null: return
	var normal := Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	var colour := Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		var v := TAU * float(y) / 256.
		for x in 256:
			var u := TAU * float(x) / 256.
			var cable := 3. * u + 1.25 * sin(3. * v)
			var stitch := 24. * v + 1.1 * sin(3. * u)
			var bend := sin(cable)
			var yarn := sin(stitch)
			var nx := .15 * bend + .020 * cos(stitch) * cos(3. * u)
			var ny := .19 * bend * cos(3. * v) + .025 * yarn
			normal.set_pixel(x, y, _normal_colour(nx, ny))
			var shade := .965 + .025 * cos(cable) + .010 * cos(stitch)
			colour.set_pixel(x, y, Color(shade, shade, shade))
	normal.generate_mipmaps()
	colour.generate_mipmaps()
	_scarf_normal = ImageTexture.create_from_image(normal)
	_scarf_colour = ImageTexture.create_from_image(colour)
