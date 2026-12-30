extends "res://tests/test_glen_rain_visit.gd"
## One outing, three input modes. Test real tabs, swipe, interrupted touches
## and the hatched buttons, including cancel while Chibi is folding the bow.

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

func _drag(from: Vector2,offset: Vector2,id := 3) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.relative = offset
	event.position = from+offset
	root.push_input(event,true)

func _try_stone() -> bool:
	await _spot(HOLLOW.STONE,-1.52)
	if not await _at_work("turn_pebble"):
		return false
	var play = glen.rain.play
	var point := root.get_visible_rect().size*.5
	_finger(point,true)
	_finger(point,false,true)
	await _beat(.47)
	if not _check(play.water.dial==0 and play.mode=="turn_pebble" and play.stage==0,
		"A cancelled touch leaves the stone alone"):
		return false
	var offset := Vector2(48,0)
	_finger(point,true)
	_drag(point,offset)
	_finger(point+offset,false)
	await _beat(.44)
	await _snap("swipe")
	if not _check(play.water.dial==1 and play.stage==0 and _rain().turn==0 and not play.saved,
		"Swipe to preview without engaging the stone"):
		return false
	_controller(JOY_BUTTON_DPAD_LEFT)
	await _beat(.34)
	_controller(JOY_BUTTON_LEFT_SHOULDER)
	await _beat(.35)
	if not _check(play.water.dial==-1,"The pad and shoulder each move a single notch"):
		return false
	_finger_tap(play.tabs.centre(-1))
	await _beat(.47)
	if not _check(play.water.dial==-2 and _rain().turn==0,"Touch the last notch"):
		return false
	await _accept(.83)
	await _snap("lock")
	if not _check(play.saved and _rain().turn==-2 and _rain().wet==[6,6],"One turn with no extra water"):
		return false
	await _back()
	return _check(not glen.busy() and not play.tabs.visible and play.hands==null,"Released at the bank")

func _try_boat() -> bool:
	await _spot(HOLLOW.WATCH,-1.6)
	if not await _at_work("fold_skiff"):
		return false
	var play = glen.rain.play
	await _accept(.48)
	if not _check(play.stage==ACT.EMBLEM,"Finger selects the paper"):
		return false
	_controller(JOY_BUTTON_RIGHT_SHOULDER)
	await _beat(.4)
	var point := root.get_visible_rect().size*.53
	_finger(point,true)
	_finger(point,false,true)
	await _beat(.42)
	if not _check(play.stage==ACT.EMBLEM and play.paper.emblem==1,"A cancelled stamp stays a preview"):
		return false
	_finger_tap(point)
	await _beat(.48)
	if play.stage==ACT.COLOUR:
		await _accept(.43)
	if not _check(play.stage==ACT.FOLD and play.paper.folds==0 and glen.card._mode==&"touch",
			"Tap the paper once to start folding"):
		return false
	await _snap("stamp")
	if not _check(glen.pen.sites.size()==1 and glen.pen._ready_for_touch,"One clear place to fold"):
		return false
	_finger_tap(glen.pen.sites[0])
	await _beat(.58)
	if not _check(play.paper.folds==1 and play.stage==ACT.FOLD,"One crease from one finger"):
		return false
	await _snap("pinch")
	await _back()
	return _check(not glen.busy() and _rain().cast==-1 and _rain().sketch.is_empty() and
		not glen.rain.boat.visible and not glen.pen.visible and not glen.rain.desk.visible,
		"Unfinished paper can go back in the case")

func _visit() -> bool:
	return await _ready_paper() and await _try_stone() and await _try_boat()
