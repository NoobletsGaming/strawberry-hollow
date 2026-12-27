extends Node
## Two of the grove's original looped recordings, mixed from Chibi's feet.
## A short call across the water is answered as she reaches the other bank.

const CANOPY := preload("res://assets/audio/grove/SFX_Grove_Bed.wav")
const BROOK := preload("res://assets/audio/grove/SFX_Grove_RunnelBed.wav")
const SOUNDS := {
	&"wing": preload("res://assets/audio/grove/SFX_Grove_WingRelease.wav"),
	&"vine": preload("res://assets/audio/grove/SFX_Grove_SlingCreak.wav"),
	&"drop": preload("res://assets/audio/grove/SFX_Grove_DewTok.wav"),
	&"soil": preload("res://assets/audio/grove/SFX_Grove_FruitScuff.wav"),
	&"fold": preload("res://assets/audio/grove/SFX_Grove_CupSlide.wav"),
	&"leaf": preload("res://assets/audio/grove/SFX_Grove_LeafDrip.wav"),
	&"murmur": preload("res://assets/audio/grove/SFX_Grove_MorningMurmur.wav")
}
var river_weight := 0.0
var woods_weight := 0.0
var _quiet := 0.0
var _creek: AudioStreamPlayer
var _canopy: AudioStreamPlayer
var _oneshots: Array[AudioStreamPlayer] = []
var _index := 0
var _played_welcome := false
var _paper: AudioStreamPlayer3D
var _prior_bus: StringName

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_canopy = _layer(CANOPY)
	_creek = _layer(BROOK)
	for i in 3:
		_oneshots.append(_layer(null))

func _layer(clip: AudioStream) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	voice.bus = &"SFX"
	voice.volume_db = -70.0
	add_child(voice)
	if clip != null:
		voice.stream = clip
		voice.play()
	return voice

func advance(delta: float, distance: float) -> void:
	_quiet += delta
	var near := smoothstep(6.0, 19.6, distance) * (1.0 - smoothstep(24.0, 34.0, distance))
	var forest := lerpf(0.39, 0.73, smoothstep(26.0, 32.1, distance)) * (1.0 - near * 0.62)
	var weight := 1.0 - exp(-delta * 3.4)
	river_weight = lerpf(river_weight, near * 0.85, weight)
	woods_weight = lerpf(woods_weight, forest, weight)
	if distance > 29.6 and not _played_welcome:
		_played_welcome = true
		cue(&"murmur", 0.94)
	if _creek != null:
		_creek.volume_linear = maxf(0.0001, river_weight)
		_canopy.volume_linear = maxf(0.0001, woods_weight * (0.91 + 0.09 * sin(_quiet * 0.75)))

func cue(kind: StringName, pitch := 1.0, level := -5.0) -> void:
	if _oneshots.is_empty() or not SOUNDS.has(kind):
		return
	var voice := _oneshots[_index]
	_index = (_index + 1) % _oneshots.size()
	voice.stream = SOUNDS[kind]
	voice.pitch_scale = pitch
	voice.volume_db = minf(level,-6.5 if kind == &"drop" else -5.0)
	voice.play()

# Borrow the original positional paper sound for this visit only.
func rustle(bank: Node, at: Vector3) -> void:
	var source := bank.get("_sound") as AudioStreamPlayer3D
	if not is_instance_valid(source):
		return
	if not is_instance_valid(_paper) or _paper != source:
		_return_paper()
		_paper = source
		_prior_bus = source.bus
	source.bus = &"SFX"
	bank._play("rustle",at)

func _return_paper() -> void:
	if is_instance_valid(_paper):
		_paper.stop()
		_paper.bus = _prior_bus
	_paper = null

func _exit_tree() -> void:
	_return_paper()

func stop() -> void:
	_return_paper()
	for layer in get_children():
		if layer is AudioStreamPlayer:
			layer.stop()
