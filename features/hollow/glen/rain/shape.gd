extends RefCounted
## One profile for collisions, the journal route and safe returns. The small
## waist lets Chibi get right beside the stone, without standing in water.
const PLACE := Vector2(108.0,-33.8)
const ORIGIN := Vector3(108.0,8.20,-33.8)
const BODY := .34
const LEAF := Vector2(0,.98)
const STONE := Vector2(-1.18,-1.88)
const LAUNCH := Vector2(-2.03,-3.40)
const WATCH := Vector2(-2.54,-5.95)
const LOOK := Vector2(2.54,-5.95)
const TURN := Vector2(0,-7.93)
const AROUND := [LEAF,Vector2(1.20,.83),Vector2(1.28,-1.57),Vector2(2.33,-3.34),
	Vector2(2.68,-5.34),Vector2(2.63,-6.98),Vector2(1.62,-7.93),TURN,
	Vector2(-1.62,-7.93),Vector2(-2.63,-6.98),Vector2(-2.68,-5.34),Vector2(-2.33,-3.34),
	Vector2(-1.28,-1.57),Vector2(-1.20,.83)]
const PROFILE := [Vector2(.20,.506),Vector2(.60,.23),Vector2(.64,-1.35),
	Vector2(.73,-2.02),Vector2(1.45,-2.98),Vector2(1.63,-3.56),Vector2(1.68,-4.58),
	Vector2(2.03,-5.16),Vector2(2.05,-6.32),Vector2(1.74,-6.95),Vector2(1.32,-7.22)]
static var _boundary := PackedVector2Array()

static func boundary() -> PackedVector2Array:
	if _boundary.is_empty():
		for mark: Vector2 in PROFILE:
			_boundary.append(PLACE+mark)
		for i in range(PROFILE.size()-1,-1,-1):
			_boundary.append(PLACE+Vector2(-PROFILE[i].x,PROFILE[i].y))
	return _boundary

static func point(local: Vector2) -> Vector3:
	return ORIGIN + Vector3(local.x,0,local.y)

static func gap(p: Vector2) -> float:
	if p.x < 105.24 or p.x > 110.76 or p.y < -41.78 or p.y > -32.52:
		return INF
	var ring := boundary()
	if Geometry2D.is_point_in_polygon(p,ring):
		return 0.0
	var distance := INF
	for i in ring.size():
		distance = minf(distance,Geometry2D.get_closest_point_to_segment(p,ring[i-1],ring[i]).distance_squared_to(p))
	return sqrt(distance)

static func clear_line(a: Vector2, b: Vector2) -> bool:
	if maxf(a.x,b.x) < 105.24 or minf(a.x,b.x) > 110.76 or maxf(a.y,b.y) < -41.78 or minf(a.y,b.y) > -32.52:
		return true
	var d := minf(.498,minf(gap(a),gap(b)))-.00009
	if d < BODY-.009:
		return false
	if a.distance_squared_to(b) < .000001:
		return true
	var ring := boundary()
	for i in ring.size():
		var pair := Geometry2D.get_closest_points_between_segments(a,b,ring[i-1],ring[i])
		if pair[0].distance_squared_to(pair[1]) < d*d:
			return false
	return true

## Return on the side of the pool closest to the original feet. Trying the
## radial offset first preserves a player who saved while brushing the rim.
static func nudge(p: Vector2) -> Vector2:
	if gap(p) >= BODY+.004:
		return p
	var ring := boundary()
	var best := PLACE+LEAF
	var dist := best.distance_squared_to(p)
	for i in ring.size():
		var edge := ring[i]-ring[i-1]
		var out := Vector2(-edge.y,edge.x).normalized()
		var q := Geometry2D.get_closest_point_to_segment(p,ring[i-1],ring[i])
		var radial := (p-q).normalized()
		var dir := radial if radial.dot(out) > .96 else out
		for margin: float in [.362,.405,.49]:
			var foot := q+dir*margin
			if foot.distance_squared_to(p) < dist and gap(foot) >= BODY+.009:
				best = foot
				dist = foot.distance_squared_to(p)
				break
	return best
