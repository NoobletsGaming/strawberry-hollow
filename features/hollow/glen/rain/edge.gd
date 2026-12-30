extends Node3D
## Small, shared botanical meshes for the dry rim of the rain hollow.
## Coordinates and height samples are in the rill's local space. The caller
## mounts this at the rill origin, after the rill has been built.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const M := preload("res://features/hollow/glen/rain/shape.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const TISSUE := preload("res://features/hollow/glen/rain/edge.gdshader")

enum Kind { IVORY, BLUSH, VIOLET, CLOVER, FERN, MOSS }
const KINDS := 6
const BUDGET := 90000
const LEAF := Color("627e39")
const LIT_LEAF := Color("a2ad56")
const STEM := Color("768440")
const MOSS_DARK := Color("475f32")
const MOSS_LIT := Color("98a951")
const IVORY := Color("fff0cc")
const BLUSH := Color("edb0bc")
const VIOLET := Color("9173bd")
const GOLD := Color("edb543")

## Each mark is a small colony. The offsets are intentionally irregular.
## The two outside rows flank the walking route rather than filling it.
const COLONIES := [
	[Vector2(0.79, 0.07), Kind.IVORY], [Vector2(0.90, -0.31), Kind.BLUSH],
	[Vector2(0.62, -0.50), Kind.CLOVER], [Vector2(-0.68, 0.10), Kind.BLUSH],
	[Vector2(-0.91, -0.36), Kind.IVORY], [Vector2(0.84, -0.83), Kind.MOSS],
	[Vector2(-0.91, -0.92), Kind.CLOVER], [Vector2(1.25, -0.70), Kind.VIOLET],
	[Vector2(1.24, -1.29), Kind.IVORY], [Vector2(-1.24, -1.13), Kind.BLUSH],
	[Vector2(-1.55, -1.62), Kind.FERN], [Vector2(1.64, -1.85), Kind.CLOVER],
	[Vector2(1.60, -2.34), Kind.BLUSH], [Vector2(-1.65, -2.34), Kind.IVORY],
	[Vector2(-1.74, -2.88), Kind.VIOLET], [Vector2(1.72, -2.92), Kind.FERN],
	[Vector2(0.48, -3.18), Kind.MOSS], [Vector2(-0.49, -3.22), Kind.CLOVER],
	[Vector2(0.58, -3.78), Kind.BLUSH], [Vector2(-0.58, -3.78), Kind.MOSS],
	[Vector2(0.42, -4.29), Kind.CLOVER], [Vector2(-0.43, -4.33), Kind.VIOLET],
	[Vector2(1.78, -3.66), Kind.IVORY], [Vector2(-1.80, -3.70), Kind.BLUSH],
	[Vector2(1.86, -4.24), Kind.MOSS], [Vector2(-1.84, -4.27), Kind.FERN],
	[Vector2(0.22, -4.78), Kind.MOSS], [Vector2(-0.24, -4.82), Kind.IVORY],
	[Vector2(1.89, -5.01), Kind.CLOVER], [Vector2(-1.89, -5.01), Kind.BLUSH],
	[Vector2(0.02, -5.40), Kind.FERN], [Vector2(0.01, -5.99), Kind.CLOVER],
	[Vector2(0.02, -6.57), Kind.VIOLET], [Vector2(1.83, -6.99), Kind.IVORY],
	[Vector2(-1.84, -6.99), Kind.BLUSH], [Vector2(1.05, -7.28), Kind.MOSS],
	[Vector2(-1.06, -7.29), Kind.FERN], [Vector2(0.35, -7.25), Kind.CLOVER],
	[Vector2(-0.36, -7.27), Kind.IVORY],
	[Vector2(1.64, -3.45), Kind.FERN], [Vector2(-1.62, -3.48), Kind.FERN],
	[Vector2(1.67, -4.27), Kind.FERN], [Vector2(-1.65, -4.30), Kind.FERN],
	[Vector2(0.07, -5.12), Kind.MOSS], [Vector2(-0.02, -6.81), Kind.FERN],
	[Vector2(3.20, -2.61), Kind.BLUSH], [Vector2(-3.17, -2.91), Kind.IVORY],
	[Vector2(3.28, -3.65), Kind.FERN], [Vector2(-3.24, -3.85), Kind.MOSS],
	[Vector2(3.23, -4.75), Kind.VIOLET], [Vector2(-3.23, -4.88), Kind.FERN],
	[Vector2(3.24, -5.87), Kind.MOSS], [Vector2(-3.23, -6.00), Kind.BLUSH],
	[Vector2(2.88, -7.62), Kind.CLOVER], [Vector2(-2.88, -7.64), Kind.IVORY]
]

class PetalSurface:
	var tool := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(0)

	func v(p: Vector3, uv: Vector2, tint: Color, tissue: float) -> int:
		var c := tint.srgb_to_linear()
		tool.set_color(Color(c.r, c.g, c.b, tissue))
		tool.set_uv(uv)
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

static var _meshes: Array[ArrayMesh] = []
var _rill: Node3D
var _sample := Callable()
var _material: ShaderMaterial
var _batches: Array[MultiMeshInstance3D] = []
var _frames: Array[Dictionary] = []
var _season := 0

static func _tube(s: PetalSurface, points: Array, radii: Array, col: Color, sides := 5, tissue := 0.22) -> void:
	var last := -1
	for i in points.size():
		var tangent: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var x := tangent.cross(Vector3.UP).normalized()
		if x.length_squared() < 0.1:
			x = tangent.cross(Vector3.RIGHT).normalized()
		var z := tangent.cross(x).normalized()
		var first := s.count
		for j in sides:
			var a := TAU * float(j) / float(sides)
			var t := float(i) / float(points.size() - 1)
			s.v(points[i] + (x * cos(a) + z * sin(a)) * float(radii[i]),
				Vector2(float(j) / float(sides), t), col.lerp(LIT_LEAF, t * 0.13), tissue)
		if last >= 0:
			for j in sides:
				var k := (j + 1) % sides
				s.quad(last + j, last + k, first + k, first + j)
		last = first

## A folded blade with a rounded shoulder, thin edges and a raised midrib.
static func _blade(s: PetalSurface, root: Vector3, reach: Vector3, width: float, rise: float, col: Color) -> void:
	var side := Vector3.UP.cross(reach).normalized()
	var last := -1
	for row in 6:
		var t := float(row) / 5.0
		var w := width * maxf(0.025, pow(maxf(0.0, sin(PI * t)), 0.62))
		var p := root + reach * t + Vector3.UP * (rise * sin(PI * t))
		var first := s.count
		for j in 3:
			var u := float(j - 1)
			var q := p + side * (u * w) - Vector3.UP * (absf(u) * w * 0.32)
			s.v(q, Vector2(u, t), col.lerp(LIT_LEAF, t * 0.13), 0.05)
		if last >= 0:
			for j in 2:
				s.quad(last + j, first + j, first + j + 1, last + j + 1)
		last = first

## A heart-shaped leaflet with two rounded lobes and a shallow cleft.
static func _heart(s: PetalSurface, root: Vector3, reach: Vector3, width: float, col: Color) -> void:
	var side := Vector3.UP.cross(reach).normalized()
	var centre := s.v(root + reach * 0.53 + Vector3.UP * 0.010, Vector2(0, 0.53), col, 0.05)
	var last := -1
	const N := 16
	for ring in 2:
		var r := float(ring + 1) * 0.5
		var first := s.count
		for j in N:
			var a := TAU * float(j) / float(N)
			var sn := sin(a)
			var x := sn * sn * sn * r
			var h := (13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a) + 17.0) / 29.0
			var t := lerpf(0.53, h, r)
			var y := 0.011 * sin(PI * clampf(t, 0.0, 1.0)) - absf(x) * width * 0.23
			s.v(root + reach * t + side * (x * width) + Vector3.UP * y,
				Vector2(x, t), col.lerp(LIT_LEAF, r * 0.12), 0.05)
		for j in N:
			var k := (j + 1) % N
			if last < 0:
				s.tri(centre, first + j, first + k)
			else:
				s.quad(last + j, first + j, first + k, last + k)
		last = first

static func _clover(s: PetalSurface, root: Vector3, a: float, size: float) -> void:
	var d := Vector3(cos(a), 0.0, sin(a))
	var hub := root + d * size * 0.28 + Vector3.UP * size * 0.74
	_tube(s, [root, root.lerp(hub, 0.55) - d * size * 0.12, hub], [0.0035, 0.0025, 0.0018], STEM)
	for j in 3:
		var turn := a + TAU * float(j) / 3.0
		var reach := Vector3(cos(turn), 0.15, sin(turn)) * size
		_heart(s, hub, reach, size * 0.48, LEAF.lerp(LIT_LEAF, 0.09 * float(j)))

## A spoon-shaped petal. The outer lip curls forward and a soft notch divides
## the tip. The back of the petal is part of the mesh, not a billboard.
static func _petal(s: PetalSurface, head: Vector3, face: Vector3, radial: Vector3, length: float,
		width: float, base: Color, tip: Color) -> void:
	var side := face.cross(radial).normalized()
	var last := -1
	for row in 7:
		var t := float(row) / 6.0
		var w := width * pow(maxf(0.001, sin(PI * (0.02 + 0.89 * t))), 0.56)
		var first := s.count
		for j in 6:
			var u: float = [-1.0, -0.55, 0.0, 0.55, 1.0, 0.0][j]
			var v: float = [0.0, 0.18, 0.26, 0.18, 0.0, -0.19][j]
			var lip := length * pow(t, 8.0) * (0.15 * u * u + 0.045 * pow(1.0 - absf(u), 4.0))
			var p := head + radial * (0.003 + length * t - lip) + side * (u * w)
			p += face * (0.012 * t * t + v * w)
			s.v(p, Vector2(u, t), base.lerp(tip, 0.20 + 0.75 * t), 0.52)
		if last >= 0:
			for j in 6:
				var k := (j + 1) % 6
				s.quad(last + j, last + k, first + k, first + j)
		last = first
	# Close the thin lip at the very end of the petal.
	for j in 4:
		s.tri(last + j, last + j + 1, last + 5)

static func _pollen(s: PetalSurface, p: Vector3, axis: Vector3, radius: float, col: Color) -> void:
	var x := axis.cross(Vector3.RIGHT).normalized()
	if x.length_squared() < 0.1:
		x = axis.cross(Vector3.FORWARD).normalized()
	var z := axis.cross(x).normalized()
	var last := -1
	for row in 4:
		var t := float(row) / 3.0
		var r := radius * maxf(0.025, sin(PI * t))
		var first := s.count
		for j in 6:
			var a := TAU * float(j) / 6.0
			s.v(p + axis * (radius * (2.0 * t - 1.0)) + (x * cos(a) + z * sin(a)) * r,
				Vector2(float(j) / 6.0, t), col, 0.77)
		if last >= 0:
			for j in 6:
				var k := (j + 1) % 6
				s.quad(last + j, last + k, first + k, first + j)
		last = first

static func _flower(s: PetalSurface, root: Vector3, turn: float, height: float, kind: int) -> void:
	var d := Vector3(cos(turn), 0.0, sin(turn))
	var head := root + d * 0.036 + Vector3.UP * height
	_tube(s, [root, root.lerp(head, 0.56) - d * 0.018, head], [0.0045, 0.0030, 0.002], STEM)
	var face := (Vector3.UP + d * 0.62).normalized()
	var x := face.cross(Vector3.RIGHT).normalized()
	var z := face.cross(x).normalized()
	var base := Color("e5c38b") if kind == Kind.IVORY else Color("c97f90")
	var tip := IVORY if kind == Kind.IVORY else BLUSH
	if kind == Kind.VIOLET:
		base = Color("73569c")
		tip = VIOLET.lerp(Color("c3a9df"), 0.27)
	for j in 5:
		var a := turn + TAU * float(j) / 5.0
		var radial := x * cos(a) + z * sin(a)
		var length := 0.046 * (0.93 + 0.07 * cos(2.0 * a))
		if kind == Kind.VIOLET:
			length *= 1.16 if j == 0 else 0.83
		_petal(s, head, face, radial, length, length * 0.42, base, tip)
	_pollen(s, head + face * 0.004, face, 0.008, GOLD)
	for j in 4:
		var a := turn + TAU * float(j) / 4.0
		var p := head + face * 0.010 + (x * cos(a) + z * sin(a)) * 0.0045
		_tube(s, [head + face * 0.003, p], [0.0011, 0.0008], GOLD, 4, 0.77)
		_pollen(s, p, face, 0.0028, Color("ffda74"))

static func _flowers(s: PetalSurface, kind: int) -> void:
	for j in 5:
		var a := 0.44 + float(j) * 2.39996
		var d := Vector3(cos(a), 0.15 + 0.11 * float(j % 2), sin(a))
		_blade(s, Vector3(0, -0.012, 0), d * (0.086 + 0.008 * float(j)), 0.020, 0.022, LEAF)
	_flower(s, Vector3(-0.029, -0.01, -0.016), 0.6, 0.225, kind)
	_flower(s, Vector3(0.029, -0.01, 0.024), 3.6, 0.169, kind)

static func _fern(s: PetalSurface) -> void:
	for j in 4:
		var a := 0.28 + float(j) * 1.64
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3.UP.cross(d)
		var reach := d * (0.145 + 0.013 * float(j)) + Vector3.UP * (0.145 + 0.013 * float(j))
		_tube(s, [Vector3(0, -0.015, 0), reach * 0.50 + Vector3.UP * 0.030, reach],
			[0.004, 0.0027, 0.0012], STEM)
		for k in 5:
			var t := 0.22 + float(k) * 0.145
			var at := reach * t + Vector3.UP * (0.030 * sin(PI * t))
			for sign: float in [-1.0, 1.0]:
				var pin := d * (0.033 * (1.0 - 0.40 * t)) + side * sign * (0.067 * (1.0 - t) + 0.009)
				_blade(s, at, pin + Vector3.UP * 0.008, 0.011 * (1.0 - 0.5 * t), 0.005,
					LEAF.lerp(LIT_LEAF, 0.16 + 0.09 * float(j)))
		_blade(s, reach * 0.90, d * 0.030 + Vector3.UP * 0.012, 0.008, 0.003, LIT_LEAF)

static func _moss_leaf(s: PetalSurface, root: Vector3, reach: Vector3, side: Vector3, col: Color) -> void:
	var last := -1
	for row in 4:
		var t := float(row) / 3.0
		var w := maxf(0.02, sin(PI * t))
		var mid := root + reach * t + Vector3.UP * (0.0018 * sin(PI * t))
		var first := s.count
		for j in 3:
			var u := float(j - 1)
			s.v(mid + side * (w * u) - Vector3.UP * (absf(u) * w * 0.0015),
				Vector2(u, t), col, 0.96)
		if last >= 0:
			for j in 2:
				s.quad(last + j, first + j, first + j + 1, last + j + 1)
		last = first

static func _moss(s: PetalSurface) -> void:
	# Low, uneven cushions and short branching tips. The occasional loose
	# petal rests against the cushion rather than hovering above the soil.
	for j in 4:
		var a := 0.8 + float(j) * 2.39996
		var root := Vector3(cos(a) * 0.054, -0.015, sin(a) * 0.054)
		var last := -1
		for row in 4:
			var t := float(row) / 3.0
			var r := 0.063 * maxf(0.03, cos(t * PI * 0.5))
			var first := s.count
			for k in 9:
				var b := TAU * float(k) / 9.0
				var uneven := 1.0 + 0.08 * sin(3.0 * b + a)
				var p := root + Vector3(cos(b) * r * uneven, 0.040 * sin(t * PI * 0.5), sin(b) * r * uneven)
				s.v(p, Vector2(float(k) / 9.0, t), MOSS_DARK.lerp(MOSS_LIT, 0.22 + 0.38 * t), 0.96)
			if last >= 0:
				for k in 9:
					var n := (k + 1) % 9
					s.quad(last + k, last + n, first + n, first + k)
			last = first
	for j in 17:
		var a := float(j) * 2.39996
		var r := 0.091 * sqrt((float(j) + 0.5) / 17.0)
		var root := Vector3(cos(a) * r, 0.008, sin(a) * r)
		var tip := root + Vector3(cos(a) * 0.007, 0.027 + 0.009 * sin(a), sin(a) * 0.007)
		_tube(s, [root, tip], [0.0024, 0.0010], MOSS_LIT, 4)
		for sign: float in [-1.0, 1.0]:
			var d := Vector3(cos(a) * sign, 0.70, sin(a) * sign) * 0.011
			var side := Vector3(-sin(a), 0.0, cos(a)) * 0.0038
			_moss_leaf(s, tip - Vector3.UP * 0.012, d, side, MOSS_LIT.lerp(MOSS_DARK, 0.12))
	_petal(s, Vector3(0.070, 0.030, -0.033), Vector3.UP, Vector3.RIGHT, 0.024, 0.010,
		Color("d7979c"), Color("f0b9bc"))

static func mesh_for(kind: int) -> ArrayMesh:
	var s := PetalSurface.new()
	match kind:
		Kind.IVORY, Kind.BLUSH, Kind.VIOLET:
			_flowers(s, kind)
		Kind.CLOVER:
			_clover(s, Vector3(-0.030, -0.015, 0.015), 0.4, 0.079)
			_clover(s, Vector3(0.031, -0.015, -0.018), 3.5, 0.072)
			_clover(s, Vector3(0.007, -0.015, 0.033), 5.2, 0.061)
		Kind.FERN:
			_fern(s)
		Kind.MOSS:
			_moss(s)
	return s.finish()

static func radius_for(kind: int) -> float:
	match kind:
		Kind.FERN: return 0.235
		Kind.MOSS: return 0.147
		Kind.CLOVER: return 0.112
	return 0.123

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

static func _line_gap(p: Vector2, a: Vector2, b: Vector2) -> float:
	if a.distance_squared_to(b) < 0.000001:
		return p.distance_to(a)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

## Test the full potential water footprint, including the low-flow state.
## This mask does not depend on the current animation or water level.
static func is_dry(p: Vector2, radius := 0.0) -> bool:
	var margin := 0.035 + radius * 0.72
	for side: int in [-1, 1]:
		var centre := Vector2(float(side) * RILL.POOL_X, RILL.POOL_Z)
		var q := (p - centre) / (RILL.POOL_RADIUS + Vector2.ONE * margin)
		if q.length_squared() < 1.04:
			return false
	for side: int in [0, -1, 1]:
		var previous := _xz(RILL.source_point(0.0) if side == 0 else RILL.channel_point(side, 0.0))
		for j in range(1, 21):
			var t := float(j) / 20.0
			var next := _xz(RILL.source_point(t) if side == 0 else RILL.channel_point(side, t))
			var width := lerpf(0.26, 0.125, smoothstep(0.0, 1.0, t)) if side == 0 else RILL.half_width(t)
			if _line_gap(p, previous, next) < width + margin:
				return false
			previous = next
	return true

## Keep the feet, the movable stone, the bowl, the leaf and the little frog's
## cushion free. Plants can touch at the edge of a colony, never at a mark.
static func is_safe(p: Vector2, radius: float) -> bool:
	if not is_dry(p, radius):
		return false
	for j in M.AROUND.size():
		var a: Vector2 = M.AROUND[j - 1]
		var b: Vector2 = M.AROUND[j]
		if _line_gap(p, a, b) < M.BODY + radius * 0.60:
			return false
	for mark: Vector3 in [Vector3(0.0, 0, -3.73), Vector3(0.407, 0, 0.187),
		Vector3(0.0, 0, 0.55), Vector3(0, 0, -1.98), Vector3(-0.57, 0, -1.98)]:
		var clear_radius := 0.43 if mark.z == -3.73 else (0.37 if mark.z == -1.98 else 0.27)
		if p.distance_to(_xz(mark)) < clear_radius + radius * 0.65:
			return false
	return true

func ground_height(p: Vector2) -> float:
	if _sample.is_valid():
		return float(_sample.call(p))
	var base := MAP.turf_height(Vector2(M.ORIGIN.x + p.x, M.ORIGIN.z + p.y)) - M.ORIGIN.y
	return maxf(base, float(_rill.call("surface_height", p))) if is_instance_valid(_rill) else base

## A slight response to slope keeps the stem upright while burying the roots.
func _frame(p: Vector2, size: float, turn: float) -> Transform3D:
	var e := 0.035
	var dx := (ground_height(p + Vector2(e, 0)) - ground_height(p - Vector2(e, 0))) / (2.0 * e)
	var dz := (ground_height(p + Vector2(0, e)) - ground_height(p - Vector2(0, e))) / (2.0 * e)
	var up := Vector3(-0.15 * clampf(dx, -1.0, 1.0), 1.0, -0.15 * clampf(dz, -1.0, 1.0)).normalized()
	var basis := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, turn)
	return Transform3D(basis.scaled_local(Vector3.ONE * size), Vector3(p.x, ground_height(p) - 0.005, p.y))

func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _material != null:
		_material.set_shader_parameter(&"season", _season)

## Returns the actual accepted positions, sizes, species and transforms.
func frames() -> Array[Dictionary]:
	return _frames.duplicate(true)

## Fine, low growth follows the curved banks. These marks are evaluated by
## the same water and walking masks as the larger colonies.
static func _fringes(out: Array) -> void:
	for side: int in [-1, 1]:
		for i in 12:
			var t := 0.12 + float(i) * 0.072
			var c := _xz(RILL.channel_point(side, t))
			var a := _xz(RILL.channel_point(side, maxf(0.0, t - 0.001)))
			var b := _xz(RILL.channel_point(side, minf(1.0, t + 0.001)))
			var along := (b - a).normalized()
			var across := Vector2(-along.y, along.x)
			for bank: float in [-1.0, 1.0]:
				var turn := float(i) * 2.39996 + float(side) + bank * 0.7
				var p := c + across * bank * (RILL.half_width(t) + 0.135 + 0.015 * sin(turn))
				var kind := Kind.MOSS if i % 3 != 1 else Kind.CLOVER
				if i == 4 and bank > 0.0:
					kind = Kind.VIOLET
				out.append({"point": p, "kind": kind, "size": 0.55 + 0.10 * (0.5 + 0.5 * sin(turn)), "turn": turn})
		for i in 20:
			var a := TAU * (float(i) + 0.17 * sin(float(i) * 2.1)) / 20.0
			var q := Vector2(cos(a), sin(a))
			var centre := Vector2(float(side) * RILL.POOL_X, RILL.POOL_Z)
			var p := centre + q * RILL.POOL_RADIUS * (1.20 + 0.045 * sin(a * 3.0 + float(side)))
			var kind := Kind.CLOVER if i % 3 == 0 else Kind.MOSS
			if i == 6 or i == 15:
				kind = Kind.BLUSH if side > 0 else Kind.IVORY
			out.append({"point": p, "kind": kind, "size": 0.55 + 0.12 * (0.5 + 0.5 * cos(a * 5.0)), "turn": a})
	# Small islands of moss in the dry space between the two rills.
	for i in 6:
		var z := -2.42 - float(i) * 0.145
		out.append({"point": Vector2(0.075 * sin(float(i) * 2.4), z),
			"kind": Kind.MOSS if i % 3 else Kind.CLOVER, "size": 0.62, "turn": float(i) * 2.4})

## For the rain hollow call setup(rill) after rill.setup(). For another bank,
## supply explicit sites {point: Vector2, kind: int, size: float, turn: float}
## and a local height sampler. The caller owns water and path masks in that case.
func setup(rill: Node3D, sites: Array = [], height_sample := Callable()) -> void:
	if _material != null:
		return
	if not sites.is_empty() and not height_sample.is_valid():
		push_error("Rain edge custom sites need a local height sampler")
		return
	if sites.is_empty() and (not is_instance_valid(rill) or not rill.has_method("surface_height")):
		push_error("Rain edge needs the built rill")
		return
	_rill = rill
	_sample = height_sample
	if _meshes.is_empty():
		for kind in KINDS:
			_meshes.append(mesh_for(kind))
	_material = ShaderMaterial.new()
	_material.shader = TISSUE
	set_season(_season)
	var groups: Array = [[], [], [], [], [], []]
	var total := 0
	var candidates: Array = []
	if sites.is_empty():
		# Two offset satellites make a loose colony rather than a regular grid.
		for i in COLONIES.size():
			var centre: Vector2 = COLONIES[i][0]
			var kind: int = COLONIES[i][1]
			for j in 3:
				var angle := float(i) * 2.39996 + float(j) * 2.18
				var offset := Vector2(cos(angle), sin(angle)) * (0.13 + 0.035 * float(j)) if j > 0 else Vector2.ZERO
				var size := 0.76 + 0.25 * (0.5 + 0.5 * sin(angle * 1.73))
				if j == 2 and kind < Kind.CLOVER:
					kind = Kind.CLOVER
				candidates.append({"point": centre + offset, "kind": kind, "size": size, "turn": angle})
		_fringes(candidates)
	else:
		candidates = sites
	for site: Dictionary in candidates:
		var p: Vector2 = site.get("point", Vector2.ZERO)
		var kind := int(site.get("kind", Kind.CLOVER))
		var size := float(site.get("size", 1.0))
		var turn := float(site.get("turn", 0.0))
		if kind < 0 or kind >= KINDS or not p.is_finite() or not is_finite(size) or size <= 0.0 or not is_finite(turn):
			continue
		size = clampf(size, 0.5, 1.35)
		var radius := radius_for(kind) * size
		if sites.is_empty() and not is_safe(p, radius):
			continue
		var indices: PackedInt32Array = _meshes[kind].surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		var cost := int(float(indices.size()) / 3.0)
		if total + cost > BUDGET:
			continue
		var separate := true
		for prior: Dictionary in _frames:
			if p.distance_to(prior.point) < (radius + float(prior.radius)) * 0.57:
				separate = false
				break
		if not separate:
			continue
		var frame := _frame(p, size, turn)
		_frames.append({"point": p, "kind": kind, "size": size, "radius": radius, "frame": frame})
		groups[kind].append(frame)
		total += cost
	for kind in KINDS:
		if groups[kind].is_empty():
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _meshes[kind]
		batch.instance_count = groups[kind].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, groups[kind][i])
		var draw := MultiMeshInstance3D.new()
		draw.name = ["IvoryPrimroses", "BlushPrimroses", "Violets", "HeartClover", "FringedFerns", "MossAndPetals"][kind]
		draw.multimesh = batch
		draw.material_override = _material
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		draw.visibility_range_end = 23.0
		draw.visibility_range_end_margin = 2.0
		add_child(draw)
		_batches.append(draw)
