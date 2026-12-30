extends Node3D
## Small, hand-placed patches around the commons and the guest room. The same
## five models are instanced in three areas, so distant beds can be culled.
const FORM := preload("res://features/hollow/art/forms.gd")
const REVIEW_SWITCH := "HOLLOW_HIDE_SPRING"
const MODEL_COUNT := 5
static var _models: Array[ArrayMesh] = []

static func enabled() -> bool:
	return not OS.is_debug_build() or OS.get_environment(REVIEW_SWITCH) != "1"

static func _surface(base: Vector3, along: Vector3, across: Vector3, length: float,
		width: float, rise: float, q: Vector2) -> Vector3:
	return base + along * (length * q.y) + across * (width * q.x) + Vector3.UP * (
		rise * q.y + 0.022 * sin(PI * q.y) - 0.020 * q.x * q.x)

static func _heart(f, base: Vector3, along: Vector3, length: float, width: float,
		rise: float, tone: Color) -> void:
	var across := along.cross(Vector3.UP).normalized()
	var sides := 32
	var rings := 4
	var middle := Vector2(0.0, 0.53)
	# Each leaflet has a rounded belly, a shallow fold and a notch at its tip.
	# Two surfaces meet along the rim, giving the leaf a soft, solid edge.
	for back in 2:
		var first: int = f.vertices.size()
		for row in rings + 1:
			var u := maxf(0.001, float(row) / rings)
			for j in sides:
				var a := TAU * j / sides
				var y := (13.0 * cos(a) - 5.0 * cos(2.0*a) - 2.0 * cos(3.0*a)
					- cos(4.0*a) + 17.0) / 30.0 + 0.15 * pow(maxf(0.0, cos(a)), 16.0)
				var sine := sin(a)
				var x := sine * sine * sine
				var q := middle.lerp(Vector2(x, y), u)
				var dome := (1.0 - u * u) * (0.015 if back == 0 else -0.008)
				var at := _surface(base, along, across, length, width, rise, q) + Vector3.UP * dome
				var normal := (Vector3.UP + across * (q.x * 0.26) - along * (rise / length * 0.7)).normalized()
				if back == 1:
					normal = -normal
				var paint := tone.darkened(0.13 * absf(q.x) + (0.19 if back == 1 else 0.0))
				paint = paint.lightened(0.07 * q.y)
				f.put(at, normal, paint.srgb_to_linear())
			if row == 0:
				continue
			for j in sides:
				var a: int = first + (row - 1) * sides + j
				var b: int = first + (row - 1) * sides + (j + 1) % sides
				var c := a + sides
				var d := b + sides
				var order: Array = [a, c, b, b, c, d] if back == 0 else [a, b, c, b, d, c]
				for index: int in order:
					f.triangles.append(index)
	# A pale midrib and two pairs of fine branching veins catch the light.
	var vein := tone.lightened(0.22)
	var line := []
	for j in 7:
		var y := 0.88 * j / 6.0
		var u := clampf(absf(y - 0.53) / (0.53 if y < 0.53 else 0.37), 0.0, 1.0)
		line.append(_surface(base, along, across, length, width, rise, Vector2(0, y))
			+ Vector3.UP * (0.016 * (1.0 - u*u) + 0.001))
	f.twig(PackedVector3Array(line), PackedFloat32Array([0.0022,0.0020,0.0017,0.0015,0.0012,0.0010,0.0006]), vein, 5)
	for side: float in [-1.0, 1.0]:
		for k in 2:
			var y := 0.32 + k * 0.22
			var a := _surface(base, along, across, length, width, rise, Vector2(0, y)) + Vector3.UP * 0.014
			var b := _surface(base, along, across, length, width, rise,
				Vector2(side * (0.64 if k else 0.48), y + 0.19)) + Vector3.UP * 0.006
			f.path(a, a.lerp(b, 0.53) + Vector3.UP * 0.002, b, 0.0012, 0.0004, vein, 3, 4)

static func _clover(variant: int, material: Material) -> ArrayMesh:
	var f := FORM.new()
	var colours := [Color("81a831"), Color("719a2d"), Color("9cb746")]
	for stem in 3:
		var a := stem * 2.39996 + variant * 0.73
		var dir := Vector3(cos(a), 0, sin(a))
		var root := dir * 0.025
		var tip := dir * (0.09 + stem * 0.032) + Vector3.UP * (0.19 + 0.045 * ((stem + variant) % 3))
		f.path(root, root.lerp(tip, 0.60) - dir * 0.048, tip, 0.010, 0.004, Color("71912c"), 7, 6)
		for petiole in 3:
			var turn := a + TAU * petiole / 3.0
			var ray := Vector3(cos(turn), 0, sin(turn))
			_heart(f, tip, ray, 0.125 + 0.014 * ((stem + petiole) % 3),
				0.073 + 0.007 * ((stem + variant) % 2), 0.014 - 0.009 * petiole,
				colours[(stem + petiole + variant) % 3])
	return f.mesh(material)

static func _fern(material: Material) -> ArrayMesh:
	var f := FORM.new()
	for i in 5:
		var a := i * 2.39996 + 0.2
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var root := dir * 0.015
		var mid := dir * (0.14 + 0.018*i) + Vector3.UP * (0.49 - 0.025*i)
		var tip := dir * (0.39 + 0.025*i) + Vector3.UP * (0.26 - 0.018*i)
		f.path(root, mid, tip, 0.011, 0.002, Color("729134"), 11, 6)
		for pair in 6:
			var t := 0.22 + pair * 0.126
			var p := root.lerp(mid, t).lerp(mid.lerp(tip, t), t)
			var extent := (0.095 + 0.025 * sin(PI * t)) * (1.0 - 0.67 * t)
			for s: float in [-1.0, 1.0]:
				var leaf := (side * s + dir * 0.60 + Vector3.UP * 0.15).normalized()
				var axes := Basis(Quaternion(Vector3.UP, leaf))
				f.oval(p + leaf * extent * 0.57, Vector3(extent*0.24, extent*0.56, extent*0.13),
					Color("739b36") if pair % 2 else Color("8fab42"), axes, 8, 5, 0.48)
	return f.mesh(material)

static func _flowers(variant: int, material: Material) -> ArrayMesh:
	var f := FORM.new()
	var petal_tone := Color("d492c6") if variant == 0 else Color("f4c86a")
	for i in 3:
		var a := i * 2.39996 + 0.56 * variant
		var dir := Vector3(cos(a), 0, sin(a))
		var root := dir * 0.018
		var tip := dir * (0.12 + i*0.045) + Vector3.UP * (0.20 + 0.055 * i)
		f.path(root, root.lerp(tip, 0.60) - dir * 0.048, tip, 0.007, 0.003, Color("718d37"), 7, 6)
		for s: float in [-1.0, 1.0]:
			var ray := (dir * 0.55 + Vector3(-dir.z, 0.5, dir.x) * s).normalized()
			f.oval(root.lerp(tip, 0.28) + ray * 0.045, Vector3(0.020,0.065,0.012),
				Color("829d40"), Basis(Quaternion(Vector3.UP, ray)), 8, 5, 0.48)
		for petal in 5:
			var turn := TAU * petal / 5.0 + a
			var ray := Vector3(cos(turn), 0.32, sin(turn)).normalized()
			f.oval(tip + ray * 0.035, Vector3(0.022,0.034,0.012), petal_tone,
				Basis(Quaternion(Vector3.UP, ray)), 8, 6, 0.18)
		f.oval(tip + Vector3.UP * 0.009, Vector3(0.022,0.015,0.022), Color("e3a845"), Basis.IDENTITY, 10, 6)
	return f.mesh(material)

static func _make_models() -> Array[ArrayMesh]:
	if not _models.is_empty():
		return _models
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.76
	mat.metallic_specular = 0.16
	_models.append(_clover(0, mat))
	_models.append(_clover(1, mat))
	_models.append(_fern(mat))
	_models.append(_flowers(0, mat))
	_models.append(_flowers(1, mat))
	return _models

static func placements() -> Array:
	# Retain the authored transforms on the CPU. The headless renderer does not
	# retain MultiMesh buffers, so it cannot read them back for layout tests.
	var rng := RandomNumberGenerator.new()
	rng.seed = 128804
	# [kind, centre x/z, spread x/z, count]. Paths, seats, door and the work
	# marks have room around them. Clusters follow the sheltered edges of soil.
	var sites := [
		[0, Vector2(-1.69,-29.13), Vector2(0.35,0.38), 3],
		[2, Vector2(1.83,-29.48), Vector2(0.18,0.33), 2],
		[0, Vector2(-3.67,-31.55), Vector2(0.62,0.50), 5],
		[1, Vector2(-4.15,-32.75), Vector2(0.36,0.45), 2],
		[2, Vector2(-4.35,-35.95), Vector2(0.33,0.38), 3],
		[1, Vector2(-6.02,-38.10), Vector2(0.37,0.80), 3],
		[0, Vector2(-5.20,-39.65), Vector2(0.54,0.73), 6],
		[2, Vector2(-5.79,-37.13), Vector2(0.45,0.55), 3],
		[0, Vector2(4.02,-32.00), Vector2(0.36,0.52), 4],
		[2, Vector2(4.14,-34.69), Vector2(0.30,0.43), 3],
		[1, Vector2(5.88,-36.48), Vector2(0.34,0.38), 2],
		[0, Vector2(7.12,-33.93), Vector2(0.55,0.24), 4],
		[2, Vector2(10.56,-35.07), Vector2(0.47,0.33), 3],
		[0, Vector2(11.34,-29.60), Vector2(0.65,0.27), 5],
		[1, Vector2(13.12,-35.24), Vector2(0.52,0.33), 3],
		[2, Vector2(16.91,-34.87), Vector2(0.53,0.42), 4],
		[0, Vector2(17.44,-29.70), Vector2(0.31,0.25), 3],
		[1, Vector2(19.40,-30.01), Vector2(0.51,0.22), 2],
		[0, Vector2(22.32,-32.00), Vector2(0.45,0.18), 3],
		[2, Vector2(24.76,-36.15), Vector2(0.38,0.53), 4],
		[1, Vector2(30.67,-37.60), Vector2(0.45,0.64), 3],
		[0, Vector2(30.53,-39.61), Vector2(0.36,0.63), 5],
		[2, Vector2(30.80,-41.42), Vector2(0.30,0.60), 4],
		[1, Vector2(30.73,-43.33), Vector2(0.35,0.59), 3],
		[0, Vector2(24.28,-42.44), Vector2(0.20,0.78), 4],
		[2, Vector2(25.28,-44.80), Vector2(0.63,0.24), 3],
	]
	var groups: Array = []
	for area in 3:
		var bucket := []
		for model in MODEL_COUNT:
			bucket.append([])
		groups.append(bucket)
	for site: Array in sites:
		var centre: Vector2 = site[1]
		var spread: Vector2 = site[2]
		var kind: int = site[0]
		var taken: Array[Vector2] = []
		for i in int(site[3]):
			var p := centre
			for attempt in 12:
				var a := rng.randf_range(0.0, TAU)
				var r := sqrt(rng.randf())
				p = centre + Vector2(cos(a), sin(a)) * spread * r
				var clear := true
				for previous: Vector2 in taken:
					if p.distance_to(previous) < 0.22:
						clear = false
						break
				if clear:
					break
			taken.append(p)
			var model := (rng.randi_range(0,1) if kind == 0 else 2 if kind == 1 else rng.randi_range(3,4))
			var area := 0 if p.x < 5.0 else 1 if p.x < 20.0 else 2
			var scale := rng.randf_range(0.73, 1.13)
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * scale)
			groups[area][model].append(Transform3D(basis, Vector3(p.x, 2.205, p.y)))
	return groups

func grow() -> void:
	if not enabled():
		return
	var models := _make_models()
	var groups := placements()
	for area in 3:
		for model in models.size():
			var points: Array = groups[area][model]
			if points.is_empty():
				continue
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = models[model]
			batch.instance_count = points.size()
			for i in points.size():
				batch.set_instance_transform(i, points[i])
			var patch := MultiMeshInstance3D.new()
			patch.name = "Spring%d_%d" % [area, model]
			patch.multimesh = batch
			patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(patch)
