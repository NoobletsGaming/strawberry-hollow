extends "res://tests/sandboxed_test.gd"
## The clearing plays through on its own and the card requires a fresh press.

const OPENING := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var scene: Node = OPENING.instantiate()
	scene.set("automatic", false)
	root.add_child(scene)
	current_scene = scene
	var meeting = scene.get("meeting")
	var trail = scene.get("trail")
	scene.call("_disable_runner")
	scene.call("_change_phase", &"meeting")
	(scene.get("_overlay") as CanvasLayer).visible = false
	scene.call("set_player_position", trail.mini_point(185, 45, 0))
	(scene.get("runner") as Node3D).visible = true
	meeting.begin()
	_check(meeting.phase == &"meeting" and not meeting.finished, "Meeting begins without input")
	var props: Node3D = meeting.get("_props")
	_check(props.visible and (meeting.get("_pip") as Node3D).visible, "Pip and the clearing props are visible")
	var pip = meeting._pip_controls
	_check(is_equal_approx(pip.skeleton.global_basis.get_scale().y * 60.0, 1.230315 * 0.8),
		"Pip stands four fifths of playable Chibi's crown height")
	meeting.advance(4.8)
	var peek: Dictionary = pip.face_weights()
	_check(peek.get("Expr_Sad", 0.0) > 0.5 and peek.get("Look_Right", 0.0) > 0.5,
		"Pip notices Chibi with a worried look")
	_check_grip(meeting, "peeking")
	_check((scene.get("runner") as Node3D).global_position.distance_to(trail.mini_point(220, 55, 0)) < 0.01,
		"Chibi reaches the seated mark")
	var near: float = meeting._pip.position.x
	meeting.advance(4.08)
	var brave: float = meeting._pip.position.x
	_check(float(meeting._face._current.get("Sad",0)) > 0.90, "The suspended player still shows the authored sadness")
	meeting.advance(0.96)
	_check(brave < near and meeting._pip.position.x > brave, "Pip steps back when Chibi withdraws")
	meeting.advance(5.63)
	_check(pip.face_weights().get("Expr_Surprised", 0.0) > 0.9, "The beetle surprises Pip")
	_check(meeting._beetle.position.z > 0.42 and scene.sequence_camera.is_position_in_frustum(meeting._beetle.global_position),
		"The beetle lands on the camera side of the twig")
	meeting.advance(1.18)
	var laugh: Dictionary = pip.face_weights()
	_check(laugh.get("Expr_Happy", 0.0) > 0.9 and laugh.get("Blink_L", 0.0) > 0.9
		and laugh.get("Blink_R", 0.0) > 0.9 and not laugh.has("Expr_Sad"), "Pip laughs with eyes shut")
	_check_grip(meeting, "seated and laughing")
	_check(not meeting.finished and not (meeting.get("_card").get("_root") as Control).visible,
		"Card stays hidden through the laugh")
	meeting.advance(2.75)
	_check(meeting._beetle.rotation.x < 0.06 and meeting._legs.size() == 6, "The beetle rights itself")
	meeting.advance(1.95)
	_check(pip.face_weights().get("Expr_Happy",0.0) < 0.1 and meeting._expression == "happy",
		"Chibi starts the second laugh")
	meeting.advance(0.94)
	_check(pip.face_weights().get("Expr_Happy",0.0) > 0.9, "Pip answers Chibi")
	meeting.advance(3.75)
	_check(meeting._first_line.visible and not meeting._line.visible, "Opening thought returns on its own")
	meeting.advance(3.46)
	_check(pip.face_weights().get("Mouth_Smile", 0.0) > 0.8 and not pip.face_weights().has("Expr_Happy"),
		"Pip's laugh settles into a smile")
	var line: Label = meeting.get("_line")
	_check(line.visible and line.text == "...but we don't have to face it alone.", "Closing line is shown exactly")
	meeting.advance(meeting.BLACK - meeting.time)
	_check(meeting.phase == &"fade" and not meeting.finished, "The scene fades before the card")
	_check(is_equal_approx((meeting.get("_fade") as ColorRect).color.a, 1.0), "Story reaches black")
	# A held key must be released before the card accepts a press.
	var down := InputEventKey.new()
	down.keycode = KEY_SPACE
	down.physical_keycode = KEY_SPACE
	down.pressed = true
	root.push_input(down, true)
	var joy_down := InputEventJoypadButton.new()
	joy_down.button_index = JOY_BUTTON_A
	joy_down.pressed = true
	root.push_input(joy_down, true)
	meeting.advance(0.5)
	scene.call("_change_phase", &"card")
	var card = meeting.get("_card")
	for _i in 3:
		await process_frame
	_check(meeting.finished and meeting.phase == &"card", "Card follows the completed fade")
	_check(not card.armed, "Held input cannot arm the card")
	var up := InputEventKey.new()
	up.keycode = KEY_SPACE
	up.physical_keycode = KEY_SPACE
	up.pressed = false
	root.push_input(up, true)
	for _i in 4:
		await process_frame
	_check(not card.armed, "Held gamepad button also blocks the card")
	var joy_up := InputEventJoypadButton.new()
	joy_up.button_index = JOY_BUTTON_A
	joy_up.pressed = false
	root.push_input(joy_up, true)
	for _i in 4:
		await process_frame
	_check(card.armed, "Card arms after release")
	var activations: Array[int] = []
	for connection in card.atlas_requested.get_connections():
		card.atlas_requested.disconnect(connection.callable)
	card.atlas_requested.connect(func(): activations.append(1))
	var pos: Vector2 = (card.get("_atlas") as Button).get_global_rect().get_center()
	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.position = pos
	touch_down.pressed = true
	root.push_input(touch_down, true)
	_check(activations.is_empty(), "Touch waits for a deliberate release")
	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.position = pos
	touch_up.pressed = false
	root.push_input(touch_up, true)
	_check(activations.size() == 1, "A fresh raw touch returns to Atlas once")
	meeting.reset()
	_check(pip.face_weights().is_empty(), "Replay clears Pip's expression")
	_check(meeting.phase == &"idle" and not meeting.finished and not (card.get("_root") as Control).visible,
		"Replay clears the card and meeting")
	_check(not props.visible, "Replay hides the meeting performers")
	meeting.begin()
	meeting.advance(1.0)
	_check(meeting.phase == &"meeting" and not meeting.finished, "Meeting can replay")
	scene.queue_free()
	for _i in 3:
		await process_frame
	print("ACT_I_MEETING ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

func _check_grip(meeting: Node, beat: String) -> void:
	var grip: Vector3 = meeting._dipper.to_global(meeting.DIPPER_HOLD)
	_check(grip.distance_to(meeting._pip_controls.palm_world("_l")) < 0.001,
		"Pip holds the shaft in her posed palm while " + beat)
