extends "res://tests/sandboxed_test.gd"
## The learner's calls and two contacts are short, dry, distinct one-shots.

const Young := preload("res://features/hollow/immersion/family/sound/young_sound.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[FAIL] ", label)


func _run() -> void:
	var book := Young.new()
	_check(book.wave(&"unknown") == null, "Unknown kind is silent")
	for kind: StringName in [&"peep", &"hop"]:
		var count := int(Young.COUNTS[kind])
		var previous := PackedByteArray()
		for variant in count:
			var clip: AudioStreamWAV = book.wave(kind, variant)
			var label := "%s %d" % [kind, variant]
			_check(clip != null, label + " loads")
			if clip == null:
				continue
			_check(clip == book.wave(kind, variant + count), label + " cached")
			_check(clip.format == AudioStreamWAV.FORMAT_16_BITS and not clip.stereo
				and clip.mix_rate == 24000, label + " mono 24 kHz PCM")
			_check(clip.loop_mode == AudioStreamWAV.LOOP_DISABLED and clip.get_length() > .15
				and clip.get_length() < 1.0, label + " short one-shot")
			var bytes := clip.data
			if bytes.size() < 4:
				_check(false, label + " has no PCM")
				continue
			var total := 0
			var energy := 0.0
			var peak := 0
			for i in range(0, bytes.size(), 2):
				var sample := bytes.decode_s16(i)
				total += sample
				energy += float(sample) * sample
				peak = maxi(peak, absi(sample))
			var frames := bytes.size() >> 1
			var rms := sqrt(energy / frames) / 32768.0
			_check(peak > 8000 and peak < 14000, label + " peak")
			_check(rms > .018 and rms < .18, label + " RMS")
			_check(absf(float(total) / frames) < 5.0, label + " DC")
			_check(absi(bytes.decode_s16(0)) < 100 and absi(bytes.decode_s16(bytes.size() - 2)) < 100,
				label + " soft ends")
			_check(previous.is_empty() or previous != bytes, label + " distinct")
			previous = bytes
		_check(book.wave(kind, -1) == book.wave(kind, count - 1), "%s negative wrap" % kind)
	for variant in 3:
		var voiced := 0
		for frame in 100:
			var amount := Young.throat(variant, frame * .01)
			_check(is_finite(amount) and amount >= 0.0 and amount <= 1.0, "Bounded throat")
			if amount > .1:
				voiced += 1
		_check(voiced > 10 and Young.throat(variant, .99) == 0.0 and Young.throat(variant, -.01) == 0.0,
			"Throat moves during the phrase and rests afterwards")
	_check(Young.throat(0, .20) == 0.0 and Young.throat(0, .09) > .2,
		"Throat rests in the gap between notes")
	_check(Young.throat(3, .09) == Young.throat(0, .09) and Young.throat(0, NAN) == 0.0,
		"Throat wraps variants and rejects invalid time")
	print("=== IMMERSION YOUNG SOUND: %d failures ===" % failures)
	quit(0 if failures == 0 else 1)
