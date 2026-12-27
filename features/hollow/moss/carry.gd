extends Node3D
## Two pairs of hands, one bundle. The errand owns all choices and inventory.
const HANDS := preload("res://features/hollow/moss/labour/hands.gd")
const PARTNER := preload("res://features/hollow/moss/labour/briar.gd")
const FLAX := preload("res://features/hollow/moss/labour/thread.gd")
const BED := Vector3(15.88, 2.22, -32.10)
const LOAD_SPEED := 1.8
const FREE := [&"twig", &"moss", &"carry", &"help", &"weave", &"rest"]
const BED_READY := [&"arrive", &"weave", &"tie", &"settle", &"notice", &"laugh", &"rest"]

var bank_visit := false
var _route: Node
var _body: ShCharacter3D
var _presenter: ChibiAnimationPresenter
var _face: Node
var _hands: HANDS
var _partner := PARTNER.new()
var _roll: Node3D
var _original: Transform3D
var _entry: Transform3D
var _push_pose: Transform3D
var _released := false
var _beat: StringName = &""
var _old := &""
var _clock := 0.0
var _active := false
var _cap := false
var _emotion := ""
var _mouth_active := false
var _stepping := false
var _step_time := 0.0
var _first_yaw := 0.0
var _arc := 0.0
var _last_pos := Vector3.ZERO
var _gait := 0.0
var _pace := 0.0
var _sway := 0.0
var _drift := 0.0


func setup(route: Node, builder: Node3D, bundle: Node3D) -> void:
	_route = route
	_body = route.opening.runner
	_presenter = _body.get_node("AnimationPresenter")
	_face = route.meeting._face
	_roll = bundle
	_original = _roll.transform
	_last_pos = to_local(_body.global_position)
	_hands = HANDS.new()
	_hands.name = "TwoHandsFull"
	_hands.meeting = route.meeting
	_hands.focus = _body.global_position + Vector3.UP * 0.8
	_hands.left_grip = bundle.get_node("GripL")
	_hands.right_grip = bundle.get_node("GripR")
	if _hands.left_grip.position.x > _hands.right_grip.position.x:
		var swap := _hands.left_grip
		_hands.left_grip = _hands.right_grip
		_hands.right_grip = swap
	_hands.thread = FLAX.new()
	add_child(_hands.thread)
	var other := FLAX.new()
	add_child(other)
	_partner.setup(builder, bundle.get_node("Cord"), other)
	route.opening.player_skeleton().add_child(_hands)
	process_physics_priority = -10
	set_physics_process(false)
	_active = true


func _physics_process(_delta: float) -> void:
	# Apply after the water adapter on dry land and before the motor.
	if _active and _beat == &"carry" and is_instance_valid(_body) and _body.is_on_floor() \
			and not _body.is_external_control_active() and _body.get_external_speed_cap() >= LOAD_SPEED:
		_cap = _body.set_external_speed_cap(LOAD_SPEED)
	else:
		_release_cap()


func _release_cap() -> void:
	if _cap and is_instance_valid(_body) and _body.get_external_speed_cap() == LOAD_SPEED:
		_body.clear_external_speed_cap()
	_cap = false


func _enter(beat: StringName) -> void:
	_old = _beat
	_beat = beat
	_stepping = false
	_released = false
	_hands.step_arc = 0.0
	# A restored bed must also contain the same moss on the very first
	# frame. The last frame of placement may be skipped at a low frame rate.
	if beat in BED_READY and _old not in BED_READY:
		_roll.global_transform = global_transform * Transform3D(Basis.IDENTITY, BED)
	_entry = global_transform.affine_inverse() * _roll.global_transform
	_partner.begin(beat, _entry, _old == &"carry")
	if beat != &"carry":
		_release_cap()
	set_physics_process(beat == &"carry")


func _pulse(t: float, start: float, peak: float, end: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(peak, end, t))


func _turn(dt: float, where: Vector3, invited := false) -> void:
	# Leave steering and every moving stride to the motor. A planted turn
	# only starts after the story has paused input and the last step lands.
	if (not invited and _beat in FREE) or _beat == &"pass" or not _body.is_on_floor() \
			or _body.is_external_control_active() or _body.snapshot().speed > 0.18:
		return
	if not _stepping:
		var direction := to_global(where) - _body.global_position
		if Vector2(direction.x, direction.z).length_squared() < 0.001:
			return
		var forward := _presenter.visual_pivot.global_basis.z
		_first_yaw = atan2(-forward.x, -forward.z)
		_arc = angle_difference(_first_yaw, atan2(-direction.x, -direction.z))
		_step_time = 0.0
		_stepping = true
	var count := maxi(1, ceili(absf(_arc) / 1.25))
	var stride := _arc / float(count)
	_step_time += dt
	var progress := minf(float(count), _step_time / 0.28)
	var phase := progress - floorf(progress)
	var yaw := _first_yaw + stride * (floorf(progress) + smoothstep(0.04, 0.96, phase))
	_body.set_intent(Vector3.ZERO, false, false, Vector3.FORWARD.rotated(Vector3.UP, yaw))
	_presenter._travel_heading = yaw
	_hands.step_arc = stride if progress < count else 0.0
	_hands.step_phase = phase


func _on_chibi(dt: float, feet: Vector3) -> Transform3D:
	var front := _presenter.visual_pivot.global_basis.z
	var yaw := atan2(-front.x, -front.z)
	var frame := Basis(Vector3.UP, yaw)
	var gap := feet - _last_pos
	var step := minf(Vector2(gap.x, gap.z).length(), 0.07)
	_gait += step * 7.72
	_pace = lerpf(_pace, clampf(step / maxf(0.001, dt * LOAD_SPEED), 0.0, 1.0), 1.0 - exp(-8.0 * dt))
	_sway = lerpf(_sway, clampf(_body.snapshot().yaw_delta * -1.45, -0.12, 0.12), 1.0 - exp(-7.0 * dt))
	_drift = lerpf(_drift, _pace * 0.027, 1.0 - exp(-3.8 * dt))
	var rock := sin(_gait) * _pace
	var rise := 0.431 + 0.014 * _pace * sin(2.0 * _gait) + 0.005 * sin(3.0 * _clock)
	var handle := Vector3(rock * 0.013, rise, -0.406 + _drift)
	var roll := frame * Basis.from_euler(Vector3(-0.298 - _drift, _sway, 0.035 * rock))
	return Transform3D(roll, feet + frame * handle)


func _on_briar() -> Transform3D:
	var actor := _partner.actor
	var basis_back := actor.basis * Basis(Vector3.UP, PI)
	var hold := Vector3(0.0, 0.325 + 0.008 * sin(_clock * 6.1), -0.347)
	return Transform3D(basis_back * Basis(Vector3.RIGHT, -0.46), actor.position + basis_back * hold)


func _carry(dt: float, t: float, feet: Vector3) -> void:
	var pose := _entry
	match _beat:
		&"lift":
			var lift := smoothstep(0.31, 1.08, t)
			pose = _entry.interpolate_with(_on_chibi(dt, feet), lift)
			pose.origin.y += 0.076 * _pulse(t, 0.52, 0.92, 1.22)
		&"carry":
			pose = _on_chibi(dt, feet)
		&"pass":
			var cross := smoothstep(0.57, 1.29, t)
			pose = _entry.interpolate_with(_on_briar(), cross)
			pose.origin.y += 0.073 * sin(PI * cross)
		&"help":
			pose = _on_briar()
		&"place":
			# Lower first, then give the soft roll a short push. Keep both
			# bindings in the palms until the moss starts to turn into bed.
			var mine := _old == &"carry"
			var push := 0.77 if mine else 0.61
			if not _released:
				_push_pose = _on_chibi(dt, feet) if mine else _on_briar()
				var press := smoothstep(0.13, push, t)
				_push_pose.origin.y -= (0.127 if mine else 0.051) * press
				_push_pose.origin -= _push_pose.basis.z * (0.087 if mine else 0.018) * press
				_released = t >= push
			var slide := smoothstep(push, push + 0.54, t)
			var settle := smoothstep(push + 0.122, push + 0.65, t)
			pose = _entry.interpolate_with(_push_pose, smoothstep(0.0, 0.15, t))
			pose.origin = pose.origin.lerp(BED, slide)
			pose.origin.y += 0.041 * sin(PI * slide)
			pose.basis = pose.basis.slerp(Basis.IDENTITY, settle)
		_:
			return
	_roll.global_transform = global_transform * pose


func _expression(emotion: String, mouth: float) -> void:
	if not is_instance_valid(_face):
		return
	if emotion != _emotion:
		if emotion == "":
			_face.clear_expression_override()
			_presenter.set_tuft_attention_target(null)
		else:
			_face.set_expression(emotion)
			_presenter.set_tuft_attention_target(_partner.actor if _beat in [&"notice", &"laugh"] else null)
		_emotion = emotion
	if mouth > 0.001:
		_face.set_control("AA", mouth)
	elif _mouth_active:
		_face.clear_control("AA")
	_mouth_active = mouth > 0.001


func advance(delta: float, beat: StringName, elapsed: float, target: Vector3) -> void:
	if not _active or delta <= 0.0 or _route.opening._is_paused():
		return
	if _beat != beat:
		_enter(beat)
	_clock += delta
	var feet := to_local(_body.global_position)
	var eyes := _partner.actor.position + Vector3.UP * 0.655
	var t := elapsed
	var aim := target
	var facing := target
	var crouch := 0.0
	var lift := 0.0
	var pinch := 0.0
	var tension := 0.0
	var nod := 0.0
	var giggle := 0.0
	var cup := 0.0
	var tip := 0.0
	var mouth := 0.0
	var fold := 0.0
	var mood := ""
	var weight := 1.0
	var watching := beat in [&"tie", &"settle"] and is_instance_valid(_route.moss) \
		and bool(_route.moss.delegated)
	var stationary := 1.0 - smoothstep(0.12, 0.83, _body.snapshot().speed)
	match beat:
		&"twig", &"moss", &"weave":
			weight = (1.0 - smoothstep(0.9, 1.95, feet.distance_to(target))) * 0.68
			weight *= stationary
		&"pluck":
			crouch = _pulse(t, 0.13, 0.59, 1.10)
			pinch = _pulse(t, 0.12, 0.67, 1.22)
			fold = 0.49 * crouch
			mood = "determined" if t < 0.8 else "relieved"
		&"lift":
			aim = _entry.origin
			facing = aim
			crouch = _pulse(t, 0.035, 0.42, 1.03)
			lift = smoothstep(0.06, 0.46, t)
			mood = "determined" if t < 0.96 else "surprised"
		&"carry":
			lift = 1.0
			tip = 0.053 * sin(3.25 * _clock)
			aim = feet + _presenter.visual_pivot.global_basis.z * 1.32 + Vector3.UP * 0.99
			mood = "determined"
		&"pass":
			aim = eyes
			lift = (1.0 - smoothstep(0.63, 0.91, t)) if _old == &"carry" else 0.0
			nod = 0.14 * _pulse(t, 0.75, 1.04, 1.33)
			mood = "relieved"
		&"help":
			aim = eyes
			weight = stationary * (1.0 - smoothstep(1.21, 4.2, eyes.distance_to(feet)))
		&"place":
			lift = (1.0 - smoothstep(0.85, 1.23, t)) if _old == &"carry" else 0.0
			crouch = _pulse(t, 0.18, 0.85, 1.40) if _old == &"carry" else 0.0
			fold = _pulse(t, 0.61, 0.94, 1.31) * 0.69 if _old == &"carry" else 0.0
			mood = "relieved"
		&"arrive":
			aim = target.lerp(eyes, _pulse(t, 0.23, 0.87, 1.3))
			tip = 0.10 * _pulse(t, 0.14, 0.74, 1.25)
			mood = "curious"
		&"tie", &"settle":
			var tying := beat == &"tie"
			var last := 2.2 if tying else 3.45
			var effort := smoothstep(0.02, 0.42, t) * (1.0 - smoothstep(last - 0.36, last, t))
			if watching:
				var glance := _pulse(t / last, 0.46, 0.76, 1.0)
				aim = target.lerp(eyes, glance)
				tip = 0.135 * effort - 0.20 * glance
				fold = effort * 0.31
				nod = 0.13 * _pulse(t / last, 0.67, 0.82, 0.97)
				mood = "curious" if t < 0.67 else "affectionate"
			else:
				crouch = 0.42 * effort
				pinch = effort
				tension = effort * (0.59 + 0.41 * sin(t * 6.7 - 1.56)) if tying else 0.0
				fold = effort * (0.64 - 0.37 * tension)
				nod = effort * 0.07 * cos(t * 6.12)
				mood = "determined" if tying else "curious"
		&"notice":
			aim = target.lerp(eyes, smoothstep(0.93, 1.71, t))
			tip = -0.17 * _pulse(t, 0.15, 0.89, 1.99)
			fold = 0.66 * _pulse(t, 0.01, 0.58, 1.68)
			mood = "surprised" if t < 0.89 else "mischievous"
		&"laugh":
			facing = eyes
			aim = eyes.lerp(target, smoothstep(2.34, 3.40, t))
			var burst := _pulse(t, 0.03, 0.43, 1.47) + 0.70 * _pulse(t, 1.46, 1.82, 2.73)
			giggle = burst * sin(17.74 * t)
			cup = _pulse(t, 0.07, 0.49, 2.97)
			mouth = 0.34 * burst + 0.18 * giggle
			nod = -0.18 * burst + 0.036 * giggle + 0.11 * _pulse(t, 2.61, 2.96, 3.39)
			tip = 0.13 * burst
			mood = "happy" if t < 2.51 else "affectionate"
		_:
			weight = 0.0
	# After the last stride she is often still looking down the path.
	# Turn toward the door during the wide shot, then follow Pip's glance.
	var invited: bool = beat == &"rest" and _route.day.beat == &"reveal"
	if invited:
		var at: float = _route.day.elapsed
		facing = Vector3(27.1,3.6,-40.0)
		aim = facing.lerp(Vector3(28.31,3.39,-39.36),smoothstep(2.72,4.35,at))
		weight = smoothstep(0.36,1.70,at) * (1.0 - smoothstep(5.31,6.45,at))
		mood = "surprised" if at < 3.41 else "affectionate"
		tip = -0.083 * _pulse(at,2.65,3.72,5.51)
		cup = 0.68 * _pulse(at,1.94,3.35,5.88)
		mouth = 0.20*_pulse(at,3.13,3.42,3.66) + 0.12*_pulse(at,3.69,3.89,4.15)
	_turn(delta, facing, invited)
	var moss := to_local(_roll.global_position)
	var lent := bank_visit and beat == &"rest"
	if not lent:
		_partner.advance(delta, beat, t, target, feet, moss, _old == &"carry", watching)
	_carry(delta, t, feet)
	if not lent:
		_partner.grip(beat, t, target, _old == &"carry", _hands.left_grip, _hands.right_grip)
	_last_pos = feet
	var ease := 1.0 - exp(-delta * 11.0)
	_hands.weight = lerpf(_hands.weight, weight, ease)
	_hands.focus = _hands.focus.lerp(to_global(aim), ease)
	_hands.work = to_global(target)
	_hands.lift = lift
	_hands.crouch = crouch
	_hands.pinch = pinch
	_hands.twist = t * 6.7
	_hands.tension = tension
	_hands.nod = nod
	_hands.cup = cup
	_hands.giggle = giggle
	_hands.fold = fold
	_hands.tip = tip
	_hands.breath = _hands.weight * 0.013 * sin(3.1 * _clock)
	_expression(mood, mouth)


func reset() -> void:
	if not _active:
		return
	_active = false
	set_physics_process(false)
	_release_cap()
	if is_instance_valid(_hands):
		_hands.active = false
		_hands.queue_free()
	if is_instance_valid(_face):
		_expression("", 0.0)
	if is_instance_valid(_roll):
		_roll.transform = _original
	for child in get_children():
		child.queue_free()


func _exit_tree() -> void:
	reset()
