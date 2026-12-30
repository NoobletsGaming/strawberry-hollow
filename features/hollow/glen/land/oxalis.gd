extends Node3D
## A small rooted wood-sorrel tuft. One shared mesh and one draw per tuft.
## The same meshes can be used in a MultiMesh via shared_mesh().

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const SHADER := preload("res://features/hollow/glen/land/oxalis.gdshader")
const VARIANTS := 5
const KINDS := ["pink", "white", "leaves"]

static var _meshes: Dictionary = {}
static var _material: ShaderMaterial
var _instance: MeshInstance3D


## The origin sits at the moss surface. Negative seeds are supported.
func setup(kind: String, seed: int) -> void:
	if not is_instance_valid(_instance):
		_instance = MeshInstance3D.new()
		_instance.name = "WoodSorrel"
		_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_instance)
	_instance.mesh = shared_mesh(kind, seed)


static func shared_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	return _material


## The variant count is bounded, so scattered plants reuse their geometry.
static func shared_mesh(kind: String, seed: int) -> ArrayMesh:
	var species: String = kind if kind in KINDS else "leaves"
	var variant := posmod(seed, VARIANTS)
	var key := species + ":" + str(variant)
	if not _meshes.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = 48119 + KINDS.find(species) * 7349 + variant * 1093
		var sculpt := SCULPT.new()
		_build(sculpt, species, variant, rng)
		_meshes[key] = sculpt.herbs.finish(shared_material())
	return _meshes[key]


static func _tint(hex: String, tissue: float) -> Color:
	var c := Color(hex).srgb_to_linear()
	c.a = tissue
	return c


static func _build(s: SCULPT, kind: String, variant: int, rng: RandomNumberGenerator) -> void:
	var green := _tint("71963c", 0.78)
	var stem := _tint("657d36", 1.0)
	var turn := rng.randf_range(0.0, TAU)
	var fans := 3 if kind == "leaves" else 2
	for i in fans:
		var a := turn + float(i) * 2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var root := d * rng.randf_range(0.001, 0.004) + Vector3.DOWN * 0.006
		var joint := d * rng.randf_range(0.012, 0.021) + Vector3.UP * rng.randf_range(0.028, 0.042)
		var mid := root.lerp(joint, 0.55) - d * 0.004
		s.tube(s.herbs, [root, mid, joint], [0.00085, 0.00068, 0.00042], stem, 5, 2)
		for k in 3:
			var b := a + TAU * float(k) / 3.0 + rng.randf_range(-0.08, 0.08)
			var length := rng.randf_range(0.018, 0.024)
			var dir := Vector3(cos(b), rng.randf_range(-0.11, 0.12), sin(b)) * length
			var colour := green.lightened(rng.randf_range(0.0, 0.075))
			colour.a = 0.78
			_heart(s.herbs, joint, dir, length * 0.53, length * 0.13, colour)
			if variant % 3 == 0 and k == (i + 1) % 3:
				var across := Vector3.UP.cross(dir).normalized()
				var p := joint + dir * 0.57 + across * length * 0.035
				p.y += _fold(0.57, 0.066, length * 0.53, length * 0.13) + 0.0008
				_dew(s.herbs, p, 0.0017 + rng.randf() * 0.0006)
	if kind == "leaves":
		return
	var flowers := 1 if variant == 4 else 2
	for i in flowers:
		var a := turn + 0.72 + float(i) * 2.70
		var d := Vector3(cos(a), 0.0, sin(a))
		var centre := d * rng.randf_range(0.022, 0.030) + Vector3.UP * rng.randf_range(0.055, 0.073)
		var root := d * 0.003 + Vector3.DOWN * 0.006
		var mid := centre * 0.54 - d * 0.006
		s.tube(s.herbs, [root, mid, centre], [0.00078, 0.00060, 0.00045], stem, 5, 3)
		# Flowers face a little toward +Z, with their own slightly tilted cups.
		var face := Vector3(d.x * 0.16, 0.83, 0.48 + d.z * 0.12).normalized()
		_bloom(s.herbs, centre, face, kind, a, rng)


static func _fold(t: float, across: float, width: float, lift: float) -> float:
	return lift * sin(clampf(t, 0.0, 1.0) * PI) * (1.0 - 0.14 * across * across) \
		- width * 0.13 * across * across


## A rolled, notched leaflet. Its underside closes to the same soft lip.
static func _heart(out: SCULPT.Surface, root: Vector3, dir: Vector3, width: float,
		lift: float, colour: Color) -> void:
	var side := Vector3.UP.cross(dir).normalized()
	var middle := out.vertex(root + dir * 0.53 + Vector3.UP * _fold(0.53, 0.0, width, lift),
		Vector2(0.0, 0.53), colour)
	var previous := -1
	var sides := 16
	for ring in [0.52, 1.0]:
		var start := out.count
		var r: float = ring
		for j in sides:
			var a := TAU * float(j) / sides
			var x := pow(absf(sin(a)), 3.0) * signf(sin(a)) * r
			var outline := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
			var t := lerpf(0.53, outline, r)
			out.vertex(root + dir * t + side * x * width + Vector3.UP * _fold(t, x, width, lift),
				Vector2(x, t), colour)
		for j in sides:
			var n := (j + 1) % sides
			if previous < 0:
				out.tri(middle, start + j, start + n)
			else:
				out.quad(previous + j, start + j, start + n, previous + n)
		previous = start
	var back_colour := colour.darkened(0.16)
	back_colour.a = 0.78
	var back := out.vertex(root + dir * 0.53 + Vector3.UP * (_fold(0.53, 0.0, width, lift) - width * 0.11),
		Vector2(0.0, 0.53), back_colour)
	for j in sides:
		out.tri(back, previous + (j + 1) % sides, previous + j)


static func _bloom(out: SCULPT.Surface, centre: Vector3, face: Vector3, kind: String,
		turn: float, rng: RandomNumberGenerator) -> void:
	var side := face.cross(Vector3.RIGHT).normalized()
	var other := face.cross(side).normalized()
	var root_colour := _tint("cb5986" if kind == "pink" else "e5b98a", 0.52)
	var tip_colour := _tint("f5a3be" if kind == "pink" else "fff0d8", 0.52)
	for k in 5:
		var a := turn + TAU * float(k) / 5.0 + rng.randf_range(-0.035, 0.035)
		var d := side * cos(a) + other * sin(a)
		var across := face.cross(d).normalized()
		var length := rng.randf_range(0.0100, 0.0130)
		var width := length * rng.randf_range(0.40, 0.46)
		var previous := -1
		var ts: Array = [0.0, 0.22, 0.52, 0.78, 0.93, 1.0]
		var widths: Array = [0.035, 0.61, 1.0, 0.96, 0.58, 0.035]
		for row in ts.size():
			var t: float = ts[row]
			var w: float = width * float(widths[row])
			var start := out.count
			var color := root_colour.lerp(tip_colour, smoothstep(0.05, 0.92, t))
			color.a = 0.52
			var mid := centre + d * (0.0006 + length * t) + face * (0.0035 * t * t + 0.0005 * sin(PI * t))
			for j in 8:
				var theta := TAU * float(j) / 8.0
				var x := cos(theta)
				var p := mid + across * (w * x) + face * (w * (0.20 * sin(theta) + 0.13 * pow(absf(x), 3.0)))
				out.vertex(p, Vector2(x, t), color)
			if previous >= 0:
				for j in 8:
					var n := (j + 1) % 8
					out.quad(previous + j, previous + n, start + n, start + j)
			previous = start
	# A honey-coloured heart and three little anthers sit on the stem end.
	var gold := _tint("edb84e", 0.94)
	_ellipsoid(out, centre + face * 0.0008, Vector3(0.0017, 0.0017, 0.0017), gold, 7, 3)
	for k in 3:
		var a := turn + TAU * float(k) / 3.0
		var p := centre + (side * cos(a) + other * sin(a)) * 0.0016 + face * 0.0020
		_ellipsoid(out, p, Vector3(0.00065, 0.00075, 0.00065), gold, 5, 2)


static func _ellipsoid(out: SCULPT.Surface, at: Vector3, radii: Vector3, colour: Color,
		sides: int, rings: int) -> void:
	var previous := -1
	for i in rings + 1:
		var phi := 0.006 + (PI - 0.012) * float(i) / rings
		var start := out.count
		for j in sides:
			var a := TAU * float(j) / sides
			var p := Vector3(cos(a) * sin(phi), cos(phi), sin(a) * sin(phi)) * radii
			out.vertex(at + p, Vector2(float(j) / sides, float(i) / rings), colour)
		if previous >= 0:
			for j in sides:
				var n := (j + 1) % sides
				out.quad(previous + j, previous + n, start + n, start + j)
		previous = start


static func _dew(out: SCULPT.Surface, at: Vector3, radius: float) -> void:
	_ellipsoid(out, at, Vector3(radius, radius * 0.72, radius), _tint("b9d6a1", 0.27), 8, 4)
	var glint := at + Vector3(-0.36, 0.50, 0.28) * radius
	_ellipsoid(out, glint, Vector3.ONE * radius * 0.21, _tint("fff5d5", 0.13), 5, 2)
