extends Node3D
## The residents keep working until they notice Pip. The route owns their
## clock and all decisions. Marks are local to the same seat as the trail.

const RESIDENT := preload("res://features/hollow/council/craft/resident.gd")
const KIT := preload("res://features/hollow/council/craft/bindings.gd")
const ROOM := preload("res://features/hollow/council/craft/workroom.gd")
const CARER := preload("res://features/fairies/grove/carer.glb")
const PICKER := preload("res://features/fairies/grove/carrier_a.glb")
const BRIAR := preload("res://features/fairies/grove/carrier_b.glb")
const HOME := Vector3(-0.24, 2.20, -34.0)
const NEAR := Vector3(-1.17, 2.20, -33.56)
const BENCH := Vector3(1.44, 2.20, -33.91)
const CORD := Vector3(1.24, 2.20, -33.34)
const EXIT := Vector3(3.90, 2.20, -32.80)
const TABLE := Vector3(1.94, 2.50, -34.36)
const BERRIES := Vector3(-1.76, 2.48, -34.16)
const DRAW_IN := Vector3(-0.07, 2.20, -34.03)
const NEAR_LEFT := Vector3(-0.40, 2.20, -33.82)
const NEAR_RIGHT := Vector3(0.254, 2.20, -33.80)
const AT_CORD := [&"offer", &"wait"]
const ELDERS := [&"rule", &"know", &"ask", &"huddle"]
const CHOICE := [&"errand", &"offer", &"wait"]
const PLEA := [&"stand", &"appeal", &"wish", &"try"]

var elder: Node3D
var wonder: Node3D
var builder: Node3D
var builder_away := false
var _route: Node
var _kit := KIT.new()
var _clock := 0.0
var _last: StringName = &""
var _entry := Vector3.ZERO
var _child := Vector3.ZERO
var _pip := Vector3.ZERO
var _reach := Vector3.ZERO

# Build the room and its residents without starting a conversation,
# sampling Chibi's position or advancing anybody's clock.
func prepare() -> void:
	if is_instance_valid(elder):
		return
	var room := ROOM.new()
	room.name = "UnderTheBark"
	add_child(room)
	room.build(_kit)
	elder = _resident(&"elder", CARER, HOME, -1.06)
	wonder = _resident(&"wonder", PICKER, NEAR, -2.16)
	builder = _resident(&"builder", BRIAR, BENCH, 2.06)

func setup(route: Node) -> void:
	prepare()
	_route = route
	advance(0.0, &"watch", 0.0)

func _resident(id: StringName, template: PackedScene, at: Vector3, yaw: float) -> RESIDENT:
	var actor := RESIDENT.new()
	actor.name = String(id)
	actor.position = at
	actor.rotation.y = yaw
	add_child(actor)
	actor.dress(id, template, _kit)
	return actor

func reset() -> void:
	for child in get_children():
		child.free()
	_route = null
	elder = null
	wonder = null
	builder = null
	_clock = 0.0
	_last = &""
	_reach = Vector3.ZERO

func advance(delta: float, beat: StringName, elapsed: float) -> void:
	if not is_instance_valid(_route):
		return
	if beat != _last:
		_entry = builder.position
		_last = beat
	_clock += delta
	_child = to_local(_route.opening.runner.global_position) + Vector3.UP * 0.75
	_pip = to_local(_route.meeting._pip.global_position) + Vector3.UP * 0.62
	_confer(beat, elapsed)
	_elder(delta, beat, elapsed)
	if not _route.day or not _route.day.rounds:
		_wonder(delta, beat, elapsed)
	if not builder_away:
		_briar(delta, beat, elapsed)

func _pulse(t: float, start: float, peak: float, finish: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(peak, finish, t))

func _turn(actor: Node3D, target: Vector3, delta: float, speed := 4.2) -> void:
	var v := target - actor.position
	if v.x * v.x + v.z * v.z > 0.005:
		actor.rotation.y = lerp_angle(actor.rotation.y, atan2(v.x, v.z), 1.0 - exp(-speed * delta))

func _confer(beat: StringName, t: float) -> void:
	elder.position = HOME
	if not _route.day or not _route.day.rounds:
		wonder.position = NEAR
	if builder_away:
		return
	builder.position = BENCH
	if beat == &"huddle":
		# Sorrel gets there first. The Elder takes one small step, leaving
		# a gap towards Pip. Briar comes round the bench to join them.
		var close := smoothstep(0.14, 1.19, t) * (1.0 - smoothstep(2.93, 3.94, t))
		var left := smoothstep(0.0, 1.08, t) * (1.0 - smoothstep(3.02, 4.0, t))
		var right := smoothstep(0.06, 1.30, t) * (1.0 - smoothstep(2.84, 4.0, t))
		elder.position = HOME.lerp(DRAW_IN, close) + Vector3(0, 0.02, -0.063) * sin(PI * close)
		wonder.position = NEAR.lerp(NEAR_LEFT, left) + Vector3(0, 0.04, 0.19) * sin(PI * left)
		builder.position = BENCH.lerp(NEAR_RIGHT, right) + Vector3(0, 0.05, 0.25) * sin(PI * right)
	elif beat == &"measure":
		wonder.position += Vector3(0.05, 0, 0.18) * _pulse(t, 0.21, 1.38, 3.48)
	elif beat == &"errand":
		var step := smoothstep(0.17, 1.09, t)
		builder.position = BENCH.lerp(CORD, step) + Vector3.UP * 0.046 * sin(step * PI)
	elif beat in AT_CORD:
		builder.position = CORD
	elif beat == &"follow":
		var stride := clampf((t - 0.28) / 2.52, 0.0, 1.0)
		builder.position = _entry.lerp(EXIT, stride)
		builder.position.y += 0.023 * absf(sin(stride * TAU * 3.0))

func _elder(dt: float, beat: StringName, t: float) -> void:
	var focus := _child
	var clip := &"Idle"
	var smile := 0.14
	var fear := 0.23
	var tilt := -0.054
	var voice := 0.0
	var palm := 0.0
	match beat:
		&"watch", &"arrival":
			if beat == &"watch" or t < 0.63:
				focus = BERRIES.lerp(NEAR + Vector3.UP * 0.62, 0.64 + 0.32 * sin(_clock * 0.97))
				smile = 0.57
			else:
				focus = _pip
				clip = &"Turn"
		&"measure":
			focus = wonder.position + Vector3.UP * 0.64 if t < 1.57 else _child
			tilt = -0.16
		&"loss":
			focus = builder.position + Vector3.UP * 0.53
			smile = -0.52
			fear = 0.84
		&"rule", &"know", &"ask":
			focus = _pip
			fear = -0.42 if beat == &"rule" else 0.57
			smile = -0.42
			tilt = 0.16 if beat == &"ask" else 0.0
			palm = 0.82 * _pulse(t, 0.12, 0.84, 2.83) if beat == &"rule" else 0.0
			voice = 0.0 if beat == &"know" else _pulse(t, 0.1, 0.44, 2.64)
		&"stand", &"appeal", &"wish":
			focus = _pip if beat != &"wish" else _child
			tilt = -0.21
			fear = 0.69
			smile = -0.09
		&"huddle":
			focus = (builder.position if t < 1.52 else wonder.position) + Vector3.UP * 0.59
			focus = focus.lerp(_pip, _pulse(t, 1.06, 1.47, 1.87))
			voice = _pulse(t, 1.42, 2.14, 2.77)
			tilt = 0.12 + 0.23 * _pulse(t, 1.55, 2.14, 2.98)
		&"try":
			clip = &"SettleBreathing"
			smile = 0.99
			palm = _pulse(t, 0.26, 1.14, 3.93)
			voice = _pulse(t, 0.28, 0.75, 3.75)
			tilt = -0.10
		_:
			focus = builder.position + Vector3.UP * 0.64
			smile = 0.83
	_turn(elder, focus, dt)
	_reach.x = lerpf(_reach.x, palm, 1.0 - exp(-dt * 7.0))
	(elder as RESIDENT).perform(dt, clip, focus, tilt, smile, fear, _reach.x, voice)

func _wonder(dt: float, beat: StringName, t: float) -> void:
	var focus := _child
	var tilt := 0.15
	var smile := 0.78
	var talk := 0.0
	var hand := 0.08
	var clip := &"Idle"
	if beat == &"watch" or (beat == &"arrival" and t < 0.19):
		focus = BERRIES
		hand = 0.71 + 0.19 * sin(_clock * 2.75)
	elif beat == &"arrival":
		clip = &"CrowdTurn"
	elif beat == &"measure":
		tilt = -0.37 + 0.55 * smoothstep(1.5, 2.61, t)
		hand = _pulse(t, 0.17, 1.25, 3.0)
		talk = _pulse(t, 0.27, 0.51, 2.88)
	elif beat == &"loss" or beat in ELDERS:
		focus = (builder.position if beat == &"loss" else elder.position) + Vector3.UP * 0.65
		smile = -0.23
		talk = _pulse(t, 0.52, 0.86, 1.40) if beat == &"huddle" else 0.0
		if beat == &"huddle":
			tilt = -0.35 * _pulse(t, 0.34, 1.23, 2.33)
	elif beat == &"appeal" or beat == &"stand":
		focus = _pip
	elif beat == &"try" and t > 2.65:
		clip = &"Wave"
	_turn(wonder, focus, dt, 5.1)
	_reach.y = lerpf(_reach.y, hand, 1.0 - exp(-dt * 7.3))
	(wonder as RESIDENT).perform(dt, clip, focus, tilt, smile, 0.62, _reach.y, talk)

func _briar(dt: float, beat: StringName, t: float) -> void:
	var focus := _child
	var heading := _child
	var tilt := -0.079
	var smile := -0.56
	var fear := -0.73
	var hand := 0.14
	var talk := 0.0
	var clip := &"Idle"
	if beat == &"watch" or (beat == &"arrival" and t < 1.28):
		heading = TABLE
		focus = TABLE
		hand = 0.41 + 0.12 * sin(_clock * 4.53)
		fear = 0.0
		smile = 0.0
	elif beat == &"loss":
		hand = 0.25 + 0.96 * _pulse(t, 0.07, 0.92, 3.81)
		var twig := builder.position + builder.basis * Vector3(-0.13, 0.58, 0.21)
		focus = _child.lerp(twig, _pulse(t, 0.0, 1.17, 3.18))
		tilt = 0.15
		fear = 0.92
		talk = _pulse(t, 0.15, 0.91, 3.87)
	elif beat in ELDERS:
		focus = elder.position + Vector3.UP * 0.62
		heading = focus
		talk = _pulse(t, 2.36, 2.76, 3.34) if beat == &"huddle" else 0.0
	elif beat in PLEA:
		focus = _pip if beat == &"stand" or beat == &"appeal" else _child
		fear = 0.56
		smile = -0.06 if beat == &"try" else -0.29
	elif beat in CHOICE:
		var open := smoothstep(0.55, 1.72, t) if beat == &"errand" else 1.0
		hand = 0.17 + open * (0.38 if beat == &"wait" else 0.89)
		tilt = -0.18
		smile = 0.36 * open
		fear = 0.15
		talk = _pulse(t, 0.38, 0.76, 3.57) if beat == &"errand" else 0.0
	elif beat == &"follow":
		var walking := t < 2.8
		heading = EXIT if walking else _child
		focus = EXIT + Vector3.UP * 0.61 if walking and t < 1.86 else _child
		clip = &"Walk" if walking and t > 0.28 else &"Idle"
		hand = 0.35
		fear = 0.12
		smile = 0.49
	_turn(builder, heading, dt, 5.36 if beat == &"follow" else 3.27)
	_reach.z = lerpf(_reach.z, hand, 1.0 - exp(-dt * 7.8))
	(builder as RESIDENT).perform(dt, clip, focus, tilt, smile, fear, _reach.z, talk)
