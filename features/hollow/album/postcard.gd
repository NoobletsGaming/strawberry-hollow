extends RefCounted
## The family photograph and the smaller slot previews come from the running
## game. Store them in the same record as their moment. No external paths.
const FAMILY := Vector2i(640,360)
const PREVIEW := Vector2i(240,135)
const MAX_CHARS := 1500000

static func capture(source: Image, size := FAMILY) -> String:
	if source == null or source.is_empty() or source.is_compressed():
		return ""
	var fit := minf(1.0,minf(float(size.x)/source.get_width(),float(size.y)/source.get_height()))
	var img := source.duplicate() as Image
	if fit < 1.0:
		img.resize(maxi(1,roundi(fit*img.get_width())),maxi(1,roundi(fit*img.get_height())),Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	return Marshalls.raw_to_base64(img.save_png_to_buffer())

static func _unpack(text: String, bounds: Vector2i) -> PackedByteArray:
	var bad := PackedByteArray()
	if text.is_empty() or text.length()>MAX_CHARS or text.length()%4 != 0:
		return bad
	var bytes := Marshalls.base64_to_raw(text)
	if bytes.size()<45 or bytes.slice(0,8) != PackedByteArray([137,80,78,71,13,10,26,10]):
		return bad
	# Check the dimensions before asking the decoder for a pixel buffer.
	if bytes.slice(8,16) != PackedByteArray([0,0,0,13,73,72,68,82]) or bytes[24]!=8 or bytes[25]!=2:
		return bad
	var width := (bytes[16]<<24)+(bytes[17]<<16)+(bytes[18]<<8)+bytes[19]
	var height := (bytes[20]<<24)+(bytes[21]<<16)+(bytes[22]<<8)+bytes[23]
	if width<=0 or height<=0 or width>bounds.x or height>bounds.y:
		return bad
	return bytes

static func valid(value: Variant, size := FAMILY) -> bool:
	return value is String and (value.is_empty() or not _unpack(value,size).is_empty())

static func decode(text: String, size := FAMILY) -> Image:
	var bytes := _unpack(text,size)
	if bytes.is_empty():
		return null
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK:
		return null
	return image

static func texture(text: String, size := FAMILY) -> ImageTexture:
	var image := decode(text,size)
	if image == null:
		return null
	return ImageTexture.create_from_image(image)
