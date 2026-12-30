extends "res://tests/sandboxed_test.gd"
## Walk the Reach routes with independent bridge openings and early waypoint
## advancement. The route uses the same local coordinates as the terrain.

const SIGNS := preload("res://features/hollow/glen/land/reach_signs.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)
	return ok

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _at(x: float, z: float, material := true, living := true) -> Vector3:
	return MAP.position_on(Vector2(x, z), material, living)

func _segment_ok(a: Vector2, b: Vector2, material: bool, living: bool) -> bool:
	var steps := maxi(1, ceili(a.distance_to(b) / 0.06))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		if not MAP.contains(Vector3(p.x, 0.0, p.y), true, material, living) or \
				SIGNS._wall_distance(p, material, living) < 0.339:
			return false
		for tree: Vector2 in MAP.OLD_TREES + MAP.TREES:
			if p.distance_to(tree) < 2.039:
				return false
	return true

## Read the route again after each step, as a moving compass follower may.
## Waypoints within 0.32 metres are passed early.
func _walk(a: Vector3, b: Vector3, material: bool, living: bool) -> void:
	var p := a
	for _step in 320:
		if _xz(p).distance_to(_xz(b)) < 0.22:
			return
		var route := SIGNS.points(p, b, true, material, living)
		if not _check(not route.is_empty() and route[-1] == b, "Route retains destination %s from %s" % [b, p]):
			return
		var index := 0
		while index < route.size() - 1 and _xz(p).distance_to(_xz(route[index])) < 0.32:
			index += 1
		var toward := _xz(route[index]) - _xz(p)
		if not _check(toward.length() > 0.00001, "The route advances from %s" % p):
			return
		var next := _xz(p) + toward.limit_length(0.239)
		if not _check(_segment_ok(_xz(p), next, material, living), "Walk stays on land at %s" % next):
			return
		p = MAP.position_on(next, material, living)
	_check(false, "Walk did not finish from %s to %s" % [a, b])

func _crossing(route: PackedVector3Array, start: Vector3, material: bool, living: bool) -> int:
	var found := -1
	var from := _xz(start)
	for point: Vector3 in route:
		var to := _xz(point)
		var steps := maxi(1, ceili(from.distance_to(to) / 0.08))
		for i in steps + 1:
			var p := from.lerp(to, float(i) / steps)
			if MAP._seam_contains(p) or MAP._west(p) or MAP._east(p):
				continue
			for bridge in 2:
				if (material if bridge == 0 else living) and MAP._bridge_contains(p, bridge):
					if found >= 0 and found != bridge:
						return -2
					found = bridge
		from = to
	return found

func _run() -> void:
	var entry := MAP.entry()
	var west := _at(75.0, -37.2)
	var east := _at(90.5, -37.2)
	_check(SIGNS.points(entry, east, false, true, true).is_empty(), "Closed lip has no route")
	_check(SIGNS.points(Vector3.INF, east, true, true, true).is_empty(), "Non-finite start is rejected")
	_check(SIGNS.points(entry, Vector3(83.0, 0.0, -25.0), true, true, true).is_empty(),
		"Outside the Reach is rejected")
	_check(SIGNS.points(entry, _at(74.7, -45.5), true, true, true).is_empty(),
		"A target inside a tree capsule is rejected")
	_check(SIGNS.points(west, east, true, false, false).is_empty(), "Closed bridges prevent crossing")
	for bridge in 2:
		var z := float(MAP.BRIDGE_Z[bridge])
		var a := _at(75.0, z)
		var b := _at(90.5, z)
		var route := SIGNS.points(a, b, true, true, true)
		_check(not route.is_empty() and _crossing(route, a, true, true) == bridge,
			"The nearer bridge %d is preferred" % bridge)
		var material := bridge == 0
		var living := bridge == 1
		var only := SIGNS.points(a, b, true, material, living)
		_check(not only.is_empty() and _crossing(only, a, material, living) == bridge,
			"Bridge %d works independently" % bridge)
	var pairs: Array = [
		[entry, _at(90.5, -33.0), true, false],
		[entry, _at(91.5, -43.0), false, true],
		[_at(70.0, -40.5), _at(70.0, -35.4), false, false],
		[_at(85.8, -44.5), _at(90.5, -44.5), false, false],
		[_at(83.84, -29.43), _at(82.91, -37.30), true, true],
		[_at(82.99, -37.05), _at(84.30, -29.24), true, true],
		[_at(84.71281, -29.72716), _at(83.49156, -37.25961), true, true],
		[_at(85.27265, -35.23275), _at(85.04995, -29.91788), true, false],
	]
	var start := Time.get_ticks_usec()
	for pair: Array in pairs:
		var a: Vector3 = pair[0]
		var b: Vector3 = pair[1]
		var material: bool = pair[2]
		var living: bool = pair[3]
		_walk(a, b, material, living)
		_walk(b, a, material, living)
	print("GLEN REACH SIGNS ", "PASS" if failures == 0 else "FAIL", " checks=", checks,
		" failures=", failures, " ms=", (Time.get_ticks_usec() - start) * 0.001)
	quit(0 if failures == 0 else 1)
