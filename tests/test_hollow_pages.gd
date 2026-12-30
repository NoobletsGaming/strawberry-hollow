extends "res://tests/sandboxed_test.gd"
## The page UI never writes a save or loads a world on its own.

const PAGES := preload("res://features/hollow/book/pages.gd")
const POST := preload("res://features/hollow/album/postcard.gd")
var failures := 0
var saves: Array = []
var loads: Array[int] = []
var backs := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		printerr("FAIL: ", detail)

func _run() -> void:
	var page := PAGES.new()
	page.size = Vector2(1280, 720)
	root.add_child(page)
	page.save_requested.connect(func(index: int, title: String): saves.append([index, title]))
	page.load_requested.connect(func(index: int): loads.append(index))
	page.back_requested.connect(func(): backs += 1)
	var image := Image.create(240, 135, false, Image.FORMAT_RGB8)
	image.fill(Color("ac7852"))
	var preview := POST.capture(image, POST.PREVIEW)
	var slots: Array = [
		{"name": "Autosave", "day": 2, "clock": "08:34", "where": "Hollow bank", "elapsed": 4320.0, "preview": preview},
		{"name": "First bridge", "day": 2, "clock": "08:10", "where": "Hazel path", "elapsed": 3600.0, "preview": ""},
		{}, {"damaged": true}, {}]
	page.present(&"save", slots)
	await process_frame
	_check(page._index == 2 and page._heading.text == "Save a page", "Save selects an unused manual page")
	page._rows[0].pressed.emit()
	_check(page._action.disabled and page._photo.texture != null, "Autosave has a real preview and cannot be overwritten")
	page._rows[3].pressed.emit()
	_check(page._action.disabled and page._detail_title.text == "Page 3", "Damaged pages cannot be replaced")
	page._rows[2].pressed.emit()
	page._action.pressed.emit()
	_check(page._stage == PAGES.Stage.NAME and page._edit.visible, "An unused page opens the name editor")
	page._edit.text = "  A new path  "
	page._action.pressed.emit()
	_check(saves == [[2, "A new path"]] and loads.is_empty(), "A new save requests the trimmed name once")
	page._action.pressed.emit()
	_check(saves.size() == 1, "A pending request cannot be sent twice")
	page.message("Saved.", true)
	_check(page._feedback_label.text == "Saved.", "The caller can report a result")
	page._rows[1].pressed.emit()
	page._action.pressed.emit()
	page._edit.text = "New bridge"
	page._action.pressed.emit()
	_check(page._stage == PAGES.Stage.CONFIRM and saves.size() == 1, "Replacing a page requires confirmation")
	page.back()
	_check(page._stage == PAGES.Stage.NAME and page._edit.text == "New bridge", "Cancel preserves the name for editing")
	page._action.pressed.emit()
	page._action.pressed.emit()
	_check(saves.size() == 2 and saves[1] == [1, "New bridge"], "Confirmed replacement requests the chosen slot")
	page.message("Saved.", true)
	page.present(&"load", slots)
	_check(page._index == 0 and page._heading.text == "Load a page", "Load selects the autosave")
	page._action.pressed.emit()
	_check(page._stage == PAGES.Stage.CONFIRM and loads.is_empty(), "Loading waits for explicit confirmation")
	page.back()
	_check(page._stage == PAGES.Stage.PICK and loads.is_empty(), "Cancel leaves the current journey untouched")
	page._rows[4].pressed.emit()
	_check(page._action.disabled, "Empty pages cannot be loaded")
	page._rows[1].pressed.emit()
	page._action.pressed.emit()
	var updated := slots.duplicate(true)
	updated[1].name = "Changed elsewhere"
	page.present(&"load", updated)
	_check(page._stage == PAGES.Stage.PICK and loads.is_empty(), "A changed slot invalidates the old confirmation")
	page._action.pressed.emit()
	page._action.pressed.emit()
	_check(loads == [1], "Confirmed loading emits the selected index")
	page.message("Could not load.", false)
	page.size = Vector2(923, 426)
	await process_frame
	_check(page._feedback_label.text == "Could not load." and page._back.visible, "Compact layout retains feedback and Back")
	page.back()
	_check(backs == 1, "Back from the page returns to Options")
	page.queue_free()
	await process_frame
	print("HOLLOW PAGES ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
