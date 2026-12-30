extends Node3D
## One short touch of the garden's water sound, pitched for the three rings.
## Points are in the rain node's frame. The caller owns the gesture and timing.

signal withdrawn

const VOICE := preload("res://features/hollow/glen/blooms/garden_voice.gd")
const STEPS := [0, 3, 7]
const BASE_PITCH := 0.84
const DROP_SECONDS := 0.100
const FADE_SECONDS := 0.012

static var _drop: AudioStreamWAV
var _sound: Node3D
var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _focused := true


## Keep the existing Foley routing and garden sound enable switch.
func setup(garden_sound: Node3D) -> void:
	stop()
	name = "DropNotes"
	_sound = garden_sound
	if not _voices.is_empty():
		return
	for _i in 2:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"Foley"
		voice.unit_size = 1.65
		voice.max_distance = 7.0
		voice.max_db = 0.0
		add_child(voice)
		_voices.append(voice)


static func pitch(index: int) -> float:
	return BASE_PITCH * pow(2.0, float(STEPS[index]) / 12.0) if index >= 0 and index < STEPS.size() else 0.0


## Take only the first transient of the existing water recording. Its next
## splash starts at 0.105 s. Taper the cut so repeated rings do not click.
static func drop_stream() -> AudioStreamWAV:
	if _drop != null:
		return _drop
	var water := VOICE.stream("water")
	if water == null or water.format != AudioStreamWAV.FORMAT_16_BITS or water.stereo or water.mix_rate <= 0:
		return null
	var frames := roundi(DROP_SECONDS * float(water.mix_rate))
	var bytes := water.data.slice(0, frames * 2)
	if bytes.size() != frames * 2:
		return null
	var fade := maxi(1, roundi(FADE_SECONDS * float(water.mix_rate)))
	for i in range(maxi(0, frames - fade), frames):
		var gain := float(frames - 1 - i) / float(fade)
		bytes.encode_s16(i * 2, roundi(float(bytes.decode_s16(i * 2)) * gain))
	_drop = AudioStreamWAV.new()
	_drop.format = AudioStreamWAV.FORMAT_16_BITS
	_drop.mix_rate = water.mix_rate
	_drop.data = bytes
	return _drop


func strike(index: int, point: Vector3, answering: bool) -> bool:
	if not _allowed() or index < 0 or index >= STEPS.size() or not point.is_finite():
		return false
	var rain := get_parent() as Node3D
	if rain == null or not rain.is_inside_tree() or _voices.is_empty():
		return false
	var clip := drop_stream()
	if clip == null:
		return false
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stop()
	voice.position = to_local(rain.to_global(point))
	voice.stream = clip
	voice.pitch_scale = pitch(index)
	voice.volume_db = -17.5 if answering else -16.0
	voice.play()
	# The garden switch has no signal. Watch it only while this exchange is live.
	set_process(true)
	return true


func _allowed() -> bool:
	return _focused and is_inside_tree() and not get_tree().paused and is_instance_valid(_sound) \
		and _sound.is_inside_tree() and _sound.get("_enabled") == true


func _process(_delta: float) -> void:
	if not _allowed():
		stop()
	elif not _voices[0].playing and not _voices[1].playing:
		set_process(false)


func stop() -> void:
	set_process(false)
	for voice in _voices:
		if is_instance_valid(voice):
			voice.stop()
	_next = 0


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_focused = false
		stop()
		withdrawn.emit()
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		_focused = true
	elif what in [NOTIFICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_EXIT_TREE]:
		stop()
		withdrawn.emit()
