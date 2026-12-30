extends "res://tests/sandboxed_test.gd"
## Briar's visit is driven by live reach and one adventure's last answer.
## All time here is simulated. No actors, clock, saves or input devices are used.

const VISIT := preload("res://features/hollow/relationships/nest_visit.gd")
const GESTURE := preload("res://features/hollow/relationships/nest_gesture.gd")
const FRAME := 0.05

var failures := 0
var checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + message)


## Observe each frame, including one-frame cues. A visit's state is deliberately
## separate from the memory supplied by its host.
func _frames(visit, count: int, nearby: bool, ready: bool, day: int, memory: Dictionary,
		delegated := false, captions := true) -> Dictionary:
	var seen := {"snore": 0, "little": 0, "snore_frames": [], "little_frames": [], "lines": []}
	for frame in count:
		visit.advance(FRAME, nearby, ready, day, memory, delegated)
		var screen: Dictionary = visit.view(captions)
		match screen.cue:
			&"snore":
				seen.snore += 1
				seen.snore_frames.append(frame + 1)
			&"little":
				seen.little += 1
				seen.little_frames.append(frame + 1)
		if not screen.line.is_empty() and screen.line not in seen.lines:
			seen.lines.append(screen.line)
	return seen


func _approach(visit, day: int, memory: Dictionary, delegated := false, captions := true) -> Dictionary:
	_frames(visit, 1, false, false, day, memory)
	_frames(visit, ceili(VISIT.PAUSE / FRAME) + 2, true, true, day, memory, delegated, captions)
	_check(visit.phase == VISIT.Phase.OPENING, "A fresh, settled approach opens the visit")
	var seen := _frames(visit, 110, true, true, day, memory, delegated, captions)
	_check(visit.phase == VISIT.Phase.OFFER, "The opening finishes at the offer")
	return seen


func _run() -> void:
	_test_approach_and_interruptions()
	_test_answers_and_returns()
	_test_memory_validation()
	_test_cue_timing()
	_test_gestures()
	_test_playback_rates()
	_test_listen_reading_rates()
	print("RELATIONSHIPS_VISIT ", "PASS" if failures == 0 else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)


func _test_approach_and_interruptions() -> void:
	var visit := VISIT.new()
	var empty := {}
	_frames(visit, 100, true, true, 3, empty)
	_check(visit.phase == VISIT.Phase.OUTSIDE and visit.proposal(true, 3, empty).is_empty(),
		"Spawning or restoring inside does not count as approaching")
	_frames(visit, 1, false, false, 3, empty)
	_frames(visit, 30, true, false, 3, empty)
	_check(visit.phase == VISIT.Phase.WAITING, "Walking through the loose area does not open")
	_frames(visit, 8, true, true, 3, empty)
	_frames(visit, 1, true, false, 3, empty)
	_frames(visit, 8, true, true, 3, empty)
	_check(visit.phase == VISIT.Phase.WAITING, "Moving or losing reach resets the pause")
	_frames(visit, 9, true, true, 3, empty)
	_check(visit.phase == VISIT.Phase.OPENING, "A full pause opens once")
	_check(visit.view(true).line == "Briar   ·   Your knot’s still holding.", "Chibi tied the last knot")
	_frames(visit, 1, true, false, 3, empty)
	_frames(visit, 100, true, true, 3, empty)
	_check(visit.phase == VISIT.Phase.OUTSIDE, "Movement during the opening cancels until leaving")
	_check(visit.proposal(false, 3, empty).is_empty(), "An interrupted opening cannot answer")
	visit.answered(false)
	_check(visit.phase == VISIT.Phase.OUTSIDE, "A stale answer cannot start a reply")

	_approach(visit, 3, empty)
	visit.cancel()
	_frames(visit, 100, true, true, 3, empty)
	_check(visit.phase == VISIT.Phase.OUTSIDE, "Closing an offer cannot reopen underfoot")
	_check(empty.is_empty(), "Closing an offer does not change memory")

	for stage in [VISIT.Phase.OPENING, VISIT.Phase.OFFER, VISIT.Phase.REPLY]:
		visit.reset()
		_frames(visit, 1, false, false, 3, empty)
		_frames(visit, ceili(VISIT.PAUSE / FRAME) + 2, true, true, 3, empty)
		if stage in [VISIT.Phase.OFFER, VISIT.Phase.REPLY]:
			_frames(visit, 110, true, true, 3, empty)
		if stage == VISIT.Phase.REPLY:
			visit.answered(true)
		_check(visit.phase == stage, "The interruption test reached its phase")
		var interrupted := _frames(visit, 1, true, false, 3, empty)
		_frames(visit, 110, true, true, 3, empty)
		_check(visit.phase == VISIT.Phase.OUTSIDE and interrupted.snore == 0 and interrupted.little == 0,
			"Losing availability cancels the visit and its pending cues")

	# A day change during the pause, opening, offer or reply requires a new exit.
	for stage in [VISIT.Phase.WAITING, VISIT.Phase.OPENING, VISIT.Phase.OFFER, VISIT.Phase.REPLY]:
		visit.reset()
		_frames(visit, 1, false, false, 3, empty)
		_frames(visit, 1, true, false, 3, empty)
		if stage != VISIT.Phase.WAITING:
			_frames(visit, ceili(VISIT.PAUSE / FRAME) + 2, true, true, 3, empty)
		if stage in [VISIT.Phase.OFFER, VISIT.Phase.REPLY]:
			_frames(visit, 110, true, true, 3, empty)
		if stage == VISIT.Phase.REPLY:
			visit.answered(true)
		_check(visit.phase == stage, "The requested phase was reached")
		_frames(visit, 120, true, true, 4, empty)
		_check(visit.phase == VISIT.Phase.OUTSIDE, "A new day underfoot cannot open a visit")

	visit.reset()
	_frames(visit, 1, false, false, 4, empty)
	_frames(visit, 1, true, false, 4, empty)
	visit.cancel()
	_frames(visit, 100, true, true, 4, empty)
	_check(visit.phase == VISIT.Phase.OUTSIDE, "An explicit action interrupts a waiting approach")
	visit.reset()
	_frames(visit, 100, true, true, 4, empty)
	_check(visit.phase == VISIT.Phase.OUTSIDE, "Reset cannot reuse an old approach")


func _test_answers_and_returns() -> void:
	var visit := VISIT.new()
	var empty := {}
	var first := _approach(visit, 5, empty, true)
	_check("Briar   ·   My knot’s still holding." in first.lines, "Briar gets credit for her knot")
	_check(first.snore == 1 and first.little == 0, "The opening has one tiny snore")
	_check("[A tiny snore]" in first.lines, "The tiny snore has a caption")
	_check(visit.view(true).first == "Blame the roof" and visit.view(true).second == "Listen together",
		"Both answers are offered")
	var roof: Dictionary = visit.proposal(true, 5, empty)
	_check(roof == {"last_day": 5, "response": "roof"}, "Roof proposes only the requested memory")
	_check(visit.phase == VISIT.Phase.OFFER and empty.is_empty(), "Proposal has no side effects")
	_check(visit.proposal(false, 6, empty).is_empty(), "An old offer cannot answer on a later day")
	visit.answered(true)
	var reply := _frames(visit, 100, true, true, 5, roof)
	_check(visit.phase == VISIT.Phase.FINISHED, "A saved same-day answer does not cancel its reply")
	_check("Chibi   ·   I think it’s the roof." in reply.lines and "Briar   ·   Best let it sleep, then." in reply.lines,
		"The first roof answer is shared by both speakers")
	_check(reply.snore == 0 and reply.little == 0, "The roof reply adds no sounds")
	_frames(visit, 1, false, false, 5, roof)
	_frames(visit, 100, true, true, 5, roof)
	_check(visit.phase == VISIT.Phase.OUTSIDE, "A second approach on the same day is free")
	_frames(visit, 100, true, true, 80, roof)
	_check(visit.phase == VISIT.Phase.OUTSIDE, "An absent player does not receive an underfoot visit")

	var roof_return := _approach(visit, 80, roof)
	_check("Briar   ·   I asked the roof. It says it’s the mouse." in roof_return.lines,
		"Briar remembers the roof after a long absence")
	_check(not ("Briar   ·   Your knot’s still holding." in roof_return.lines), "Returns skip the daily knot reminder")
	var listen: Dictionary = visit.proposal(false, 80, roof)
	_check(listen == {"last_day": 80, "response": "listen"}, "The player can switch answers")
	visit.answered(false)
	var listen_reply := _frames(visit, ceili(VISIT.LISTEN_REPLY_TIME / FRAME) + 2, true, true, 80, listen)
	_check(listen_reply.little == 1 and listen_reply.snore == 0, "A first listen adds one small snore")
	_check(visit.phase == VISIT.Phase.FINISHED and "[A much smaller snore]" in listen_reply.lines
		and "Briar   ·   I stay for that second snore." in listen_reply.lines,
		"The little snore and Briar's first shared reply are readable")

	var listen_return := _approach(visit, 81, listen, false, false)
	_check(listen_return.snore == 1 and listen_return.little == 1, "A remembered listen plays both sounds once")
	_check("Briar   ·   Remember the little snore?" in listen_return.lines, "Briar remembers the next listen")
	_check(not ("[A tiny snore]" in listen_return.lines) and not ("[A much smaller snore]" in listen_return.lines),
		"Turning captions off hides sound captions without suppressing cues")
	visit.answered(false)
	var quiet := _frames(visit, ceili(VISIT.QUIET_REPLY_TIME / FRAME) + 2, true, true, 81,
		{"last_day": 81, "response": "listen"})
	_check(visit.phase == VISIT.Phase.FINISHED and quiet.snore == 0 and quiet.little == 0
		and "Briar   ·   It’s nicer with you here." in quiet.lines,
		"The repeated listen shares the moment without playing the sound again")
	var remembered := {"last_day": 81, "response": "listen"}
	_approach(visit, 82, remembered)
	var changed: Dictionary = visit.proposal(true, 82, remembered)
	_check(changed == {"last_day": 82, "response": "roof"}, "A later choice replaces the previous answer")
	visit.answered(true)
	_frames(visit, 100, true, true, 82, changed)
	var again := _approach(visit, 83, changed)
	_check("Briar   ·   I asked the roof. It says it’s the mouse." in again.lines,
		"The next visit follows the most recent answer")
	visit.answered(true)
	var short := _frames(visit, 55, true, true, 83, {"last_day": 83, "response": "roof"})
	_check("Briar   ·   Roof’s asleep again." in short.lines, "A repeated roof joke can be shorter")


func _test_memory_validation() -> void:
	var visit := VISIT.new()
	var invalid := [
		{"last_day": -1, "response": "roof"},
		{"last_day": 0, "response": "roof"},
		{"last_day": 10, "response": "roof"},
		{"last_day": 11, "response": "listen"},
		{"last_day": 1.0, "response": "roof"},
		{"last_day": true, "response": "roof"},
		{"last_day": 1, "response": "unknown"},
		{"last_day": 1},
		{"response": "listen"},
		{"last_day": 1, "response": "roof", "extra": 1},
	]
	for memory: Dictionary in invalid:
		visit.reset()
		_frames(visit, 1, false, false, 10, memory)
		_frames(visit, 130, true, true, 10, memory)
		_check(visit.phase == VISIT.Phase.OUTSIDE and visit.proposal(true, 10, memory).is_empty(),
			"Invalid or same-day memory cannot open or answer: " + str(memory))
	visit.reset()
	_frames(visit, 1, false, false, -1, {})
	_frames(visit, 130, true, true, -1, {})
	_check(visit.phase == VISIT.Phase.OUTSIDE, "Negative days are invalid")
	for day in [0, VISIT.LAST_DAY + 1]:
		visit.reset()
		_frames(visit, 1, false, false, day, {})
		_frames(visit, 130, true, true, day, {})
		_check(visit.phase == VISIT.Phase.OUTSIDE, "Out-of-range days are invalid")

	_approach(visit, 10, {})
	_check(visit.proposal(true, 10, {"last_day": 10, "response": "roof"}).is_empty(),
		"An externally committed answer invalidates a pending proposal")
	_frames(visit, 1, true, true, 10, {"last_day": 10, "response": "roof"})
	_check(visit.phase == VISIT.Phase.OUTSIDE, "A competing answer closes the old offer")

	var prior := {"last_day": 8, "response": "roof"}
	_approach(visit, 10, prior)
	var changed := {"last_day": 9, "response": "roof"}
	_check(visit.proposal(true, 10, changed).is_empty(), "Even a changed older memory invalidates the offer")
	_frames(visit, 1, true, true, 10, changed)
	_check(visit.phase == VISIT.Phase.OUTSIDE, "A changed memory requires a fresh approach")
	_approach(visit, VISIT.LAST_DAY, {"last_day": VISIT.LAST_DAY - 1, "response": "listen"})
	_check(not visit.proposal(false, VISIT.LAST_DAY, {"last_day": VISIT.LAST_DAY - 1, "response": "listen"}).is_empty(),
		"The final supported world day can be answered")


func _test_cue_timing() -> void:
	var visit := VISIT.new()
	_frames(visit, 1, false, false, 2, {})
	visit.advance(100.0, true, true, 2, {}, false)
	_check(visit.phase == VISIT.Phase.WAITING, "A long frame cannot skip the pause")
	visit.advance(-1.0, true, true, 2, {}, false)
	_check(visit.phase == VISIT.Phase.WAITING, "Negative time does not advance the pause")
	for frame in 30:
		if visit.phase != VISIT.Phase.WAITING:
			break
		visit.advance(FRAME, true, true, 2, {}, false)
	var opening := _frames(visit, 90, true, true, 2, {})
	var expected := ceili((VISIT.KNOT_LINE_TIME + 0.15) / FRAME)
	_check(opening.snore == 1 and absi(int(opening.snore_frames[0]) - expected) <= 1,
		"The first snore follows the knot line once")
	visit.answered(false)
	var reply := _frames(visit, ceili(VISIT.LISTEN_REPLY_TIME / FRAME) + 2, true, true, 2,
		{"last_day": 2, "response": "listen"})
	expected = ceili(VISIT.LITTLE_AT / FRAME)
	_check(reply.little == 1 and absi(int(reply.little_frames[0]) - expected) <= 1,
		"The first listen waits a breath for the smaller snore")

	var memory := {"last_day": 2, "response": "listen"}
	_frames(visit, 1, false, false, 3, memory)
	for frame in 30:
		if visit.phase == VISIT.Phase.OPENING:
			break
		visit.advance(FRAME, true, true, 3, memory, false)
	var remembered := _frames(visit, 110, true, true, 3, memory)
	expected = ceili(VISIT.RETURN_LITTLE_AT / FRAME)
	_check(remembered.snore == 1 and remembered.little == 1
		and absi(int(remembered.little_frames[0]) - expected) <= 1,
		"A remembered listen plays the little snore before the offer")
	visit.answered(false)
	var quiet := _frames(visit, ceili(VISIT.QUIET_REPLY_TIME / FRAME) + 2, true, true, 3,
		{"last_day": 3, "response": "listen"})
	_check(quiet.snore == 0 and quiet.little == 0, "The acknowledgment never repeats the small snore")

	_frames(visit, 1, false, false, 4, {})
	_frames(visit, ceili(VISIT.PAUSE / FRAME) + 1, true, true, 4, {})
	for frame in 100:
		if visit.phase != VISIT.Phase.OPENING or visit.view(true).cue != &"":
			break
		visit.advance(FRAME, true, true, 4, {}, false)
	_check(visit.view(true).cue == &"snore", "A cue is observable on the crossing frame")
	visit.advance(0.0, true, true, 4, {}, false)
	_check(visit.view(true).cue == &"", "A cue clears on the next advance")


func _test_gestures() -> void:
	var visit := VISIT.new()
	var pose := GESTURE.new()
	_check(pose.sample(visit).is_empty(), "Briar controls her own idle pose away from a visit")
	for previous: String in ["", "roof", "listen"]:
		var prior := {} if previous == "" else {"last_day": 1, "response": previous}
		_frames(visit, 1, false, false, 4, prior)
		var speaks := false
		var little := 0.0
		var snore := 0.0
		var talk_while_listening := false
		var steady := true
		for i in 140:
			visit.advance(FRAME, true, true, 4, prior, false)
			if visit.phase != VISIT.Phase.OPENING:
				continue
			var frame := pose.sample(visit)
			var card := visit.view(true)
			speaks = speaks or (frame.talk > 0.95 and frame.gaze > 0.70)
			steady = steady and frame.twitch >= 0.0 and frame.twitch <= 1.0 and frame.gaze >= 0.0 and frame.gaze <= 1.0
			if card.cue == &"little":
				little = frame.twitch
			if card.cue == &"snore":
				snore = frame.twitch
			if not card.line.begins_with("Briar") and frame.talk > 0.01:
				talk_while_listening = true
		_check(steady and speaks and not talk_while_listening, "Briar glances at Chibi and stops speaking to listen")
		_check(snore > 0.80 and ((little > 0.45 and little < 0.57) if previous == "listen" else little == 0.0),
			"The ear moves with the sound and a remembered listen earns a smaller flick")
		_check(visit.phase == VISIT.Phase.OFFER and pose.sample(visit).is_empty(), "The unanswered offer releases the pose")
		visit.answered(true)
		_frames(visit, 10, true, true, 4, {"last_day": 4, "response": "roof"})
		var turn := pose.sample(visit)
		if previous == "roof":
			_check(turn.talk > 0.95, "Briar knows the joke and takes the line this time")
		else:
			_check(turn.talk == 0.0 and turn.gaze > 0.5, "Briar listens while Chibi makes the joke")
			_frames(visit, 37, true, true, 4, {"last_day": 4, "response": "roof"})
			_check(pose.sample(visit).talk > 0.95, "Briar answers only on her own line")
		visit.cancel()
		_check(pose.sample(visit).is_empty(), "Interrupting the reply releases both performers")


func _test_playback_rates() -> void:
	# Sampling the two snore sizes must not depend on landing on a particular
	# physics tick. Include a phone that misses every third frame.
	var gesture := GESTURE.new()
	var mouse := Vector3(1, 0, 0)
	var briar := Vector3(3, 0, 0)
	for hz in [12, 24, 30, 60, 90, 144]:
		var visit := VISIT.new()
		var memory := {"last_day": 2, "response": "listen"}
		var sounds := PackedStringArray()
		var caption_time := 0.0
		var looking := true
		var speaking := false
		var fading := false
		visit.leave()
		for frame in 12 * hz:
			var dt := 1.0 / float(hz)
			if hz == 30 and frame % 3 == 0:
				dt *= 2.0
			visit.advance(dt, true, true, 9, memory, false)
			var card := visit.view(true)
			var face := gesture.listener(visit, mouse, briar)
			if not face.is_empty():
				looking = looking and face.focus.is_finite() and face.focus.x >= 1.0 and face.focus.x <= 3.0
			if not card.cue.is_empty():
				sounds.append(card.cue)
				looking = looking and face.focus == mouse and visit.view(false).line.is_empty()
			if card.line.begins_with("["):
				caption_time += dt
			if visit.phase == VISIT.Phase.OFFER:
				looking = looking and face.focus == mouse and face.age < 0.0
				memory = visit.proposal(true, 9, memory)
				visit.answered(true)
			elif visit.phase == VISIT.Phase.REPLY:
				if card.line.begins_with("Chibi"):
					speaking = speaking or (face.mode == &"speak" and face.focus == briar)
				if card.line.begins_with("Briar"):
					fading = fading or (face.mode == &"listen" and face.weight < 0.25)
			elif visit.phase == VISIT.Phase.FINISHED:
				break
		_check(visit.phase == VISIT.Phase.FINISHED and sounds == PackedStringArray(["snore", "little"]) \
				and absf(caption_time - 2.4) < 0.18 and looking and speaking and fading \
				and gesture.listener(visit, mouse, briar).is_empty(),
				"Both captions, the shared glance and release at %d frames per second" % hz)


func _test_listen_reading_rates() -> void:
	var gesture := GESTURE.new()
	var mouse := Vector3(1, 0, 0)
	var briar := Vector3(3, 0, 0)
	for hz in [12, 24, 30, 60, 90, 144]:
		for remembered in [false, true]:
			var visit := VISIT.new()
			var memory := {"last_day": 2, "response": "listen"} if remembered else {}
			var dt := 1.0 / float(hz)
			var sounds := PackedStringArray()
			var lead_time := 0.0
			var reply_time := 0.0
			var mouth_sync := true
			var spoke := false
			var listened := true
			visit.leave()
			for frame in 12 * hz:
				visit.advance(dt, true, true, 9, memory, false)
				var card := visit.view(true)
				var pose := gesture.sample(visit)
				var face := gesture.listener(visit, mouse, briar)
				if not card.cue.is_empty():
					sounds.append(card.cue)
				if not pose.is_empty():
					if pose.talk > 0.01 and not card.line.begins_with("Briar"):
						mouth_sync = false
					if visit.phase == VISIT.Phase.REPLY and pose.talk > 0.95:
						spoke = true
				if not face.is_empty() and face.mode != &"listen":
					listened = false
				if visit.phase == VISIT.Phase.OPENING and card.line == "Briar   ·   Remember the little snore?":
					lead_time += dt
				if visit.phase == VISIT.Phase.REPLY and card.line in [
					"Briar   ·   I stay for that second snore.", "Briar   ·   It’s nicer with you here."]:
					reply_time += dt
				if visit.phase == VISIT.Phase.OFFER:
					memory = visit.proposal(false, 9, memory)
					visit.answered(false)
				elif visit.phase == VISIT.Phase.FINISHED:
					break
			var expected := VISIT.QUIET_REPLY_TIME if remembered else VISIT.LISTEN_REPLY_TIME - VISIT.LISTEN_LINE_AT
			var lead_expected := VISIT.RETURN_LITTLE_AT - VISIT.WAIT_LINE_AT
			_check(expected >= 2.3 and expected <= 2.5 and visit.phase == VISIT.Phase.FINISHED
				and sounds == PackedStringArray(["snore", "little"]) and mouth_sync and spoke and listened
				and absf(reply_time - expected) <= 2.0 / float(hz)
				and (absf(lead_time - lead_expected) <= 2.0 / float(hz) if remembered else lead_time == 0.0),
				"Shared listen %s stays readable and synchronized at %d frames per second" % [remembered, hz])
