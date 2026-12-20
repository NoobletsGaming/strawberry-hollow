extends "res://tests/sandboxed_test.gd"

## Check the authored course and the actual scene's visible and physical faces.
const COURSE := preload("res://features/footplant_course/footplant_course.gd")
const NEW_GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const OLD_GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const VERTEX_TOLERANCE := 0.001
const SURFACE_BIN_SIZE := 0.4
const VERTEX_BIN_SIZE := 0.05
var failures := 0
var triangle_bins := {}
var vertex_bins := {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var vertices: PackedVector3Array = COURSE.surface_vertices()
	var indices: PackedInt32Array = COURSE.surface_indices()
	_check(vertices == COURSE.surface_vertices(), "Vertices are deterministic")
	_check(indices == COURSE.surface_indices(), "Indices are deterministic")
	_check(indices.size() > 0 and indices.size() % 3 == 0, "Complete triangles")
	if indices.is_empty() or indices.size() % 3 != 0:
		quit(1)
		return

	_index_triangles(vertices, indices)
	var lookup := {}
	for i in vertices.size():
		_check(not lookup.has(vertices[i]), "Unique vertex %d" % i)
		lookup[vertices[i]] = i
		var p := vertices[i]
		var cell := _cell(Vector2(p.x, p.z), VERTEX_BIN_SIZE)
		if not vertex_bins.has(cell):
			vertex_bins[cell] = []
		vertex_bins[cell].append(p)
		_check(absf(p.x) <= 2.5001 and absf(p.z) <= 6.0001, "Vertex %d within bounds" % i)
		if _on_side(p) or absf(p.z) >= 5.0:
			_check(absf(p.y - 0.002) < 0.001, "Flat edge or approach %d" % i)

	var expected := {}
	var edges := {}
	var edge_directions := {}
	var edge_faces := {}
	var normals: Array[Vector3] = []
	var longest_edges: Array[float] = []
	var max_slope := 0.0
	var area := 0.0
	for t in range(0, indices.size(), 3):
		var a := indices[t]
		var b := indices[t + 1]
		var c := indices[t + 2]
		if a < 0 or b < 0 or c < 0 or a >= vertices.size() or b >= vertices.size() or c >= vertices.size():
			_check(false, "Invalid triangle index")
			continue
		var key := _triangle_key(a, b, c)
		_check(not expected.has(key), "No duplicate faces")
		expected[key] = true
		var cross := (vertices[c] - vertices[a]).cross(vertices[b] - vertices[a])
		_check(cross.y > 0.00001, "Face %d points up and has area" % t)
		area += cross.y * 0.5
		var normal := cross.normalized()
		normals.append(normal)
		longest_edges.append(maxf(vertices[a].distance_to(vertices[b]), maxf(vertices[b].distance_to(vertices[c]), vertices[c].distance_to(vertices[a]))))
		max_slope = maxf(max_slope, rad_to_deg(acos(clampf(normal.y, -1.0, 1.0))))
		for edge in [[a, b], [b, c], [c, a]]:
			var edge_key := Vector2i(mini(edge[0], edge[1]), maxi(edge[0], edge[1]))
			edges[edge_key] = int(edges.get(edge_key, 0)) + 1
			if not edge_faces.has(edge_key):
				edge_faces[edge_key] = []
			edge_faces[edge_key].append(floori(float(t) / 3.0))
			edge_directions[edge_key] = int(edge_directions.get(edge_key, 0)) + (1 if edge[0] < edge[1] else -1)
	var perimeter := 0.0
	var changed_slopes := 0
	var adjacent_faces := 0
	var interior_neighbors := {}
	for edge: Vector2i in edges:
		var count: int = edges[edge]
		_check(count == 1 or count == 2, "Manifold edge %s" % edge)
		var a := vertices[edge.x]
		var b := vertices[edge.y]
		if count == 1:
			var on_border := (is_equal_approx(a.x, b.x) and _on_side(a)) or (is_equal_approx(a.z, b.z) and absf(absf(a.z) - 6.0) < 0.0001)
			_check(on_border, "No interior cracks at %s" % edge)
			perimeter += Vector2(a.x - b.x, a.z - b.z).length()
		else:
			var face_pair: Array = edge_faces[edge]
			adjacent_faces += 1
			if normals[face_pair[0]].dot(normals[face_pair[1]]) < cos(deg_to_rad(3.0)):
				changed_slopes += 1
			_check(int(edge_directions[edge]) == 0, "Opposing seam winding %s" % edge)
			for endpoint: int in [edge.x, edge.y]:
				if not interior_neighbors.has(endpoint):
					interior_neighbors[endpoint] = []
			interior_neighbors[edge.x].append(edge.y)
			interior_neighbors[edge.y].append(edge.x)
			for track_x: float in [-1.5, 0.0, 1.5]:
				_check(not (absf(a.x - track_x) < 0.0001 and absf(b.x - track_x) < 0.0001), "No longitudinal seam on track x=%.1f" % track_x)
			# Sample on both sides of every internal seam in the projected plane.
			var midpoint := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
			var tangent := Vector2(b.x - a.x, b.z - a.z).normalized()
			var offset := Vector2(-tangent.y, tangent.x) * 0.001
			var h := _height_at(midpoint, vertices, indices)
			var left := _height_at(midpoint + offset, vertices, indices)
			var right := _height_at(midpoint - offset, vertices, indices)
			_check(is_finite(h) and is_finite(left) and is_finite(right), "Seam %s has coverage" % edge)
			_check(absf(left - h) < 0.002 and absf(right - h) < 0.002, "Seam %s is continuous" % edge)
	for edge: Vector2i in edges:
		if int(edges[edge]) == 2:
			var length := _straight_run(edge, vertices, interior_neighbors)
			_check(length < 4.0, "No straight interior seam run of 4 m or more at %s (%.2f m)" % [edge, length])
	_check(absf(perimeter - 34.0) < 0.001, "Continuous perimeter")
	_check(absf(area - 60.0) < 0.001, "Full projected area")
	_check(max_slope >= 15.0 and max_slope <= 20.01, "Varied slopes within course range: %.2f" % max_slope)
	longest_edges.sort()
	var median_edge := longest_edges[floori(float(longest_edges.size()) / 2.0)]
	var typical_edges := 0
	for length: float in longest_edges:
		if length >= 0.25 and length <= 0.45:
			typical_edges += 1
	var typical_fraction := float(typical_edges) / longest_edges.size()
	var slope_fraction := float(changed_slopes) / maxi(adjacent_faces, 1)
	print("Longest edge median %.3f m, 25–45 cm fraction %.3f, adjacent slope changes >3° %.3f" % [median_edge, typical_fraction, slope_fraction])
	_check(median_edge >= 0.25 and median_edge <= 0.45 and typical_fraction >= 0.65, "Typical longest edges are 25–45 cm")
	_check(slope_fraction >= 0.25, "Adjacent faces change slope frequently")

	# Straight tracks must cross real triangle interiors, regardless of staggered vertices.
	for x: float in [-1.5, 0.0, 1.5]:
		_check_track(x, vertices, indices)
	_check_foot_separation(vertices, indices)
	# Scan across the width at several depths, checking coverage and differing slopes.
	for z: float in [-4.25, -2.25, 0.25, 2.25, 4.25]:
		var previous := _height_at(Vector2(-2.49, z), vertices, indices)
		for step in range(1, 100):
			var height := _height_at(Vector2(-2.49 + step * 4.98 / 99.0, z), vertices, indices)
			_check(is_finite(height) and is_finite(previous), "Width coverage at z=%.2f" % z)
			_check(absf(height - previous) < 0.025, "Width continuity at z=%.2f" % z)
			previous = height

	var original := OLD_GYM.instantiate()
	root.add_child(original)
	_check(original.get_node_or_null("FootplantCourse") != null, "Original Adaptive Gym includes the course")
	original.queue_free()
	await process_frame
	var gym := NEW_GYM.instantiate() as Node3D
	root.add_child(gym)
	var course := gym.get_node_or_null("FootplantCourse") as Node3D
	if course == null:
		_check(false, "New Chibi Gym has course")
		gym.queue_free()
		quit(1)
		return
	var surface := course.get_node_or_null("Surface") as MeshInstance3D
	var ground := course.get_node_or_null("Ground") as StaticBody3D
	var shape_node := course.get_node_or_null("Ground/CollisionShape3D") as CollisionShape3D
	if surface == null or surface.mesh == null or ground == null or shape_node == null or not shape_node.shape is ConcavePolygonShape3D:
		_check(false, "Course has visible mesh and concave collision")
		gym.queue_free()
		quit(1)
		return
	var shape := shape_node.shape as ConcavePolygonShape3D
	_check(_face_set(surface.mesh.get_faces(), surface.transform, lookup) == expected, "Visible triangles match authored faces and winding")
	_check(_face_set(shape.get_faces(), ground.transform * shape_node.transform, lookup) == expected, "Collision triangles match authored faces and winding")

	# Query the whole gym, so another body above a face is detected as an obstruction.
	for i in 3:
		await physics_frame
	var space := course.get_world_3d().direct_space_state
	for t in range(0, indices.size(), 3):
		var a := vertices[indices[t]]
		var b := vertices[indices[t + 1]]
		var c := vertices[indices[t + 2]]
		var point := course.to_global((a + b + c) / 3.0)
		var normal := (course.global_basis * (c - a).cross(b - a)).normalized()
		var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP, point - Vector3.UP)
		var hit := space.intersect_ray(query)
		_check(not hit.is_empty(), "Face %d has collision" % t)
		if hit.is_empty():
			continue
		_check(hit.collider == ground, "Face %d unobstructed" % t)
		_check((hit.position as Vector3).distance_to(point) < 0.002, "Face %d collision height" % t)
		_check((hit.normal as Vector3).dot(normal) > 0.999, "Face %d collision normal" % t)
	print("Footplant geometry: %d faces, max slope %.2f degrees, %d failures" % [indices.size() / 3, max_slope, failures])
	gym.queue_free()
	await process_frame
	quit(1 if failures else 0)


## Follow connected interior edges that lie on the same projected line.
func _straight_run(edge: Vector2i, vertices: PackedVector3Array, neighbors: Dictionary) -> float:
	var origin := Vector2(vertices[edge.x].x, vertices[edge.x].z)
	var direction := (Vector2(vertices[edge.y].x, vertices[edge.y].z) - origin).normalized()
	var pending: Array[int] = [edge.x]
	var visited := {}
	var low := 0.0
	var high := 0.0
	while not pending.is_empty():
		var index: int = pending.pop_back()
		if visited.has(index):
			continue
		visited[index] = true
		var p := Vector2(vertices[index].x, vertices[index].z) - origin
		if absf(p.cross(direction)) > 0.0001:
			continue
		var distance := p.dot(direction)
		low = minf(low, distance)
		high = maxf(high, distance)
		for neighbor: int in neighbors.get(index, []):
			pending.append(neighbor)
	return high - low


func _on_side(p: Vector3) -> bool:
	return absf(absf(p.x) - 2.5) < 0.0001


func _cell(p: Vector2, size: float) -> Vector2i:
	return Vector2i(floori(p.x / size), floori(p.y / size))


## Index projected triangle bounds so seam and track samples visit nearby faces.
func _index_triangles(vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	triangle_bins.clear()
	vertex_bins.clear()
	for t in range(0, indices.size(), 3):
		var a := vertices[indices[t]]
		var b := vertices[indices[t + 1]]
		var c := vertices[indices[t + 2]]
		var low := _cell(Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z))), SURFACE_BIN_SIZE)
		var high := _cell(Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z))), SURFACE_BIN_SIZE)
		for x in range(low.x, high.x + 1):
			for z in range(low.y, high.y + 1):
				var cell := Vector2i(x, z)
				if not triangle_bins.has(cell):
					triangle_bins[cell] = []
				triangle_bins[cell].append(t)


## Interpolate the actual projected triangle planes, including along shared edges.
func _height_at(p: Vector2, vertices: PackedVector3Array, indices: PackedInt32Array) -> float:
	var height := NAN
	var interiors := 0
	for t: int in triangle_bins.get(_cell(p, SURFACE_BIN_SIZE), []):
		var a := vertices[indices[t]]
		var b := vertices[indices[t + 1]]
		var c := vertices[indices[t + 2]]
		var av := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - av
		var ac := Vector2(c.x, c.z) - av
		var ap := p - av
		var determinant := ab.cross(ac)
		if absf(determinant) < 0.000001:
			continue
		var u := ap.cross(ac) / determinant
		var v := ab.cross(ap) / determinant
		if u < -0.00001 or v < -0.00001 or u + v > 1.00001:
			continue
		var candidate := a.y * (1.0 - u - v) + b.y * u + c.y * v
		if is_finite(height):
			_check(absf(candidate - height) < 0.0001, "Shared face heights agree at %s" % p)
		height = candidate
		if u > 0.00001 and v > 0.00001 and u + v < 0.99999:
			interiors += 1
	_check(interiors <= 1, "No overlapping triangle interiors at %s" % p)
	return height


## Find the normal of the face under a projected sole sample.
func _normal_at(p: Vector2, vertices: PackedVector3Array, indices: PackedInt32Array) -> Vector3:
	for t: int in triangle_bins.get(_cell(p, SURFACE_BIN_SIZE), []):
		var a := vertices[indices[t]]
		var b := vertices[indices[t + 1]]
		var c := vertices[indices[t + 2]]
		var av := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - av
		var ac := Vector2(c.x, c.z) - av
		var determinant := ab.cross(ac)
		if absf(determinant) < 0.000001:
			continue
		var u := (p - av).cross(ac) / determinant
		var v := ab.cross(p - av) / determinant
		if u >= -0.00001 and v >= -0.00001 and u + v <= 1.00001:
			return (c - a).cross(b - a).normalized()
	return Vector3.ZERO


## Sample two soles 21 cm apart on straight paths through the interior.
func _check_foot_separation(vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var separated := 0
	var samples := 0
	for x: float in [-1.5, 0.0, 1.5]:
		var track_separated := 0
		for step in range(91):
			var z := -4.5 + step * 0.1
			var left := Vector2(x - 0.105, z)
			var right := Vector2(x + 0.105, z)
			var left_normal := _normal_at(left, vertices, indices)
			var right_normal := _normal_at(right, vertices, indices)
			_check(left_normal != Vector3.ZERO and right_normal != Vector3.ZERO, "Both soles have a face")
			var left_height := _height_at(left, vertices, indices)
			var right_height := _height_at(right, vertices, indices)
			if absf(left_height - right_height) >= 0.003 and left_normal.dot(right_normal) < cos(deg_to_rad(3.0)):
				separated += 1
				track_separated += 1
			samples += 1
		_check(float(track_separated) / 91.0 >= 0.15, "Frequent distinct soles along x=%.1f" % x)
	var fraction := float(separated) / maxi(samples, 1)
	print("Distinct sole heights and normals at 21 cm separation: %.3f" % fraction)
	_check(fraction >= 0.25, "Soles frequently sample distinct heights and slopes")


## Count turns with 6 cm of prominence along a straight walking track.
func _check_track(x: float, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var direction := 0
	var peaks := 0
	var dips := 0
	var extreme := 0.0
	for step in range(121):
		var z := -6.0 + step * 0.1
		var h := _height_at(Vector2(x, z), vertices, indices)
		_check(is_finite(h), "Track x=%.1f has coverage at z=%.2f" % [x, z])
		if not is_finite(h):
			continue
		if step == 0:
			extreme = h
		elif direction == 0:
			if absf(h - extreme) >= 0.06:
				direction = 1 if h > extreme else -1
				extreme = h
		elif direction > 0:
			if h > extreme:
				extreme = h
			elif extreme - h >= 0.06:
				peaks += 1
				direction = -1
				extreme = h
		else:
			if h < extreme:
				extreme = h
			elif h - extreme >= 0.06:
				dips += 1
				direction = 1
				extreme = h
	_check(peaks >= 2 and dips >= 1, "Track x=%.1f has multiple rises and dips (%d peaks, %d dips)" % [x, peaks, dips])


func _triangle_key(a: int, b: int, c: int) -> Vector3i:
	if a <= b and a <= c:
		return Vector3i(a, b, c)
	if b <= a and b <= c:
		return Vector3i(b, c, a)
	return Vector3i(c, a, b)


func _face_set(faces: PackedVector3Array, transform: Transform3D, lookup: Dictionary) -> Dictionary:
	var result := {}
	_check(faces.size() % 3 == 0, "Complete triangles")
	for i in range(0, faces.size() - 2, 3):
		var a := _vertex_index(transform * faces[i], lookup)
		var b := _vertex_index(transform * faces[i + 1], lookup)
		var c := _vertex_index(transform * faces[i + 2], lookup)
		_check(a >= 0 and b >= 0 and c >= 0, "Face vertices match authored grid")
		var key := _triangle_key(a, b, c)
		_check(not result.has(key), "No duplicate mesh or collision faces")
		result[key] = true
	return result


## ArrayMesh may quantize vertices when SurfaceTool commits the mesh.
func _vertex_index(point: Vector3, lookup: Dictionary) -> int:
	if lookup.has(point):
		return int(lookup[point])
	var cell := _cell(Vector2(point.x, point.z), VERTEX_BIN_SIZE)
	for x in range(cell.x - 1, cell.x + 2):
		for z in range(cell.y - 1, cell.y + 2):
			for vertex: Vector3 in vertex_bins.get(Vector2i(x, z), []):
				if vertex.distance_to(point) <= VERTEX_TOLERANCE:
					return int(lookup[vertex])
	return -1


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
