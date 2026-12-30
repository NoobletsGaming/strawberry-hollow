extends "res://tests/sandboxed_test.gd"
## The same camera works on either bank and when the passenger changes pose.

const CAMERA := preload("res://features/hollow/glen/land/reed_camera.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")

var checks := 0
var failures := 0

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _frames(t: float, side: float) -> Array[Transform3D]:
	var p := LANE.position(t)
	var seat := Transform3D(Basis(Vector3.UP, side * PI * 0.5), p + Vector3(side * 0.23, 0.25, 0.0))
	var q := Vector2(MAP.stream_x(p.z) + side * (MAP.stream_width(p.z) + 0.84), p.z)
	var foot := MAP.position_on(q, false, false)
	var face := seat.origin - foot
	face.y = 0.0
	var standing := Transform3D(Basis.looking_at(face.normalized(), Vector3.UP) *
		Basis(Vector3.UP, PI), foot)
	return [seat, standing]

## Camera-space position in units of half the viewport height.
func _project(eye: Vector3, aim: Vector3, fov: float, point: Vector3) -> Vector2:
	var front := (aim - eye).normalized()
	var right := front.cross(Vector3.UP).normalized()
	var up := right.cross(front)
	var ray := point - eye
	var depth := ray.dot(front)
	if depth <= 0.01:
		return Vector2(INF, INF)
	var scale := depth * tan(deg_to_rad(fov) * 0.5)
	return Vector2(ray.dot(right), ray.dot(up)) / scale

func _run() -> void:
	var water_views := [0, 0]
	for i in 33:
		var t := float(i) / 32.0
		for side: float in [-1.0, 1.0]:
			var frames := _frames(t, side)
			var seat := frames[0]
			var standing := frames[1]
			var backwards := Transform3D(standing.basis.rotated(Vector3.UP, PI), standing.origin)
			var previous := Vector3.INF
			for step in 41:
				var sit := float(step) / 40.0
				var head := (standing.origin + Vector3.UP).lerp(
					seat.origin + seat.basis.y.normalized() * 0.62, sit)
				for wave: float in [0.0, 1.0]:
					var view := CAMERA.shot(t, seat, standing, sit, wave)
					var eye: Vector3 = view.eye
					var aim: Vector3 = view.aim
					var fov: float = view.fov
					_check(eye.is_finite() and aim.is_finite() and fov >= 40.0 and fov <= 55.0,
						"finite camera and lens")
					_check(eye.y >= CAMERA._ground(eye) + 0.519, "lens above bank and bridge")
					for j in range(1, 8):
						var q := eye.lerp(head, float(j) / 8.0)
						_check(q.y >= CAMERA._ground(q) + 0.079, "clear view to the face")
					var screen := _project(eye, aim, fov, head)
					_check(absf(screen.x) < 1.50 and screen.y > -0.44 and screen.y < 0.90,
						"eyes above captions and inside the frame")
					if wave == 0.0:
						var turned := CAMERA.shot(t, seat, backwards, sit, wave)
						_check(eye.is_equal_approx(turned.eye) and aim.is_equal_approx(turned.aim),
							"The passenger can turn in place without moving the lens")
						_check(not previous.is_finite() or previous.distance_to(eye) < 0.65,
							"continuous boarding and disembarking")
						previous = eye
					if step == 0 or step == 40:
						var p := LANE.position(t)
						for dz: float in [-1.0, 0.0, 1.0]:
							var z := p.z + dz
							var water := Vector3(MAP.stream_x(z), MAP.water_y(z) + 0.02, z)
							var w := _project(eye, aim, fov, water)
							if absf(w.x) < 1.5 and w.y > -0.44 and w.y < 0.85:
								water_views[0 if step == 0 else 1] += 1
	_check(water_views[0] > 0 and water_views[1] > 0, "water can appear above the captions")
	var sample := _frames(0.0, 1.0)
	var clamped := CAMERA.shot(-2.0, sample[0], sample[1], -2.0, -2.0)
	var start := CAMERA.shot(0.0, sample[0], sample[1], 0.0, 0.0)
	_check(clamped.eye.is_equal_approx(start.eye) and clamped.aim.is_equal_approx(start.aim),
		"out-of-range progress is clamped")
	print("Reed camera checks ", checks, " with ", failures, " failures")
	quit(1 if failures else 0)

func _initialize() -> void:
	call_deferred("_run")
