extends Node3D
## Broken colonies of moss, clover and primroses around the two rain rests.
## The existing wooden stumps and cushion meshes remain owned by the hollow.

const PAINT := preload("res://features/hollow/glen/rain/velvet.gdshader")
const CUP := Vector3(0.0, 0.198, -3.73)
const BOWL := Vector3(0.407, 0.167, 0.187)
const SOIL := 0.007
const DARK := Color("687c37")
const MOSS := Color("91a548")
const GOLD := Color("b4b951")
const LEAF := Color("799346")
const STEM := Color("87984b")
const IVORY := Color("fff0d3")
const MAUVE := Color("b29acb")

## The same tissue values as the rain-bank material keep the two plantings
## visually consistent. UV2.x controls wind, with zero at the roots.
class Batch:
	var tool := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(0)

	func point(p: Vector3, uv: Vector2, col: Color, tissue: float, wind: float) -> int:
		var c := col.srgb_to_linear()
		tool.set_color(Color(c.r, c.g, c.b, tissue))
		tool.set_uv(uv)
		tool.set_uv2(Vector2(wind, 0.0))
		tool.add_vertex(p)
		count += 1
		return count - 1

	func tri(a: int, b: int, c: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, c)
		tri(a, c, d)

	func finish() -> ArrayMesh:
		tool.generate_normals()
		return tool.commit()

var _built := false
var _material: ShaderMaterial
var _pads := 0
var _flowers := 0
var _clovers := 0
var _shoots := 0
var _triangles := 0
var _season := 0

## The original cushion has a lobed edge. Sampling its profile places the
## small additions on the actual surface instead of suspending a grass ring.
static func top_height(at: Vector3, size: float, p: Vector2) -> float:
	var q := (p - Vector2(at.x, at.z)) / Vector2(size, size * 0.96)
	var a := atan2(q.y, q.x)
	var wobble := 1.0 + 0.10 * sin(3.0 * a + at.z) + 0.055 * cos(5.0 * a - at.z)
	var r := clampf(q.length() / wobble, 0.0, 1.0)
	return at.y - 0.061 + 0.063 * pow(maxf(0.0, 1.0 - r * r), 0.68) * (1.0 + 0.10 * r * sin(4.0 * a + at.z))

static func _top_radius(at: Vector3, size: float, p: Vector2) -> float:
	var q := (p - Vector2(at.x, at.z)) / Vector2(size, size * 0.96)
	var a := atan2(q.y, q.x)
	return q.length() / (1.0 + 0.10 * sin(3.0 * a + at.z) + 0.055 * cos(5.0 * a - at.z))

static func _tube(b: Batch, path: Array, radii: Array, colour: Color, wind: float) -> void:
	var last := -1
	for i in path.size():
		var t := float(i) / float(path.size() - 1)
		var axis: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
		var u := axis.cross(Vector3.UP).normalized()
		if u.length_squared() < 0.1:
			u = axis.cross(Vector3.RIGHT).normalized()
		var v := axis.cross(u).normalized()
		var first := b.count
		for j in 4:
			var a := TAU * float(j) / 4.0
			b.point(path[i] + (u * cos(a) + v * sin(a)) * float(radii[i]),
				Vector2(float(j) / 4.0, t), colour, 0.35, wind * t)
		if last >= 0:
			for j in 4:
				var k := (j + 1) % 4
				b.quad(last + j, last + k, first + k, first + j)
		last = first

## An irregular pad is elongated along the lip. Its edges disappear into the
## original cushion or soil, with no extra floating grass ring.
func _pad(b: Batch, at: Vector3, size: float, centre: Vector2, tangent: Vector2,
		length: float, width: float, rise: float, phase: float, upper: bool) -> void:
	var normal := Vector2(-tangent.y, tangent.x)
	var y := top_height(at, size, centre) if upper else SOIL
	var mid := b.point(Vector3(centre.x, y + rise, centre.y), centre,
		MOSS.lerp(GOLD, 0.27), 0.10, 0.0)
	var last := -1
	const SIDES := 12
	for row in 4:
		var r: float = [0.26, 0.53, 0.79, 1.0][row]
		var first := b.count
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var lobes := 1.0 + 0.12 * sin(a * 3.0 + phase) + 0.06 * cos(a * 5.0 - phase)
			var p := centre + (tangent * (length * cos(a)) + normal * (width * sin(a))) * r * lobes
			if upper:
				for step in 4:
					if _top_radius(at, size, p) < 0.985:
						break
					p = p.lerp(centre, 0.48)
			var ground := top_height(at, size, p) if upper else SOIL
			var dome := pow(maxf(0.0, 1.0 - r * r), 0.72)
			var h := ground + rise * dome - 0.006 * smoothstep(0.74, 1.0, r)
			var tint := DARK.lerp(MOSS, 0.39 + 0.47 * dome + 0.08 * sin(a * 2.0 + phase))
			b.point(Vector3(p.x, h, p.y), p, tint, 0.10, 0.0)
		if last < 0:
			for j in SIDES:
				b.tri(mid, first + (j + 1) % SIDES, first + j)
		else:
			for j in SIDES:
				var k := (j + 1) % SIDES
				b.quad(last + j, last + k, first + k, first + j)
		last = first
	_pads += 1

func _colony(b: Batch, at: Vector3, size: float, angle: float, radius: float,
		upper: bool, rng: RandomNumberGenerator) -> void:
	var radial := Vector2(cos(angle), sin(angle))
	var tangent := Vector2(-radial.y, radial.x)
	var wobble := 1.0 + 0.10 * sin(3.0 * angle + at.z) + 0.055 * cos(5.0 * angle - at.z)
	var scale_radius := Vector2(size, size * 0.96)
	var centre := Vector2(at.x, at.z) + radial * scale_radius * radius * (wobble if upper else 1.0)
	var length := size * rng.randf_range(0.17, 0.26)
	var width := size * rng.randf_range(0.085, 0.13)
	var rise := rng.randf_range(0.018, 0.032) * (1.0 if upper else 1.18)
	_pad(b, at, size, centre, tangent, length, width, rise, angle, upper)
	for j in 3:
		var u := rng.randf_range(-0.70, 0.70)
		var v := rng.randf_range(-0.48, 0.48)
		var p := centre + tangent * length * u + radial * width * v
		var ground := top_height(at, size, p) if upper else SOIL
		var y := ground + rise * pow(maxf(0.0, 1.0 - u * u - v * v), 0.72) - 0.008
		_sprig(b, Vector3(p.x, y, p.y), angle + float(j) * 1.7, rng.randf_range(0.022, 0.039))
		_shoots += 1
	if upper and rng.randf() < 0.56:
		var p := centre + tangent * length * 0.62
		var y := top_height(at, size, p) + rise * 0.42 - 0.005
		_clover(b, Vector3(p.x, y, p.y), angle, rng.randf_range(0.74, 1.03))
		_clovers += 1

func _bouquet(b: Batch, at: Vector3, size: float, angle: float, rng: RandomNumberGenerator) -> void:
	var d := Vector2(cos(angle), sin(angle))
	var side := Vector2(-d.y, d.x)
	var centre := Vector2(at.x, at.z) + d * size * 1.36
	for j in 2:
		var p := centre + side * (float(j) - 0.5) * 0.064 + d * rng.randf_range(-0.008, 0.020)
		var col := IVORY if rng.randf() > 0.32 else MAUVE
		_flower(b, Vector3(p.x, SOIL + 0.003, p.y), angle + rng.randf_range(-0.4, 0.4),
			rng.randf_range(0.74, 1.08), col)
		_flowers += 1

## Build at the hollow origin, after the two stump cushions have been made.
## Optional anchors must match the original cushion positions and radii.
func setup(cup: Vector3 = CUP, bowl: Vector3 = BOWL) -> void:
	if _built or not cup.is_finite() or not bowl.is_finite():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 831729
	var b := Batch.new()
	var anchors: Array[Vector3] = [cup, bowl]
	for index in 2:
		var at := anchors[index]
		var size := 0.416 if index == 0 else 0.249
		var top_angles: Array = [0.14, 0.73, 1.73, 2.36, 2.86, 3.88, 4.62, 5.58] if index == 0 else \
			[0.35, 1.61, 2.48, 3.38, 4.73, 5.70]
		for a: float in top_angles:
			_colony(b, at, size, a + rng.randf_range(-0.08, 0.08), rng.randf_range(0.77, 0.87), true, rng)
		# Small patches continue onto the ground at the stump foot, leaving
		# openings where the bark and the path can still be seen.
		var foot_angles: Array = [0.42, 1.32, 2.26, 2.91, 3.87, 5.20] if index == 0 else \
			[0.05, 1.42, 2.40, 3.56, 4.90]
		for a: float in foot_angles:
			_colony(b, at, size, a + rng.randf_range(-0.08, 0.08), rng.randf_range(1.30, 1.42), false, rng)
		var blooms: Array = [2.31, 3.73, 5.37] if index == 0 else [1.23, 3.15]
		for a: float in blooms:
			_bouquet(b, at, size, a, rng)
	var mesh := b.finish()
	var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	_triangles = int(indices.size() / 3.0)
	_material = ShaderMaterial.new()
	_material.shader = PAINT
	_material.set_shader_parameter(&"season", _season)
	var draw := MeshInstance3D.new()
	draw.name = "MossCloverAndPrimroses"
	draw.mesh = mesh
	draw.material_override = _material
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(draw)
	_built = true

func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _material != null:
		_material.set_shader_parameter(&"season", _season)

func stats() -> Dictionary:
	return {"pads": _pads, "shoots": _shoots, "clovers": _clovers, "flowers": _flowers, "triangles": _triangles}

static func _leaf(b: Batch, root: Vector3, reach: Vector3, width: float, colour: Color, heart: bool) -> void:
	var side := Vector3.UP.cross(reach).normalized()
	var last := -1
	for i in 6:
		var t := float(i) / 5.0
		var w := width * pow(maxf(0.002, sin(PI * (0.015 + 0.91 * t))), 0.62)
		var first := b.count
		for j in 5:
			var u := float(j) * 0.5 - 1.0
			var notch := (0.085 * exp(-u * u * 20.0) * pow(t, 8.0)) if heart else 0.0
			var p := root + reach * (t - notch) + side * (w * u)
			p += Vector3.UP * (width * 0.28 * sin(PI * t) - width * 0.18 * u * u * sin(PI * t))
			b.point(p, Vector2(u, t), colour.lerp(GOLD, 0.10 * t), 0.58, 0.30 + 0.36 * t)
		if last >= 0:
			for j in 4:
				b.quad(last + j, first + j, first + j + 1, last + j + 1)
		last = first

static func _sprig(b: Batch, root: Vector3, turn: float, size: float) -> void:
	for j in 3:
		var a := turn + float(j) * 2.39996
		var d := Vector3(cos(a), 0, sin(a))
		var h := size * (0.72 + 0.14 * sin(a * 1.7))
		var p := root + d * (size * 0.17)
		var tip := p + d * (h * 0.27) + Vector3.UP * h
		_tube(b, [p, p + d * (h * 0.08) + Vector3.UP * h * 0.46,
			tip, tip - d * h * 0.13 - Vector3.UP * h * 0.08],
			[0.0015, 0.0013, 0.0009, 0.00025], MOSS, 0.53)
		var side := Vector3(-d.z, 0.0, d.x)
		for sign_value: float in [-1.0, 1.0]:
			# Soft, rolled leaflet tips replace the old upright grass blades.
			var at := p + d * (h * 0.06) + Vector3.UP * (h * 0.39)
			var end := side * (sign_value * h * 0.28) + d * (h * 0.18) + Vector3.UP * (h * 0.29)
			_leaf(b, at, end, h * 0.13, MOSS.lerp(GOLD, 0.40), false)

static func _clover(b: Batch, root: Vector3, turn: float, scale_value: float) -> void:
	var hub := root + Vector3.UP * (0.037 * scale_value)
	_tube(b, [root - Vector3.UP * 0.006, root.lerp(hub, 0.55), hub],
		[0.0020, 0.0016, 0.0012], STEM, 0.45)
	for j in 3:
		var a := turn + TAU * float(j) / 3.0
		var d := Vector3(cos(a), 0.22, sin(a)) * (0.036 * scale_value)
		_leaf(b, hub, d, 0.016 * scale_value, LEAF.lerp(MOSS, float(j) * 0.11), true)

static func _flower(b: Batch, root: Vector3, turn: float, size: float, colour: Color) -> void:
	var d := Vector3(cos(turn), 0.0, sin(turn))
	var head := root + d * (0.018 * size) + Vector3.UP * (0.091 * size)
	_tube(b, [root - Vector3.UP * 0.008, root.lerp(head, 0.52) - d * 0.004, head],
		[0.0025, 0.0018, 0.0012], STEM, 0.68)
	for j in 2:
		var a := turn + float(j) * PI + 0.45
		_leaf(b, root, Vector3(cos(a) * 0.033, 0.018, sin(a) * 0.033) * size,
			0.012 * size, LEAF, false)
	var face := Vector3(-0.26, 0.80, 0.55).normalized()
	var x := face.cross(Vector3.RIGHT).normalized()
	var z := face.cross(x).normalized()
	for petal in 5:
		var a := turn + TAU * float(petal) / 5.0
		var radial := x * cos(a) + z * sin(a)
		var side := face.cross(radial).normalized()
		var last := -1
		for row in 6:
			var t := float(row) / 5.0
			var width := 0.011 * size * pow(maxf(0.003, sin(PI * (0.015 + 0.89 * t))), 0.58)
			var first := b.count
			for col in 5:
				var u := float(col) * 0.5 - 1.0
				var lip := 0.0025 * pow(t, 7.0) * (u * u + 0.32 * exp(-u * u * 20.0))
				var p := head + radial * ((0.003 + 0.025 * t) * size - lip) + side * (width * u)
				p += face * (0.008 * t * t * size + 0.0025 * u * u * t)
				b.point(p, Vector2(u, t), Color("dfb77d").lerp(colour, 0.22 + 0.75 * t), 0.76, 0.89)
			if last >= 0:
				for col in 4:
					b.quad(last + col, first + col, first + col + 1, last + col + 1)
			last = first
	# A rounded pollen centre, nested between the petals.
	var last := -1
	for row in 4:
		var t := float(row) / 3.0
		var r := 0.0055 * size * maxf(0.02, sin(PI * t))
		var first := b.count
		for j in 6:
			var a := TAU * float(j) / 6.0
			b.point(head + face * ((2.0 * t - 0.7) * 0.0055 * size) + (x * cos(a) + z * sin(a)) * r,
				Vector2(float(j) / 6.0, t), GOLD, 0.97, 0.88)
		if last >= 0:
			for j in 6:
				var k := (j + 1) % 6
				b.quad(last + j, last + k, first + k, first + j)
		last = first
