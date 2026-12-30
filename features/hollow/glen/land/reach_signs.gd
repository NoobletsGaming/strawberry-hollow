extends RefCounted
## Routes within Clover Reach. Coordinates are local to the glen. The banks
## are linked only by the two independently opened bridge decks.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const WORK := MAP.WORK
const NURSERY := MAP.NURSERY
const RAIN := MAP.RAIN
const TREE_BODY := 2.04 # 1.70 tree cylinder plus 0.34 standing capsule.
const TREE_CLEAR := 2.38
const TREE_RING := 2.70
const WALL_CLEAR := 0.36
const SAMPLE := 0.16
const SKIP := 0.32
const SEAM_WALL := [Vector2(65.5, -36.4), Vector2(67.5, -35.4), Vector2(68.8, -35.33)]
static var _shore_rows: Array[Dictionary] = []

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

static func _trees() -> Array:
	return MAP.OLD_TREES + MAP.TREES

static func _distance_to_line(p: Vector2, a: Vector2, b: Vector2) -> float:
	var d := b - a
	if d.length_squared() < 0.000001:
		return p.distance_to(a)
	return p.distance_to(a + d * clampf((p - a).dot(d) / d.length_squared(), 0.0, 1.0))

## The scene's tree colliders are cylinders of radius 1.70. A route keeps
## extra room around them so a walker can pass a waypoint a little early.
## Endpoints already near a tree may move outwards without first entering it.
static func _tree_line(a: Vector2, b: Vector2) -> bool:
	for tree: Vector2 in _trees():
		var clearance := minf(TREE_CLEAR, minf(a.distance_to(tree), b.distance_to(tree)))
		if _distance_to_line(tree, a, b) < clearance - 0.0001:
			return false
	return true

static func _endpoint_clear(p: Vector2, material: bool, living: bool) -> bool:
	if RAIN.gap(p) < RAIN.BODY-.008:
		return false
	if p.x > 88 and WORK.gap(p) < WORK.BODY-.008:
		return false
	if NURSERY.gap(p, MAP.PLOTS[0]) < NURSERY.BODY-.008:
		return false
	for tree: Vector2 in _trees():
		if p.distance_to(tree) < TREE_BODY + 0.001:
			return false
	return _wall_distance(p, material, living) >= 0.34

## Match the wall segments used by woodland_clearing.gd. Keeping the segments
## avoids rejecting a player who is standing against a curved shore.
static func _prepare_shores() -> void:
	if not _shore_rows.is_empty():
		return
	var breaks := MAP.shore_breaks()
	for k in breaks.size() - 1:
		var a := breaks[k]
		var b := breaks[k + 1]
		var count := ceili((b - a) / 0.32)
		var west := PackedVector2Array()
		var east := PackedVector2Array()
		for j in count + 1:
			var z := lerpf(a, b, float(j) / count)
			var width := MAP.stream_width(z) + 0.48
			west.append(Vector2(MAP.stream_x(z) - width, z))
			east.append(Vector2(MAP.stream_x(z) + width, z))
		_shore_rows.append({"z0": a, "z1": b, "count": count, "west": west, "east": east,
			"gate": 0 if k == 1 else (1 if k == 3 else -1)})

## Distance to the real boundary walls, including the open gate corners.
static func _wall_distance(p: Vector2, material: bool, living: bool) -> float:
	var nearest := INF
	if p.x < 70.0:
		for i in SEAM_WALL.size() - 1:
			var a: Vector2 = SEAM_WALL[i]
			var b: Vector2 = SEAM_WALL[i + 1]
			var d := b - a
			var normal := Vector2(-d.y, d.x).normalized() * 0.90
			nearest = minf(nearest, _distance_to_line(p, a + normal, b + normal))
			nearest = minf(nearest, _distance_to_line(p, a - normal, b - normal))
		if p.x >= 67.8:
			nearest = minf(nearest, _distance_to_line(p, Vector2(68.8, MAP.Z_MIN), Vector2(68.8, -36.23)))
			nearest = minf(nearest, _distance_to_line(p, Vector2(68.8, -34.43), Vector2(68.8, MAP.Z_MAX)))
	if p.x >= 68.3:
		if p.x <= MAP.RAIN_JOIN_X:
			nearest = minf(nearest,minf(absf(p.y-MAP.Z_MIN),absf(p.y-MAP.Z_MAX)))
		if p.x > MAP.RAIN_JOIN_X - 1.0:
			var beyond := maxf(MAP.RAIN_Z_MIN-p.y,p.y-MAP.RAIN_Z_MAX)
			var dx := MAP.RAIN_JOIN_X-p.x
			nearest = minf(nearest,MAP.RAIN_X_MAX-p.x)
			if dx <= 0.0:
				nearest = minf(nearest,-beyond)
			elif beyond >= 0.0:
				nearest = minf(nearest,dx)
			else:
				nearest = minf(nearest,Vector2(dx,beyond).length())
	if p.x >= 80.4 and p.x <= 85.6:
		_prepare_shores()
		for row: Dictionary in _shore_rows:
			var gate: int = row.gate
			if (gate == 0 and material) or (gate == 1 and living):
				if p.y >= float(row.z0) - 0.50 and p.y <= float(row.z1) + 0.50:
					for z: float in [row.z0,row.z1]:
						var rail := MAP.rail(z)
						nearest = minf(nearest,_distance_to_line(p,rail[0],rail[1]))
				continue
			var z0: float = row.z0
			var z1: float = row.z1
			if p.y < z0 - 0.5 or p.y > z1 + 0.5:
				continue
			var count: int = row.count
			var centre := clampi(floori((p.y - z0) / (z1 - z0) * count), 0, count - 1)
			var west: PackedVector2Array = row.west
			var east: PackedVector2Array = row.east
			for j in range(maxi(0, centre - 2), mini(count, centre + 3)):
				nearest = minf(nearest, _distance_to_line(p, west[j], west[j + 1]))
				nearest = minf(nearest, _distance_to_line(p, east[j], east[j + 1]))
	return nearest

static func _bank_contains(p: Vector2, side: int) -> bool:
	if side < 0:
		return MAP._seam_contains(p) or MAP._west(p)
	return MAP._east(p)

static func _side(p: Vector2) -> int:
	if _bank_contains(p, -1):
		return -1
	if _bank_contains(p, 1):
		return 1
	return 0

static func _bridge(p: Vector2, material: bool, living: bool) -> int:
	for i in 2:
		if (material if i == 0 else living) and MAP._bridge_contains(p, i):
			return i
	return -1

## The decks overlap the banks. The small tolerance is only for recognizing
## a deck end after conversion to Vector2, not for extending the walk.
static func _deck(p: Vector2, material: bool, living: bool) -> int:
	for i in 2:
		if not (material if i == 0 else living):
			continue
		var z := float(MAP.BRIDGE_Z[i])
		if absf(p.x - MAP.stream_x(z)) <= 2.23 and absf(p.y - z) <= float(MAP.BRIDGE_HALF[i]) + 0.001:
			return i
	return -1

static func _bank_line(a: Vector2, b: Vector2, side: int, material: bool, living: bool) -> bool:
	if side > 0 and not RAIN.clear_line(a,b):
		return false
	if side > 0 and not WORK.clear_line(a,b):
		return false
	if side > 0 and not NURSERY.clear_line(a,b,MAP.PLOTS[0]):
		return false
	if not _tree_line(a, b):
		return false
	# The middle of each bank is rectangular apart from tree cylinders.
	# The stream's full sine range leaves these bounds safely on land.
	var inset_bounds := minf(a.y, b.y) >= MAP.Z_MIN + WALL_CLEAR and \
		maxf(a.y, b.y) <= MAP.Z_MAX - WALL_CLEAR
	if side < 0 and inset_bounds and minf(a.x, b.x) >= 70.0 and maxf(a.x, b.x) <= 80.55:
		if MAP._west(a) and MAP._west(b):
			return true
	if side > 0 and inset_bounds and minf(a.x, b.x) >= 85.45 and maxf(a.x, b.x) <= MAP.RAIN_JOIN_X - WALL_CLEAR:
		if MAP._east(a) and MAP._east(b):
			return true
	if side > 0 and minf(a.x,b.x) >= 85.45 and maxf(a.x,b.x) <= MAP.RAIN_X_MAX-WALL_CLEAR \
			and minf(a.y,b.y) >= MAP.RAIN_Z_MIN+WALL_CLEAR and maxf(a.y,b.y) <= MAP.RAIN_Z_MAX-WALL_CLEAR:
		if MAP._east(a) and MAP._east(b):
			return true
	var clearance := minf(WALL_CLEAR, minf(_wall_distance(a, material, living), _wall_distance(b, material, living)))
	var steps := maxi(1, ceili(a.distance_to(b) / SAMPLE))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		if not _bank_contains(p, side) or _wall_distance(p, material, living) < clearance - 0.001:
			return false
	return true

static func _node_clear(p: Vector2, side: int, material: bool, living: bool) -> bool:
	if side > 0 and RAIN.gap(p) < .44:
		return false
	if side > 0 and WORK.gap(p) < .55:
		return false
	if side > 0 and NURSERY.gap(p, MAP.PLOTS[0]) < NURSERY.BODY+.08:
		return false
	if not _bank_contains(p, side) or _wall_distance(p, material, living) < WALL_CLEAR:
		return false
	for tree: Vector2 in _trees():
		if p.distance_to(tree) < TREE_CLEAR:
			return false
	return true

## Visibility search on one bank. Tree rings provide smooth turns around
## trunks; the original west centre line supplies the narrow entrance bends.
static func _bank_path(a: Vector2, b: Vector2, side: int, material: bool, living: bool, all_trees := false) -> PackedVector2Array:
	if _bank_line(a, b, side, material, living):
		return PackedVector2Array([b])
	var nodes := PackedVector2Array([a, b])
	if side > 0 and (all_trees or maxf(a.x,b.x) > MAP.RAIN_JOIN_X-1.0):
		for loc: Vector2 in RAIN.AROUND:
			var corner := RAIN.PLACE+loc
			if _node_clear(corner,side,material,living):
				nodes.append(corner)
		for loc: Vector2 in MAP.RAIN_NORTH + MAP.RAIN_SOUTH + MAP.RAIN_BYPASS:
			if _node_clear(loc,side,material,living):
				nodes.append(loc)
	if side > 0 and (all_trees or _distance_to_line(WORK.CENTRE,a,b) <= 4.0):
		for loc: Vector2 in WORK.AROUND:
			var corner := WORK.to_route(loc)
			if _node_clear(corner,side,material,living):
				nodes.append(corner)
	if side > 0 and (all_trees or _distance_to_line(NURSERY.centre(MAP.PLOTS[0]),a,b) <= 4.0):
		var centre := NURSERY.centre(MAP.PLOTS[0])
		for offset: Vector2 in NURSERY.outline(NURSERY.RADIUS + NURSERY.BODY + .18):
			var corner := centre + offset
			if _node_clear(corner,side,material,living):
				nodes.append(corner)
	if side < 0:
		for q: Vector2 in MAP.WEST:
			if _node_clear(q, side, material, living):
				nodes.append(q)
	# A curved shore can hide the next crossing even on an otherwise open
	# bank. These points let the walk follow its contour without crossing
	# the water or asking the other bridge for a detour.
	for k in 24:
		var z := lerpf(MAP.Z_MIN + 0.2, MAP.Z_MAX - 0.2, float(k) / 23.0)
		var q := Vector2(MAP.stream_x(z) + float(side) * (MAP.stream_width(z) + 0.88), z)
		if (all_trees or _distance_to_line(q, a, b) <= 4.0) and _node_clear(q, side, material, living):
			nodes.append(q)
	for tree: Vector2 in _trees():
		if not all_trees and _distance_to_line(tree, a, b) > 6.0:
			continue
		for k in 12:
			var q := tree + Vector2.RIGHT.rotated(TAU * float(k) / 12.0) * TREE_RING
			if _node_clear(q, side, material, living):
				nodes.append(q)
	var cost := PackedFloat64Array()
	var previous := PackedInt32Array()
	var visited := PackedByteArray()
	cost.resize(nodes.size())
	previous.resize(nodes.size())
	visited.resize(nodes.size())
	cost.fill(INF)
	previous.fill(-1)
	cost[0] = 0.0
	for _pass in nodes.size():
		var at := -1
		var best := INF
		for i in nodes.size():
			if visited[i]:
				continue
			var estimate := cost[i] + nodes[i].distance_to(b)
			if estimate < best:
				at = i
				best = estimate
		if at < 0:
			break
		if at == 1:
			var result := PackedVector2Array()
			var cursor := 1
			while cursor > 0:
				result.insert(0, nodes[cursor])
				cursor = previous[cursor]
			return result
		visited[at] = 1
		for i in range(1, nodes.size()):
			if visited[i]:
				continue
			var next := cost[at] + nodes[at].distance_to(nodes[i])
			if next >= cost[i] or not _bank_line(nodes[at], nodes[i], side, material, living):
				continue
			cost[i] = next
			previous[i] = at
	if not all_trees:
		return _bank_path(a, b, side, material, living, true)
	return PackedVector2Array()

static func _distance(a: Vector2, path: PackedVector2Array) -> float:
	var length := 0.0
	var last := a
	for p: Vector2 in path:
		length += last.distance_to(p)
		last = p
	return length

## A shortcut is only used when it stays inside the walk and clears the
## physical tree cylinders. This lets the follower pass a waypoint early.
static func _travel_line(a: Vector2, b: Vector2, material: bool, living: bool) -> bool:
	if not RAIN.clear_line(a,b):
		return false
	if maxf(a.x,b.x) >= 88.0 and not WORK.clear_line(a,b):
		return false
	if maxf(a.x,b.x) >= 88.0 and not NURSERY.clear_line(a,b,MAP.PLOTS[0]):
		return false
	for tree: Vector2 in _trees():
		var clearance := minf(2.05, minf(a.distance_to(tree), b.distance_to(tree)))
		if _distance_to_line(tree, a, b) < clearance - 0.0001:
			return false
	var wall_clearance := minf(WALL_CLEAR, minf(_wall_distance(a, material, living), _wall_distance(b, material, living)))
	var steps := maxi(1, ceili(a.distance_to(b) / 0.08))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		if not MAP.contains(Vector3(p.x, 0.0, p.y), true, material, living) or \
				_wall_distance(p, material, living) < wall_clearance - 0.001:
			return false
	return true

## If a follower would skip a necessary bend, give it a point just beyond the
## skip radius. Both legs must clear the walls and the standing capsule.
static func _nudge(a: Vector2, bend: Vector2, next: Vector2, material: bool, living: bool) -> Vector2:
	var result := Vector2.INF
	var best := INF
	for radius: float in [0.42, 0.64, 0.90]:
		for i in 16:
			var q := a + Vector2.RIGHT.rotated(TAU * float(i) / 16.0) * radius
			if q.distance_to(next) > a.distance_to(next) - 0.04:
				continue
			if not MAP.contains(Vector3(q.x, 0.0, q.y), true, material, living):
				continue
			if not _endpoint_clear(q, material, living):
				continue
			if not _travel_line(a, q, material, living) or not _travel_line(q, next, material, living):
				continue
			var score := q.distance_to(bend) + 0.15 * q.distance_to(next)
			if score < best:
				best = score
				result = q
	return result

## Find the shortest available crossing between two bank points.
static func _between(a: Vector2, b: Vector2, side_a: int, side_b: int,
		material: bool, living: bool) -> PackedVector2Array:
	if side_a == side_b:
		return _bank_path(a, b, side_a, material, living)
	var result := PackedVector2Array()
	var best := INF
	for i in 2:
		if not (material if i == 0 else living):
			continue
		var ends := MAP.bridge_ends(i)
		var west := _xz(ends[0])
		var east := _xz(ends[1])
		var enter := west if side_a < 0 else east
		var leave := east if side_a < 0 else west
		var first := _bank_path(a, enter, side_a, material, living)
		var last := _bank_path(leave, b, side_b, material, living)
		if first.is_empty() or last.is_empty():
			continue
		first.append(leave)
		first.append_array(last)
		var length := _distance(a, first)
		if length < best:
			best = length
			result = first
	return result

## Returns waypoints after a, ending at the exact requested b. An empty result
## means the lip is closed, an endpoint is invalid, or no open crossing exists.
static func points(a: Vector3, b: Vector3, lip: bool, material: bool, living: bool) -> PackedVector3Array:
	if not lip or not a.is_finite() or not b.is_finite():
		return PackedVector3Array()
	if not MAP.contains(a, lip, material, living) or not MAP.contains(b, lip, material, living):
		return PackedVector3Array()
	var start := _xz(a)
	var goal := _xz(b)
	if not _endpoint_clear(start, material, living) or not _endpoint_clear(goal, material, living):
		return PackedVector3Array()
	var side_a := _side(start)
	var side_b := _side(goal)
	var bridge_a := _bridge(start, material, living) if side_a == 0 else -1
	var bridge_b := _bridge(goal, material, living) if side_b == 0 else -1
	if (side_a == 0 and bridge_a < 0) or (side_b == 0 and bridge_b < 0):
		return PackedVector3Array()
	if bridge_a >= 0 and bridge_a == bridge_b and _travel_line(start, goal, material, living):
		return PackedVector3Array([b])
	var starts: Array[Vector2] = [start]
	var start_sides: Array[int] = [side_a]
	var goals: Array[Vector2] = [goal]
	var goal_sides: Array[int] = [side_b]
	if bridge_a >= 0:
		var ends := MAP.bridge_ends(bridge_a)
		starts = [_xz(ends[0]), _xz(ends[1])]
		start_sides = [-1, 1]
	if bridge_b >= 0:
		var ends := MAP.bridge_ends(bridge_b)
		goals = [_xz(ends[0]), _xz(ends[1])]
		goal_sides = [-1, 1]
	var best_path := PackedVector2Array()
	var best_length := INF
	for i in starts.size():
		if bridge_a >= 0 and not _travel_line(start, starts[i], material, living):
			continue
		for j in goals.size():
			if bridge_b >= 0 and not _travel_line(goals[j], goal, material, living):
				continue
			var middle := _between(starts[i], goals[j], start_sides[i], goal_sides[j], material, living)
			if middle.is_empty():
				continue
			var path := PackedVector2Array()
			if bridge_a >= 0:
				path.append(starts[i])
			path.append_array(middle)
			if bridge_b >= 0:
				path.append(goal)
			var length := _distance(start, path)
			if length < best_length:
				best_length = length
				best_path = path
	if best_path.is_empty():
		return PackedVector3Array()
	var start_deck := _deck(start, material, living)
	while best_path.size() > 1:
		# A deck overlaps its shore. Do not send a walker back to the shore
		# anchor after they have already stepped onto the crossing.
		var on_deck := start_deck >= 0 and _deck(best_path[1], material, living) == start_deck
		if not on_deck and start.distance_to(best_path[0]) >= SKIP:
			break
		if not _travel_line(start, best_path[1], material, living):
			break
		best_path.remove_at(0)
	if best_path.size() > 1 and start.distance_to(best_path[0]) < SKIP:
		if not _travel_line(start, best_path[1], material, living):
			var bend := _nudge(start, best_path[0], best_path[1], material, living)
			if not bend.is_finite():
				return PackedVector3Array()
			best_path[0] = bend
	var result := PackedVector3Array()
	for p: Vector2 in best_path:
		if result.is_empty() or _xz(result[-1]).distance_to(p) > 0.001:
			result.append(MAP.position_on(p, material, living))
	if result.is_empty():
		result.append(b)
	else:
		result[-1] = b
	return result
