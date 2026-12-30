extends RefCounted
## Presentation for Briar and the sleeping mouse. The resident and mouse keep
## their own controllers. This only samples the visit's finite gesture timing.

const VISIT := preload("res://features/hollow/relationships/nest_visit.gd")


## Chibi's listening direction follows the speaker, then the rustle under
## the leaves. The original skeleton modifier owns the eyes and head.
func listener(visit: VISIT, mouse: Vector3, briar: Vector3) -> Dictionary:
	var t := visit._elapsed
	var mode := &"listen"
	var tone := &"warm"
	var age := t
	var weight := 1.0
	var toward_briar := 0.0
	match visit.phase:
		VISIT.Phase.OPENING:
			if visit._previous == "listen":
				toward_briar = smoothstep(VISIT.WAIT_LINE_AT - 0.10, VISIT.WAIT_LINE_AT + 0.32, t) \
					* (1.0 - smoothstep(VISIT.RETURN_LITTLE_AT - 0.56, VISIT.RETURN_LITTLE_AT - 0.08, t))
				age = t - VISIT.WAIT_LINE_AT
			else:
				var sound := visit._snore_at()
				toward_briar = 1.0 - smoothstep(sound - 0.32, sound + 0.08, t)
				tone = &"amused" if visit._previous == "roof" else &"warm"
		VISIT.Phase.OFFER:
			# No repeated nods while the player considers the two leaves.
			t = 1.5
			age = -1.0
		VISIT.Phase.REPLY:
			var reply_at := 0.0
			if visit._roof:
				tone = &"amused"
				if visit._previous != "roof":
					reply_at = VISIT.FIRST_REPLY_LINE_TIME
					if t < reply_at:
						mode = &"speak"
			elif visit._previous != "listen":
				reply_at = VISIT.LISTEN_LINE_AT
			age = t - reply_at
			toward_briar = smoothstep(0.0, 0.40, t if visit._roof else age + 0.10)
			weight = smoothstep(0.0, 0.37, visit._reply_time() - t)
			t += 1.5
		_:
			return {}
	return {"mode": mode, "tone": tone, "age": age, "elapsed": t, "weight": weight,
		"focus": mouse.lerp(briar, toward_briar)}


## gaze blends from the mouse to Chibi. talk is zero for Chibi's lines, sound
## captions and pauses. An empty sample lets the host use its normal rest pose.
func sample(visit: VISIT) -> Dictionary:
	if visit == null or visit.phase not in [VISIT.Phase.OPENING, VISIT.Phase.REPLY]:
		return {}
	var t: float = visit._elapsed
	var gaze := 0.0
	var talk := 0.0
	var twitch := 0.0
	var warmth := 0.0
	if visit.phase == VISIT.Phase.OPENING:
		var snore_at: float = visit._snore_at()
		twitch = _twitch(t, snore_at, false)
		if visit._previous == "listen":
			gaze = _pulse(t, VISIT.WAIT_LINE_AT - 0.22, VISIT.WAIT_LINE_AT + 0.23, VISIT.RETURN_LITTLE_AT)
			talk = _speech(t, VISIT.WAIT_LINE_AT, VISIT.RETURN_LITTLE_AT - 0.12)
			twitch = maxf(twitch, _twitch(t, VISIT.RETURN_LITTLE_AT, true))
		else:
			var line_end := VISIT.ROOF_LINE_TIME if visit._previous == "roof" else VISIT.KNOT_LINE_TIME
			gaze = smoothstep(0.0, 0.30, t) * (1.0 - smoothstep(line_end - 0.24, line_end + 0.16, t))
			talk = _speech(t, 0.0, line_end)
		# A brief glance after the first snore lets the player share the joke.
		var glance_at := snore_at
		gaze = maxf(gaze, 0.72 * _pulse(t, glance_at + 0.23, glance_at + 0.55, glance_at + 1.10))
		warmth = 0.24 * gaze
	else:
		if visit._roof:
			if visit._previous == "roof":
				gaze = _pulse(t, 0.0, 0.30, VISIT.SHORT_ROOF_REPLY_TIME)
				talk = _speech(t, 0.0, VISIT.SHORT_ROOF_REPLY_TIME)
			else:
				# Chibi speaks first. Briar listens, then answers her.
				gaze = maxf(_pulse(t, 0.0, 0.26, VISIT.FIRST_REPLY_LINE_TIME + 0.12),
					_pulse(t, VISIT.FIRST_REPLY_LINE_TIME - 0.10, VISIT.FIRST_REPLY_LINE_TIME + 0.23, VISIT.ROOF_REPLY_TIME))
				talk = _speech(t, VISIT.FIRST_REPLY_LINE_TIME, VISIT.ROOF_REPLY_TIME)
			warmth = 0.28 * gaze
		elif visit._previous == "listen":
			# The small snore already happened during the opening.
			gaze = 0.65 * smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(VISIT.QUIET_REPLY_TIME - 0.22, VISIT.QUIET_REPLY_TIME, t))
			talk = _speech(t, 0.0, VISIT.QUIET_REPLY_TIME)
			warmth = 0.20 * gaze
		else:
			twitch = _twitch(t, VISIT.LITTLE_AT, true)
			gaze = 0.65 * smoothstep(VISIT.LISTEN_LINE_AT - 0.18, VISIT.LISTEN_LINE_AT + 0.16, t) \
				* (1.0 - smoothstep(VISIT.LISTEN_REPLY_TIME - 0.22, VISIT.LISTEN_REPLY_TIME, t))
			talk = _speech(t, VISIT.LISTEN_LINE_AT, VISIT.LISTEN_REPLY_TIME)
			warmth = 0.20 * gaze
	var smile := clampf(0.83 + warmth, 0.0, 1.25)
	var tilt := 0.10 * sin(1.25 * t) + 0.045 * gaze
	return {"gaze": gaze, "smile": smile, "talk": talk, "tilt": tilt, "twitch": twitch}


func _pulse(t: float, start: float, peak: float, finish: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(peak, finish, t))


func _speech(t: float, start: float, finish: float) -> float:
	return smoothstep(start, start + 0.12, t) * (1.0 - smoothstep(finish - 0.20, finish, t))


func _twitch(t: float, sound_at: float, little: bool) -> float:
	# Reuse the sleeping mouse's short ear motion around the sound peak.
	if little:
		return 0.56 * _pulse(t - sound_at + 1.36, 1.22, 1.36, 1.58)
	return _pulse(t - sound_at + 0.88, 0.74, 0.88, 1.13)
