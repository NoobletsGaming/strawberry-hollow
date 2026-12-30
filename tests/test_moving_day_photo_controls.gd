extends "res://tests/sandboxed_test.gd"
## Exercise the picture sheet with keyboard, mouse, touch and a controller.

const OPENING := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)

func _pad(button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = down
	root.push_input(event, true)

func _tap(control: Control) -> void:
	var point := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = point
		event.pressed = down
		root.push_input(event, true)

func _click(control: Control) -> void:
	var point := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event, true)

func _run() -> void:
	var opening: Node = OPENING.instantiate()
	opening.set("automatic", false)
	root.add_child(opening)
	opening._on_ride_finished()
	opening.advance(7.1)
	opening.set_player_position(Vector3(5, 0.17, 8))
	await process_frame
	for _i in 3:
		_key(KEY_E, true)
		_key(KEY_E, false)
		opening.advance(0.9)
	_check(opening.photo_ready and opening.phase == &"wait", "Keyboard requests invite the family")
	opening.set_player_position(Vector3(0.5, -0.45, 3.5))
	var before: Transform3D = opening.runner.global_transform
	var face := opening.runner.get_node("HeroFace") as Node
	var blink_before := bool(face.get("automatic_blink"))
	await process_frame
	_tap(opening._request)
	await process_frame
	var choices = opening.photo_choices
	_check(choices.previewing(), "A touch opens the pose sheet")
	choices._render_preview()
	var rig: Skeleton3D = opening.player_skeleton()
	var ring := rig.find_bone("hand_r_ring_01")
	var relaxed := rig.get_bone_pose_rotation(ring) if ring >= 0 else Quaternion.IDENTITY
	_tap(choices._pose_buttons[1])
	_check(opening.photo_pose == &"bunny", "A touch previews bunny ears")
	choices._render_preview()
	_check(ring >= 0 and not rig.get_bone_pose_rotation(ring).is_equal_approx(relaxed),
		"The bunny pose curls the ring finger")
	_tap(choices._cancel)
	_check(not choices.previewing() and opening.runner.global_transform.is_equal_approx(before),
		"Touch cancel returns to the same place")
	_check(not face.get("_controls").has("BlinkR"), "Cancel releases the photo expression")
	_check(bool(face.get("automatic_blink")) == blink_before, "Cancel restores normal blinking")
	await process_frame
	_click(opening._request)
	await process_frame
	_check(choices.previewing(), "A mouse click reopens the pose sheet")
	_click(choices._pose_buttons[0])
	_check(opening.photo_pose == &"smile", "A mouse click selects the natural smile")
	_key(KEY_3, true)
	_key(KEY_3, false)
	_check(opening.photo_pose == &"silly", "Number keys preview a pose")
	await process_frame
	_check(float(face.get("_controls").get("BlinkR", 0.0)) > 0.8,
		"The silly preview changes the face as well as the hands")
	_check(not bool(face.get("automatic_blink")), "The photo holds the chosen eye expression")
	# A remapped accept button must work without the old button still joining.
	var accept_events := InputMap.action_get_events("ui_accept")
	InputMap.action_erase_events("ui_accept")
	var remapped := InputEventJoypadButton.new()
	remapped.button_index = JOY_BUTTON_X
	InputMap.action_add_event("ui_accept", remapped)
	choices._pose_buttons[1].grab_focus()
	_pad(JOY_BUTTON_A, true)
	_pad(JOY_BUTTON_A, false)
	_check(opening.photo_pose == &"silly" and choices.previewing(),
		"The old accept button does nothing after remapping")
	_pad(JOY_BUTTON_X, true)
	_pad(JOY_BUTTON_X, false)
	_check(opening.photo_pose == &"bunny", "The remapped accept button selects the focused pose")
	InputMap.action_erase_events("ui_accept")
	for binding: InputEvent in accept_events:
		InputMap.action_add_event("ui_accept", binding)
	var default_pad := InputEventJoypadButton.new()
	default_pad.button_index = JOY_BUTTON_A
	default_pad.pressed = true
	var binding_names := PackedStringArray()
	for binding: InputEvent in InputMap.action_get_events("ui_accept"):
		binding_names.append(binding.as_text())
	print("PHOTO ACCEPT restored ", binding_names, " matches A=", default_pad.is_action_pressed("ui_accept"))
	choices._pose_buttons[2].grab_focus()
	_key(KEY_3, true)
	_key(KEY_3, false)
	_pad(JOY_BUTTON_DPAD_DOWN, true)
	_pad(JOY_BUTTON_DPAD_DOWN, false)
	_check(root.gui_get_focus_owner() == choices._join, "The controller can focus Join")
	_pad(JOY_BUTTON_A, true)
	_pad(JOY_BUTTON_A, false)
	_check(opening.phase == &"photo", "The controller joins the actual photograph")
	opening.advance(3.1)
	_check(opening.shutter_count == 1 and opening.photo_pose == &"silly",
		"The selected pose reaches the shutter once")
	_check(float(face.get("_controls").get("BlinkR", 0.0)) > 0.8,
		"The shutter retains the preview expression")
	opening.queue_free()
	await process_frame
	print("MOVING_DAY_PHOTO_CONTROLS ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
