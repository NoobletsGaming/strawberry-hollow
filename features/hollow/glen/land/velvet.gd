extends Node3D
## A square metre of low woodland moss. The origin is the ground contact.
## A clear, sparse centre leaves room for a small parcel or another prop.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const SURFACE := preload("res://features/hollow/glen/land/velvet.gdshader")
const EXTENT := 0.53
const CLEAR_RADIUS := 0.15
const CACHE_LIMIT := 6

static var _cache: Dictionary = {}
static var _keys: Array[String] = []
static var _paint: ShaderMaterial

var _field: MeshInstance3D

## Repeated seeds share their mesh. Calling again changes the same instance.
func setup(seed: int, fine: bool) -> void:
	if _field == null:
		_field = MeshInstance3D.new()
		_field.name = "WoodlandMoss"
		_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_field)
	_field.mesh = _shared(seed, fine)

static func _material() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = SURFACE
	return _paint

static func _shared(seed: int, fine: bool) -> ArrayMesh:
	var key := str(seed) + (":fine" if fine else ":coarse")
	if _cache.has(key):
		return _cache[key]
	var mesh := _make(seed, fine)
	if _keys.size() >= CACHE_LIMIT:
		_cache.erase(_keys.pop_front())
	_cache[key] = mesh
	_keys.append(key)
	return mesh

static func _ink(c: Color, tissue: float) -> Color:
	return Color(c.r, c.g, c.b, tissue)

static func _put(out: SCULPT.Surface, p: Vector3, uv: Vector2, colour: Color) -> int:
	# The outermost fringe stays inside the tile. The small central disc remains
	# low even if a leaf leans inward from a neighbouring sprig.
	p.x = clampf(p.x, -EXTENT, EXTENT)
	p.z = clampf(p.z, -EXTENT, EXTENT)
	p.y = minf(p.y, 0.028)
	if Vector2(p.x, p.z).length() < CLEAR_RADIUS + 0.02:
		p.y = minf(p.y, 0.0039)
	return out.vertex(p, uv, colour)

static func _make(seed: int, fine: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var noise := FastNoiseLite.new()
	noise.seed = posmod(seed, 2147483647)
	noise.frequency = 3.8
	var palette: Array[Color] = [
		Color("39471c").srgb_to_linear(), Color("65762c").srgb_to_linear(),
		Color("84913b").srgb_to_linear(), Color("aeb14d").srgb_to_linear(),
		Color("c3a34b").srgb_to_linear(), Color("9c7630").srgb_to_linear()
	]
	var out := SCULPT.Surface.new()
	# Low, overlapping cushions give the moss a soft body beneath its leaves.
	for i in (94 if fine else 46):
		var p := Vector2(rng.randf_range(-0.48, 0.48), rng.randf_range(-0.48, 0.48))
		if p.length() < 0.205:
			continue
		var size := Vector2(rng.randf_range(0.036, 0.079), rng.randf_range(0.038, 0.092))
		var fit := minf(1.0, (EXTENT - maxf(absf(p.x), absf(p.y))) / (maxf(size.x, size.y) * 1.32))
		size *= maxf(0.0, fit)
		_cushion(out, p, size, rng.randf_range(0.0028, 0.0060), rng.randf() * TAU, palette, fine)

	var cells := 35 if fine else 21
	for ix in cells:
		for iz in cells:
			var p := Vector2((float(ix) + rng.randf_range(0.10, 0.90)) / cells - 0.5,
				(float(iz) + rng.randf_range(0.10, 0.90)) / cells - 0.5) * 1.03
			# Rounded, uneven edges let the ground show between patches.
			var border := pow(pow(absf(p.x) / 0.515, 4.0) + pow(absf(p.y) / 0.515, 4.0), 0.25)
			var patch := noise.get_noise_2d(p.x, p.y)
			var cover := (0.76 + 0.23 * patch) * (1.0 - smoothstep(0.91, 1.03, border))
			if rng.randf() > cover or maxf(absf(p.x), absf(p.y)) > 0.510:
				continue
			var radius := p.length()
			var centre := smoothstep(0.145, 0.225, radius)
			if radius < CLEAR_RADIUS and rng.randf() > 0.13:
				continue
			var h := lerpf(0.0025, rng.randf_range(0.010, 0.028), centre)
			var is_star := radius > 0.205 and rng.randf() < (0.11 if fine else 0.08)
			if is_star:
				_star(out, p, maxf(0.012, h), rng, palette, fine)
			else:
				_sprig(out, p, h, rng, palette, fine)
	# A few low shoots remain beneath the parcel's edge.
	for p: Vector2 in [Vector2(-0.070, 0.025), Vector2(0.060, -0.040), Vector2(0.020, 0.090)]:
		_sprig(out, p, 0.0025, rng, palette, fine)
	return out.finish(_material())

static func _cushion(out: SCULPT.Surface, p: Vector2, size: Vector2, height: float,
		phase: float, palette: Array[Color], fine: bool) -> void:
	if size.x < 0.006 or size.y < 0.006:
		return
	var rings := 5 if fine else 3
	var sides := 11 if fine else 8
	var spin := phase * 0.61
	var last := -1
	for i in rings:
		var r := 0.001 + 0.999 * float(i) / float(rings - 1)
		var start := -1
		for j in sides:
			var a := TAU * float(j) / float(sides)
			var wobble := 1.0 + 0.18 * sin(3.0 * a + phase) + 0.10 * cos(5.0 * a - phase)
			var q := p + (Vector2(cos(a), sin(a)) * size * r * wobble).rotated(spin)
			var y := -0.0017 + height * pow(maxf(0.0, 1.0 - r * r), 0.72)
			y += height * 0.08 * sin(3.0 * a + phase) * r * (1.0 - r)
			var col := palette[0].lerp(palette[1], 0.66 * (1.0 - r * 0.65))
			var v := _put(out, Vector3(q.x, y, q.y), Vector2(r, float(j) / sides), _ink(col, 0.12))
			if j == 0:
				start = v
		if last >= 0:
			for j in sides:
				var n := (j + 1) % sides
				out.quad(last + j, start + j, start + n, last + n)
		last = start

## A narrow folded leaf with a curved spine and a softly turned tip.
static func _leaf(out: SCULPT.Surface, base: Vector3, angle: float, height: float,
		reach: float, width: float, twist: float, colour: Color, tip: Color, fine: bool) -> void:
	var dir := Vector3(cos(angle), 0.0, sin(angle))
	var rows := 4 if fine else 3
	var last := -1
	for i in rows:
		var t := float(i) / float(rows - 1)
		var mid := base + dir * reach * t * t + Vector3.UP * height * sin(t * PI * 0.53)
		var a := angle + PI * 0.5 + twist * t
		var side := Vector3(cos(a), 0.0, sin(a))
		var w := width * pow(maxf(0.001, sin(PI * (0.065 + 0.935 * t))), 0.70)
		var c := colour.lerp(tip, smoothstep(0.25, 1.0, t))
		var start := _put(out, mid - side * w - Vector3.UP * w * 0.12, Vector2(-1, t), _ink(c, 0.62))
		_put(out, mid + Vector3.UP * w * 0.22, Vector2(0, t), _ink(c.lightened(0.025), 0.62))
		_put(out, mid + side * w - Vector3.UP * w * 0.12, Vector2(1, t), _ink(c, 0.62))
		if last >= 0:
			out.quad(last, start, start + 1, last + 1)
			out.quad(last + 1, start + 1, start + 2, last + 2)
		last = start

static func _sprig(out: SCULPT.Surface, p: Vector2, h: float, rng: RandomNumberGenerator,
		palette: Array[Color], fine: bool) -> void:
	var phase := rng.randf() * TAU
	var base := Vector3(p.x, -0.0012, p.y)
	var leaf_colour := palette[1].lerp(palette[2], rng.randf_range(0.16, 0.84))
	var tip := palette[2].lerp(palette[3], rng.randf_range(0.20, 0.78))
	if rng.randf() < 0.09:
		tip = tip.lerp(palette[4], 0.34)
	var n := rng.randi_range(3, 5) if fine else rng.randi_range(3, 4)
	for j in n:
		var a := phase + TAU * float(j) / float(n) + rng.randf_range(-0.28, 0.28)
		var height := h * (1.0 if j == 0 else rng.randf_range(0.55, 0.92))
		var reach := rng.randf_range(0.003, 0.012) * minf(1.0, h / 0.012)
		var width := rng.randf_range(0.00085, 0.0018) * (1.0 if fine else 1.28)
		_leaf(out, base, a, height, reach, width, rng.randf_range(-0.52, 0.52), leaf_colour, tip, fine)

## The star is a whorl of folded leaves. Some carry a small tilted capsule.
static func _star(out: SCULPT.Surface, p: Vector2, h: float, rng: RandomNumberGenerator,
		palette: Array[Color], fine: bool) -> void:
	var base := Vector3(p.x, -0.0012, p.y)
	var n := rng.randi_range(5, 7)
	var phase := rng.randf() * TAU
	var col := palette[1].lerp(palette[2], 0.62)
	var tip := palette[3].lerp(palette[4], rng.randf_range(0.06, 0.27))
	for j in n:
		var a := phase + TAU * float(j) / float(n) + rng.randf_range(-0.10, 0.10)
		_leaf(out, base, a, h * rng.randf_range(0.75, 0.98), rng.randf_range(0.006, 0.013),
			rng.randf_range(0.0015, 0.0027), rng.randf_range(-0.30, 0.30), col, tip, fine)
	if fine and rng.randf() < 0.34 and h > 0.015:
		_capsule(out, base, phase, minf(h, 0.024), palette)

static func _capsule(out: SCULPT.Surface, base: Vector3, angle: float, h: float,
		palette: Array[Color]) -> void:
	var d := Vector3(cos(angle), 0.0, sin(angle))
	var cross := Vector3(-d.z, 0.0, d.x)
	var last := -1
	for i in 3:
		var t := float(i) / 2.0
		var p := base + d * 0.004 * t * t + Vector3.UP * (h - 0.0034) * t
		var start := -1
		for j in 4:
			var a := TAU * float(j) / 4.0
			var r := lerpf(0.0008, 0.00048, t)
			var v := _put(out, p + (d * cos(a) + cross * sin(a)) * r, Vector2(0, t),
				_ink(palette[2].lerp(palette[4], t * 0.7), 0.83))
			if j == 0:
				start = v
		if last >= 0:
			for j in 4:
				var n := (j + 1) % 4
				out.quad(last + j, start + j, start + n, last + n)
		last = start
	var centre := base + d * 0.004 + Vector3.UP * (h - 0.0010)
	var axis := (d * 0.53 + Vector3.UP * 0.85).normalized()
	var side := cross
	var second := axis.cross(side).normalized()
	last = -1
	for i in 5:
		var t := float(i) / 4.0
		var radius := 0.00155 * maxf(0.015, sin(PI * t))
		var start := -1
		for j in 6:
			var a := TAU * float(j) / 6.0
			var p := centre + axis * (t - 0.5) * 0.0056 + (side * cos(a) + second * sin(a)) * radius
			var v := _put(out, p, Vector2(0, t), _ink(palette[5].lerp(palette[4], 0.30 + 0.55 * t), 0.83))
			if j == 0:
				start = v
		if last >= 0:
			for j in 6:
				var n := (j + 1) % 6
				out.quad(last + j, start + j, start + n, last + n)
		last = start
