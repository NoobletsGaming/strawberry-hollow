extends RefCounted
## Small, seamless maps shared by the two heroes' private material copies.

static var _hair_normal: Texture2D
static var _hair_colour: Texture2D
static var _rib_normal: Texture2D
static var _rib_colour: Texture2D
static var _twill_normal: Texture2D
static var _twill_colour: Texture2D
static var _flat_normal: Texture2D

static func flat_normal() -> Texture2D:
	if _flat_normal == null:
		var image := Image.create_empty(2, 2, false, Image.FORMAT_RGB8)
		image.fill(Color(.5, .5, 1.))
		_flat_normal = ImageTexture.create_from_image(image)
	return _flat_normal

static func twill_normal() -> Texture2D:
	_build_twill()
	return _twill_normal

static func twill_colour() -> Texture2D:
	_build_twill()
	return _twill_colour

static func _build_twill() -> void:
	if _twill_normal != null: return
	var normal := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var colour := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		var v := TAU * float(y) / 128.
		for x in 128:
			var u := TAU * float(x) / 128.
			# A restrained two-over, one-under diagonal, with no painted outline.
			var warp := 16. * u
			var weft := 16. * v
			var twill := 8. * (u - v)
			var lift := .5 + .5 * cos(twill)
			var nx := .09 * sin(warp) * lift + .025 * sin(weft)
			var ny := .09 * sin(weft) * (1. - lift) - .025 * sin(warp)
			normal.set_pixel(x, y, Color(.5 + nx, .5 + ny, 1.))
			var value := .975 + .013 * cos(warp) * lift + .008 * cos(weft) * (1. - lift)
			colour.set_pixel(x, y, Color(value, value, value))
	normal.generate_mipmaps()
	colour.generate_mipmaps()
	_twill_normal = ImageTexture.create_from_image(normal)
	_twill_colour = ImageTexture.create_from_image(colour)

static func rib_normal() -> Texture2D:
	_build_ribs()
	return _rib_normal

static func rib_colour() -> Texture2D:
	_build_ribs()
	return _rib_colour

static func _build_ribs() -> void:
	if _rib_normal != null: return
	var normal := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	var colour := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		var v := TAU * float(y) / 128.
		for x in 128:
			var u := TAU * float(x) / 128.
			var rib := 16. * u
			var stitch := 32. * v + .5 * sin(rib)
			var nx := .17 * sin(rib) + .035 * sin(3. * rib + .45 * sin(stitch))
			var ny := .025 * cos(stitch) * sin(rib)
			normal.set_pixel(x, y, Color(.5 + nx, .5 + ny, 1.))
			var value := .97 + .023 * cos(rib) + .007 * cos(stitch)
			colour.set_pixel(x, y, Color(value, value, value))
	normal.generate_mipmaps()
	colour.generate_mipmaps()
	_rib_normal = ImageTexture.create_from_image(normal)
	_rib_colour = ImageTexture.create_from_image(colour)

static func hair_normal() -> Texture2D:
	_build_hair()
	return _hair_normal

static func hair_colour() -> Texture2D:
	_build_hair()
	return _hair_colour

static func _build_hair() -> void:
	if _hair_normal != null:
		return
	var normal := Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	var colour := Image.create_empty(256, 256, false, Image.FORMAT_RGB8)
	for y in 256:
		var v := TAU * float(y) / 256.
		for x in 256:
			var u := TAU * float(x) / 256.
			# Broad grooves carry the light. Fine strands break up their edges.
			var bend := 1.15 * sin(v) + .32 * sin(2. * v + u)
			var groove := 5. * u + bend * .32
			var strand := 30. * u + bend * 2.
			var fine := 57. * u - .65 * sin(2. * v)
			var nx := .115 * sin(groove) + .069 * sin(strand) + .025 * sin(fine)
			var ny := .026 * cos(v) * sin(strand) + .011 * cos(2. * v) * sin(fine)
			normal.set_pixel(x, y, Color(.5 + nx, .5 + ny, 1.))
			# A broad warm band curves over the locks, with fine strands visible
			# only in the close view. It remains attached to the native hair UVs.
			var arc := pow(.5 + .5 * cos(v - 4.45 + .30 * sin(2. * u)), 2.)
			var value := .932 + .054 * arc + .014 * cos(groove) + .006 * cos(strand) + .003 * cos(fine)
			colour.set_pixel(x, y, Color(minf(1., value + .017 * arc),
				minf(1., value + .011 * arc), value - .010 * (1. - arc)))
	normal.generate_mipmaps()
	colour.generate_mipmaps()
	_hair_normal = ImageTexture.create_from_image(normal)
	_hair_colour = ImageTexture.create_from_image(colour)
