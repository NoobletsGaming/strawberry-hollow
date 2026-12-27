extends "res://tests/sandboxed_test.gd"

const LEVEL_PROGRESS_PROVIDER := preload("res://ui/hud/journal_level_progress_provider.gd")
var _failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		printerr("FAIL ", message)

func _run() -> void:
	await _test_touch_hud()
	print("Touch HUD failures: ", _failed)
	quit(1 if _failed else 0)

func _test_touch_hud() -> void:
	var controls := ChibiInput.new()
	root.add_child(controls)
	var hud := TouchControlsHUD.new()
	hud.chibi_input = controls
	root.add_child(hud)
	hud.set_touch_visible(true)
	var bounds := root.get_visible_rect()
	var stick_origin := bounds.position + bounds.size * Vector2(0.20, 0.78)
	var look_origin := bounds.position + bounds.size * Vector2(0.68, 0.43)
	var jump := hud.get_node("HUDRoot/TouchRoot/Jump") as Control
	var slide := hud.get_node("HUDRoot/TouchRoot/Slide") as Control
	var pickup := hud.get_node("HUDRoot/TouchRoot/Pickup") as Control
	var stick := hud.get_node("HUDRoot/TouchRoot/Joystick") as Control
	var gear := hud.get_node("HUDRoot/PauseGear") as Control
	var jump_point := jump.get_global_rect().get_center()

	_assert_true(not stick.visible, "Floating touch stick is hidden until claimed")
	_hud_touch(0, stick_origin, true)
	_assert_true(stick.visible and stick.get_global_rect().get_center().is_equal_approx(stick_origin), "Joystick appears under the left thumb")
	_hud_drag(0, stick_origin + Vector2(25, 0), Vector2(25, 0))
	_hud_touch(1, look_origin, true)
	_hud_drag(1, look_origin + Vector2(34, -10), Vector2(34, -10))
	_hud_touch(2, jump_point, true)
	controls.poll(1.0 / 60.0)
	_assert_true(controls.move_vec.x > 0.30 and controls.move_vec.x < 0.65 and controls.look_delta.x > 0.0 and controls.look_delta.y < 0.0
		and controls.jump_held and controls.jump_just_pressed, "Three fingers can steer with partial input, look, and jump at once")

	_hud_drag(1, stick_origin, Vector2(-50, 0))
	_hud_drag(2, look_origin, Vector2(100, 0))
	_hud_touch(2, look_origin, false)
	controls.poll(1.0 / 60.0)
	_assert_true(controls.look_delta.x < 0.0 and controls.move_vec.x > 0.30 and not controls.jump_held and not controls.jump_just_pressed,
		"Touches keep their starting roles after crossing zones and releasing an action")
	_hud_touch(0, jump_point, false)
	_hud_touch(1, stick_origin, false)
	controls.poll(1.0 / 60.0)
	_assert_true(controls.move_vec.is_zero_approx() and controls.look_delta.is_zero_approx() and not stick.visible, "Releasing both thumbs returns touch input to neutral")

	var outside_circle := jump.get_global_rect().position + Vector2(4, 4)
	_hud_touch(3, outside_circle, true)
	_hud_drag(3, outside_circle + Vector2(12, 0), Vector2(12, 0))
	controls.poll(1.0 / 60.0)
	_assert_true(not controls.jump_held and controls.look_delta.x > 0.0, "The open corner of a circle hitbox still lets the player look")
	_hud_touch(3, outside_circle, false)
	_hud_touch(4, jump_point, true)
	_hud_touch(4, jump_point, false, true)
	controls.poll(1.0 / 60.0)
	_assert_true(not controls.jump_held and not controls.jump_just_pressed, "A canceled jump touch drops its pending press")

	hud.update_hud("PoolSwim", 0.0, 0.0)
	var swimming_icons: bool = jump.get("symbol") == "swim_up" and slide.get("symbol") == "dive" and not pickup.visible
	_hud_touch(5, jump_point, true)
	_hud_touch(6, slide.get_global_rect().get_center(), true)
	controls.poll(1.0 / 60.0)
	_assert_true(swimming_icons and controls.rise_held and controls.dive_held, "Swimming silhouettes keep both vertical actions on their existing held inputs")
	hud.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	controls.poll(1.0 / 60.0)
	_assert_true(not controls.rise_held and not controls.dive_held and not controls.slide_just_pressed, "Losing app focus clears held touch actions")

	hud.update_hud("LedgeHang", 0.0, 0.0)
	var ledge_icons: bool = jump.get("symbol") == "ledge" and slide.get("symbol") == "drop"
	hud.update_hud("LedgeShimmy", 0.0, 0.0)
	var shimmy_drop: bool = slide.get("symbol") == "drop"
	hud.update_hud("LedgeCorner", 0.0, 0.0)
	_assert_true(shimmy_drop and slide.get("symbol") == "drop", "Touch keeps the Drop control visible while shimmying and rounding a corner")
	hud.update_hud("ZipLine", 0.0, 0.0)
	_assert_true(ledge_icons and jump.get("symbol") == "off" and slide.get("symbol") == "drop", "Ledge and zipline controls show the climb and dismount silhouettes")
	hud.update_hud("Locomotion", 0.0, 0.0)

	_hud_touch(0, stick_origin, true)
	_hud_drag(0, stick_origin + Vector2(36, 0), Vector2(36, 0))
	_hud_touch(2, jump_point, true)
	hud._mobile = true
	var gear_point := gear.get_global_rect().get_center()
	_hud_touch(7, gear_point, true)
	_hud_touch(7, gear_point, false)
	controls.poll(1.0 / 60.0)
	_assert_true(paused and hud.menu_open and not stick.visible and controls.move_vec.is_zero_approx() and not controls.jump_just_pressed,
		"Gear opens the modal pause menu and clears gameplay touches")

	await process_frame
	var journal := hud.get_node("HUDRoot/PauseMenu/Journal")
	for tab in ["Gear", "Map", "Journal", "Options"]:
		await _tap_journal_button(journal, tab + "TabButton")
	_assert_true(paused and hud.menu_open, "All four journal tabs are accessible while gameplay is paused")
	await _tap_journal_button(journal, "JournalTabButton")
	var journal_area := journal.find_child("JournalAreaLabel", true, false) as Label
	_assert_true(journal_area != null and journal_area.text == "Area unavailable",
		"The journal preview shows its fallback area when no level is bound")
	await _tap_journal_button(journal, "OptionsTabButton")
	var level_progress := LEVEL_PROGRESS_PROVIDER.new("Preview Garden")
	hud.bind_journal_level_progress(level_progress)
	await _tap_journal_button(journal, "JournalTabButton")
	_assert_true(journal_area != null and journal_area.text == "Preview Garden",
		"The journal displays the area from its explicitly bound provider")
	_assert_true(journal.find_child("BerryCountLabel", true, false) == null
		and journal.find_child("BerryStamps", true, false) == null,
		"The journal leaves the strawberry collection tally and stamps out of the spread")
	await _tap_journal_button(journal, "OptionsTabButton")
	await _tap_journal_button(journal, "GraphicsSectionButton")
	var ultra := journal.find_child("QualityUltraButton", true, false) as Button
	_assert_true(ultra != null and ultra.is_visible_in_tree(), "Graphics index opens the quality presets")
	await _tap_journal_button(journal, "ControlsSectionButton")
	await _tap_journal_button(journal, "ViewControlsButton")
	await _tap_journal_button(journal, "TouchControlsToggle")
	_assert_true(paused and not hud.touch_visible, "A mobile tap can toggle touch controls while paused")
	var guide := journal.find_child("ControlsGuide", true, false) as Control
	var inspector := journal.find_child("StateInspectorToggle", true, false) as Button
	_assert_true(inspector == null, "Controls guide omits the retired chart inspector")
	var focus := root.gui_get_focus_owner()
	_assert_true(focus != null and guide.is_ancestor_of(focus), "Opening the guide puts focus inside it")
	for button_name in ["GearTabButton", "ResumeButton"]:
		var button := journal.find_child(button_name, true, false) as BaseButton
		var center := button.get_global_rect().get_center()
		_hud_touch(8, center, true)
		_hud_touch(8, center, false)
	_assert_true(paused and hud.menu_open and guide.is_visible_in_tree(),
		"The guide blocks taps on journal tabs and Resume")
	var focus_stays_in_guide := true
	for step in 6:
		for down in [true, false]:
			var tab := InputEventKey.new()
			tab.keycode = KEY_TAB
			tab.pressed = down
			root.push_input(tab, true)
		focus = root.gui_get_focus_owner()
		focus_stays_in_guide = focus_stays_in_guide and focus != null and guide.is_ancestor_of(focus)
	_assert_true(focus_stays_in_guide, "Tab navigation stays inside the guide until it closes")
	var escape_guide := InputEventAction.new()
	escape_guide.action = &"ui_cancel"
	escape_guide.pressed = true
	root.push_input(escape_guide, true)
	_assert_true(hud.menu_open and not journal.find_child("ControlsGuide", true, false).visible,
		"Back closes the controls guide before returning to gameplay")
	await _tap_journal_button(journal, "ResumeButton")
	_assert_true(not paused and not hud.menu_open, "A touch can resume the paused scene")

	var previous_quit_policy := quit_on_go_back
	quit_on_go_back = true
	hud.set_menu_open(true)
	await process_frame
	await _tap_journal_button(journal, "ViewControlsButton")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_assert_true(hud.menu_open and paused and not guide.visible and not quit_on_go_back
		and root.gui_get_focus_owner() == journal.find_child("ViewControlsButton", true, false),
		"Duplicate Android Back notifications close only the guide and restore focus")

	await create_timer(TouchControlsHUD.SYSTEM_BACK_INTERVAL + 0.05).timeout
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_assert_true(not hud.menu_open and not paused and not quit_on_go_back,
		"A separate Android Back resumes once and suppresses automatic exit during duplicate delivery")
	await create_timer(TouchControlsHUD.SYSTEM_BACK_INTERVAL + 0.05).timeout
	_assert_true(quit_on_go_back, "The Android Back guard restores the prior quit policy after resuming")

	hud.set_menu_open(true)
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	hud.set_menu_open(true)
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await create_timer(TouchControlsHUD.SYSTEM_BACK_INTERVAL + 0.05).timeout
	_assert_true(hud.menu_open and paused and not quit_on_go_back,
		"Reopening during Android Back suppression keeps the journal paused and the quit override owned")
	hud.set_menu_open(false)
	_assert_true(quit_on_go_back, "Closing a reopened journal restores the original policy")
	quit_on_go_back = previous_quit_policy

	hud._mobile = true
	hud.set_touch_visible(false)
	_assert_true(gear.visible, "The mobile gear stays available when touch controls are turned off")
	hud._mobile = false
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_assert_true(paused and hud.menu_open, "Escape opens the same menu on desktop")
	await process_frame
	var map_tab := journal.find_child("MapTabButton", true, false) as Button
	map_tab.grab_focus()
	for page_name in ["JournalContent"]:
		for code in [KEY_RIGHT, KEY_ENTER]:
			for down in [true, false]:
				var nav := InputEventKey.new()
				nav.keycode = code
				nav.pressed = down
				root.push_input(nav, true)
		await process_frame
		_assert_true(journal.find_child(page_name, true, false).is_visible_in_tree(),
			"Arrow and Enter follow Map → Journal while paused (%s)" % page_name)
	Input.action_press("jump")
	root.push_input(escape, true)
	controls.poll(1.0 / 60.0)
	_assert_true(not paused and not hud.menu_open and not controls.jump_held and not controls.jump_just_pressed,
		"Escape resumes without passing a held menu key into gameplay")
	Input.action_release("jump")
	controls.poll(1.0 / 60.0)
	Input.action_press("jump")
	controls.poll(1.0 / 60.0)
	_assert_true(controls.jump_held, "Desktop jump works again after the menu key is released")
	Input.action_release("jump")

	var quit_policy_before_teardown := quit_on_go_back
	quit_on_go_back = true
	hud.set_menu_open(true)
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_assert_true(not hud.menu_open and not quit_on_go_back,
		"Resuming through Android Back leaves the temporary quit override active during its guard")
	hud.queue_free()
	await process_frame
	_assert_true(quit_on_go_back, "Removing the HUD during the guard restores its saved quit policy")
	quit_on_go_back = quit_policy_before_teardown
	controls.queue_free()
	await process_frame


func _tap_journal_button(journal: Node, button_name: String) -> void:
	var button := journal.find_child(button_name, true, false) as BaseButton
	if button == null or not button.is_visible_in_tree():
		_assert_true(false, "Visible journal button: " + button_name)
		return
	var center := button.get_global_rect().get_center()
	_hud_touch(8, center, true)
	_hud_touch(8, center, false)
	await process_frame


func _hud_touch(index: int, point: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _hud_drag(index: int, point: Vector2, change: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	event.relative = change
	event.screen_relative = change
	root.push_input(event, true)
