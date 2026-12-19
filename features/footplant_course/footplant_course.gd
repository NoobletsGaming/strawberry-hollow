@tool
class_name FootplantCourse
extends Node3D
## A fixed, repeatable strip of joined triangles for inspecting foot placement.
## The mesh and collision share the same vertices and triangle winding.

# A seeded scatter fills the course without rows of through-going edges.
const SCATTER_SPACING := 0.245
const SCATTER_ATTEMPTS := 50000
const SCATTER_SEED := 248
const MAX_SLOPE_DEGREES := 19.5
const RIM_HEIGHT := 0.002
const FACE_COLORS := [
	Color("a9d9c8"), Color("b3d6d7"), Color("c5c5e0"),
	Color("bcdad0"), Color("d0c7df"), Color("b6d1df"),
]


static var _cached_vertices := PackedVector3Array()
static var _cached_indices := PackedInt32Array()


## Vertices are local to the course. Returned arrays can be edited by callers.
static func surface_vertices() -> PackedVector3Array:
	_ensure_surface()
	return _cached_vertices.duplicate()


## Each consecutive triple indexes one upward-facing clockwise triangle.
static func surface_indices() -> PackedInt32Array:
	_ensure_surface()
	return _cached_indices.duplicate()


static func _advance_random(state: int) -> int:
	return (1664525 * state + 1013904223) & 0xffffffff


static func _bucket_for(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / SCATTER_SPACING), floori(point.y / SCATTER_SPACING))


static func _add_point(point: Vector2, points: Array[Vector2], buckets: Dictionary) -> void:
	points.append(point)
	var key := _bucket_for(point)
	var bucket: Array = buckets.get(key, [])
	bucket.append(point)
	buckets[key] = bucket


static func _has_neighbor(point: Vector2, buckets: Dictionary) -> bool:
	var key := _bucket_for(point)
	var spacing_squared := SCATTER_SPACING * SCATTER_SPACING
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket: Array = buckets.get(key + Vector2i(dx, dz), [])
			for neighbor: Vector2 in bucket:
				if point.distance_squared_to(neighbor) < spacing_squared:
					return true
	return false


static func _height_at(point: Vector2) -> float:
	var x := point.x
	var z := point.y
	var height := 0.20 + 0.075 * sin(1.8 * z + 1.4 * x) \
		+ 0.055 * cos(2.6 * x - 1.3 * z) \
		+ 0.026 * sin(7.2 * x + 4.5 * z + 0.4) \
		+ 0.020 * cos(6.8 * z - 3.7 * x)
	# Small local changes of slope make the three stopping positions useful
	# for comparing the two feet.
	for stop: float in [-1.5, 0.0, 1.5]:
		height += 0.055 * exp(-0.5 * pow((x - stop) / 0.17, 2.0) - 0.5 * pow(z / 0.36, 2.0))
	var side_fade := smoothstep(0.0, 1.0, (2.5 - absf(x)) / 0.95)
	var end_fade := smoothstep(0.0, 1.0, (5.0 - absf(z)) / 1.2)
	return height * side_fade * end_fade


static func _ensure_surface() -> void:
	if not _cached_indices.is_empty():
		return

	var points: Array[Vector2] = []
	var buckets := {}
	# Fixed boundary samples keep the entire rim and both approaches flat.
	for k in 41:
		var z := -6.0 + 12.0 * float(k) / 40.0
		_add_point(Vector2(-2.5, z), points, buckets)
		_add_point(Vector2(2.5, z), points, buckets)
	for k in range(1, 16):
		var x := -2.5 + 5.0 * float(k) / 16.0
		_add_point(Vector2(x, -6.0), points, buckets)
		_add_point(Vector2(x, 6.0), points, buckets)

	var state := SCATTER_SEED
	for attempt in SCATTER_ATTEMPTS:
		state = _advance_random(state)
		var x := -2.5 + 5.0 * float(state) / 4294967296.0
		state = _advance_random(state)
		var z := -6.0 + 12.0 * float(state) / 4294967296.0
		var point := Vector2(x, z)
		if not _has_neighbor(point, buckets):
			_add_point(point, points, buckets)

	var triangles := Geometry2D.triangulate_delaunay(PackedVector2Array(points))
	var heights := PackedFloat32Array()
	for point in points:
		heights.append(_height_at(point))

	var max_slope := 0.0
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		var area := (points[b] - points[a]).cross(points[c] - points[a])
		if absf(area) < 0.0000001:
			continue
		# The mesh and physics both use clockwise winding viewed from above.
		if area < 0.0:
			var swap := b
			b = c
			c = swap
		_cached_indices.append_array(PackedInt32Array([a, b, c]))
		var va := Vector3(points[a].x, heights[a], points[a].y)
		var vb := Vector3(points[b].x, heights[b], points[b].y)
		var vc := Vector3(points[c].x, heights[c], points[c].y)
		var normal := (vc - va).cross(vb - va)
		var slope := Vector2(normal.x, normal.z).length() / absf(normal.y)
		max_slope = maxf(max_slope, slope)

	# Apply the same height scale to every vertex to retain joined edges and
	# keep even the steepest triangle within the walking slope limit.
	var scale := minf(1.0, tan(deg_to_rad(MAX_SLOPE_DEGREES)) / maxf(max_slope, 0.000001))
	for i in points.size():
		_cached_vertices.append(Vector3(points[i].x, RIM_HEIGHT + heights[i] * scale, points[i].y))


func _ready() -> void:
	var vertices := surface_vertices()
	var indices := surface_indices()
	var faces := PackedVector3Array()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.85
	material.metallic_specular = 0.2
	surface.set_material(material)
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var normal := (c - a).cross(b - a).normalized()
		# Neighboring faces use related colors so their slopes remain legible.
		var face_index := floori(float(i) / 3.0)
		var color_index := (face_index * 5 + floori(float(face_index) / 6.0)) % FACE_COLORS.size()
		var face_color: Color = FACE_COLORS[color_index]
		for point in [a, b, c]:
			faces.append(point)
			surface.set_normal(normal)
			surface.set_color(face_color)
			surface.add_vertex(point)

	var visual := MeshInstance3D.new()
	visual.name = "Surface"
	visual.mesh = surface.commit()
	add_child(visual)

	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	collision.shape = shape
	ground.add_child(collision)
	add_child(ground)
