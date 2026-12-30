extends Node
## Temporary wordless cues for the arrival. All sounds are synthesized locally.

var _cues: Dictionary = {}
var _one: AudioStreamPlayer
var _engine: AudioStreamPlayer3D
var _birds: AudioStreamPlayer
var _truck: AudioStreamPlayer3D
var _trolley: AudioStreamPlayer3D
var _in_woods := false

func _ready() -> void:
	if get_parent().has_signal(&"phase_changed"):
		get_parent().connect(&"phase_changed", _handover)
	if DisplayServer.get_name() == "headless":
		return
	_one = AudioStreamPlayer.new()
	add_child(_one)
	_one.volume_db = -12
	for kind in ["shutter", "call", "ask", "catch", "scrape", "beep"]:
		_cues[kind] = _synth(kind, false)
	_birds = AudioStreamPlayer.new()
	add_child(_birds)
	_birds.stream = _synth("birds", true)
	_birds.volume_db = -22
	_truck = _spatial(_synth("engine", true), -22)
	_truck.position = Vector3(-15, 1, 11)
	_trolley = _spatial(_synth("roll", true), -28)
	# A restored morning reconstructs the arrival and passes through the
	# bank in one frame. Never play the road during that reconstruction.
	_begin_road.call_deferred()

func _begin_road() -> void:
	if _in_woods or not is_inside_tree():
		return
	for sound in [_birds, _truck, _trolley]:
		if is_instance_valid(sound) and not sound.playing:
			sound.play()

func _handover(next: StringName) -> void:
	if _in_woods or next not in [&"bank", &"small", &"meeting", &"card", &"hollow"]:
		return
	_in_woods = true
	for sound in [_birds, _truck, _trolley]:
		if is_instance_valid(sound):
			sound.stop()

func _spatial(stream: AudioStream, volume: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	add_child(p)
	p.stream = stream
	p.volume_db = volume
	p.max_distance = 35
	return p

func cue(kind: String, pitch := 1.0) -> void:
	if is_instance_valid(_one) and _cues.has(kind):
		_one.stream = _cues[kind]
		_one.pitch_scale = pitch
		_one.play()

func update_stage(phase: StringName, pt: float, truck_pos: Vector3, trolley_pos: Vector3) -> void:
	if _in_woods and phase == &"ride":
		_in_woods = false
		_begin_road.call_deferred()
	if not is_instance_valid(_truck):
		return
	_truck.position = truck_pos
	_trolley.position = trolley_pos
	_truck.volume_db = -22.0 - 45.0 * smoothstep(5.0, 7.5, pt) if phase == &"departure" else -22.0
	_trolley.volume_db = -28 if phase in [&"arrival", &"wait"] else -55
	if phase in [&"ride", &"inside"]:
		_truck.volume_db = -65 if phase == &"ride" else _truck.volume_db
		_birds.volume_db = -55
	else:
		_birds.volume_db = -22

func _synth(kind: String, looped: bool) -> AudioStreamWAV:
	var rate := 22050
	var seconds := 3.0 if looped else 0.42
	var count := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 912
	var low := 0.0
	for i in count:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.05)
		var value := 0.0
		match kind:
			"engine":
				value = low * 0.6 + sin(TAU * 48 * t) * 0.12
			"roll":
				value = low * 0.7 + sin(TAU * 65 * t) * 0.03
			"birds":
				var e := maxf(0.0, 1.0 - absf(fmod(t, 0.75) - 0.2) * 15)
				value = sin(TAU * (1700 * t + 7 * sin(t * 20))) * e * 0.2
			"shutter", "catch":
				var pulse := exp(-t * 85)
				if kind == "catch":
					pulse += exp(-maxf(0.0, t - 0.14) * 85) * float(t >= 0.14)
				value = noise * pulse * 0.55
			"beep":
				value = sin(TAU * 880 * t) * sin(PI * minf(t / 0.12, 1.0)) * 0.3
			"call", "ask":
				value = sin(TAU * (440 * t + 60 * sin(t * 12))) * sin(PI * t / seconds) * 0.23
			"scrape":
				value = low * sin(PI * t / seconds) * 0.8
		data.encode_s16(i * 2, int(clampf(value, -1, 1) * 28000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	# Leave samples past the loop end for the mixer to interpolate.
	if looped and OS.has_feature("compact"):
		data.append_array(data.slice(0, 4096))
	stream.data = data
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = count
	return stream

func _exit_tree() -> void:
	for player in [_one, _birds, _truck, _trolley]:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	_cues.clear()
