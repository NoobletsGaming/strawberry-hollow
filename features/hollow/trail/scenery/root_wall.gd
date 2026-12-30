extends RefCounted
## Finish the old root wall at the west cottage. The relief and the little
## plants are batched once with the original wall, without adding collision.

const FORM := preload("res://features/hollow/art/forms.gd")
const BARK := preload("res://features/hollow/trail/scenery/root_wall_bark.gdshader")
const LEAF := preload("res://features/hollow/trail/scenery/crown.gdshader")

static func dress(wall: Node3D) -> void:
	var bark := ShaderMaterial.new()
	bark.shader = BARK
	for child in wall.find_children("*", "MeshInstance3D", true, false):
		(child as MeshInstance3D).material_override = bark
	var rng := RandomNumberGenerator.new()
	rng.seed = 183091
	var wood := FORM.new()
	for side: float in [-1.0, 1.0]:
		# Unequal buttresses rise from the soil and draw together in the old
		# wall. Smaller forks disappear into their sides before reaching it.
		var feet: Array[float] = [-2.11, -0.94, 0.34, 1.82]
		for i in feet.size():
			var start := feet[i] + rng.randf_range(-0.08, 0.08)
			var end := clampf(start * 0.59 + rng.randf_range(-0.21, 0.21), -1.85, 1.85)
			_ridge(wood, side, start, end, -0.075, rng.randf_range(1.92, 3.17),
				rng.randf_range(0.43, 0.57), rng.randf_range(0.22, 0.30), rng.randf_range(0.0, TAU))
			if i != 2:
				var toe := start + (-0.49 if i == 0 else 0.50)
				_ridge(wood, side, clampf(toe, -2.56, 2.56), start, -0.075, rng.randf_range(0.64, 1.05),
					rng.randf_range(0.20, 0.29), rng.randf_range(0.12, 0.18), rng.randf_range(0.0, TAU))
	wood.finish(wall, "RaisedRootWood", bark, false)
	var green := FORM.new()
	for side: float in [-1.0, 1.0]:
		# Unequal groups of three leaflets grow around the root feet. The
		# nearest tips spread onto the moss, leaving the walk entirely free.
		var beds: Array[float] = [-2.51, -1.89, -1.10, -0.66, 0.18, 0.91, 1.82, 2.40]
		for i in beds.size():
			var z := beds[i] + rng.randf_range(-0.07, 0.07)
			var face := 0.48 + smoothstep(2.10, 2.72, absf(z)) * 0.55
			var count := 1 + int(i % 3 != 2)
			for j in count:
				var root := Vector3(side * face, 0.035, z + rng.randf_range(-0.13, 0.13))
				var bud := root + Vector3(side * rng.randf_range(0.10, 0.32),
					rng.randf_range(0.10, 0.32), rng.randf_range(-0.18, 0.18))
				green.path(root, root.lerp(bud, 0.56) - Vector3.RIGHT * side * 0.034, bud,
					0.012, 0.004, Color("718b36"), 6, 5)
				var turn := rng.randf_range(-0.22, 0.22)
				for leaflet in 3:
					var a := turn + (float(leaflet) - 1.0) * rng.randf_range(1.02, 1.26)
					var ray := Vector3(side * cos(a), rng.randf_range(0.05, 0.21), sin(a)).normalized()
					var span := Vector3.UP.cross(ray).normalized() * rng.randf_range(0.085, 0.125)
					var tip := bud + ray * rng.randf_range(0.16, 0.25)
					_leaf(green, bud, tip, span, rng.randf_range(0.022, 0.048),
						Color(["789742", "92ab4c", "6d9140", "a0b453"][(i + j + leaflet) % 4]))
	var leaf_paint := ShaderMaterial.new()
	leaf_paint.shader = LEAF
	green.finish(wall, "RootFootLeaves", leaf_paint, false)

static func _ridge_point(side: float, start: float, end: float, bottom: float, top: float,
		width: float, lift: float, phase: float, t: float, across: float) -> Vector3:
	var u := clampf(t, 0.0, 1.0)
	var bend := sin(PI * u) * sin(4.7 * u + phase) * 0.15
	var z := lerpf(start, end, smoothstep(0.0, 1.0, u)) + bend
	z += across * width * (1.0 - 0.76 * u)
	var flank := pow(maxf(0.0, 1.0 - across * across), 1.20)
	var raised := pow(maxf(0.0, 1.0 - u), 0.72) * (0.84 + 0.16 * sin(PI * u))
	# Bury the edges just inside the original wall so the flanks join it.
	return Vector3(side * (0.426 + (0.019 + lift * raised) * flank), lerpf(bottom, top, u), z)

static func _ridge(form, side: float, start: float, end: float, bottom: float, top: float,
		width: float, lift: float, phase: float) -> void:
	const ROWS := 18
	const COLS := 6
	for i in ROWS + 1:
		var t := float(i) / ROWS
		for j in COLS + 1:
			var across := float(j) / COLS * 2.0 - 1.0
			var p := _ridge_point(side, start, end, bottom, top, width, lift, phase, t, across)
			var dy := _ridge_point(side, start, end, bottom, top, width, lift, phase, minf(1.0, t + 0.001), across) \
				- _ridge_point(side, start, end, bottom, top, width, lift, phase, maxf(0.0, t - 0.001), across)
			var dz := _ridge_point(side, start, end, bottom, top, width, lift, phase, t, minf(1.0, across + 0.001)) \
				- _ridge_point(side, start, end, bottom, top, width, lift, phase, t, maxf(-1.0, across - 0.001))
			var n := dy.cross(dz).normalized()
			if n.x * side < 0.0:
				n = -n
			form.put(p, n, Color.WHITE)
		if i > 0:
			form.connect_strip(form.vertices.size() - 2 * (COLS + 1), COLS, side < 0.0)

static func _leaf(form, root: Vector3, tip: Vector3, span: Vector3, rise: float, tone: Color) -> void:
	const ROWS := 8
	const COLS := 4
	var across_axis := span.normalized()
	var along := (tip - root).normalized()
	for i in ROWS + 1:
		var t := float(i) / ROWS
		var arch := maxf(0.0, sin(PI * t))
		for j in COLS + 1:
			var v := float(j) / COLS * 2.0 - 1.0
			var lobe := 0.26 * arch * smoothstep(0.48, 0.84, t) * absf(v)
			var p := root.lerp(tip, t + lobe) + span * (pow(arch, 0.70) * v) \
				+ Vector3.UP * arch * (rise - span.length() * 0.24 * v * v)
			var n := (Vector3.UP + across_axis * (v * 0.34) - along * (t - 0.48) * 0.20).normalized()
			var ink := tone.darkened(0.12 * (1.0 - t) + 0.07 * absf(v)).srgb_to_linear()
			form.put(p, n, ink, Vector2(float(j) / COLS, t))
		if i > 0:
			form.connect_strip(form.vertices.size() - 2 * (COLS + 1), COLS)
