extends RefCounted
## One footprint for the real table, its shell stools, the two leaning
## awning posts and their paths around the Reach. All lengths are metres.
const CENTRE := Vector2(91.8,-39.4)
const RIGHT := Vector2(-.6,.8)
const FRONT := Vector2(-.8,-.6)
const YAW := -2.2142974356
const SEATS := [Vector2(-1.12,.04),Vector2(1.12,.04)]
const BODY := .34
const BENCH := Rect2(-.49,-.224,.98,.418)
const AROUND := [Vector2(0,.90),Vector2(1.20,.99),Vector2(1.77,.75),Vector2(2.04,.05),Vector2(1.94,-1.34),
	Vector2(1.66,-2.04),Vector2(0,-2.07),Vector2(-1.66,-2.04),Vector2(-1.94,-1.34),
	Vector2(-2.04,.05),Vector2(-1.77,.75),Vector2(-1.20,.99)]

static func to_route(v: Vector2) -> Vector2:
	return CENTRE+RIGHT*v.x+FRONT*v.y

static func local(p: Vector2) -> Vector2:
	var v := p-CENTRE
	return Vector2(v.dot(RIGHT),v.dot(FRONT))

static func gap(p: Vector2) -> float:
	if p.distance_squared_to(CENTRE) > 9.0:
		return INF
	var v := local(p)
	v.x = absf(v.x)
	var table := v.distance_to(v.clamp(BENCH.position,BENCH.end))
	var stool := v.distance_to(SEATS[1])-.23
	var pole := v.distance_to(Vector2(1.15,clampf(v.y,-1.39,-.23)))-.055
	return minf(table,minf(stool,pole))

static func _strip(a: Vector2,b: Vector2,p: Vector2,q: Vector2) -> float:
	var pair := Geometry2D.get_closest_points_between_segments(a,b,p,q)
	return pair[0].distance_to(pair[1])

static func clear_line(start: Vector2, goal: Vector2) -> bool:
	if Geometry2D.get_closest_point_to_segment(CENTRE,start,goal).distance_squared_to(CENTRE) > 9.0:
		return true
	# Leave steering room unless the player is already against a seat.
	var d := minf(.55,minf(gap(start),gap(goal)))-.00008
	if d < BODY-.009:
		return false
	var a := local(start)
	var b := local(goal)
	for seat: Vector2 in SEATS:
		if Geometry2D.get_closest_point_to_segment(seat,a,b).distance_to(seat) < d+.23:
			return false
		var x := signf(seat.x)*1.15
		if _strip(a,b,Vector2(x,-1.39),Vector2(x,-.23)) < d+.055:
			return false
	var lo := BENCH.position
	var hi := BENCH.end
	var l := Vector2(lo.x,hi.y)
	var r := Vector2(hi.x,lo.y)
	return _strip(a,b,lo,l) >= d and _strip(a,b,l,hi) >= d \
			and _strip(a,b,hi,r) >= d and _strip(a,b,r,lo) >= d

static func nudge(position: Vector2) -> Vector2:
	if gap(position) >= BODY+.005:
		return position
	# Pages written before there was a bench may stand inside the slab.
	# Keep the same bank and offer the nearest space around it.
	for radius: float in [.025,.08,.14,.22,.35,.45,.56,.69,.84,1.02,1.26]:
		for j in 16:
			var point := position+FRONT.rotated(TAU*j/16.0)*radius
			if gap(point) >= BODY+.019:
				return point
	return to_route(AROUND[0])
