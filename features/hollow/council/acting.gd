extends Node3D
## A question at the Tree. Keep the same two actors across both journeys.
## Their responses depend on who is speaking, never on water or a score.
const STANDING := preload("res://features/hollow/council/gestures/standing.gd")
const AT_COUNCIL := Vector3(-0.80, 2.78, -32.60)
const LOW := Vector3(-0.77, 2.44, -32.55)

var _company: Node
var _meeting: Node
var _guide: Node
var _pip: Node3D
var _rig: Skeleton3D
var _body: ShCharacter3D
var _presenter: ChibiAnimationPresenter
var _face: Node
var _standing: STANDING
var _start: Transform3D
var _pip_face_start: Dictionary
var _clock := 0.0
var _active := false
var _free := false
var _emotion := ""
var _focus := Vector3.ZERO
var _droop := 0.0
var _gesture := 0.0
var _trust := 0.0
var _reach := 0.0
var _perch := 0.0
var _speech := 0.0
var _wing_phase := 0.0
var _speed := Vector3.ZERO
var _travel := Vector3.ZERO
var _turn_from := 0.0
var _turn_time := -1.0
var _facing := false
var goodnight_done := false
var _guest_phase := 0
var _guest_time := 0.0


func setup(route: Node, company: Node) -> void:
	_company = company
	_meeting = route.meeting
	_guide = route.guide
	_pip = _meeting._pip
	_rig = _meeting._pip_rig
	_body = route.opening.runner
	_presenter = _body.get_node("AnimationPresenter")
	_face = _meeting._face


func begin() -> void:
	if _active:
		return
	_active = true
	_start = _pip.transform
	_travel = _start.origin
	_pip_face_start = _meeting._pip_controls.face_weights()
	_clock = 0.0
	_turn_time = -1.0
	_facing = false
	_wing_phase = _guide._time * 29.0 + 1.83 * sin(_guide._time * 2.61)
	_focus = to_local(_body.global_position) + Vector3.UP * 0.89
	_standing = STANDING.new()
	_standing.name = "Listening"
	_standing.meeting = _meeting
	_standing.focus = _pip.global_position + Vector3.UP * 0.64
	var skeleton: Skeleton3D = _meeting.opening.player_skeleton()
	skeleton.add_child(_standing)


func _beat(t: float, start: float, crest: float, finish: float) -> float:
	return smoothstep(start, crest, t) * (1.0 - smoothstep(crest, finish, t))


func _eyes(actor: Node3D) -> Vector3:
	return to_local(actor.global_position) + Vector3.UP * 0.67


func _turn_to_council(delta: float) -> void:
	if _facing or _clock < 0.20:
		return
	if _turn_time < 0.0:
		if not _body.is_on_floor() or _body.is_external_control_active() or _body.snapshot().speed > 0.12:
			return
		# The last strafe can leave Chibi looking across the room. Start
		# from the visible heading, which can differ from the motor's yaw.
		var front := _presenter.visual_pivot.global_basis.z
		_turn_from = atan2(-front.x, -front.z)
		_turn_time = 0.0
	var pairs := maxi(1, ceili(absf(_turn_from) / 1.15))
	var arc := -_turn_from / float(pairs)
	_turn_time += delta
	var progress := minf(float(pairs), _turn_time / 0.47)
	var phase := progress - floorf(progress)
	var shift := smoothstep(0.04, 0.96, phase)
	var heading := _turn_from + arc * (floorf(progress) + shift)
	# With zero movement intent the presenter retains its previous travel
	# heading. Set that heading and the motor's facing together. Resting and
	# resuming both keep the final direction without moving the runner.
	_body.set_intent(Vector3.ZERO, false, false, Vector3.FORWARD.rotated(Vector3.UP, heading))
	_presenter._travel_heading = heading
	_standing.step_arc = arc
	_standing.step_phase = phase
	if progress >= float(pairs):
		_facing = true
		_standing.step_arc = 0.0


func advance(delta: float, beat: StringName, elapsed: float) -> void:
	if not _active or delta <= 0.0:
		return
	_clock += delta
	var t := elapsed
	var feet := to_local(_body.global_position)
	var child := feet + Vector3.UP * 0.89
	var friend := feet + Vector3(-0.532, 0.009, -0.113)
	var elder := _eyes(_company.elder)
	var builder := _eyes(_company.builder)
	var focus := elder
	var destination := AT_COUNCIL
	var gaze := elder
	var emotion := "curious"
	var shy := 0.0
	var clutch := 0.0
	var down := 0.0
	var land := 0.0
	var reach := 0.0
	var release := 0.0
	var gesture := 0.0
	var nod := 0.0
	var tip := 0.0
	var palm := 0.0
	var trust := 0.0
	_speech = 0.0
	var walking := beat in [&"wait", &"follow", &"return_wait"]
	if not walking:
		_turn_to_council(delta)
	match beat:
		&"arrival":
			# Clear Chibi's head even if she ran ahead of her friend.
			var cross := smoothstep(0.0, 1.53, t)
			destination = _start.origin.lerp(AT_COUNCIL, cross)
			destination += Vector3(-0.34, 0.71, -0.06) * sin(cross * PI)
			focus = child.lerp(elder, smoothstep(0.86, 1.65, t))
			gaze = _pip.position.lerp(elder, smoothstep(1.02, 1.88, t))
			tip = _beat(t, 0.68, 1.29, 2.26) * 0.13
			gesture = _beat(t, 1.33, 1.83, 2.46)
			emotion = "surprised" if t < 1.18 else "curious"
		&"measure":
			gaze = _eyes(_company.wonder)
			focus = gaze.lerp(child, _beat(t, 0.94, 2.06, 3.37))
			tip = -0.17 * _beat(t, 0.30, 1.43, 3.56)
			shy = _beat(t, 1.08, 2.10, 3.97)
			emotion = "curious" if t < 1.61 else "embarrassed"
		&"loss":
			focus = builder
			gaze = builder
			shy = smoothstep(0.48, 2.4, t)
			clutch = smoothstep(2.1, 3.68, t)
			emotion = "worried" if t < 1.76 else "sad"
			nod = 0.13 * _beat(t, 1.22, 2.84, 4.80)
		&"rule", &"know", &"ask":
			shy = 1.0
			clutch = 1.0
			emotion = "worried"
			down = smoothstep(1.18, 3.41, t) if beat == &"rule" else 1.0
			var see := smoothstep(0.61, 1.64, t) if beat == &"ask" else 0.0
			destination = AT_COUNCIL.lerp(LOW, down)
			down *= 1.0 - see
			focus = elder.lerp(child, see)
			gaze = elder.lerp(_pip.position + Vector3.UP * 0.63, 0.74 * down)
			if beat == &"know":
				_speech = _beat(t, 0.14, 0.35, 0.83)
			if beat == &"ask":
				gaze = gaze.lerp(feet + Vector3(0, 0.1, -1.20), smoothstep(0.07, 1.02, t))
				emotion = "sad"
		&"stand":
			var crossing := smoothstep(0.16, 1.98, t)
			destination = LOW.lerp(friend, crossing)
			destination += Vector3(-0.166, 0.24, -0.046) * sin(crossing * PI)
			land = smoothstep(1.34, 2.04, t)
			focus = child.lerp(elder, smoothstep(1.28, 2.10, t))
			reach = smoothstep(1.57, 2.28, t)
			release = smoothstep(1.30, 2.17, t)
			clutch = 1.0 - smoothstep(2.64, 3.73, t)
			shy = 1.0 - smoothstep(1.64, 3.57, t)
			var look := smoothstep(0.48, 1.41, t)
			gaze = (feet + Vector3(0, 0.1, -1.2)).lerp(_pip.position + Vector3.UP * 0.63, look)
			emotion = "sad" if t < 0.95 else "surprised" if t < 2.16 else "relieved"
			nod = _beat(t, 2.16, 2.62, 3.30) * 0.17
			trust = smoothstep(1.67, 2.98, t)
			_speech = _beat(t, 1.91, 2.44, 3.87)
		_:
			destination = friend
			land = 1.0
			trust = 1.0
			emotion = "affectionate"
			match beat:
				&"appeal":
					reach = 1.0 - smoothstep(1.13, 2.52, t)
					release = 1.0
					gaze = (_pip.position + Vector3.UP * 0.64).lerp(elder, smoothstep(0.05, 1.34, t))
					gesture = _beat(t, 0.21, 1.64, 3.32)
					_speech = _beat(t, 0.18, 1.08, 3.08)
				&"wish":
					focus = child.lerp(elder, smoothstep(1.24, 2.15, t))
					gaze = focus.lerp(_pip.position + Vector3.UP * 0.63, 1.0 - smoothstep(0.64, 1.82, t))
					nod = _beat(t, 0.48, 0.84, 1.29) * 0.20
					emotion = "worried" if t > 1.75 else "affectionate"
					gesture = _beat(t, 1.52, 2.15, 2.86)
					_speech = _beat(t, 1.03, 1.82, 2.78)
				&"huddle":
					emotion = "worried"
					shy = _beat(t, 0.29, 1.32, 4.55) * 0.45
					gaze = elder.lerp(builder, _beat(t, 0.31, 1.31, 2.1))
					focus = elder.lerp(child, _beat(t, 1.42, 2.10, 3.18))
					tip = 0.11 * sin(t * 2.06)
				&"try":
					emotion = "curious" if t < 1.28 else "relieved"
					nod = _beat(t, 1.61, 2.03, 2.70) * 0.22
					focus = elder.lerp(child, _beat(t, 1.41, 2.51, 4.11))
					gaze = elder.lerp(_pip.position + Vector3.UP * 0.64, _beat(t, 1.79, 2.58, 4.24))
				&"return_gather", &"verdict", &"host":
					# Pip remains beside the elders through the whole discussion.
					# She catches Chibi's eye once, then waits for the answer.
					destination = AT_COUNCIL + Vector3.UP * (0.016 * sin(_clock * 2.8))
					land = 1.0
					focus = elder
					gaze = elder.lerp(child, _beat(t, 0.12, 0.69, 1.44))
					emotion = "worried"
					if beat == &"verdict":
						trust = smoothstep(1.64, 2.43, t)
						tip = -0.12 * _beat(t, 1.78, 2.45, 3.74)
						emotion = "relieved" if t > 2.05 else "worried"
					elif beat == &"host":
						trust = 1.0
						gaze = elder.lerp(_eyes(_company.host), smoothstep(0.43, 1.40, t))
						emotion = "relieved"
				&"errand", &"offer":
					focus = builder
					gaze = builder
					emotion = "curious"
					if beat == &"errand":
						palm = _beat(t, 1.6, 2.82, 4.40) * 0.79
						gaze.y -= 0.35 * palm
					else:
						tip = 0.065 * sin(1.78 * t)
						focus = builder.lerp(child, _beat(fposmod(t, 6.90), 1.80, 2.95, 4.40))
				&"wait", &"follow", &"return_wait":
					land = 0.0
					focus = builder if beat == &"follow" else child
					destination = AT_COUNCIL
					var day = _guide.route.day
					if beat == &"follow" and is_instance_valid(day) and day.beat in [&"home", &"reveal"]:
						var visit := _guest_visit(delta, feet, child, day.beat)
						destination = visit.point
						focus = visit.look
						gesture = visit.wave
						_speech = visit.speech
						land = visit.land
					destination.y += 0.044 * sin(2.85 * _clock) * (1.0 - land)
					destination = _pip.position.lerp(destination, 1.0 - exp(-5.4 * delta))
	var smooth := 1.0 - exp(-9.0 * delta)
	_focus = _focus.lerp(focus, smooth)
	_droop = lerpf(_droop, down, smooth)
	_perch = lerpf(_perch, land, smooth)
	_reach = lerpf(_reach, reach, smooth)
	_gesture = lerpf(_gesture, gesture, smooth)
	_trust = lerpf(_trust, trust, smooth)
	var movement := (destination - _travel) / maxf(0.001, delta)
	_travel = destination
	_speed = _speed.lerp(movement.limit_length(5.5), smooth)
	if not _guide.route.day or not _guide.route.day.rounds:
		_pip.position = destination
		if not walking:
			_pip.position.y += sin(4.1 * _clock) * 0.018 * (1.0 - _perch)
		_pip_pose(delta, feet)
	_standing.weight = lerpf(_standing.weight, 0.0 if walking else smoothstep(0.12, 0.54, _clock), smooth)
	_standing.focus = _standing.focus.lerp(to_global(gaze), smooth)
	_standing.shy = lerpf(_standing.shy, shy, smooth)
	_standing.clasp = lerpf(_standing.clasp, clutch, smooth)
	_standing.touch = _reach
	_standing.release = lerpf(_standing.release, release, smooth)
	_standing.open = lerpf(_standing.open, palm, smooth)
	_standing.tip = lerpf(_standing.tip, tip, smooth)
	_standing.nod = lerpf(_standing.nod, nod, smooth)
	_standing.breath = sin(_clock * 2.88) * 0.016
	if walking:
		if not _free:
			_clear_face()
	elif emotion != _emotion:
		_face.set_expression(emotion)
		_emotion = emotion
		_presenter.set_tuft_attention_target(_pip if beat == &"stand" else _company.elder)
	_free = walking


func _guest_visit(dt: float, feet: Vector3, child: Vector3, stage: StringName) -> Dictionary:
	# Pip visits after Nell has shown the room. She passes through the open
	# doorway, says goodnight, then flies out before Chibi looks at the photo.
	var door := Vector3(27.0, 3.17, -39.64)
	var room := Vector3(27.83, 3.18, -41.62)
	var home := AT_COUNCIL
	if stage == &"home" and _guest_phase == 0 and feet.x > 22.6 and feet.z < -29.5:
		_guest_phase = 1
		_guest_time = 0.0
	_guest_time += dt
	var point := home
	var look := child
	var wave := 0.0
	var speech := 0.0
	var land := 0.0
	match _guest_phase:
		1:
			var u := smoothstep(0.0, 2.7, _guest_time)
			point = home.lerp(door, u) + Vector3.UP * 2.11 * sin(PI * u)
			look = door.lerp(child, u)
			if _guest_time >= 2.7:
				_guest_phase = 2
				_guest_time = 0.0
		2:
			var u := smoothstep(0.0, 0.95, _guest_time)
			point = door.lerp(room, u) + Vector3.UP * 0.14 * sin(PI * u)
			wave = 0.65 * sin(PI * u)
			if _guest_time >= 0.95:
				_guest_phase = 3
				_guest_time = 0.0
		3:
			point = room
			if feet.z < -40.11 and absf(feet.x - 27.0) < 1.35:
				_guest_phase = 4
				_guest_time = 0.0
				_guide.route.story.talk.say("Pip", "Goodnight. I’ll come and get you in the morning.", 3.02)
				_guide.route.voice.play(&"answer", 1.02, -20.0)
		4:
			point = room
			wave = 0.80 * _beat(_guest_time, 0.05, 0.65, 1.75)
			speech = _beat(_guest_time, 0.12, 0.57, 1.67)
			if _guest_time >= 1.85:
				_guest_phase = 5
				_guest_time = 0.0
		5:
			var u := smoothstep(0.0, 1.18, _guest_time)
			point = room.lerp(door, u)
			wave = 0.48 * (1.0 - u)
			if _guest_time >= 1.18:
				goodnight_done = true
				_guest_phase = 6
				_guest_time = 0.0
		6:
			var u := smoothstep(0.0, 2.6, _guest_time)
			point = door.lerp(home, u) + Vector3.UP * 2.11 * sin(PI * u)
			if _guest_time >= 2.6:
				_guest_phase = 7
		_:
			point = home
	return {"point": point, "look": look, "wave": wave, "speech": speech, "land": land}


func _pip_pose(delta: float, feet: Vector3) -> void:
	var direction := _focus - (_pip.position + Vector3.UP * 0.64)
	var yaw := atan2(-direction.x, -direction.z)
	# As both feet come down, leave the right shoulder within arm's
	# length of Chibi. The head can keep turning to follow the speaker.
	var stance := lerp_angle(yaw, -0.12, _reach)
	_pip.rotation.y = lerp_angle(_pip.rotation.y, stance, 1.0 - exp(-7.3 * delta))
	var speed := _speed.length() / 5.5
	var bank := clampf((_pip.basis.inverse() * _speed).x * -0.06, -0.21, 0.21)
	var breath := 0.014 * sin(_clock * 3.19)
	var lean := _droop * 0.148 + speed * 0.26 + _gesture * 0.085 + breath
	var head := atan2(-direction.y, Vector2(direction.x, direction.z).length())
	var reply := _speech * (0.5 + 0.5 * sin(_clock * 16.3 + sin(_clock * 5.7)))
	var glance := clampf(angle_difference(_pip.rotation.y, yaw), -0.68, 0.68)
	_rig.reset_bone_poses()
	_meeting._pip_turn("body", Vector3.RIGHT, lean)
	_meeting._pip_turn("body", Vector3.BACK, bank)
	_meeting._pip_turn("head", Vector3.UP, glance)
	_meeting._pip_turn("head", Vector3.RIGHT, lerpf(clampf(head, -0.44, 0.4), 0.50, _droop)
		- lean * 0.52 + 0.054 * reply)
	_meeting._pip_turn("head", Vector3.BACK, -0.54 * bank - 0.16 * _droop + 0.074 * _trust)
	_wing_phase += delta * lerpf(28.0 + 6.4 * speed, 3.85, _perch)
	for side in ["_l", "_r"]:
		var sign_side := 1.0 if side == "_l" else -1.0
		var flutter := sin(_wing_phase + sign_side * 0.07)
		var fold := lerpf(0.35 + flutter * 0.36, 0.52 + flutter * 0.04, _perch)
		_meeting._pip_turn("wing" + side, Vector3.UP, sign_side * fold)
		_meeting._pip_turn("wing" + side, Vector3.BACK, sign_side * (0.23 - 0.19 * _perch + 0.18 * reply))
		_meeting._pip_turn("leg" + side, Vector3.RIGHT,
			(0.17 + 0.62 * speed + sign_side * sin(4.56 * _clock) * 0.16) * (1.0 - _perch) - lean)
		var hand := Vector3(-0.109 * sign_side, -0.124, 0.019 + 0.146 * speed)
		hand = hand.lerp(Vector3(0.058 * sign_side, -0.085, -0.126), _droop)
		var hand_direction: Vector3 = _pip.global_basis * hand
		if side == "_l":
			hand = hand.lerp(Vector3(-0.11, 0.021 + 0.04 * reply, -0.13), _gesture)
			hand_direction = _pip.global_basis * hand
		else:
			var arm := _rig.find_bone("upperarm_r")
			if arm >= 0:
				var shoulder := _rig.to_global(_rig.get_bone_global_pose(arm).origin)
				var aim := to_global(feet + Vector3(-0.279, 0.453, -0.111))
				hand_direction = hand_direction.lerp(aim - shoulder, _reach)
		_meeting._pip_controls.aim_arm(side, hand_direction, 1.0, 0.08 * _droop)
	_standing.mitten = _meeting._pip_controls.palm_world("_r")
	var blink: float = _meeting._pip_controls.blink(_clock)
	_meeting._pip_controls.face({
		"Expr_Sad": 0.83 * _droop * (1.0 - 0.35 * reply),
		"Expr_Happy": 0.76 * _trust * (1.0 - _droop) * (1.0 - 0.35 * reply),
		"Mouth_Open": 0.74 * reply,
		"Look_Left": 0.50 * maxf(glance, 0.0),
		"Look_Right": 0.50 * maxf(-glance, 0.0),
		"Look_Up": 0.32 * maxf(-head, 0.0) * (1.0 - _droop),
		"Look_Down": 0.58 * _droop,
		"Brow_Raise_R": 0.27 * _gesture * (1.0 - _droop),
		"Blink_L": blink, "Blink_R": blink,
	})
	_guide._gold.position = _pip.position + Vector3.UP * 0.42
	_guide._gold.light_energy = 0.38 + _trust * 0.12 + reply * 0.07


func _clear_face() -> void:
	_face.clear_expression_override()
	_presenter.set_tuft_attention_target(null)
	_emotion = ""


func reset() -> void:
	if not _active:
		return
	_active = false
	_clear_face()
	if is_instance_valid(_standing):
		_standing.active = false
		_standing.queue_free()
	_standing = null
	_pip.transform = _start
	_meeting._pip_controls.face(_pip_face_start)
	_rig.reset_bone_poses()
