extends Node3D
## Quiet, ground-following clues around the three wild dye plants.
## The plants, picking, navigation and progression are owned by the caller.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const PAINT := preload("res://features/hollow/glen/land/dye_path.gdshader")
const CONTACT := preload("res://features/hollow/glen/contact.gdshader")
const KINDS := ["bilberry", "marigold", "lilac"]
const GRASS_LOW := Color("657b34")
const GRASS_HIGH := Color("a0a64b")
const BERRY := Color("485a9e")
const GOLD := Color("d88b39")
const VIOLET := Color("b898cd")
const TILES := MAP.X_TILES

var _built := false
var _samples := {}
var _sites := {}

static func _rand(seed: float) -> float:
	return fposmod(sin(seed * 12.9898 + 7.31) * 43758.5453, 1.0)

## The nearest centre line of the visible dirt trails in route coordinates.
static func nearest_dirt(p: Vector2) -> Vector2:
	var nearest := Vector2.ZERO
	var best := INF
	for path: Array in [MAP.WEST, MAP.NORTH, MAP.EAST_N, MAP.EAST_0, MAP.EAST_S, MAP.VIEW_W, MAP.VIEW_E]:
		var q := MAP.nearest(p, path)
		var d := p.distance_squared_to(q)
		if d < best:
			best = d
			nearest = q
	return nearest

func _corner(p: Vector2) -> float:
	if not _samples.has(p):
		_samples[p] = MAP.turf_height(p)
	return _samples[p]

## Match the same active ground triangles as WoodlandClearing._terrain_tile.
func _ground(p: Vector2) -> float:
	var tile := 0
	while tile < TILES.size() - 2 and p.x >= float(TILES[tile + 1]):
		tile += 1
	var lo := float(TILES[tile])
	var hi := float(TILES[tile + 1])
	var z0 := float(MAP.Z_TILES[1])
	var z1 := float(MAP.Z_TILES[2])
	var nx := ceili((hi - lo) / MAP.TURF_STEP)
	var nz := ceili((z1 - z0) / MAP.TURF_STEP)
	var g := Vector2((p.x - lo) * nx / (hi - lo), (p.y - z0) * nz / (z1 - z0))
	var ix := clampi(floori(g.x), 0, nx - 1)
	var iz := clampi(floori(g.y), 0, nz - 1)
	var t := g - Vector2(ix, iz)
	var a := Vector2(lerpf(lo, hi, float(ix) / nx), lerpf(z0, z1, float(iz) / nz))
	var b := Vector2(lerpf(lo, hi, float(ix + 1) / nx), a.y)
	var d := Vector2(a.x, lerpf(z0, z1, float(iz + 1) / nz))
	var c := Vector2(b.x, d.y)
	if t.x + t.y <= 1.0:
		return _corner(a) * (1.0 - t.x - t.y) + _corner(b) * t.x + _corner(d) * t.y
	return _corner(c) * (t.x + t.y - 1.0) + _corner(d) * (1.0 - t.x) + _corner(b) * (1.0 - t.y)

func _at(p: Vector2, height: float) -> Vector3:
	return Vector3(p.x, _ground(p) + height, p.y)

static func _tint(colour: Color, tissue: float) -> Color:
	var c := colour.srgb_to_linear()
	return Color(c.r, c.g, c.b, tissue)

func _mesh(surface: SCULPT.Surface, material: Material, label: String) -> void:
	if surface.count == 0:
		return
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = surface.finish(material)
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)

## The positions are plant roots keyed by kind. Setup is idempotent and does
## not add anything for invalid or missing positions.
func setup(positions: Dictionary) -> void:
	if _built:
		return
	var growth := SCULPT.Surface.new()
	var litter := SCULPT.Surface.new()
	var shade := SCULPT.Surface.new()
	for kind: String in KINDS:
		var value: Variant = positions.get(kind)
		if not value is Vector2:
			continue
		var p: Vector2 = value
		if not p.is_finite() or p.x < 66.5 or p.x > 109.0 or p.y < -47.0 or p.y > -26.0:
			continue
		_sites[kind] = p
		_site(growth, litter, shade, kind, p)
	if _sites.is_empty():
		return
	_built = true
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	var contact := ShaderMaterial.new()
	contact.shader = CONTACT
	contact.set_shader_parameter("resin", Color(0.16, 0.12, 0.055, 0.32))
	_mesh(growth, paint, "BentMargins")
	_mesh(litter, paint, "ShedFruitAndPetals")
	_mesh(shade, contact, "SoftContacts")
	_samples.clear()

func _site(growth: SCULPT.Surface, litter: SCULPT.Surface, shade: SCULPT.Surface,
		kind: String, p: Vector2) -> void:
	var index := KINDS.find(kind)
	var seed := 14.2 + float(index) * 23.7
	var q := nearest_dirt(p)
	var forward := (p - q).normalized()
	if forward.length_squared() < 0.1:
		forward = Vector2.RIGHT
	var side := Vector2(-forward.y, forward.x)
	# A broken, open crescent leaves the plant visible from the path.
	_contact(shade, p + forward * 0.06, forward, Vector2(0.24, 0.15), seed)
	_contact(shade, p + side * 0.17 + forward * 0.09, forward, Vector2(0.15, 0.12), seed + 2.0)
	for j in 5:
		var a := -1.44 + float(j) * 0.71 + 0.18 * sin(seed + float(j))
		var at := p + forward * (0.12 + 0.24 * cos(a)) + side * sin(a) * 0.42
		_clump(growth, at, forward, seed + float(j) * 2.9, 3 + (j % 2))
		if j == 1 or j == 4:
			_contact(shade, at, forward, Vector2(0.12, 0.09), seed + float(j))
	# Approach the root from one side of the nearest path, with gaps between
	# the smaller grass groups and the pieces that have fallen from the plant.
	var start := q + side * (0.70 if index % 2 == 0 else -0.70)
	for j in 3:
		var t: float = [0.33, 0.61, 0.81][j]
		var at := start.lerp(p, t) + side * sin(PI * t) * (0.12 if index % 2 == 0 else -0.12)
		var flank := side * (0.12 if j % 2 == 0 else -0.12)
		if (at + flank).distance_to(nearest_dirt(at + flank)) > 0.55:
			_clump(growth, at + flank, forward, seed + 17.0 + float(j) * 4.1, 2 + (j % 2))
	for j in 7:
		# Most fragments collect near the plant; only two reach the path edge.
		var t := 0.38 + 0.59 * pow(_rand(seed + float(j) * 3.1), 0.58)
		var at := start.lerp(p, t) + side * (0.11 + 0.16 * _rand(seed + float(j) * 5.2)) * (1.0 if j % 2 == 0 else -1.0)
		if kind == "bilberry" and j != 4:
			_berry(litter, at, 0.014 + 0.006 * _rand(seed + float(j)), seed + float(j))
		else:
			var colour: Color = BERRY if kind == "bilberry" else (GOLD if kind == "marigold" else VIOLET)
			_petal(litter, at, TAU * _rand(seed + float(j) * 1.7), colour, seed + float(j))

## Small tapered ribbons with a folded midrib and a low, leaning tip.
func _clump(out: SCULPT.Surface, p: Vector2, toward: Vector2, seed: float, count: int) -> void:
	for j in count:
		var n := seed + float(j) * 2.39996
		var a := TAU * _rand(n)
		var outward := Vector2(cos(a), sin(a))
		var d := (outward * 0.72 - toward * 0.28).normalized()
		var side := Vector2(-d.y, d.x)
		var root := p + outward * (0.012 + 0.018 * _rand(n + 2.0))
		var at := _at(root, -0.008)
		var height := 0.067 + 0.067 * _rand(n + 3.0)
		var reach := 0.036 + 0.056 * _rand(n + 4.0)
		var width := 0.005 + 0.003 * _rand(n + 5.0)
		var col := GRASS_LOW.lerp(GRASS_HIGH, 0.20 + 0.55 * _rand(n + 6.0))
		var last := -1
		for k in 4:
			var t := float(k) / 3.0
			var mid := at + Vector3(d.x, 0, d.y) * reach * t * t + Vector3.UP * height * sin(t * PI * 0.64)
			var w := width * (0.015 + pow(1.0 - t, 0.72))
			var lateral := Vector3(side.x, 0, side.y) * w
			var start := out.count
			var tone := col.darkened(0.31 * (1.0 - t))
			out.vertex(mid - lateral, Vector2(-1, t), _tint(tone, 1.0))
			out.vertex(mid + Vector3.UP * w * 0.28, Vector2(0, t), _tint(tone.lightened(0.08), 1.0))
			out.vertex(mid + lateral, Vector2(1, t), _tint(tone, 1.0))
			if last >= 0:
				out.quad(last, start, start + 1, last + 1)
				out.quad(last + 1, start + 1, start + 2, last + 2)
			last = start

## A shallow, asymmetric contact patch fades before its outer edge.
func _contact(out: SCULPT.Surface, p: Vector2, forward: Vector2, size: Vector2, seed: float) -> void:
	var side := Vector2(-forward.y, forward.x)
	var centre := out.vertex(_at(p, 0.004), Vector2(0.5, 0.5))
	var start := out.count
	for j in 12:
		var a := TAU * float(j) / 12.0
		var r := 1.0 + 0.14 * sin(a * 3.0 + seed)
		var q := p + forward * cos(a) * size.x * r + side * sin(a) * size.y * r
		out.vertex(_at(q, 0.004), Vector2(0.5 + cos(a) * 0.5, 0.5 + sin(a) * 0.5))
	for j in 12:
		out.tri(centre, start + j, start + (j + 1) % 12)

func _berry(out: SCULPT.Surface, p: Vector2, radius: float, seed: float) -> void:
	var at := _at(p, radius * 0.70)
	var last := -1
	for i in 5:
		var phi := 0.009 + (PI - 0.018) * float(i) / 4.0
		var start := out.count
		for j in 8:
			var a := TAU * float(j) / 8.0
			var v := at + Vector3(cos(a) * sin(phi), cos(phi) * 0.79, sin(a) * sin(phi)) * radius
			var col := BERRY.lerp(Color("8391b6"), 0.17 + 0.20 * maxf(0.0, cos(phi)) + 0.03 * sin(a + seed))
			out.vertex(v, Vector2(float(j) / 8.0, float(i) / 4.0), _tint(col, 0.25))
		if last >= 0:
			for j in 8:
				var k := (j + 1) % 8
				out.quad(last + j, last + k, start + k, start + j)
		last = start
	var top := at + Vector3.UP * radius * 0.80
	var c := out.vertex(top, Vector2.ZERO, _tint(Color("39436d"), 0.25))
	for j in 5:
		var a := seed + TAU * float(j) / 5.0
		out.vertex(top + Vector3(cos(a), 0.05, sin(a)) * radius * 0.42, Vector2.ZERO,
			_tint(Color("596695"), 0.25))
	for j in 5:
		out.tri(c, c + 1 + j, c + 1 + (j + 1) % 5)

func _petal(out: SCULPT.Surface, p: Vector2, a: float, colour: Color, seed: float) -> void:
	var d := Vector2(cos(a), sin(a))
	var side := Vector2(-d.y, d.x)
	var length := 0.027 + 0.024 * _rand(seed + 4.0)
	var width := 0.010 + 0.008 * _rand(seed + 5.0)
	var last := -1
	for j in 4:
		var t := float(j) / 3.0
		var mid := p + d * (t - 0.5) * length
		var w := width * (0.04 + sin(PI * t) * 0.5)
		var start := out.count
		for k in [-1.0, 0.0, 1.0]:
			var q := mid + side * float(k) * w
			var y := 0.004 + 0.005 * sin(PI * t) * (1.0 - absf(float(k)) * 0.60)
			out.vertex(_at(q, y), Vector2(float(k), t), _tint(colour.lightened(0.12 * t), 0.55))
		if last >= 0:
			out.quad(last, start, start + 1, last + 1)
			out.quad(last + 1, start + 1, start + 2, last + 2)
		last = start
