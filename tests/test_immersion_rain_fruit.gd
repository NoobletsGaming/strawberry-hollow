extends "res://tests/sandboxed_test.gd"
## The summer berries have recessed achenes and a clear, attached stalk.

const UNDER := preload("res://features/hollow/immersion/underfoot/understory.gd")
const BANK := preload("res://features/hollow/immersion/rise.gd")
var _checks := 0
var _failures := 0


func _expect(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)


func _caps() -> PackedVector3Array:
	var result := PackedVector3Array()
	for site in UNDER.FRUIT:
		var spot: Vector3 = site[0]
		result.append(BANK.sample_surface(spot.x, spot.z) + Vector3.UP*spot.y)
	return result


func _base(site: int) -> Vector3:
	var spot: Vector3 = UNDER.FRUIT[site][0]
	var offset: Vector2 = UNDER.FRUIT[site][1]
	return BANK.sample_surface(spot.x + offset.x, spot.z + offset.y) - Vector3.UP*0.012


func _check_skin(layer: UNDER, points: PackedVector3Array, settings: PackedVector2Array) -> void:
	var caps := _caps()
	var attached := true
	var tucked := true
	var finite := true
	for site in caps.size():
		var cells: Dictionary = layer._pip_cells(site)
		_expect(cells.size() == UNDER.PIPS_PER_BERRY, "staggered achenes per berry")
		var centers := PackedVector3Array()
		for key: Vector2i in cells:
			var uv: Vector2 = cells[key]
			var p: Vector3 = layer._berry_point(caps[site], site, key.x + uv.x, key.y + uv.y)
			var n: Vector3 = layer._berry_normal(caps[site], site, key.x + uv.x, key.y + uv.y)
			for prior in centers:
				_expect(p.distance_to(prior) > 0.018, "achenes have separate seed beds")
			centers.append(p)
			var inset := p - n*UNDER.DIMPLE_DEPTH
			var skin_found := false
			var pip_count := 0
			var pip_low := INF
			var pip_high := -INF
			for i in points.size():
				if is_equal_approx(settings[i].y, -1.0) and points[i].distance_to(inset) < 0.00005:
					skin_found = true
				if is_equal_approx(settings[i].y, -2.0) and points[i].distance_to(inset) < 0.009:
					pip_count += 1
					var height := (points[i] - inset).dot(n)
					pip_low = minf(pip_low, height)
					pip_high = maxf(pip_high, height)
					tucked = tucked and (points[i] - p).dot(n) < -0.0015
			attached = attached and skin_found and pip_count == 8 and pip_low < -0.0001 and pip_high > 0.0018
	for p in points:
		finite = finite and p.is_finite()
	_expect(finite, "all summer vertices are finite")
	_expect(attached, "every achene crosses the base of an actual recessed skin cup")
	_expect(tucked, "golden achenes stay below the undimpled skin")


func _check_caps(points: PackedVector3Array, roots: PackedVector2Array,
		settings: PackedVector2Array, colours: PackedColorArray) -> void:
	var caps := _caps()
	var healthy := true
	for site in caps.size():
		var base := _base(site)
		var first := -1
		for i in points.size():
			if roots[i].is_equal_approx(Vector2(base.x, base.z)) and settings[i].y < -0.5:
				first = i
				break
		if first < UNDER.STEM_SIDES:
			healthy = false
			continue
		var tip := Vector3.ZERO
		for i in range(first - UNDER.STEM_SIDES, first):
			tip += points[i]/float(UNDER.STEM_SIDES)
			healthy = healthy and is_equal_approx(settings[i].x, base.y) \
				and absf(colours[i].a - 0.70) < 0.004
		healthy = healthy and tip.distance_to(caps[site] - Vector3.UP*0.003) < 0.0001
		for i in first:
			if roots[i].is_equal_approx(Vector2(base.x, base.z)):
				healthy = healthy and is_equal_approx(settings[i].x, base.y)
	_expect(healthy, "four stalk tips enter their caps with matching growth and wind anchors")


func _check_calyx(layer: UNDER, points: PackedVector3Array) -> void:
	var caps := _caps()
	var attached := true
	for site in caps.size():
		for leaf in 5:
			var angle := 1.79*site + TAU*float(leaf)/5.0
			for row in [0, 3, 7]:
				var t := float(row)/7.0
				var p: Vector3 = layer._sepal_point(caps[site], site, angle, leaf, t, 0.0)
				var offset := Vector2(p.x - caps[site].x, p.z - caps[site].z)
				var height := p.y - caps[site].y - layer._crown_y(site, offset)
				var found := false
				for vertex in points:
					if vertex.distance_to(p) < 0.00005:
						found = true
						break
				attached = attached and found and height >= -0.0041 and height < 0.009
	_expect(attached, "broad calyx leaves follow the shoulder and touch at their tips")


func _check_skin_winding(points: PackedVector3Array, normals: PackedVector3Array,
		settings: PackedVector2Array, indices: PackedInt32Array) -> void:
	var outward := true
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if settings[a].y >= -0.5 or settings[b].y >= -0.5 or settings[c].y >= -0.5:
			continue
		var face := (points[b] - points[a]).cross(points[c] - points[a])
		outward = outward and face.dot(normals[a] + normals[b] + normals[c]) <= 0.00000001
	_expect(outward, "seed cups and achenes keep outward winding")


## Check the swept stalk against each berry's section, including its own.
## The last six percent enters the calyx deliberately.
func _check_stalks(layer: UNDER) -> void:
	var caps := _caps()
	var clear := true
	for site in caps.size():
		var path: PackedVector3Array = layer._stem_controls(site, _base(site), caps[site])
		for step in 94:
			var t := float(step) / 100.0
			var at: Vector3 = path[0].bezier_interpolate(path[1], path[2], path[3], t)
			var stalk_radius := lerpf(0.013, 0.0065, t)
			for other in caps.size():
				var cap: Vector3 = caps[other]
				if at.y <= cap.y - 0.166 or at.y >= cap.y:
					continue
				var low := 0.0
				var high := float(UNDER.BANDS)
				for iteration in 20:
					var mid := (low + high)*0.5
					if layer._berry_point(cap, other, 0.0, mid).y < at.y:
						low = mid
					else:
						high = mid
				var angle := atan2(at.z - cap.z, at.x - cap.x)
				var col := (angle - 0.81*other)*float(UNDER.AROUND)/TAU
				var edge: Vector3 = layer._berry_point(cap, other, col, (low + high)*0.5)
				var radius := Vector2(edge.x - cap.x, edge.z - cap.z).length()
				var distance := Vector2(at.x - cap.x, at.z - cap.z).length()
				# The same growth scale applies to both. Bound their differential
				# wind displacement at full gust, including the stem's flex ramp.
				var wind := 0.70*(1.0 - t)*Vector2(0.022, 0.012).length()
				var gap := 0.88*(distance - radius - stalk_radius) - wind
				clear = clear and gap > -0.001
		_expect(path[-1].distance_to(caps[site]) < 0.004, "stalk ends at its calyx")
	_expect(clear, "stalks clear their own and neighbouring fruit")


func _project(p: Vector3, eye: Vector3, forward: Vector3, right: Vector3, up: Vector3) -> Vector2:
	var d := p - eye
	return Vector2(d.dot(right), d.dot(up)) / d.dot(forward)


func _check_view(layer: UNDER) -> void:
	# Match the close view in the rain story. Its neighbouring fruit must
	# remain clear of the second stalk in projection as well as in space.
	var caps := _caps()
	var target: Vector3 = BANK.sample_surface(-1.25, -1.122) + Vector3.UP*0.247
	var eye := target + Vector3(0.15, 0.21, -0.65)
	var forward := eye.direction_to(target)
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward).normalized()
	var visible := 0
	var cells: Dictionary = layer._pip_cells(1)
	for key: Vector2i in cells:
		var uv: Vector2 = cells[key]
		var p: Vector3 = layer._berry_point(caps[1], 1, key.x + uv.x, key.y + uv.y)
		var n: Vector3 = layer._berry_normal(caps[1], 1, key.x + uv.x, key.y + uv.y)
		if n.dot(p.direction_to(eye)) > 0.15:
			visible += 1
	_expect(visible >= 8, "the close view exposes a useful number of seed beds")
	var center := _project(caps[0] - Vector3.UP*0.083, eye, forward, right, up)
	var extent := Vector2.ZERO
	for row in UNDER.BANDS + 1:
		for col in UNDER.AROUND:
			var p: Vector3 = layer._berry_point(caps[0], 0, col, row)
			extent = extent.max((_project(p, eye, forward, right, up) - center).abs())
	var path: PackedVector3Array = layer._stem_controls(1, _base(1), caps[1])
	var closest := INF
	for step in 161:
		var t := float(step)/160.0
		var p := path[0].bezier_interpolate(path[1], path[2], path[3], t)
		var offset := (_project(p, eye, forward, right, up) - center) / extent
		closest = minf(closest, offset.length())
	_expect(closest > 1.35, "second stalk clears neighbouring fruit in the close view")


func _check_ripeness(layer: UNDER) -> void:
	var lower: Color = layer._berry_color(1, 4.0, 2.0)
	var shoulder: Color = layer._berry_color(1, 4.0, 10.0)
	var cheek: Color = layer._berry_color(1, 8.0, 10.0)
	_expect(shoulder.r > lower.r + 0.06, "the shoulder warms above the deeper fruit")
	_expect(absf(shoulder.g - cheek.g) > 0.01, "ripening varies gently around the fruit")
	_expect(shoulder.r < 0.90 and shoulder.g > 0.15, "ripe colour stays warm and restrained")


func _initialize() -> void:
	var layer := UNDER.new()
	root.add_child(layer)
	layer.season(1, 8)
	layer.setup()
	var summer := layer.get_child(1) as MeshInstance3D
	var data := summer.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var settings: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
	var roots: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
	var colours: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	_expect(float(indices.size())/3.0 < 6000.0, "summer stays within its existing budget")
	_check_caps(points, roots, settings, colours)
	_check_skin(layer, points, settings)
	_check_skin_winding(points, normals, settings, indices)
	_check_calyx(layer, points)
	_check_stalks(layer)
	_check_view(layer)
	_check_ripeness(layer)
	layer.free()
	print("test_immersion_rain_fruit: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
