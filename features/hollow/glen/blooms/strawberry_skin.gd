extends RefCounted
## Shared, hand-shaped surfaces for the strawberry. All coordinates are metres
## in the plant's local space. No random or simulation state is retained.

const BERRY_LENGTH := 0.53
const BERRY_RADIUS := 0.228
const SEED_COUNT := 96
const BLOOM := Vector3(-0.30, 0.84, 0.13)
const NECK := Vector3(0.31, 0.76, 0.12)


class StrawberrySurface extends RefCounted:
	var points := PackedVector3Array()
	var colours := PackedColorArray()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()

	func point(p: Vector3, colour: Color, tex := Vector2.ZERO) -> void:
		points.append(p)
		colours.append(colour)
		uv.append(tex)

	func stitch(first: int, sides: int, closed := true, flip := false) -> void:
		for j in sides if closed else sides - 1:
			var a := first + j
			var b := first + (j + 1) % sides
			var c := a + sides
			var d := b + sides
			if flip:
				indices.append_array(PackedInt32Array([a, b, c, c, b, d]))
			else:
				indices.append_array(PackedInt32Array([a, c, b, c, d, b]))

	func finish() -> ArrayMesh:
		var normals := PackedVector3Array()
		normals.resize(points.size())
		for i in range(0, indices.size(), 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			# Godot's front faces are clockwise.
			var normal := (points[c] - points[a]).cross(points[b] - points[a])
			normals[a] += normal
			normals[b] += normal
			normals[c] += normal
		for i in normals.size():
			normals[i] = normals[i].normalized() if normals[i].length_squared() > 1e-14 else Vector3.UP
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


static func _colour(c: Color) -> Color:
	return c.srgb_to_linear()


static func _bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var s := 1.0 - t
	return a * s * s * s + b * 3.0 * s * s * t + c * 3.0 * s * t * t + d * t * t * t


static func _tube(out: StrawberrySurface, path: Array[Vector3], radius: float, end_radius: float,
		base: Color, tip: Color, sides := 7) -> void:
	var start := out.points.size()
	var last_side := Vector3.RIGHT
	for i in path.size():
		var t := float(i) / maxi(1, path.size() - 1)
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := last_side.slide(tangent).normalized()
		if side.length_squared() < 0.1:
			side = Vector3.FORWARD.cross(tangent).normalized()
		var across := tangent.cross(side).normalized()
		last_side = side
		for j in sides:
			var a := TAU * float(j) / sides
			var r := lerpf(radius, end_radius, t) * (1.0 + 0.035 * cos(5.0 * a))
			out.point(path[i] + (side * cos(a) + across * sin(a)) * r,
				_colour(base.lerp(tip, t)), Vector2(float(j) / sides, t))
		if i:
			out.stitch(start + (i - 1) * sides, sides)


static func _curve(a: Vector3, b: Vector3, c: Vector3, d: Vector3, steps: int) -> Array[Vector3]:
	var path: Array[Vector3] = []
	for i in steps + 1:
		path.append(_bezier(a, b, c, d, float(i) / steps))
	return path


static func _leaf_point(base: Vector3, dir: Vector3, length: float, t: float, u: float) -> Vector3:
	var side := Vector3.UP.cross(dir).normalized()
	var arch := maxf(0.0, sin(PI * pow(clampf(t, 0.0, 1.0), 1.24)))
	# Eight fine teeth round the edge of each broad strawberry leaflet.
	var tooth := 1.0 - 0.115 * pow(absf(sin(t * PI * 8.0)), 2.0) * pow(absf(u), 5.0)
	var width := length * (0.007 + 0.36 * pow(arch, 0.69)) * tooth
	var lift := length * (0.29 * sin(PI * t) + 0.12 * t - 0.16 * t * t)
	lift += length * 0.12 * arch * (1.0 - absf(u))
	return base + dir * (length * t) + side * (width * u) + Vector3.UP * lift


static func _leaf(out: StrawberrySurface, base: Vector3, angle: float, length: float, shade: float) -> void:
	var dir := Vector3(cos(angle), 0.0, sin(angle))
	var first := out.points.size()
	const ROWS := 40
	const SIDES := 10
	var dark := Color("35602a").lerp(Color("4b7130"), shade)
	var light := Color("9dbb44").lerp(Color("b2c553"), shade * 0.5)
	for i in ROWS + 1:
		var t := float(i) / ROWS
		var arch := maxf(0.0, sin(PI * t))
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var u := sin(a)
			var p := _leaf_point(base, dir, length, t, u)
			p.y += length * 0.025 * arch * cos(a)
			var tint := dark.lerp(light, 0.20 + 0.34 * t + 0.16 * absf(u))
			if cos(a) < 0.0:
				tint = tint.lerp(Color("a2aa60"), 0.36)
			if absf(u) < 0.16 and cos(a) > 0.0:
				tint = tint.lerp(light, 0.28)
			out.point(p, _colour(tint), Vector2(u, t))
		if i:
			out.stitch(first + (i - 1) * SIDES, SIDES, true, true)
	# Fine raised veins lie on the upper surface. Their tips fade into the rim.
	var midrib: Array[Vector3] = []
	for i in 10:
		var t := 0.03 + float(i) / 10.0 * 0.91
		var p := _leaf_point(base, dir, length, t, 0.0)
		p.y += length * 0.025 * sin(PI * t)
		midrib.append(p)
	_tube(out, midrib, length * 0.010, length * 0.002, Color("879e3f"), Color("b2c65c"), 5)
	for k in 4:
		for side in [-1.0, 1.0]:
			var vein: Array[Vector3] = []
			for j in 5:
				var s := float(j) / 4.0
				var t := 0.19 + k * 0.15 + 0.14 * s
				var p := _leaf_point(base, dir, length, t, side * 0.85 * s)
				p.y += length * 0.025 * sin(PI * t) * sqrt(maxf(0.0, 1.0 - 0.85 * 0.85 * s * s))
				vein.append(p)
			_tube(out, vein, length * 0.0038, length * 0.0011, Color("829a3d"), Color("a5b750"), 4)


static func _greenery() -> ArrayMesh:
	var out := StrawberrySurface.new()
	var root := Vector3(0.0, 0.018, 0.0)
	var dark := Color("58732e")
	var young := Color("9db744")
	for i in 4:
		var a := 0.36 + i * TAU / 4.0 + 0.11 * sin(i * 2.4)
		var d := Vector3(cos(a), 0.0, sin(a))
		var end := d * (0.25 + 0.055 * sin(i * 1.7)) + Vector3.UP * (0.33 + 0.078 * (i % 3))
		_tube(out, _curve(root, root + Vector3.UP * 0.17, end - d * 0.08, end, 12),
			0.014, 0.008, dark, young)
		for leaflet in 3:
			var spread := (leaflet - 1) * 0.83
			_leaf(out, end, a + spread, (0.29 if leaflet == 1 else 0.245) * (0.96 + i * 0.025),
				0.22 + 0.18 * i)
	# Two independent pedicels keep the white flower and fruit at distinct sites.
	_tube(out, _curve(root, Vector3(-0.08, 0.40, 0.02), BLOOM + Vector3(0.07, 0.05, -0.02), BLOOM, 20),
		0.015, 0.008, dark, young, 9)
	_tube(out, _curve(root, Vector3(0.10, 0.63, -0.04), NECK + Vector3(0.01, 0.17, -0.03), NECK, 20),
		0.017, 0.010, dark, young, 9)
	# A grounded runner ends in a small daughter crown.
	var end := Vector3(0.80, 0.035, -0.46)
	_tube(out, _curve(root, Vector3(0.29, 0.12, 0.10), Vector3(0.54, 0.05, -0.53), end, 24),
		0.010, 0.006, Color("8e6540"), Color("91a342"), 7)
	for i in 3:
		_leaf(out, end, -0.8 + (i - 1) * 0.95, 0.115, 0.68)
	return out.finish()


static func _petal() -> ArrayMesh:
	var out := StrawberrySurface.new()
	const ROWS := 18
	const SIDES := 10
	for i in ROWS + 1:
		var t := 1.0 - pow(1.0 - float(i) / ROWS, 1.32)
		var arch := maxf(0.0, sin(PI * t))
		var width := 0.065 * (0.008 + pow(maxf(0.0, sin(PI * pow(t, 1.72))), 0.42))
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var u := sin(a)
			var z := 0.155 * t - 0.0025 * pow(t, 8.0) * (1.0 - absf(u))
			var turn := smoothstep(0.86, 0.96, t) * (1.0 - smoothstep(0.97, 1.0, t))
			var y := (0.025 * t * t + (0.012 * u * u - 0.003 * pow(absf(u), 10.0)) * arch
				+ (0.003 + 0.007 * arch + 0.002 * turn) * cos(a))
			var tint := Color("e8cc80").lerp(Color("fff5df"), smoothstep(0.0, 0.48, t))
			if cos(a) < 0.0:
				tint = tint.lerp(Color("e0ccb0"), 0.22)
			var colour := _colour(tint)
			# The shared botanical shader uses vertex alpha to distinguish petals.
			colour.a = 0.5
			out.point(Vector3(width * u, y, z), colour, Vector2(u, t))
		if i:
			out.stitch((i - 1) * SIDES, SIDES, true, true)
	return out.finish()


static func _ellipsoid(out: StrawberrySurface, centre: Vector3, radius: Vector3, tint: Color) -> void:
	var start := out.points.size()
	const RINGS := 8
	const SIDES := 9
	for i in RINGS + 1:
		var t := float(i) / RINGS
		var lat := PI * (t - 0.5)
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var p := Vector3(cos(lat) * cos(a), sin(lat), cos(lat) * sin(a))
			out.point(centre + p * radius, _colour(tint), Vector2(float(j) / SIDES, t))
		if i:
			out.stitch(start + (i - 1) * SIDES, SIDES, true, true)


static func _flower_heart() -> ArrayMesh:
	var out := StrawberrySurface.new()
	_ellipsoid(out, Vector3(0, 0.008, 0), Vector3(0.043, 0.027, 0.043), Color("a9ae42"))
	for i in 25:
		var a := i * 2.399963
		var r := 0.035 * sqrt((i + 0.5) / 25.0)
		var p := Vector3(cos(a) * r, 0.021 + 0.012 * (1.0 - r / 0.035), sin(a) * r)
		var tip := p + Vector3(cos(a) * 0.007, 0.010, sin(a) * 0.007)
		_tube(out, _curve(p, p + Vector3.UP * 0.004, tip - Vector3.UP * 0.002, tip, 3),
			0.0018, 0.0013, Color("e5bb58"), Color("f8d272"), 4)
		_ellipsoid(out, tip, Vector3(0.0045, 0.0055, 0.0045), Color("efb636"))
	return out.finish()


static func _sepal_point(d: Vector3, side: Vector3, t: float, u: float) -> Vector3:
	var arch := maxf(0.0, sin(PI * t))
	var p := d * (0.014 + t * 0.213) + side * (0.048 * (0.015 + pow(arch, 0.58)) * u)
	p.y = 0.014 + 0.028 * arch - 0.095 * t * t + 0.012 * arch * (1.0 - u * u)
	return p


static func _calyx() -> ArrayMesh:
	var out := StrawberrySurface.new()
	for k in 6:
		var a := TAU * k / 6.0 + 0.12 * sin(k * 2.0)
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3.UP.cross(d)
		var start := out.points.size()
		for i in 12:
			var t := float(i) / 11.0
			var arch := maxf(0.0, sin(PI * t))
			for j in 8:
				var angle := TAU * float(j) / 8.0
				var u := sin(angle)
				var p := _sepal_point(d, side, t, u)
				p.y += (0.0015 + 0.0028 * arch) * cos(angle)
				var tint := Color("52782d").lerp(Color("9daf52"), t * 0.56 + absf(u) * 0.22)
				out.point(p, _colour(tint), Vector2(u, t))
			if i:
				out.stitch(start + (i - 1) * 8, 8, true, true)
		var vein: Array[Vector3] = []
		for i in 7:
			var t := 0.04 + float(i) / 6.0 * 0.88
			var p := _sepal_point(d, side, t, 0.0)
			p.y += 0.0015 + 0.0028 * sin(PI * t)
			vein.append(p)
		_tube(out, vein, 0.0015, 0.0004, Color("829943"), Color("bdbe65"), 5)
	return out.finish()


static func _layout() -> Array[Vector2]:
	var seeds: Array[Vector2] = []
	for i in SEED_COUNT:
		var q := (i + 0.5) / SEED_COUNT
		var t := 0.105 + 0.795 * pow(q, 0.94) + 0.004 * sin(i * 2.13)
		var a := fposmod(i * 2.39996323 + 0.025 * sin(i * 1.71), TAU)
		seeds.append(Vector2(t, a))
	return seeds


static func _radius(t: float, a: float) -> float:
	var profile := pow(maxf(0.00001, sin(PI * pow(clampf(t, 0.0, 1.0), 0.67))), 0.62)
	profile *= 1.16 - 0.42 * t
	var lobes := 1.0 + 0.027 * sin(3.0 * a + 0.7) * sin(PI * t) + 0.012 * cos(5.0 * a - t * 2.0)
	return BERRY_RADIUS * profile * lobes


static func _berry_base(t: float, a: float, seeds: Array[Vector2], dimples: bool) -> Vector3:
	var r := _radius(t, a)
	if dimples:
		for seed in seeds:
			var dy := (t - seed.x) * BERRY_LENGTH
			if absf(dy) > 0.080:
				continue
			var da := wrapf(a - seed.y, -PI, PI) * r
			if absf(da) > 0.065:
				continue
			var d2 := pow(da / 0.026, 2.0) + pow(dy / 0.036, 2.0)
			var rim := exp(-pow((sqrt(d2) - 1.14) / 0.34, 2.0))
			r += -0.012 * exp(-1.70 * d2) + 0.0028 * rim
	return Vector3(r * cos(a) + 0.020 * sin(PI * t) * t, -BERRY_LENGTH * t, r * sin(a))


static func _berry(seeds: Array[Vector2]) -> ArrayMesh:
	var out := StrawberrySurface.new()
	const ROWS := 72
	const SIDES := 112
	for i in ROWS + 1:
		var t := float(i) / ROWS
		for j in SIDES + 1:
			var u := float(j) / SIDES
			var a := u * TAU
			var p := _berry_base(t, a, seeds, true)
			var shade := 0.96 + 0.035 * sin(19.0 * u * TAU + 7.0 * t) * sin(41.0 * t)
			var nominal := _radius(t, a)
			var surface := Vector2(p.x - 0.020 * sin(PI * t) * t, p.z).length()
			var pocket := clampf((nominal - surface) / 0.012, 0.0, 1.0)
			var rim := clampf((surface - nominal) / 0.003, 0.0, 1.0)
			shade *= 1.0 - 0.18 * pocket + 0.04 * rim
			out.point(p, Color(shade, shade * (1.0 - 0.025 * pocket), shade * (1.0 - 0.045 * pocket)), Vector2(u, t))
		if i:
			out.stitch((i - 1) * (SIDES + 1), SIDES + 1, false)
	return out.finish()


static func _achene_transform(seeds: Array[Vector2], i: int) -> Transform3D:
	var t := seeds[i].x
	var a := seeds[i].y
	var p := _berry_base(t, a, seeds, true)
	var along := (_berry_base(t + 0.001, a, seeds, false) - _berry_base(t - 0.001, a, seeds, false)).normalized()
	var around := (_berry_base(t, a + 0.001, seeds, false) - _berry_base(t, a - 0.001, seeds, false)).normalized()
	var normal := around.cross(along).normalized()
	var side := along.cross(normal).normalized()
	var basis := (Basis(side, along, normal) * Basis(Vector3.BACK, 0.07 * sin(i * 2.17)))
	basis = basis.scaled_local(Vector3(0.0074, 0.0165, 0.0045))
	return Transform3D(basis, p - normal * 0.0008)

static func _achenes(seeds: Array[Vector2]) -> MultiMesh:
	var seed_mesh := SphereMesh.new()
	seed_mesh.radius = 1.0
	seed_mesh.height = 2.0
	seed_mesh.radial_segments = 8
	seed_mesh.rings = 5
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = seed_mesh
	batch.instance_count = seeds.size()
	for i in seeds.size():
		batch.set_instance_transform(i, _achene_transform(seeds, i))
		var tint := Color("a46d2b").lerp(Color("e3b557"), 0.30 + 0.62 * absf(sin(i * 1.79)))
		batch.set_instance_color(i, _colour(tint))
	return batch


static func build() -> Dictionary:
	var seeds := _layout()
	return {"green": _greenery(), "petal": _petal(), "heart": _flower_heart(),
		"calyx": _calyx(), "berry": _berry(seeds), "achenes": _achenes(seeds)}
