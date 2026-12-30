extends "res://tests/sandboxed_test.gd"
## The moving nursery fits between the bridge guards, over the actual water
## and clear of the bank dressing. All coordinates are in the glen's frame.

const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const STREAM := preload("res://features/hollow/glen/land/stream_dressing.gd")
const ROUTE := preload("res://features/hollow/glen/land/reach_signs.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## Conservative rectangle enclosing the hull and its petiole in the water plane.
func _hull_gap(frame: Transform3D, p: Vector2) -> float:
	var local := frame.affine_inverse() * Vector3(p.x, MAP.water_y(p.y), p.y)
	var x := maxf(0.0, absf(local.x) - LANE.HALF_WIDTH)
	var z := maxf(0.0, absf(local.z) - LANE.HALF_LENGTH)
	return Vector2(x, z).length()

func _bank_stones(frame: Transform3D) -> void:
	for side: float in [-1.0, 1.0]:
		var beds: Array = STREAM.WEST_BEDS if side < 0.0 else STREAM.EAST_BEDS
		for i in beds.size():
			var bed: Vector3 = beds[i]
			if absf(bed.x - frame.origin.z) > 2.5 or not STREAM._free(bed.x, side, 0.42):
				continue
			var seed_value := float(i) * 3.7 + side * 29.0
			for j in 2 + floori(bed.z * 2.0):
				var n := seed_value + float(j) * 5.71
				var z := bed.x + (STREAM._rand(n + 1.0) - 0.5) * bed.y * 1.3
				var across := MAP.stream_width(z) + lerpf(0.02, 0.56, pow(STREAM._rand(n + 2.0), 1.3))
				var p := Vector2(MAP.stream_x(z) + side * across, z)
				var radius := maxf(0.10 + 0.12 * STREAM._rand(n + 4.0),
					0.15 + 0.24 * STREAM._rand(n + 6.0)) * bed.z * 1.18
				_check(_hull_gap(frame, p) > radius + 0.06, "hull clears a bank stone")

## The existing east cradle has buried tips. Test exposed portions against the
## hull, including the gentle curve and tapered width of the real root ridges.
func _cradle(frame: Transform3D) -> void:
	for end: float in [-1.0, 1.0]:
		var z := STREAM.DOCK_Z + end * 1.08
		for j in 25:
			var t := float(j) / 24.0
			var qz := z + end * (0.18 * (1.0 - t) + 0.22 * sin(t * PI))
			var x := STREAM._edge_x(qz, 1.0) + 0.018 + 0.050 * (1.0 - t) * (1.0 - t)
			var p := Vector2(x, qz)
			var r := lerpf(0.095, 0.018, t)
			var burial := 0.045 * (1.0 - smoothstep(0.0, 0.22, t)) + 0.025 * smoothstep(0.80, 1.0, t)
			var top := STREAM._ground_y(p) + 0.008 + r * 0.39 - burial
			if top >= MAP.water_y(qz) - 0.06:
				_check(_hull_gap(frame, p) > r + 0.015, "hull clears exposed cradle roots")

func _approach(i: int) -> void:
	var stance := LANE.shore_pose(i)
	var hand := LANE.touch_point(i)
	_check(stance.origin.is_finite() and hand.is_finite(), "finite shore and hand marks")
	_check(absf(stance.basis.determinant() - 1.0) < 0.001, "rigid shore frame")
	var facing := hand - stance.origin
	facing.y = 0.0
	_check((-stance.basis.z).dot(facing.normalized()) > 0.97, "stance faces the hull")
	_check(stance.origin.distance_to(hand) < 1.8, "hand target is near the stance")
	var path := LANE.approach(i)
	_check(path.size() == 3 and path[-1].is_equal_approx(stance.origin), "approach ends at stance")
	var side := 1 if i == 0 else -1
	for j in path.size() - 1:
		var a := _xz(path[j])
		var b := _xz(path[j + 1])
		_check(ROUTE._bank_line(a, b, side, false, false), "dry approach clears the walk walls")
		for k in 21:
			var q := a.lerp(b, float(k) / 20.0)
			var p := MAP.position_on(q, false, false)
			_check(MAP.contains(p, true, false, false), "approach stays on its bank")
			_check(ROUTE._endpoint_clear(q, false, false), "approach clears trees and wall")
			for plot: Vector2 in MAP.PLOTS:
				_check(q.distance_to(plot) > 1.8, "approach clears the plots")

func _run() -> void:
	_check(LANE.position(-2.0).is_equal_approx(LANE.position(0.0)), "start clamps")
	_check(LANE.position(3.0).is_equal_approx(LANE.position(1.0)), "end clamps")
	_check(LANE.position(INF).is_equal_approx(LANE.position(0.0)), "invalid progress is safe")
	_check(LANE.position(0.0).x > MAP.stream_x(LANE.START_Z), "starts near east bank")
	_check(LANE.position(1.0).x < MAP.stream_x(LANE.END_Z), "ends near west bank")
	var previous := LANE.position(0.0)
	for i in 65:
		var t := float(i) / 64.0
		var frame := LANE.pose(t)
		var p := frame.origin
		_check(p.is_finite() and absf(LANE.water_plane().distance_to(p)) < 0.0001, "on water plane")
		_check(absf(frame.basis.determinant() - 1.0) < 0.001, "rigid hull frame")
		_check(frame.basis.z.dot(LANE.tangent(t)) > 0.999, "bow follows the lane")
		_check(i == 0 or p.z < previous.z, "continuous one-way progress")
		previous = p
		for x: float in [-LANE.HALF_WIDTH, 0.0, LANE.HALF_WIDTH]:
			for z: float in [-LANE.HALF_LENGTH, 0.0, LANE.HALF_LENGTH]:
				var q := frame * Vector3(x, 0.0, z)
				var xz := _xz(q)
				_check(q.z > float(MAP.BRIDGE_Z[0]) + float(MAP.BRIDGE_HALF[0]) + MAP.RAIL_GAP + 0.10,
					"hull stays past the timber guard")
				_check(q.z < float(MAP.BRIDGE_Z[1]) - float(MAP.BRIDGE_HALF[1]) - MAP.RAIL_GAP - 0.10,
					"hull stays before the living guard")
				_check(STREAM._ground_y(xz) < MAP.water_y(xz.y) - 0.10, "hull clears the dressed bed")
		_bank_stones(frame)
		_cradle(frame)
		var shot := LANE.camera_mark(t)
		var eye: Vector3 = shot.eye
		var aim: Vector3 = shot.aim
		_check(eye.is_finite() and aim.is_finite(), "finite follow view")
		for k in 13:
			var q := eye.lerp(aim, float(k) / 12.0)
			_check(q.y > STREAM._ground_y(_xz(q)) + 0.12, "view clears the bank")
		for tree: Vector2 in MAP.OLD_TREES + MAP.TREES:
			_check(_xz(eye).distance_to(tree) > 2.04, "camera clears tree trunks")
	for i in 2:
		_approach(i)
	print("Raft lane checks ", checks, " with ", failures, " failures")
	quit(1 if failures else 0)
