extends "res://tests/sandboxed_test.gd"
## Water beds wrap cleanly and short details remain dry one-shots.

const Water := preload("res://features/hollow/immersion/stream/sound/water.gd")
const KINDS := [&"current", &"ring", &"rush"]
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[FAIL] ", label)


func _run() -> void:
	var book := Water.new()
	_check(book.wave(&"missing") == null, "Unknown sound is silent")
	for kind: StringName in KINDS:
		var previous := PackedByteArray()
		for variant in 2:
			var clip: AudioStreamWAV = book.wave(kind, variant)
			var label := "%s %d" % [kind, variant]
			_check(clip != null, label + " loads")
			if clip == null:
				continue
			_check(clip == book.wave(kind, variant), label + " cached")
			_check(clip.format == AudioStreamWAV.FORMAT_16_BITS and not clip.stereo
				and clip.mix_rate == 24000, label + " mono 24 kHz PCM")
			var is_loop := kind == &"current"
			if is_loop:
				_check(clip.get_length() >= 10.0 and clip.get_length() <= 16.0, label + " length")
				_check(clip.loop_mode == AudioStreamWAV.LOOP_FORWARD and clip.loop_begin == 0,
					label + " forward loop from start")
			else:
				_check(clip.get_length() > 0.4 and clip.get_length() < 1.3, label + " length")
				_check(clip.loop_mode == AudioStreamWAV.LOOP_DISABLED, label + " one-shot")
			var bytes := clip.data
			_check(bytes.size() >= 4, label + " has PCM")
			if bytes.size() < 4:
				continue
			var frames := bytes.size() >> 1
			if is_loop:
				_check(clip.loop_end >= frames - 1 and clip.loop_end <= frames, label + " full loop")
			var total := 0
			var energy := 0.0
			var diff_energy := 0.0
			var peak := 0
			var prior := bytes.decode_s16(0)
			for i in range(0, bytes.size(), 2):
				var sample := bytes.decode_s16(i)
				total += sample
				energy += float(sample) * float(sample)
				diff_energy += float(sample - prior) * float(sample - prior)
				peak = maxi(peak, absi(sample))
				prior = sample
			var rms := sqrt(energy / frames) / 32768.0
			var min_rms := 0.008 if kind == &"ring" else 0.035
			_check(peak > 11000 and peak < 14500, label + " peak")
			_check(rms > min_rms and rms < 0.14, label + " RMS")
			_check(absf(float(total) / frames) < 5.0, label + " DC")
			var first := bytes.decode_s16(0)
			var last := bytes.decode_s16(bytes.size() - 2)
			if is_loop:
				var typical_step := sqrt(diff_energy / frames)
				_check(absf(float(first - last)) < maxf(1200.0, typical_step * 5.0),
					label + " smooth wrap")
			else:
				_check(absi(first) < 100 and absi(last) < 100, label + " soft ends")
			if not previous.is_empty():
				_check(bytes != previous, label + " distinct")
			previous = bytes
		_check(book.wave(kind, -1) == book.wave(kind, 1), "%s wraps variants" % kind)
	print("=== IMMERSION WATER: %d failures ===" % failures)
	quit(0 if failures == 0 else 1)
