extends "res://tests/test_glen_ferry_visit.gd"
## Both banks use the same cast and tagged flowers as the shore service.
const TRIP := preload("res://features/hollow/glen/reed_ride.gd")

func _post(index: int) -> bool:
	var frame := SHORE.LANE.shore_pose(index)
	await _ready_at(frame.origin,frame.basis.get_euler().y)
	return _check(_ferry().posts[index]>=0 and glen.safe_point(frame.origin).distance_to(frame.origin)<.08,
		"A safe dry landing "+str(index))

func _tagged() -> bool:
	return _ferry().aboard.size()==2 and _ferry().aboard[0].tag==first_tag and _ferry().aboard[1].tag==second_tag

func _load() -> bool:
	# Both source packets are already available. The cargo and flag are
	# the same transactions exercised by the ordinary loading scene.
	if not await _reach():
		return false
	for step in [["pinch_shoot",0,"0000"],["lift_shoot",1,""],["lift_shoot",0,""]]:
		if not glen._commit(step[0],step[1],step[2]):
			return _check(false,"Seed tray "+str(step)+" "+glen._brief)
	if not await _post(F.EAST):
		return false
	if not _check(not SHORE.can_ride(_garden(),0),"Set down both cuttings first"):
		return false
	first_tag = _ferry().tray[0].tag
	second_tag = _ferry().tray[1].tag
	if not glen._commit("put_aboard",0) or not glen._commit("mark_bow",0,{"emblem":1,"pigment":""}):
		return _check(false,"Tie pots aboard "+glen._brief)
	await _beat(.41)
	return _check(_tagged() and SHORE.can_ride(_garden(),0) and not SHORE.can_ride(_garden(),1),
		"Two on the reed, only one place to board")

func _pose_ok(label: String) -> bool:
	var ride = glen.ferry.play.ride
	if not _check(ride.active and ride.seated>.999 and is_instance_valid(ride.actor) and ride.saddle.visible,
			"One visible rider "+label):
		return false
	var errors: Dictionary = ride.actor.contact_errors()
	print("RIDER ",label," t=",glen.ferry.t," seat=",ride.hip.origin," errors=",errors)
	if errors.is_empty():
		return _check(false,"No pose observations")
	return _check(errors.hip<.001 and errors.soles.length()<.007 and errors.hands.length()<.002,
		"Hips, boots and palms follow the moving leaf")

func _sit() -> bool:
	if not await _go("ride_reed"):
		return false
	var play = glen.ferry.play
	await _snap("ramp")
	await _answer_on(KEY_E,.74)
	await _snap("cross")
	if not _check(play.stage==TRIP.BOARD and not F.moving(_garden()) and not glen.flush(),"The boat waits"):
		return false
	await _beat(.86)
	await _snap("turn")
	await _beat(1.13)
	await _snap("sit")
	return _check(play.stage==TRIP.READY and glen.card.armed and not F.moving(_garden()),
		"The passenger can still step out") and _pose_ok("seated")

func _untie() -> bool:
	await _answer_on(KEY_E,.55)
	start = _ferry().cast
	return _check(start==_garden().minute and F.moving(_garden()) and glen.busy() and not glen.flush(),
		"Existing boat clock and one paid-out line")

func _mid() -> bool:
	var play = glen.ferry.play
	clock.world_minutes = float(start)+3.56
	await _beat(.29)
	await _snap("drift")
	if not _pose_ok("drift"):
		return false
	await _answer_on(KEY_E,.3)
	await _snap("wave")
	if not _check(play.ride.wave>.76 and _ferry().cast==start and not player._controls_enabled,
		"A wave on deck leaves the trip unchanged"):
		return false
	clock.world_minutes = float(start)+7.48
	await _beat(1.04)
	await _snap("willow")
	return _pose_ok("willow")

func _dock(bank: int) -> bool:
	clock.world_minutes = float(start+F.DRIFT)
	await _beat(.61)
	await _snap("meet")
	var play = glen.ferry.play
	if not _check(play.stage==TRIP.LAND and glen.busy() and not player._controls_enabled,
		"Wait on the reed until both feet are on land"):
		return false
	await _beat(.66)
	await _snap("step")
	await _beat(.58)
	await _snap("step2")
	await _beat(.54)
	await _snap("fern")
	await _beat(1.41)
	await _snap("shore")
	var here := SHORE.mark(bank)
	return _check(not glen.busy() and not play.ride.active and not play.ride.ramp.visible \
		and not play.ride.saddle.visible and play.ride.actor==null and player._controls_enabled \
		and scene.gameplay_camera.current and day.garden.hands._pivot.visible and F.at(_garden(),bank) \
		and path.local_feet.distance_to(here)<.11 and glen.flush(),"Player releases onto a legal dry bank "+str(path.local_feet))

func _visit() -> bool:
	if not await _load() or not await _sit() or not await _untie() or not await _mid() or not await _dock(F.WEST):
		return false
	if not _check(_tagged() and F.waiting(_garden())=="1101" and _ferry().posts[F.WEST]>=0,
		"Discover the new shore with both plants and one inherited seed"):
		return false
	if not await _parcel() or not await _sit() or not await _untie() or not await _mid() or not await _dock(F.EAST):
		return false
	if not _check(_tagged() and F.waiting(_garden())=="" and R.valid(_garden()),"The same two cuttings return"):
		return false
	if not await _reload() or not await _post(0):
		return false
	return _check(_tagged() and F.at(_garden(),0) and not glen.busy(),"One return journey survives a new visit")
