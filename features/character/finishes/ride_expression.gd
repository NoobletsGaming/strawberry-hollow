extends RefCounted
## Facial acting for the family ride. The cabin owns the head, hands and body.
## Sample from its clock so a seek or a frame drop cannot change the performance.

const EXPRESSION := preload("res://features/character/finishes/chibi_expression.gd")

# Gaze is positive toward the character's left. The eyes move first, then let
# the head take over the turn. The small asymmetry keeps the look inquisitive.
const KEYS := ["happy", "worry", "sad", "surprise", "gaze", "brow_l", "brow_r", "open", "round", "press"]
const BEATS := [
	[0.00, {"sad": .24, "worry": .10, "brow_l": .08, "brow_r": .13}],
	[0.16, {"sad": .24, "worry": .10, "brow_l": .08, "brow_r": .13}],
	[0.43, {"sad": .19, "worry": .10, "gaze": -.34, "brow_l": .20, "brow_r": .30, "round": .04}],
	[0.85, {"sad": .17, "worry": .08, "gaze": -.34, "brow_l": .18, "brow_r": .27, "round": .05}],
	[1.65, {"sad": .12, "worry": .07, "gaze": -.19, "brow_l": .16, "brow_r": .24, "open": .06}],
	[2.85, {"sad": .12, "worry": .07, "gaze": -.18, "brow_l": .14, "brow_r": .22, "open": .04}],
	[3.50, {"sad": .12, "worry": .07, "gaze": -.18, "brow_l": .14, "brow_r": .22}],
	[4.18, {"sad": .17, "worry": .12, "gaze": -.12, "brow_l": .13, "brow_r": .19, "press": .10}],
	[4.60, {"sad": .22, "worry": .15, "gaze": .20, "brow_l": .16, "brow_r": .20, "press": .16}],
	[5.25, {"sad": .24, "worry": .15, "gaze": .08, "brow_l": .11, "brow_r": .16}],
	[6.50, {"sad": .24, "worry": .15, "brow_l": .11, "brow_r": .16}],
	[8.00, {"sad": .43, "worry": .27, "brow_l": .16, "brow_r": .22, "press": .12}],
	[11.00, {"sad": .43, "worry": .27, "brow_l": .16, "brow_r": .22, "press": .12}],
	[13.20, {"sad": .22, "worry": .12, "brow_l": .10, "brow_r": .14}],
	[15.40, {"sad": .20, "worry": .11, "gaze": -.16, "brow_l": .11, "brow_r": .15}],
	[17.20, {"sad": .20, "worry": .11, "gaze": -.12, "brow_l": .11, "brow_r": .15}],
	[17.65, {"sad": .20, "worry": .11, "gaze": .10, "brow_l": .10, "brow_r": .14}],
	[21.30, {"sad": .19, "worry": .10, "gaze": .06, "brow_l": .10, "brow_r": .14}],
	[22.20, {"sad": .19, "worry": .10, "gaze": -.14, "brow_l": .12, "brow_r": .16}],
	[26.70, {"sad": .18, "worry": .09, "gaze": -.12, "brow_l": .12, "brow_r": .16}],
	[27.45, {"sad": .11, "worry": .05, "happy": .12, "surprise": .13, "gaze": -.29, "brow_l": .24, "brow_r": .28}],
	[28.55, {"happy": .24, "surprise": .13, "gaze": -.21, "brow_l": .20, "brow_r": .24, "open": .08}],
	[29.05, {"happy": .29, "gaze": -.18, "brow_l": .18, "brow_r": .20, "open": .17}],
	[29.35, {"happy": .29, "gaze": -.18, "brow_l": .18, "brow_r": .20, "round": .22}],
	[29.72, {"happy": .30, "gaze": -.16, "brow_l": .18, "brow_r": .20, "open": .16}],
	[30.12, {"happy": .27, "gaze": -.12, "brow_l": .16, "brow_r": .18, "press": .13}],
	[30.45, {"happy": .26, "gaze": .24, "brow_l": .16, "brow_r": .18}],
	[31.40, {"happy": .31, "gaze": .18, "brow_l": .15, "brow_r": .17}],
	[32.25, {"happy": .40, "gaze": .15, "brow_l": .13, "brow_r": .15, "open": .08}],
	[33.65, {"happy": .35, "gaze": .14, "brow_l": .12, "brow_r": .14}],
	[35.35, {"happy": .19, "sad": .07, "gaze": -.10, "brow_l": .10, "brow_r": .12}],
	[37.00, {"happy": .10, "sad": .13, "gaze": -.10, "brow_l": .08, "brow_r": .11}],
	[43.40, {"happy": .08, "sad": .15, "gaze": -.07, "brow_l": .08, "brow_r": .11}],
	[47.00, {"sad": .19, "worry": .09, "gaze": .08, "brow_l": .09, "brow_r": .13}],
	[50.00, {"sad": .20, "worry": .10, "brow_l": .09, "brow_r": .13}],
]

const BLINKS := [3.22, 8.90, 15.80, 22.75, 26.92, 33.05, 39.40, 45.60]

static func sample(seconds: float) -> Dictionary:
	var t := clampf(seconds, 0.0, 50.0) if is_finite(seconds) else 0.0
	var a: Dictionary = BEATS[0][1]
	var b: Dictionary = a
	var blend := 0.0
	for i in range(1, BEATS.size()):
		var start := float(BEATS[i - 1][0])
		var end := float(BEATS[i][0])
		a = BEATS[i - 1][1]
		b = BEATS[i][1]
		blend = smoothstep(start, end, clampf(t, start, end))
		if t <= end: break
	var values: Dictionary = {}
	for key: String in KEYS:
		values[key] = lerpf(float(a.get(key, 0.0)), float(b.get(key, 0.0)), blend)
	var blink := 0.0
	for when: float in BLINKS:
		var dt := t - when
		var close := smoothstep(-.075, -.015, dt) * (1.0 - smoothstep(.015, .115, dt))
		blink = maxf(blink, close)
	var gaze := float(values.gaze)
	var left := float(values.brow_l)
	var right := float(values.brow_r)
	return {
		"Happy": values.happy, "Worried": values.worry, "Sad": values.sad, "Surprise": values.surprise,
		"LookLeft": maxf(gaze, 0.0), "LookRight": maxf(-gaze, 0.0), "BlinkL": blink, "BlinkR": blink,
		"BrowUpL": maxf(left, 0.0), "BrowUpR": maxf(right, 0.0), "BrowDownL": maxf(-left, 0.0), "BrowDownR": maxf(-right, 0.0),
		"AA": values.open, "EE": 0.0, "OO": values.round, "FV": 0.0, "MBP": values.press,
	}

## Use in place of the cabin's old happy/worried/blink controls. The seated
## face is manually advanced, so apply its new controls immediately as well.
static func apply(face: Node, seconds: float) -> void:
	if not is_instance_valid(face): return
	EXPRESSION.apply(face, sample(seconds))
	if face.has_method("advance_face"): face.call("advance_face", 0.0)
