extends "res://tests/sandboxed_test.gd"
## Gamepad buttons open the Map, Journal and Inventory from play, in the Gym and
## in levels that use the shared HUD. Inside a menu the D-pad only moves focus.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const Journal := preload("res://ui/menu/journal/pause_journal.gd")
const PAGES := {
	JOY_BUTTON_DPAD_UP: Journal.Page.MAP,
	JOY_BUTTON_DPAD_DOWN: Journal.Page.JOURNAL,
	JOY_BUTTON_Y: Journal.Page.GEAR,
}
const KEY_PAGES := {
	KEY_M: Journal.Page.MAP,
	KEY_J: Journal.Page.JOURNAL,
	KEY_I: Journal.Page.GEAR,
}

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_hud()
	await _check_gym()
	print("GAMEPAD JOURNAL SHORTCUTS: %d failures" % _failures)
	quit(1 if _failures else 0)


func _check_hud() -> void:
	var hud := TouchControlsHUD.new()
	hud.chibi_input = ChibiInput.new()
	root.add_child(hud.chibi_input)
	root.add_child(hud)
	await process_frame
	for button: JoyButton in PAGES:
		await _press(button)
		var journal: Journal = hud.get("_journal")
		_check(hud.menu_open and journal.get("_active_page") == PAGES[button],
			"HUD: button %d opens page %d" % [button, PAGES[button]])
		for other: JoyButton in PAGES:
			await _press(other)
		_check(hud.menu_open and journal.get("_active_page") == PAGES[button],
			"HUD: page buttons do not change page %d while it is open" % PAGES[button])
		hud.set_menu_open(false)
		await process_frame
	for button: JoyButton in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
		await _press(button)
	_check(not hud.menu_open, "HUD: D-pad left and right stay with the hotbar")
	for key: Key in KEY_PAGES:
		await _tap_key(key)
		var journal: Journal = hud.get("_journal")
		_check(hud.menu_open and journal.get("_active_page") == KEY_PAGES[key],
			"HUD: %s still opens page %d" % [OS.get_keycode_string(key), KEY_PAGES[key]])
		hud.set_menu_open(false)
		await process_frame
	var input := hud.chibi_input
	hud.queue_free()
	input.queue_free()
	await process_frame


func _check_gym() -> void:
	var gym := GYM.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	for _frame in 5:
		await physics_frame
	var session := gym.get_node("AdaptiveSession")
	var journal: Journal = session.get("_journal")
	for button: JoyButton in PAGES:
		await _press(button)
		_check(session.call("is_game_paused") and journal.get("_active_page") == PAGES[button],
			"Gym: button %d opens page %d" % [button, PAGES[button]])
		for other: JoyButton in PAGES:
			await _press(other)
		_check(session.call("is_game_paused") and journal.get("_active_page") == PAGES[button],
			"Gym: page buttons do not change page %d while it is open" % PAGES[button])
		await _press(JOY_BUTTON_START)
		_check(not session.call("is_game_paused"), "Gym: Start still resumes")

	for key: Key in KEY_PAGES:
		await _tap_key(key)
		_check(session.call("is_game_paused") and journal.get("_active_page") == KEY_PAGES[key],
			"Gym: %s still opens page %d" % [OS.get_keycode_string(key), KEY_PAGES[key]])
		await _press(JOY_BUTTON_START)

	var expressions: Node = session.get("_expressions")
	expressions.get("_picker").call("open_picker")
	await process_frame
	_check(expressions.call("is_picker_open"), "Gym: the Expressions picker opens")
	for button: JoyButton in PAGES:
		await _press(button)
	_check(not session.call("is_game_paused") and expressions.call("is_picker_open"),
		"Gym: page buttons leave an open Expressions picker alone")
	gym.queue_free()
	await process_frame


func _press(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame


func _tap_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
