extends "res://tests/test_glen_cottage_walk.gd"
## The sandboxed Glen walk supplies the existing morning save, player,
## WorldClock, real choice list and reload. Only the cottage is pre-built.
const W := preload("res://features/hollow/homemaking/wren_ledger.gd")
const PERCH := preload("res://features/hollow/homemaking/wren_placement.gd")


func _hand(point: Vector2, down: bool, cancel := false, finger := 3) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = point
	event.pressed = down
	event.canceled = cancel
	root.push_input(event, true)


func _press(point: Vector2, finger := 3) -> void:
	_hand(point, true, false, finger)
	_hand(point, false, false, finger)


func _slide(from: Vector2, to: Vector2, finger := 3) -> void:
	_hand(from,true,false,finger)
	var drag := InputEventScreenDrag.new()
	drag.index = finger
	drag.position = to
	drag.relative = to-from
	root.push_input(drag,true)
	_hand(to,false,false,finger)


func _pad(key: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = key
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _house() -> Dictionary:
	return glen.record.state.house


func _arrange() -> bool:
	if not _fixture() or not await _reload() or not await _front(0):
		return false
	var plan := S.M.choice(glen.record.state)
	plan.turn = -2
	for task: Array in [["design",0,plan], ["gather_patch",0,""], ["gather_patch",1,""],
			["gather_patch",2,""], ["put_down",0,""], ["start_home",0,"own"],
			["fit_home",0,1], ["fit_home",0,2]]:
		if not _check(glen._commit(task[0],task[1],task[2]), "Cottage fixture %s" % task[0]):
			return false
	await _step(2.8)
	return _check(_house().stock == [0,0,0] and _house().resident == -1 and not _house().has("bark_wren"),
		"Finished, unoccupied cottage, original save and empty satchel")


func _where(perch: String, site: int, turn: int) -> bool:
	var bird: Node3D = glen.cottage.wren.bird
	if perch == "" or perch == "packed":
		return not bird or not bird.is_visible_in_tree()
	return is_instance_valid(bird) and bird.is_visible_in_tree() \
		and bird.transform.is_equal_approx(PERCH.pose(S.design_frame(site,turn),perch))


func _select_by_touch() -> bool:
	_press(glen.card._back.get_global_rect().get_center())
	await _wait(.32)
	var deck = glen.actions
	if not _check(deck.visible, "Touch opens the ordinary choices"):
		return false
	await _snap("choices")
	for i in glen.entries.size():
		if glen.entries[i].verb == "wren" and deck._boxes[i].has_area():
			_press(deck._boxes[i].get_center())
			await _wait(.52)
			return _check(glen.mode == "wren" and glen.card.armed and not deck.visible,
				"The selected cottage action owns the preview")
	return _check(false, "Bark Wren was missing from the touch choices")


func _try_empty() -> bool:
	var before := _house().duplicate(true)
	if not await _choose("wren"):
		return false
	_tap(KEY_RIGHT)
	await _wait(.56)
	_tap(KEY_E)
	if not _check(glen.busy() and not glen.flush() and glen.card.first == "" \
			and "bark" in glen.card.message and "moss" in glen.card.message \
			and _where("right",0,-2) and _house() == before, "Preview without supplies cannot spend"):
		return false
	await _snap("empty")
	_tap(KEY_Q)
	await _wait(.38)
	return _check(not glen.busy() and _where("",0,-2) and _house() == before,
		"Back restores an undecorated cottage")


func _gather() -> bool:
	clock.advance_minutes(S.G.DAY)
	for i in [0,1]:
		var v := Vector3(1,.04,0) if i == 1 else Vector3(-1,.04,0)
		path.at_mark(S.PATCH[i] + v, atan2(v.x,v.z))
		await _wait(.5)
		if not await _choose("gather_patch"):
			return false
	return _check(_house().stock == [1,1,0], "Gather one regrown moss and one bark by hand")


func _make() -> bool:
	if not await _front(0):
		return false
	var before := _house().duplicate(true)
	var book = scene.adaptive_actor.hud.story_book
	await _snap("before")
	if not await _select_by_touch():
		return false
	var selector = glen.cottage.wren.picker
	var right: Vector2 = selector._paper.get_global_transform() * selector.NEXT.get_center()
	if not _check(not book.can_open() and _where("left",0,-2) and glen.card.first == "Make and place",
			"The journal yields to the preview and the charge is explicit"):
		return false
	await _snap("flower")
	_hand(right,true)
	_hand(right,false,true)
	if not _check(selector.selected == "left", "An interrupted touch cannot turn the page"):
		return false
	var pay: Vector2 = glen.card._take.get_global_rect().get_center()
	_slide(right,pay)
	if not _check(selector.selected == "left" and glen.busy() and _house() == before,
			"A drag from a perch to the payment leaf cannot pay"):
		return false
	_press(right)
	await _wait(.55)
	if not _check(_where("right",0,-2) and _house() == before,
			"The next tap with the same finger still works"):
		return false
	_slide(pay,right)
	if not _check(selector.selected == "right" and glen.busy() and _house() == before,
			"A drag from the payment leaf cannot select a different perch"):
		return false
	_press(right)
	await _wait(.55)
	_hand(pay,true)
	_press(right,4)
	await _wait(.57)
	_hand(pay,false)
	if not _check(_where("right",0,-2) and glen.busy() and _house() == before,
			"Changing the perch invalidates a held confirmation"):
		return false
	await _snap("window")
	glen.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	await _wait(.41)
	if not _check(not glen.busy() and book.can_open() and _where("",0,-2) and _house() == before,
			"Focus loss restores the world with both supplies intact"):
		return false
	if not await _select_by_touch():
		return false
	_press(right)
	await _wait(.57)
	_press(glen.card._take.get_global_rect().get_center())
	await _wait(.47)
	before.stock = [0,0,0]
	before.bark_wren = {"perch":"right","revision":1}
	await _snap("placed")
	return _check(not glen.busy() and _where("right",0,-2) and _house() == before \
		and glen.flush(), "Touch confirmation pays once and returns to the garden")


func _move_and_pack() -> bool:
	if not await _reload() or not await _front(0) or not _check(_where("right",0,-2), "Reload the paid perch"):
		return false
	if not await _choose("wren"):
		return false
	_pad(JOY_BUTTON_DPAD_LEFT)
	await _wait(.55)
	if not _check(glen.card._mode == &"pad" and glen.cottage.wren.picker._scheme == &"pad",
			"Choosing with the D-pad shows X and B on the confirmation leaves"):
		return false
	_pad(JOY_BUTTON_X)
	await _wait(.41)
	if not _check(_where("left",0,-2) and W.revision(_house()) == 2 and not glen.busy(), "Pad moves the carving for free"):
		return false
	if not await _choose("wren"):
		return false
	_tap(KEY_LEFT)
	await _wait(.54)
	if not _check(glen.card._mode == &"keys" and glen.cottage.wren.picker._scheme == &"keys",
			"Keyboard navigation restores E and Q on the confirmation leaves"):
		return false
	if not _check(_where("packed",0,-2) and W.perch(_house()) == "left", "Only the preview is packed"):
		return false
	# Leave the level mid-edit. The loaded record must remain the last paid view.
	if not await _reload() or not await _front(0) or not _check(_where("left",0,-2) \
			and W.revision(_house()) == 2, "Scene removal discarded the draft"):
		return false
	if not await _choose("wren"):
		return false
	_tap(KEY_LEFT)
	await _wait(.54)
	await _snap("packing")
	_tap(KEY_E)
	await _wait(.37)
	if not _check(_where("packed",0,-2) and W.perch(_house()) == "packed" and glen.flush(),
			"Pack a single carving with no refund") or not await _reload() or not await _front(0):
		return false
	if not _check(_where("packed",0,-2) and W.revision(_house()) == 3, "Packed survives a reload") \
			or not await _choose("wren"):
		return false
	_pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _wait(.56)
	_tap(KEY_E)
	await _wait(.39)
	return _check(_where("left",0,-2) and W.revision(_house()) == 4 and _house().stock == [0,0,0],
		"Set out the same wren after returning, even with an empty satchel")


func _relocate() -> bool:
	if not glen._commit("plant",2,"0000") or not glen._commit("share_seed",-1,"0000"):
		return false
	clock.advance_minutes(S.G.NEST.WAIT)
	if not glen._commit("take_seed") or not glen._commit("invite_home",0):
		return false
	var resident: int = _house().resident
	var plants: Array = glen.record.state.beds.duplicate(true)
	await _step(5.6)
	if not await _choose("draft"):
		return false
	for i in 4:
		_tap(KEY_DOWN)
	_tap(KEY_RIGHT)
	await _wait(.5)
	if not _check(_where("left",0,-1) and _house().turn == -2, "Turning the blueprint moves the preview only"):
		return false
	_tap(KEY_E)
	await _wait(.45)
	if not await _front(1) or not await _choose("relocate"):
		return false
	if not _check(_where("left",1,-1) and _house().site == 0, "Carving previews at the other site"):
		return false
	await _snap("move")
	_tap(KEY_Q)
	await _wait(.49)
	if not _check(_where("left",0,-1), "Cancelled relocation restores the first perch") \
			or not await _choose("relocate"):
		return false
	_tap(KEY_E)
	await _step(6.6)
	if not await _choose("visit_home"):
		return false
	await _step(2.2)
	await _snap("guest")
	_tap(KEY_Q)
	await _wait(.45)
	if not glen.flush() or not await _reload() or not await _front(1):
		return false
	return _check(_where("left",1,-1) and W.revision(_house()) == 4 and _house().resident == resident \
		and _house().stock == [0,0,0] and glen.record.state.beds == plants and not glen.busy(),
		"Reload after moving preserves friend, placement, plant records and bill")


func _visit() -> bool:
	return await _arrange() and await _try_empty() and await _gather() and await _make() \
		and await _move_and_pack() and await _relocate()
