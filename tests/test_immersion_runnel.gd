extends "res://tests/sandboxed_test.gd"
## The close creek is a long, quiet, full-loop PCM bed.

const PATH := "res://features/hollow/immersion/canopy/sound/runnel.wav"
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("[FAIL] ", label)


func _run() -> void:
	var clip := load(PATH) as AudioStreamWAV
	_check(clip != null, "Runnel loads")
	if clip == null:
		quit(1)
		return
	_check(clip.format == AudioStreamWAV.FORMAT_16_BITS and not clip.stereo and clip.mix_rate == 24000,
		"Mono 24 kHz signed PCM")
	_check(clip.get_length() >= 23.0 and clip.get_length() <= 31.0, "Long runnel period")
	var bytes := clip.data
	var frames := bytes.size() >> 1
	_check(clip.loop_mode == AudioStreamWAV.LOOP_FORWARD and clip.loop_begin == 0
		and clip.loop_end >= frames - 1 and clip.loop_end <= frames, "Full forward loop")
	if frames < 2400:
		_check(false, "Enough PCM for level and seam checks")
		quit(1)
		return
	var energy := 0.0
	var steps := 0.0
	var total := 0
	var peak := 0
	var prior := bytes.decode_s16(0)
	var window := 0.0
	var levels: Array[float] = []
	for frame in frames:
		var value := bytes.decode_s16(frame * 2)
		total += value
		var square := float(value) * value
		energy += square
		window += square
		var step := value - prior
		steps += float(step) * step
		peak = maxi(peak, absi(value))
		prior = value
		if (frame + 1) % 2400 == 0:
			levels.append(sqrt(window / 2400.0) / 32768.0)
			window = 0.0
	var rms := sqrt(energy / frames) / 32768.0
	var step_rms := sqrt(steps / frames)
	var seam := absi(bytes.decode_s16(0) - bytes.decode_s16(bytes.size() - 2))
	_check(rms > .019 and rms < .024, "Quiet reference level")
	_check(peak > 3000 and peak < 8500, "Controlled peaks")
	_check(absf(float(total) / frames) < 5.0, "Negligible DC")
	_check(seam < maxf(1200.0, step_rms * 6.0), "Seam matches ordinary sample steps")
	_check(step_rms / maxf(1.0, rms * 32768.0) > .15
		and step_rms / maxf(1.0, rms * 32768.0) < .65, "A soft high end on the stream")
	levels.sort()
	var low := levels[int((levels.size() - 1) * .10)]
	var high := levels[int((levels.size() - 1) * .90)]
	var range_db := linear_to_db(high / maxf(low, .00001))
	_check(range_db > 2.4 and range_db < 7.7, "Subtle, continuous flow")
	print("RUNNEL RMS ", linear_to_db(rms), " dBFS, seam ", seam,
		" PCM units, step RMS ", step_rms, ", 10–90% span ", range_db, " dB")
	print("=== IMMERSION RUNNEL: %d failures ===" % failures)
	quit(0 if failures == 0 else 1)
