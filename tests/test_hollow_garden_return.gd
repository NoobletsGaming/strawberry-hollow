extends "res://tests/sandboxed_test.gd"
## UI-only recovery exercise. The fakes never access storage or reload a scene.
const FRONT := preload("res://features/hollow/book/garden_return.gd")

class FakeSlots extends RefCounted:
	var rows: Array = [
		{"name":"Autosave", "day":3, "clock":"08:10", "where":"Home"},
		{"name":"First morning", "day":2, "clock":"07:00", "where":"Home"},
		{"name":"By the pool", "day":4, "clock":"12:20", "where":"Glen"},
		{"damaged":true}, {}
	]
	var attempts: Array[int] = []
	var fail := false
	var problem := "The page could not be opened."

	func info(index: int) -> Dictionary:
		return rows[index].duplicate(true) if index >= 0 and index < rows.size() else {}

	func activate(index: int) -> bool:
		attempts.append(index)
		return not fail


class FakeAlbum extends RefCounted:
	var slots := FakeSlots.new()
	var recovery_only := true
	var allowed := true

	func can_restore() -> bool:
		return allowed


class FakeOpening extends Node:
	var album := FakeAlbum.new()
	var _read_problem := true
	var _leaving := false
	var atlas_count := 0

	func return_to_atlas() -> void:
		atlas_count += 1


class ProbeFront extends "res://features/hollow/book/garden_return.gd":
	var reloads := 0

	func _reload() -> void:
		reloads += 1


var _failures := 0
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if ok:
		print("PASS ", label)
	else:
		_failures += 1
		push_error("FAIL " + label)


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _touch(control: Control) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = control.get_global_rect().get_center()
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _frames() -> void:
	for i in 3:
		await process_frame


func _run() -> void:
	if not sandbox_problem(OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty():
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	var host := FakeOpening.new()
	root.add_child(host)
	var front := ProbeFront.new()
	root.add_child(front)
	front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	front.setup(host)
	await _frames()
	_check(front._notice.visible and not front._canvas.visible and host.album.slots.attempts.is_empty(),
		"The notice does not open or load a page")
	_check(front._choose.has_focus(), "The first action has keyboard focus")
	var original: Array = host.album.slots.rows
	host.album.slots.rows = [{},{"damaged":true},{},{},{}]
	front.setup(host)
	await _frames()
	_check(front._choose.disabled and front._atlas.has_focus(), "No load is offered for an empty or damaged book")
	host.album.slots.rows = original
	host.album.allowed = false
	front.setup(host)
	await _frames()
	_check(front._choose.disabled and front._atlas.has_focus(), "Unavailable recovery leaves Atlas accessible")
	_touch(front._atlas)
	await _frames()
	_check(host.atlas_count == 1 and host.album.slots.attempts.is_empty(), "Returning to Atlas does not load a page")
	host.album.allowed = true
	front.setup(host)
	await _frames()
	_key(KEY_ENTER)
	await _frames()
	_check(front._canvas.visible and not front._notice.visible and host.album.slots.attempts.is_empty(),
		"Keyboard opens the book without changing the garden")
	front._pages._rows[1].grab_focus()
	_pad(JOY_BUTTON_A)
	await _frames()
	_check(front._pages._index == 1 and front._pages._stage == FRONT.PAGES.Stage.PICK,
		"Controller selects a page without loading")
	front._pages._action.grab_focus()
	_key(KEY_ENTER)
	await _frames()
	_check(front._pages._stage == FRONT.PAGES.Stage.CONFIRM and "may be lost" in front._pages._body.text \
		and host.album.slots.attempts.is_empty(), "Review explains that later progress may be lost")
	_key(KEY_ESCAPE)
	await _frames()
	_check(front._pages._stage == FRONT.PAGES.Stage.PICK and host.album.slots.attempts.is_empty(),
		"Cancel returns to the list without loading")
	_touch(front._pages._rows[3])
	_touch(front._pages._action)
	await _frames()
	_check(front._pages._index == 3 and front._pages._action.disabled and host.album.slots.attempts.is_empty(),
		"A damaged page cannot be reviewed or loaded")
	_touch(front._pages._rows[2])
	_touch(front._pages._action)
	await _frames()
	_check(front._pages._stage == FRONT.PAGES.Stage.CONFIRM and host.album.slots.attempts.is_empty(),
		"Touch reviews the selected page before loading")
	host.album.slots.rows[2]["name"] = "Changed page"
	_touch(front._pages._action)
	await _frames()
	_check(front._pages._stage == FRONT.PAGES.Stage.PICK and host.album.slots.attempts.is_empty(),
		"A changed page must be chosen again")
	_touch(front._pages._rows[2])
	_touch(front._pages._action)
	await _frames()
	host.album.slots.fail = true
	_touch(front._pages._action)
	await _frames()
	_check(host.album.slots.attempts == [2] and not host._leaving and front.reloads == 0,
		"A refused load leaves the recovery book open")
	_touch(front._pages._rows[2])
	_touch(front._pages._action)
	await _frames()
	host.album.slots.fail = false
	_touch(front._pages._action)
	await _frames()
	_check(host.album.slots.attempts == [2, 2] and host._leaving and front.reloads == 1,
		"Only explicit confirmation activates and reloads")
	front.queue_free()
	host.queue_free()
	await _frames()
	print("GARDEN RETURN ", _checks, " checks, ", _failures, " failed")
	quit(0 if _failures == 0 else 1)
