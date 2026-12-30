extends Node3D
## Preserve the imported surfaces and their names while tuning the shared cast
## for the material study. Each instance owns its changed materials.

const FIBRES := preload("res://features/character/finishes/fibre_maps.gd")
const GARMENTS := preload("res://features/character/finishes/garment_weave.gd")
const QUILT := preload("res://features/character/finishes/hoodie_quilting.gd")
const HAIR := preload("res://features/character/finishes/hair_surface.gd")
const SKIN := preload("res://features/character/finishes/skin_finish.gd")
const SOCK_CUFFS := preload("res://features/character/finishes/sock_cuffs.gd")
const SOCK_KNIT := preload("res://features/character/finishes/sock_knit.gd")
const SHOE_DETAILS := preload("res://features/character/finishes/shoe_details.gd")
const SNEAKER_TRIM := preload("res://features/character/finishes/sneaker_trim.gd")
const SHORTS := preload("res://features/character/finishes/shorts_tailoring.gd")
const IRIS := preload("res://features/character/finishes/iris_colour.gd")

static var _cloth_normal: Texture2D
static var _cloth_color: Texture2D

func _ready() -> void:
	GARMENTS.apply(self)
	QUILT.apply(self)
	HAIR.apply(self)
	SHORTS.apply(self)
	IRIS.apply(self)
	var finishes: Dictionary = {}
	var parts := find_children("*", "MeshInstance3D", true, false)
	var hem_color := Color(0.7611, 0.5564, 0.886)
	for child in parts:
		var part := child as MeshInstance3D
		if part == null or part.mesh == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface) as StandardMaterial3D
			if mat != null and "shorts | turned lavender hem" in mat.resource_name.to_lower():
				hem_color = mat.albedo_color.lerp(Color("#9b79bd"), .38)
	for child in parts:
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or part.material_override != null:
			continue
		for surface in part.mesh.get_surface_count():
			var source := part.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var detail := GARMENTS.uses_detail(part, surface)
			var tailored := SHORTS.uses_detail(part, surface)
			var id := "%s:%s:%s" % [source.get_instance_id(), detail, tailored]
			if not finishes.has(id):
				var label := source.resource_name.to_lower()
				var woven := "hero chestnut" in label or "hoodie" in label or "knitted fabric" in label \
					or "everyday socks" in label or "hero elastic" in label or "shorts |" in label \
					or "everyday laces" in label or "scarf" in label or "coral knit" in label
				finishes[id] = _finish(source, _surface_has_uv(part, surface) if woven else false, hem_color, detail, tailored)
			var result := finishes[id] as StandardMaterial3D
			if result != null and result != source:
				part.set_surface_override_material(surface, result)
	SKIN.apply(self)
	SOCK_KNIT.apply(self)
	SOCK_CUFFS.apply(self)
	SHOE_DETAILS.apply(self)
	SNEAKER_TRIM.apply(self)

## Some imported surfaces use a single palette row for colour. Such UVs
## cannot carry a two-dimensional weave or normal map.
func _surface_has_uv(part: MeshInstance3D, surface: int) -> bool:
	var arrays := part.mesh.surface_get_arrays(surface)
	if arrays.is_empty() or not arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
		return false
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if uv.size() < 3: return false
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	var sum := Vector2.ZERO
	var square := Vector2.ZERO
	var cross := 0.
	var count := 0
	for i in range(0, uv.size(), maxi(1, floori(float(uv.size()) / 96.))):
		var p := uv[i]
		low = low.min(p)
		high = high.max(p)
		sum += p
		square += p * p
		cross += p.x * p.y
		count += 1
	var span := high - low
	if span.x < .015 or span.y < .015: return false
	var mean := sum / float(count)
	var variance := square / float(count) - mean * mean
	var covariance := cross / float(count) - mean.x * mean.y
	return variance.x * variance.y - covariance * covariance > .012 * variance.x * variance.y

func _finish(source: StandardMaterial3D, has_uv: bool, hem_color: Color, detail: bool, tailored: bool) -> StandardMaterial3D:
	var label := source.resource_name.to_lower()
	var cloth := "hoodie" in label or "knitted fabric" in label or "everyday socks" in label \
		or "hero elastic" in label or "shorts |" in label
	var scarf := ("scarf" in label or "coral knit" in label) and not "embroider" in label
	var lace := "everyday laces" in label
	var hair := "hero chestnut" in label
	var skin := "hero skin" in label or "chibi skin" in label
	var eye := "hero eyes" in label
	var lens := "hero glass" in label or ("eyewear | lens" in label and not "light" in label)
	var frame := "hero cream" in label
	if not (cloth or scarf or lace or hair or skin or eye or lens or frame):
		return source
	var result := source.duplicate() as StandardMaterial3D
	result.resource_name = source.resource_name
	if cloth:
		result.roughness = 0.88
		result.metallic = 0.0
		result.metallic_specular = 0.20
		if "hoodie" in label:
			result.albedo_color = source.albedo_color.lerp(Color("#a6bc86"), .48)
			# Wool has a broad, soft reflection across the padded stitches.
			result.roughness = .86
			result.metallic_specular = .24
		elif "shorts | hem seam highlight" in label:
			# The thin piping overlaps the turned hem. Matching its colour and
			# roughness removes the bright flickering stripe at that overlap.
			result.albedo_color = hem_color.darkened(.025)
			result.normal_enabled = false
		elif "shorts | turned lavender hem" in label:
			result.albedo_color = hem_color
		elif "shorts | lavender" in label:
			result.albedo_color = source.albedo_color.lerp(Color("#9c76bc"), .42)
		elif "knitted fabric" in label:
			# The native cuff map carries the rib direction. A softer normal and
			# warm cream tint keep the ribs from looking like hard plastic.
			result.albedo_color = source.albedo_color.lerp(Color("#f5e5cb"), .80)
			result.normal_scale = .54
		elif "everyday socks" in label:
			# The native socks have no UVs. Local triplanar ribs retain their
			# direction around the cuff without changing the skinned mesh.
			result.uv1_triplanar = true
			result.uv1_triplanar_sharpness = 5.
			result.uv1_scale = Vector3.ONE * 8.
			result.normal_enabled = true
			result.normal_texture = FIBRES.rib_normal()
			result.normal_scale = .42
			result.albedo_texture = FIBRES.rib_colour()
		# Keep existing normal maps when present. The weave uses the same UVs.
		if has_uv and not result.normal_enabled and not "shorts |" in label:
			result.normal_enabled = true
			result.normal_texture = _get_cloth_normal()
			result.normal_scale = 0.58 if "hoodie" in label else 0.28
		if has_uv and "hoodie" in label and result.albedo_texture == null:
			_get_cloth_normal()
			result.albedo_texture = _cloth_color
		if has_uv and "shorts |" in label and not "hem seam highlight" in label:
			result.normal_enabled = true
			result.normal_texture = FIBRES.twill_normal()
			result.normal_scale = .28
			if result.albedo_texture == null: result.albedo_texture = FIBRES.twill_colour()
		if detail:
			# UV1 still samples the hand-painted shadows. The second UV channel
			# carries the yarn without disturbing those colours or later dyes.
			result.normal_enabled = true
			result.normal_texture = FIBRES.flat_normal()
			result.normal_scale = .48 if "hoodie" in label else .28
			result.detail_enabled = true
			result.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
			result.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			if "hoodie" in label:
				result.detail_normal = QUILT.hood_normal()
				result.detail_albedo = QUILT.hood_colour()
			else:
				result.detail_normal = FIBRES.twill_normal()
				result.detail_albedo = FIBRES.twill_colour()
		if tailored:
			# Detail normals use the UV2 tangent frame on the skinned cloth.
			result.normal_enabled = true
			result.normal_texture = FIBRES.flat_normal()
			result.normal_scale = .40
			result.detail_enabled = true
			result.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
			result.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			result.detail_normal = SHORTS.normal_map()
			result.detail_albedo = SHORTS.colour_map()
	elif lace:
		result.roughness = .86
		result.metallic_specular = .18
		result.albedo_color = source.albedo_color.lerp(Color("#e7c5a0"), .14)
		if has_uv and not result.normal_enabled:
			result.normal_enabled = true
			result.normal_texture = FIBRES.rib_normal()
			result.normal_scale = .34
	elif scarf:
		result.roughness = 0.88
		result.metallic = 0.0
		result.metallic_specular = 0.20
		result.albedo_color = source.albedo_color.lerp(Color("#e88b75"), .30)
		if has_uv and not result.normal_enabled:
			result.normal_enabled = true
			result.normal_texture = _get_cloth_normal()
			result.normal_scale = 0.40
		if has_uv and result.albedo_texture == null:
			_get_cloth_normal()
			result.albedo_texture = _cloth_color
		if detail:
			result.normal_enabled = true
			result.normal_texture = FIBRES.flat_normal()
			result.normal_scale = .35
			result.detail_enabled = true
			result.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
			result.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			result.detail_normal = QUILT.scarf_normal()
			result.detail_albedo = QUILT.scarf_colour()
	elif hair:
		result.roughness = .56
		result.metallic = 0.0
		result.albedo_color = source.albedo_color.lerp(Color("#bd8159"), .74)
		result.metallic_specular = .24
		result.anisotropy_enabled = true
		result.anisotropy = .28
		result.clearcoat_enabled = true
		result.clearcoat = .045
		result.clearcoat_roughness = 0.58
		result.rim_enabled = true
		result.rim = .12
		result.rim_tint = .25
		if has_uv and (source.normal_texture == null or not source.normal_enabled):
			result.normal_enabled = true
			result.normal_texture = FIBRES.hair_normal()
		if result.normal_enabled:
			result.normal_scale = minf(result.normal_scale, 0.18)
		if has_uv and result.albedo_texture == null:
			result.albedo_texture = FIBRES.hair_colour()
		if detail:
			# The painted copper stays on UV1. A broad, curved glint and fine
			# strands follow the head on UV2 without changing the source colours.
			result.normal_enabled = true
			result.normal_texture = FIBRES.flat_normal()
			result.normal_scale = .30
			result.detail_enabled = true
			result.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
			result.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			result.detail_normal = FIBRES.hair_normal()
			result.detail_albedo = FIBRES.hair_colour()
	elif skin:
		result.roughness = 0.58
		result.metallic = 0.0
		result.albedo_color = source.albedo_color.lerp(Color("#f2ad83"), 0.10)
	elif eye:
		result.roughness = 0.20
		result.clearcoat_enabled = true
		result.clearcoat = 0.28
		result.clearcoat_roughness = 0.15
	elif lens:
		var blue := source.albedo_color.lerp(Color("#278fba"), .74)
		blue.a = source.albedo_color.a
		result.albedo_color = blue
		result.roughness = .18
		result.metallic = .10
		result.metallic_specular = .56
		result.clearcoat_enabled = true
		result.clearcoat = .55
		result.clearcoat_roughness = 0.12
	elif frame:
		result.roughness = 0.51
		result.clearcoat_enabled = true
		result.clearcoat = 0.12
		result.clearcoat_roughness = 0.35
	return result

func _get_cloth_normal() -> Texture2D:
	if _cloth_normal != null:
		return _cloth_normal
	# Small V-shaped stitches give the knit a soft yarn surface. The colour
	# variation stays low so it fades naturally in the mipmaps.
	var image := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var colour := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var stitch := PackedFloat32Array()
	for y in 8:
		for x in 8:
			stitch.append(_knit_height(x, y))
	for y in 128:
		for x in 128:
			var row := (y % 8) * 8
			var col := x % 8
			var height := stitch[row + col]
			var nx := (stitch[row + (col + 7) % 8] - stitch[row + (col + 1) % 8]) * 0.22
			var ny := (stitch[((y + 7) % 8) * 8 + col] - stitch[((y + 1) % 8) * 8 + col]) * 0.22
			image.set_pixel(x, y, Color(0.5 + nx, 0.5 + ny, 1.0))
			var value := 0.955 + 0.043 * height
			colour.set_pixel(x, y, Color(value, value, value))
	image.generate_mipmaps()
	colour.generate_mipmaps()
	_cloth_normal = ImageTexture.create_from_image(image)
	_cloth_color = ImageTexture.create_from_image(colour)
	return _cloth_normal

func _knit_height(x: int, y: int) -> float:
	var u := fposmod(float(x), 8.0) / 8.0 - 0.5
	var v := fposmod(float(y), 8.0) / 8.0
	var distance := absf(u) - (0.41 - 0.34 * v)
	return exp(-distance * distance * 85.0)
