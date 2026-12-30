extends "res://tests/sandboxed_test.gd"
## The journal spread accepts snapshots without owning story progression.

const TODAY := preload("res://features/hollow/book/today.gd")
var failures := 0
var tracks: Array[StringName] = []
var archives := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		printerr("FAIL: ", detail)

func _run() -> void:
	var host := Control.new()
	root.add_child(host)
	var tab := Button.new()
	var options := Button.new()
	var resume := Button.new()
	host.add_child(tab)
	host.add_child(options)
	host.add_child(resume)
	var page := TODAY.new()
	page.size = Vector2(1280, 720)
	host.add_child(page)
	page.track.connect(func(id: StringName): tracks.append(id))
	page.archive_requested.connect(func(): archives += 1)
	page.wire_bookmarks(tab, options, resume)
	var thoughts: Array = []
	for i in 7:
		thoughts.append({"id": StringName("thought_%d" % i), "title": "Thought %d" % i,
			"words": "A useful description of the route.", "main": i == 0,
			"tracked": i == 0, "checklist": ["Hazel sticks 2/3", "Vine ties 1/2"] if i == 2 else []})
	var photo := GradientTexture2D.new()
	page.present({"thoughts": thoughts, "memories": [
		{"id": &"moving_day", "title": "Moving day", "words": "Our family chose a pose."},
		{"id": &"web", "title": "Dew on the web", "words": "I saw the droplets shine."}],
		"photo": photo, "day": 3})
	await process_frame
	_check(page._heading.text == "Today…" and page._day.text.contains("3"), "Today and day caption render")
	_check(page._rows[0].visible and page._rows[2].visible and page._next.visible, "Desktop spreads paginate thoughts")
	_check(page._rows[0].primary and page._rows[0].tracked and page._track.text == "Tracking this thought", "Main and tracked thought are identified")
	_check(tab.get_node_or_null(tab.focus_neighbor_bottom) == page._today_tab, "Journal tab enters the spread")
	_check(options.get_node_or_null(options.focus_previous) == page._archive, "Archive returns to Options in focus order")
	page._rows[2].pressed.emit()
	_check(page._detail_heading.text == "Thought 2" and page._reading_words.get_child_count() == 4, "Selection shows description and the materials checklist")
	page._track.pressed.emit()
	_check(tracks == [&"thought_2"] and page._track.text == "Track this thought", "Tracking requests an ID without changing story data")
	thoughts[0].tracked = false
	thoughts[2].tracked = true
	page.present({"thoughts": thoughts})
	_check(page._track.text == "Tracking this thought", "A supplied tracking update is reflected")
	page._next.pressed.emit()
	_check(page._detail_heading.text == "Thought 3" and page._page_label.text == "2 / 3", "Next page selects its first entry")
	page._previous.pressed.emit()
	_check(page._detail_heading.text == "Thought 0", "Previous page returns to the first entry")
	page.present({"day": 4})
	_check(page._day.text.contains("4") and page._detail_heading.text == "Thought 0", "Partial updates retain selection and other data")
	page._archive.pressed.emit()
	_check(archives == 1, "Field Notes opens through the archive request")
	page._memories_tab.pressed.emit()
	_check(page._heading.text == "Memories" and page._photo.visible and page._photo.texture == photo and not page._track.visible, "Moving-day memory displays the supplied photograph")
	page._rows[1].pressed.emit()
	_check(not page._photo.visible and page._study.visible and page._study.subject == "web", "Other memories use their own ink studies")
	page.size = Vector2(923, 426)
	await process_frame
	_check(page._capacity() == 2 and not page._rows[2].visible and page._archive.visible, "Compact layout preserves controls and pagination")
	page.show_today()
	_check(page._heading.text == "Today…" and page._track.visible and page._next.visible, "Compact Today remains usable")
	page.present({"thoughts": []})
	_check(page._empty.visible and not page._track.visible and not page._next.visible, "Empty Today has a useful explanation")
	host.queue_free()
	await process_frame
	print("HOLLOW TODAY ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
