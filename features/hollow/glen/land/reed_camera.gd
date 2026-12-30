extends RefCounted
## Route-local camera for the passenger's journey. The player rig faces +Z.
## No camera, scene state, input or physics queries are owned here.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const STREAM := preload("res://features/hollow/glen/land/stream_dressing.gd")
const MIDDLE_Z := (LANE.START_Z + LANE.END_Z) * 0.5

static func _unit(value: float) -> float:
	return clampf(value, 0.0, 1.0) if is_finite(value) else 0.0

## Include the sculpted shore and the two low crossings in the lens clearance.
## The feather around a rail prevents a height step as the camera passes it.
static func _ground(p: Vector3) -> float:
	var q := Vector2(p.x, p.z)
	var h := maxf(MAP.turf_height(q), STREAM._ground_y(q))
	h = maxf(h, MAP.water_y(p.z) - 0.18)
	for i in MAP.BRIDGE_Z.size():
		var z := float(MAP.BRIDGE_Z[i])
		var across := absf(p.x - MAP.stream_x(z))
		var along := absf(p.z - z)
		var mask := (1.0 - smoothstep(2.15, 2.65, across)) * \
			(1.0 - smoothstep(float(MAP.BRIDGE_HALF[i]) + 0.08, float(MAP.BRIDGE_HALF[i]) + 0.38, along))
		if mask > 0.0:
			h = maxf(h, lerpf(h, MAP.bridge_y(q, i) + 0.62, mask))
	return h

## Follow the hull, independent of the feet turning through a half circle.
## Keep the water between the lens and the seated player. The slower dolly
## follows the length of the whole step rather than the last bend of a knee.
static func shot(t: float, seat: Transform3D, standing: Transform3D, sit: float, wave: float = 0.0,
		framing: float = -1.0) -> Dictionary:
	var s := _unit(sit)
	var f := _unit(framing) if framing >= 0.0 else s
	var w := _unit(wave)
	var p := LANE.position(t)
	var head := (standing.origin + Vector3.UP).lerp(
		seat.origin + seat.basis.y.normalized() * 0.62, s)
	var side := 1.0 if seat.basis.z.x >= 0.0 else -1.0
	var open := clampf((MIDDLE_Z - p.z) / 1.775, -1.0, 1.0)
	# Approach the nursery between the clover stem and the water. Ease back
	# into the centreline so there is no sideways kick when the raft leaves.
	var inset := smoothstep(0.0, 1.0, -open) * 1.22 if side > 0.0 else 0.0
	var hall := p + Vector3(side * (2.64 - inset), 3.66, open * 3.18)
	var near := p + Vector3(side * 2.045, 1.71, open * 0.98 + 0.28 * side)
	var eye := hall.lerp(near, f)
	var walking := (standing.origin + Vector3.UP * 0.45).lerp(p + Vector3.UP * 0.13, 0.39)
	var aim := walking.lerp(seat.origin + Vector3.UP * 0.012, s)
	aim = aim.lerp(p + Vector3.UP * 0.26, 0.10 + w * 0.11)
	# Lift the lens enough to see the eyes over the actual bank. Each sample
	# gives the required lift at the eye, since the head end remains fixed.
	eye.y = maxf(eye.y, _ground(eye) + 0.52)
	var lift := 0.0
	for i in range(1, 8):
		var u := float(i) / 8.0
		var q := eye.lerp(head, u)
		lift = maxf(lift, (_ground(q) + 0.08 - q.y) / (1.0 - u))
	eye.y += lift
	return {"eye": eye, "aim": aim, "fov": lerpf(52.0, 49.8, f) + 0.8 * w}
