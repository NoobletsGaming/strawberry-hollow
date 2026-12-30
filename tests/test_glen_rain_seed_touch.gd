extends "res://tests/test_glen_rain_touch.gd"
## Keep a preview and a live seed separate when a touch is lost. The real
## clock can also open a flower while the seed slip is in the player's hand.
const KN := preload("res://features/hollow/glen/rain/sill_play.gd")

func _seeds() -> bool:
	var stamp := [0,"0000",1,""]
	if not glen._commit("rain_launch",0,stamp):
		return false
	var cast_at: int = _rain().cast
	clock.world_minutes = cast_at+W.TOW+.13
	await _beat(.24)
	if not glen._commit("rain_greet",0,cast_at) or not glen._commit("rain_bank",0):
		return false
	await _beat(.46)
	if not await _at_work("tend_sill"):
		return false
	var p = glen.rain.play
	var bed = glen.rain.margins
	var point := root.get_visible_rect().size*.5
	var offset := Vector2(51,0)
	var a: String = bed._line
	_finger(point,true)
	_finger(point,false,true)
	await _beat(.41)
	if not _check(p.stage==KN.BROWSE and p.margin.cursor==0 and not _garden().has(W.SILL.KEY),"A cancelled touch cannot plant a preview"):
		return false
	_finger(point,true)
	_drag(point,offset)
	_finger(point+offset,false)
	await _beat(.39)
	await _snap("slide")
	if not _check(p.margin.cursor==1 and p.stage==KN.BROWSE and bed._line!=a and not p.saved,"A swipe chooses one line"):
		return false
	_controller(JOY_BUTTON_DPAD_LEFT)
	await _beat(.32)
	if not _check(p.margin.cursor==0 and bed._line==a,"Controller returns to the selected packet"):
		return false
	_finger_tap(p.tabs.centre(1))
	await _beat(.36)
	if not _check(p.margin.cursor==1 and glen.card._mode==&"touch","The right-hand arrow turns the packet"):
		return false
	await _accept(.19)
	if not _check(p.stage==KN.REACH and bed.grain.visible and not _garden().has(W.SILL.KEY),"Seed in the hand before planting"):
		return false
	await _snap("inhand")
	glen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _beat(.28)
	if not _check(not glen.busy() and not bed.grain.visible and bed._choice<0 and not _garden().has(W.SILL.KEY)
		and player._controls_enabled and scene.gameplay_camera.current,"On focus loss, give back the untouched bank and runner"):
		return false
	if not await _at_work("tend_sill"):
		return false
	_finger_tap(point)
	await _beat(.89)
	if not _check(p.saved and W.SILL.at(_garden(),0).line==a and W.SILL.revision(_garden(),0)==1,
		"One touch, one plant after contact"):
		return false
	glen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _beat(.48)
	if not _check(not glen.busy() and W.SILL.at(_garden(),0).line==a and not bed.grain.visible,
		"Focus change after contact keeps exactly one seed"):
		return false
	if not glen._commit("rain_bowl") or not glen._commit("rain_tip",0):
		return false
	var wet: int = _rain().pour
	# The real start route selected the daisy at seven. Eight minutes
	# of growth produce a closed bud until its own eight o'clock opening.
	var morning := floori(wet/1440.0)*1440+480
	if not _check(a=="4444" and wet+W.SILL.UNFURL<morning,
		"The early daisy has time to grow before the day warms"):
		return false
	clock.world_minutes = wet+W.SILL.UNFURL+.14
	await _beat(.23)
	if not _check(not W.SILL.ready(_garden(),0) and not W.SILL.opens(a,0,_garden().minute),
		"A grown daisy still waits for its warm hour"):
		return false
	clock.world_minutes = morning-.14
	await _beat(.44)
	if not await _at_work("tend_sill"):
		return false
	_controller(JOY_BUTTON_RIGHT_SHOULDER)
	await _beat(.27)
	var preview: String = bed._line
	var old: int = p.margin.choices.size()
	if not _check(preview!="" and preview!=a and not p.margin._dust_offered,"A different seed while the first bud is opening"):
		return false
	clock.world_minutes = morning+.14
	await _beat(.4)
	print("PREVIEW ",a," -> ",preview," at ",_garden().minute," held ",bed._line," cursor ",p.margin.cursor," of ",p.margin.choices.size()," brush ",p.margin._dust_offered)
	await _snap("clock")
	if not _check(p.margin.choices.size()==old+1 and p.margin._dust_offered and p.margin.cursor==2
		and bed._line==preview and W.SILL.at(_garden(),0).line==a,"The brush appears without moving the preview to another seed"):
		return false
	await _accept(.46)
	if not _check(p.stage==KN.CHECK and W.SILL.at(_garden(),0).line==a,"The new choice is still a preview"):
		return false
	await _back()
	return _check(not glen.busy() and bed._choice<0 and W.SILL.at(_garden(),0).line==a and _garden().brush==""
		and W.SILL.print_at(_garden(),0).is_empty() and R.valid(_garden()),"Back keeps the previous flower without a print or pollen")

func _visit() -> bool:
	return await _ready_paper() and await _seeds()
