extends "res://tests/sandboxed_test.gd"

const TouchHUDScript := preload("res://ui/hud/touch_controls.gd")
const SessionScript := preload("res://features/console/game_console_session.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var clock := root.get_node("WorldClock")
	var policy := root.get_node("DeveloperConsolePolicy")
	var initial_saved_data: Dictionary = clock.call("_to_data")
	var initial_minutes := float(clock.get("world_minutes"))
	policy.set("developer_mode_enabled_state", false)
	policy.set("title_berry_press_count", 0)

	var hud := TouchHUDScript.new() as TouchControlsHUD
	root.add_child(hud)
	var session := SessionScript.new()
	session.name = "ConsoleTimeTestSession"
	hud.add_child(session)
	session.call("setup", hud, null)
	var registry: Object = session.get("registry")
	var commands: Array = registry.call("command_names")
	_check(commands.has(&"time") and commands.has(&"moon"),
		"The game session registers both time and moon commands")

	var result: Variant = await registry.call("execute_line", "/time get", session)
	_check(not result.succeeded and result.message.contains("Enable developer mode"),
		"Time command execution is denied before developer opt-in")
	result = await registry.call("execute_line", "/moon get", session)
	_check(not result.succeeded and result.message.contains("Enable developer mode"),
		"Moon command execution is denied before developer opt-in")
	for _press in 3:
		policy.call("record_title_berry_press")

	hud.set("_lan_multiplayer_active", true)
	result = await registry.call("execute_line", "/time get", session)
	_check(not result.succeeded and result.message.contains("solo session"),
		"Time command execution is denied during LAN play")
	result = await registry.call("execute_line", "/moon get", session)
	_check(not result.succeeded and result.message.contains("solo session"),
		"Moon command execution is denied during LAN play")
	hud.set("_lan_multiplayer_active", false)

	result = await registry.call("execute_line", "/time set 2359", session)
	_check(result.succeeded and result.message == "Presentation time set to 23:59.",
		"Time set accepts HHMM near midnight")
	result = await registry.call("execute_line", "/time add 100", session)
	_check(result.succeeded and result.message == "Presentation time is now 00:59.",
		"Adding 100 advances one hour and wraps across midnight")
	result = await registry.call("execute_line", "/time sub 100", session)
	_check(result.succeeded and result.message == "Presentation time is now 23:59.",
		"Subtracting 100 removes one hour and wraps back across midnight")
	result = await registry.call("execute_line", "/time set 2400", session)
	_check(result.succeeded and result.message.ends_with("00:00."),
		"The 2400 set value means midnight")
	result = await registry.call("execute_line", "/time get", session)
	_check(result.succeeded and result.message == "Presentation time: 00:00.",
		"Time get reports the displayed presentation time")

	var before_invalid_hour := float(clock.get("presentation_time_of_day"))
	result = await registry.call("execute_line", "/time set 2401", session)
	_check(not result.succeeded and is_equal_approx(
		float(clock.get("presentation_time_of_day")), before_invalid_hour),
		"An out-of-range clock time is rejected without changing presentation time")
	result = await registry.call("execute_line", "/time add 0060", session)
	_check(not result.succeeded and is_equal_approx(
		float(clock.get("presentation_time_of_day")), before_invalid_hour),
		"A duration with invalid minutes is rejected without changing presentation time")

	result = await registry.call("execute_line", "/moon set 0.25", session)
	_check(result.succeeded and result.message == "Normalized moon phase set to 0.250.",
		"Moon set accepts a normalized phase")
	result = await registry.call("execute_line", "/moon get", session)
	_check(result.succeeded and result.message == "Normalized moon phase: 0.250.",
		"Moon get reports the normalized displayed phase")
	result = await registry.call("execute_line", "/moon set 1", session)
	_check(result.succeeded and result.message == "Normalized moon phase set to 0.000.",
		"The inclusive phase endpoint 1 normalizes to 0")
	result = await registry.call("execute_line", "/moon set 1.1", session)
	_check(not result.succeeded,
		"Moon set rejects a phase outside the normalized range")

	result = await registry.call("execute_line", "/time freeze", session)
	_check(result.succeeded and bool(clock.call("is_presentation_time_frozen")),
		"Time freeze freezes the presentation clock")
	var frozen_hour := float(clock.get("presentation_time_of_day"))
	result = await registry.call("execute_line", "/time resume", session)
	_check(result.succeeded and not bool(clock.call("is_presentation_time_frozen"))
		and is_equal_approx(float(clock.get("presentation_time_of_day")), frozen_hour),
		"Time resume continues from the frozen presentation hour")

	var final_saved_data: Dictionary = clock.call("_to_data")
	_check(final_saved_data == initial_saved_data
		and is_equal_approx(float(clock.get("world_minutes")), initial_minutes),
		"Time and moon commands leave saved clock fields and monotonic world minutes unchanged")

	session.queue_free()
	hud.queue_free()
	await process_frame
	print("CONSOLE_TIME_COMMANDS %s: %d passed, %d failed" % [
		"PASS" if _failed == 0 else "FAIL", _passed, _failed
	])
	quit(0 if _failed == 0 else 1)


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)
