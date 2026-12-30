extends "res://tests/sandboxed_test.gd"
## The seasonal gestures are dry, short PCM one-shots with soft edges.

const Leafbook := preload("res://features/hollow/immersion/sound/leafbook.gd")
const KINDS := [&"nest", &"leaf", &"seed", &"stem"]
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[FAIL] ", label)


func _run() -> void:
	var book := Leafbook.new()
	_check(book.wave(&"missing", 0) == null, "Unknown gesture is silent")
	for kind: StringName in KINDS:
		var previous := PackedByteArray()
		for variant in 2:
			var clip: AudioStreamWAV = book.wave(kind, variant)
			_check(clip != null, "%s %d loads" % [kind, variant])
			if clip == null:
				continue
			_check(book.wave(kind, variant) == clip, "%s %d cached" % [kind, variant])
			_check(not clip.stereo and clip.format == AudioStreamWAV.FORMAT_16_BITS,
				"%s %d is mono PCM" % [kind, variant])
			_check(clip.mix_rate == 24000 and clip.get_length() > 0.4 and clip.get_length() <= 1.3,
				"%s %d rate and duration" % [kind, variant])
			_check(clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, "%s %d is a one-shot" % [kind, variant])
			var bytes := clip.data
			_check(bytes.size() >= 4, "%s %d has PCM" % [kind, variant])
			if bytes.size() < 4:
				continue
			var total := 0
			var energy := 0.0
			var peak := 0
			for i in range(0, bytes.size(), 2):
				var sample := bytes.decode_s16(i)
				total += sample
				energy += float(sample) * float(sample)
				peak = maxi(peak, absi(sample))
			var count := bytes.size() / 2.0
			var rms := sqrt(energy / count) / 32768.0
			_check(absi(bytes.decode_s16(0)) < 100 and absi(bytes.decode_s16(bytes.size()-2)) < 100,
				"%s %d has soft ends" % [kind, variant])
			_check(peak > 12000 and peak < 16000, "%s %d peak" % [kind, variant])
			_check(absf(float(total) / count) < 5.0, "%s %d DC" % [kind, variant])
			_check(rms > 0.025 and rms < 0.13, "%s %d RMS" % [kind, variant])
			if not previous.is_empty():
				_check(bytes != previous, "%s %d is distinct" % [kind, variant])
			previous = bytes
		_check(book.wave(kind, -1) == book.wave(kind, 1), "%s wraps variants" % kind)
	print("=== IMMERSION LEAFBOOK: %d failures ===" % failures)
	quit(0 if failures == 0 else 1)
