extends Node
## Tiny sounds close to the silk. Pip's rising question and falling reply share
## a vowel. The damped reed and droplets take their pitch from the same scale.

const RATE := 22050
const SCALE := [1.0, 1.12246, 1.33484, 1.49831, 1.68179]
var _voices: Array[AudioStreamPlayer] = []
var _bank: Dictionary = {}
var _index := 0

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_voices.append(p)
	build(&"dew", 0.51)
	build(&"reed", 0.28)
	build(&"question", 0.42)
	build(&"answer", 0.55)

func build(kind: StringName, duration: float) -> void:
	var data := PackedByteArray()
	var samples := int(RATE * duration)
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 727
	var phase := 0.0
	var air := 0.0
	for i in samples:
		var t := float(i) / RATE
		var u := t / duration
		var amp := 0.0
		var noise := rng.randf_range(-1.0, 1.0)
		air += (noise - air) * 0.12
		match kind:
			&"dew":
				# The bright surface tension attack settles into a round low note.
				var pitch := 659.25 + 810.0 * exp(-t * 82.0)
				phase += TAU * pitch / RATE
				amp = (sin(phase) * 0.58 + sin(phase * 2.014) * 0.26 * exp(-t * 11.0)) * exp(-t * 10.0)
				amp += sin(TAU * 329.63 * t) * 0.20 * exp(-t * 8.5)
				amp += (noise - air) * 0.11 * exp(-t * 150.0)
			&"reed":
				var knock := sin(TAU * 493.88 * t) + 0.57 * sin(TAU * 761.3 * t)
				amp = 0.38 * knock * exp(-t * 25.0) + (air * 1.07 + noise * 0.04) * sin(PI * u) * (1.0 - u)
			_:
				var ask := kind == &"question"
				var syllable := u if ask else fposmod(u * 2.0, 1.0)
				var note := 358.0 + smoothstep(0.28, 0.83, u) * 169.0 if ask else 490.0 - 146.0 * u
				note += 24.0 * sin(syllable * PI) + 4.0 * sin(t * 37.0)
				phase += TAU * note / RATE
				var vowel := sin(phase) + 0.24 * sin(phase * 2.0) + 0.06 * sin(phase * 3.0)
				var envelope := smoothstep(0.0, 0.2, syllable) * (1.0 - smoothstep(0.58, 1.0, syllable))
				amp = (vowel * 0.37 + air * 0.16) * envelope * (1.0 - u * 0.27)
		amp *= smoothstep(0.0, 0.003, t) * (1.0 - smoothstep(0.92, 1.0, u))
		data.encode_s16(2 * i, roundi(32767.0 * clampf(amp, -0.96, 0.96)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	_bank[kind] = stream

func play(kind: StringName, pitch := 1.0, volume := -18.0) -> void:
	if not _bank.has(kind):
		return
	var voice := _voices[_index]
	_index = (_index + 1) % _voices.size()
	voice.stream = _bank[kind]
	voice.volume_db = volume
	voice.pitch_scale = pitch
	voice.play()

func droplet(uv: Vector2, number: int) -> void:
	var note := clampi(roundi((1.0 - uv.y) * 4.0), 0, 4)
	var pitch := float(SCALE[note]) * (0.93 + uv.x * 0.055 + 0.009 * sin(number * 2.4))
	play(&"dew", pitch, -17.5 if number < 6 else -20.0)
