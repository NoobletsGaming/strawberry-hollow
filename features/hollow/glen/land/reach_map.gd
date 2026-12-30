extends RefCounted
## Route-local measurements for Clover Reach. No scene or save state lives here.

const RAIN := preload("res://features/hollow/glen/rain/shape.gd")
const WORK := preload("res://features/hollow/glen/land/work_shape.gd")
const NURSERY := preload("res://features/hollow/glen/land/nursery_shape.gd")
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
# Shared by the terrain builder and decorations which rest on its triangles.
const X_TILES := [65.4, 72.0, 80.0, 87.0, 94.0, 101.0, 110.0, 118.0]
const Z_TILES := [-70.0, -48.0, -25.0, -6.0]
const TURF_STEP := 0.42
const FORWARD := Vector2(0.70710678, 0.70710678)
const LIP := Vector2(65.93, -35.97)
const ENTRY := Vector2(65.50, -36.40)
const WEST := [Vector2(65.50, -36.40), Vector2(67.50, -35.40), Vector2(70.0, -35.30),
	Vector2(74.8, -36.70), Vector2(78.8, -37.20)]
const NORTH := [Vector2(74.8, -36.70), Vector2(75.5, -33.0), Vector2(78.0, -30.0)]
const EAST_N := [Vector2(87.3, -37.20), Vector2(88.0, -30.0), Vector2(90.5, -33.0)]
const EAST_0 := [Vector2(87.3, -37.20), Vector2(88.7, -34.8), Vector2(90.5, -33.0)]
const EAST_S := [Vector2(87.3, -37.20), Vector2(88.4, -40.3), Vector2(91.5, -43.0)]
const VIEW_W := [Vector2(78.8, -37.20), Vector2(78.7, -40.7)]
const VIEW_E := [Vector2(88.0, -30.0), Vector2(87.4, -32.4)]
const PLOTS := [Vector2(90.5, -33.0), Vector2(91.5, -43.0)]
const PLOT_HEIGHTS := [8.22, 8.18]
const VIEWS := [Vector2(78.7, -40.7), Vector2(87.4, -32.4)]
const BRIDGE_Z := [-37.2, -29.6]
const BRIDGE_HALF := [0.58, 0.49]
## Physical guard lines sit outside the board. The walking capsule has a
## 0.34 m radius, so the centre comes within 5 cm of either visible edge.
const RAIL_GAP := 0.29

const OLD_TREES := [Vector2(68.0, -38.0), Vector2(68.8, -32.2)]
const TREES := [Vector2(72.8, -45.5), Vector2(76.3, -27.0), Vector2(88.0, -46.4),
	Vector2(96.0, -28.4), Vector2(97.0, -45.8), Vector2(103.0, -37.2),
	Vector2(104.0, -52.0), Vector2(104.0, -22.0)]
const Z_MIN := -47.2
const Z_MAX := -25.8

## Rainwater Hollow joins the old Reach at x = 97.5. The two worn routes
## skirt the old maple. The outer walk circles the work without crossing it.
const RAIN_JOIN_X := 97.5
const RAIN_X_MAX := 112.7
const RAIN_Z_MIN := -47.0
const RAIN_Z_MAX := -27.0
const RAIN_SOIL := 8.182
const RAIN_TREE := Vector2(103.0, -37.2)
const RAIN_NORTH := [Vector2(97.1, -33.4), Vector2(99.4, -33.0),
	Vector2(102.8, -33.1), Vector2(105.6, -34.0)]
const RAIN_SOUTH := [Vector2(97.1, -41.4), Vector2(100.0, -41.6),
	Vector2(103.0, -41.4), Vector2(105.46, -40.2)]
# The small bend is worn into the existing eastern floor. It does not
# move a tree or affect either edge of the walkable region.
const MAPLE_SPUR := [Vector2(97.1,-41.4),Vector2(96.71,-40.53),
	Vector2(96.14,-39.34),Vector2(96.0,-38.50)]
const RAIN_BYPASS := [Vector2(102.8, -33.1), Vector2(106.1, -30.4),
	Vector2(111.15, -30.4), Vector2(111.15, -43.2),
	Vector2(106.1, -43.2), Vector2(103.0, -41.4)]
const RAIN_VIEWS := [Vector2(105.7, -34.0), Vector2(105.46, -40.2)]

static func shore_breaks() -> Array[float]:
	return [Z_MIN, float(BRIDGE_Z[0]) - float(BRIDGE_HALF[0]) - RAIL_GAP,
		float(BRIDGE_Z[0]) + float(BRIDGE_HALF[0]) + RAIL_GAP,
		float(BRIDGE_Z[1]) - float(BRIDGE_HALF[1]) - RAIL_GAP,
		float(BRIDGE_Z[1]) + float(BRIDGE_HALF[1]) + RAIL_GAP, Z_MAX]

static func rail(z: float) -> PackedVector2Array:
	var mid := stream_x(z)
	var span := stream_width(z) + 0.48
	return PackedVector2Array([Vector2(mid - span,z), Vector2(mid + span,z)])

static func stream_x(z: float) -> float:
	return 83.0 + 0.55 * sin((z + 38.0) * 0.33)

static func stream_width(z: float) -> float:
	return 0.82 + 0.08 * sin(z * 1.2) + 0.06 * cos(z * 0.54)

static func water_y(z: float) -> float:
	return 7.65 - 0.012 * (z + 48.0)

## The soil matches the existing hill at x=80, then falls into a shallow stream.
static func terrain(p: Vector2) -> float:
	var base := GROUND.render_height(p.x, p.y)
	if p.x >= 80.0:
		var blend := smoothstep(80.15, 84.0, p.x)
		base += blend * (0.15 * sin(p.x * 0.68) * cos(p.y * 0.51) + 0.09 * cos(p.y * 0.83 + p.x * 0.23))
		var across := absf(p.x - stream_x(p.y))
		var width := stream_width(p.y)
		var cut := 1.0 - smoothstep(width * 0.72, width + 1.0, across)
		cut *= smoothstep(80.0, 80.4, p.x)
		base = lerpf(base, water_y(p.y) - 0.25 - 0.035 * cos(p.y * 2.2), cut)
		for i in PLOTS.size():
			var q: Vector2 = (p - Vector2(PLOTS[i])) / Vector2(1.55, 1.40)
			var flatten := 1.0 - smoothstep(0.82, 1.48, q.length())
			base = lerpf(base, float(PLOT_HEIGHTS[i]), flatten)
		# The work area is gently levelled. The blend ends before the maple,
		# the outer walk, and the wooded boundary.
		var rain := smoothstep(103.7, 105.5, p.x) * (1.0 - smoothstep(110.5, 112.4, p.x))
		rain *= smoothstep(-43.8, -42.0, p.y) * (1.0 - smoothstep(-32.0, -30.2, p.y))
		base = lerpf(base, RAIN_SOIL, rain)
	return base

## Matches the existing fern lookout through its short overlap at the lip.
static func floor_y(p: Vector2) -> float:
	var y := maxf(2.20, terrain(p) + 0.018)
	var lift := 0.78 * smoothstep(60.3, 64.0, p.x) * (1.0 - smoothstep(65.4, 67.1, p.x)) * \
		smoothstep(-38.65, -37.25, p.y) * (1.0 - smoothstep(-36.0, -34.4, p.y))
	return y + lift

static func nearest(p: Vector2, path: Array) -> Vector2:
	var best: Vector2 = path[0]
	var distance := p.distance_squared_to(best)
	for i in path.size() - 1:
		var a: Vector2 = path[i]
		var d: Vector2 = path[i + 1] - a
		var q := a + d * clampf((p - a).dot(d) / d.length_squared(), 0.0, 1.0)
		var next := p.distance_squared_to(q)
		if next < distance:
			distance = next
			best = q
	return best

static func trail_distance(p: Vector2) -> float:
	var d := INF
	for path: Array in [WEST, NORTH, EAST_N, EAST_0, EAST_S, VIEW_W, VIEW_E]:
		d = minf(d, p.distance_to(nearest(p, path)))
	if p.x>94.45 and p.x<98.79 and p.y>-43.06 and p.y< -36.75:
		d = minf(d,.18+.99*p.distance_to(nearest(p,MAPLE_SPUR)))
	if p.x >= 96.0 and p.y >= RAIN_Z_MIN - 2.0 and p.y <= RAIN_Z_MAX + 2.0:
		for path: Array in [RAIN_NORTH, RAIN_SOUTH, RAIN_BYPASS]:
			d = minf(d, p.distance_to(nearest(p, path)))
	for i in BRIDGE_Z.size():
		var z := float(BRIDGE_Z[i])
		var x := stream_x(z)
		var q := Vector2(clampf(p.x, x - 2.2, x + 2.2), z)
		d = minf(d, p.distance_to(q))
		var west: Vector2 = WEST[-1] if i == 0 else NORTH[-1]
		var east: Vector2 = EAST_N[0] if i == 0 else EAST_N[1]
		d = minf(d, _segment_distance(p, west, Vector2(x - 2.2, z)))
		d = minf(d, _segment_distance(p, Vector2(x + 2.2, z), east))
	return d

## Mesh, fresh soil, prints and grounded props use one terrain definition.
## Only the original two-root entrance needs a feathered blend into the hill.
static func turf_height(p: Vector2, trail := -1.0) -> float:
	if p.x >= 80.0:
		return terrain(p)+.025
	if p.x >= 69.7:
		return floor_y(p)+.007*smoothstep(78.6,80.0,p.x)
	var path := 1.0-smoothstep(.57,1.22,trail_distance(p) if trail < 0 else trail)
	var reveal := maxf(path*smoothstep(65.45,66.6,p.x),smoothstep(67.2,69.7,p.x))
	return lerpf(terrain(p)-.09,floor_y(p),reveal)

static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var d := b - a
	return p.distance_to(a + d * clampf((p - a).dot(d) / d.length_squared(), 0.0, 1.0))

## Existing giant petioles and root tips should not occupy the new trail.
static func clear_plant(p: Vector2) -> bool:
	return p.x >= 65.4 and p.x <= 80.0 and trail_distance(p) < 1.35

## Called on the centre of each existing fern lip segment.
static func opens_bank_edge(p: Vector2) -> bool:
	var d := p - Vector2(65.0, -36.9)
	var side := Vector2(-FORWARD.y, FORWARD.x)
	var along := d.dot(FORWARD)
	return along > 0.91 and along < 1.70 and absf(d.dot(side)) < 0.79

static func entry() -> Vector3:
	return Vector3(ENTRY.x, floor_y(ENTRY) + 0.04, ENTRY.y)

static func bridge_ends(i: int) -> PackedVector3Array:
	var z := float(BRIDGE_Z[clampi(i, 0, 1)])
	var x := stream_x(z)
	var a := Vector2(x - 2.2, z)
	var b := Vector2(x + 2.2, z)
	return PackedVector3Array([Vector3(a.x, floor_y(a) + 0.025, a.y),
		Vector3(b.x, floor_y(b) + 0.025, b.y)])

static func bridge_y(p: Vector2, i: int) -> float:
	var ends := bridge_ends(i)
	var t := clampf((p.x - ends[0].x) / (ends[1].x - ends[0].x), 0.0, 1.0)
	return lerpf(ends[0].y, ends[1].y, t) - 0.045 * sin(t * PI)

static func _bridge_contains(p: Vector2, i: int) -> bool:
	var z := float(BRIDGE_Z[i])
	return absf(p.x - stream_x(z)) <= 2.2 and absf(p.y - z) <= float(BRIDGE_HALF[i])

static func _seam_contains(p: Vector2) -> bool:
	return p.x >= ENTRY.x - 0.04 and p.x <= 69.15 and p.distance_to(nearest(p, WEST)) <= 0.90

static func _west(p: Vector2) -> bool:
	if p.x < 68.8 or p.y < Z_MIN or p.y > Z_MAX or p.x > stream_x(p.y) - stream_width(p.y) - 0.48:
		return false
	for tree: Vector2 in OLD_TREES:
		if p.distance_to(tree) < 2.10:
			return false
	return _tree_clear(p)

static func _east(p: Vector2) -> bool:
	var within := p.x <= RAIN_JOIN_X or (p.x <= RAIN_X_MAX and p.y >= RAIN_Z_MIN and p.y <= RAIN_Z_MAX)
	return within and p.y >= Z_MIN and p.y <= Z_MAX and \
		p.x >= stream_x(p.y) + stream_width(p.y) + 0.48 and _tree_clear(p) and \
		WORK.gap(p) >= WORK.BODY-.008 and NURSERY.gap(p, PLOTS[0]) >= NURSERY.BODY-.008 \
		and RAIN.gap(p) >= RAIN.BODY-.008

static func _tree_clear(p: Vector2) -> bool:
	for tree: Vector2 in TREES:
		if p.distance_to(tree) < 1.85:
			return false
	return true

static func contains(p: Vector3, lip: bool, material: bool, living: bool) -> bool:
	if not lip or not p.is_finite():
		return false
	var q := Vector2(p.x, p.z)
	return _seam_contains(q) or _west(q) or _east(q) or \
		(material and _bridge_contains(q, 0)) or (living and _bridge_contains(q, 1))

static func position_on(p: Vector2, material := true, living := true) -> Vector3:
	for i in 2:
		if (material if i == 0 else living) and _bridge_contains(p, i):
			return Vector3(p.x, bridge_y(p, i) + 0.04, p.y)
	return Vector3(p.x, floor_y(p) + 0.04, p.y)

static func safe_point(p: Vector3, lip: bool, material: bool, living: bool) -> Vector3:
	if not lip or not p.is_finite():
		return entry()
	var q := Vector2(p.x, p.z)
	if q.x > 105.0 and RAIN.gap(q) < RAIN.BODY+.005:
		return position_on(RAIN.nudge(q),material,living)
	if q.x > 88.0 and WORK.gap(q) < WORK.BODY+.005:
		return position_on(WORK.nudge(q),material,living)
	if q.x > 88.0 and NURSERY.gap(q, PLOTS[0]) < NURSERY.BODY+.005:
		return position_on(NURSERY.nudge(q, PLOTS[0]),material,living)
	if contains(p, lip, material, living):
		return position_on(q, material, living)
	var seam := nearest(q, WEST)
	var seam_offset := (q - seam).limit_length(0.68)
	var candidates: Array[Vector2] = [seam + seam_offset]
	var z := clampf(q.y, Z_MIN + 0.22, Z_MAX - 0.22)
	var w := Vector2(clampf(q.x, 69.05, stream_x(z) - stream_width(z) - 0.72), z)
	for tree: Vector2 in OLD_TREES:
		if w.distance_to(tree) < 2.33:
			var away := (w - tree).normalized()
			if away.length_squared() < 0.1:
				away = Vector2.RIGHT
			w = tree + away * 2.33
	candidates.append(w)
	candidates.append(Vector2(clampf(q.x, stream_x(z) + stream_width(z) + 0.72, 97.25), z))
	if q.x > RAIN_JOIN_X - 0.5:
		var r := Vector2(clampf(q.x, RAIN_JOIN_X - 0.40, RAIN_X_MAX - 0.40),
			clampf(q.y, RAIN_Z_MIN + 0.40, RAIN_Z_MAX - 0.40))
		for tree: Vector2 in TREES:
			if r.distance_to(tree) < 2.15:
				var away := (r - tree).normalized()
				if away.length_squared() < 0.1:
					away = Vector2.LEFT
				r = tree + away * 2.15
		candidates.append(RAIN.nudge(r))
	for i in 2:
		if not (material if i == 0 else living):
			continue
		var ends := bridge_ends(i)
		candidates.append(Vector2(clampf(q.x, ends[0].x + 0.03, ends[1].x - 0.03),
			clampf(q.y, float(BRIDGE_Z[i]) - float(BRIDGE_HALF[i]) + 0.05, float(BRIDGE_Z[i]) + float(BRIDGE_HALF[i]) - 0.05)))
	var result := Vector2(72.0, -36.0)
	var best := q.distance_squared_to(result)
	for candidate: Vector2 in candidates:
		if contains(Vector3(candidate.x, 0.0, candidate.y), true, material, living) and q.distance_squared_to(candidate) < best:
			result = candidate
			best = q.distance_squared_to(candidate)
	return position_on(result, material, living)

## Up is the local surface normal. Forward faces into the bridge.
static func shore_pose(i: int, end: int) -> Transform3D:
	var ends := bridge_ends(i)
	var at: Vector3 = ends[clampi(end, 0, 1)]
	var p := Vector2(at.x, at.z)
	var e := 0.08
	var normal := Vector3(terrain(p - Vector2(e, 0.0)) - terrain(p + Vector2(e, 0.0)), 2.0 * e,
		terrain(p - Vector2(0.0, e)) - terrain(p + Vector2(0.0, e))).normalized()
	var forward := Vector3.RIGHT if end == 0 else Vector3.LEFT
	forward = (forward - normal * normal.dot(forward)).normalized()
	return Transform3D(Basis.looking_at(forward, normal), at)

static func plot_pose(i: int) -> Transform3D:
	var p: Vector2 = PLOTS[clampi(i, 0, 1)]
	return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(p.x, floor_y(p), p.y))

static func overlook_pose(i: int) -> Transform3D:
	var p: Vector2 = VIEWS[clampi(i, 0, 1)]
	var target := Vector3(stream_x(p.y), water_y(p.y), p.y)
	var at := Vector3(p.x, floor_y(p), p.y)
	return Transform3D(Basis.looking_at(target - at, Vector3.UP), at)

## Continuous centre lines for walking QA. A bridge must be open to cross it.
static func walk_route(i: int) -> PackedVector3Array:
	var index := clampi(i, 0, 1)
	var points: Array[Vector2] = []
	for p: Vector2 in WEST:
		if index == 1 and p == Vector2(78.8, -37.2):
			break
		points.append(p)
	if index == 1:
		for p: Vector2 in NORTH:
			points.append(p)
	var ends := bridge_ends(index)
	points.append(Vector2(ends[0].x, ends[0].z))
	points.append(Vector2(ends[1].x, ends[1].z))
	if index == 0:
		points.append(Vector2(87.3, -37.2))
		points.append(Vector2(88.7, -34.8))
	else:
		points.append(Vector2(88.0, -30.0))
		points.append(Vector2(87.3, -37.2))
		points.append(Vector2(88.4, -40.3))
	points.append(Vector2(PLOTS[index]))
	var result := PackedVector3Array()
	for p: Vector2 in points:
		result.append(position_on(p))
	return result
