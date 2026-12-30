extends "res://tests/test_glen_walk.gd"
## A camera travelling over the unseen edge of a terrace must stay above
## the continuation of the ground, even when the path is only a few paces wide.
const PLACES := [
	Vector3(27.52,2.24,-38.48), Vector3(30.6,2.24,-35.4), Vector3(24.64,2.24,-31.1),
	Vector3(21.2,2.24,-31), Vector3(16.62,2.24,-30.4), Vector3(7.67,2.24,-32.76),
	Vector3(0.4,2.24,-33.3), Vector3(0.0,2.24,-30.75), Vector3(-0.25,2.24,-8.21),
	Vector3(0.28,0.04,-2.88),
]
var samples := 0
var low := 0

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	for location: Vector3 in PLACES:
		path.at_mark(location,PI)
		await _wait(.32)
		var least := 99.0
		var at := Vector3.INF
		for pitch: float in [.32,.49,.78,deg_to_rad(58)]:
			for i in 8:
				player._camera_yaw = -PI+i*TAU/8.0
				player._display_yaw = player._camera_yaw
				player._camera_pitch = pitch
				player._display_pitch = pitch
				player._apply_camera_orbit()
				for j in 3:
					await physics_frame
					scene.advance(dt)
				var eye: Vector3 = path.to_local(scene.gameplay_camera.global_position)
				var clearance := eye.y - _ground(eye)
				if clearance < least:
					least = clearance
					at = eye
				if clearance < 0.021:
					low += 1
				samples += 1
		print("Western bank ",location," closest lens at ",at," margin ",least)
	return _check(low == 0 and samples == PLACES.size()*32, "%d clips across %d camera angles" % [low,samples])

func _ground(eye: Vector3) -> float:
	if eye.z < -28.96 and eye.x < 31.46:
		return 2.20
	if absf(eye.x)<1.80 and eye.z >= -9.95 and eye.z < -7.0:
		return 2.20
	if absf(eye.x)<2.15 and eye.z >= -7.0 and eye.z < -4.0:
		return 1.10
	return 0.0
