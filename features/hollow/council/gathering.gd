extends Node3D
## The elders' little workroom sits at the end of the walk. No test for a
## favour appears here. Pip knows the same child whether she poured or watched.

const CAST := preload("res://features/hollow/council/company.gd")
const ACTING := preload("res://features/hollow/council/acting.gd")
const LIGHTS := preload("res://features/hollow/council/at_the_roots.gd")
const WORDS := preload("res://features/hollow/council/voices.gd")
const RIBBON := preload("res://features/hollow/council/replies.gd")
const BEATS := [&"arrival", &"measure", &"loss", &"rule", &"know", &"ask", &"stand",
	&"appeal", &"wish", &"huddle", &"try", &"errand", &"offer"]
const DURATIONS := [2.60, 3.70, 4.20, 3.65, 1.50, 2.20, 3.90, 3.50, 3.00, 4.00, 4.20, 4.00]
const REACH := 2.45
const RELEASE := 0.22

signal accepted
var route: Node
var opening: Node
var company
var acting
var light
var voice
var reply
var beat: StringName = &"watch"
var elapsed := 0.0
var armed := false
var near_builder := false
var joined := false
var deferred := false
var stood_beside := false
var heard_elders := false
var _index := -1
var _quiet := 0.0
var _owns_controls := false
var _held := {}
var _gesture := ""
var _target := &""
var _mode := &"keys"
var _actor_hud: Node
var _hud_visible := false

func setup(journey: Node, prepared: CAST = null) -> void:
	route = journey
	opening = journey.opening
	_mode = route.story._mode
	_actor_hud = opening.adaptive_actor.hud
	if is_instance_valid(prepared):
		company = prepared
		company.reparent(self, false)
	else:
		company = CAST.new()
		company.name = "Workroom"
		add_child(company)
	company.setup(route)
	company.show()
	acting = ACTING.new()
	acting.name = "BesideHer"
	add_child(acting)
	acting.setup(route, company)
	light = LIGHTS.new()
	light.name = "BetweenTheRoots"
	add_child(light)
	light.setup(self)
	voice = WORDS.new()
	add_child(voice)
	reply = RIBBON.new()
	add_child(reply)
	reply.setup(self)

func begin() -> void:
	if beat != &"watch":
		return
	_owns_controls = true
	route.traversal.retry_enabled = false
	# Suppress intent but let the shared motor brake, breathe and keep its feet.
	_actor_hud.chibi_input.set_gameplay_input_suppressed(true)
	var panel := _actor_hud.get_node_or_null("HUDRoot") as CanvasItem
	_hud_visible = panel != null and panel.visible
	if panel:
		panel.hide()
	acting.begin()
	light.begin()
	_set_beat(0)

func _set_beat(index: int) -> void:
	_index = index
	beat = BEATS[index]
	elapsed = 0.0
	if beat == &"stand":
		stood_beside = true
	elif beat == &"try":
		heard_elders = true
	_disarm()
	voice.start(beat)
	reply.set_line(beat, route.story.returned_with)

func advance(delta: float) -> void:
	if beat == &"idle" or delta <= 0.0 or opening._is_paused():
		return
	elapsed += delta
	if beat == &"watch":
		if route.traversal.distance_along > 6.0:
			company.advance(delta, beat, elapsed)
		return
	if _owns_controls and _index < DURATIONS.size() and elapsed >= float(DURATIONS[_index]) - 0.00001:
		var carry := maxf(0.0, elapsed - float(DURATIONS[_index]))
		_set_beat(_index + 1)
		elapsed = carry
	company.advance(delta, beat, elapsed)
	acting.advance(delta, beat, elapsed)
	light.advance(delta, beat, elapsed)
	voice.advance(beat, elapsed)
	var eligible := beat == &"offer"
	if eligible and DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	near_builder = false
	if beat == &"wait":
		var gap: Vector3 = opening.runner.global_position - company.builder.global_position
		near_builder = Vector2(gap.x, gap.z).length() <= REACH and absf(gap.y) < 0.96
		eligible = near_builder and route.traversal.grounded
	if not eligible:
		_disarm()
	elif not armed:
		_quiet = _quiet + delta if _held.is_empty() else 0.0
		armed = _quiet >= RELEASE
	reply.update_reply(beat, elapsed, _mode, armed, near_builder)

func _disarm() -> void:
	armed = false
	_quiet = 0.0
	_gesture = ""
	_target = &""

func _release_player() -> void:
	if not _owns_controls:
		return
	_owns_controls = false
	route.traversal.open_porch()
	route.traversal.retry_enabled = true
	_actor_hud.chibi_input.set_gameplay_input_suppressed(false)
	var panel := _actor_hud.get_node_or_null("HUDRoot") as CanvasItem
	if panel:
		panel.visible = _hud_visible
	opening.adaptive_actor.player.refresh_camera_target()
	opening.gameplay_camera.make_current()

func restore_workroom(waited: bool) -> void:
	beat = &"follow"
	joined = true
	deferred = waited
	stood_beside = true
	heard_elders = true
	elapsed = 8.0
	acting.begin()
	company.builder_away = true
	reply.set_line(beat, route.story.returned_with)
	reply.update_reply(beat, elapsed, _mode, false, false)

func _choose(action: StringName) -> void:
	if not armed or joined or opening._is_paused():
		return
	if beat == &"offer" and action == &"later":
		deferred = true
		beat = &"wait"
		route.voice.play(&"answer", 0.82, -24.0)
	elif action == &"join" and (beat == &"offer" or (beat == &"wait" and near_builder)):
		joined = true
		beat = &"follow"
		route.sounds.cue(&"leaf", 1.17)
	else:
		return
	_disarm()
	_release_player()
	elapsed = 0.0
	voice.start(beat)
	reply.set_line(beat, route.story.returned_with)
	reply.update_reply(beat, elapsed, _mode, armed, false)
	if joined:
		accepted.emit()

func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION or beat in [&"idle", &"follow"]:
		return
	if not is_instance_valid(opening) or opening.phase != &"hollow":
		return
	var action := &""
	var down := false
	var pointer := false
	var identity := ""
	var point := Vector2.ZERO
	var canceled := false
	if event is InputEventKey:
		if event.echo:
			return
		var code: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if code in [KEY_ENTER, KEY_KP_ENTER, KEY_E]:
			action = &"join"
		elif code in [KEY_Q, KEY_BACKSPACE]:
			action = &"later"
		else:
			return
		identity = "key-%s" % code
		down = event.pressed
		if down:
			_mode = &"keys"
	elif event is InputEventJoypadButton:
		if beat == &"wait" and event.button_index == JOY_BUTTON_A:
			# Once we can walk, A is jump again. Keep X for a deliberate answer.
			action = &""
		elif event.button_index in [JOY_BUTTON_A, JOY_BUTTON_X]:
			action = &"join"
		elif event.button_index == JOY_BUTTON_B:
			action = &"later"
		else:
			return
		identity = "button-%s-%s" % [event.device, event.button_index]
		down = event.pressed
		if down:
			_mode = &"pad"
	elif event is InputEventMouseMotion:
		if event.relative.length_squared() > 0.1 and (beat == &"offer" or beat == &"wait"):
			_mode = &"mouse"
		return
	elif event is InputEventScreenTouch:
		pointer = true
		point = event.position
		down = event.pressed and not event.canceled
		canceled = event.canceled
		identity = "finger-%s" % event.index
		_mode = &"touch"
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		down = event.pressed and not event.canceled
		canceled = event.canceled
		point = event.position
		pointer = true
		identity = "mouse"
		_mode = &"mouse"
	else:
		return
	var already := _held.has(identity)
	if down:
		_held[identity] = true
	else:
		_held.erase(identity)
	if opening._is_paused() or not is_instance_valid(reply):
		return
	if pointer:
		action = reply.hit(point)
	var asking := beat == &"offer"
	var returning := beat == &"wait" and near_builder and action == &"join"
	var release := not down and _gesture == identity
	if not (asking or returning or release or (_owns_controls and not pointer)):
		return
	if pointer and action == &"" and not release:
		return
	get_viewport().set_input_as_handled()
	if not armed:
		return
	if pointer:
		if down and not already and _gesture.is_empty():
			_gesture = identity
			_target = action
		elif release:
			_gesture = ""
			if not canceled and action == _target:
				_choose(action)
	elif down and not already:
		_choose(action)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_held.clear()
		_disarm()

func reset() -> void:
	_release_player()
	acting.reset()
	company.reset()
	light.reset()
	reply.hide()
	beat = &"idle"
	_held.clear()
	_disarm()
