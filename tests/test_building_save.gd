extends "res://tests/sandboxed_test.gd"

## Undo, remove, keep placing, copy, saving across a reload, damaged saves and
## walking into furniture. Uses its own save file, never the player's.

const LEVEL := "res://levels/intro_home/intro_home.tscn"
const SAVE := "user://test_homes/intro_home.json"

var _failures: Array[String] = []
var _level: Node3D
var _layout: BuildLayout
var _builder: Builder
var _view: BuildView
var _pointer := Vector2.ZERO


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _run() -> void:
	_wipe()
	await _open()
	_expect(_ids() == 1 and not _layout.can_undo(), "A first visit has the desk and no history.")
	_expect(not FileAccess.file_exists(SAVE), "Looking around writes nothing.")
	await _edit_with_history()
	var kept := _layout.to_data()
	await _close()
	await _open()
	_expect(_layout.to_data() == kept, "A reload restores every item, support and angle.")
	_expect(not _layout.can_undo(), "History starts fresh after a reload.")
	await _damaged_saves()
	await _remove_the_desk()
	await _walk_into_desk()
	await _close()
	await _rejected_saves()
	_wipe()
	if _failures.is_empty():
		print("PASS building save")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _edit_with_history() -> void:
	var desk := _layout.ids()[0]
	_view.enter()
	await _frames(40)
	_view.view_size = 3.0
	var back := Vector3(sin(_view.yaw), 0, cos(_view.yaw))
	_view.focus = Vector3(1.5, 0, -4.0) - back * (0.7 / tan(_view.pitch))
	await _frames(10)

	# Shift+click keeps placing.
	_shelf("ClothBook")
	await _point(Vector3(1.15, 0.7, -4.0))
	await _click(true)
	_expect(_ids() == 2 and _builder.holding() and _builder.held.id == 0, "Shift+click places and holds another.")
	await _point(Vector3(1.6, 0.7, -4.0))
	await _click()
	_expect(_ids() == 3 and not _builder.holding(), "A plain click places the last one.")
	var second: int = _layout.ids().max()

	# One undo per edit, same id back on redo.
	var placed := _layout.item(second)
	await _key(KEY_Z, true)
	_expect(_ids() == 2, "Ctrl+Z removes the last book.")
	await _key(KEY_Y, true)
	_expect(_layout.item(second) == placed, "Ctrl+Y brings back the same book.")

	# E copies what is under the pointer, facing the same way.
	await _point(_layout.world_of(second).origin + Vector3.UP * 0.035)
	await _key(KEY_PERIOD)
	_expect(not _builder.holding(), "Turning with empty hands turns the view, not the book.")
	_view.yaw = BuildView.FIRST_YAW
	await _frames(30)
	await _point(_layout.world_of(second).origin + Vector3.UP * 0.035)
	await _key(KEY_E)
	_expect(_builder.holding() and _builder.held.id == 0 and _builder.held.def == &"cloth_book", "E copies the book.")

	# Undo with something in hand only puts it down.
	var count := _ids()
	await _key(KEY_Z, true)
	_expect(not _builder.holding() and _ids() == count, "Undo first dismisses the held item.")

	# A cancelled or unchanged pick-up is not history.
	var revision := _layout.revision
	_builder.pick_up(second, _layout.world_of(second).origin)
	_builder.cancel()
	var same := _layout.item(second)
	_expect(_layout.commit(same) == second and _layout.revision == revision, "No change, no history.")

	# Moving a loaded desk is one undo.
	var before := _layout.world_of(desk)
	var book_before := _layout.world_of(second)
	var moved := _layout.item(desk)
	moved.at = Vector2(1.5, -3.0)
	_expect(_layout.commit(moved) == desk, "The loaded desk moves.")
	_builder.undo()
	_expect(_layout.world_of(desk).is_equal_approx(before) and _layout.world_of(second).is_equal_approx(book_before),
			"One undo returns the desk and its books.")
	_builder.redo()
	_builder.undo()

	# Delete removes what is held; a loaded support refuses.
	_builder.pick_up(desk, before.origin + Vector3.UP * 0.7)
	await _key(KEY_DELETE)
	_expect(_builder.holding() and _builder.notice == BuildLayout.HOLDS_THINGS, "A loaded desk is not removed.")
	_builder.cancel()
	_builder.pick_up(second, _layout.world_of(second).origin)
	await _key(KEY_BACKSPACE)
	_expect(_layout.item(second).is_empty() and not _builder.holding(), "Backspace removes the held book.")
	(_view.find_child("Undo", true, false) as Button).pressed.emit()
	_expect(_layout.item(second) == placed, "The Undo button restores it.")
	_expect((_view.find_child("Remove", true, false) as Button).disabled, "Remove waits until something is held.")

	_view.leave()
	await _frames(40)
	_expect(_layout.can_undo(), "History survives leaving the view.")
	_expect(FileAccess.file_exists(SAVE) and FileAccess.file_exists(SAVE + ".bak"), "Saved, with a backup.")


func _damaged_saves() -> void:
	var good := FileAccess.get_file_as_string(SAVE + ".bak")
	await _close()
	_store(SAVE, "{ not json")
	await _open()
	var backup: Array = JSON.parse_string(good)["data"]["items"]
	_expect(_ids() == backup.size(), "The backup is restored.")
	for entry: Dictionary in backup:
		var restored := _layout.item(int(entry.id))
		_expect(not restored.is_empty() and restored.owner == int(entry.owner) \
				and (restored.at as Vector2).is_equal_approx(Vector2(entry.at[0], entry.at[1])),
				"Item %d comes back where the backup had it." % int(entry.id))
	_expect(_builder.warning == _level.get("FROM_BACKUP"), "The player is told.")
	var item := _layout.item(_layout.ids().max())
	item.at += Vector2(0.01, 0.0)
	_layout.commit(item)
	_expect(FileAccess.get_file_as_string(SAVE + ".bak") == good, "A damaged save never replaces the backup.")
	_expect(FileAccess.file_exists(SAVE + ".damaged"), "The damaged file is kept aside.")

	# A save that points at a missing support is rejected whole.
	var broken := _layout.to_data()
	broken["items"][1]["owner"] = 999
	var revision := _layout.revision
	_expect(not _layout.load_data(broken) and _layout.revision == revision, "Bad references change nothing.")

	# A write that cannot happen is reported and keeps the old file.
	var previous := FileAccess.get_file_as_string(SAVE)
	DirAccess.make_dir_absolute(SAVE + ".tmp")
	item.at += Vector2(0.01, 0.0)
	_layout.commit(item)
	_expect(_builder.warning == _level.get("SAVE_FAILED"), "A failed save is reported.")
	_expect(FileAccess.get_file_as_string(SAVE) == previous, "The last good save is untouched.")
	DirAccess.remove_absolute(SAVE + ".tmp")
	item.at += Vector2(0.01, 0.0)
	_layout.commit(item)
	_expect(_builder.warning.is_empty(), "The next change saves again.")


## Readable JSON the game cannot load: a newer version, or an item it no longer has.
func _rejected_saves() -> void:
	var newer := _record(99, {"version": 99, "items": [], "next_id": 1})
	var retired := _record(1, {"version": 1, "next_id": 2, "items": [{"id": 1,
			"def": "retired_item", "owner": 0, "surface": "bedroom_floor", "at": [0, 0]}]})

	# Neither file loads.
	_wipe()
	_store(SAVE, newer)
	_store(SAVE + ".bak", retired)
	await _open()
	_expect(_builder.warning == _level.get("UNREADABLE"), "An unloadable room is reported.")
	_expect(FileAccess.get_file_as_string(SAVE) == newer, "Looking around leaves it in place.")
	for edit in 3:
		_nudge()
	_expect(_kept(newer), "A rejected save survives later edits.")
	_expect(_kept(retired), "A rejected backup survives later edits.")
	await _close()

	# The save is rejected but the backup is good.
	_wipe()
	await _open()
	_nudge()
	var good := FileAccess.get_file_as_string(SAVE)
	await _close()
	_store(SAVE, retired)
	_store(SAVE + ".bak", good)
	_store(SAVE + ".damaged", "an earlier casualty")
	await _open()
	_expect(_builder.warning == _level.get("FROM_BACKUP"), "A rejected save falls back to the backup.")
	_nudge()
	_expect(FileAccess.get_file_as_string(SAVE + ".bak") == good, "A rejected save never replaces the backup.")
	_expect(_kept(retired), "The rejected save is kept aside.")
	_expect(_kept("an earlier casualty"), "An earlier set-aside file is not overwritten.")
	await _close()


## A room in the sh_save record envelope, as the scope writes it.
func _record(version: int, data: Dictionary) -> String:
	return JSON.stringify({"sh_save": 1, "key": "building", "version": version, "data": data, "set_aside": []})


func _nudge() -> void:
	var item := _layout.item(_layout.ids()[0])
	item.at += Vector2(0.01, 0.0)
	_expect(_layout.commit(item) != 0, "The desk can be nudged.")


## Whether any file beside the save still holds exactly this text.
func _kept(text: String) -> bool:
	var folder := SAVE.get_base_dir()
	for file in DirAccess.get_files_at(folder):
		if FileAccess.get_file_as_string(folder.path_join(file)) == text:
			return true
	return false


func _remove_the_desk() -> void:
	var desk := _layout.ids()[0]
	for id in _layout.subtree(desk).slice(1):
		_expect(_layout.remove(id).is_empty(), "Books come off the desk.")
	_expect(_layout.remove(desk).is_empty(), "An empty desk can be removed.")
	await _close()
	await _open()
	_expect(_ids() == 0, "A removed desk stays removed.")


func _walk_into_desk() -> void:
	_layout.commit({"id": 0, "def": &"writing_desk", "owner": BuildLayout.LEVEL,
			"surface": &"bedroom_floor", "at": Vector2(1.75, -2.0), "yaw": 0.0})
	var runner: CharacterBody3D = _level.get("runner")
	var player := _level.get("player") as ChibiPlayer
	if player != null:
		runner = player.chibi
		var pose := Transform3D(Basis.IDENTITY, Vector3(1.75, 0.02, -0.8))
		player.travel_to(pose)
		player.orient_camera_to(pose)
	else:
		runner.global_position = Vector3(1.75, 0.02, -0.8)
		runner.velocity = Vector3.ZERO
		(runner as ParkourController).camera_ctrl.yaw = 0.0
	await _frames(20)
	Input.action_press(&"move_forward")
	await _frames(90)
	Input.action_release(&"move_forward")
	var at := runner.global_position
	_expect(at.z > -1.7 and at.y < 0.3, "Chibi stops at the desk instead of passing through: %s" % at)


func _open() -> void:
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	_level.set("save_path", SAVE)
	root.add_child(_level)
	current_scene = _level
	await _frames(20)
	_layout = _level.get("layout")
	_builder = _level.get("builder")
	_view = _level.get("build_view")


func _close() -> void:
	_level.free()
	await _frames(5)


func _wipe() -> void:
	var folder := SAVE.get_base_dir()
	for file in DirAccess.get_files_at(folder):
		if file.begins_with(SAVE.get_file()):
			DirAccess.remove_absolute(folder.path_join(file))


func _store(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _ids() -> int:
	return _layout.ids().size()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _shelf(caption: String) -> void:
	(_view.find_child(caption, true, false) as Button).pressed.emit()


func _point(point: Vector3) -> void:
	_pointer = root.get_camera_3d().unproject_position(point)
	var motion := InputEventMouseMotion.new()
	motion.position = _pointer
	motion.global_position = _pointer
	root.push_input(motion, true)
	await _frames(4)


func _click(shift := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = _pointer
		event.global_position = _pointer
		event.pressed = pressed
		event.shift_pressed = shift
		root.push_input(event, true)
		await process_frame
	await _frames(4)


func _key(code: Key, ctrl := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame
	await _frames(4)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame
