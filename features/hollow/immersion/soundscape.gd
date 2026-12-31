extends Node3D
## A tiny positional effects pool. No music, bus effects or background loops.
## Keep tempo and the visual reply independent of whether sound is enabled.
const LIB := preload("res://features/hollow/immersion/sound/songbook.gd")
const LEAVES := preload("res://features/hollow/immersion/sound/leafbook.gd")
const YOUNG := preload("res://features/hollow/immersion/family/sound/young_sound.gd")
var _small := YOUNG.new()
var _leaves := LEAVES.new()
const BUS := &"Foley"
const CHORUS := preload("res://features/hollow/immersion/chorus.gd")
const VISITOR := preload("res://features/hollow/immersion/visitor.gd")
const DEPART_FADE := .14
var _chorus: CHORUS
var _speaker: VISITOR
var _release := 1.
var _releasing := false
var _book := LIB.new()
var _effects: Array[AudioStreamPlayer3D] = []
var _levels := PackedFloat32Array()
var _gain := .0
var _on := false


# Bind once after setup and before the first advance.
func bind_chorus(calls: CHORUS) -> void:
	_chorus = calls


# Signals are synchronous. Claim the source only after a voice is available.
func _claim_voice(kind: StringName) -> void:
	_speaker = _chorus.speaking_bird() if _chorus and kind in [&"wren", &"answer"] else null
	_release = 1.
	_releasing = false


func _voice_gain(delta: float) -> float:
	if not _speaker:
		return 1.
	if _speaker.phase != VISITOR.Phase.REST or _speaker.carry:
		_releasing = true
	if _releasing:
		_release = move_toward(_release, 0., maxf(0., delta) / DEPART_FADE)
	return _release


func setup() -> void:
	name = "SmallSounds"
	if DisplayServer.get_name()=="headless":
		return
	# Never route effects around a missing mixer or the player's SFX setting.
	if AudioServer.get_bus_index(BUS) < 0:
		return
	for i in 3:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "Song" if i==0 else "Wing" if i==1 else "Reeds"
		voice.bus = BUS
		voice.max_distance = 12.8 if i==0 else 10.5
		voice.unit_size = 4.6
		voice.max_db = -13.5
		voice.volume_db = -80.
		voice.panning_strength = .7
		voice.attenuation_filter_cutoff_hz = 6150.
		voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(voice)
		_effects.append(voice)
		_levels.append(-80.)


func enabled(delta: float, allowed: bool) -> void:
	# At zero the last audible frame has already stopped all three
	# voices. Pause, focus loss and resets still hush immediately.
	if not allowed and not _on and _gain == 0.:
		return
	_on = allowed
	_gain = move_toward(_gain,float(allowed),delta*(1.54 if allowed else 7.6))
	if _gain <= .0001:
		hush()
		return
	var voice_gain := 1.
	if not _effects.is_empty():
		if _effects[0].playing:
			voice_gain = _voice_gain(delta)
			if voice_gain <= .0001:
				_effects[0].stop()
				_speaker = null
		else:
			_speaker = null
	for i in _effects.size():
		var voice := _effects[i]
		if voice.playing:
			var gain := _gain * (voice_gain if i == 0 else 1.)
			voice.volume_db = _levels[i] + linear_to_db(gain)


func cue(kind: StringName, variant: int, at: Vector3, pitch: float, level: float) -> bool:
	if not _on or _gain <= .1 or _effects.is_empty() or not at.is_finite():
		return false
	var slot := 0 if kind in [&"wren",&"answer",&"peep"] else 1 if kind==&"flutter" else 2
	var player := _effects[slot]
	if player.playing:
		return false
	var clip: AudioStreamWAV
	if YOUNG.COUNTS.has(kind):
		clip = _small.wave(kind,variant)
	elif LEAVES.COUNTS.has(kind):
		clip = _leaves.wave(kind,variant)
	else:
		clip = _book.wave(kind,variant)
	if not clip:
		return false
	if slot == 0:
		_claim_voice(kind)
	_levels[slot] = minf(level,-14.)
	player.stream = clip
	player.position = at
	player.pitch_scale = pitch
	player.volume_db = _levels[slot] + linear_to_db(_gain)
	player.play()
	return true


func hush() -> void:
	_gain = 0.
	_on = false
	_speaker = null
	_release = 1.
	_releasing = false
	for voice in _effects:
		if voice.playing or voice.stream_paused:
			voice.stop()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		hush()
