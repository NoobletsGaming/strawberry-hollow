extends "res://tests/sandboxed_test.gd"
## Real meeting trigger and input events in a disposable adventure. The staged
## start at the bank deliberately leaves the earlier ride to test_act_i_walk.

const OPENING := preload("res://levels/act_i/opening.tscn")
var failures := 0
var scene
var story

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, why: String) -> void:
	if ok:
		print("PASS: ", why)
	else:
		failures += 1
		push_error("FAIL: " + why)

func _key(code: Key, down: bool, repeat := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = repeat
	root.push_input(event, true)

func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)

func _pad(button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	root.push_input(event, true)

func _touch(point: Vector2, down: bool, cancel := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 3
	event.position = point
	event.pressed = down
	event.canceled = cancel
	root.push_input(event, true)

func _mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = down
	root.push_input(event, true)

func _bank_to_meeting() -> void:
	scene._on_ride_finished()
	scene._start_bank()
	scene.advance(12.1)
	_check(scene.phase == &"small", "Recovery returns walking control")
	scene.set_player_position(scene.trail.mini_point(190, 45, 0))
	scene.advance(0.05)
	_check(scene.phase == &"meeting", "Walking into the clearing starts the original encounter")
	scene.advance(scene.meeting.END - 5.0)
	_check(scene.meeting._line.visible and scene.meeting._line.text == "...but we don't have to face it alone.",
		"The exact closing line still precedes the invitation")
	_check(story.phase == &"idle", "There is no request during the smile")

func _new_offer() -> void:
	scene.replay()
	_check(story.phase == &"idle" and story.web == null and scene.meeting.phase == &"idle",
		"Replay removes the previous interaction")
	_bank_to_meeting()
	scene.advance(5.0 + story.TEND + 0.4)
	_check(story.phase == &"offer" and story.armed, "Pip can offer again on a fresh playthrough")

func _run() -> void:
	scene = OPENING.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	story = scene.hollow
	_bank_to_meeting()
	_key(KEY_E, true)
	_pad(JOY_BUTTON_A, true)
	scene.advance(5.1)
	_check(story.phase == &"tending" and not scene.meeting._card._root.visible,
		"Continuation replaces only the development card")
	scene.advance(4.98)
	_check(story.talk.visible and story.talk._speaker == "Pip", "Pip remembers to introduce herself")
	scene.advance(2.65)
	_check(story.talk.visible and story.talk._speaker == "Chibi", "Chibi has room to answer before the choice")
	scene.advance(story.TEND - 7.33)
	_check(story.phase == &"offer" and not story.armed, "Held input never volunteers Chibi")
	var palm: Vector3 = scene.meeting._pip_controls.palm_world("_l")
	var lug: Vector3 = scene.meeting._dipper.to_global(story.pip.LUG)
	_check(palm.distance_to(lug) < 0.001, "Pip presents the dipper by the lug in her left palm")
	_check(scene.meeting._pip_controls.face_weights().get("Expr_Happy", 0.0) > 0.5,
		"Pip welcomes Chibi with her own smile")
	_key(KEY_E, false)
	scene.advance(0.3)
	_check(not story.armed, "The gamepad must also be released")
	_pad(JOY_BUTTON_A, false)
	scene.advance(0.4)
	_check(story.armed and scene.sequence_camera.current and is_zero_approx(scene.meeting._fade.color.a),
		"Fresh input is welcome after the fade")
	await process_frame
	var offer: Vector2 = story.choices._take.get_global_rect().get_center()
	_touch(offer, true)
	_touch(offer, false, true)
	_check(story.phase == &"offer", "Canceled touch cannot accept")
	_tap(KEY_Q)
	_check(story.phase == &"decline" and not story.took_dipper, "Decline with no obligation")
	scene.advance(2.3)
	_check(story.web == null and story.returned_with == 0, "Declining leaves Chibi free to continue")
	_new_offer()
	_pad(JOY_BUTTON_A, true)
	scene.advance(1.7)
	_check(story.phase == &"placing" and not story.armed and story.web.count == 0,
		"Holding accept cannot spend a drop")
	_pad(JOY_BUTTON_A, false)
	scene.advance(0.3)
	_pad(JOY_BUTTON_A, true)
	_pad(JOY_BUTTON_A, false)
	scene.advance(0.1)
	_pad(JOY_BUTTON_B, true)
	_pad(JOY_BUTTON_B, false)
	scene.advance(0.7)
	_check(story.phase == &"return" and story.returned_with == 1, "Early handback honours one drop in flight")
	scene.advance(2.3)
	_check(story.web == null and story.took_dipper, "Returning early also reaches the next beat")
	_new_offer()
	_touch(offer, true)
	_touch(offer, false)
	scene.advance(1.58)
	_check(story.phase == &"placing" and story.web.count == 0, "Raw touch enters an empty web")
	var before: Vector2 = story.cursor
	_key(KEY_RIGHT, true)
	scene.advance(0.4)
	_key(KEY_RIGHT, false)
	_check(story.cursor.x > before.x, "Keyboard moves along the web")
	_key(KEY_ENTER, true, true)
	scene.advance(0.5)
	_check(story.web.count == 0, "Key repeat cannot pour")
	_touch(Vector2(18, 30), true)
	_touch(Vector2(18, 30), false)
	_check(story.web.count == 0, "A tap outside the web cannot place a bead")
	var uv := Vector2(0.22, 0.74)
	var pixel: Vector2 = scene.sequence_camera.unproject_position(story.web.target(uv))
	_check(story.web.map_screen(pixel).distance_to(uv) < 0.003, "Camera ray and placement agree")
	_touch(pixel, true)
	_touch(pixel, false)
	scene.advance(0.21)
	var bead = story.web._held
	_check(bead != null and bead.mesh.visible and bead.mesh.position.y < bead.landing.y
		and is_equal_approx(story.web._pulse_time, bead.impact), "The water and silk yield at contact")
	scene.advance(0.85)
	var spider = story.web._spider
	_check(spider._rig != null and spider._paws.size() == 2 and spider._front.min() >= 0,
		"Use the authored rig and both front paws")
	for paw in spider._paws:
		_check(paw.global_position.distance_to(bead.mesh.global_position) <= 0.05,
			"The adjusting paw stays on the bead")
	_check(story.web.count == 1 and story.cursor.distance_to(uv) < 0.003, "Place anywhere on the silk")
	var second := Vector2(0.75, 0.18)
	pixel = scene.sequence_camera.unproject_position(story.web.target(second))
	_mouse(pixel, true)
	_mouse(pixel, false)
	scene.advance(0.6)
	_check(story.web.count == 2 and not story.web.satisfied, "Click counts once before the spider has enough")
	_tap(KEY_SPACE)
	scene.advance(0.6)
	_check(story.web.count == 3 and story.web.satisfied and story.phase == &"placing",
		"Enough water is a cue to the player, never a forced ending")
	_tap(KEY_E)
	scene.advance(1.8)
	_check(story.web.count == 4 and story.web.satisfied, "Chibi may linger and pour again")
	_tap(KEY_C)
	_check(story.choices.captions, "Optional sound captions can be enabled")
	var back: Vector2 = story.choices._back.get_global_rect().get_center()
	_touch(back, true)
	_touch(back, false)
	_check(story.phase == &"return" and story.returned_with == 4, "Return the dipper by touch")
	scene.advance(2.45)
	_check(story.web == null and not scene.phase == &"meeting", "Real handoff leaves the original encounter")
	scene.replay()
	scene.continue_story = false
	_bank_to_meeting()
	scene.advance(5.2)
	_check(scene.phase == &"card" and scene.meeting._card._root.visible and story.phase == &"idle",
		"Original demo and replay stay available")
	scene.queue_free()
	for i in 4:
		await process_frame
	print("HOLLOW_DIPPER ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
