extends "res://tests/sandboxed_test.gd"

const LanTestAccess := preload("res://tests/lan_test_access.gd")

## /lan console commands and the Close LAN confirmation in the access dialog.

const TouchHUDScript := preload("res://ui/hud/touch_controls.gd")
const SessionScript := preload("res://features/console/game_console_session.gd")
const PresenceBridge := preload("res://features/network/session_lan/lan_presence_bridge.gd")
const AccessDialogScript := preload("res://ui/menu/journal/colony_lan_access_dialog.gd")
const TEST_PORT := 24783

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_console()
	await _check_dialog()
	print("Console LAN commands: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_console() -> void:
	var lan := root.get_node("ColonyLan") as LanRuntime
	var policy := root.get_node("DeveloperConsolePolicy")
	var hud := TouchHUDScript.new() as TouchControlsHUD
	root.add_child(hud)
	# Stands in for LanRegionSession, which handles the same HUD request in a level.
	hud.lan_hosting_requested.connect(func(open: bool) -> void:
		if open:
			lan.open_to_lan()
		else:
			lan.close_lan())
	var session := SessionScript.new()
	hud.add_child(session)
	session.call("setup", hud, null)
	var registry: Object = session.get("registry")
	_check(not bool(policy.call("is_lan_enabled")) and not (registry.call("command_names") as Array).has(&"lan"),
		"The game session omits /lan before LAN opt-in")
	if not LanTestAccess.enable(self):
		_check(false, "LAN test access can be enabled")
		hud.queue_free()
		return
	_check((registry.call("command_names") as Array).has(&"lan"), "The same session registers /lan after opt-in")

	var result: Variant
	result = await registry.call("execute_line", "/lan status", session)
	_check(result.succeeded and result.message.begins_with("LAN solo") and result.message.contains("listening no"),
		"/lan status reports solo with no listener")
	result = await registry.call("execute_line", "/lan open", session)
	_check(not result.succeeded and not lan.is_host(),
		"/lan open is refused when no LAN level is attached")
	result = await registry.call("execute_line", "/lan wobble", session)
	_check(not result.succeeded and result.message.begins_with("Usage"), "/lan rejects unknown actions")

	var bridge := PresenceBridge.new(Transform3D.IDENTITY)
	_check(lan.attach_region(&"rooftop_gym", bridge, TEST_PORT) == OK and not lan.is_host(),
		"A level attaches solo")
	result = await registry.call("execute_line", "/lan open", session)
	_check(result.succeeded and result.message.begins_with("Opened to LAN") and lan.is_host()
		and result.message.contains("port %d" % TEST_PORT),
		"/lan open goes through the Strawberry tab request and opens the listener")
	hud.set("_lan_multiplayer_active", true)
	result = await registry.call("execute_line", "/lan status", session)
	_check(result.succeeded and result.message.contains("LAN open") and result.message.contains("listening yes"),
		"/lan status stays available to the host during multiplayer")
	hud.set("_lan_multiplayer_active", false)
	result = await registry.call("execute_line", "/lan close", session)
	_check(result.succeeded and result.message.begins_with("Closed LAN") and not lan.is_host()
		and lan.current_region_id == &"rooftop_gym",
		"/lan close returns to solo and keeps the level attached")
	result = await registry.call("execute_line", "/lan close", session)
	_check(not result.succeeded, "/lan close is refused when LAN is not open")

	lan.set("_is_guest_session", true)
	result = await registry.call("execute_line", "/lan status", session)
	_check(not result.succeeded and result.message.contains("Only the host"), "Guests cannot use /lan")
	lan.set("_is_guest_session", false)

	lan.detach_region(&"rooftop_gym")
	_check(bool(policy.call("set_lan_enabled", false)), "LAN can be disabled after closing the host")
	_check(not (registry.call("command_names") as Array).has(&"lan"), "The same session removes /lan after opt-out")
	hud.queue_free()
	await process_frame


func _check_dialog() -> void:
	var dialog := AccessDialogScript.new() as Control
	root.add_child(dialog)
	await process_frame
	var close_requests := [0]
	dialog.connect("close_lan_requested", func() -> void: close_requests[0] += 1)
	var host_alone := {
		"role": &"host", "available": true, "addresses": ["192.168.1.20"], "region_name": "Rooftop Gym",
		"players": [{"name": "Juniper", "local": true, "host": true, "connected": true}],
	}
	dialog.call("present", host_alone)
	var close_button := dialog.find_child("CloseLanButton", true, false) as Button
	var copy_button := dialog.find_child("CopyAddressButton", true, false) as Button
	_check(close_button != null and close_button.visible and copy_button != null and copy_button.visible,
		"The host dialog shows Copy IP and Close LAN")
	close_button.pressed.emit()
	_check(close_requests[0] == 1, "Close LAN without a guest closes at once")

	var with_guest := host_alone.duplicate(true)
	(with_guest["players"] as Array).append({"name": "Clover", "local": false, "host": false, "connected": true})
	dialog.call("present", with_guest)
	close_button.pressed.emit()
	var status := dialog.find_child("AccessStatusLabel", true, false) as Label
	_check(close_requests[0] == 1 and close_button.text == "End visit and close LAN"
		and status != null and status.text.contains("Atlas"),
		"Close LAN with a guest asks for confirmation first")
	close_button.pressed.emit()
	_check(close_requests[0] == 2, "Confirming ends the visit and closes LAN")

	dialog.call("present", {"role": &"guest", "region_name": "Rooftop Gym"})
	_check(not close_button.visible, "Guests never see Close LAN")
	dialog.queue_free()
	await process_frame


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)
