extends "res://tests/sandboxed_test.gd"
## Pure timing and ownership checks. No audio devices or playback are used.

const CHORUS := preload("res://features/hollow/immersion/chorus.gd")
const VISITOR := preload("res://features/hollow/immersion/visitor.gd")
const SOUNDS := preload("res://features/hollow/immersion/soundscape.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		push_error(why)


func _run() -> void:
	var calls := CHORUS.new()
	calls.reset(26)
	var a := VISITOR.new()
	var b := VISITOR.new()
	a.setup(CHORUS.SIDE + Vector3(-1.04, 0, 0), 0)
	b.setup(CHORUS.SIDE + Vector3(1.04, 0, 0), 1)
	var pair: Array[VISITOR] = [a, b]
	for bird in pair:
		bird.phase = VISITOR.Phase.REST
		bird.age = 1.
		bird.song_age = 30.
		bird._peck_age = 3.

	# Only a peck whose tail would meet the answer is postponed.
	b._peck_wait = .2
	calls._reserve_answer(b, 1.7)
	_check(is_equal_approx(b._peck_wait, .2), "Earlier peck stays put")
	b._peck_wait = 1.35
	calls._reserve_answer(b, 1.7)
	_check(b._peck_wait > 1.7, "Conflicting peck waits for the answer")
	b._peck_wait = 2.5
	calls._reserve_answer(b, 1.7)
	_check(is_equal_approx(b._peck_wait, 2.5), "Later peck stays put")

	var sounds := SOUNDS.new()
	root.add_child(sounds)
	sounds.bind_chorus(calls)
	var heard: Array[StringName] = []
	calls.cue.connect(func(kind: StringName, _variant: int, _point: Vector3, _pitch: float, _db: float):
		heard.append(kind)
		if kind == &"wren" or kind == &"answer" or kind == &"peep":
			# Exercise the same synchronous source handoff without playing audio.
			sounds._claim_voice(kind)
	)

	# If a peck slips through, wait only its tail and consume no random draws.
	calls._hush = false
	calls._nearby = true
	calls._answer = 1
	calls._song_wait = 0.
	b._peck_age = .12
	b._peck_wait = -1.
	var rng_before := calls._rng.state
	calls.advance(.01, pair, CHORUS.SIDE, true, 8., 0.)
	_check(calls._answer == 1 and calls._song_wait > .4 and heard.is_empty(), "Peck tail defers once")
	_check(calls._rng.state == rng_before, "Deferring does not draw randomness")
	b._peck_age = .55
	calls._song_wait = 0.
	calls.advance(.01, pair, CHORUS.SIDE, true, 8., 0.)
	_check(heard.size() == 1 and heard[0] == &"answer", "Answer is delivered once")
	_check(sounds._speaker == b, "Answer claims its actual speaker")

	# The other adult leaving cannot fade this voice.
	a.depart()
	_check(is_equal_approx(sounds._voice_gain(.07), 1.), "Partner departure does not fade answer")
	b.depart()
	_check(is_equal_approx(sounds._voice_gain(.07), .5), "Speaker fades over half the interval")
	_check(is_zero_approx(sounds._voice_gain(.07)), "Speaker fade completes")
	sounds._claim_voice(&"peep")
	_check(sounds._speaker == null and is_equal_approx(sounds._voice_gain(.2), 1.), "Young voice is independent")

	# A pending answer must never survive a quiet state or a range exit.
	calls._answer = 1
	calls.advance(.01, pair, CHORUS.SIDE, false, 8., 0.)
	_check(calls._answer == -1, "Quiet cancels pending answer")
	calls._answer = 1
	calls.advance(.01, pair, CHORUS.SIDE + Vector3(20, 0, 0), true, 8., 0.)
	_check(calls._answer == -1 and heard.size() == 1, "Range exit cancels without playback")
	sounds.hush()
	_check(sounds._speaker == null, "Hush releases ownership")
	sounds.queue_free()
	print("Wren handoff failures ", failures)
	quit(int(failures > 0))
