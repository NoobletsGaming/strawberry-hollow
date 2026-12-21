extends Node3D
## A brief sound from the upstairs hinge when the house falls quiet.

const HINGE := Vector3(1.05, 4.1, -3.55)
const QUIET_SECONDS := 12.0

var quiet_time := 0.0
var played := false
var _audio: AudioStreamPlayer3D


func _ready() -> void:
	position = HINGE
	_audio = AudioStreamPlayer3D.new()
	_audio.volume_db = -20.0
	_audio.unit_size = 3.0
	_audio.max_distance = 18.0
	add_child(_audio)


func advance(delta: float, at: Vector3, velocity: Vector3) -> void:
	if played or delta <= 0.0:
		return
	var downstairs := absf(at.y) < 0.65 and at.x >= -5.0 and at.x <= 5.0 \
		and at.z >= -8.0 and at.z <= 0.1
	var still := Vector2(velocity.x, velocity.z).length() < 0.15
	quiet_time = quiet_time + delta if downstairs and still else 0.0
	if quiet_time >= QUIET_SECONDS:
		played = true
		if DisplayServer.get_name() != "headless":
			_audio.stream = _make_squeak()
			_audio.play()


func reset() -> void:
	quiet_time = 0.0
	played = false
	if is_instance_valid(_audio):
		_audio.stop()


## A short, uneven friction tone with a little filtered noise.
func _make_squeak() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.55)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 322
	var phase := 0.0
	var noise := 0.0
	for i in count:
		var u := float(i) / count
		var t := float(i) / rate
		var envelope := sin(PI * u) * sin(PI * u)
		var frequency := 1050.0 + 420.0 * sin(PI * u) + 45.0 * sin(t * 93.0)
		phase += TAU * frequency / rate
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.22)
		var sample := (sin(phase) * 0.22 + sin(phase * 2.0) * 0.07 + noise * 0.09) * envelope
		data.encode_s16(i * 2, int(sample * 28000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream
