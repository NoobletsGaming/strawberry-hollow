extends Node
## Temporary nonverbal cues for the table performance.

var _player: AudioStreamPlayer
var _streams: Dictionary = {}

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_player = AudioStreamPlayer.new()
	_player.volume_db = -23.0
	add_child(_player)
	for kind in ["slurp", "laugh", "murmur", "breath", "paper", "pen", "keys", "child", "mum", "dad"]:
		_streams[kind] = _synthesize(kind)

func cue(kind: String, variation: int) -> void:
	if _player == null or not _streams.has(kind):
		return
	_player.stream = _streams[kind]
	_player.pitch_scale = 0.94 + 0.025 * float(variation % 5)
	_player.play()

func _synthesize(kind: String) -> AudioStreamWAV:
	var rate := 22050
	var seconds := 1.35 if kind in ["child", "mum", "dad"] else (0.65 if kind in ["murmur", "pen", "paper"] else 0.38)
	var count := int(seconds * rate)
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	var random := RandomNumberGenerator.new()
	random.seed = 293
	var phase := 0.0
	var noise := 0.0
	for i in count:
		var t := float(i) / rate
		var u := float(i) / count
		var env := sin(PI * u) * sin(PI * u)
		var white := random.randf_range(-1.0, 1.0)
		noise = lerpf(noise, white, 0.18)
		var value := 0.0
		match kind:
			"child", "mum", "dad":
				# Soft voiced syllables accompany the written line. Each family
				# member has a distinct register without synthesising words.
				var pitch := 440.0 if kind == "child" else (265.0 if kind == "mum" else 175.0)
				phase += TAU * (pitch + 24.0 * sin(t * 13.0) + 12.0 * sin(t * 23.0)) / rate
				var syllable := 0.32 + 0.68 * pow(0.5 + 0.5 * sin(t * 24.0), 2.0)
				value = (sin(phase) * 0.29 + sin(phase * 2.0) * 0.13 + noise * 0.20) * env * syllable
			"slurp":
				phase += TAU * (350.0 + 700.0 * u * u) / rate
				value = (sin(phase) * 0.22 + noise * 0.22) * env
			"laugh", "murmur", "breath":
				var pitch := 330.0 if kind == "laugh" else 175.0
				phase += TAU * (pitch + 35.0 * sin(t * 19.0)) / rate
				var pulse := 0.5 + 0.5 * sin(t * (36.0 if kind == "laugh" else 18.0))
				value = (sin(phase) * 0.28 + sin(phase * 2.0) * 0.12 + noise * 0.2) * env * pulse
				if kind == "breath":
					value = noise * env * 0.6
			"paper", "pen":
				var scratch := 0.5 + 0.5 * sin(t * (85.0 if kind == "pen" else 35.0))
				value = (white - noise) * env * scratch * 0.28
			"keys":
				var ping := exp(-fmod(t, 0.095) * 80.0) * exp(-t * 3.0)
				value = (sin(TAU * 2400.0 * t) + 0.5 * sin(TAU * 3400.0 * t)) * ping * 0.22
		bytes.encode_s16(i * 2, int(clampf(value, -1, 1) * 28000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = bytes
	return stream
