extends Node
## The rhythm is a small double knock from the workroom. Listen for
## the two very different voices trying not to disturb the new resident.
const REC := {
	&"husk": preload("res://assets/audio/grove/SFX_Grove_FruitScuff.wav"),
	&"cloth": preload("res://assets/audio/grove/SFX_Grove_CupSlide.wav"),
	&"bend": preload("res://assets/audio/grove/SFX_Grove_SlingCreak.wav")
}
const CUES := {
	&"escort": [[0.48, &"question", 0.78, -21]],
	&"pluck": [[0.36, &"husk", 1.17, -12], [0.82, &"reed", 1.1, -20]],
	&"lift": [[0.18, &"cloth", 0.75, -13], [0.74, &"answer", 0.95, -23]],
	&"pass": [[0.21, &"question", 0.81, -22], [0.7, &"husk", 0.87, -12]],
	&"place": [[0.54, &"cloth", 0.96, -11], [1.13, &"husk", 1.30, -10]],
	&"arrive": [[0.17, &"question", 1.75, -24], [0.91, &"husk", 1.74, -16]],
	&"tie": [[0.24, &"bend", 0.92, -13], [1.14, &"reed", 0.93, -18], [1.33, &"reed", 1.21, -17]],
	&"settle": [[0.66, &"cloth", 1.49, -20], [1.15, &"husk", 1.16, -20], [2.51, &"reed", 0.56, -23]],
	&"laugh": [[0.44, &"answer", 0.98, -19], [0.72, &"answer", 0.79, -20],
		[1.55, &"answer", 1.11, -21], [1.73, &"answer", 0.88, -21], [2.59, &"reed", 0.62, -26]]
}
var _trip: Node
var _players: Array[AudioStreamPlayer] = []
var _part: Array = []
var _next := 0
var _index := 0

func setup(trip: Node) -> void:
	_trip = trip
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_players.append(p)

func start(beat: StringName) -> void:
	_part = CUES.get(beat, [])
	_next = 0

func advance(_beat: StringName, t: float) -> void:
	while _next < _part.size() and t >= float(_part[_next][0]):
		var note: Array = _part[_next]
		_next += 1
		if _players.is_empty() or t - float(note[0]) > 0.33:
			continue
		if not REC.has(note[1]):
			_trip.voice.play(note[1], note[2], note[3])
			continue
		var p := _players[_index]
		_index = (_index + 1) % _players.size()
		p.stream = REC[note[1]]
		p.pitch_scale = note[2]
		p.volume_db = note[3]
		p.play()
