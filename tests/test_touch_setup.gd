extends "res://tests/sandboxed_test.gd"
## Moving and resizing the touch buttons from Options: what a layout may be,
## what the editor refuses, saves and restores, and that both sets of touch
## buttons follow it. How it feels in the hand needs a real phone.

const TouchLayout := preload("res://settings/touch_layout.gd")
const Editor := preload("res://ui/menu/options/touch_setup_editor.gd")
const PracticeTouch := preload("res://features/character_practice/practice_touch_controls.gd")
const OPTIONS := preload("res://ui/menu/options/options.tscn")
const SCREENS: Array[Vector2] = [Vector2(1280, 720), Vector2(1560, 720), Vector2(960, 720), Vector2(844, 390)]

var _failures := 0
var _settings: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_settings = root.get_node("GameSettings")
	_check_rules()
	await _check_level_buttons()
	await _check_gym_buttons()
	await _check_editor()
	await _check_journal()
	_check_damaged_record()
	print("TOUCH SETUP: %d failures" % _failures)
	quit(1 if _failures else 0)


func _check_rules() -> void:
	_check(TouchLayout.clean(TouchLayout.STANDARD) == TouchLayout.STANDARD, "The standard layout is a usable layout")
	_check(TouchLayout.clean(JSON.parse_string(JSON.stringify(_moved()))) == _moved(), "A layout survives being written as text")
	for control: String in TouchLayout.STANDARD:
		var missing := _moved()
		missing.erase(control)
		_check(TouchLayout.clean(missing).is_empty(), "A layout without %s is refused" % control)
	for wrong: Array in [["corner", "middle"], ["corner", 3], ["x", "4"], ["y", NAN], ["x", INF], ["y", 9000.0], ["size", 20.0], ["size", 400.0]]:
		var damaged := _moved()
		damaged["jump"][wrong[0]] = wrong[1]
		_check(TouchLayout.clean(damaged).is_empty(), "%s cannot be %s" % wrong)
	for screen in SCREENS:
		var bounds := Rect2(Vector2(40, 0), screen - Vector2(40, 0))
		var places := TouchLayout.resolve(_moved(), bounds)
		_check(places.size() == 6, "The layout fits %s with a cutout" % screen)
		for control in places:
			_check(bounds.encloses(places[control]), "%s stays inside %s" % [control, screen])
			var again := TouchLayout.rects({control: TouchLayout.place_at(places[control], bounds)}, bounds)
			_check(again[control].is_equal_approx(places[control]), "%s is saved where it was put" % control)
	var crossed := _moved()
	crossed["slide"] = crossed["jump"].duplicate()
	_check(TouchLayout.resolve(crossed, Rect2(0, 0, 1280, 720)).is_empty(), "Overlapping buttons fall back to the standard places")


func _check_level_buttons() -> void:
	var controls := ChibiInput.new()
	root.add_child(controls)
	var hud := TouchControlsHUD.new()
	hud.chibi_input = controls
	root.add_child(hud)
	hud.set_touch_visible(true)
	await process_frame
	var jump := hud.get_node("HUDRoot/TouchRoot/Jump") as Control
	var bounds := root.get_visible_rect()
	var unit := TouchLayout.unit(bounds)
	var old_point := jump.get_global_rect().get_center()
	_check(old_point.is_equal_approx(bounds.end + Vector2(-85, -85) * unit) and is_equal_approx(jump.size.x, 110.0 * unit),
		"Without a saved layout Jump has its standard place and size")
	_check(_settings.save_touch_layout(_moved()), "A layout can be saved")
	var new_point := jump.get_global_rect().get_center()
	_check(new_point.x < bounds.get_center().x and is_equal_approx(jump.size.x, 140.0 * unit), "Jump moves and grows at once")
	_touch(1, new_point, true)
	controls.poll(1.0 / 60.0)
	_check(controls.jump_held and controls.move_vec.is_zero_approx(), "Jump works at its new place")
	_touch(1, new_point, false)
	controls.poll(1.0 / 60.0)
	_touch(2, old_point, true)
	_drag(2, old_point + Vector2(-20, 0), Vector2(-20, 0))
	controls.poll(1.0 / 60.0)
	_check(not controls.jump_held and not is_zero_approx(controls.look_delta.x), "Its old place looks around again")
	_touch(2, old_point, false)
	_settings.save_touch_layout({})
	_check(jump.get_global_rect().get_center().is_equal_approx(old_point), "Returning to standard puts Jump back")
	hud.queue_free()
	controls.queue_free()
	await process_frame


func _check_gym_buttons() -> void:
	var touch := PracticeTouch.new()
	root.add_child(touch)
	touch.set_touch_enabled(true)
	touch.set_grip_enabled(true)
	touch.set_pickup_available(true)
	await process_frame
	var heard: Array[String] = []
	touch.jump_changed.connect(func(pressed: bool) -> void: heard.append("jump %s" % pressed))
	touch.pause_pressed.connect(func() -> void: heard.append("pause"))
	touch.reset_pressed.connect(func() -> void: heard.append("reset"))
	var bounds := root.get_visible_rect()
	var unit := TouchLayout.unit(bounds)
	var old_point: Vector2 = touch._button_center(PracticeTouch.Role.JUMP)
	_check(old_point.is_equal_approx(bounds.end + Vector2(-82, -80) * unit) and not touch.expressions_rect().has_area(),
		"Without a saved layout the Gym keeps its own places")
	_settings.save_touch_layout(_moved())
	var places := TouchLayout.resolve(_moved(), bounds)
	for role: int in PracticeTouch.LAYOUT_NAMES:
		_check(touch._button_rect(role).is_equal_approx(places[PracticeTouch.LAYOUT_NAMES[role]]),
			"The Gym puts %s where levels do" % PracticeTouch.LAYOUT_NAMES[role])
	_check(touch.expressions_rect().is_equal_approx(places["expressions"]), "The Gym moves Expressions too")
	for point: Vector2 in [places["jump"].get_center(), places["pause"].get_center(), Vector2(52, 52) * unit]:
		_touch(1, point, true)
		_touch(1, point, false)
	_check(", ".join(heard) == "jump true, jump false, pause, reset", "Moved Gym buttons work and Reset stays: %s" % str(heard))
	_settings.save_touch_layout({})
	_check(touch._button_center(PracticeTouch.Role.JUMP).is_equal_approx(old_point), "Returning to standard restores the Gym's own places")
	touch.queue_free()
	await process_frame


func _check_editor() -> void:
	var desktop := OPTIONS.instantiate()
	desktop.settings = _settings
	root.add_child(desktop)
	await _settle()
	(desktop.find_child("ControlsSectionButton", true, false) as Button).pressed.emit()
	_check(not (desktop.find_child("SetUpTouchButton", true, false) as Button).visible, "Desktop Options do not offer touch setup")
	desktop.queue_free()
	await process_frame

	var page := OPTIONS.instantiate()
	page.compact = true
	page.settings = _settings
	root.add_child(page)
	await _settle()
	(page.find_child("ControlsSectionButton", true, false) as Button).pressed.emit()
	await process_frame
	var opener := page.find_child("SetUpTouchButton", true, false) as Button
	_check(opener.is_visible_in_tree(), "Touch Options offer touch setup")
	opener.pressed.emit()
	await _settle()
	var editor := page.find_child("TouchSetup", true, false) as Editor
	var note := editor.find_child("TouchSetupNote", true, false) as Label
	_check(editor.visible and _button(editor, "SaveTouchButton").has_focus(), "The editor opens")
	var jump := editor.get_node("Jump") as Control
	var slide := editor.get_node("Slide") as Control
	var start := _center(jump)

	# A refused place.
	_slide_mouse(start, _center(slide), false)
	_check(note.text.contains("Slide"), "The editor says what is in the way: %s" % note.text)
	_mouse(_center(slide), false)
	_check(_center(jump).is_equal_approx(start) and note.text.contains("went back"), "A refused button goes back")
	_slide_mouse(start, root.get_visible_rect().get_center(), true)
	_check(_center(jump).is_equal_approx(start) and note.text.contains("middle"), "The middle stays clear: %s" % note.text)
	_slide_mouse(start, Vector2(52, 52), true)
	_check(_center(jump).is_equal_approx(start) and note.text.contains("Reset"), "The Gym's Reset stays clear: %s" % note.text)

	# Outside the screen stops at the edge.
	var pause := editor.get_node("Pause") as Control
	_slide_mouse(_center(pause), Vector2(root.get_visible_rect().get_center().x + 200.0, -300.0), true)
	_check(root.get_visible_rect().encloses(pause.get_global_rect()), "A button cannot leave the screen")

	# Cancel keeps nothing.
	_action(&"ui_cancel")
	await _settle()
	_check(not editor.visible and _settings.get_touch_layout().is_empty() and opener.has_focus() and page.is_visible_in_tree(),
		"Back cancels the setup, saves nothing and returns to its button")
	opener.pressed.emit()
	await _settle()
	_check(_center(jump).is_equal_approx(start), "Opening again starts from the saved layout")

	# Move, resize, try and save.
	var place := root.get_visible_rect().size * Vector2(0.12, 0.45)
	_slide_mouse(start, place, true)
	_check(_center(jump).is_equal_approx(place), "A button can be moved")
	var width := jump.size.x
	_button(editor, "BiggerButton").pressed.emit()
	_check(jump.size.x > width, "A button can be made bigger")
	for press in 20:
		_button(editor, "SmallerButton").pressed.emit()
	_check(is_equal_approx(jump.size.x, TouchLayout.MIN_SIZE * TouchLayout.unit(root.get_visible_rect())) and note.text.contains("small"),
		"A button has a smallest size")
	_button(editor, "TryTouchButton").pressed.emit()
	_mouse(_center(jump), true)
	_mouse_move(_center(jump) + Vector2(60, 0))
	_check(jump.held and not slide.held and _center(jump).is_equal_approx(place), "Trying lights the button and does not move it")
	_mouse(_center(jump), false)
	_check(not jump.held, "The light goes out on release")
	_button(editor, "SaveTouchButton").pressed.emit()
	await _settle()
	var saved: Dictionary = _settings.get_touch_layout()
	_check(not editor.visible and opener.has_focus() and saved.get("jump", {}).get("corner") == "top_left", "Save keeps the layout")
	_settings.call("_register_record")
	_check(_settings.get_touch_layout() == saved, "The layout is read back from disk")

	# Reset waits for Save.
	opener.pressed.emit()
	await _settle()
	_button(editor, "ResetTouchButton").pressed.emit()
	_check(_center(jump).is_equal_approx(start) and _settings.get_touch_layout() == saved, "Reset shows the standard places without saving")
	_button(editor, "SaveTouchButton").pressed.emit()
	_check(_settings.get_touch_layout().is_empty(), "Saving after Reset returns to the standard places")
	page.queue_free()
	await process_frame


func _check_journal() -> void:
	var hud := TouchControlsHUD.new()
	hud.chibi_input = ChibiInput.new()
	root.add_child(hud.chibi_input)
	root.add_child(hud)
	hud.set("_mobile", true)
	hud.set_touch_visible(true)
	await process_frame
	hud.set_menu_open(true)
	await _settle()
	var journal: Node = hud.get("_journal")
	journal.call("select_page", 3)
	(journal.find_child("ControlsSectionButton", true, false) as Button).pressed.emit()
	await _settle()
	await _tap(journal.find_child("SetUpTouchButton", true, false) as Control)
	var editor := journal.find_child("TouchSetup", true, false) as Editor
	_check(editor != null and editor.visible, "A tap opens the editor while paused")
	if editor == null:
		return
	var slide := editor.get_node("Slide") as Control
	var start := _center(slide)
	var place := start + Vector2(0, -190)
	_touch(3, start, true)
	_drag(3, place, place - start)
	_touch(3, place, false)
	_check(_center(slide).is_equal_approx(place), "A finger can move a button while paused")
	await _tap(_button(editor, "SaveTouchButton"))
	_check(not editor.visible and hud.menu_open, "A tap saves and returns to the journal")
	var live := hud.get_node("HUDRoot/TouchRoot/Slide") as Control
	_check(live.get_global_rect().get_center().is_equal_approx(place), "The paused level already uses the new layout")

	await _tap(journal.find_child("SetUpTouchButton", true, false) as Control)
	_check(editor.visible, "The editor opens again")
	hud.set_menu_open(false)
	await _settle()
	_check(not editor.visible, "Closing the journal closes the editor")
	_settings.save_touch_layout({})
	hud.chibi_input.queue_free()
	hud.queue_free()
	await process_frame


func _check_damaged_record() -> void:
	for damaged: Variant in ["text", 3, {"layout": "text"}, {"layout": {"jump": {}}}, {"layout": {"jump": TouchLayout.STANDARD["jump"]}}]:
		var record: Dictionary = _settings.call("_load_config_for_update")
		record["touch"] = damaged
		_settings.call("_save_config", record)
		_check(_settings.get_touch_layout().is_empty(), "A damaged layout is ignored: %s" % str(damaged))
	_check(_settings.save_touch_layout(_moved()) and _settings.get_touch_layout() == _moved(), "A new layout replaces a damaged one")
	_check(not _settings.save_touch_layout({"jump": {}}) and _settings.get_touch_layout() == _moved(), "An unusable layout is not saved")


## Jump on the left and bigger, Pause and Expressions side by side.
func _moved() -> Dictionary:
	var layout := TouchLayout.STANDARD.duplicate(true)
	layout["jump"] = {"corner": "bottom_left", "x": 90.0, "y": -200.0, "size": 140.0}
	layout["expressions"] = {"corner": "top_right", "x": -150.0, "y": 52.0, "size": 64.0}
	return layout


func _center(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


func _slide_mouse(from: Vector2, to: Vector2, let_go: bool) -> void:
	_mouse(from, true)
	_mouse_move(from.lerp(to, 0.5))
	_mouse_move(to)
	if let_go:
		_mouse(to, false)


func _mouse(point: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = point
	event.global_position = point
	event.pressed = pressed
	root.push_input(event, true)


func _mouse_move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = point
	event.global_position = point
	root.push_input(event, true)


func _tap(control: Control) -> void:
	_touch(8, _center(control), true)
	await process_frame
	_touch(8, _center(control), false)
	await _settle()


func _touch(index: int, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	root.push_input(event, true)


func _drag(index: int, point: Vector2, change: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	event.relative = change
	event.screen_relative = change
	root.push_input(event, true)


func _action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event, true)


func _settle() -> void:
	for frame in 3:
		await process_frame


func _button(parent: Node, button_name: String) -> Button:
	return parent.find_child(button_name, true, false) as Button


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL ", message)
