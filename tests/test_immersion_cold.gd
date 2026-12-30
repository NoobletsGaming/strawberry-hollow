extends "res://tests/sandboxed_test.gd"
## Run in a fresh test process on the original and staged versions. Times
## include mesh creation, but exclude scene insertion and the accuracy checks.

const UNDER := preload("res://features/hollow/immersion/underfoot/understory.gd")
var _failures := 0
var _max_crown := 0.0
var _max_normal := 0.0


func _reference_crown(layer: UNDER, site: int, offset: Vector2) -> float:
	var radius := offset.length()
	if radius < 0.00001:
		return 0.0
	var col := (atan2(offset.y, offset.x) - 0.81*site)*float(UNDER.AROUND)/TAU
	var low := float(UNDER.BANDS)*0.5
	var high := float(UNDER.BANDS)
	for iteration in 12:
		var mid := (low + high)*0.5
		var p: Vector3 = layer._berry_point(Vector3.ZERO, site, col, mid)
		if Vector2(p.x, p.z).length() > radius:
			low = mid
		else:
			high = mid
	return layer._berry_point(Vector3.ZERO, site, col, (low + high)*0.5).y


func _reference_normal(layer: UNDER, cap: Vector3, site: int, col: float, row: float) -> Vector3:
	if row < 0.001:
		return Vector3.DOWN
	if row > float(UNDER.BANDS) - 0.001:
		return Vector3.UP
	var along: Vector3 = layer._berry_point(cap, site, col, minf(float(UNDER.BANDS), row + 0.001)) \
		- layer._berry_point(cap, site, col, maxf(0.0, row - 0.001))
	var around: Vector3 = layer._berry_point(cap, site, col + 0.001, row) \
		- layer._berry_point(cap, site, col - 0.001, row)
	return along.cross(around).normalized()


func _check_samples(layer: UNDER) -> void:
	for site in UNDER.FRUIT.size():
		var cap := Vector3(0.4 + site, 1.7, -0.9)
		for row in UNDER.BANDS + 1:
			for col in UNDER.AROUND:
				var n: Vector3 = layer._berry_normal(cap, site, col + 0.37, row)
				var ref := _reference_normal(layer, cap, site, col + 0.37, row)
				_max_normal = maxf(_max_normal, n.distance_to(ref))
		for leaf in 5:
			var angle := 1.79*site + TAU*leaf/5.0
			var axis := Vector2(cos(angle), sin(angle))
			var side := Vector2(-axis.y, axis.x)
			var reach := 0.059 + 0.007*sin(2.1*leaf + angle)
			for i in 8:
				var t := float(i)/7.0
				var width := 0.0012 + 0.023*pow(maxf(0.0, sin(PI*pow(t, 0.78))), 0.70)*(1.0 - 0.28*t)
				for j in 3:
					var u := float(j) - 1.0
					var offset := axis*(reach*t) + side*(width*u + 0.004*sin(2.3*angle + leaf)*t*t)
					var got: float = layer._crown_y(site, offset)
					_max_crown = maxf(_max_crown, absf(got - _reference_crown(layer, site, offset)))
	if _max_crown > 0.000001 or _max_normal > 0.00001:
		_failures += 1
		printerr("FAIL: fruit samples differ from the original")


func _initialize() -> void:
	var first := UNDER.new()
	root.add_child(first)
	var start := Time.get_ticks_usec()
	first.setup()
	var cold := Time.get_ticks_usec() - start
	var meshes: Array[Mesh] = []
	for i in 4:
		meshes.append((first.get_child(i) as MeshInstance3D).mesh)
	first.free()

	# The shared seasonal resources must survive a visit and be reused.
	var warm := PackedInt64Array()
	for iteration in 8:
		var layer := UNDER.new()
		root.add_child(layer)
		start = Time.get_ticks_usec()
		layer.setup()
		warm.append(Time.get_ticks_usec() - start)
		for i in 4:
			if (layer.get_child(i) as MeshInstance3D).mesh != meshes[i]:
				_failures += 1
				printerr("FAIL: seasonal mesh was not reused")
		layer.free()

	# Bypass the shared cache to isolate the summer geometry builder.
	var summer := PackedInt64Array()
	var probe := UNDER.new()
	for iteration in 3:
		start = Time.get_ticks_usec()
		var geometry := UNDER.Geometry.new()
		probe._summer(geometry)
		var mesh: ArrayMesh = geometry.finish()
		summer.append(Time.get_ticks_usec() - start)
		if mesh.get_surface_count() != 1:
			_failures += 1
			printerr("FAIL: summer mesh has no single surface")
		mesh = null
		geometry = null
	_check_samples(probe)
	probe.free()
	warm.sort()
	summer.sort()
	print("immersion cold setup us=", cold, " warm setup median us=", (warm[3] + warm[4])/2,
		" uncached summer median us=", summer[1])
	print("immersion sample max crown m=", _max_crown, " normal vector delta=", _max_normal,
		" failures=", _failures)
	quit(1 if _failures else 0)
