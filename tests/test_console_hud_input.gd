extends "res://tests/sandboxed_test.gd"

const ChibiInputScript := preload("res://features/runner/movement/chibi_input.gd")
const TouchHUDScript := preload("res://ui/hud/touch_controls.gd")
const TitleArtScene := preload("res://ui/menu/title/title_art.tscn")


class BreezeInputFixture extends WoodlandAmbientBreeze:
	func _ready() -> void:
		pass


class DesignerEntryFixture extends RefCounted:
	var calls := 0

	func request_open() -> ShConsoleResult:
		calls += 1
		return ShConsoleResult.success("Designer opened.")


var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _assert(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", message)
	else:
		_failed += 1
		printerr("[FAIL] ", message)


func _run() -> void:
	await _test_touch_console_requires_opt_in()
	_test_title_berry_opt_in()
	await _test_designer_touch_entry_and_system_back()
	await _test_console_focus_and_input()
	print("=== CONSOLE HUD INPUT: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_touch_console_requires_opt_in() -> void:
	var policy := root.get_node_or_null("DeveloperConsolePolicy")
	var hud := TouchHUDScript.new()
	root.add_child(hud)
	hud.call("setup_console", null)
	hud.set_touch_visible(true)
	await process_frame
	var button := hud.get_node_or_null("HUDRoot/TouchConsole") as Button
	_assert(button != null and not button.visible,
		"The touch Console opener stays hidden until title-screen opt-in")
	var session: Node = hud.get("_console_session")
	var registry: Object = session.get("registry")
	var result: ShConsoleResult = await registry.call("execute_line", "/designer", session)
	_assert(not result.succeeded and result.message.contains("Enable developer mode"),
		"The designer command denies an unopted-in session with the title-screen instructions")
	if policy != null:
		for _press in 3:
			policy.call("record_title_berry_press")
		_assert(button.visible,
			"The opted-in signal reveals the touch opener during an active HUD session")
		policy.set("developer_mode_enabled_state", false)
		policy.set("title_berry_press_count", 0)
		hud.call("_sync_visibility")
	hud.queue_free()
	await process_frame
	if policy != null:
		_assert(not bool(policy.call("is_developer_mode_enabled")),
			"Checking the touch opener does not change the app-session opt-in")


func _test_title_berry_opt_in() -> void:
	var policy := root.get_node_or_null("DeveloperConsolePolicy")
	_assert(policy != null and not bool(policy.call("is_developer_mode_enabled")),
		"A fresh process starts with developer commands disabled")
	if policy == null:
		return
	policy.call("record_title_berry_press")
	policy.call("record_title_berry_press")
	var title_art := TitleArtScene.instantiate() as Control
	root.add_child(title_art)
	_assert(int(policy.get("title_berry_press_count")) == 2,
		"The title visit keeps its partial press count until it is left")
	title_art.hide()
	_assert(int(policy.get("title_berry_press_count")) == 0,
		"Leaving the title resets only the partial press count")
	title_art.show()
	var berry := title_art.get_node("BerryButton") as BaseButton
	berry.emit_signal("pressed")
	berry.emit_signal("pressed")
	_assert(not bool(policy.call("is_developer_mode_enabled")),
		"Two deliberate strawberry presses do not enable developer commands")
	berry.emit_signal("pressed")
	var notice := title_art.get_node("DeveloperModeNotice") as Control
	_assert(bool(policy.call("is_developer_mode_enabled")) and notice.visible,
		"The third deliberate press enables developer mode and shows the title notice")
	berry.emit_signal("pressed")
	_assert(bool(policy.call("is_developer_mode_enabled")),
		"Additional strawberry presses leave the enabled session active")
	title_art.queue_free()


func _test_designer_touch_entry_and_system_back() -> void:
	var controls := ChibiInputScript.new()
	root.add_child(controls)
	var hud := TouchHUDScript.new()
	hud.chibi_input = controls
	root.add_child(hud)
	hud.set_touch_visible(true)
	hud.call("setup_console", null)
	var prior_quit_on_back := quit_on_go_back
	quit_on_go_back = true
	await process_frame

	var button := hud.get_node("HUDRoot/TouchConsole") as Button
	var session: Node = hud.get("_console_session")
	var registry: Object = session.get("registry")
	var entry := DesignerEntryFixture.new()
	_assert(button.visible,
		"The touch Console opener appears for an opted-in solo session")
	_assert(bool(registry.call("has_command", &"designer")),
		"The game console always registers the zero-argument designer command")
	var result: ShConsoleResult = await registry.call("execute_line", "/designer", session)
	_assert(not result.succeeded and result.message.contains("unavailable in this world")
		and entry.calls == 0,
		"An unbound designer entry returns a useful denial without calling the shell")
	result = await registry.call("execute_line", "/designer extra", session)
	_assert(not result.succeeded and result.message == "Usage: /designer" and entry.calls == 0,
		"The designer command rejects arguments before entering the shell")
	hud.bind_world_designer_entry(Callable(entry, "request_open"))
	result = await registry.call("execute_line", "/designer", session)
	_assert(result.succeeded and result.message == "Designer opened." and entry.calls == 1,
		"An injected designer entry runs once and returns its command outcome")

	var policy := root.get_node("DeveloperConsolePolicy")
	policy.set("developer_mode_enabled_state", false)
	hud.call("_sync_visibility")
	result = await registry.call("execute_line", "/designer", session)
	_assert(not result.succeeded and result.message.contains("Enable developer mode")
		and entry.calls == 1 and not button.visible,
		"A revoked opt-in denies the command and hides the touch opener at execution")
	policy.set("developer_mode_enabled_state", true)
	hud.call("_sync_visibility")
	hud.set_lan_multiplayer_active(true)
	result = await registry.call("execute_line", "/designer", session)
	_assert(not result.succeeded and result.message.contains("solo session")
		and entry.calls == 1 and not button.visible,
		"A live LAN session denies the command and hides the touch opener")
	hud.set_lan_multiplayer_active(false)

	var touch_center := button.get_global_rect().get_center()
	_push_touch(71, touch_center, true)
	_push_touch(71, touch_center, false)
	await process_frame
	await process_frame
	var console := hud.get_node("HUDRoot/GameConsoleHUD") as Control
	var command_input := console.find_child("CommandInput", true, false) as LineEdit
	_assert(bool(hud.get("_console_open")) and command_input.has_focus(),
		"A raw touch on Console opens the existing composer and focuses its input")

	command_input.text = "/designer"
	command_input.emit_signal("text_changed", command_input.text)
	var editor_composer := console.find_child("EditorComposer", true, false)
	var send := editor_composer.get_node("SendCommand") as Button
	var send_center := send.get_global_rect().get_center()
	_push_touch(72, send_center, true)
	_push_touch(72, send_center, false)
	await process_frame
	await process_frame
	_assert(not bool(hud.get("_console_open")) and entry.calls == 2,
		"A raw touch is forwarded to the existing Send button and runs one designer request")

	touch_center = button.get_global_rect().get_center()
	_push_touch(73, touch_center, true)
	_push_touch(73, touch_center, false)
	await process_frame
	_assert(bool(hud.get("_console_open")) and not quit_on_go_back,
		"Opening the touch composer suppresses app quit-on-Back")
	hud.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_assert(not bool(hud.get("_console_open")) and not bool(hud.get("menu_open"))
		and not paused and not quit_on_go_back,
		"Native system Back closes the console once without opening pause or quitting")
	var duplicate_back := InputEventKey.new()
	duplicate_back.keycode = KEY_ESCAPE
	duplicate_back.physical_keycode = KEY_ESCAPE
	duplicate_back.pressed = true
	root.push_input(duplicate_back, true)
	await process_frame
	_assert(not bool(hud.get("menu_open")) and not quit_on_go_back,
		"The duplicate key Back is consumed by the existing native Back guard")
	touch_center = button.get_global_rect().get_center()
	_push_touch(74, touch_center, true)
	_push_touch(74, touch_center, false)
	await process_frame
	_assert(bool(hud.get("_console_open")) and not quit_on_go_back,
		"The composer can reopen while its prior native Back guard is active")
	_push_key(KEY_ESCAPE, 0, true)
	await process_frame
	_push_key(KEY_ESCAPE, 0, false)
	await process_frame
	_assert(not bool(hud.get("_console_open")) and not bool(hud.get("menu_open"))
		and not quit_on_go_back,
		"Closing the reopened composer leaves the pending quit policy owned")
	button.grab_focus()
	await process_frame
	hud.set_world_modal(true, true)
	await create_timer(0.25).timeout
	_assert(not quit_on_go_back,
		"The pending Back timer does not restore quit-on-Back over a second modal")
	hud.set_world_modal(false)
	await process_frame
	_assert(quit_on_go_back,
		"The original quit-on-Back policy returns when the second modal exits")
	_assert(root.gui_get_focus_owner() == button,
		"Closing the world modal restores the HUD focus that was visible on entry")
	var early_hud := TouchHUDScript.new()
	var early_entry := DesignerEntryFixture.new()
	early_hud.bind_world_designer_entry(Callable(early_entry, "request_open"))
	root.add_child(early_hud)
	early_hud.call("setup_console", null)
	await process_frame
	var early_session: Node = early_hud.get("_console_session")
	var early_registry: Object = early_session.get("registry")
	result = await early_registry.call("execute_line", "/designer", early_session)
	_assert(result.succeeded and early_entry.calls == 1,
		"A world entry bound before HUD setup is retained for command dispatch")
	early_hud.queue_free()
	hud.queue_free()
	controls.queue_free()
	await process_frame
	quit_on_go_back = prior_quit_on_back


func _test_console_focus_and_input() -> void:
	var controls := ChibiInputScript.new()
	root.add_child(controls)
	var hud := TouchHUDScript.new()
	hud.chibi_input = controls
	root.add_child(hud)
	hud.call("setup_console", null)
	await process_frame
	var console := hud.get_node("HUDRoot/GameConsoleHUD")
	var command_input := console.find_child("CommandInput", true, false) as LineEdit
	_assert(command_input != null, "The playable HUD creates its game-owned command editor")
	if command_input == null:
		hud.queue_free()
		controls.queue_free()
		return

	_push_key(KEY_SLASH, "/".unicode_at(0), true)
	await process_frame
	_push_key(KEY_SLASH, 0, false)
	await process_frame
	_assert(bool(hud.get("_console_open")) and command_input.text == "/" \
		and command_input.caret_column == 1,
		"A non-repeat slash opens the editor with exactly one slash and caret after it")
	_push_key(KEY_T, "t".unicode_at(0), true)
	await process_frame
	_push_key(KEY_T, 0, false)
	await process_frame
	_assert(command_input.text == "/t", "The focused editor receives typed text while gameplay input is suppressed")
	Input.action_press(&"move_forward")
	controls.poll(1.0 / 60.0)
	_assert(controls.move_vec.is_zero_approx(), "Movement stays suppressed while the editor owns focus")
	Input.action_release(&"move_forward")

	command_input.text = "/unknown"
	command_input.grab_focus()
	_push_key(KEY_ENTER, 13, true)
	await process_frame
	_push_key(KEY_ENTER, 0, false)
	await process_frame
	_assert(not bool(hud.get("_console_open")) and not paused,
		"Enter submits once and returns to gameplay without pausing the world")
	_assert(not bool(controls.get("_gameplay_input_suppressed")) and not controls.is_menu_open(),
		"Closing the editor restores the prior gameplay input mode")
	Input.action_press(&"move_forward")
	controls.poll(1.0 / 60.0)
	_assert(controls.move_vec.y < 0.0, "Movement works again after the editor closes")
	Input.action_release(&"move_forward")
	await process_frame

	var prior_focus := Button.new()
	prior_focus.custom_minimum_size = Vector2(80.0, 36.0)
	root.add_child(prior_focus)
	prior_focus.grab_focus()
	await process_frame
	var prior_mouse_mode := Input.mouse_mode
	_push_key(KEY_QUOTELEFT, "`".unicode_at(0), true)
	await process_frame
	_push_key(KEY_QUOTELEFT, 0, false)
	await process_frame
	_assert(bool(hud.get("_console_open")) and command_input.text.is_empty() \
		and command_input.caret_column == 0,
		"Backtick opens an empty editor")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	await process_frame
	escape.pressed = false
	root.push_input(escape, true)
	await process_frame
	_assert(not bool(hud.get("_console_open")) and not paused,
		"Escape cancels editing and leaves the world running")
	await process_frame
	_assert(root.gui_get_focus_owner() == prior_focus and Input.mouse_mode == prior_mouse_mode,
		"Closing the editor restores prior focus and pointer mode")
	prior_focus.queue_free()

	var text_owner := LineEdit.new()
	root.add_child(text_owner)
	text_owner.grab_focus()
	await process_frame
	_push_key(KEY_QUOTELEFT, "`".unicode_at(0), true)
	await process_frame
	_assert(not bool(hud.get("_console_open")), "Console shortcuts respect another text field's focus")
	_push_key(KEY_QUOTELEFT, 0, false)
	text_owner.release_focus()
	text_owner.queue_free()

	hud.set_world_modal(true)
	_push_key(KEY_QUOTELEFT, "`".unicode_at(0), true)
	await process_frame
	_assert(not bool(hud.get("_console_open")), "Console shortcuts do not open through a world modal")
	_push_key(KEY_QUOTELEFT, 0, false)
	hud.set_world_modal(false)
	await process_frame

	var repeated_slash := InputEventKey.new()
	repeated_slash.keycode = KEY_SLASH
	repeated_slash.physical_keycode = KEY_SLASH
	repeated_slash.unicode = "/".unicode_at(0)
	repeated_slash.pressed = true
	repeated_slash.echo = true
	root.push_input(repeated_slash, true)
	await process_frame
	_assert(not bool(hud.get("_console_open")), "A repeated slash key event does not open the console")

	hud.call("_open_console_editor", "")
	command_input.text = "/unknown"
	command_input.emit_signal("text_changed", command_input.text)
	await process_frame
	var editor_composer := console.find_child("EditorComposer", true, false)
	var editor_send := editor_composer.get_node("SendCommand") as Button
	var send_center := editor_send.get_global_rect().get_center()
	_push_touch(41, send_center, true)
	_push_touch(41, send_center, false)
	await process_frame
	await process_frame
	var session: Node = hud.get("_console_session")
	var registry: Object = session.get("registry")
	_assert(not bool(hud.get("_console_open")) and registry.call("get_log").size() == 2,
		"A touch tap on Send submits once while the panel owns input")
	for _attempt in 4:
		await registry.call("execute_line", "/unknown", session)
	await process_frame
	await process_frame
	await process_frame
	var activity_scroll := console.find_child("RecentCommandActivity", true, false) as ScrollContainer
	var scroll_max := int(activity_scroll.get_v_scroll_bar().max_value)
	var scroll_bottom := maxi(0, scroll_max - int(activity_scroll.get_v_scroll_bar().page))
	_assert(scroll_max > 0 and activity_scroll.scroll_vertical == scroll_bottom,
		"Recent activity scrolls to the newest result after layout (max=%d, current=%d)" % [
			scroll_max, activity_scroll.scroll_vertical
		])

	var breeze := BreezeInputFixture.new()
	breeze.set_process_input(true)
	root.add_child(breeze)
	hud.call("_open_console_editor", "")
	await process_frame
	command_input.text = ""
	_push_key(KEY_B, "b".unicode_at(0), true)
	await process_frame
	_assert(command_input.text == "b" and breeze.is_breeze_enabled(),
		"Typing B in the console enters text without toggling the woodland breeze shortcut")
	_push_key(KEY_B, 0, false)
	breeze.queue_free()
	await process_frame
	await process_frame
	hud.queue_free()
	controls.queue_free()
	await process_frame
	_assert(not is_instance_valid(hud), "The gameplay HUD tears down cleanly after the editor closes")


func _push_key(key: Key, unicode_value: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.unicode = unicode_value
	event.pressed = pressed
	root.push_input(event, true)


func _push_touch(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)
