extends Node
## A quiet look from the guest room. The player keeps the ordinary movement
## and camera controls throughout. Any deliberate input ends the gentle aim.

const TOK := preload("res://assets/audio/grove/SFX_Grove_DewTok.wav")
const LEAF := preload("res://assets/audio/grove/SFX_Grove_LeafDrip.wav")
const PANE := Vector3(-0.60, 1.50, -3.79)
const STAND := Vector3(0.55, 0.0, -3.37)
const SONGS := {
	&"dawn": [[0.30, 0, 0.88, -24.0], [0.78, 0, 1.06, -23.0], [1.36, 0, 1.21, -25.0]],
	&"day": [[0.35, 1, 1.03, -24.0], [0.96, 0, 1.13, -26.0]],
	&"dusk": [[0.32, 0, 0.91, -23.0], [0.88, 0, 0.78, -25.0], [1.47, 1, 0.94, -26.0]],
	&"night": [[0.38, 1, 0.81, -23.0], [1.13, 0, 0.71, -26.0]],
}

var active := false
var line := ""
var _day: Node
var _time := 0.0
var _notes: Array = []
var _note := 0
var _voices: Array[AudioStreamPlayer3D] = []
var _from_body := 0.0
var _to_body := 0.0

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 3:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"SFX"
		voice.max_distance = 5.0
		add_child(voice)
		_voices.append(voice)

static func near(local: Vector3) -> bool:
	return absf(local.y) < 0.30 and Vector2(local.x - STAND.x, local.z - STAND.z).length() < 0.49

static func mood(hour: float) -> StringName:
	var h := fposmod(hour, 24.0)
	if h >= 5.0 and h < 9.0: return &"dawn"
	if h >= 9.0 and h < 17.0: return &"day"
	if h >= 17.0 and h < 21.0: return &"dusk"
	return &"night"

static func thought(hour: float) -> String:
	match mood(hour):
		&"dawn": return "Chibi   ·   The first light is on the flowers. Pip will love it."
		&"day": return "Chibi   ·   The flowers look like the Tree’s. I wish Mum could see them."
		&"dusk": return "Chibi   ·   The flowers are turning gold. They made a room for me."
	return "Chibi   ·   The lamps are still awake. I can hear the woods outside."

func _safe(day: Node) -> bool:
	if not is_instance_valid(day) or not is_instance_valid(day.house) or day.away \
			or day.beat not in [&"home", &"morning"] or day._wait != &"" or day._garden_problem:
		return false
	var opening: Node = day.opening
	if not is_instance_valid(opening) or opening._is_paused() or opening._leaving \
			or opening._preparing_bank or opening._invitation_frozen or opening._read_problem \
			or opening.gear.preparing or opening.photo_choices.previewing() \
			or opening.trip._busy or opening.album._writing or not opening.runner.visible:
		return false
	var own_shot: bool = active and is_instance_valid(day.lens) and day.lens.window_shot() \
		and opening.sequence_camera.current
	if not opening.gameplay_camera.current and not own_shot:
		return false
	var hud: Node = opening.adaptive_actor.hud
	if hud.is_world_modal() or hud._console_open:
		return false
	if is_instance_valid(day.desk) and day.desk.phase != &"":
		return false
	if is_instance_valid(day.maker) and (day.maker.active or day.maker.phase != &""):
		return false
	if is_instance_valid(day.rounds) and (day.rounds.active or day.rounds.watching):
		return false
	# A future breakfast invitation may be pending while Chibi is in her
	# room. Only an active interaction owns the camera.
	if is_instance_valid(day.glen) and day.glen.busy():
		return false
	if is_instance_valid(day.garden) and (day.garden.watching or day.garden.hands.active \
			or (is_instance_valid(day.garden.tending) and day.garden.tending.phase != &"")):
		return false
	return day.route.traversal.grounded

func available(day: Node) -> bool:
	if active or not _safe(day):
		return false
	var feet: Vector3 = day.house.to_local(day.opening.runner.global_position)
	return near(feet)

func begin(day: Node) -> bool:
	if not available(day):
		return false
	_day = day
	var player: ChibiPlayer = day.opening.adaptive_actor.player
	var aim: Vector3 = day.house.to_global(PANE) - (player.chibi.global_position + player.camera_target_offset)
	_from_body = player.chibi.global_rotation.y
	_to_body = atan2(-aim.x, -aim.z)
	var hour: float = day._sky()
	line = thought(hour)
	_notes = SONGS[mood(hour)]
	_note = 0
	_time = 0.0
	active = true
	return true

func advance(delta: float) -> void:
	if not active or delta <= 0.0:
		return
	if not _safe(_day) or not near(_day.house.to_local(_day.opening.runner.global_position)):
		close()
		return
	var player: ChibiPlayer = _day.opening.adaptive_actor.player
	var move := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if move.length_squared() > 0.01 or player._touch_move.length_squared() > 0.01:
		close()
		return
	_time += delta
	if _time < 0.85:
		var weight := smoothstep(0.0, 0.85, _time)
		player.chibi.global_rotation.y = lerp_angle(_from_body, _to_body, weight)
	while _note < _notes.size() and _time >= float(_notes[_note][0]):
		var note: Array = _notes[_note]
		_note += 1
		if _voices.is_empty() or _time - float(note[0]) > 0.30:
			continue
		var voice := _voices[(_note - 1) % _voices.size()]
		voice.global_position = _day.house.to_global(PANE)
		voice.stream = TOK if int(note[1]) == 0 else LEAF
		voice.pitch_scale = float(note[2])
		voice.volume_db = float(note[3])
		voice.play()

func _input(event: InputEvent) -> void:
	if not active or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var look: bool = (event is InputEventMouseMotion and event.relative.length_squared() > 1.0) \
		or (event is InputEventScreenDrag and event.relative.length_squared() > 4.0) \
		or (event is InputEventMouseButton and event.pressed and event.button_index in [
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
			MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]) \
		or event is InputEventMagnifyGesture or event is InputEventPanGesture \
		or (event is InputEventJoypadMotion and event.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y] \
			and absf(event.axis_value) > 0.20)
	var back: bool = (event is InputEventKey and event.pressed and not event.echo \
		and event.keycode in [KEY_ESCAPE, KEY_BACKSPACE])
	if look or back:
		close()
		if back:
			get_viewport().set_input_as_handled()

func close() -> void:
	active = false
	line = ""
	_day = null
	_notes = []
	_note = 0
	_time = 0.0
	for voice in _voices:
		voice.stop()
