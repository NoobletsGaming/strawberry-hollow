extends RefCounted
## Timing for the silent review of the existing facial controls.

const FPS := 15
const FRAME_COUNT := 60
const CHANNELS := ["LookLeft", "BrowUpL", "BrowUpR", "BrowDownR", "Surprise", "Happy", "BlinkL", "BlinkR"]


static func _sample_beat(seconds: float) -> Dictionary:
	var t := clampf(seconds, 0.0, float(FRAME_COUNT - 1) / FPS)
	var look := smoothstep(0.98, 1.22, t) * (1.0 - smoothstep(2.85, 3.80, t))
	var inspect := smoothstep(1.28, 1.65, t) * (1.0 - smoothstep(2.12, 2.37, t))
	var realize := smoothstep(2.10, 2.30, t) * (1.0 - smoothstep(2.43, 2.69, t))
	var delight := smoothstep(2.45, 2.82, t) * (1.0 - smoothstep(3.27, 3.98, t))
	var turn := smoothstep(1.25, 1.85, t) * (1.0 - smoothstep(2.70, 3.85, t))
	var settle := smoothstep(3.35, 3.58, t) * (1.0 - smoothstep(3.58, 3.95, t))
	return {
		"LookLeft": clampf(look * 0.85, 0.0, 1.0),
		"BrowUpL": clampf(inspect * 0.65 + realize * 0.90 + delight * 0.32, 0.0, 1.0),
		"BrowUpR": clampf(inspect * 0.16 + realize * 0.90 + delight * 0.32, 0.0, 1.0),
		"Surprise": clampf(inspect * 0.10 + realize * 0.75, 0.0, 1.0),
		"Happy": delight, "BlinkL": 0.0, "BlinkR": 0.0,
		"head_yaw": 0.29 * turn,
		"head_tilt": 0.17 * inspect - 0.045 * settle,
		"inspect": inspect, "realize": realize, "delight": delight,
	}

static func sample(seconds: float) -> Dictionary:
	var pose := _sample_beat(seconds)
	var inspect: float = pose.inspect
	pose.BrowUpL = clampf(pose.BrowUpL + inspect * 0.35, 0.0, 1.0)
	pose.BrowUpR = maxf(0.0, pose.BrowUpR - inspect * 0.16)
	pose["BrowDownR"] = inspect * 0.22
	pose["head_pitch"] = -0.13 * inspect
	pose.head_tilt *= 0.65
	return pose
