extends RefCounted
## Shared route-space footprint for the east bark dish. This has no map or scene
## dependencies so the map, walker and physical body can use the same shape.

const OFFSET := Vector2(0.94, 0.0)
const HALF_RUN := 0.56
const RADIUS := 0.58
const BODY := 0.34
const ARC_STEPS := 8

static func centre(plot: Vector2) -> Vector2:
	return plot + OFFSET

static func _axis_point(p: Vector2, plot: Vector2) -> Vector2:
	var c := centre(plot)
	return c + Vector2(0.0, clampf(p.y - c.y, -HALF_RUN, HALF_RUN))

## Signed distance from the dish, before adding the walking capsule.
static func gap(p: Vector2, plot: Vector2) -> float:
	return p.distance_to(_axis_point(p, plot)) - RADIUS

## A convex polygon around the two ends of the dish. Used for steering and
## for the actual solid. Angles run continuously around the two semicircles.
static func outline(radius: float) -> PackedVector2Array:
	var ring := PackedVector2Array()
	for side in [1.0, -1.0]:
		for i in ARC_STEPS + 1:
			var a := PI * float(i) / ARC_STEPS + (0.0 if side > 0.0 else PI)
			ring.append(Vector2(cos(a) * radius, side * HALF_RUN + sin(a) * radius))
	return ring

## The dish frame is rotated -90 degrees around Y in route space. Its local +X
## is route +Z and its local +Z is route -X. The lip is below the top plane.
static func collider_points() -> PackedVector3Array:
	var points := PackedVector3Array()
	for p: Vector2 in outline(RADIUS):
		points.append(Vector3(p.y, -0.14, -p.x))
		points.append(Vector3(p.y, 0.22, -p.x))
	return points

## Permit a walker already grazing the edge to move away from it. Otherwise
## retain the full body radius plus a little room for an early waypoint skip.
static func clear_line(a: Vector2, b: Vector2, plot: Vector2) -> bool:
	var c := centre(plot)
	var near := a if a.distance_squared_to(b) < 0.000001 else Geometry2D.get_closest_point_to_segment(c, a, b)
	if near.distance_to(c) > HALF_RUN + RADIUS + BODY + 0.02:
		return true
	var d := minf(BODY + 0.01, minf(gap(a, plot), gap(b, plot))) - 0.00008
	if d < BODY - 0.009:
		return false
	var lo := c - Vector2(0.0, HALF_RUN)
	var hi := c + Vector2(0.0, HALF_RUN)
	if a.distance_squared_to(b) < 0.000001:
		return gap(a, plot) >= d
	var pair := Geometry2D.get_closest_points_between_segments(a, b, lo, hi)
	return pair[0].distance_to(pair[1]) >= RADIUS + d

## Recover old saves locally, including the centreline where the normal is
## undefined. The west side is the original approach and remains walkable.
static func nudge(p: Vector2, plot: Vector2) -> Vector2:
	if gap(p, plot) >= BODY + 0.005:
		return p
	var axis := _axis_point(p, plot)
	var away := (p - axis).normalized()
	if away.length_squared() < 0.5:
		away = Vector2.LEFT
	return axis + away * (RADIUS + BODY + 0.021)
