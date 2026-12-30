extends RefCounted
## Ground-following, collision-free miniature vegetation at the two moorings.
## Build once in route space. The boat, walk and camera remain owned by the lane.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const STREAM := preload("res://features/hollow/glen/land/stream_dressing.gd")
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const MOOR_Z := [-32.62, -35.98]
const LIMIT := Rect2(81.0, -36.3, 4.0, 5.3)

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

static func root_point(index: int) -> Vector3:
	var i := clampi(index, 0, 1)
	var z := float(MOOR_Z[i]) + (0.95 if i == 1 else -0.30)
	var side := float(LANE.SHORE_SIDE[i])
	var x := 84.78 if side > 0.0 else 81.18
	var p := Vector2(x, z)
	return Vector3(x, STREAM._ground_y(p), z)

static func _distance(p: Vector3, a: Vector3, b: Vector3) -> float:
	var d := b - a
	var t := clampf((p - a).dot(d) / maxf(d.length_squared(), 0.00001), 0.0, 1.0)
	return p.distance_to(a + d * t)

## Only the small near-bank corridor swept by the ferry camera. Used by the
## original scatterers after placement so the rest of their seed stays stable.
static func lens_near(p: Vector2, radius: float) -> bool:
	if p.x < 80.0 or p.x > 82.6 or p.y < -37.0 or p.y > -30.4:
		return false
	for i in 17:
		var view := LANE.camera_mark(float(i) / 16.0)
		var a := _xz(view.eye)
		var b := _xz(view.aim)
		var q := Geometry2D.get_closest_point_to_segment(p, a, b) if a != b else a
		if p.distance_to(q) < radius:
			return true
	return false

static func _clear(p: Vector2, radius: float, height: float, views: Array[Dictionary]) -> bool:
	if p.x - radius < LIMIT.position.x or p.x + radius > LIMIT.end.x or \
			p.y - radius < LIMIT.position.y or p.y + radius > LIMIT.end.y:
		return false
	for i in 2:
		var walk := LANE.approach(i)
		for j in walk.size() - 1:
			var a := _xz(walk[j])
			var b := _xz(walk[j + 1])
			var near := Geometry2D.get_closest_point_to_segment(p, a, b) if a != b else a
			if p.distance_to(near) < 0.43 + radius:
				return false
	for z: float in MAP.BRIDGE_Z:
		if absf(p.y - z) < 1.15 + radius:
			return false
	if p.y >= LANE.END_Z - LANE.HALF_LENGTH - radius and p.y <= LANE.START_Z + LANE.HALF_LENGTH + radius:
		if absf(p.x - MAP.stream_x(p.y)) < LANE.HALF_WIDTH + 0.20 * MAP.stream_width(p.y) + radius + 0.05:
			return false
	var at := Vector3(p.x, STREAM._ground_y(p) + height * 0.5, p.y)
	for view: Dictionary in views:
		if _distance(at, view.eye, view.aim) < radius + height * 0.5 + 0.12:
			return false
	return true

## A soft, uneven dome sampled on the actual bank at every vertex. Its edge
## disappears below the bank, including on the steep inner shore.
static func _pillow(out: SCULPT.Surface, p: Vector2, size: Vector2, h: float, phase: float) -> void:
	var last := -1
	for row in 6:
		var r := maxf(0.001, float(row) / 5.0)
		var start := out.count
		for j in 14:
			var a := TAU * float(j) / 14.0
			var lobes := 1.0 + 0.10 * sin(3.0 * a + phase) + 0.05 * cos(5.0 * a - phase)
			var q := p + Vector2(cos(a), sin(a)) * size * r * lobes
			var dome := pow(maxf(0.0, 1.0 - r * r), 0.72)
			var y := STREAM._ground_y(q) - 0.024 + h * dome
			out.vertex(Vector3(q.x, y, q.y), Vector2.ZERO)
		if last >= 0:
			for j in 14:
				var n := (j + 1) % 14
				out.quad(last + j, start + j, start + n, last + n)
		last = start

static func _fibre(out: SCULPT.Surface, at: Vector3, a: float, h: float, tint: Color) -> void:
	for j in 3:
		var ang := a + float(j) * 2.39996
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var w := Vector3.UP.cross(d) * h * 0.095
		var root := at + d * h * 0.08
		var mid := root + d * h * 0.23 + Vector3.UP * h * 0.58
		var tip := root + d * h * 0.56 + Vector3.UP * h
		var n := out.vertex(root - w, Vector2.ZERO, tint.darkened(0.35))
		out.vertex(root + w, Vector2.ZERO, tint.darkened(0.35))
		out.vertex(mid + w * 0.60, Vector2.ZERO, tint)
		out.vertex(mid - w * 0.60, Vector2.ZERO, tint)
		out.vertex(tip, Vector2.ZERO, tint.lightened(0.14))
		out.quad(n, n + 1, n + 2, n + 3)
		out.tri(n + 3, n + 2, n + 4)

static func _stone(out: SCULPT.Surface, p: Vector3, size: Vector3, tint: Color, phase: float) -> void:
	var last := -1
	for row in 6:
		var t := 0.005 + (PI - 0.01) * float(row) / 5.0
		var start := out.count
		for j in 10:
			var a := TAU * float(j) / 10.0
			var w := 1.0 + 0.12 * sin(3.0 * a + phase + t)
			var q := p + Vector3(cos(a) * sin(t) * size.x * w, cos(t) * size.y,
				sin(a) * sin(t) * size.z * w)
			out.vertex(q, Vector2.ZERO, tint.darkened(0.23 * float(row) / 5.0))
		if last >= 0:
			for j in 10:
				var n := (j + 1) % 10
				out.quad(last + j, last + n, start + n, start + j)
		last = start

## A rounded stone at the actual water contact. Its outer rings enter the
## bank, leaving a broad curved shoulder rather than a flat cutout.
static func _cobble(out: SCULPT.Surface, p: Vector2, size: Vector2, h: float, tint: Color, phase: float) -> void:
	var centre := maxf(STREAM._ground_y(p), MAP.water_y(p.y) - 0.015)
	var last := -1
	for row in 7:
		var r := maxf(0.001, float(row) / 6.0)
		var start := out.count
		for j in 16:
			var a := TAU * float(j) / 16.0
			var q := p + Vector2(cos(a), sin(a)) * size * r * (1.0 + 0.10 * sin(3.0 * a + phase))
			var ground := STREAM._ground_y(q)
			var top := centre + h * pow(maxf(0.0, 1.0 - r * r), 0.65)
			var y := lerpf(top, ground - 0.026, smoothstep(0.45, 1.0, r))
			out.vertex(Vector3(q.x, y, q.y), Vector2.ZERO, tint.darkened(0.18 * r))
		if last >= 0:
			for j in 16:
				var n := (j + 1) % 16
				out.quad(last + j, start + j, start + n, last + n)
		last = start

## Low, lobed lichen follows the slope instead of sitting on a flat disk.
static func _lichen(out: SCULPT.Surface, p: Vector2, r: float, phase: float) -> void:
	var pale := Color("b1b98b").srgb_to_linear()
	var shade := Color("849566").srgb_to_linear()
	for lobe in 5:
		var a := phase + TAU * float(lobe) / 5.0
		var center := p + Vector2(cos(a), sin(a)) * r * 0.47
		var middle := out.vertex(Vector3(center.x, STREAM._ground_y(center) + 0.009, center.y), Vector2.ZERO, pale)
		var start := out.count
		for j in 9:
			var angle := TAU * float(j) / 9.0
			var q := center + Vector2(cos(angle), sin(angle)) * r * (0.49 + 0.06 * sin(3.0 * angle + a))
			out.vertex(Vector3(q.x, STREAM._ground_y(q) + 0.002, q.y), Vector2.ZERO, shade)
		for j in 9:
			out.tri(middle, start + j, start + (j + 1) % 9)

static func _shade(out: SCULPT.Surface, p: Vector2, size: Vector2) -> void:
	var last := -1
	for row in 4:
		var r := maxf(0.001, float(row) / 3.0)
		var start := out.count
		for j in 12:
			var a := TAU * float(j) / 12.0
			var d := Vector2(cos(a), sin(a)) * r
			var q := p + d * size
			out.vertex(Vector3(q.x, STREAM._ground_y(q) + 0.008, q.y), d * 0.5 + Vector2.ONE * 0.5)
		if last >= 0:
			for j in 12:
				var n := (j + 1) % 12
				out.quad(last + j, last + n, start + n, start + j)
		last = start

## A small cup of pink petals with a warmer throat and two low leaves.
static func _flower(s: SCULPT, at: Vector3, turn: float) -> void:
	var green := Color("71853b").srgb_to_linear()
	var pink := Color("c7529b").srgb_to_linear()
	var tip := Color("eb8fc1").srgb_to_linear()
	var throat := Color("e6b463").srgb_to_linear()
	var head := at + Vector3(cos(turn) * 0.035, 0.17, sin(turn) * 0.035)
	s.tube(s.herbs, [at, at.lerp(head, 0.56) + Vector3.UP * 0.012, head],
		[0.006, 0.004, 0.003], green, 5, 3)
	for j in 2:
		var a := turn + float(j) * 2.8
		s.leaflet(at.lerp(head, 0.30 + 0.15 * float(j)),
			Vector3(cos(a), 0.24, sin(a)) * 0.060, 0.014, green)
	for j in 5:
		var a := turn + TAU * float(j) / 5.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var cross := Vector3.UP.cross(d)
		var last := -1
		for row in 5:
			var t := float(row) / 4.0
			var width := 0.014 * maxf(0.02, sin(PI * t))
			var center := head + d * (0.004 + 0.030 * t) + Vector3.UP * (0.014 * t * t)
			var start := s.herbs.count
			for col in 3:
				var u := float(col) - 1.0
				s.herbs.vertex(center + cross * width * u - Vector3.UP * absf(u) * width * 0.24,
					Vector2.ZERO, pink.lerp(tip, t * 0.68))
			if last >= 0:
				for col in 2:
					s.herbs.quad(last + col, start + col, start + col + 1, last + col + 1)
			last = start
	_stone(s.herbs, head + Vector3.UP * 0.006, Vector3(0.007, 0.006, 0.007), throat, turn)

static func _tip(index: int) -> Vector3:
	var side := float(LANE.SHORE_SIDE[index])
	var z := float(MOOR_Z[index])
	return Vector3(MAP.stream_x(z) + side * (MAP.stream_width(z) + 0.08), MAP.water_y(z) + 0.035, z)

static func _near_tie(p: Vector2, radius: float) -> bool:
	for i in 2:
		var a := _xz(root_point(i))
		var b := _xz(_tip(i))
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(q) < radius + 0.17:
			return true
	return false

## The raised cushions and the reeds use the same profile. Sampling that
## profile keeps the cord visible along the steep, irregular bank.
static func _hero_site(index: int, n: int) -> Dictionary:
	var a := _xz(root_point(index))
	var b := _xz(_tip(index))
	var t: float = [0.10, 0.40, 0.70, 0.88][n]
	var p := a.lerp(b, t)
	p.y += 0.045 * sin(PI * t)
	var size := Vector2(0.15, 0.22) * (1.0 - 0.29 * t)
	return {"p": p, "size": size, "h": 0.14 - 0.045 * t, "phase": float(index * 7 + n) * 1.71}

static func _hero_y(p: Vector2, index: int) -> float:
	var y := STREAM._ground_y(p)
	for n in 4:
		var site := _hero_site(index, n)
		var center: Vector2 = site.p
		var size: Vector2 = site.size
		var d := (p - center) / size
		var a := atan2(d.y, d.x)
		var lobes := 1.0 + 0.10 * sin(3.0 * a + float(site.phase)) + 0.05 * cos(5.0 * a - float(site.phase))
		var r := d.length() / lobes
		if r < 1.0:
			y = maxf(y, STREAM._ground_y(p) - 0.024 + float(site.h) * pow(1.0 - r * r, 0.72))
	return y

static func _reed_at(index: int, t: float, offset: float = 0.0) -> Vector3:
	var q := _xz(root_point(index)).lerp(_xz(_tip(index)), t)
	q.y += 0.045 * sin(PI * t) + offset
	var y := maxf(_hero_y(q, index) + 0.037, MAP.water_y(q.y) + 0.035)
	return Vector3(q.x, y, q.y)

## The actual binding centre, also used by the close inspection view.
static func tie_point(index: int) -> Vector3:
	var mid := Vector3.ZERO
	for j in 4:
		mid += _reed_at(clampi(index, 0, 1), 0.40, (float(j) - 1.5) * (0.022 + 0.012 * 0.40))
	return mid * 0.25

static func _hero(moss: SCULPT.Surface, fibres: SCULPT.Surface, shade: SCULPT.Surface, index: int) -> void:
	var tint := Color("a3b34e").srgb_to_linear()
	for n in 4:
		var site := _hero_site(index, n)
		var p: Vector2 = site.p
		var size: Vector2 = site.size
		var h: float = site.h
		_pillow(moss, p, size, h, float(site.phase))
		_shade(shade, p, size * 1.12)
		for j in 32:
			var a := float(j) * 2.39996 + float(site.phase)
			var r := sqrt((float(j) + 0.5) / 32.0) * 0.72
			var q := p + Vector2(cos(a), sin(a)) * size * r
			_fibre(fibres, Vector3(q.x, _hero_y(q, index) - 0.006, q.y), a, 0.018 + 0.006 * sin(a), tint)

## Four slender reeds lie over the raised moss. The ribbon follows their axis.
static func _tie(s: SCULPT, index: int) -> void:
	var side := float(LANE.SHORE_SIDE[index])
	var straw := Color("d4af58").srgb_to_linear()
	var dark := Color("856539").srgb_to_linear()
	for j in 4:
		var line: Array = []
		var radii: Array = []
		for k in 13:
			var t := float(k) / 12.0
			var q := _reed_at(index, t, (float(j) - 1.5) * (0.022 + 0.012 * t))
			if k == 0 or k == 12:
				q.y -= 0.020
			line.append(q)
			radii.append(lerpf(0.015, 0.010, t))
		s.tube(s.herbs, line, radii, straw.lerp(dark, float(j) * 0.19), 10, 3, 0.028)
	var mid := tie_point(index)
	var axis := (_reed_at(index, 0.42) - _reed_at(index, 0.38)).normalized()
	var u := axis.cross(Vector3.UP).normalized()
	var v := u.cross(axis).normalized()
	var ru := 0.014
	var rv := 0.014
	for j in 4:
		var q := _reed_at(index, 0.40, (float(j) - 1.5) * (0.022 + 0.012 * 0.40)) - mid
		ru = maxf(ru, absf(q.dot(u)) + 0.013)
		rv = maxf(rv, absf(q.dot(v)) + 0.013)
	var ribbon := Color("f58179").srgb_to_linear()
	var last := -1
	for j in 49:
		var t := float(j) / 48.0
		var a := TAU * 2.20 * t
		var q := mid + axis * lerpf(-0.045, 0.045, t) + u * cos(a) * ru + v * sin(a) * rv
		var start := s.herbs.vertex(q - axis * 0.015, Vector2.ZERO, ribbon.darkened(0.15))
		s.herbs.vertex(q + axis * 0.015, Vector2.ZERO, ribbon.lightened(0.08))
		if last >= 0:
			s.herbs.quad(last, last + 1, start + 1, start)
		last = start
	# A small crossed knot on top of the wrap, with two short bent ends.
	var knot := mid + v * (rv + 0.006)
	for hand: float in [-1.0, 1.0]:
		var loop: Array = []
		var widths: Array = []
		for j in 9:
			var a := TAU * float(j) / 8.0
			loop.append(knot + u * hand * (0.013 - 0.013 * cos(a)) + axis * sin(a) * 0.014 + v * sin(a) * 0.006)
			widths.append(0.0055)
		s.tube(s.herbs, loop, widths, ribbon.lightened(0.05), 5, 1)
	# Two short, soft ends lie back against the moss.
	for sign_value: float in [-1.0, 1.0]:
		var previous := -1
		var cross := Vector3(-sign_value * 0.11, 0.0, side * 0.075).normalized()
		for j in 7:
			var t := float(j) / 6.0
			var q := knot + Vector3(side * 0.075 * t, 0.0, sign_value * 0.11 * t)
			var rest := maxf(_hero_y(_xz(q), index) + 0.022, MAP.water_y(q.z) + 0.025)
			q.y = lerpf(knot.y, rest, smoothstep(0.0, 1.0, t)) + 0.008 * sin(PI * t)
			var start := s.herbs.vertex(q - cross * 0.009 * (1.0 - 0.55 * t), Vector2.ZERO, ribbon)
			s.herbs.vertex(q + cross * 0.009 * (1.0 - 0.55 * t), Vector2.ZERO, ribbon.lightened(0.08))
			if previous >= 0:
				s.herbs.quad(previous, previous + 1, start + 1, start)
			previous = start

## All surfaces are supplied by the caller so they can share its materials.
static func build(s: SCULPT, moss: SCULPT.Surface, fibres: SCULPT.Surface, shade: SCULPT.Surface) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 741903
	var views: Array[Dictionary] = []
	for i in 17:
		views.append(LANE.camera_mark(float(i) / 16.0))
	var greens := [Color("849c43").srgb_to_linear(), Color("a1ae52").srgb_to_linear(), Color("69843a").srgb_to_linear()]
	var stones := [Color("82766a").srgb_to_linear(), Color("80634a").srgb_to_linear(), Color("b18b85").srgb_to_linear()]
	for index in 2:
		var side := float(LANE.SHORE_SIDE[index])
		var z0 := float(MOOR_Z[index])
		_hero(moss, fibres, shade, index)
		_tie(s, index)
		for k in 4:
			var qz: float = z0 + [-0.27, -0.13, 0.18, 0.34][k]
			var p := Vector2(STREAM._edge_x(qz, side) + side * 0.075, qz)
			var size := Vector2(0.12 + 0.025 * float(k % 2), 0.15 + 0.025 * float(k % 3))
			if _clear(p, maxf(size.x, size.y) * 1.10, 0.13, views):
				_cobble(s.herbs, p, size, 0.09 + 0.018 * float(k % 2), stones[k % 3], float(k) * 1.8)
				_shade(shade, p, size * 1.10)
		# Several staggered islands leave an open, worn centre at the stance.
		for k in 50:
			var z := z0 + rng.randf_range(-1.00, 1.20)
			var x := rng.randf_range(84.43, 84.92) if side > 0.0 else rng.randf_range(81.10, 82.20)
			var p := Vector2(x, z)
			var size := Vector2(rng.randf_range(0.07, 0.14), rng.randf_range(0.12, 0.27))
			var radius := maxf(size.x, size.y) * 1.16
			if not _clear(p, radius, 0.08, views) or _near_tie(p, radius):
				continue
			var h := rng.randf_range(0.055, 0.095)
			_pillow(moss, p, size, h, rng.randf() * TAU)
			for j in 19:
				var a := rng.randf() * TAU
				var r := sqrt(rng.randf()) * 0.70
				var q := p + Vector2(cos(a), sin(a)) * size * r
				var y := STREAM._ground_y(q) - 0.024 + h * pow(1.0 - r * r, 0.72) - 0.008
				_fibre(fibres, Vector3(q.x, y, q.y), a, rng.randf_range(0.012, 0.027), greens[j % 3])
			if k % 3 == 0:
				_shade(shade, p, size * 1.12)
		# Small stones and pale lichen flecks sit on the ground between cushions.
		for k in 32:
			var z := z0 + rng.randf_range(-0.85, 1.12)
			var x := rng.randf_range(84.46, 84.88) if side > 0.0 else rng.randf_range(81.13, 82.13)
			var p := Vector2(x, z)
			var r := rng.randf_range(0.022, 0.055)
			if not _clear(p, r * 1.2, r, views) or _near_tie(p, r * 1.2):
				continue
			var at := Vector3(x, STREAM._ground_y(p) + 0.003, z)
			_stone(s.herbs, at, Vector3(r, r * 0.54, r * 0.78), stones[k % 3], rng.randf() * TAU)
			if k % 4 == 0:
				_stone(s.herbs, at + Vector3.UP * r * 0.49, Vector3(r * 0.43, r * 0.09, r * 0.32),
					Color("bac18a").srgb_to_linear(), rng.randf() * TAU)
			if k % 5 == 0:
				_lichen(s.herbs, p, r * 0.86, rng.randf() * TAU)
		for k in 5:
			var z: float = z0 + [-0.74, -0.46, 0.36, 0.67, 0.96][k]
			var x := 84.72 if side > 0.0 else 81.42 + 0.11 * float(k % 2)
			var p := Vector2(x, z)
			if not _clear(p, 0.25, 0.23, views) or _near_tie(p, 0.25):
				continue
			var at := Vector3(x, STREAM._ground_y(p) - 0.015, z)
			if k == 1 or k == 4:
				_flower(s, at, float(k) * 2.4)
			else:
				s.fern(at, 0.17 + 0.015 * float(k), float(k) * 2.4, greens[k % 3])
