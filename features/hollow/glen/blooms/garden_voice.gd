extends RefCounted
## Small, original, deterministic sounds. The noise is filtered into leaf
## swishes and damp soil. The six tuned voices share the clearing's scale.

const RATE := 22050
const NOTES := [329.63, 369.99, 440.0, 493.88, 554.37]
const SPECIES := ["bell", "star", "cup", "lantern", "plume", "moon"]
const PHRASES := [
	[[0.0, 0], [0.21, 2]],
	[[0.0, 3], [0.115, 1], [0.29, 3]],
	[[0.0, 1], [0.24, 0]],
	[[0.0, 2], [0.29, 4]],
	[[0.0, 1], [0.13, 2], [0.31, 1]],
	[[0.0, 4], [0.26, 2]]
]
const PARTIALS := [
	[1.0, 0.28, 0.12], [1.0, 0.14, 0.24], [1.0, 0.35, 0.08],
	[1.0, 0.17, 0.17], [1.0, 0.23, 0.20], [1.0, 0.31, 0.06]
]

static var _cache: Dictionary = {}


static func species_index(species: String) -> int:
	return maxi(0, SPECIES.find(species))


static func stream(kind: String, species: int = 0, variant: int = 0) -> AudioStreamWAV:
	var s := clampi(species, 0, SPECIES.size() - 1) if kind == "note" else 0
	var v := posmod(variant, 2) if kind == "note" else 0
	var key := "%s:%d:%d" % [kind, s, v]
	if not _cache.has(key):
		_cache[key] = synthesize(kind, s, v)
	return _cache[key]


static func synthesize(kind: String, species: int = 0, variant: int = 0) -> AudioStreamWAV:
	var s := clampi(species, 0, SPECIES.size() - 1)
	var v := posmod(variant, 2)
	var duration := 0.65
	match kind:
		"note": duration = 1.08
		"tickle": duration = 0.86
		"water": duration = 0.76
		"plant": duration = 0.42
		"gather": duration = 0.52
		"pollen", "cross": duration = 0.59
		"brush": duration = 0.72
		"rustle": duration = 0.81
		_: return null
	var count := roundi(duration * RATE)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9731 + s * 71 + v * 13
	var low := 0.0
	var slower := 0.0
	for i in count:
		var t := float(i) / RATE
		var u := float(i) / count
		var white := rng.randf_range(-1.0, 1.0)
		low += 0.20 * (white - low)
		slower += 0.032 * (white - slower)
		var fibre := 0.72 * (low - slower) + 0.15 * (white - low)
		var value := 0.0
		match kind:
			"note":
				value = _phrase(t, s, v) + fibre * 0.022 * sin(PI * u)
			"tickle":
				# Two hesitant touches, then a quick leaf flutter.
				var env := _swish(t, 0.015, 0.17) + 0.76 * _swish(t, 0.23, 0.16)
				var flutter := _swish(t, 0.43, 0.40) * (0.55 + 0.45 * sin(t * 102.0))
				value = fibre * (0.72 * env + 1.18 * flutter)
				value += 0.025 * sin(TAU * 770.0 * t + 1.2 * sin(54.0 * t)) * flutter
			"water":
				for hit in [0.018, 0.105, 0.198, 0.319, 0.447, 0.535]:
					var age: float = t - float(hit)
					if age >= 0.0 and age < 0.18:
						var pulse := exp(-age * 37.0) * smoothstep(0.0, 0.0015, age)
						# A falling liquid ping over the soft thud of wet earth.
						var phase := TAU * (610.0 * age + 4.6 * (1.0 - exp(-age * 90.0)))
						value += pulse * (0.24 * sin(phase) + 0.33 * fibre)
						value += 0.16 * slower * exp(-age * 24.0)
			"plant":
				value = fibre * 0.85 * _swish(t, 0.005, 0.40)
				value += _seed_tap(t - 0.19, 0.72) + _seed_tap(t - 0.28, 0.36)
			"gather":
				value = fibre * 0.45 * _swish(t, 0.02, 0.34)
				value += _seed_tap(t - 0.15, 0.70) + _seed_tap(t - 0.26, 0.48) + _seed_tap(t - 0.36, 0.32)
			"pollen", "cross":
				var swell := _swish(t, 0.0, 0.55)
				value = fibre * swell * (0.64 + 0.19 * sin(79.0 * t))
				value += _seed_tap(t - 0.20, 0.30) + _seed_tap(t - 0.36, 0.25)
				if kind == "cross":
					value += 0.08 * sin(TAU * 440.0 * t) * swell
			"brush":
				value = fibre * _swish(t, 0.0, 0.70) * (0.74 + 0.18 * sin(t * 48.0))
			"rustle":
				value = fibre * 0.64 * _swish(t, 0.0, 0.80) * (0.76 + 0.24 * sin(t * 21.0))
		value *= smoothstep(0.0, 0.004, t) * (1.0 - smoothstep(0.94, 1.0, u))
		bytes.encode_s16(i * 2, roundi(32767.0 * clampf(value, -0.92, 0.92)))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = bytes
	return out


static func _swish(t: float, start: float, length: float) -> float:
	var u := clampf((t - start) / length, 0.0, 1.0)
	return sin(PI * u) * sin(PI * u)


static func _seed_tap(age: float, level: float) -> float:
	if age <= 0.0 or age >= 0.13:
		return 0.0
	var env := smoothstep(0.0, 0.001, age) * exp(-age * 48.0)
	return level * env * (0.22 * sin(TAU * 410.0 * age) + 0.12 * sin(TAU * 647.0 * age))


static func _phrase(t: float, species: int, variant: int) -> float:
	var value := 0.0
	for event in PHRASES[species]:
		var onset := float(event[0])
		if variant == 1 and onset > 0.0:
			onset += 0.025
		var age := t - onset
		if age <= 0.0 or age >= 0.72:
			continue
		var f := float(NOTES[int(event[1])])
		var p: Array = PARTIALS[species]
		var env := smoothstep(0.0, 0.014, age) * exp(-age * 5.7) * (1.0 - smoothstep(0.56, 0.72, age))
		var phase := TAU * f * age
		var tone := sin(phase) * float(p[0]) + sin(phase * 2.006) * float(p[1]) * exp(-age * 3.0)
		tone += sin(phase * 3.014) * float(p[2]) * exp(-age * 6.0)
		value += 0.43 * tone * env
	return value
