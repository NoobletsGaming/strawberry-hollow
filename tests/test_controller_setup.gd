extends "res://tests/sandboxed_test.gd"
## Setting up a controller from Options: what is asked, refused, saved and
## restored, and how on-screen button names follow it. Simulated events enter
## Godot after its controller mapping, so the mapping itself needs real hardware.

const ControllerSetup := preload("res://settings/controller_setup.gd")
const SetupDialog := preload("res://ui/menu/options/controller_setup_dialog.gd")
const OPTIONS := preload("res://ui/menu/options/options.tscn")
const PAD := "test-pad"
const SWAPPED := {
	"lefty": "a1", "leftx": "a0", "righty": "a3", "rightx": "a2",
	"a": "b1", "b": "b0", "x": "b3", "y": "b2", "leftstick": "b7", "righttrigger": "+a5",
	"dpup": "b11", "dpdown": "b12", "dpleft": "b13", "dpright": "b14", "start": "b6", "back": "b4",
	"leftshoulder": "b9", "rightshoulder": "b10", "lefttrigger": "+a4", "rightstick": "b8",
}

var _failures := 0
var _settings: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_settings = root.get_node("GameSettings")
	_settings.controller_ids_override = {0: PAD} as Dictionary[int, String]
	_check_rules()
	await _check_title_options()
	await _check_journal()
	_check_damaged_record()
	print("CONTROLLER SETUP: %d failures" % _failures)
	quit(1 if _failures else 0)


func _check_rules() -> void:
	_check(ControllerSetup.clean(SWAPPED) == SWAPPED, "A complete setup is kept as it is")
	_check(ControllerSetup.clean(_with("b", "b1")).is_empty(), "One button cannot do two jobs")
	_check(ControllerSetup.clean(_with("lefty", "a0~")).is_empty(), "One stick axis cannot do two jobs, even reversed")
	for output in ControllerSetup.REQUIRED:
		_check(ControllerSetup.clean(_with(output, null)).is_empty(), "A setup without %s is refused" % output)
	for wrong: Variant in ["b-1", "b999", "a1", "+b1", "", 4, "b1,a:b2"]:
		_check(ControllerSetup.clean(_with("a", wrong)).is_empty(), "%s is not a button" % str(wrong))
	var mapping := ControllerSetup.to_mapping("id", "Pad, blue", SWAPPED)
	_check(mapping.begins_with("id,Pad  blue,") and mapping.contains(",a:b1,") and mapping.contains(",b:b0,")
		and mapping.contains(",righttrigger:+a5,") and mapping.contains(",dpup:b11,dpup:h0.1,"),
		"The mapping line names every control: %s" % mapping)
	var skipped := {"a": "b1", "b": "b2", "start": "b6"}
	var complete := ControllerSetup.complete(skipped)
	_check(complete.get("y") == "b3" and not complete.has("x"),
		"A skipped control keeps its button only when nothing else took it")
	_check(ControllerSetup.relabel("Space  ·  Gamepad South", {}) == "Space  ·  Gamepad South", "Names stay without a setup")
	_check(ControllerSetup.relabel("South to pick up  ·  West to copy", SWAPPED) == "East to pick up  ·  North to copy",
		"Names follow the setup and swap cleanly")
	_check(ControllerSetup.relabel("Gamepad West", skipped) == "Not set", "A control without a button says so")
	_check(ControllerSetup.relabel("M  ·  D-pad Up", _with("dpup", "+a4")) == "M  ·  Left Trigger", "Triggers have names")


func _check_title_options() -> void:
	var page := OPTIONS.instantiate()
	page.settings = _settings
	root.add_child(page)
	await process_frame
	var opener := page.find_child("SetUpControllerButton", true, false) as Button
	(page.find_child("ControlsSectionButton", true, false) as Button).pressed.emit()
	await process_frame
	opener.pressed.emit()
	await _settle()
	var dialog := page.find_child("ControllerSetup", true, false) as SetupDialog
	_check(dialog.visible and _focused("StartSetupButton"), "The setup opens ready to start")
	_check(not _button(dialog, "StandardButtonsButton").visible, "Standard buttons are offered only after a setup")

	# Cancelling part-way saves nothing.
	_button(dialog, "StartSetupButton").pressed.emit()
	await _axis(JOY_AXIS_LEFT_Y, -1.0)
	_check(_step(dialog) == 1, "Pushing the stick answers the first step")
	await _press(JOY_BUTTON_A)
	_check(_step(dialog) == 1, "A button does not answer a stick step")
	_action(&"ui_cancel")
	await _settle()
	_check(not dialog.visible and _settings.get_controller_setup(PAD).is_empty() and opener.has_focus(),
		"Back cancels the setup, saves nothing and returns to its button")

	# The whole setup, using only the controller.
	opener.pressed.emit()
	await _settle()
	_button(dialog, "StartSetupButton").pressed.emit()
	await _answer_sticks()
	_check(_button(dialog, "SkipStepButton").disabled, "Jump cannot be skipped")
	await _press(JOY_BUTTON_B)
	_check(_step(dialog) == 5 and dialog.visible, "The first button press sets Jump and does not close the menu")
	await _press(JOY_BUTTON_B)
	_check(_step(dialog) == 5 and _note(dialog).contains("already used for Jump"), "A used button is refused: %s" % _note(dialog))
	_send_button(JOY_BUTTON_X, true)
	_check(_step(dialog) == 6, "Another button sets Slide / Roll")
	_send_button(JOY_BUTTON_Y, true)
	_check(_step(dialog) == 6 and _note(dialog).contains("Let go"), "Two buttons at once are not guessed at")
	_send_button(JOY_BUTTON_X, false)
	_send_button(JOY_BUTTON_Y, false)
	_button(dialog, "PreviousStepButton").pressed.emit()
	for button: JoyButton in [JOY_BUTTON_A, JOY_BUTTON_Y, JOY_BUTTON_X, JOY_BUTTON_LEFT_STICK]:
		await _press(button)
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	_check(_step(dialog) == 9 and _note(dialog).contains("moved a stick"), "A stick does not answer a button step")
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	for button: JoyButton in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT,
			JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		await _press(button)
	_check(_step(dialog) == 18, "Every button so far was accepted")
	_send_button(JOY_BUTTON_B, true)
	await create_timer(SetupDialog.HOLD_SECONDS + 0.2).timeout
	_send_button(JOY_BUTTON_B, false)
	_check(_step(dialog) == 19, "Holding a used button skips the step")
	await _press(JOY_BUTTON_RIGHT_STICK)
	await _settle()
	_check(_button(dialog, "SaveSetupButton").is_visible_in_tree(), "The last step leads to the check page")
	_check(_settings.get_controller_setup(PAD).is_empty(), "Nothing is saved before the player confirms")
	_send_button(JOY_BUTTON_A, true)
	var jump: SetupDialog.ControlLight = dialog.get("_lights")["a"]
	_check(not jump.pressed.is_empty() and dialog.visible, "Pressing Jump lights it up")
	_send_button(JOY_BUTTON_A, false)
	_check(jump.pressed.is_empty() and jump.tried, "Jump is ticked once tried")
	await _press(JOY_BUTTON_START)
	_check(dialog.visible, "A short press of Pause does not save")
	_send_button(JOY_BUTTON_START, true)
	await create_timer(SetupDialog.HOLD_SECONDS + 0.2).timeout
	_send_button(JOY_BUTTON_START, false)
	await _settle()
	var expected := SWAPPED.duplicate()
	expected.erase("lefttrigger")
	_check(not dialog.visible and _settings.get_controller_setup(PAD) == expected and opener.has_focus(),
		"Holding Pause saves the setup: %s" % _settings.get_controller_setup(PAD))

	# It outlives the session and shows in the controls card.
	_settings.settings_path_override = _settings.settings_path_override
	_check(_settings.get_controller_setup(PAD) == expected, "The setup loads again from the saved file")
	_check(_settings.get_controller_setup("another-pad").is_empty(), "Other controllers keep the standard buttons")
	(page.find_child("ViewControlsButton", true, false) as Button).pressed.emit()
	await _settle()
	var card := page.find_child("ControlsGuide", true, false)
	_check(_has_text(card, "Space  ·  Gamepad East") and _has_text(card, "I  ·  Gamepad West"),
		"View Controls names the player's own buttons")
	_action(&"ui_cancel")
	var hint := HudInputHint.new()
	root.add_child(hint)
	hint.use(HudInputHint.Mode.CONTROLLER)
	_check(hint.mapped_caption("Pick up", &"pick_up") == "Pick up · North", "HUD prompts name them too")
	hint.queue_free()

	# Unplugging the controller stops an unfinished setup.
	opener.pressed.emit()
	await _settle()
	_button(dialog, "StartSetupButton").pressed.emit()
	await _axis(JOY_AXIS_LEFT_Y, -1.0)
	_settings.controller_ids_override = {1: "none"} as Dictionary[int, String]
	Input.joy_connection_changed.emit(0, false)
	await _settle()
	_check(dialog.visible and not _button(dialog, "SkipStepButton").visible, "Unplugging returns to the start")
	_settings.controller_ids_override = {0: PAD} as Dictionary[int, String]
	Input.joy_connection_changed.emit(0, true)
	await _settle()
	_check(_settings.get_controller_setup(PAD) == expected, "An unfinished setup leaves the saved one alone")
	_button(dialog, "StandardButtonsButton").pressed.emit()
	_check(_settings.get_controller_setup(PAD).is_empty(), "The player can return to the standard buttons")
	page.queue_free()
	await process_frame


func _check_journal() -> void:
	var hud := TouchControlsHUD.new()
	hud.chibi_input = ChibiInput.new()
	root.add_child(hud.chibi_input)
	root.add_child(hud)
	await process_frame
	hud.set_menu_open(true)
	await _settle()
	var journal: Node = hud.get("_journal")
	journal.call("select_page", 3)
	(journal.find_child("ControlsSectionButton", true, false) as Button).pressed.emit()
	(journal.find_child("SetUpControllerButton", true, false) as Button).pressed.emit()
	await _settle()
	var dialog := journal.find_child("ControllerSetup", true, false) as SetupDialog
	_button(dialog, "StartSetupButton").pressed.emit()
	await _answer_sticks()
	for button: JoyButton in [JOY_BUTTON_START, JOY_BUTTON_B]:
		await _press(button)
	_check(hud.menu_open and dialog.visible and _step(dialog) == 6,
		"Pause and Back buttons are heard by the setup, not the journal")
	hud.set_menu_open(false)
	await _settle()
	_check(not dialog.visible and _settings.get_controller_setup(PAD).is_empty(), "Closing the journal cancels the setup")
	hud.chibi_input.queue_free()
	hud.queue_free()
	await process_frame


func _check_damaged_record() -> void:
	for damaged: Variant in ["text", {"buttons": 3}, {"buttons": {"a": "b0"}}, {"buttons": _with("b", "b1")}]:
		var record: Dictionary = _settings.call("_load_config_for_update")
		record["controllers"] = {PAD: damaged}
		_settings.call("_save_config", record)
		_check(_settings.get_controller_setup(PAD).is_empty(), "A damaged setup is ignored: %s" % str(damaged))
	_check(_settings.save_controller_setup(PAD, SWAPPED) and _settings.get_controller_setup(PAD) == SWAPPED,
		"A new setup replaces a damaged one")


func _with(output: String, input: Variant) -> Dictionary:
	var changed := SWAPPED.duplicate()
	changed.erase(output)
	if input != null:
		changed[output] = input
	return changed


func _answer_sticks() -> void:
	await _axis(JOY_AXIS_LEFT_Y, -1.0)
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	await _axis(JOY_AXIS_RIGHT_Y, -1.0)
	await _axis(JOY_AXIS_RIGHT_X, 1.0)


func _press(button: JoyButton) -> void:
	_send_button(button, true)
	await process_frame
	_send_button(button, false)
	await process_frame


func _send_button(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _axis(axis: JoyAxis, value: float) -> void:
	for amount: float in [value, 0.0]:
		var event := InputEventJoypadMotion.new()
		event.axis = axis
		event.axis_value = amount
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame


func _action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event, true)


func _settle() -> void:
	for frame in 3:
		await process_frame


func _button(dialog: Node, button_name: String) -> Button:
	return dialog.find_child(button_name, true, false) as Button


func _focused(button_name: String) -> bool:
	var focus := root.gui_get_focus_owner()
	return focus != null and focus.name == button_name


func _step(dialog: SetupDialog) -> int:
	return dialog.get("_step")


func _note(dialog: SetupDialog) -> String:
	return (dialog.find_child("SetupNote", true, false) as Label).text


func _has_text(parent: Node, text: String) -> bool:
	for label: Label in parent.find_children("*", "Label", true, false):
		if label.text == text:
			return true
	return false


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("FAIL: " + message)
