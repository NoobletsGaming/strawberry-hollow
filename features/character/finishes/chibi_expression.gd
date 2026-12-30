extends RefCounted
## Small facial acting accents for the bank and the first meeting. These use
## the native facial shapes. Head, body, tears and sound remain with the scene.
## Times are seconds on each scene's clock. Sampling is deterministic on seeks.

const CHANNELS := [
	"Happy", "Worried", "Sad", "Surprise", "LookLeft", "LookRight",
	"BlinkL", "BlinkR", "BrowUpL", "BrowUpR", "BrowDownL", "BrowDownR",
	"AA", "EE", "OO", "FV", "MBP",
]
const KEYS := [
	"happy", "worry", "sad", "surprise", "gaze", "brow_l", "brow_r",
	"lid_l", "lid_r", "open", "round", "press",
]

# The short intervals around each glance allow the eyes to lead the head.
# Courage retains a little of the worried brow through the last step.
const BANK := [
	[0.00, {}],
	[0.19, {}],
	[0.38, {"worry": 0.26, "surprise": 0.38, "gaze": 0.20, "brow_l": 0.24, "brow_r": 0.32, "round": 0.15}],
	[0.67, {"worry": 0.34, "surprise": 0.46, "gaze": 0.20, "brow_l": 0.25, "brow_r": 0.31, "open": 0.12}],
	# Blink as the heel throws up grit. Her eyes find the reach before the
	# shoulders roll, then turn up again as the root takes her weight.
	[0.76, {"worry": 0.35, "surprise": 0.30, "gaze": 0.15, "brow_l": 0.17, "brow_r": 0.22, "open": 0.09}],
	[0.83, {"worry": 0.24, "lid_l": 0.95, "lid_r": 0.98, "brow_l": -0.11, "brow_r": -0.16, "press": 0.11}],
	[0.86, {"worry": 0.27, "lid_l": 0.94, "lid_r": 0.97, "brow_l": -0.12, "brow_r": -0.17, "press": 0.11}],
	[1.03, {"worry": 0.38, "surprise": 0.33, "gaze": 0.42, "brow_l": 0.20, "brow_r": 0.29, "open": 0.11}],
	[1.22, {"worry": 0.34, "surprise": 0.38, "gaze": 0.36, "brow_l": 0.24, "brow_r": 0.28, "open": 0.08}],
	[1.47, {"worry": 0.30, "gaze": -0.12, "brow_l": -0.16, "brow_r": -0.13, "press": 0.20}],
	[1.82, {"worry": 0.24, "gaze": -0.12, "brow_l": -0.24, "brow_r": -0.19, "press": 0.31}],
	[2.62, {"worry": 0.24, "gaze": -0.12, "brow_l": -0.24, "brow_r": -0.19, "press": 0.24}],
	[2.85, {"worry": 0.29, "gaze": 0.23, "brow_l": -0.17, "brow_r": -0.12, "press": 0.16}],
	[3.45, {"worry": 0.29, "gaze": 0.23, "brow_l": -0.19, "brow_r": -0.14, "press": 0.12}],
	[3.67, {"worry": 0.32, "surprise": 0.55, "gaze": 0.06, "brow_l": 0.30, "brow_r": 0.34, "open": 0.22}],
	[4.18, {"worry": 0.30, "surprise": 0.43, "gaze": 0.06, "brow_l": 0.24, "brow_r": 0.28, "open": 0.19}],
	[4.38, {"worry": 0.31, "surprise": 0.42, "gaze": -0.16, "brow_l": 0.22, "brow_r": 0.25, "open": 0.16}],
	[5.12, {"worry": 0.31, "surprise": 0.40, "gaze": -0.16, "brow_l": 0.21, "brow_r": 0.24, "open": 0.15}],
	[5.24, {"worry": 0.21, "lid_l": 1.0, "lid_r": 1.0, "brow_l": -0.12, "brow_r": -0.12, "press": 0.29}],
	[5.46, {"worry": 0.31, "sad": 0.10, "gaze": -0.13, "brow_l": 0.18, "brow_r": 0.25, "press": 0.28}],
	[5.85, {"worry": 0.30, "sad": 0.12, "gaze": -0.13, "brow_l": 0.18, "brow_r": 0.25, "press": 0.12}],
	[6.08, {"worry": 0.28, "sad": 0.14, "gaze": 0.11, "brow_l": 0.16, "brow_r": 0.22, "round": 0.12}],
	[6.35, {"worry": 0.25, "sad": 0.14, "gaze": 0.08, "brow_l": 0.15, "brow_r": 0.20}],
	[7.30, {"worry": 0.26, "sad": 0.18, "gaze": 0.08, "brow_l": 0.16, "brow_r": 0.20}],
	[7.66, {"worry": 0.27, "sad": 0.18, "gaze": -0.19, "brow_l": 0.18, "brow_r": 0.22}],
	[8.28, {"worry": 0.27, "sad": 0.18, "gaze": -0.19, "brow_l": 0.18, "brow_r": 0.22}],
	[8.47, {"worry": 0.28, "sad": 0.18, "gaze": 0.16, "brow_l": 0.17, "brow_r": 0.23}],
	[8.90, {"worry": 0.28, "sad": 0.18, "gaze": 0.16, "brow_l": 0.17, "brow_r": 0.23}],
	[9.08, {"worry": 0.27, "sad": 0.17, "gaze": -0.08, "brow_l": 0.17, "brow_r": 0.22, "round": 0.09}],
	[9.28, {"worry": 0.26, "sad": 0.16, "gaze": -0.08, "brow_l": 0.17, "brow_r": 0.22, "press": 0.35}],
	[9.50, {"worry": 0.25, "sad": 0.16, "gaze": -0.08, "brow_l": 0.16, "brow_r": 0.21}],
	[10.36, {"worry": 0.26, "sad": 0.16, "gaze": -0.08, "brow_l": 0.16, "brow_r": 0.21}],
	[10.73, {"worry": 0.25, "sad": 0.10, "gaze": 0.04, "brow_l": -0.10, "brow_r": -0.08, "press": 0.11}],
	[11.28, {"worry": 0.22, "sad": 0.08, "gaze": 0.04, "brow_l": -0.17, "brow_r": -0.13}],
	[11.70, {"worry": 0.17, "sad": 0.06, "brow_l": -0.10, "brow_r": -0.08}],
	[12.00, {}],
]

# Pip gives Chibi room. Chibi watches Pip, follows her attention to the
# beetle, then lets a small smile arrive after the laugh. Keep the first
# tear in the scene until its existing timing removes it.
const MEETING := [
	[0.00, {}],
	[1.50, {"worry": 0.10, "sad": 0.08, "brow_l": 0.08, "brow_r": 0.10}],
	[2.50, {"worry": 0.23, "sad": 0.23, "gaze": -0.08, "brow_l": 0.13, "brow_r": 0.19, "press": 0.15}],
	[3.52, {"worry": 0.26, "sad": 0.24, "gaze": -0.08, "brow_l": 0.14, "brow_r": 0.20}],
	[3.76, {"worry": 0.27, "sad": 0.24, "gaze": -0.27, "brow_l": 0.17, "brow_r": 0.23}],
	[6.70, {"worry": 0.27, "sad": 0.24, "gaze": -0.27, "brow_l": 0.17, "brow_r": 0.23}],
	[7.05, {"worry": 0.25, "sad": 0.23, "gaze": -0.12, "brow_l": 0.16, "brow_r": 0.22}],
	[8.36, {"worry": 0.25, "sad": 0.23, "gaze": -0.12, "brow_l": 0.16, "brow_r": 0.22}],
	[8.70, {"worry": 0.34, "sad": 0.19, "surprise": 0.25, "gaze": -0.21, "brow_l": 0.25, "brow_r": 0.30, "lid_l": 0.68, "lid_r": 0.68, "press": 0.19}],
	[8.94, {"worry": 0.31, "sad": 0.20, "gaze": -0.24, "brow_l": 0.18, "brow_r": 0.23, "press": 0.17}],
	[10.15, {"worry": 0.27, "sad": 0.21, "gaze": -0.22, "brow_l": 0.16, "brow_r": 0.22}],
	[12.05, {"worry": 0.25, "sad": 0.20, "gaze": -0.19, "brow_l": 0.15, "brow_r": 0.21}],
	[12.30, {"worry": 0.24, "sad": 0.18, "gaze": 0.19, "brow_l": 0.13, "brow_r": 0.18}],
	[15.52, {"worry": 0.23, "sad": 0.17, "gaze": 0.19, "brow_l": 0.13, "brow_r": 0.18}],
	[15.90, {"worry": 0.22, "sad": 0.16, "gaze": 0.19, "brow_l": 0.13, "brow_r": 0.18, "press": 0.14}],
	[16.24, {"worry": 0.17, "sad": 0.13, "happy": 0.14, "gaze": 0.16, "lid_l": 0.20, "lid_r": 0.20, "open": 0.12}],
	[16.66, {"worry": 0.11, "sad": 0.08, "happy": 0.48, "gaze": 0.14, "lid_l": 0.34, "lid_r": 0.34, "open": 0.22}],
	[17.20, {"worry": 0.09, "sad": 0.06, "happy": 0.36, "gaze": 0.13, "lid_l": 0.16, "lid_r": 0.16}],
	[17.81, {"worry": 0.08, "sad": 0.05, "happy": 0.27, "gaze": -0.19, "brow_l": 0.10, "brow_r": 0.07}],
	[18.65, {"worry": 0.07, "sad": 0.04, "happy": 0.36, "gaze": -0.22, "brow_l": 0.10, "brow_r": 0.07}],
	[20.07, {"worry": 0.07, "sad": 0.04, "happy": 0.34, "gaze": -0.21, "brow_l": 0.10, "brow_r": 0.07}],
	[20.35, {"worry": 0.08, "sad": 0.04, "happy": 0.27, "gaze": 0.17, "brow_l": 0.08, "brow_r": 0.07}],
	[21.07, {"worry": 0.08, "sad": 0.04, "happy": 0.29, "gaze": 0.17}],
	[21.64, {"happy": 0.49, "gaze": 0.17, "lid_l": 0.31, "lid_r": 0.31, "open": 0.17}],
	[22.34, {"happy": 0.42, "gaze": 0.16, "lid_l": 0.19, "lid_r": 0.19}],
	[22.88, {"happy": 0.32, "gaze": -0.18, "brow_l": 0.10, "brow_r": 0.07}],
	[24.15, {"happy": 0.35, "gaze": -0.20, "brow_l": 0.10, "brow_r": 0.07}],
	[25.10, {"happy": 0.33, "gaze": -0.20, "brow_l": 0.10, "brow_r": 0.07}],
	[27.63, {"happy": 0.38, "gaze": -0.19, "brow_l": 0.10, "brow_r": 0.07}],
	[31.90, {"happy": 0.34, "gaze": -0.18, "brow_l": 0.09, "brow_r": 0.06}],
	[34.50, {}],
]

static func bank(seconds: float) -> Dictionary:
	var t := seconds if is_finite(seconds) else 0.0
	var pose := _sample(BANK, t)
	# The neutral mouth has a slight upward curve. Use the full native sad
	# deformation to lower the corners while she unfolds the family map.
	var hurt := smoothstep(5.32, 6.12, t) * (1.0 - smoothstep(10.58, 11.90, t))
	pose["Sad"] = lerpf(float(pose.Sad), 0.86, hurt)
	var tremor := smoothstep(8.72, 9.02, t) * (1.0 - smoothstep(10.32, 10.68, t))
	# Leave the closed-lip swallow at 9.28 clear of the small lip movement.
	tremor *= 1.0 - smoothstep(9.10, 9.22, t) * (1.0 - smoothstep(9.40, 9.56, t))
	_lip_tremor(pose, t, tremor)
	return pose

static func meeting(seconds: float) -> Dictionary:
	var t := seconds if is_finite(seconds) else 0.0
	var pose := _sample(MEETING, t)
	var hurt := smoothstep(0.75, 2.30, t) * (1.0 - smoothstep(15.92, 16.62, t))
	pose["Sad"] = lerpf(float(pose.Sad), 0.84, hurt)
	_lip_tremor(pose, t, hurt * 0.65)
	return pose

static func _lip_tremor(pose: Dictionary, seconds: float, amount: float) -> void:
	# A small alternating release and press, with no speech or jaw syllables.
	var flutter := 0.5 + 0.5 * sin((seconds - 8.72) * TAU * 1.85)
	pose["AA"] = maxf(float(pose.AA), 0.055 * amount * flutter)
	pose["MBP"] = maxf(float(pose.MBP), 0.105 * amount * (1.0 - flutter))

## Claim the listed native controls for this performance. The named expression
## beneath them and the face's automatic blink continue to run normally.
static func apply(face: Node, weights: Dictionary) -> void:
	if not is_instance_valid(face) or not face.has_method("set_control"):
		return
	for channel in CHANNELS:
		face.call("set_control", channel, float(weights.get(channel, 0.0)))

## Return only the controls owned here to the underlying expression.
static func release(face: Node) -> void:
	if not is_instance_valid(face) or not face.has_method("clear_control"):
		return
	for channel in CHANNELS:
		face.call("clear_control", channel)

static func _sample(keys: Array, seconds: float) -> Dictionary:
	var t := seconds if is_finite(seconds) else 0.0
	var a: Dictionary = keys[0][1]
	var b: Dictionary = a
	var blend := 0.0
	for i in range(1, keys.size()):
		var start := float(keys[i - 1][0])
		var end := float(keys[i][0])
		a = keys[i - 1][1]
		b = keys[i][1]
		blend = smoothstep(start, end, clampf(t, start, end))
		if t <= end:
			break
	var pose: Dictionary = {}
	for key in KEYS:
		pose[key] = lerpf(float(a.get(key, 0.0)), float(b.get(key, 0.0)), blend)
	var gaze := float(pose.gaze)
	var left := float(pose.brow_l)
	var right := float(pose.brow_r)
	return {
		"Happy": pose.happy, "Worried": pose.worry, "Sad": pose.sad,
		"Surprise": pose.surprise, "LookLeft": maxf(-gaze, 0.0), "LookRight": maxf(gaze, 0.0),
		"BlinkL": pose.lid_l, "BlinkR": pose.lid_r,
		"BrowUpL": maxf(left, 0.0), "BrowUpR": maxf(right, 0.0),
		"BrowDownL": maxf(-left, 0.0), "BrowDownR": maxf(-right, 0.0),
		"AA": pose.open, "EE": 0.0, "OO": pose.round, "FV": 0.0, "MBP": pose.press,
	}
