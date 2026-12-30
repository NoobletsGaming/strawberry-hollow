extends RefCounted
## Route-local water path between opposite banks. The bow stays pointed along
## the lane when returning, so the raft can drift backwards without turning
## across the narrow channel. Motion, state and animation belong to the caller.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const START_Z := -31.60
const END_Z := -35.15
const HALF_WIDTH := 0.51
## Includes the cupped leaf's trailing petiole, with a little spare room.
const HALF_LENGTH := 1.00
const SHORE_Z := [-31.95, -35.90]
const SHORE_SIDE := [1.0, -1.0]

## 0 is the nursery-side bank, 1 the opposite bank. Both endpoints and all
## intermediate samples are on the same open reach between the two bridges.
static func position(t: float) -> Vector3:
	var u := clampf(t, 0.0, 1.0) if is_finite(t) else 0.0
	var z := lerpf(START_Z, END_Z, u)
	# Begin near the east cradle, then drift gently across to the west shore.
	var across := lerpf(0.12, -0.20, smoothstep(0.0, 1.0, u))
	return Vector3(MAP.stream_x(z) + across * MAP.stream_width(z), MAP.water_y(z), z)

## Unit direction toward endpoint 1, including the water's shallow slope.
static func tangent(t: float) -> Vector3:
	var u := clampf(t, 0.0, 1.0) if is_finite(t) else 0.0
	return (position(minf(1.0, u + 0.001)) - position(maxf(0.0, u - 0.001))).normalized()

## Water and poses are in route space. Convert the plane to world space if
## passing it to the raft's present() under a transformed route root.
static func water_plane() -> Plane:
	var n := Vector3(0.0, 1.0, 0.012).normalized()
	return Plane(n, n.dot(Vector3(0.0, MAP.water_y(0.0), 0.0)))

## The raft's +Z is the bow and +Y is the surface normal. This frame remains
## continuous at either turnaround, including when the caller reverses travel.
static func pose(t: float) -> Transform3D:
	var up := water_plane().normal
	var right := up.cross(tangent(t)).normalized()
	var forward := right.cross(up).normalized()
	return Transform3D(Basis(right, up, forward), position(t))

## Standing frames on dry ground, facing the adjacent end of the raft.
## The .84 m inset from the nominal shore leaves .36 m beyond the walk wall.
static func shore_pose(index: int) -> Transform3D:
	var i := clampi(index, 0, 1)
	var z := float(SHORE_Z[i])
	var x := MAP.stream_x(z) + float(SHORE_SIDE[i]) * (MAP.stream_width(z) + 0.84)
	var at := MAP.position_on(Vector2(x, z), false, false)
	var facing := position(float(i)) - at
	facing.y = 0.0
	return Transform3D(Basis.looking_at(facing.normalized(), Vector3.UP), at)

## The side of the hull nearest the standing actor, for a hand or pointer.
static func touch_point(index: int) -> Vector3:
	var i := clampi(index, 0, 1)
	var side := -1.0 if i == 0 else 1.0
	return pose(float(i)) * Vector3(side * 0.43, 0.07, 0.0)

## These short, dry approaches meet the established paths. The caller can
## connect to the first point using its usual Reach route solver.
static func approach(index: int) -> PackedVector3Array:
	var i := clampi(index, 0, 1)
	var marks: Array = [Vector2(88.0, -30.0), Vector2(86.2, -31.35)] if i == 0 else \
		[Vector2(78.8, -37.2), Vector2(80.25, -36.95)]
	var result := PackedVector3Array()
	for p: Vector2 in marks:
		result.append(MAP.position_on(p, false, false))
	result.append(shore_pose(i).origin)
	return result

## A low, west-bank tracking view. It is independent of travel direction, so
## reversing at a landing does not flip the camera. Ease the caller's camera
## into and out of this view in the usual way.
static func camera_mark(t: float) -> Dictionary:
	var p := position(t)
	var eye := p + Vector3(-2.25, 1.36, 0.65)
	var ground := MAP.turf_height(Vector2(eye.x, eye.z)) + 0.64
	# Smooth maximum keeps the lens above the bank without a height kink.
	var dy := eye.y - ground
	eye.y = 0.5 * (eye.y + ground + sqrt(dy * dy + 0.04))
	return {"eye": eye, "aim": p + Vector3.UP * 0.27, "fov": 43.0}
