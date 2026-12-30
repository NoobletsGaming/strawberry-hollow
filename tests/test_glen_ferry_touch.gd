extends "res://tests/test_glen_ferry_visit.gd"
## Exercise one-pot, touch and gamepad. Canceled touches cannot cast
## off, and only the dyes already made at the press can mark the pennant.

func _finger(point: Vector2, down: bool, cancelled := false, id := 3) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	event.canceled = cancelled
	root.push_input(event,true)

func _finger_tap(point: Vector2) -> void:
	_finger(point,true)
	_finger(point,false)

func _controller(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func _accept(dwell := .48) -> void:
	_finger_tap(glen.card._take.get_global_rect().get_center())
	await _beat(dwell)

func _back() -> void:
	_finger_tap(glen.card._back.get_global_rect().get_center())
	await _beat(.47)

func _in_cups() -> bool:
	var yard = glen.ferry
	var life: Dictionary = glen.ambient_status()
	if not _check(life.outdoor and not life.quiet and life.dominant == &"woodland" \
			and glen.season_index() == SHORE.G.season(_garden()),"World life at the nursery"):
		print(life," cutaway ",day.cutaway," awake ",day.awake," busy ",path._busy()," controls ",player._controls_enabled)
		return false
	await _accept(.93)
	if not _check(glen.mode == "tend_cups" and glen.ambient_status().quiet and glen.pen.sites.size()==3 \
			and glen.card._mode == &"touch","First finger opens all three working sites"):
		return false
	await _snap("cups")
	var gardener = yard.play.gardener
	var tabs = yard.play.tabs
	_finger_tap(glen.pen.sites[2])
	await _beat(.42)
	if not _check(gardener.slot == 2,"Select the right-most real cup"):
		return false
	_finger(tabs.centre(-1),true)
	_finger(tabs.centre(-1),false,true)
	await _beat(.32)
	if not _check(gardener.slot == 2,"A cancelled turn leaves the right cup selected"):
		return false
	_finger_tap(tabs.centre(-1))
	await _beat(.38)
	if not _check(gardener.slot == 1 and glen.pen._next == 1,"Turn back to the centre on the slip"):
		return false
	_controller(JOY_BUTTON_RIGHT_SHOULDER)
	await _beat(.31)
	if not _check(gardener.slot == 2,"Controller shoulder changes the site"):
		return false
	_controller(JOY_BUTTON_DPAD_LEFT)
	await _beat(.35)
	await _accept(.75)
	if not _check(_ferry().tray.size() == 1 and _ferry().cups[1].is_empty(),"Touch lifts one cutting"):
		return false
	first_tag = _ferry().tray[0].tag
	await _accept()
	await _snap("return")
	await _accept(.76)
	if not _check(_ferry().tray.is_empty() and _ferry().cups[1].tag == first_tag,"Set that cutting back on its roots"):
		return false
	await _accept(.73)
	await _back()
	return _check(not glen.busy() and yard.yoke.visible and _ferry().tray[0].tag == first_tag,"Carry one pot on foot")

func _loading() -> bool:
	await _ready_at(SHORE.mark(0),-PI*.5)
	if not _check(glen.ambient_status().dominant == &"stream","Hear the stream at the landing"):
		return false
	await _accept(.94)
	if not _check(glen.mode == "load_pots" and glen.pen.sites.size()==1,"The vacant boat has a single cradle"):
		return false
	var point: Vector2 = glen.pen.sites[0]
	_finger(point,true)
	await _beat(.34)
	_finger(point,false,true)
	await _beat(.76)
	if not _check(glen.ferry.play.stage == 0 and _ferry().aboard.is_empty() and _ferry().tray[0].tag == first_tag,
			"Lost touch does not hand over a cutting"):
		return false
	_finger_tap(glen.pen.sites[0])
	await _beat(.56)
	await _snap("handover")
	await _beat(.89)
	await _snap("one")
	if not _check(_ferry().tray.is_empty() and _ferry().aboard.size() == 1 and _ferry().aboard[0].tag == first_tag,
			"Release on the same sling to load"):
		return false
	await _back()
	return _check(not glen.busy() and glen.ambient_status().outdoor and not glen.ambient_status().quiet,
		"Closing hands the soundscape back to the host")

func _colours() -> bool:
	if not _check(glen._commit("notice_press") and glen._commit("gather_sprig",-1,"lilac") \
			and glen._commit("dye_ribbon",-1,"lilac"),"Known lilac dye"):
		return false
	if not await _go("trim_flag"):
		return false
	_controller(JOY_BUTTON_LEFT_SHOULDER)
	await _beat(.26)
	_controller(JOY_BUTTON_X)
	await _beat(.56)
	if not _check(glen.ferry.play._dyes == ["","lilac"] and glen.ferry.play._emblem == 2 \
			and glen.ferry.play.stage == 1,"Only the dye made by the player appears"):
		return false
	_finger_tap(glen.ferry.play.tabs.centre(1))
	await _beat(.39)
	await _snap("lilac")
	await _accept(1.88)
	if not _check(_ferry().pigment == "lilac" and _ferry().emblem == 2 and not glen.busy(),"Tie violet and a flower"):
		return false
	if not await _go("untie_boat"):
		return false
	var knot: Vector2 = glen.pen.sites[0]
	_finger(knot,true)
	var move := InputEventScreenDrag.new()
	move.index = 3
	move.position = knot+Vector2(-131,44)
	root.push_input(move,true)
	_finger(knot,false)
	await _beat(.51)
	if not _check(_ferry().cast == -1 and glen.ferry.play.stage == 0,"A drag away from the knot cancels"):
		return false
	_finger_tap(glen.pen.sites[0])
	await _beat(.44)
	if not _check(F.moving(_garden()) and _ferry().pair.is_empty() and _ferry().gift == "1111","One pot travels without a spare seed"):
		return false
	_controller(JOY_BUTTON_B)
	await _beat(.46)
	return _check(not glen.busy() and _ferry().aboard[0].tag == first_tag,"Leave without waiting, one pot still aboard")

func _visit() -> bool:
	return await _reach() and await _in_cups() and await _loading() and await _colours()
