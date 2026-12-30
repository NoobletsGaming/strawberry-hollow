extends Node3D
## Small growth on the dry crest of the two rain pools. Mount at the rill's
## origin and call setup(rill) after rill.setup(). Geometry is built once in
## rill-local coordinates. The caller may set the shared season at any time.

const R := preload("res://features/hollow/glen/rain/runnels.gd")
const M := preload("res://features/hollow/glen/rain/shape.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const PAINT := preload("res://features/hollow/glen/rain/velvet.gdshader")
const BUDGET := 25000
const DRY_Y := 0.304

const MOSS_DARK := Color("617337")
const MOSS_MID := Color("869744")
const MOSS_LIGHT := Color("acb750")
const STEM := Color("667039")
const LEAF := Color("748f3b")
const LEAF_LIGHT := Color("acbd56")
const CREAM := Color("ffe7ad")
const ROSE := Color("f0a58e")
const HONEY := Color("e9a93c")

## Angle is measured from the outer bank toward +Z, mirrored in X. These
## unequal groups leave the inlet, dock and much of the bare bark visible.
## The final value selects moss, a fan, a clover or a flowering sprig.
const GROUPS := [
	[-1, 0.20, "moss"], [-1, 0.65, "fan"], [-1, 2.55, "flower"],
	[-1, 3.30, "clover"], [-1, 4.58, "fan"], [-1, 5.15, "moss"],
	[1, 0.23, "clover"], [1, 0.75, "flower"], [1, 2.48, "fan"],
	[1, 3.05, "moss"], [1, 3.72, "flower"], [1, 4.26, "fan"],
	[1, 4.65, "clover"]
]

## One indexed surface and one material keep the close detail inexpensive to
## draw. Colour alpha selects the existing velvet shader's tissue response.
class Surface:
	var tool := SurfaceTool.new()
	var count := 0
	var triangles := 0
	var foot := INF

	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(0)

	func v(p: Vector3, uv: Vector2, tint: Color, tissue: float) -> int:
		var c := tint.srgb_to_linear()
		tool.set_color(Color(c.r, c.g, c.b, tissue))
		tool.set_uv(uv)
		# The old wind shader had no flex weights, even on the tips.
		var flex := smoothstep(.006,.156,p.y-foot) if is_finite(foot) else 0.0
		tool.set_uv2(Vector2(flex,0))
		tool.add_vertex(p)
		count += 1
		return count - 1

	func tri(a: int, b: int, c: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)
		triangles += 1

	func quad(a: int, b: int, c: int, d: int) -> void:
		tri(a, b, c)
		tri(a, c, d)

	func finish() -> ArrayMesh:
		tool.generate_normals()
		return tool.commit()

var bell_roots: Array[Vector2] = []
var _paint: ShaderMaterial
var _season := 0

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

static func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

static func _height(rill: Node3D, p: Vector2) -> float:
	return float(rill.call("surface_height", p))

static func _segment_gap(p: Vector2, a: Vector2, b: Vector2) -> float:
	if a.distance_squared_to(b) < 0.000001:
		return p.distance_to(a)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))

## The envelope includes the whole plant, not just its root. Reserve both
## approaches, the turn in each pool, pegs, shaped banks and the walking loop.
static func clear_site(p: Vector2, radius: float) -> bool:
	if not p.is_finite() or not is_finite(radius) or radius < 0.0:
		return false
	if absf(p.x) > 2.02 - radius * 0.35 or p.y < -7.16 + radius:
		return false
	for i in M.AROUND.size():
		if _segment_gap(p, M.AROUND[i - 1], M.AROUND[i]) < M.BODY + radius:
			return false
	for side: int in [-1, 1]:
		var s := float(side)
		if p.distance_to(Vector2(s * R.POOL_X, R.POOL_Z)) < 0.48 + radius:
			return false
		if p.distance_to(Vector2(s * 1.61, -6.10)) < 0.31 + radius:
			return false
		for z: float in [-5.93, -6.27]:
			if p.distance_to(Vector2(s * 1.92, z)) < 0.16 + radius:
				return false
		var anchor := Vector2(-0.50, -7.23) if side < 0 else Vector2(1.58, -7.23)
		var tip := Vector2(-0.61, -6.24) if side < 0 else Vector2(1.50, -6.40)
		if _segment_gap(p, anchor, tip) < 0.20 + radius:
			return false
		# The channel and the boat enter the pool on this side of the crest.
		if p.y > -5.35 - radius and p.y < -4.14 + radius:
			if absf(p.x - s * R.POOL_X) < 0.48 + radius:
				return false
	if p.distance_to(Vector2(0.0, -3.73)) < 0.44 + radius:
		return false
	return true

## Search a short distance across the lip for the continuous dry crest. This
## also works with small changes to the bank profile. INF means leave a gap.
static func anchor(rill: Node3D, side: int, angle: float, radius: float) -> Vector2:
	if not is_instance_valid(rill) or not rill.has_method("surface_height"):
		return Vector2.INF
	if side not in [-1, 1] or not is_finite(angle) or radius < 0.0:
		return Vector2.INF
	var centre := Vector2(float(side) * R.POOL_X, R.POOL_Z)
	var ray := Vector2(float(side) * cos(angle), sin(angle)) * R.POOL_RADIUS
	for r: float in [1.0, 0.98, 1.02, 0.96, 1.04, 0.94, 1.06]:
		var p := centre + ray * r
		if clear_site(p, radius) and _height(rill, p) >= DRY_Y:
			return p
	return Vector2.INF

static func _outward(side: int, angle: float) -> Vector2:
	return (Vector2(float(side) * cos(angle), sin(angle)) / R.POOL_RADIUS).normalized()

static func _outward_at(side: int, p: Vector2) -> Vector2:
	var centre := Vector2(float(side) * R.POOL_X, R.POOL_Z)
	return ((p - centre) / (R.POOL_RADIUS * R.POOL_RADIUS)).normalized()

## On the landward side of a stone the root may be on the surrounding soil.
## Use the same floor as the older verge, as well as the continuous bark.
static func _plant_height(rill: Node3D, p: Vector2) -> float:
	var soil := MAP.turf_height(M.PLACE + p) - M.ORIGIN.y
	return maxf(_height(rill, p), soil)

static func _stone_gap(p: Vector2, sites: Array) -> float:
	var gap := INF
	for site: Dictionary in sites:
		var at: Vector3 = site["at"]
		if Vector2(at.x,at.z).distance_squared_to(p)>.16:
			continue
		var size: Vector3 = site["size"]
		var local := Basis(Vector3.UP, -float(site["yaw"])) * Vector3(p.x - at.x, 0.0, p.y - at.z)
		var q := Vector2(local.x / size.x, local.z / size.z)
		gap = minf(gap, (q.length() - 1.0) * minf(size.x, size.z))
	return gap

## Pick the closest open root beside a stone rather than growing a flower
## through it. Every candidate still passes the original route and water mask.
static func _plant_anchor(rill: Node3D, side: int, angle: float, radius: float,
		stones: Array, occupied: Array[Vector2]) -> Vector2:
	var best := Vector2.INF
	var score := INF
	for offset: float in [0.0, -0.07, 0.07, -0.14, 0.14, -0.21, 0.21, -0.28, 0.28]:
		var base := anchor(rill, side, angle + offset, radius)
		if not base.is_finite():
			continue
		var outward := _outward_at(side, base)
		for distance: float in [0.0, 0.04, 0.08, 0.12, 0.17, 0.22, 0.28]:
			var travel := absf(offset) + distance * 2.0
			if travel - 0.009 >= score:
				continue
			var p := base + outward * distance
			if not clear_site(p, radius):
				continue
			var gap := _stone_gap(p, stones)
			if gap < 0.022:
				continue
			# Keep roots on the dry lip or beyond the water on the landward side.
			var dry := true
			for lane: int in [-1, 1]:
				var centre := Vector2(float(lane) * R.POOL_X, R.POOL_Z)
				var q := (p - centre) / R.POOL_RADIUS
				if q.length() < 1.06 and _height(rill, p) < DRY_Y:
					dry = false
			if not dry:
				continue
			var free := true
			for other: Vector2 in occupied:
				if p.distance_to(other) < 0.072:
					free = false
					break
			if not free:
				continue
			var cost := travel - 0.10 * minf(0.09, gap)
			if cost < score:
				best = p
				score = cost
	return best

## A scalloped, low cushion. Every vertex follows the actual bank, and its
## skirt sinks into it. Pull the skirt back if it would slip into the water.
static func _cushion(b: Surface, rill: Node3D, p: Vector2, along: Vector2,
		length: float, width: float, height: float, phase: float) -> void:
	var across := Vector2(-along.y, along.x)
	var centre := b.v(_at(p, _height(rill, p) + height), Vector2.ZERO,
		MOSS_MID.lerp(MOSS_LIGHT, 0.30), 0.10)
	var last := -1
	const N := 12
	for ring in 3:
		var r: float = [0.36, 0.70, 1.0][ring]
		var start := b.count
		for j in N:
			var a := TAU * float(j) / N
			var scallop := 1.0 + 0.12 * sin(3.0 * a + phase) + 0.07 * cos(5.0 * a - phase)
			var q := p + (along * cos(a) * length + across * sin(a) * width) * r * scallop
			for _step in 3:
				if _height(rill, q) >= R.LEVEL_HIGH + 0.006 and clear_site(q, 0.0):
					break
				q = q.lerp(p, 0.50)
			var dome := pow(maxf(0.0, 1.0 - r * r), 0.72)
			var y := _height(rill, q) + height * dome - 0.008 * smoothstep(0.72, 1.0, r)
			var col := MOSS_DARK.lerp(MOSS_MID, 0.34 + 0.55 * dome)
			col = col.lerp(MOSS_LIGHT, dome * (0.16 + 0.06 * sin(a * 2.0 + phase)))
			b.v(_at(q, y), q, col, 0.10)
		for j in N:
			var k := (j + 1) % N
			if last < 0:
				b.tri(centre, start + j, start + k)
			else:
				b.quad(last + j, start + j, start + k, last + k)
		last = start

## Short tapered stems, with enough sides to catch a rounded highlight.
static func _tube(b: Surface, path: Array[Vector3], radii: Array,
		tint: Color, tissue: float) -> void:
	var last := -1
	const N := 4
	for i in path.size():
		var d := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var x := d.cross(Vector3.UP).normalized()
		if x.length_squared() < 0.01:
			x = d.cross(Vector3.RIGHT).normalized()
		var z := d.cross(x).normalized()
		var start := b.count
		var t := float(i) / float(path.size() - 1)
		for j in N:
			var a := TAU * float(j) / N
			b.v(path[i] + (x * cos(a) + z * sin(a)) * float(radii[i]),
				Vector2(float(j) / N, t), tint.lerp(LEAF_LIGHT, t * 0.10), tissue)
		if last >= 0:
			for j in N:
				var k := (j + 1) % N
				b.quad(last + j, last + k, start + k, start + j)
		last = start

## Small bent shoots break the cushion silhouette without a carpet of blades.
static func _shoots(b: Surface, p: Vector3, phase: float, tint: Color) -> void:
	for j in 4:
		var a := phase + float(j) * 2.39996
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-d.z, 0.0, d.x)
		var root := p + d * (0.002 + float(j) * 0.002)
		var last := -1
		for i in 4:
			var t := float(i) / 3.0
			var h := (0.017 + 0.003 * sin(a)) * sin(t * PI * 0.62)
			var mid := root + d * (0.010 * t * t) + Vector3.UP * h
			# Turn the last little tip back toward the moss.
			mid -= d * (0.003 * pow(t, 8.0))
			var w := 0.0024 * maxf(0.04, sin(PI * (0.10 + 0.89 * t)))
			var start := b.count
			for k in 3:
				var u := float(k) - 1.0
				var q := mid + side * (w * u) - Vector3.UP * (absf(u) * w * 0.32)
				b.v(q, Vector2(u, t), MOSS_DARK.lerp(tint, 0.28 + 0.65 * t), 0.35)
			if last >= 0:
				for k in 2:
					b.quad(last + k, last + k + 1, start + k + 1, start + k)
			last = start

## A maidenhair leaflet opens from a narrow base into a softly scalloped fan.
## A closed underside turns the lip, so it remains visible from below.
static func _fan_point(base: Vector3, forward: Vector3, side: Vector3,
		length: float, phase: float, t: float, u: float) -> Vector3:
	var a := u * 1.05
	var lobe := 1.0 + 0.065 * cos(3.0 * PI * u + phase) + 0.022 * cos(6.0 * PI * u)
	var ray := forward * cos(a) + side * sin(a)
	var lift := 0.008 * sin(PI * t) * (1.0 - 0.48 * absf(u))
	lift -= 0.004 * pow(t, 5.0)
	return base + ray * length * t * lobe + Vector3.UP * lift

static func _fan(b: Surface, base: Vector3, forward: Vector3, length: float,
		phase: float, tint: Color) -> void:
	var side := Vector3(-forward.z, 0.0, forward.x)
	const ROWS := 4
	const COLS := 9
	var starts: Array[int] = []
	for underside in 2:
		var start := b.count
		starts.append(start)
		for i in ROWS:
			var t: float = [0.015, 0.38, 0.72, 1.0][i]
			for j in COLS:
				var u := 2.0 * float(j) / float(COLS - 1) - 1.0
				var p := _fan_point(base, forward, side, length, phase, t, u)
				if underside == 1:
					p.y -= 0.0013 + 0.0006 * sin(PI * t)
				var col := tint.lerp(LEAF_LIGHT, t * 0.20)
				if underside == 1:
					col = col.lerp(Color("a18c45"), 0.17)
				b.v(p, Vector2(u, t), col, 0.56)
		for i in ROWS - 1:
			for j in COLS - 1:
				var a := start + i * COLS + j
				if underside == 0:
					b.quad(a, a + 1, a + COLS + 1, a + COLS)
				else:
					b.quad(a + COLS, a + COLS + 1, a + 1, a)
	var top := starts[0]
	var bottom := starts[1]
	for j in COLS - 1:
		var a := (ROWS - 1) * COLS + j
		b.quad(top + a, top + a + 1, bottom + a + 1, bottom + a)
	for i in ROWS - 1:
		for j: int in [0, COLS - 1]:
			var a := i * COLS + j
			b.quad(top + a, top + a + COLS, bottom + a + COLS, bottom + a)
	# Three fine rays lie on the fan and fade before its rounded margin.
	for u: float in [-0.62, 0.0, 0.62]:
		var last := -1
		for i in 4:
			var t := lerpf(0.10, 0.83, float(i) / 3.0)
			var p := _fan_point(base, forward, side, length, phase, t, u) + Vector3.UP * 0.0007
			var w := side * (0.00065 * (1.0 - 0.7 * t))
			var v := b.v(p - w, Vector2(-0.1, t), tint.lerp(LEAF_LIGHT, 0.34), 0.56)
			b.v(p + w, Vector2(0.1, t), tint.lerp(LEAF_LIGHT, 0.34), 0.56)
			if last >= 0:
				b.quad(last, last + 1, v + 1, v)
			last = v

static func _fern(b: Surface, root: Vector3, heading: Vector2, phase: float) -> void:
	b.foot = root.y
	var turn := atan2(heading.y, heading.x)
	for i in 3:
		var a := turn + (float(i) - 1.0) * 0.72 + 0.11 * sin(phase + float(i))
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-d.z, 0.0, d.x)
		var h := 0.090 + 0.018 * sin(phase + float(i) * 1.8) + (0.012 if i == 1 else 0.0)
		var tip := root + d * (0.033 + 0.008 * float(i)) + Vector3.UP * h
		var path: Array[Vector3] = [
			root, root.lerp(tip, 0.34) - d * 0.009,
			root.lerp(tip, 0.70) - d * 0.007 + side * 0.004,
			tip
		]
		_tube(b, path, [0.0024, 0.0021, 0.0017, 0.0011], STEM, 0.35)
		_fan(b, tip, d, 0.039 + 0.005 * float(i), phase + float(i) * 0.8,
			LEAF.lerp(LEAF_LIGHT, 0.10 * float(i)))
	b.foot = INF

## A folded heart with two rounded lobes and a shallow cleft. The lower skin
## and rim give it a soft edge when viewed across the water.
static func _heart(b: Surface, root: Vector3, forward: Vector3, length: float,
		tint: Color) -> void:
	var side := Vector3(-forward.z, 0.0, forward.x)
	const N := 18
	var starts: Array[int] = []
	for underside in 2:
		var c := root + forward * (length * 0.52) + Vector3.UP * (length * 0.15)
		if underside == 1:
			c.y -= 0.0040
		var centre := b.v(c, Vector2(0, 0.52), tint, 0.56)
		var last := -1
		for ring in 3:
			var r: float = [0.40, 0.76, 1.0][ring]
			var start := b.count
			if ring == 2:
				starts.append(start)
			for j in N:
				var a := TAU * float(j) / N
				var sn := sin(a)
				var x := sn * sn * sn * r
				var h := (13.0 * cos(a) - 5.0 * cos(2.0*a) - 2.0 * cos(3.0*a) - cos(4.0*a) + 17.0) / 29.0
				var t := lerpf(0.52, h, r)
				var y := length * (0.15 * sin(PI * t) - absf(x) * 0.050)
				if underside == 1:
					y -= 0.0040
				var p := root + forward * (length * t) + side * (length * 0.50 * x) + Vector3.UP * y
				b.v(p, Vector2(x, t), tint.lerp(LEAF_LIGHT, r * 0.10), 0.56)
			for j in N:
				var k := (j + 1) % N
				if last < 0:
					if underside == 0:
						b.tri(centre, start + j, start + k)
					else:
						b.tri(centre, start + k, start + j)
				elif underside == 0:
					b.quad(last + j, start + j, start + k, last + k)
				else:
					b.quad(last + k, start + k, start + j, last + j)
			last = start
	for j in N:
		var k := (j + 1) % N
		b.quad(starts[0] + j, starts[0] + k, starts[1] + k, starts[1] + j)
	# A fine midrib and two short branching veins follow the fold.
	for vein: Array in [[0.12, 0.75, 0.0], [0.32, 0.56, -0.48], [0.32, 0.56, 0.48]]:
		var last := -1
		for i in 4:
			var v := float(i) / 3.0
			var t := lerpf(float(vein[0]), float(vein[1]), v)
			var x := float(vein[2]) * v
			var y := length * (0.15 * sin(PI * t) - absf(x) * 0.050) + 0.0010
			var p := root + forward * (length * t) + side * (length * 0.50 * x) + Vector3.UP * y
			var w := side * (0.00085 * (1.0 - 0.78 * v))
			var start := b.v(p - w, Vector2(-0.1, t), tint.lerp(LEAF_LIGHT, 0.34), 0.56)
			b.v(p + w, Vector2(0.1, t), tint.lerp(LEAF_LIGHT, 0.34), 0.56)
			if last >= 0:
				b.quad(last, last + 1, start + 1, start)
			last = start

static func _clover(b: Surface, root: Vector3, phase: float) -> void:
	b.foot = root.y
	var d := Vector3(cos(phase), 0.0, sin(phase))
	var hub := root + d * 0.023 + Vector3.UP * (0.073 + 0.006 * sin(phase))
	var path: Array[Vector3] = [root, root.lerp(hub, 0.53) - d * 0.006, hub]
	_tube(b, path, [0.0032, 0.0025, 0.0018], STEM, 0.35)
	for i in 3:
		var a := phase + TAU * float(i) / 3.0
		var dir := Vector3(cos(a), 0.13 + 0.12 * sin(a + phase), sin(a)).normalized()
		_heart(b, hub, dir, 0.068 + 0.005 * sin(a * 1.7), LEAF.lerp(LEAF_LIGHT, 0.12 * float(i)))
	b.foot = INF

## A plump spoon petal turns over a rounded lip into a thicker underside.
static func _petal(b: Surface, head: Vector3, face: Vector3, radial: Vector3, tint: Color) -> void:
	var side := face.cross(radial).normalized()
	const ROWS := 7
	const COLS := 7
	var starts: Array[int] = []
	for underside in 2:
		var start := b.count
		starts.append(start)
		for i in ROWS:
			var t := float(i) / float(ROWS - 1)
			var w := 0.020 * pow(maxf(0.002, sin(PI * (0.015 + 0.93 * t))), 0.48)
			for j in COLS:
				var u := 2.0 * float(j) / float(COLS - 1) - 1.0
				var lip := pow(t, 8.0) * (0.006 * u * u + 0.0016 * exp(-u * u * 18.0))
				var p := head + radial * (0.004 + 0.045 * t - lip) + side * (w * u)
				p += face * (0.013 * t * t + 0.006 * u * u * sin(PI * t))
				if underside == 1:
					p -= face * (0.0034 + 0.0024 * sin(PI * t) * (1.0 - u * u))
				var col := Color("d59b59").lerp(tint, 0.30 + 0.70 * t)
				if underside == 1:
					col = col.lerp(Color("d5a274"), 0.16)
				b.v(p, Vector2(u, t), col, 0.76)
		for i in ROWS - 1:
			for j in COLS - 1:
				var a := start + i * COLS + j
				if underside == 0:
					b.quad(a, a + 1, a + COLS + 1, a + COLS)
				else:
					b.quad(a + COLS, a + COLS + 1, a + 1, a)
	for j in COLS - 1:
		var a := (ROWS - 1) * COLS + j
		b.quad(starts[0] + a, starts[0] + a + 1, starts[1] + a + 1, starts[1] + a)
	for i in ROWS - 1:
		for j: int in [0, COLS - 1]:
			var a := i * COLS + j
			b.quad(starts[0] + a, starts[0] + a + COLS, starts[1] + a + COLS, starts[1] + a)

static func _pollen(b: Surface, p: Vector3, face: Vector3, radius: float) -> void:
	var x := face.cross(Vector3.RIGHT).normalized()
	var z := face.cross(x).normalized()
	var last := -1
	const N := 8
	for row in 4:
		var t := float(row) / 3.0
		var r := radius * maxf(0.025, sin(PI * t))
		var start := b.count
		for j in N:
			var a := TAU * float(j) / N
			b.v(p + face * ((2.0 * t - 1.0) * radius * 0.65) + (x * cos(a) + z * sin(a)) * r,
				Vector2(float(j) / N, t), HONEY.lerp(Color("ffda78"), t * 0.22), 0.97)
		if last >= 0:
			for j in N:
				var k := (j + 1) % N
				b.quad(last + j, last + k, start + k, start + j)
		last = start

## Low, folded leaves sit beneath each flowering stem.
static func _blade(b: Surface, root: Vector3, forward: Vector3, length: float) -> void:
	var side := Vector3(-forward.z, 0.0, forward.x)
	var last := -1
	for i in 5:
		var t := float(i) / 4.0
		var w := 0.011 * maxf(0.025, sin(PI * t))
		var mid := root + forward * (length * t) + Vector3.UP * (0.025 * t + 0.007 * sin(PI * t))
		var start := b.count
		for j in 3:
			var u := float(j) - 1.0
			var p := mid + side * (w * u) - Vector3.UP * (absf(u) * w * 0.38)
			b.v(p, Vector2(u, t), LEAF.lerp(LEAF_LIGHT, t * 0.18), 0.56)
		if last >= 0:
			for j in 2:
				b.quad(last + j, last + j + 1, start + j + 1, start + j)
		last = start

static func _flower(b: Surface, root: Vector3, heading: Vector2, phase: float, tint: Color) -> void:
	b.foot = root.y
	var d := Vector3(heading.x, 0.0, heading.y)
	var head := root + d * 0.023 + Vector3.UP * (0.151 + 0.015 * sin(phase))
	var path: Array[Vector3] = [root, root.lerp(head, 0.48) - d * 0.006, head]
	_tube(b, path, [0.0038, 0.0031, 0.0022], STEM, 0.35)
	for j in 3:
		var a := phase + float(j) * 2.39996
		_blade(b, root + Vector3.UP * 0.002, Vector3(cos(a), 0.0, sin(a)), 0.036 + 0.005 * float(j))
	var face := (Vector3.UP + d * 0.72).normalized()
	var x := face.cross(Vector3.RIGHT).normalized()
	var z := face.cross(x).normalized()
	for j in 5:
		var a := phase + TAU * float(j) / 5.0
		_petal(b, head, face, x * cos(a) + z * sin(a), tint)
	_pollen(b, head + face * 0.004, face, 0.010)
	for j in 3:
		var a := phase + TAU * float(j) / 3.0
		var dot := head + face * 0.011 + (x * cos(a) + z * sin(a)) * 0.006
		_pollen(b, dot, face, 0.0028)
	b.foot = INF

## A pair of hanging flowers like the shaded bells in FirstSteps. The
## folded rim rolls back into the cup, so the inner lip catches the light.
## Keep the bell and its bent stem in the same surface and wind field.
static func _bell(b: Surface, root: Vector3, outward: Vector3, growth: float, phase: float) -> void:
	var tilt := (outward*.27+Vector3.DOWN).normalized()
	var east := tilt.cross(Vector3.FORWARD).normalized()
	var north := tilt.cross(east)
	var a := root+Vector3.UP*(.221*growth)
	var end := a+outward*(.059*growth)
	var p1 := root+Vector3.UP*(.169*growth)-outward*(.012*growth)
	var p2 := end+Vector3.UP*(.080*growth)
	var path: Array[Vector3] = []
	var radii := []
	for n in 7:
		var f := float(n)/6.
		path.append(root.bezier_interpolate(p1,p2,end,f))
		radii.append(lerpf(.0052,.0029,f)*growth)
	_tube(b,path,radii,LEAF,.35)
	const N := 15
	var tint := Color("8464bd").lerp(Color("a288da"),.5+.5*sin(phase))
	var last := -1
	for row in 8:
		var h := float([.0,.006,.016,.038,.052,.059,.054,.033][row])
		var w := float([.002,.015,.021,.026,.033,.035,.029,.017][row])
		var rise := smoothstep(.026,.058,h)
		var tip := tint.lerp(Color("dec3f0"),.16+.74*rise)
		if row>=6:
			tip = tip.lerp(Color("563585"),.61 if row==7 else .19)
		var start := b.count
		for j in N:
			var az := TAU*float(j)/float(N)
			var lobe := .5+.5*cos(az*5.+phase)
			var radial := east*cos(az)+north*sin(az)
			var d := radial*(w*(.96+.075*lobe))+tilt*(h+.011*lobe*rise)
			b.v(end+d*growth,Vector2(lobe-.5,h/.065),tip,.79)
		if last>=0:
			for j in N:
				var k := (j+1)%N
				b.quad(last+j,last+k,start+k,start+j)
		last = start
	_pollen(b,end+tilt*(.063*growth),tilt,.0080*growth)

func _bells(b: Surface, rill: Node3D, stones: Array, occupied: Array[Vector2]) -> void:
	# Place sparse pairs inland. No flowers in the casting lanes, against
	# the dam or in the two little pockets that belong to the player.
	for spot: Vector2 in [Vector2(-1,.48),Vector2(1,2.83),Vector2(-1,4.86),Vector2(1,.63)]:
		if b.triangles+700>BUDGET or bell_roots.size()>=3:
			break
		var lane := int(spot.x)
		var q := _plant_anchor(rill,lane,spot.y,.135,stones,occupied)
		if not q.is_finite() or q.distance_to(Vector2(-.28,-6.64))<.52 or q.distance_to(Vector2(1.83,-6.72))<.49:
			continue
		var y := _plant_height(rill,q)
		if y<.087:
			continue
		occupied.append(q)
		bell_roots.append(q)
		var root := _at(q,y-.005)
		var stream := -_outward_at(lane,q)
		var axis := Vector3(stream.x,.0,stream.y)
		b.foot = root.y
		_bell(b,root,axis.rotated(Vector3.UP,.66),1.0,spot.y)
		_bell(b,root,axis.rotated(Vector3.UP,-.84),.73,spot.y+.98)
		for j in 4:
			_blade(b,root,axis.rotated(Vector3.UP,.6+float(j)*1.5),.064+.013*cos(spot.y+float(j)))
		b.foot = INF

## Setup is idempotent. There is no collision, input, process callback or
## gameplay state. All positions are fixed once from the rill's height field.
func setup(rill: Node3D, stones: Array = []) -> void:
	if _paint != null or not is_instance_valid(rill) or not rill.has_method("surface_height"):
		return
	var b := Surface.new()
	var occupied: Array[Vector2] = []
	for group: Array in GROUPS:
		var side := int(group[0])
		var angle := float(group[1])
		var kind := String(group[2])
		var p := anchor(rill, side, angle, 0.13)
		if not p.is_finite():
			continue
		var out := _outward(side, angle)
		var along := Vector2(-out.y, out.x)
		var phase := angle * 3.7 + float(side) * 1.3
		# Unequal overlapping pads follow the bank. A gap separates each group.
		for j in 3:
			var offset: float = [0.0, -0.075, 0.065][j]
			var a := angle + offset
			var q := anchor(rill, side, a, 0.115)
			if not q.is_finite():
				continue
			var h: float = [0.024, 0.016, 0.019][j]
			_cushion(b, rill, q, along, 0.065 + 0.012 * float(j),
				0.027 + 0.004 * float(j), h, phase + float(j) * 1.8)
			if j != 1:
				_shoots(b, _at(q, _height(rill, q) + h - 0.009), phase + float(j), MOSS_MID)
		match kind:
			"fan":
				var q := _plant_anchor(rill, side, angle, 0.13, stones, occupied)
				if q.is_finite():
					occupied.append(q)
					var heading := -_outward_at(side, q)
					_fern(b, _at(q, _plant_height(rill, q) - 0.004), heading, phase)
			"clover":
				# Two rosettes lean across one another at the end of a cushion.
				for offset: float in [-0.075, 0.075]:
					var q := _plant_anchor(rill, side, angle + offset, 0.13, stones, occupied)
					if q.is_finite():
						occupied.append(q)
						_clover(b, _at(q, _plant_height(rill, q) - 0.004), phase + offset * 12.0)
			"flower":
				for j in 3:
					var q := _plant_anchor(rill, side, angle + (float(j) - 1.0) * 0.11,
						0.09, stones, occupied)
					if q.is_finite():
						occupied.append(q)
						var heading := -_outward_at(side, q)
						_flower(b, _at(q, _plant_height(rill, q) - 0.004), heading,
							phase + float(j), CREAM if side < 0 else ROSE)
				# A low rosette closes the gap between the flowers and the moss.
				var leaf := _plant_anchor(rill, side, angle + 0.23, 0.13, stones, occupied)
				if leaf.is_finite():
					occupied.append(leaf)
					_clover(b, _at(leaf, _plant_height(rill, leaf) - 0.004), phase + 1.7)
	_bells(b,rill,stones,occupied)
	if b.triangles == 0:
		return
	# One static draw, with no shadow pass for this fine surface detail.
	_paint = ShaderMaterial.new()
	_paint.shader = PAINT
	_paint.set_shader_parameter(&"season", _season)
	if b.triangles > BUDGET:
		push_error("Rain banklife exceeded its triangle budget")
	var draw := MeshInstance3D.new()
	draw.name = "CrestBotany"
	draw.mesh = b.finish()
	draw.material_override = _paint
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(draw)

func set_season(season: int) -> void:
	_season = clampi(season, 0, 3)
	if _paint != null:
		_paint.set_shader_parameter(&"season", _season)
