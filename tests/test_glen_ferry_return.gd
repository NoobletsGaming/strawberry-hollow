extends "res://tests/test_glen_ferry_visit.gd"
## An interrupted day and a second morning use the existing home, scheduler
## and plant age. There is no deadline on delivery.

func _visit() -> bool:
	if not await _reach():
		return false
	if not glen._commit("pinch_shoot",2,"0000") or not glen._commit("lift_shoot",2):
		return _check(false,"Prepare a rooted shoot")
	await _wait(.4)
	var cutting: Dictionary = _ferry().tray[0].duplicate(true)
	var day0: int = clock.day
	await _ready_at(Vector3(29.42,2.20,-35.18),.0)
	if not _check(not glen.ferry.yoke.visible and glen.flush(),"The little traveller is safe in Sunrise"):
		return false
	if not _check(scene.trip.sleep_to_morning(true),"Sleep with the cutting still in hand"):
		return false
	glen.after_sleep()
	if not _check(glen.flush() and clock.day == day0+1,"Write the new morning in the same adventure"):
		return false
	if not await _reload():
		return false
	if not _check(_ferry().tray == [cutting] and not glen.ferry.yoke.visible \
			and F.age(cutting,_garden().minute) == SHORE.G.bloom_age(),"One night in water has opened the same flower"):
		return false
	await _ready_at(glen.POINTS[1]+Vector3(.0,.02,.79),.0)
	var h = glen.ferry.yoke
	if not _check(h.visible and h.pot_count() == 1 and h._hands.active \
			and h._hands.grip_distance < .045,"Reopen the tray with its original grip"):
		return false
	if not _check(not glen._commit("plant_out",1,cutting.tag+1) and not glen._commit("plant_out",0,cutting.tag) \
			and _ferry().tray == [cutting],"A stale selection and a full bed both leave it intact"):
		return false
	await _wait(.31)
	if not await _choose("plant_out"):
		return false
	if not _check(_garden().beds[1].tag == cutting.tag and SHORE.G.mature(_garden().beds[1]) and _ferry().tray.is_empty(),
			"After sleeping Chibi can still plant a healthy cutting"):
		return false
	if not await _reload():
		return false
	return _check(_garden().beds[1].tag == cutting.tag and _ferry().tray.is_empty() \
			and not _garden().beds[1].is_empty() and R.valid(_garden()),"A second reload cannot clone a flower")
