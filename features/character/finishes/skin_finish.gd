extends RefCounted
## Skin detail is painted in the native UVs. The face mesh and all its blend
## shapes stay untouched, so the grain follows expressions without swimming.

const SIZE := 512
const SURFACES := preload("res://features/character/finishes/garment_weave.gd")
static var _grain := PackedFloat32Array()
static var _normal: Texture2D
static var _colour: Texture2D
static var _base_image: Image
static var _faces: Dictionary = {}

static func apply(visual: Node3D) -> void:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty(): return
	var rig := rigs[0] as Skeleton3D
	if rig == null: return
	_prepare()
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or part.material_override != null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface) as StandardMaterial3D
			if mat == null or mat.albedo_texture != null or mat.normal_enabled: continue
			var label := mat.resource_name.to_lower()
			if not ("hero skin" in label or "chibi skin" in label): continue
			var arrays := part.mesh.surface_get_arrays(surface)
			if not SURFACES._has_uv(arrays): continue
			var colour := _colour
			var part_name := str(part.name).to_lower()
			if ("chibi face" in part_name or "group hero skin" in part_name) and part.mesh is ArrayMesh:
				var to_rig := SURFACES.relative_to(rig, visual).affine_inverse() * SURFACES.relative_to(part, visual)
				var key := "%s:%s:%s" % [part.mesh.get_instance_id(), surface, to_rig]
				colour = _faces.get(key)
				if colour == null:
					colour = _face_colour(arrays, to_rig)
					if colour == null: colour = _colour
					_faces[key] = colour
			var finished := mat.duplicate() as StandardMaterial3D
			finished.resource_name = mat.resource_name
			finished.albedo_texture = colour
			if arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
				finished.normal_enabled = true
				finished.normal_texture = _normal
				finished.normal_scale = .34
			finished.roughness = maxf(finished.roughness, .62)
			part.set_surface_override_material(surface, finished)

static func _prepare() -> void:
	if _normal != null: return
	var noise := FastNoiseLite.new()
	noise.seed = 8417
	noise.frequency = .085
	noise.fractal_octaves = 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 317281
	_grain.resize(SIZE * SIZE)
	for y in SIZE:
		for x in SIZE:
			_grain[y * SIZE + x] = noise.get_noise_2d(x, y) * .65 + rng.randf_range(-.35, .35)
	var colour := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var normal := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		for x in SIZE:
			var value := .989 + .011 * _grain[y * SIZE + x]
			colour.set_pixel(x, y, Color(value, value, value))
			var dx := _grain[y * SIZE + ((x + SIZE - 1) % SIZE)] - _grain[y * SIZE + ((x + 1) % SIZE)]
			var dy := _grain[((y + SIZE - 1) % SIZE) * SIZE + x] - _grain[((y + 1) % SIZE) * SIZE + x]
			normal.set_pixel(x, y, Color(.5 + dx * .055, .5 + dy * .055, 1.))
	colour.generate_mipmaps()
	normal.generate_mipmaps()
	_base_image = colour
	_colour = ImageTexture.create_from_image(colour)
	_normal = ImageTexture.create_from_image(normal)

## Rasterize the rest face into its existing UV atlas. The blush follows the
## actual nose and cheeks, including the asymmetry of their native shape.
static func _face_colour(arrays: Array, to_rig: Transform3D) -> Texture2D:
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
		return null
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if vertices.size() != uv.size(): return null
	var index := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array: index = arrays[Mesh.ARRAY_INDEX]
	if index.is_empty():
		index.resize(vertices.size())
		for i in index.size(): index[i] = i
	var points := PackedVector3Array()
	points.resize(vertices.size())
	for i in vertices.size(): points[i] = to_rig * vertices[i]
	var image := _base_image.duplicate() as Image
	if image == null: return null
	image.clear_mipmaps()
	for tri in range(0, index.size() - 2, 3):
		var ia := index[tri]
		var ib := index[tri + 1]
		var ic := index[tri + 2]
		var a := uv[ia] * float(SIZE)
		var b := uv[ib] * float(SIZE)
		var c := uv[ic] * float(SIZE)
		var ab := b - a
		var ac := c - a
		var det := ab.cross(ac)
		if absf(det) < .00001: continue
		# Ignore triangles spanning the wrapped seam of the atlas.
		if absf(ab.x) > SIZE * .5 or absf(ac.x) > SIZE * .5: continue
		var x0 := clampi(floori(minf(a.x, minf(b.x, c.x))), 0, SIZE - 1)
		var x1 := clampi(ceili(maxf(a.x, maxf(b.x, c.x))), 0, SIZE - 1)
		var y0 := clampi(floori(minf(a.y, minf(b.y, c.y))), 0, SIZE - 1)
		var y1 := clampi(ceili(maxf(a.y, maxf(b.y, c.y))), 0, SIZE - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var d := Vector2(float(x) + .5, float(y) + .5) - a
				var wb := d.cross(ac) / det
				var wc := ab.cross(d) / det
				var wa := 1. - wb - wc
				if minf(wa, minf(wb, wc)) < -.001: continue
				var p := points[ia] * wa + points[ib] * wb + points[ic] * wc
				var blush := _blush(p)
				var freckles := _freckles(p)
				var value := .989 + .011 * _grain[y * SIZE + x]
				image.set_pixel(x, y, Color(value * (1. - .12 * freckles), \
					value * (1. - .100 * blush - .25 * freckles), value * (1. - .075 * blush - .22 * freckles)))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

static func _blush(p: Vector3) -> float:
	var left := exp(-pow((p.x - .104) / .056, 2.) - pow((p.y - .795) / .043, 2.))
	var right := .88 * exp(-pow((p.x + .108) / .061, 2.) - pow((p.y - .789) / .040, 2.))
	var nose := .76 * exp(-pow(p.x / .034, 2.) - pow((p.y - .785) / .035, 2.))
	var front := smoothstep(.075, .145, p.z)
	var ear := .65 * smoothstep(.17, .21, absf(p.x)) * smoothstep(.75, .81, p.y) \
		* (1. - smoothstep(.91, .97, p.y)) * (1. - smoothstep(.08, .14, absf(p.z)))
	return clampf(maxf(maxf(left, right), nose) * front + ear, 0., 1.)

## Small, irregular warm freckles cluster across the nose and upper cheeks.
## They are evaluated in rest space so they stay attached through expressions.
static func _freckles(p: Vector3) -> float:
	var mask := smoothstep(.095, .145, p.z) * exp(-pow(p.x / .142, 4.) - pow((p.y - .798) / .041, 4.))
	if mask < .01: return 0.
	const SPACING := .009
	var cell := Vector2i(floori(p.x / SPACING), floori((p.y - .74) / SPACING))
	var bits := hash(cell)
	if ((bits >> 26) & 63) > 17: return 0.
	var jitter := Vector2(float(bits & 1023), float((bits >> 10) & 1023)) / 1023.
	var centre := Vector2((float(cell.x) + .32 + .36 * jitter.x) * SPACING, \
		.74 + (float(cell.y) + .32 + .36 * jitter.y) * SPACING)
	var strength := float((bits >> 20) & 63) / 63.
	var radius := .0015 + .0010 * strength
	var distance := Vector2(p.x, p.y).distance_to(centre)
	return mask * (.56 + .44 * strength) * (1. - smoothstep(radius * .32, radius * 1.2, distance))
