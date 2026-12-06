extends RefCounted

## Rasterizes the gameplay triangles for the surface and terrain shaders. R and G
## carry height and distance to shore, weighted by the coverage stored in B.
const TEXEL_SIZE: float = 0.14
const MAX_AXIS_SIZE: int = 768
const MAX_SHORE_DISTANCE_SQUARED: float = 4.0


static func build(triangles: PackedVector3Array, outline: PackedVector2Array) -> Dictionary:
	if triangles.is_empty() or outline.size() < 3:
		return {}
	var rect := Rect2(outline[0], Vector2.ZERO)
	for point in outline:
		rect = rect.expand(point)
	rect = rect.grow(TEXEL_SIZE * 2.0)
	var resolution := Vector2i(
		clampi(ceili(rect.size.x / TEXEL_SIZE), 1, MAX_AXIS_SIZE),
		clampi(ceili(rect.size.y / TEXEL_SIZE), 1, MAX_AXIS_SIZE))
	var cell_size := rect.size / Vector2(resolution)
	var heights := PackedFloat32Array()
	heights.resize(resolution.x * resolution.y)
	heights.fill(-INF)

	for index in range(0, triangles.size(), 3):
		var a := triangles[index]
		var b := triangles[index + 1]
		var c := triangles[index + 2]
		var origin := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - origin
		var ac := Vector2(c.x, c.z) - origin
		var determinant := ab.cross(ac)
		if absf(determinant) <= 0.000001:
			continue
		var bounds := Rect2(origin, Vector2.ZERO).expand(origin + ab).expand(origin + ac)
		var first := Vector2i(((bounds.position - rect.position) / cell_size).floor()).max(Vector2i.ZERO)
		var last := Vector2i(((bounds.end - rect.position) / cell_size).ceil()).min(resolution - Vector2i.ONE)
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var sample := rect.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * cell_size
				var relative := sample - origin
				var weight_b := relative.cross(ac) / determinant
				var weight_c := ab.cross(relative) / determinant
				var weight_a := 1.0 - weight_b - weight_c
				if minf(weight_a, minf(weight_b, weight_c)) >= -0.00001:
					var offset := y * resolution.x + x
					var height := a.y * weight_a + b.y * weight_b + c.y * weight_c
					heights[offset] = maxf(heights[offset], height)

	var image := Image.create_empty(resolution.x, resolution.y, false, Image.FORMAT_RGBAH)
	for y in range(resolution.y):
		for x in range(resolution.x):
			var height := heights[y * resolution.x + x]
			if not is_finite(height):
				continue
			var sample := rect.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * cell_size
			var distance_squared := MAX_SHORE_DISTANCE_SQUARED
			for index in outline.size():
				var closest := Geometry2D.get_closest_point_to_segment(sample, outline[index], outline[(index + 1) % outline.size()])
				distance_squared = minf(distance_squared, sample.distance_squared_to(closest))
			image.set_pixel(x, y, Color(height, sqrt(distance_squared), 1.0, 1.0))
	return {"texture": ImageTexture.create_from_image(image), "rect": rect}
