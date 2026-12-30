extends Node3D
## The continuation is entered only by the ordinary Act I clock, after the
## unskippable meeting and line. A polite refusal reaches the same next scene.

const WEB := preload("res://features/hollow/dew_web.gd")
const OFFER := preload("res://features/hollow/pip_offer.gd")
const UI := preload("res://features/hollow/dew_choices.gd")
const SOUND := preload("res://features/hollow/clearing_sounds.gd")
const LIGHT := preload("res://features/hollow/clearing_light.gd")
const TRAIL := preload("res://features/hollow/trail/story.gd")
const GARDEN := preload("res://features/hollow/trail/garden.gd")
const TEND := 12.0
const TAKE := 1.25
const GIVE_BACK := 2.2
const TOUCH := WEB.TOUCH
const REFILL := WEB.REFILL

const VOICES := preload("res://features/hollow/trail/conversation.gd")
var talk: VOICES
var attending: SkeletonModifier3D
var opening: Node
var meeting: Node
var web
var pip
var choices
var sound
var light
var route
var _garden: GARDEN
var _workroom: TRAIL.COUNCIL.CAST
var phase: StringName = &"idle"
var since := 0.0
var armed := false
var cursor := Vector2(0.42, 0.44)
var took_dipper := false
var returned_with := 0
var _wide: Transform3D
var _near: Transform3D
var _quiet := 0.0
var _mode := &"keys"
var _held: Dictionary = {}
var _move := Vector2.ZERO
var _stick := Vector2.ZERO
var _gesture := ""
var _started_on := &""
var _landing := Vector2.ZERO
var _dip_time := -1.0
var _landed := false
var _waiting_to_return := false
var _answer_at := -1.0
var _last_praise := -10.0
var _high_note := false
var _saved_cc := false

func setup(owner_scene: Node, performers: Node) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	opening = owner_scene
	meeting = performers
	# A bank may be staging plants before it has a performer.
	var rig: Skeleton3D = opening.player_skeleton() if opening.has_method(&"player_skeleton") else null
	if is_instance_valid(rig):
		attending = preload("res://features/hollow/trail/attention.gd").new()
		attending.bind(self,rig)
	if DisplayServer.get_name() != "headless":
		var lens := preload("res://features/hollow/art/clover_lens.gd").new()
		add_child(lens)
		lens.setup(self)
	if OS.has_feature("mobile") or "--mobile-menu" in OS.get_cmdline_user_args():
		_mode = &"touch"

# Stage scenery once per frame, outside the opening clock's 50 ms
# substeps. Leave the meeting, original plants and path collision alone.
func _process(delta: float) -> void:
	if not is_instance_valid(opening) or is_instance_valid(route) or delta <= 0.0:
		return
	if opening.phase not in [&"bank", &"small", &"meeting", &"hollow"]:
		return
	if not opening.continue_story or opening._leaving or opening._is_paused() \
			or not is_instance_valid(opening.bank.study):
		return
	if not is_instance_valid(_garden):
		_garden = GARDEN.new()
		_garden.name = "AlongTheWater"
		_garden.hide()
		add_child(_garden)
	elif not is_instance_valid(_workroom):
		# Give the residents' cloth and faces time to reach the renderer.
		# They belong to this visit and stay offstage until the paper map.
		_workroom = TRAIL.COUNCIL.CAST.new()
		_workroom.name = "Workroom"
		_workroom.hide()
		add_child(_workroom)
		_workroom.prepare()
		return
	_garden.prepare(opening, delta)

func begin() -> void:
	if phase != &"idle" or meeting.phase != &"clearing":
		return
	talk = VOICES.new()
	add_child(talk)
	_wide = opening.sequence_camera.global_transform
	var eye: Vector3 = meeting._seat + Vector3(0.80, 0.60, 2.04)
	var aim: Vector3 = meeting._seat + Vector3(0.57, 0.48, 0.0)
	_near = Transform3D(Basis.IDENTITY.looking_at(aim - eye, Vector3.UP), eye)
	light = meeting.hand_over_light(self)
	web = WEB.new()
	web.name = "Silk"
	add_child(web)
	web.setup(meeting)
	pip = OFFER.new()
	pip.name = "PipsInvitation"
	add_child(pip)
	pip.setup(meeting)
	choices = UI.new()
	add_child(choices)
	choices.captions = _saved_cc
	sound = SOUND.new()
	add_child(sound)
	# Input intercepted by the clearing must never leave the hidden card
	# waiting for a release it cannot receive.
	meeting._card._held.clear()
	cursor = Vector2(0.42, 0.44)
	returned_with = 0
	took_dipper = false
	_high_note = false
	_last_praise = -10.0
	_enter(&"tending")

func _enter(next: StringName) -> void:
	phase = next
	since = 0.0
	_gesture = ""
	_started_on = &""
	armed = false
	_quiet = 0.0
	_dip_time = -1.0
	_answer_at = -1.0
	_waiting_to_return = false
	choices.enter(phase, _mode)
	if phase == &"offer":
		sound.play(&"question")
		choices.say("Pip trills a question.")
	elif phase == &"take":
		took_dipper = true
	elif phase == &"return" or phase == &"decline":
		returned_with = web.count

func pose_chibi(rig: Skeleton3D) -> void:
	if is_instance_valid(route):
		route.pose_chibi(rig)
	elif is_instance_valid(pip) and phase != &"idle":
		pip.pose_chibi(rig)

func advance(delta: float) -> void:
	if phase == &"idle" or delta <= 0.0 or opening._is_paused():
		return
	talk.advance(delta)
	if attending: attending.advance(delta)
	if is_instance_valid(route):
		route.advance(delta)
		return
	if phase in [&"offer", &"take", &"placing"] and DisplayServer.get_name() != "headless" \
			and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var prior := since
	since += delta
	meeting.time += delta
	opening.adaptive_actor.stage_walk(0.0, delta)
	if not armed and phase in [&"offer", &"placing"]:
		_quiet = _quiet + delta if _held.is_empty() and _stick.length() < 0.25 else 0.0
		armed = _quiet >= 0.14
	var approach := 0.0
	var shade := 0.0
	match phase:
		&"tending":
			shade = 1.0 - smoothstep(0.0, 0.95, since)
			if prior < 1.33 and since >= 1.33:
				sound.play(&"dew", 0.92, -22.0)
				talk.say("Pip", "We put them here. Then she moves them.", 3.20, false, &"thoughtful")
			if prior < 4.70 and since >= 4.70:
				sound.play(&"question", 1.05, -19.0)
				talk.say("Pip", "Do you want to... Oh! I\u2019m Pip.", 2.63)
			if prior < 7.43 and since >= 7.43:
				talk.say("Chibi", "I\u2019m Chibi.", 1.99)
			if prior < 9.54 and since >= 9.54:
				talk.say("Pip", "Your turn, Chibi?", 2.36, false, &"surprised")
		&"take":
			approach = smoothstep(0.43, TAKE, since)
			if prior < 0.39 and since >= 0.39:
				sound.play(&"reed", 0.88)
			if prior < 0.72 and since >= 0.72:
				sound.play(&"reed", 1.2, -22.0)
		&"placing":
			approach = 1.0
			_update_cursor(delta)
			_update_dip(delta)
		&"return", &"decline":
			if phase == &"return":
				approach = 1.0 - smoothstep(0.0, 0.97, since)
				if prior < 1.01 and since >= 1.01:
					sound.play(&"reed", 0.95)
			if prior < 1.55 and since >= 1.55:
				sound.play(&"answer", 0.95)
				choices.say("Pip hums softly.")
			shade = smoothstep(1.72, GIVE_BACK, since)
	var camera: Camera3D = opening.sequence_camera
	# Begin on the same side of the silk where Pip moved the pearl.
	# Follow her as she comes across. Let the two speakers settle before
	# the player chooses whether to take the dipper.
	var offer_push := smoothstep(1.95, 3.82, since) if phase == &"tending" else 1.0
	var demonstration: Transform3D = web.camera_pose().translated_local(Vector3(0.04,0.06,0.37))
	var two_shot := demonstration.interpolate_with(_near, offer_push)
	camera.global_transform = two_shot.interpolate_with(web.camera_pose(), approach)
	camera.fov = 38.0
	if not camera.current:
		camera.make_current()
	meeting._fade.color = Color(0, 0, 0, shade)
	web.advance(delta)
	web.show_cursor(cursor, phase == &"placing" and armed and _dip_time < 0.0)
	var aim: Vector3 = web.target(_landing if _dip_time >= 0.0 else cursor)
	pip.advance(delta, phase, since, aim, web.count, web.satisfied)
	light.advance(delta, approach)
	choices.advance(delta, _mode, web.satisfied, web.count)
	if phase == &"tending" and since >= TEND - 0.00001:
		_enter(&"offer")
	elif phase == &"take" and since >= TAKE - 0.00001:
		_enter(&"placing")
	elif phase in [&"decline", &"return"] and since >= GIVE_BACK - 0.00001:
		_leave_clearing()

func _update_cursor(delta: float) -> void:
	if not armed:
		return
	var directions := _held.values()
	var axis := Vector2(
		float(directions.has("right")) - float(directions.has("left")),
		float(directions.has("down")) - float(directions.has("up")))
	if _stick.length() > 0.22:
		axis = _stick.normalized() * inverse_lerp(0.22, 1.0, minf(_stick.length(), 1.0))
	if axis.length_squared() > 0.0:
		_move = _move.move_toward(axis.limit_length(), 6.0 * delta)
		cursor = (cursor + _move * Vector2(0.65, 1.0) * delta).clamp(Vector2.ZERO, Vector2.ONE)
	else:
		_move = Vector2.ZERO

func _pointer(pos: Vector2) -> void:
	if phase != &"placing" or not armed:
		return
	var uv: Vector2 = web.map_screen(pos)
	if _on_web(uv):
		cursor = uv.clamp(Vector2.ZERO, Vector2.ONE)

func _on_web(uv: Vector2) -> bool:
	return uv.is_finite() and uv.x >= -0.0001 and uv.x <= 1.0001 and uv.y >= -0.0001 and uv.y <= 1.0001

func _dip() -> void:
	if phase != &"placing" or _dip_time >= 0.0 or _waiting_to_return:
		return
	_dip_time = 0.0
	_landed = false
	_landing = cursor
	pip.dip(web.target(_landing))

func _update_dip(delta: float) -> void:
	if _dip_time >= 0.0:
		_dip_time += delta
		if not _landed and _dip_time >= TOUCH:
			_landed = true
			var was_full: bool = web.satisfied
			if web.place(_landing):
				sound.droplet(_landing, web.count)
				if web.satisfied and not was_full:
					_high_note = true
					_answer_at = since + 0.39
				elif web.count == 1 and not web.satisfied:
					_answer_at = since + 0.48
				elif since > _last_praise + 9.0 and web.count % 4 == 0:
					_answer_at = since + 0.48
		if _dip_time >= REFILL:
			_dip_time = -1.0
			if _waiting_to_return:
				_enter(&"return")
				return
	if _answer_at > 0.0 and since >= _answer_at:
		sound.play(&"answer", 1.07 if _high_note else 0.94, -17.0 if _high_note else -20.0)
		choices.say("Pip sings two bright notes." if _high_note else "Pip hums along.")
		_last_praise = since
		_high_note = false
		_answer_at = -1.0

func _act(what: StringName) -> void:
	if not armed or opening._is_paused():
		return
	match what:
		&"take":
			if phase == &"offer":
				_enter(&"take")
			elif phase == &"placing":
				_dip()
		&"back":
			if phase == &"offer":
				_enter(&"decline")
			elif phase == &"placing":
				if _dip_time >= 0.0:
					_waiting_to_return = true
				else:
					_enter(&"return")
		&"sound":
			choices.toggle_captions()
			_saved_cc = choices.captions

func _input(event: InputEvent) -> void:
	if not is_instance_valid(opening) or opening.phase not in [&"meeting", &"hollow"]:
		return
	if is_instance_valid(route):
		return
	# Godot can mirror a physical click as a synthetic touch. Only its original
	# event may start or complete a gesture.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var key := ""
	var pointer := false
	var point := Vector2.ZERO
	var down := false
	var canceled := false
	if event is InputEventKey:
		if event.echo:
			return
		key = _key_name(event.keycode if event.keycode != 0 else event.physical_keycode)
		down = event.pressed
		if down:
			_mode = &"keys"
	elif event is InputEventJoypadButton:
		down = event.pressed
		key = _pad_name(event.button_index)
		if down:
			_mode = &"pad"
	elif event is InputEventJoypadMotion:
		if event.axis == JOY_AXIS_LEFT_X:
			_stick.x = event.axis_value
		elif event.axis == JOY_AXIS_LEFT_Y:
			_stick.y = event.axis_value
		if _stick.length() > 0.22:
			_mode = &"pad"
		return
	elif event is InputEventScreenTouch:
		key = "finger-%d" % event.index
		down = event.pressed and not event.canceled
		canceled = event.canceled
		pointer = true
		point = event.position
		_mode = &"touch"
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		key = "mouse"
		down = event.pressed and not event.canceled
		canceled = event.canceled
		pointer = true
		point = event.position
		_mode = &"mouse"
	elif phase != &"idle" and event is InputEventMouseMotion:
		if event.relative.length_squared() > 0.1:
			_mode = &"mouse"
			choices.hover(event.position)
			_pointer(event.position)
		return
	elif phase != &"idle" and event is InputEventScreenDrag and _gesture == "finger-%d" % event.index:
		_pointer(event.position)
		return
	if key.is_empty():
		return
	var physical := key
	if event is InputEventKey:
		physical = "keyboard-%s" % (event.physical_keycode if event.physical_keycode != 0 else event.keycode)
	elif event is InputEventJoypadButton:
		physical = "pad-%s-%s" % [event.device, event.button_index]
	var already := _held.has(physical)
	if down:
		_held[physical] = key
	else:
		_held.erase(physical)
	if phase == &"idle":
		return
	get_viewport().set_input_as_handled()
	if not armed or opening._is_paused():
		if not down and key == _gesture:
			_gesture = ""
		return
	if pointer:
		var hit: StringName = choices.target_at(point)
		if hit == &"" and phase == &"placing" and _on_web(web.map_screen(point)):
			hit = &"web"
		if down and not already and _gesture.is_empty():
			_gesture = key
			_started_on = hit
			_pointer(point)
		elif not down and _gesture == key:
			_gesture = ""
			if not canceled and hit == _started_on:
				if hit == &"web":
					_pointer(point)
					_dip()
				else:
					_act(hit)
	elif down and not already:
		_act(StringName(key))

func _key_name(code: int) -> String:
	match code:
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_E: return "take"
		KEY_Q, KEY_BACKSPACE: return "back"
		KEY_C: return "sound"
		KEY_LEFT, KEY_A: return "left"
		KEY_RIGHT, KEY_D: return "right"
		KEY_UP, KEY_W: return "up"
		KEY_DOWN, KEY_S: return "down"
	return ""

func _pad_name(code: int) -> String:
	match code:
		JOY_BUTTON_A: return "take"
		JOY_BUTTON_B: return "back"
		JOY_BUTTON_DPAD_LEFT: return "left"
		JOY_BUTTON_DPAD_RIGHT: return "right"
		JOY_BUTTON_DPAD_UP: return "up"
		JOY_BUTTON_DPAD_DOWN: return "down"
		JOY_BUTTON_Y: return "sound"
	return ""

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_inputs()
		armed = false
		_quiet = 0.0

func _clear_inputs() -> void:
	_held.clear()
	_stick = Vector2.ZERO
	_move = Vector2.ZERO
	_gesture = ""
	_started_on = &""

func _leave_clearing() -> void:
	# The original spider keeps the actual beads. Looking back from the path
	# must show the web Chibi left, even if she returned the dipper early.
	var silk = web
	var sun = light
	var voice = sound
	web = null
	light = null
	sound = null
	_release_clearing()
	phase = &"route"
	route = TRAIL.new()
	route.name = "FollowPip"
	add_child(route)
	route.setup(self, silk, sun, voice, _garden, _workroom)
	_garden = null
	_workroom = null

func _release_clearing() -> void:
	phase = &"idle"
	armed = false
	since = 0.0
	_clear_inputs()
	if is_instance_valid(pip):
		pip.reset()
	if is_instance_valid(web):
		web.reset()
	if is_instance_valid(light):
		light.reset()
	for item in [web, pip, choices, sound, light]:
		if is_instance_valid(item):
			remove_child(item)
			item.queue_free()
	web = null
	pip = null
	choices = null
	sound = null
	light = null

func reset() -> void:
	if attending: attending.reset()
	if is_instance_valid(talk):
		talk.hush()
		remove_child(talk)
		talk.queue_free()
		talk = null
	if is_instance_valid(_workroom):
		_workroom.free()
		_workroom = null
	# The pending builder and all of its signal waits belong to this child.
	if is_instance_valid(_garden):
		_garden.free()
		_garden = null
	if is_instance_valid(route):
		route.reset()
		remove_child(route)
		route.queue_free()
		route = null
	_release_clearing()
	returned_with = 0
	took_dipper = false
