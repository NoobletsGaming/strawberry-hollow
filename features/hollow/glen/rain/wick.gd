extends Node3D
## A rolled strip of living moss. The origin is runnels.WICK_BASIN. A thin
## root mat unrolls along the downstream side of the turning stone.

const SURFACE := preload("res://features/hollow/glen/rain/wick.gdshader")
const LENGTH := 1.55766
const PITCH := 0.044
const CORE := 0.024
const KNOTS := [Vector3(0, -0.015, 0), Vector3(-0.005, 0, -0.14),
	Vector3(0.055, 0.040, -0.28), Vector3(0.22, 0.060, -0.46),
	Vector3(0.43, 0.020, -0.52), Vector3(0.72, 0.020, -0.52),
	Vector3(0.98, -0.015, -0.44), Vector3(1.19, -0.060, -0.39)]
const MOSS := Color("718d38")
const LIME := Color("a1ae4d")
const SHADE := Color("4d7032")
const ROOT := Color("775631")
const FIBRE := Color("a2874e")

## Parametric mesh data. UV is distance and width on the strip. UV2 contains
## height and tissue. Normals are expressed in its tangent, side, normal frame.
class WickMesh:
	var tool := SurfaceTool.new()
	var count := 0
	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	func point(s: float, u: float, h: float, n: Vector3, tissue: float, colour: Color) -> int:
		tool.set_normal(n.normalized())
		tool.set_uv(Vector2(s, u))
		tool.set_uv2(Vector2(h, tissue))
		tool.set_color(colour.srgb_to_linear())
		tool.add_vertex(Vector3(s, h, u * 0.06))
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
		return tool.commit()

static var _mesh: ArrayMesh
var _surface: ShaderMaterial
var _draw: MeshInstance3D
var _unfold := 0.0
var _wet := 0.0
var _direction := 0
var _season := 0
var _phase := 0.0

func setup() -> void:
	if _draw != null:
		return
	if _mesh == null:
		_mesh = _make_mesh()
	_surface = ShaderMaterial.new()
	_surface.shader = SURFACE
	_draw = MeshInstance3D.new()
	_draw.name = "RolledLivingMoss"
	_draw.mesh = _mesh
	_draw.material_override = _surface
	_draw.custom_aabb = bounds()
	add_child(_draw)
	_apply()

## Direction +1 runs left to right, -1 right to left, and 0 from the middle
## toward both rills. Wet is the progress of the pulse, not a water quantity.
func present(unfold: float, wet: float, direction: int, season: int) -> void:
	_unfold = clampf(unfold, 0.0, 1.0) if is_finite(unfold) else 0.0
	_wet = clampf(wet, 0.0, 1.0) if is_finite(wet) else 0.0
	_direction = clampi(direction, -1, 1)
	_season = clampi(season, 0, 3)
	if _draw != null:
		_apply()

func _apply() -> void:
	_surface.set_shader_parameter(&"unfold", _unfold)
	_surface.set_shader_parameter(&"wet", _wet)
	_surface.set_shader_parameter(&"direction", _direction)
	_surface.set_shader_parameter(&"season", _season)

func advance(delta: float, hour: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	var day := fposmod(hour, 24.0) if is_finite(hour) else 12.0
	_phase = fposmod(_phase + minf(delta, 0.5) * (1.10 + 0.04 * cos(day * TAU / 24.0)), TAU)
	if _surface != null:
		_surface.set_shader_parameter(&"phase", _phase)

static func _laid(s: float) -> Vector3:
	var q := clampf(s, 0.0, 1.0) * 7.0
	var i := mini(6, floori(q))
	var a: Vector3 = KNOTS[maxi(0, i - 1)]
	var b: Vector3 = KNOTS[i]
	var c: Vector3 = KNOTS[i + 1]
	var d: Vector3 = KNOTS[mini(7, i + 2)]
	return b.cubic_interpolate(c, a, d, q - float(i))

static func _laid_tangent(s: float) -> Vector3:
	var q := clampf(s, 0.0, 1.0) * 7.0
	var i := mini(6, floori(q))
	var t := q - float(i)
	var a: Vector3 = KNOTS[maxi(0, i - 1)]
	var b: Vector3 = KNOTS[i]
	var c: Vector3 = KNOTS[i + 1]
	var d: Vector3 = KNOTS[mini(7, i + 2)]
	return ((-a + c) + 2.0 * (2.0 * a - 5.0 * b + 4.0 * c - d) * t \
		+ 3.0 * (-a + 3.0 * b - 3.0 * c + d) * t * t).normalized()

## The laid strip and the remaining spiral share a tangent at the advancing
## roll. The spiral's radius shrinks as moss is pressed onto the ridge.
static func _frame(s: float, unfold: float) -> Transform3D:
	var u := clampf(s, 0.0, 1.0)
	var f := clampf(unfold, 0.0, 1.0)
	var p: Vector3
	var t: Vector3
	var side: Vector3
	if u <= f or f >= 0.99999:
		p = _laid(u)
		t = _laid_tangent(u)
		side = Vector3.UP.cross(t).normalized()
	else:
		var base := _laid(f)
		var forward := _laid_tangent(f)
		forward.y = 0.0
		forward = forward.normalized()
		side = Vector3.UP.cross(forward).normalized()
		var outer := sqrt(CORE * CORE + PITCH * LENGTH * (1.0 - f) / PI)
		var q := (u - f) / (1.0 - f)
		var r := sqrt(maxf(CORE * CORE, outer * outer - q * (outer * outer - CORE * CORE)))
		var b := PITCH / TAU
		var a := (outer - r) / b
		p = base + forward * (r * sin(a)) + Vector3.UP * (outer - r * cos(a))
		t = (forward * (r * cos(a) - b * sin(a)) + Vector3.UP * (r * sin(a) + b * cos(a))).normalized()
	var n := t.cross(side).normalized()
	return Transform3D(Basis(t, side, n), p)

static func _width(s: float) -> float:
	var end := smoothstep(0.0, 0.055, minf(s, 1.0 - s))
	return 0.068 * (0.90 + 0.10 * sin(PI * 2.5 * s) + 0.05 * sin(23.0 * s)) * lerpf(0.78, 1.0, end)

static func _top(s: float, u: float) -> float:
	var arch := pow(maxf(0.0, 1.0 - u * u), 0.70)
	return 0.004 + 0.017 * arch + arch * (0.0022 * sin(43.0 * s + 3.0 * u) + 0.0014 * sin(97.0 * s - 5.0 * u))

static func _top_normal(s: float, u: float) -> Vector3:
	var ds := (_top(s + 0.001, u) - _top(s - 0.001, u)) / (0.002 * LENGTH)
	var du := (_top(s, u + 0.001) - _top(s, u - 0.001)) / (0.002 * _width(s))
	return Vector3(-ds, -clampf(du, -3.0, 3.0), 1).normalized()

static func _height_at(s: float, unfold: float, height: float) -> float:
	if height <= 0.0 or unfold >= 0.999:
		return height
	return height * lerpf(1.0, 0.30, smoothstep(unfold - 0.012, unfold + 0.012, s))

## The grip is on the upper surface of the first turn, with +Y facing out.
func grip_pose() -> Transform3D:
	var s := 0.10
	var frame := _frame(s, _unfold)
	return Transform3D(Basis(frame.basis.y, frame.basis.z, frame.basis.x),
		frame.origin + frame.basis.z * _height_at(s, _unfold, _top(s, 0.0)))

## Free end of the strip, in this node's coordinates.
func tip() -> Vector3:
	var frame := _frame(1.0, _unfold)
	return frame.origin + frame.basis.z * _height_at(1.0, _unfold, 0.007)

func bounds() -> AABB:
	return AABB(Vector3(-0.23, -0.16, -0.78), Vector3(1.73, 0.68, 1.05))

static func _bottom(u: float) -> float:
	return -0.013 - 0.004 * maxf(0.0, 1.0 - u * u)

## Individual rolled moss shoots grow out of the mat in small, uneven fans.
static func _shoot(out: WickMesh, base: float, across: float, angle: float, length: float,
		height: float, colour: Color) -> void:
	var previous := -1
	for row in 6:
		var t := float(row) / 5.0
		var w := 0.0036 * maxf(0.025, sin(PI * t))
		var start := -1
		for col in 3:
			var u := float(col - 1)
			var s := clampf(base + (cos(angle) * length * t - sin(angle) * w * u) / LENGTH, 0.0, 1.0)
			var v := across + (sin(angle) * length * t + cos(angle) * w * u) / _width(s)
			var h := _top(s, v) + height * sin(t * PI * 0.72) - absf(u) * w * 0.36
			var normal := Vector3(-cos(angle) * 0.34, -sin(angle) * 0.34 + u * 0.24, 1).normalized()
			var id := out.point(s, v, h, normal, 0.50, colour.lerp(LIME, t * 0.22))
			if col == 0:
				start = id
		if previous >= 0:
			for col in 2:
				out.quad(previous + col, previous + col + 1, start + col + 1, start + col)
		previous = start

## Root strands run around the rolled edge and across the felted underside.
static func _fibre(out: WickMesh, start_s: float, end_s: float, side: float, seed: float, top: bool) -> void:
	var previous := -1
	for row in 8:
		var t := float(row) / 7.0
		var s := lerpf(start_s, end_s, t)
		var u := side + 0.08 * sin(PI * t * 1.5 + seed)
		var h := _top(s, u) + 0.0004 if top else _bottom(u) - 0.0003
		var start := -1
		for j in 5:
			var a := TAU * float(j) / 5.0
			var rad := 0.0007 * (0.7 + 0.3 * sin(PI * t))
			var v := u + cos(a) * rad / _width(s)
			var id := out.point(s, v, h + sin(a) * rad, Vector3(0, cos(a), sin(a)), 0.75,
				FIBRE.lerp(ROOT, 0.28 + 0.16 * sin(seed)))
			if j == 0:
				start = id
		if previous >= 0:
			for j in 5:
				var k := (j + 1) % 5
				out.quad(previous + j, start + j, start + k, previous + k)
		previous = start

static func _droplet(out: WickMesh, s: float, u: float, radius: float) -> void:
	var previous := -1
	for row in 6:
		var phi := PI * (0.001 + 0.998 * float(row) / 5.0)
		var start := -1
		for j in 8:
			var a := TAU * float(j) / 8.0
			var v := Vector3(cos(a) * sin(phi), sin(a) * sin(phi), cos(phi))
			var q := clampf(s + v.x * radius / LENGTH, 0.0, 1.0)
			var w := u + v.y * radius / _width(s)
			var h := _top(q, w) + radius * 0.31 + v.z * radius * 0.65
			var id := out.point(q, w, h, v, 1.0, Color("a7c395"))
			if j == 0:
				start = id
		if previous >= 0:
			for j in 8:
				var k := (j + 1) % 8
				out.quad(previous + j, previous + k, start + k, start + j)
		previous = start

static func _make_mesh() -> ArrayMesh:
	var out := WickMesh.new()
	const ROWS := 80
	const COLS := 10
	for underside in [false, true]:
		var previous := -1
		for row in ROWS + 1:
			var s := float(row) / ROWS
			var start := -1
			for col in COLS + 1:
				var u := float(col) / COLS * 2.0 - 1.0
				var h := _bottom(u) if underside else _top(s, u)
				var n := Vector3(0, 0, -1) if underside else _top_normal(s, u)
				var colour := ROOT.lerp(FIBRE, 0.17 + 0.10 * sin(s * 47.0 + u * 3.0)) if underside else \
					MOSS.lerp(LIME, 0.13 + 0.14 * sin(s * 27.0 + u * 2.0))
				var id := out.point(s, u, h, n, 0.25 if underside else 0.0, colour)
				if col == 0:
					start = id
			if previous >= 0:
				for col in COLS:
					if underside:
						out.quad(previous + col, start + col, start + col + 1, previous + col + 1)
					else:
						out.quad(previous + col, previous + col + 1, start + col + 1, start + col)
			previous = start
	# Soft edges join the green felt to its fibrous underside.
	for side: float in [-1.0, 1.0]:
		var previous := -1
		for row in ROWS + 1:
			var s := float(row) / ROWS
			var start := out.point(s, side, _bottom(side), Vector3(0, side, 0), 0.25, ROOT)
			out.point(s, side, _top(s, side), Vector3(0, side, 0), 0.25, MOSS)
			if previous >= 0:
				if side > 0.0:
					out.quad(previous, start, start + 1, previous + 1)
				else:
					out.quad(previous, previous + 1, start + 1, start)
			previous = start
	for end: float in [0.0, 1.0]:
		for col in COLS:
			var u := float(col) / COLS * 2.0 - 1.0
			var v := float(col + 1) / COLS * 2.0 - 1.0
			var n := Vector3(-1 if end == 0.0 else 1, 0, 0)
			var a := out.point(end, u, _bottom(u), n, 0.25, ROOT)
			var b := out.point(end, v, _bottom(v), n, 0.25, ROOT)
			var c := out.point(end, v, _top(end, v), n, 0.25, MOSS)
			var d := out.point(end, u, _top(end, u), n, 0.25, MOSS)
			if end == 0.0:
				out.quad(a, b, c, d)
			else:
				out.quad(a, d, c, b)
	var rng := RandomNumberGenerator.new()
	rng.seed = 930417
	for tuft in 76:
		var s := rng.randf_range(0.018, 0.982)
		var u := rng.randf_range(-0.86, 0.86)
		var turn := rng.randf_range(0.0, TAU)
		for j in 3:
			var angle := turn + float(j) * 2.13
			_shoot(out, s, u, angle, rng.randf_range(0.009, 0.020), rng.randf_range(0.010, 0.026),
				MOSS.lerp(SHADE, rng.randf_range(0.0, 0.36)))
	for j in 22:
		var a := rng.randf_range(0.005, 0.82)
		var b := minf(0.995, a + rng.randf_range(0.08, 0.17))
		_fibre(out, a, b, rng.randf_range(-0.95, 0.95), float(j) * 1.9, j % 3 == 0)
	for j in 26:
		_droplet(out, rng.randf_range(0.025, 0.975), rng.randf_range(-0.82, 0.82), rng.randf_range(0.002, 0.005))
	return out.finish()
