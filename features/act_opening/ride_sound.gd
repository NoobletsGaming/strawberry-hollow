extends Node
## A quiet, wordless temporary sound score.

const SPEECH := [
	[29.0, 31.5, "Chibi  ·  Look, a boat!"],
	[31.8, 34.4, "Mum  ·  I see it, love."]
]

var road: AudioStreamPlayer
var birds: AudioStreamPlayer
var tick: AudioStreamPlayer
var breath: AudioStreamPlayer
var murmur: AudioStreamPlayer
var answer: AudioStreamPlayer
var cue_index := 0
var last_tick := -1

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	road = _player(_make_stream(false), -19.0)
	birds = _player(_make_stream(true), -24.0)
	tick = _player(_make_tick(), -22.0)
	breath = _player(_make_voice(true), -22.0)
	murmur = _player(_make_voice(false), -25.0)
	answer = _player(_make_voice(false, 268.0), -24.0)
	road.play()
	birds.play()

func _player(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	add_child(player)
	player.stream = stream
	player.volume_db = volume
	return player

func _make_stream(bird: bool) -> AudioStreamWAV:
	var rate := 22050
	var count := rate * 4
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 291
	var low := 0.0
	for i in count:
		var t := float(i) / rate
		var value: float
		if bird:
			var phase := fmod(t, 1.0)
			var env := maxf(0.0, 1.0 - absf(phase - 0.25) * 14.0)
			value = sin(TAU * (1800.0 * t + 250.0 * sin(t * 15.0))) * env * 0.23
		else:
			low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.07)
			value = low * 0.8 + sin(TAU * 47.0 * t) * 0.08
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 28000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = count
	# Leave samples past the loop end for the mixer to interpolate.
	if OS.has_feature("compact"):
		data.append_array(data.slice(0, 4096))
	stream.data = data
	return stream

func _make_tick() -> AudioStreamWAV:
	var rate := 22050
	var data := PackedByteArray()
	data.resize(1102 * 2)
	for i in 1102:
		var t := float(i) / rate
		data.encode_s16(i * 2, int(sin(TAU * 750.0 * t) * exp(-90.0 * t) * 10000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream

func _make_voice(bright: bool, base_pitch := 185.0) -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * (0.72 if bright else 1.45))
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 52
	var phase := 0.0
	var noise := 0.0
	for i in count:
		var t := float(i) / rate
		var u := float(i) / count
		var env := sin(PI * u) * sin(PI * u)
		var f: float
		if bright:
			f = 440.0 + 260.0 * sin(PI * u)
		else:
			f = base_pitch + 34.0 * sin(t * 13.0) + 18.0 * sin(t * 21.0)
			env *= 0.65 + 0.35 * sin(t * 15.0)
		phase += TAU * f / rate
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.1)
		var value := (sin(phase) * 0.40 + sin(phase * 2.0) * 0.17 + sin(phase * 3.0) * 0.07 + noise * 0.35) * env
		data.encode_s16(i * 2, int(value * 25000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream

func stop_score() -> void:
	for player in [road, birds, tick, breath, murmur, answer]:
		if is_instance_valid(player):
			player.stop()

func _exit_tree() -> void:
	stop_score()

func update_score(t: float) -> void:
	if road == null:
		return
	var stop := smoothstep(47.0, 50.0, t)
	road.volume_db = lerpf(-19.0, -65.0, stop)
	birds.volume_db = lerpf(-34.0, -22.0, stop)
	var cues := [14.0, 16.0, 23.5, 26.0, SPEECH[0][0], SPEECH[1][0], 36.0]
	while cue_index < cues.size() and t >= cues[cue_index]:
		if t - cues[cue_index] < 0.3:
			match cue_index:
				0, 2: breath.play()
				4: breath.play()
				5: answer.play()
				_: murmur.play()
		cue_index += 1
	var beat := int(t * 2.0)
	if t < 3.0 or (t > 33.0 and t < 39.0):
		if beat != last_tick:
			tick.play()
			last_tick = beat
