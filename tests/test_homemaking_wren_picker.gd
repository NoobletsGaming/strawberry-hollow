extends "res://tests/sandboxed_test.gd"
## Exercise the selector without a renderer, timers, real input or garden saves.
const PICKER := preload("res://features/hollow/homemaking/wren_picker.gd")

var failures := 0
var gate := true
var changes: Array[String] = []
var picker := PICKER.new()


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)


func _key(key: Key, pressed: bool, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	event.echo = echo
	return event


func _pad(button: JoyButton, pressed: bool, device := 2) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	event.device = device
	return event


func _touch(point: Vector2, pressed: bool, canceled := false, index := 3) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	return event


func _drag(point: Vector2, index := 3) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	return event


func _mouse(point: Vector2, pressed: bool, device := 0) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.pressed = pressed
	event.device = device
	return event


func _at(local: Vector2) -> Vector2:
	return picker._paper.get_global_transform() * local


func _run() -> void:
	picker.can_interact = func() -> bool: return gate
	picker.choice_changed.connect(func(perch: String): changes.append(perch))
	root.add_child(picker)
	var previous := _at(PICKER.PREVIOUS.get_center())
	var next := _at(PICKER.NEXT.get_center())
	_check(not picker.visible and not picker._route(_key(KEY_A, true)), "An inactive picker does not claim input")
	picker.begin("")
	_check(picker.visible and picker.selected == "left" and picker._choices.size() == 2 \
		and changes.is_empty(), "An unmade wren starts on the flower side without a change event")
	_check(not picker._route(_key(KEY_A, true, true)) or picker.selected == "left",
		"An echo held before entry cannot select a perch")
	picker._route(_key(KEY_A, false))
	picker._route(_key(KEY_D, true))
	_check(picker.selected == "right" and changes == ["right"], "D advances to the window side")
	picker._route(_key(KEY_D, true))
	picker._route(_key(KEY_D, true, true))
	_check(changes == ["right"], "Repeated key presses and echoes do not advance")
	picker._route(_key(KEY_D, false))
	picker._route(_key(KEY_LEFT, true))
	picker._route(_key(KEY_LEFT, false))
	_check(picker.selected == "left" and changes == ["right", "left"], "Arrow keys wrap through available sides")
	_check(not picker._route(_key(KEY_E, true)) and not picker._route(_key(KEY_Q, true)),
		"Confirm and cancel remain with the existing card")
	_check(not picker._route(_pad(JOY_BUTTON_X, true)) and not picker._route(_pad(JOY_BUTTON_B, true)),
		"Pad confirmation and cancel remain with the existing card")

	# A key held through close and reopen cannot select the next preview.
	picker._route(_key(KEY_D, true))
	picker.finish()
	picker.begin("right")
	var count := changes.size()
	picker._route(_key(KEY_D, true))
	_check(picker.selected == "right" and changes.size() == count and picker._choices.size() == 3,
		"Reopening retains the saved side and ignores the held key")
	picker._route(_key(KEY_D, false))
	picker._route(_pad(JOY_BUTTON_RIGHT_SHOULDER, true))
	picker._route(_pad(JOY_BUTTON_RIGHT_SHOULDER, true))
	_check(picker.selected == "packed" and changes.size() == count + 1, "A shoulder selects Put away once")
	picker._route(_pad(JOY_BUTTON_RIGHT_SHOULDER, false))
	picker._route(_pad(JOY_BUTTON_DPAD_RIGHT, true))
	picker._route(_pad(JOY_BUTTON_DPAD_RIGHT, false))
	_check(picker.selected == "left", "D-pad wraps from Put away to the flower side")
	picker._route(_pad(JOY_BUTTON_LEFT_SHOULDER, true))
	picker._route(_pad(JOY_BUTTON_LEFT_SHOULDER, false))
	_check(picker.selected == "packed", "Previous shoulder wraps in the other direction")
	picker.begin("packed")
	_check(picker.selected == "packed", "A packed wren opens on its saved choice")

	count = changes.size()
	picker._route(_touch(next, true))
	picker._route(_touch(next, false, true))
	_check(changes.size() == count and picker._capture.is_empty(), "A canceled touch releases capture without selecting")
	picker._route(_touch(next, true))
	picker._route(_drag(next + Vector2(60, 0)))
	picker._route(_drag(next))
	picker._route(_touch(next, false))
	_check(changes.size() == count, "Dragging away and back cannot turn a page")
	picker._route(_touch(next, true))
	picker._route(_touch(previous, false))
	_check(changes.size() == count, "A release on the other button is discarded")
	picker._route(_touch(next, true))
	picker._route(_touch(next, true))
	picker._route(_touch(next, false))
	picker._route(_touch(next, false))
	_check(picker.selected == "left" and changes.size() == count + 1, "One clean touch makes exactly one change")
	count = changes.size()
	picker._route(_mouse(next, true, InputEvent.DEVICE_ID_EMULATION))
	picker._route(_mouse(next, false, InputEvent.DEVICE_ID_EMULATION))
	_check(changes.size() == count, "Emulated mouse events cannot duplicate a touch")
	picker._route(_mouse(previous, true))
	picker._route(_mouse(previous, false))
	_check(picker.selected == "packed" and changes.size() == count + 1, "A real mouse click selects the previous perch")

	count = changes.size()
	picker._route(_touch(next, true))
	gate = false
	picker._process(0.0)
	_check(not picker.visible and not picker._route(_key(KEY_D, true)),
		"The picker yields both the screen and input to a blocking book or pause")
	gate = true
	picker._process(0.0)
	_check(picker.visible and picker.selected == "packed", "Return to the same draft when the pause is over")
	picker._route(_touch(next, false))
	picker._route(_key(KEY_D, true))
	picker._route(_key(KEY_D, false))
	_check(changes.size() == count, "A press held across a modal cannot select after it closes")
	picker._route(_touch(next, true))
	picker.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	picker._route(_touch(next, false))
	_check(changes.size() == count and picker._capture.is_empty(), "Focus loss releases capture without selecting")
	picker._route(_touch(next, true))
	picker.finish()
	picker.begin("left")
	picker._route(_touch(next, false))
	_check(changes.size() == count and picker.selected == "left", "A touch held across previews cannot select")
	picker.step(0.0)
	_check(changes.size() == count, "A zero step is a no-op")
	picker.finish()
	picker.step(1.0)
	_check(changes.size() == count and not picker.visible and not picker.is_processing(),
		"A finished picker cannot select and has no idle frame loop")
	picker.queue_free()
	print("HOMEMAKING_WREN_PICKER ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
