extends "res://tests/test_glen_walk.gd"
## A hand-woven chair cover belongs to the same adventure as the flowers.
## Use the normal HUD and inputs, then open both versions of that day.
const PLAN := preload("res://features/hollow/morning/journey_record.gd")
const WAY := [Vector2(26.75,31.16),Vector2(17.63,30.86),Vector2(13.92,31.23),
	Vector2(11.81,32.39),Vector2(11.86,33.85)]


func _pad(which: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 3
	event.button_index = which
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _pick(slot: int, cancel: bool) -> void:
	var card: Control = day.loom.sampler
	var event := InputEventScreenTouch.new()
	event.index = 5
	event.position = card.get_global_transform_with_canvas() * card._bounds[slot].get_center()
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	event.canceled = cancel
	root.push_input(event, true)


func _shot(_mark: String) -> void:
	pass


func _book(expected: String) -> bool:
	var guide = scene.thoughts
	guide.refresh()
	var entries: Array = guide.model().memories.filter(func(row): return row.id == "my_weaving")
	var tasks: Array = guide.list.filter(func(row): return row.id == "loom")
	var marks: Array = guide.field.model(guide.list, guide.current).marks.filter(func(row): return row.id == "loom")
	if expected == "unseen":
		return _check(marks.is_empty() and tasks.is_empty() and entries.is_empty(), "The unknown workshop stays off the page")
	if marks.size() != 1 or marks[0].stage != "visited":
		return _check(false, "One place for the frame on this map")
	if expected == "found":
		return _check(tasks.size()==1 and not tasks[0].main and marks[0].track=="loom" and entries.is_empty(), "A sketch and an invitation, no invented cloth")
	return _check(tasks.is_empty() and marks[0].track=="" and entries.size()==1 and entries[0].code==expected \
		and entries[0].sketch.is_valid() and "Rosehip diamonds" in entries[0].words \
		and ("Sage herringbone" in entries[0].words)==expected.ends_with(",5"), "Exactly the cloth on this page " + expected)


func _start_piece() -> bool:
	if not day.armed:
		print("HERE ", path.local_feet, " beat=",day.beat," away=", day.away," offer=",day.loom._offering,
			" maker=", day.maker.active, " rounds=", day.rounds.active, " dialog=", day.reply.first, " busy=", glen.busy())
	if not _check(day.armed and day.loom.handles(), "There is an invitation on the path"):
		return false
	_tap(KEY_E)
	await _wait(.65)
	if not _check(day.loom.active() and day.loom.bench.view().phase == &"choose" and day.loom.sampler.visible \
			and not player._controls_enabled and scene.sequence_camera.current and not scene.book.can_open(),
			"The frame borrows hands, lens and shortcuts together"):
		return false
	return true


func _four() -> bool:
	var bench = day.loom.bench
	var code: int = bench.view().code
	for i in 4:
		_tap(KEY_E)
		await _wait(.29)
		_tap(KEY_E)
		_tap(KEY_RIGHT)
		await _wait(.185)
		await _shot("pull%d" % i)
		if not _check(bench.view().phase == &"pull" and bench.view()["pass"] == i and bench.view().code == code,
				"One pull, even after another tap"):
			return false
		await _wait(.68)
	return _check(bench.ready_to_finish() and day.armed, "Four passes, then choose what to keep")


func _visit() -> bool:
	if not _fixture() or not await _reload(): return false
	if not _check(is_instance_valid(day.loom) and not scene.trip.read().has("weaving")
			and not day.loom.seat.visible, "An older garden has no imaginary seat covers"):
		return false
	if not _book("unseen"): return false
	var record: Dictionary = scene.trip.read()
	for bad in [{"stool":-1,"rack":3.22},{"stool":"1","rack":1},{"stool":24,"rack":1},
			{"stool":1,"rack":-2},{"rack":1},{"stool":false,"rack":3}]:
		record["weaving"] = bad
		if PLAN.check(record) == "": return _check(false, "Reject an invalid weave")
	if not await _walk(OUT + WAY): return false
	if not _book("found"): return false
	await _shot("walk")
	if not await _start_piece(): return false
	await _shot("pick")
	_pick(4, true)
	_tap(KEY_RIGHT)
	if not _check(day.loom.bench.view().code == 3, "A cancelled touch did not change the dye"): return false
	_pad(JOY_BUTTON_DPAD_DOWN)
	_tap(KEY_E)
	await _wait(.44)
	if not _check(not scene.album.slots.manual(1, "Unfinished"), "An unfinished row cannot replace a save"): return false
	_pad(JOY_BUTTON_B)
	await _wait(1.28)
	if not _check(not day.loom.active() and player._controls_enabled and not scene.trip.read().has("weaving") \
			and scene.gameplay_camera.current and not scene.adaptive_actor.hud._world_modal,
			"Backing out leaves both places and controls intact"): return false
	if not await _start_piece(): return false
	_pick(2, false)
	_pick(4, false)
	await _wait(.4)
	if not _check(day.loom.bench.view().code == 7, "Rosehip diamonds selected by touch"): return false
	await _shot("diamonds")
	if not await _four(): return false
	await _shot("choice")
	# A failed save must not remove the opportunity to try again.
	scene.trip._busy = true
	_tap(KEY_E)
	await _wait(.32)
	scene.trip._busy = false
	if not _check(day.loom.bench.ready_to_finish() and not day.loom.seat.visible
			and day.loom._problem and not scene.trip.read().has("weaving"),
			"An unavailable save leaves the work in her hands"): return false
	_tap(KEY_E)
	await _wait(.92)
	if not _check(day.loom.seat.visible and scene.trip.read().weaving == {"stool":7,"rack":-1}
			and scene.album.slots.manual(1, "The first seat"), "The stool belongs to this day"): return false
	if not _book("7,-1"): return false
	await _shot("kept")
	await _wait(2.32)
	if not await _start_piece(): return false
	_tap(KEY_RIGHT)
	_tap(KEY_UP)
	if not await _four(): return false
	_pad(JOY_BUTTON_DPAD_DOWN)
	await _wait(.34)
	await _shot("rack")
	_pad(JOY_BUTTON_X)
	await _wait(1.11)
	var both := {"stool":7, "rack":5}
	if not _check(scene.trip.read().weaving == both and day.loom.bench.record() == both,
			"The sage herringbone does not replace my rosehip seat"): return false
	if not _book("7,5"): return false
	await _shot("memory")
	var homebound := WAY.slice(0,4)
	homebound.reverse()
	if not await _walk(homebound + BED): return false
	await _shot("room")
	if not _check(day.armed, "The pillow still offers sleep"): return false
	var wake := int(clock.day)
	_tap(KEY_E)
	for i in 82:
		scene.advance(.16)
		if day.beat == &"morning": break
	await _wait(.51)
	if not _check(int(clock.day) == wake + 1 and day.loom.bench.record() == both and scene.album.slots.manual(2, "A second morning"),
			"Both weaves survived the night"): return false
	if not scene.album.slots.activate(1) or not await _reload(): return false
	if not _check(day.loom.seat.visible and day.loom.bench.record() == {"stool":7, "rack":-1}
			and path.local_feet.distance_to(day.loom.HERE) < .32 and int(clock.day) == wake,
			"That first page reopens outside the frame without a later gift"): return false
	if not _book("7,-1"): return false
	if not scene.album.slots.activate(2) or not await _reload(): return false
	if not _book("7,5"): return false
	return _check(day.loom.bench.record() == both and int(clock.day) == wake+1 and day.loom.seat.visible,
			"The next page has both finished designs")
