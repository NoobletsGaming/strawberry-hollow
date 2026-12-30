extends RefCounted
## The studio rigs carry their colour in vertices. Keep their materials and
## cloth maps intact, and soften only the skin and sculpted hair highlights.
static var _hair_normal: Texture2D
static var _finishes: Dictionary = {}


static func finish(source: BaseMaterial3D) -> BaseMaterial3D:
	var label := source.resource_name.to_lower()
	var hair := label.contains("chestnut")
	var skin := label.contains("peach") or label.contains("apricot")
	if source.vertex_color_use_as_albedo and not hair and not skin:
		return source
	# These materials have no per-person animation parameters. Keep the
	# finished resources alive across the short-lived ride and house rigs.
	var key := source.get_instance_id()
	if _finishes.has(key):
		return _finishes[key].finish as BaseMaterial3D
	var local := source.duplicate() as BaseMaterial3D
	local.resource_name = source.resource_name
	local.vertex_color_use_as_albedo = true
	if hair:
		local.roughness = maxf(local.roughness, 0.65)
		local.metallic_specular = 0.30
		# Mum's hair has no UVs. Triplanar mapping gives both rigs a fine,
		# lightly curved grain without changing their skinned meshes.
		if not local.normal_enabled:
			local.uv1_triplanar = true
			local.uv1_scale = Vector3.ONE * 8.0
			local.normal_enabled = true
			local.normal_texture = _strand_normal()
			local.normal_scale = 0.24
	elif skin:
		local.roughness = maxf(local.roughness, 0.64)
		local.metallic_specular = 0.32
	_finishes[key] = {"source": source, "finish": local}
	return local


static func _strand_normal() -> Texture2D:
	if _hair_normal:
		return _hair_normal
	var image := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		var along := TAU * float(y) / 128.0
		for x in 128:
			var across := TAU * float(x) / 128.0
			var strand := 12.0 * across - 20.0 * along + 0.70 * sin(along) + 0.35 * sin(across + along)
			var ridge := 0.10 * sin(strand)
			image.set_pixel(x, y, Color(0.5 + 0.514 * ridge, 0.5 - 0.857 * ridge, 1.0))
	image.generate_mipmaps()
	_hair_normal = ImageTexture.create_from_image(image)
	return _hair_normal
