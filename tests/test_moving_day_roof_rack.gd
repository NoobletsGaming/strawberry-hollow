extends "res://tests/test_moving_day_cabin_envelope.gd"
## Look through the roof from inside at the four rubber feet. The clearance
## is against the actual paint triangles, independent of the fitted curve.

func _foot(p: Vector3) -> int:
	var rear := p.z > 0.5
	if absf(absf(p.x) - 0.51) > 0.0651 or absf(p.z - (1.15 if rear else -0.28)) > 0.0901:
		return -1
	if p.y < 1.7 or p.y > 1.82:
		return -1
	return (2 if rear else 0) + (1 if p.x > 0.0 else 0)

func _run() -> void:
	var source := CAR.new().load_model()
	_check(source != null, "Hatchback loaded")
	if source == null:
		quit(1)
		return
	_index_roof(source)
	var arrays := source.surface_get_arrays(1)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var hits := [0, 0, 0, 0]
	var feet := [INF, INF, INF, INF]
	var tops := [-INF, -INF, -INF, -INF]
	var contact := [0, 0, 0, 0]
	var midpoints := 0
	for i in vertices.size():
		var p := vertices[i]
		var index := _foot(p)
		if index < 0:
			continue
		hits[index] += 1
		var clearance := p.y - _roof_height(p)
		feet[index] = minf(feet[index], clearance)
		tops[index] = maxf(tops[index], p.y)
		_check(normals[i].is_finite() and absf(normals[i].length() - 1.0) < 0.001, "No collapsed rubber normals")
		if clearance >= 0.0 and clearance < 0.0005:
			contact[index] += 1
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var index := _foot(a)
		if index < 0:
			continue
		var center := (a + vertices[indices[i + 1]] + vertices[indices[i + 2]]) / 3.0
		feet[index] = minf(feet[index], center.y - _roof_height(center))
		midpoints += 1
	print("RACK vertices ", hits, " centers ", midpoints, " minimum ", feet, " tops ", tops, " within 0.5mm ", contact)
	for i in 4:
		_check(hits[i] == 1014, "Each pad is present on the stock car")
		_check(feet[i] > 0.0 and contact[i] > 20, "The base rests on the outer roof without protruding inside")
		_check(absf(tops[i] - (1.80114 if i >= 2 else 1.811)) < 0.00001, "Chrome socket height unchanged")
	_check(midpoints == 6912, "Every rubber triangle on all four bases")
	print("MOVING DAY ROOF RACK ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
