extends "res://tests/sandboxed_test.gd"
## Floating drift stays in the channel and outside the moving hull.

const ECHO := preload("res://features/hollow/glen/land/reed_echo.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")

var checks := 0
var failures := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var echo := ECHO.new()
	root.add_child(echo)
	echo.setup()
	var child_count := echo.get_child_count()
	echo.setup()
	_check(echo.get_child_count() == child_count, "setup is idempotent")
	_check(echo._pieces.size() == 7 and echo._rings.size() == 2, "small fixed art budget")
	for direction: int in [1, -1]:
		for j in 101:
			var t := float(j if direction > 0 else 100 - j) / 100.0
			echo.advance(0.04, t, 1.0, 0.0, j % 4)
			var inv := LANE.pose(t).affine_inverse()
			for i in echo._pieces.size():
				var p: Vector3 = echo._pieces[i].position
				_check(p.is_finite() and absf(p.y - MAP.water_y(p.z)) < 0.004,
					"drift rests on the water")
				_check(absf(p.x - MAP.stream_x(p.z)) < MAP.stream_width(p.z) * 0.98,
					"drift stays inside the waterline")
				var q := inv * p
				var gap := Vector2(maxf(0.0, absf(q.x) - LANE.HALF_WIDTH),
					maxf(0.0, absf(q.z) - LANE.HALF_LENGTH)).length()
				_check(gap > (0.070 if int(ECHO.MARKS[i].z) == ECHO.CATKIN else 0.055),
					"drift clears the hull")
	echo.advance(0.0, 0.5, 0.0, 0.0, 0)
	echo.advance(0.3, 0.5, 0.0, 1.0, 0)
	_check(echo._rings[0].visible and echo._rings[1].visible, "wave opens two rings")
	echo.advance(2.0, 0.5, 0.0, 1.0, 0)
	_check(not echo._rings[0].visible and not echo._rings[1].visible, "held wave does not repeat")
	echo.advance(0.1, 0.5, 0.0, 0.0, 0)
	echo.advance(0.3, 0.5, 0.0, 1.0, 0)
	_check(echo._rings[0].visible, "a later wave can make another ring")
	echo.free()
	print("Reed echo checks ", checks, " with ", failures, " failures")
	quit(1 if failures else 0)

func _initialize() -> void:
	call_deferred("_run")
