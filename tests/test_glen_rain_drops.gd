extends "res://tests/sandboxed_test.gd"
## Checks source shape, pitch, routing and interruption. Listening is a separate QA pass.

const DROPS := preload("res://features/hollow/glen/rain/drops.gd")
const VOICE := preload("res://features/hollow/glen/blooms/garden_voice.gd")
const SOUND := preload("res://features/hollow/glen/blooms/garden_sound.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)


func _run() -> void:
	var water := VOICE.stream("water")
	var drop := DROPS.drop_stream()
	_check(drop != null and drop == DROPS.drop_stream(), "One cached water transient")
	if drop != null:
		var data := drop.data
		var n := data.size() >> 1
		var peak := 0
		for i in n:
			peak = maxi(peak, absi(data.decode_s16(i * 2)))
		_check(drop.mix_rate == water.mix_rate and drop.format == AudioStreamWAV.FORMAT_16_BITS \
			and not drop.stereo and float(n) / drop.mix_rate < 0.105 and peak > 100 \
			and data.decode_s16(data.size() - 2) == 0, "Single tapered, non-silent drop before the next splash")
	_check(DROPS.pitch(-1) == 0.0 and DROPS.pitch(3) == 0.0 \
		and DROPS.pitch(0) < DROPS.pitch(1) and DROPS.pitch(1) < DROPS.pitch(2) \
		and is_equal_approx(DROPS.pitch(1) / DROPS.pitch(0), pow(2.0, 3.0 / 12.0)) \
		and is_equal_approx(DROPS.pitch(2) / DROPS.pitch(1), pow(2.0, 4.0 / 12.0)), "Three distinct pitches")
	var rain := Node3D.new()
	root.add_child(rain)
	rain.position = Vector3(5, 2, -3)
	var sound := SOUND.new()
	rain.add_child(sound)
	var drops := DROPS.new()
	rain.add_child(drops)
	drops.position = Vector3(0.4, 0.1, -0.2)
	drops.setup(sound)
	var point := Vector3(-1.0, 0.4, -2.0)
	_check(not drops.strike(-1, point, false) and not drops.strike(3, point, false) \
		and not drops.strike(0, Vector3(INF, 0, 0), false), "Invalid strikes are silent")
	_check(drops.strike(0, point, false), "A finger strike is accepted")
	var voice: AudioStreamPlayer3D = drops._voices[0]
	_check(voice.bus == &"Foley" and voice.stream == drop and is_equal_approx(voice.pitch_scale, DROPS.pitch(0)) \
		and voice.to_global(Vector3.ZERO).is_equal_approx(rain.to_global(point)), "Foley uses the rain-local point and pitch")
	_check(drops.strike(2, point, true), "An answering strike is accepted")
	voice = drops._voices[1]
	_check(is_equal_approx(voice.pitch_scale, DROPS.pitch(2)) and is_equal_approx(voice.volume_db, -17.5),
		"The answer retains its pitch at a softer level")
	sound.set_enabled(false)
	drops._process(0.0)
	_check(not drops.strike(1, point, false) and not drops._voices[0].playing and not drops._voices[1].playing,
		"Disabling garden sound silences the exchange")
	sound.set_enabled(true)
	drops.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not drops.strike(1, point, false), "Focus loss vetoes strikes")
	drops.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	paused = true
	_check(not drops.strike(1, point, false), "Pause vetoes strikes")
	paused = false
	_check(drops.strike(1, point, false), "A new strike works after resuming")
	drops.stop()
	_check(not drops._voices[0].playing and not drops._voices[1].playing, "Leaving stops both voices")
	rain.free()
	quit(1 if failures else 0)
