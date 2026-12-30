extends Node3D
## Pip starts out at flying speed. She hears the quiet behind her, turns,
## and discovers a pace the two of them can share. No teleport to catch up.

const READING := Vector3(0.866, 0.065, -0.105)
const START := Vector3(0.84, 0.72, -1.86)
var route: Node
var pip: Node3D
var rig: Skeleton3D
var meeting: Node
var path: Node
var doubled_back := false
var tugged := false
var _travel := Vector3.ZERO
var _velocity := Vector3.ZERO
var _time := 0.0
var _lead_time := 0.0
var _tangle_time := -1.0
var _tangle_start := Vector3.ZERO
var _cheer := 3.0
var _turn := 0.0
var _nod := 0.0
var _concern := 0.0
var _beckon := 0.0
var _pull := 0.0
var _root_transform: Transform3D
var _gold: OmniLight3D
var _at_tree := false
var _miss_time := 6.0
var _seen_turn := false
var _surprise := 0.0

func setup(owner_route: Node) -> void:
	route = owner_route
	meeting = route.meeting
	pip = meeting._pip
	rig = meeting._pip_rig
	path = route.traversal
	_root_transform = pip.transform
	_gold = OmniLight3D.new()
	_gold.name = "ReflectedPollen"
	_gold.light_color = Color("ffe6a5")
	_gold.light_energy = 0.0
	_gold.omni_range = 1.65
	add_child(_gold)

func _beat(t: float, start: float, peak: float, finish: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(peak, finish, t))

func read_map(t: float, delta: float) -> void:
	_time += delta
	_surprise = _beat(t,4.06,4.18,4.36)
	var look := smoothstep(0.58, 1.32, t) * (1.0 - smoothstep(3.28, 3.81, t))
	var lean := _beat(t, 1.25, 2.97, 3.84)
	var fly := smoothstep(4.27, 6.6, t)
	_nod = _beat(t, 3.54, 3.76, 4.03) + _beat(t, 3.91, 4.14, 4.34)
	_concern = _beat(t, 1.92, 3.13, 3.97)
	_beckon = _beat(t, 4.3, 4.94, 5.8)
	var inspect := Vector3(-0.164, -0.087, 0.044) * lean
	_travel = (READING + inspect).lerp(START, fly) + Vector3(0.20, 0.39, 0) * sin(fly * PI)
	_velocity = Vector3(0.0, 1.15, -1.83) * sin(fly * PI)
	pip.position = _travel + Vector3.UP * 0.013 * sin(_time * 4.3)
	pip.rotation.y = lerpf(2.22 - 0.12 * lean, 2.83, fly)
	_turn = 0.08 * _beckon
	_pose(look * 0.34 + _nod * 0.31, _concern * -0.17, lean * 0.18)
	_gold.position = pip.position + Vector3.UP * 0.42
	_gold.light_energy = 0.47 * fly

func lead() -> void:
	_surprise = 0.0
	_lead_time = 0.0
	_velocity = Vector3.ZERO
	_travel = START

func tangle() -> void:
	if tugged or _tangle_time >= 0.0:
		return
	_tangle_time = 0.0
	_tangle_start = _travel

func cheer(kind: StringName) -> void:
	_cheer = 0.0
	if kind == &"climb":
		route.voice.play(&"answer", 1.26, -21.0)
		route.hints.caption("Two bright notes from Pip.")

func welcome() -> void:
	_at_tree = true
	_cheer = 0.0

func return_to_friend() -> void:
	_miss_time = 0.0
	if _tangle_time < 0.0 and not tugged:
		route.voice.play(&"question", 0.92, -22.0)

func advance(delta: float) -> void:
	_time += delta
	_lead_time += delta
	_cheer += delta
	_miss_time += delta
	_turn = 0.0
	_pull = 0.0
	_nod = _beat(_cheer, 0.0, 0.22, 0.55)
	_concern = _beat(_miss_time, 0.0, 0.49, 1.80)
	var here: Vector3 = path.local_feet
	var d: float = path.distance_along
	var face := here + Vector3.UP * 0.85
	var target: Vector3 = _along(here, d)
	var guide_time := _lead_time
	var delay := fposmod(_time, 9.1)
	_beckon = _beat(delay, 6.94, 7.52, 8.64) if (face - _travel).length() > 3.5 else 0.0
	if not doubled_back and _tangle_time < 0.0:
		_first_flight(guide_time, delta, here, target)
	elif _tangle_time >= 0.0:
		face = _untie(here, delta)
	else:
		_float_to(target, delta)
	if _velocity.length() > 3.05 and _velocity.z < -1.1 and _pull < 0.06 and _cheer > 1.15:
		face = face.lerp(_travel + _velocity, smoothstep(3.05, 5.50, _velocity.length()))
	var bob := 0.052 * sin(_time * 4.4) + 0.016 * sin(_time * 7.8)
	var lift := _beat(_cheer, 0.05, 0.31, 0.94)
	pip.position = _travel + Vector3(0.024 * sin(_time * 3.2), bob + lift * 0.32, 0) * (1.0 - _pull)
	var offset := face - (pip.position + Vector3.UP * 0.61)
	var facing := atan2(-offset.x, -offset.z) if Vector2(offset.x, offset.z).length() > 0.1 else pip.rotation.y
	pip.rotation.y = lerp_angle(pip.rotation.y, facing, 1.0 - exp(-delta * 7.8))
	_turn = clampf(angle_difference(pip.rotation.y, facing) * 0.69, -0.52, 0.52)
	var tilt := atan2(-offset.y, Vector2(offset.x, offset.z).length())
	var bank := clampf((pip.basis.inverse() * _velocity).x * -0.056, -0.31, 0.31)
	_pose(clampf(tilt, -0.32, 0.38) + _nod * 0.21, bank, -0.08 * lift + 0.16 * _pull)
	_gold.position = pip.position + Vector3.UP * 0.43
	_gold.light_energy = 0.54 + 0.09 * sin(_time * 3.7) + lift * 0.57 + 0.37 * _pull

func _first_flight(t: float, delta: float, here: Vector3, next_spot: Vector3) -> void:
	var old := _travel
	var away := smoothstep(0.10, 1.42, t)
	var back := smoothstep(1.61, 2.76, t)
	var to_ledge := Vector3(-0.64, 1.82, -6.65)
	var wait_at := Vector3(1.01, 1.23, -3.62)
	if -here.z >= 4.20:
		wait_at = next_spot
	_travel = START.lerp(to_ledge, away).lerp(wait_at, back)
	_travel += Vector3(-0.16, 0.28, 0) * sin(away * PI)
	_travel += Vector3(0.75, 0.29, 0) * sin(back * PI)
	_concern = _beat(t, 1.07, 1.50, 2.34)
	_beckon = _beat(t, 2.02, 2.65, 3.18)
	if not _seen_turn and t >= 1.55:
		_seen_turn = true
		route.voice.play(&"question", 1.28, -20.5)
		route.hints.caption("A squeak, then a rush of wings.")
	if t >= 2.76:
		doubled_back = true
	_velocity = ((_travel - old) / maxf(delta, 0.001)).limit_length(8.0)

func _along(here: Vector3, d: float) -> Vector3:
	if _at_tree and d > 28.0:
		return Vector3(-1.03, 3.04 + 0.23 * sin(_time * 1.96), -32.81)
	if _miss_time < 2.1 and here.y < 1.70:
		return Vector3(here.x + 0.84, here.y + 0.99, here.z + 0.68)
	if d < 4.1 and here.y < 1.08:
		return Vector3(1.03, 1.24, -3.72)
	if d < 7.12 and here.y < 2.16:
		return Vector3(-1.06, 2.34, -6.90)
	if d < 15.62:
		if here.y < 1.35:
			return Vector3(1.92, 1.0, -9.55)
		return Vector3(-0.94 - 0.29 * sin(1.95 * d), 2.92, -minf(16.50, d + 3.83))
	if d < 26.67:
		if here.y < 1.5:
			return Vector3(2.05, 1.07, -19.77)
		var crossing := smoothstep(19.4, 24.9, d)
		var bank := 27.18 if tugged else 22.70
		return Vector3(1.32 + 0.53 * crossing, 3.28, -lerpf(bank, 28.31, crossing))
	var settle := smoothstep(0.54, 1.46, _cheer)
	return Vector3(1.19, 2.85, -29.19).lerp(Vector3(-1.16, 3.24, -minf(33.19, d + 4.2)), settle)

func _float_to(target: Vector3, delta: float) -> void:
	var desired := ((target - _travel) * 4.4).limit_length(8.1)
	_velocity = _velocity.lerp(desired, 1.0 - exp(-8.1 * delta))
	_travel += _velocity * delta

func _untie(here: Vector3, delta: float) -> Vector3:
	_tangle_time += delta
	var t := _tangle_time
	var knot: Vector3 = route.to_local(path.vine_grip())
	if not tugged:
		var dart := smoothstep(0.0, 0.86, t)
		_travel = _tangle_start.lerp(knot + Vector3(0.24, -0.41, 0.18), dart)
		_travel += Vector3(0.60, 0.28, 0) * sin(PI * dart)
		_pull = smoothstep(0.66, 0.88, t)
		_travel.y -= 0.084 * _beat(t, 0.86, 0.99, 1.11)
		_travel.x += 0.062 * _beat(t, 0.94, 1.11, 1.26)
		_velocity = Vector3(0, 1.06, -5.15) * sin(PI * dart)
		if t >= 1.21:
			tugged = true
			path.free_vine()
			route.sounds.cue(&"vine", 1.16)
		return knot
	_pull = 1.0 - smoothstep(1.21, 1.45, t)
	var retreat := smoothstep(1.21, 2.04, t)
	_float_to(Vector3(1.41, 3.41, -22.59 - 4.48 * retreat), delta)
	if t >= 2.02:
		_tangle_time = -1.0
	return here + Vector3.UP

func _pose(head: float, bank: float, bend: float) -> void:
	if rig == null:
		return
	rig.reset_bone_poses()
	var speed := minf(_velocity.length() / 6.0, 1.0)
	var lean := bend + 0.255 * speed - _nod * 0.09
	meeting._pip_turn("body", Vector3.RIGHT, lean)
	meeting._pip_turn("body", Vector3.BACK, bank)
	meeting._pip_turn("head", Vector3.UP, _turn)
	meeting._pip_turn("head", Vector3.RIGHT, head - lean * 0.51)
	meeting._pip_turn("head", Vector3.BACK, -bank * 0.52 - _concern * 0.23)
	var beat := sin(_time * 29.0 + 1.83 * sin(_time * 2.61))
	var happy := _beat(_cheer, 0.01, 0.31, 0.89) + 0.39*_surprise
	for side in ["_l", "_r"]:
		var sign_side := 1.0 if side == "_l" else -1.0
		var angle := 0.38 + beat * (0.30 + speed * 0.14)
		meeting._pip_turn("wing" + side, Vector3.UP, sign_side * angle)
		meeting._pip_turn("wing" + side, Vector3.BACK, sign_side * (0.23 + happy * 0.14 + speed * 0.17))
		var kick := 0.20 + 0.21 * sign_side * sin(_time * 4.5) + 0.63 * speed
		meeting._pip_turn("leg" + side, Vector3.RIGHT, kick + 0.64 * happy * sign_side)
		meeting._pip_turn("leg" + side, Vector3.BACK, sign_side * (0.11 + 0.11 * happy))
		var hand := Vector3(-0.103 * sign_side, -0.123, 0.014 + 0.114 * speed)
		hand = hand.lerp(Vector3(-0.13 * sign_side, 0.15, -0.021), happy)
		if side == "_r":
			hand = hand.lerp(Vector3(0.12, 0.03 + 0.064 * sin(_time * 12.0), -0.11), _beckon)
		var direction: Vector3 = pip.global_basis * hand
		if _pull > 0.0:
			var shoulder := rig.to_global(rig.get_bone_global_pose(rig.find_bone("upperarm" + side)).origin)
			var to_knot: Vector3 = path.vine_grip() - shoulder
			direction = direction.lerp(to_knot.normalized() * direction.length(), _pull)
		meeting._pip_controls.aim_arm(side, direction, 1.0, _pull)
	var blink: float = meeting._pip_controls.blink(_time)
	meeting._pip_controls.face({
		"Expr_Happy": 0.92 * happy * (1.0 - _concern),
		"Expr_Sad": 0.70 * _concern,
		"Expr_Surprised": 0.78 * _surprise,
		"Mouth_Open": route.story.talk.speech("Pip"),
		"Mouth_Smile": 0.12 * (1.0 - happy) * (1.0 - _concern),
		"Look_Left": 0.55 * maxf(_turn, 0.0),
		"Look_Right": 0.55 * maxf(-_turn, 0.0),
		"Look_Up": 0.40 * maxf(-head, 0.0),
		"Look_Down": 0.40 * maxf(head, 0.0),
		"Brow_Raise_R": 0.36 * _beckon + 0.22 * _concern,
		"Blink_L": blink, "Blink_R": blink,
	})

func reset() -> void:
	pip.transform = _root_transform
	if is_instance_valid(rig):
		rig.reset_bone_poses()
	if is_instance_valid(meeting):
		meeting._pip_controls.face({})
