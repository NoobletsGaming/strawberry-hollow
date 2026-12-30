extends "res://tests/sandboxed_test.gd"
## The meadow library contains short, dry, mono one-shots, with no playback.

const Songbook := preload("res://features/hollow/immersion/sound/songbook.gd")
const VARIANTS := {&"wren": 3, &"answer": 3, &"flutter": 2, &"reed": 2, &"cricket": 2}
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[FAIL] ", label)


func _run() -> void:
	var book := Songbook.new()
	_check(book.wave(&"missing", 0) == null, "Unknown calls are silent")
	for id: StringName in VARIANTS:
		var previous := PackedByteArray()
		for variant in int(VARIANTS[id]):
			var clip: AudioStreamWAV = book.wave(id, variant)
			_check(clip != null, "%s %d loads" % [id, variant])
			if clip == null:
				continue
			_check(book.wave(id, variant) == clip, "%s %d cached" % [id, variant])
			_check(not clip.stereo and clip.format == AudioStreamWAV.FORMAT_16_BITS,
				"%s %d is mono PCM" % [id, variant])
			_check(clip.mix_rate == 24000 and clip.get_length() > 0.1 and clip.get_length() <= 2.4,
				"%s %d rate and duration" % [id, variant])
			_check(clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s %d is a one-shot" % [id, variant])
			var bytes := clip.data
			_check(bytes.size() >= 4, "%s %d has PCM" % [id, variant])
			if bytes.size() < 4:
				continue
			var total := 0
			var peak := 0
			for i in range(0, bytes.size(), 2):
				var sample := bytes.decode_s16(i)
				total += sample
				peak = maxi(peak, absi(sample))
			_check(absi(bytes.decode_s16(0)) < 100 and absi(bytes.decode_s16(bytes.size()-2)) < 100,
				"%s %d has soft ends" % [id, variant])
			_check(peak > 12000 and peak < 20000, "%s %d peak" % [id, variant])
			_check(absf(float(total) / (bytes.size() / 2.0)) < 5.0, "%s %d DC" % [id, variant])
			if not previous.is_empty():
				_check(bytes != previous, "%s %d is distinct" % [id, variant])
			previous = bytes
		_check(book.wave(id, -1) == book.wave(id, int(VARIANTS[id])-1), "%s wraps variants" % id)
	print("=== IMMERSION SONGBOOK: %d failures ===" % failures)
	quit(0 if failures == 0 else 1)
