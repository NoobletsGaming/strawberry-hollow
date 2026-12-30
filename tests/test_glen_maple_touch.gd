extends "res://tests/test_glen_rain_touch.gd"
## Try holding, turning and leaving a page at the two clocks where the
## leaves can change. A pending guess must never write a different day.
const PEEK := preload("res://features/hollow/glen/copselane/peek.gd")
const NOOK := PEEK.WAY
const SCENT := PEEK.S

func _free_again() -> bool:
	return _check(not glen.busy() and not glen.rain.nook.visit and not glen.rain.nook.pages.visible
		and glen.rain.play.hands==null and not glen.rain.play.tabs.visible and player._controls_enabled
		and scene.gameplay_camera.current,"Give back the player, controls and camera")

func _rise() -> bool:
	if not await _reach():
		return false
	clock.advance_to_hour(17.9)
	await _ready_at(NOOK.point(),PI)
	if not await _at_work(NOOK.PEEK):
		return false
	await _accept(.30)
	clock.advance_to_hour(18.1)
	await _beat(.78)
	return _free_again() and _check(not SCENT.seen(_garden()) and not _garden().has(SCENT.KEY),
		"Crossing dusk cannot silently turn a look into a meeting")

func _input_mix() -> bool:
	if not await _at_work(NOOK.PEEK):
		return false
	var p = glen.rain.play
	var point := root.get_visible_rect().size*.5
	var offset := Vector2(68.,.0)
	_finger(point,true)
	_finger(point,false,true)
	await _beat(.26)
	if not _check(p.stage==PEEK.LISTEN and p.peek.side==0 and not p.saved,"Cancelled touch leaves both leaves in place"):
		return false
	_finger(point,true)
	_drag(point,offset)
	_finger(point+offset,false)
	await _beat(.44)
	if not _check(p.peek.side==1 and p.stage==PEEK.LISTEN and not p.saved,"Swipe switches the grip without lifting"):
		return false
	_controller(JOY_BUTTON_DPAD_LEFT)
	await _beat(.24)
	if not _check(p.peek.side==0,"The pad moves back to the other stem"):
		return false
	if NOOK.side(_garden())==1:
		_finger_tap(p.tabs.centre(1))
		await _beat(.29)
	await _accept(2.33)
	if not _check(p.stage==PEEK.BROWSE and p.peek.packet==0,"Find the animal with the touch action"):
		return false
	var line: String = p.peek.packets[0]
	_finger_tap(p.tabs.centre(1))
	await _beat(.35)
	if not _check(p.peek.packet==1 and p.peek.packets[1]!=line and glen.card._mode==&"touch",
			"A second real page slides beneath my thumb"):
		return false
	var before := _garden().duplicate(true)
	await _accept(.32)
	await _snap("almost")
	glen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _beat(.53)
	if not _free_again() or not _check(before==_garden() and R.valid(_garden()),"Focus loss before the nose touches the flower writes nothing"):
		return false
	return true

func _rolled() -> bool:
	clock.advance_to_hour(23.96)
	await _wait(.42)
	if not await _at_work(NOOK.PEEK):
		return false
	var p = glen.rain.play
	if p.peek.side!=NOOK.side(_garden()):
		_controller(JOY_BUTTON_DPAD_RIGHT)
		await _beat(.38)
	await _accept(2.44)
	if not _check(p.stage==PEEK.BROWSE,"Still awake just before midnight"):
		return false
	await _accept(.24)
	clock.advance_minutes(5.)
	await _beat(.73)
	if not _free_again() or not _check(not _garden().has(SCENT.KEY) and not SCENT.awake(_garden()),
			"A new day never signs yesterday's offer"):
		return false
	return true

func _last_answer() -> bool:
	clock.advance_to_hour(19.34)
	await _beat(1.02)
	if not await _at_work(NOOK.PEEK):
		return false
	var p = glen.rain.play
	if p.peek.side!=NOOK.side(_garden()):
		_finger_tap(p.tabs.centre(1))
		await _beat(.29)
	_finger_tap(root.get_visible_rect().size*.5)
	await _beat(2.38)
	if not _check(p.stage==PEEK.BROWSE,"Reenter on a new evening"):
		return false
	_controller(JOY_BUTTON_RIGHT_SHOULDER)
	await _beat(.47)
	var offered: String = p.peek.packets[p.peek.packet]
	await _accept(1.02)
	if not _check(p.peek.packet==1 and p.saved and p.peek.touch_gap<=.004 and SCENT.today(_garden()),
			"Controller and screen agree on which flower was offered"):
		return false
	var before: Dictionary = _garden().maple_walk.duplicate(true)
	await _back()
	return _free_again() and _check(_garden().maple_walk==before and SCENT.first(_garden()).code==offered
			and R.valid(_garden()),"Leaving during the answer preserves the first flower exactly once")

func _visit() -> bool:
	if not await _rise() or not await _input_mix() or not await _rolled():
		return false
	return await _last_answer()
