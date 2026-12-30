extends "res://tests/test_glen_walk.gd"
## Keyboard, controller and short taps share the same refreshed options.
func _snap(_name: String) -> void:
	pass

func _finger(point: Vector2, down: bool, cancelled := false, id := 3) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	event.canceled = cancelled
	root.push_input(event,true)

func _pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func _slot(verb: String) -> int:
	for i in glen.entries.size():
		if glen.entries[i].verb == verb:
			return i
	return -1

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	path.at_mark(Vector3(37.3,2.24,-32.2),0)
	await _wait(.61)
	if not _check(glen._commit("pollen",3),"Choose the bell’s pollen"):
		return false
	await _wait(.52)
	var deck = glen.actions
	if not _check(not deck.visible and glen.card.armed and glen.entries.size() >= 6,"Leave the garden in view until asked"):
		return false
	var captions := {}
	for option: Dictionary in glen.entries:
		if option.verb == "cross":
			captions[option.label] = true
	if not _check(captions.size() == 3 and glen.G.BOOK.title("0010") != glen.G.BOOK.title("0001"),
			"Opening, scent and markings each have a distinct choice"):
		return false
	await _snap("prompt")
	_tap(KEY_Q)
	await _wait(.32)
	if not _check(deck.visible and glen.which == 1 and deck._boxes.size() == glen.entries.size(),"One press shows all the alternatives"):
		return false
	await _snap("options")
	for box: Rect2 in deck._boxes:
		if not _check(box.has_area() and box.end.y < glen.card._take.position.y-52 and box.size.y >= 48,"A sizeable target above the bottom leaves"):
			return false
	_tap(KEY_TAB)
	await _wait(.32)
	if not _check(glen.which == 2,"Keyboard advances the selection"):
		return false
	_pad(JOY_BUTTON_LEFT_SHOULDER)
	await _wait(.30)
	if not _check(glen.which == 1,"Either side of the pad can change the selection"):
		return false
	var lift := _slot("lift")
	if not _check(lift >= 0,"There is an established plant here"):
		return false
	var pt: Vector2 = deck._boxes[lift].get_center()
	_finger(pt,true)
	_finger(pt,false,true)
	await _wait(.24)
	if not _check(deck.visible and not glen.busy(),"Cancel a touch without acting"):
		return false
	_finger(pt,true)
	_finger(deck._boxes[0].get_center(),false)
	await _wait(.23)
	if not _check(deck.visible and not glen.busy(),"Release elsewhere without acting"):
		return false
	var turn := _slot("move")
	pt = deck._boxes[turn].get_center()
	_finger(pt,true)
	glen._commit("put_away")
	await _wait(.31)
	_finger(pt,false)
	await _wait(.27)
	if not _check(deck.visible and glen.record.state.habitat.moving < 0 and not glen.busy(),"A changed list cannot transfer a held press"):
		return false
	_tap(KEY_ESCAPE)
	await _wait(.32)
	if not _check(not deck.visible and not scene._is_paused(),"Tuck the list away without pausing"):
		return false
	pt = glen.card._back.get_global_rect().get_center()
	_finger(pt,true)
	_finger(pt,false)
	await _wait(.36)
	if not _check(deck.visible,"Reopen using a thumb"):
		return false
	await _snap("touch")
	var slot := _slot("move")
	pt = deck._boxes[slot].get_center()
	_finger(pt,true)
	_finger(pt,false)
	await _wait(.41)
	if not _check(not deck.visible and glen.record.state.habitat.moving == 0,"A direct tap selected a distant action"):
		return false
	glen._commit("move",0)
	await _wait(.36)
	_pad(JOY_BUTTON_B)
	await _wait(.33)
	if not _check(deck.visible,"The pad opens the same list"):
		return false
	await _snap("pad")
	path.at_mark(Vector3(39.1,2.23,-35.3),0)
	await _wait(.35)
	return _check(not deck.visible and not glen.busy() and player._controls_enabled,"Walking away closes the menu and preserves control")
