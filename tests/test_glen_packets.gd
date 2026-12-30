extends "res://tests/test_glen_walk.gd"
## The field book stays in the world. The name editor must own E, Q, the
## journal shortcut, and the return key while someone is writing a name.

func _key(letter: String) -> void:
	var event := InputEventKey.new()
	event.keycode = letter.to_upper().unicode_at(0)
	event.physical_keycode = event.keycode
	event.unicode = letter.unicode_at(0)
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func _tap_page(i: int, cancel := false) -> void:
	var page = glen.page
	var hit: Vector2 = page._slip.get_global_transform()*page._boxes[i].get_center()
	var t := InputEventScreenTouch.new()
	t.index = 3
	t.position = hit
	t.pressed = true
	root.push_input(t,true)
	t.canceled = cancel
	t.pressed = false
	root.push_input(t,true)

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	path.at_mark(Vector3(40.4,2.24,-39.78),0)
	await _wait(.43)
	if not await _choose("case"):
		return false
	await _wait(.36)
	var page = glen.page
	if not _check(glen.busy() and page.visible and not glen.flush() and page.code == "0000","Open the first packet"):
		return false
	_tap_page(1,true)
	await _wait(.12)
	if not _check(page.code == "0000","Canceled touch leaves packet alone"):
		return false
	_tap_page(1)
	await _wait(.26)
	if not _check(page.code == "1111" and glen.record.state.selected == "0000","Preview without switching the seed in hand"):
		return false
	_tap_page(2)
	await _wait(.28)
	var title := "Jewel Queen"
	for ch in title:
		_key(ch)
		await process_frame
	if not _check(page.edit and page._text.text == title and glen.mode == "case" and not scene._is_paused(),
			"Typing e, q and j stays in the name field"):
		print("EDITOR ",page._text.text," mode ",glen.mode," focus ",page._text.has_focus()," paused ",scene._is_paused())
		return false
	_tap(KEY_ENTER)
	await _wait(.31)
	var d: Dictionary = glen.record.state
	if not _check(not page.edit and page.visible and d.labels.get("1111") == title,"Submit the name, not the packet"):
		return false
	_tap(KEY_E)
	await _wait(.38)
	if not _check(not glen.busy() and glen.record.state.selected == "1111" and glen.flush(),"Take the named packet"):
		return false
	if not await _reload():
		return false
	d = glen.record.state
	return _check(glen.G.title(d,d.selected) == title and glen.G.BOOK.title(d.selected) == "Hum bell","The label follows the seed, ancestry is unchanged")
