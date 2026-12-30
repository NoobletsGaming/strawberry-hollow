extends RefCounted
## Compass targets for a walk in either direction. Heights on the hill are
## taken from the same path as the floor. All positions are route-local.
const GROUND := preload("res://features/hollow/glen/land/ground.gd")
const BANK := preload("res://features/hollow/glen/land/fern_bank.gd")
const PROPS := preload("res://features/hollow/glen/keepsakes.gd")
const WEST := Vector3(35.12,2.24,-35.4)
const EAST := Vector3(47.65,2.24,-41.5)
const FIT := .40
const RING := .84
const JUNCTION := 5
const POSTS := [Vector2(35.5,-33.46),Vector2(36.86,-32.1),Vector2(35.5,-30.74),
	Vector2(39.04,-40.9),Vector2(41.76,-40.9),Vector2(40.4,-42.26),Vector2(40.4,-39.54),
	Vector2(44.84,-35.4),Vector2(47.56,-35.4),Vector2(46.2,-36.76),Vector2(46.2,-34.04)]

static func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x,p.z)

static func _clear(a: Vector2, b: Vector2, solids: Array) -> bool:
	var ray := b-a
	if ray.length_squared() < .0001:
		return true
	for obstacle: Vector2 in solids:
		var t := clampf((obstacle-a).dot(ray)/ray.length_squared(),0.0,1.0)
		if t < .001 or t > .999:
			continue
		if (a+ray*t).distance_squared_to(obstacle) < RING*RING:
			return false
	return true

## The case, mill and tea table have solid bases. The interaction point is
## allowed as a destination, but a route across the room should go around it.
static func _across(a: Vector3, b: Vector3, solid: Array, posts: Array) -> PackedVector3Array:
	var from := _xz(a)
	var to := _xz(b)
	if _clear(from,to,solid):
		return PackedVector3Array([b])
	var points: Array = [from,to]
	points.append_array(POSTS)
	points.append_array(posts)
	var costs := PackedFloat32Array()
	var back := PackedInt32Array()
	costs.resize(points.size())
	back.resize(points.size())
	costs.fill(INF)
	back.fill(-1)
	costs[0] = 0.0
	var queue := [0]
	while not queue.is_empty():
		var index: int = queue.pop_back()
		var q: Vector2 = points[index]
		for i in range(1,points.size()):
			var p: Vector2 = points[i]
			var cost := costs[index]+p.distance_to(q)
			if cost >= costs[i]-.001 or cost + p.distance_to(to) >= costs[1]-.001:
				continue
			if not _clear(q,p,solid):
				continue
			costs[i] = cost
			back[i] = index
			if i != 1 and not queue.has(i):
				queue.push_back(i)
	var out := PackedVector3Array([b])
	var at := back[1]
	while at > 0:
		var p: Vector2 = points[at]
		if from.distance_to(p) > FIT:
			out.insert(0,Vector3(p.x,2.24,p.y))
		at = back[at]
	return out

static func _guides() -> PackedVector3Array:
	var route := PackedVector3Array([EAST])
	for i in range(1,JUNCTION):
		var p: Vector2 = GROUND.FIELD_PATH[i]
		route.append(Vector3(p.x,2.24,p.y))
	for pt: Vector2 in BANK.PATH:
		route.append(Vector3(pt.x,BANK.height_at(pt)+.04,pt.y))
	return route

## A marker can be passed a little to either side. Project onto the route
## to avoid turning the compass back towards a bend we have already taken.
static func _along(p: Vector2, route: PackedVector3Array) -> float:
	var dist := INF
	var best := 0.0
	for i in route.size()-1:
		var a := _xz(route[i])
		var line := _xz(route[i+1])-a
		var t := clampf((p-a).dot(line)/line.length_squared(),0.0,1.0)
		var d := p.distance_squared_to(a+line*t)
		if d < dist:
			best = i+t
			dist = d
	return best

static func _seat(p: Vector3) -> bool:
	return p.x <= 57.15 and p.x >= 55.0 and p.z >= -36.95

static func _hill(start: Vector3, end: Vector3) -> PackedVector3Array:
	var guide := _guides()
	var a := _along(_xz(start),guide)
	var b := _along(_xz(end),guide)
	if _seat(start):
		a = JUNCTION-.01 if b > JUNCTION else JUNCTION+.01
	if _seat(end):
		b = JUNCTION+.01 if a < JUNCTION else JUNCTION-.01
	var points := PackedVector3Array()
	if not (_seat(start) and _seat(end)):
		var step := 1 if b >= a else -1
		for i in range(floori(a)+1 if step > 0 else ceili(a)-1,ceili(b) if step > 0 else floori(b),step):
			var point := guide[i]
			if _xz(point).distance_to(_xz(start)) > FIT and _xz(point).distance_to(_xz(end)) > FIT:
				points.append(point)
	points.append(end)
	return points

static func _through_gate(a: Vector3, b: Vector3) -> bool:
	if (a.x < 34.87) == (b.x < 34.87):
		return true
	return absf(lerpf(a.z,b.z,(34.87-a.x)/(b.x-a.x))+35.4) < 1.07

static func _core(a: Vector3, b: Vector3, extra: Array, posts: Array) -> PackedVector3Array:
	var solids: Array = [_xz(PROPS.CASE_POS),_xz(PROPS.MILL),_xz(PROPS.TABLE)]
	solids.append_array(extra)
	if _through_gate(a,b):
		return _across(a,b,solids,posts)
	if a.x < 34.87:
		var out := _across(WEST,b,solids,posts)
		if _xz(a).distance_to(_xz(WEST)) > FIT:
			out.insert(0,WEST)
		return out
	var out := _across(a,WEST,solids,posts)
	if _xz(a).distance_to(_xz(WEST)) <= FIT:
		out.clear()
	out.append(b)
	return out

static func points(a: Vector3, b: Vector3, restoration: int, extra: Array = [], posts: Array = []) -> PackedVector3Array:
	if not a.is_finite() or not b.is_finite():
		return PackedVector3Array()
	var start := a.x > 48.31 and a.z < -39.75 or a.x > 48.5
	var end := b.x > 48.31 and b.z < -39.75 or b.x > 48.5
	if not start and not end:
		return _core(a,b,extra,posts)
	if restoration < 2:
		return PackedVector3Array()
	if start and end:
		return _hill(a,b)
	var result: PackedVector3Array
	if not start:
		if _xz(a).distance_to(_xz(EAST)) > FIT and (a.x < EAST.x or absf(a.z-EAST.z) > .54):
			result = _core(a,EAST,extra,posts)
		result.append_array(_hill(EAST,b))
	else:
		result = _hill(a,EAST)
		if _xz(a).distance_to(_xz(EAST)) < FIT:
			result.clear()
		result.append_array(_core(EAST,b,extra,posts))
	return result
