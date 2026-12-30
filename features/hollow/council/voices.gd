extends Node
## Little non-verbal phrases. Repeat vowel colours rather than whole lines.
## Keep the pitch contour of Pip's earlier questions. The workroom slowly
## falls quiet when her feet touch the root.

const RATE := 22050
const CREAK := preload("res://assets/audio/grove/SFX_Grove_SlingCreak.wav")
const ROOM := preload("res://assets/audio/grove/SFX_Grove_MorningMurmur.wav")
# Begin, timbre, pitch, dB. The quiet consonant before the vowel is part of it.
const CUES := {
	&"arrival": [[0.12, 5, 0.91, -27]],
	&"measure": [[0.28, 1, 1.18, -18], [0.92, 2, 1.22, -21], [1.80, 1, 1.08, -20]],
	&"loss": [[0.44, 2, 0.82, -18], [1.25, 3, 0.91, -20], [2.12, 4, 1.14, -25], [2.45, 3, 0.76, -20]],
	&"rule": [[0.28, 3, 0.69, -17], [0.99, 2, 0.68, -17], [1.65, 0, 0.61, -20], [2.21, 3, 0.64, -19]],
	&"know": [[0.16, 0, 0.94, -23]],
	&"ask": [[0.25, 2, 0.67, -19], [1.02, 1, 0.68, -18]],
	&"stand": [[1.97, 0, 0.94, -21], [2.51, 2, 1.01, -17], [3.02, 3, 0.94, -19]],
	&"appeal": [[0.34, 2, 1.01, -18], [0.91, 1, 0.99, -19], [1.8, 2, 1.12, -18], [2.34, 0, 1.09, -20]],
	&"wish": [[1.06, 0, 0.94, -21], [1.59, 2, 1.00, -18], [2.08, 1, 1.03, -17]],
	&"huddle": [[0.07, 5, 1.08, -28], [0.29, 2, 0.64, -29], [0.48, 0, 1.15, -32], [1.02, 3, 0.78, -29], [1.71, 4, 0.92, -25], [2.53, 1, 0.82, -27]],
	&"try": [[0.36, 2, 0.64, -19], [1.20, 3, 0.71, -20], [2.28, 1, 0.69, -18], [3.03, 0, 0.74, -19]],
	&"errand": [[0.24, 2, 0.81, -19], [0.84, 3, 0.84, -18], [1.68, 4, 1.18, -27], [2.02, 2, 0.86, -19], [2.68, 1, 0.85, -19]],
	&"follow": [[0.19, 2, 0.91, -20]],
	&"farewell": [[0.22, 2, 0.84, -20], [0.77, 1, 0.93, -22]],
	&"verdict": [[0.22, 2, 0.73, -19], [0.96, 3, 0.78, -19], [1.69, 1, 0.76, -20],
		[2.57, 0, 0.92, -18], [3.17, 2, 0.97, -19]],
	&"host": [[0.22, 2, 0.89, -19], [1.09, 0, 0.97, -20], [2.09, 1, 0.93, -21]],
}
var _circle: Array[AudioStreamPlayer] = []
var _palette: Array[AudioStream] = []
var _seat := 0
var _next := 0
var _line: Array = []

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for n in 5:
		var channel := AudioStreamPlayer.new()
		channel.bus = &"SFX"
		add_child(channel)
		_circle.append(channel)
	for n in 4:
		_palette.append(_call(n))
	_palette.append(CREAK)
	_palette.append(ROOM)

func _call(n: int) -> AudioStreamWAV:
	var samples := int(RATE * (0.34 if n == 0 else 0.47))
	var stream := AudioStreamWAV.new()
	var data := PackedByteArray()
	data.resize(samples * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 752 + n
	var phase := 0.0
	var wind := 0.0
	for i in samples:
		var u := float(i) / samples
		var z := fposmod(u * 2.0, 1.0) if n == 2 else u
		var lift := sin(PI * z)
		var tone := 398.0 + 28.0 * lift + 4.0 * sin(17.0 * u)
		match n:
			0: tone -= u * 84.0
			1: tone += 134.0 * smoothstep(0.16, 0.84, u) - 66.0
			2: tone += 47.0 - u * 104.0
			3: tone += 31.0 * lift - 77.0 * smoothstep(0.39, 1.0, u)
		phase += TAU * tone / RATE
		var breath := rng.randf_range(-1.0, 1.0)
		wind += (breath - wind) * 0.20
		var shape := smoothstep(0.03, 0.25, z) * (1.0 - smoothstep(0.49, 1.0, z))
		var vowel := sin(phase) + (0.11 + lift * 0.19) * sin(2 * phase)
		vowel += 0.086 * sin(3 * phase + 0.4) + 0.063 * sin(4 * phase + lift)
		var value := (vowel * 0.39 + 0.15 * wind) * shape + wind * 0.14 * lift * (1.0 - z)
		data.encode_s16(i * 2, roundi(32767 * clampf(value, -0.95, 0.95)))
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream

func start(beat: StringName) -> void:
	_next = 0
	_line = CUES.get(beat, [])
	# Do not let a looping ambience follow them down the path.
	for channel in _circle:
		if channel.stream == ROOM:
			channel.stop()

func advance(_beat: StringName, t: float) -> void:
	if _circle.is_empty():
		return
	while _next < _line.size() and t >= float(_line[_next][0]):
		var cue: Array = _line[_next]
		_next += 1
		if t > float(cue[0]) + 0.33:
			continue
		var channel := _circle[_seat]
		_seat = (_seat + 1) % _circle.size()
		channel.stream = _palette[cue[1]]
		channel.pitch_scale = cue[2]
		channel.volume_db = cue[3]
		channel.play()
