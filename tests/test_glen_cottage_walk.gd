extends "res://tests/test_glen_walk.gd"
## Plan with physical controls and cross the Glen with an armful of leaves.
const S := preload("res://features/hollow/glen/sites.gd")

func _snap(_label: String) -> void:
	pass

func _step(t: float) -> void:
	for i in ceili(t/.06):
		scene.advance(.06)
	await _wait(.14)

func _front(index: int) -> bool:
	var frame := S.design_frame(index,0)
	path.at_mark(frame*Vector3(.02,.04,1.19),frame.basis.get_euler().y)
	await _wait(.66)
	return _check(glen.zone == "site%d-"%index,"Stake %s at %s / %s" % [index,path.local_feet,glen.zone])

func _stock() -> bool:
	for i in [1,0,2]:
		var delta := [Vector3(-1,.04,0),Vector3(1,.04,0),Vector3(0,.04,-1.12)]
		var pos: Vector3 = S.PATCH[i]+delta[i]
		path.at_mark(pos,atan2(delta[i].x,delta[i].z))
		await _wait(.58)
		await _snap("gather")
		if not await _choose("gather_patch") or not _check(glen.record.state.house.cut[i] >= 0 and not S.M.available(glen.record.state,i),"Left the roots in place"):
			return false
	return true

func _visit() -> bool:
	if not _fixture() or not await _reload() or not await _front(1):
		return false
	var c = glen.cottage
	await _snap("stake")
	if not await _choose("draft"):
		return false
	await _snap("blueprint")
	_tap(KEY_RIGHT)
	await _wait(.39)
	await _snap("bell")
	if not _check(c.plans.visible and c.plans.plan.roof == 1 and c.house._roof_kind == 1,"Step through an actual plan"):
		return false
	_tap(KEY_Q)
	await _wait(.51)
	if not _check(not c._edit and glen.record.state.house.site < 0 and not c.house.visible and not glen.busy(),"Cancel without any construction or material cost"):
		return false
	if not await _choose("draft"):
		return false
	_tap(KEY_LEFT)
	await _wait(.45)
	for i in 3:
		_tap(KEY_DOWN)
	_tap(KEY_LEFT)
	await _step(.56)
	await _snap("lining")
	_tap(KEY_DOWN)
	_tap(KEY_LEFT)
	_tap(KEY_DOWN)
	_tap(KEY_RIGHT)
	await _step(.64)
	await _snap("moss")
	var plan: Dictionary = c.plans.plan.duplicate(true)
	if not _check(plan.roof == 2 and plan.turn == 0 and plan.moss == 1 and plan.line == "1111","The new roof, moss, orientation and dye all reach the preview %s" % plan):
		return false
	_tap(KEY_E)
	await _wait(.47)
	if not _check(not glen.busy() and glen.record.state.house.site == 1 and S.M.choice(glen.record.state) == plan,"Keep the plan before gathering"):
		return false
	if not await _stock():
		return false
	await _wait(.57)
	await _snap("leaves")
	if not _check(c.bundle.visible and c.bag.visible and c.hands.grip_distance < .052 and glen.record.state.house.carry,"Both palms hold the binding, error %s" % c.hands.grip_distance):
		return false
	if not await _walk([Vector2(39,35.2),Vector2(39.0,38.5),Vector2(38.10,40.57)]):
		return false
	await _snap("load")
	if not _check(glen.zone == "site1-" and glen.record.state.house.carry and c.bundle.visible,"Carry the load to the chosen spot"):
		return false
	if not await _choose("put_down") or not _check(not c.bundle.visible and S.M.supplied(glen.record.state),"Only the large bundle had to be set down"):
		return false
	if not await _choose("satchel"):
		return false
	await _step(.42)
	await _snap("satchel")
	_tap(KEY_Q)
	await _wait(.56)
	if not await _choose("start_home","together") or not _check(c.crew.visible and c.crew._active and glen.record.state.house.built == 1,"Shared work begins on Chibi’s floor"):
		return false
	await _step(.93)
	if not await _choose("visit_home"):
		return false
	await _snap("team")
	clock.advance_minutes(S.M.STEP+1)
	await _step(1.46)
	await _snap("team2")
	_tap(KEY_Q)
	await _wait(.42)
	if not _check(glen.record.state.house.built == 2 and glen.flush(),"Ready for the roof when I leave"):
		return false
	if not await _reload() or not await _front(1):
		return false
	c = glen.cottage
	if not _check(c.crew._active and c.house._progress == 2.0,"They’re still working on that roof"):
		return false
	clock.advance_minutes(S.M.STEP)
	await _step(2.0)
	if not _check(glen.record.state.house.built == 3 and not c.crew._active and S.M.choice(glen.record.state) == plan,"Finished plan with the same dye and window after a reload"):
		return false
	await _snap("finished")
	if not await _choose("visit_home"):
		return false
	await _step(.44)
	await _snap("bed")
	_tap(KEY_Q)
	await _wait(.46)
	if not await _choose("sew_pocket") or not _check(glen.record.state.house.pockets == 1 and c.bag._tier == 1,"The new seam holds more of each small thing"):
		return false
	if not await _front(0) or not await _choose("relocate"):
		return false
	await _snap("other")
	_tap(KEY_E)
	await _wait(.56)
	var door: Vector3 = S.PLOTS[0]
	return _check(glen.record.state.house.site == 0 and glen.safe_point(door).distance_to(door) > .85 and glen.safe_point(S.PLOTS[1]).distance_to(S.PLOTS[1]) < .10 and c.solid.position == door,"Only the new location is solid")
