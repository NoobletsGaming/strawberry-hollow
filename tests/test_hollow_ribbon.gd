extends "res://tests/sandboxed_test.gd"
## A corner thought is a view of the tracked entry, with no world authority.

const RIBBON := preload("res://features/hollow/book/ribbon.gd")
var failures := 0
var journals := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		printerr("FAIL: ", detail)

func _run() -> void:
	var canvas := CanvasLayer.new()
	root.add_child(canvas)
	var ribbon := RIBBON.new()
	canvas.add_child(ribbon)
	ribbon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ribbon.journal_requested.connect(func(): journals += 1)
	await process_frame
	_check(not ribbon._header.visible and not ribbon.is_expanded(), "An empty thought has no interactive surface")
	var thought := {"id": &"bridge", "title": "Help Briar with the bridge", "words": "Find hazel and vine ties.",
		"checklist": ["Hazel sticks 2/3", "Vine ties 1/2"], "urgent": false}
	ribbon.present(thought)
	_check(ribbon._header.visible and not ribbon._reading.visible, "Only the compact title is shown initially")
	ribbon._header.pressed.emit()
	_check(ribbon.is_expanded() and ribbon._reading.visible and ribbon._words.get_child_count() >= 3,
		"Expanding shows the description and checklist")
	var updated := thought.duplicate(true)
	updated.checklist[0] = "Hazel sticks 3/3"
	ribbon.present(updated)
	_check(ribbon.is_expanded() and ribbon._words.get_child_count() >= 3, "Progress updates keep the current thought open")
	ribbon._journal.pressed.emit()
	_check(journals == 1 and not ribbon.is_expanded(), "The journal button requests the book and closes the ribbon")
	ribbon.toggle_expanded()
	ribbon.present({"id": &"web", "title": "Water the web", "words": "Catch the dew.", "checklist": [], "urgent": true})
	_check(not ribbon.is_expanded() and ribbon._header.accessibility_description.contains("Urgent"),
		"Changing the tracked thought closes the old details and announces urgency")
	ribbon.configure(true)
	ribbon.set_inset(Vector2(12, 66))
	_check(is_equal_approx(ribbon._head_rect.size.y, 49.0) and ribbon._head_rect.position.x >= 12.0,
		"Compact layout respects the supplied safe inset")
	ribbon.toggle_expanded()
	ribbon.hide()
	_check(not ribbon.is_expanded(), "Hiding the HUD closes its detail panel")
	ribbon.show()
	ribbon.present({})
	_check(not ribbon._header.visible and not ribbon._shield.visible, "Removing the thought clears all hit targets")
	canvas.queue_free()
	await process_frame
	print("HOLLOW RIBBON ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
