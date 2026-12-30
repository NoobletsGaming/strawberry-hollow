extends RefCounted
## Survey coordinates use +X east and -Z north on both leaves. The two
## surveys have different origins and scales, so each has its own viewport.

const BOUNDS := {"town": Rect2(-14, -91, 237, 113), "hollow": Rect2(-10, -60, 91, 74)}
const TRAILS := {
	"town": [Vector2(-8, 5), Vector2(0, 7.5), Vector2(15, 7.5), Vector2(29, 5),
		Vector2(44, 5), Vector2(65, 5), Vector2(84, 5), Vector2(101, 5), Vector2(112, -1),
		Vector2(117, -7), Vector2(122, -15), Vector2(132, -22), Vector2(145, -23),
		Vector2(151, -38), Vector2(161, -49), Vector2(176, -53), Vector2(184, -66),
		Vector2(198, -77), Vector2(211, -79)],
	"hollow": [Vector2(0, 0), Vector2(0, -8.24), Vector2(0, -16.15), Vector2(0, -28.5),
		Vector2(1, -32), Vector2(5.56, -32.7), Vector2(11.2, -32.12), Vector2(18.54, -31.28),
		Vector2(24.46, -31.03), Vector2(27, -35.4), Vector2(31.65, -35.4), Vector2(35.3, -35.4),
		Vector2(42, -35.4), Vector2(47.8, -41.5), Vector2(51.5, -41.9), Vector2(53.5, -41.8),
		Vector2(55.9, -39.2), Vector2(56.1, -37.2), Vector2(58.6, -38.2), Vector2(60.5, -37.5),
		Vector2(62.3, -37.1), Vector2(65, -36.9), Vector2(70, -35.95), Vector2(75, -35.95),
		Vector2(80, -37.2), Vector2(83, -37.2), Vector2(87, -37.2), Vector2(90, -33)]
}
const CLOVER_EXTENT := Rect2(-10, -60, 112, 74)

# Unfold only after visiting. Keep an empty margin for the player's
# arrow and a neighbouring landmark, even at maximum magnification.
static func hollow_sheet(east: float) -> Rect2:
	if east < 69.: return BOUNDS.hollow
	var paper := CLOVER_EXTENT
	paper.size.x += 12.*ceilf(maxf(0.,east+8.-paper.end.x)/12.)
	return paper

static func xz(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

static func bounds_for(zone: String, overrides: Dictionary = {}) -> Rect2:
	var value: Variant = overrides.get(zone, BOUNDS.get(zone, BOUNDS.hollow))
	if value is Rect2 and value.size.x > 0 and value.size.y > 0:
		return value
	return BOUNDS.get(zone, BOUNDS.hollow)

static func fit_scale(area: Vector2, bounds: Rect2) -> float:
	return maxf(.001, minf(area.x / bounds.size.x, area.y / bounds.size.y) * .94)

static func project(point: Vector2, center: Vector2, scale_: float, area: Vector2) -> Vector2:
	return area * .5 + (point - center) * scale_

static func unproject(point: Vector2, center: Vector2, scale_: float, area: Vector2) -> Vector2:
	return center + (point - area * .5) / maxf(.001, scale_)

static func clamp_center(center: Vector2, bounds: Rect2, area: Vector2, scale_: float) -> Vector2:
	var half := area * .5 / maxf(.001, scale_)
	var middle := bounds.get_center()
	var result := center
	for axis in 2:
		var lo := bounds.position[axis] + half[axis]
		var hi := bounds.end[axis] - half[axis]
		result[axis] = clampf(center[axis], lo, hi) if lo < hi else middle[axis]
	return result

## Only a visit reveals terrain. An outline, a rumour and a remembered friend
## never expose the land around their marker.
static func reveal_radius(mark: Dictionary, zone: String) -> float:
	if str(mark.get("stage", "")) != "visited":
		return 0.
	if str(mark.get("kind", "")) == "path":
		return maxf(.1, float(mark.get("radius", 4.5 if zone == "town" else 1.6)))
	var minimum := 11.5 if zone == "town" else 4.0
	return maxf(minimum, float(mark.get("radius", 0.)))

static func visible_land(point: Vector2, marks: Array, zone: String) -> bool:
	for item in marks:
		if not item is Dictionary or str(item.get("zone", "")) != zone:
			continue
		var radius := reveal_radius(item, zone)
		var p: Variant = item.get("point")
		if radius > 0. and p is Vector3 and p.is_finite() and point.distance_to(xz(p)) <= radius:
			return true
	return false
