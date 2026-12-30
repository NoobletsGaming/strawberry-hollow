extends "res://tests/sandboxed_test.gd"
## Pure synthesis and scheduling checks. No device output is required.

const VOICE := preload("res://features/hollow/glen/blooms/garden_voice.gd")
const SOUND := preload("res://features/hollow/glen/blooms/garden_sound.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _valid(stream: AudioStreamWAV) -> bool:
	if stream == null or stream.mix_rate != VOICE.RATE or stream.data.size() < 100:
		return false
	var bytes := stream.data
	var peak := 0
	for i in range(0, bytes.size(), 32):
		peak = maxi(peak, absi(bytes.decode_s16(i)))
	return peak > 12 and peak <= 30146


func _run() -> void:
	var notes: Array[PackedByteArray] = []
	for i in 6:
		var note := VOICE.stream("note", i, 0)
		_check(_valid(note), "Species %d has a bounded audible note" % i)
		_check(VOICE.stream("note", i, 0) == note, "Species %d reuses its clip" % i)
		for previous in notes:
			_check(previous != note.data, "Species %d has a distinct phrase" % i)
		notes.append(note.data)
	for kind in ["tickle", "water", "plant", "gather", "pollen", "cross", "brush", "rustle"]:
		var clip := VOICE.stream(kind)
		_check(_valid(clip), kind + " has a bounded audible clip")
	_check(VOICE.synthesize("unknown") == null, "Unknown cues are rejected")
	_check(VOICE.stream("note", 1, 0).data != VOICE.stream("note", 1, 1).data,
		"Individual timing varies")
	var flower := {"point": Vector3(1, 0, 0), "growth": 1.0, "open": 1.0}
	_check(SOUND.eligible(flower, Vector3.ZERO), "A nearby open bloom can sound")
	_check(not SOUND.eligible(flower, Vector3(12, 0, 0)), "Distant blooms stay quiet")
	flower.open = 0.2
	_check(not SOUND.eligible(flower, Vector3.ZERO), "Closed blooms stay quiet")
	flower.open = 1.0
	flower.growth = 0.3
	_check(not SOUND.eligible(flower, Vector3.ZERO), "Shoots stay quiet")
	_check(not SOUND.eligible({}, Vector3.ZERO), "Missing points stay quiet")
	var sound := SOUND.new()
	root.add_child(sound)
	sound.set_enabled(false)
	_check(not sound.cue("water", "bell", 0, Vector3.ZERO), "Disabled sound is silent")
	sound.advance(20.0, [flower], Vector3.ZERO)
	sound.free()
	quit(1 if failures else 0)
