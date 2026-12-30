extends "res://tests/test_glen_ferry_touch.gd"
## Empty and loaded trips share a clock, but only pollen and real flowers
## can call the little guest. Use the actual touch and gamepad buttons.

const TOUR := preload("res://features/hollow/glen/reed_ride.gd")

func _empty_post(which: int) -> bool:
	var bank := SHORE.LANE.shore_pose(which)
	await _ready_at(bank.origin,bank.basis.get_euler().y)
	return _check(_ferry().aboard.is_empty() and SHORE.can_ride(_garden(),which),
		"A bare boat can carry a passenger")

func _bare_seat() -> bool:
	if not await _go("ride_reed"):
		return false
	var play = glen.ferry.play
	var p: Vector2 = glen.card._take.get_global_rect().get_center()
	_finger(p,true)
	_finger(p,false,true)
	await _beat(.31)
	if not _check(play.stage==TOUR.APPROACH and not F.moving(_garden()),"Lift a finger without stepping aboard"):
		return false
	await _accept(.63)
	if not _check(play.stage==TOUR.BOARD and not player._controls_enabled and glen.ambient_status().quiet,
		"A deliberate tap starts the step"):
		return false
	await _beat(2.24)
	var knot: Vector2 = glen.card._take.get_global_rect().get_center()
	_finger(knot,true)
	_finger(knot,false,true)
	await _beat(.36)
	return _check(play.stage==TOUR.READY and glen.busy() and not F.moving(_garden()),
		"A cancelled touch never releases the rope")

func _release_empty() -> bool:
	_controller(JOY_BUTTON_X)
	await _beat(.49)
	start = _ferry().cast
	if not _check(F.moving(_garden()) and glen.ferry.play.stage==TOUR.DRIFT and glen.ferry.play.ride.active,
		"Controller releases the rope once"):
		return false
	clock.world_minutes = float(start)+3.25
	await _beat(.32)
	await _accept(.34)
	return _check(glen.ferry.play.ride.wave>.7 and _ferry().first<0 and F.waiting(_garden())=="" \
		and not glen.ferry.guide.visible and _ferry().cast==start,"Wave at a reflection without earning a seed")

func _visit() -> bool:
	if not await _reach() or not await _empty_post(F.EAST):
		return false
	if not await _bare_seat() or not await _release_empty():
		return false
	_controller(JOY_BUTTON_B)
	await _beat(.54)
	if not _check(not glen.busy() and path.local_feet.distance_to(SHORE.mark(0))<.18 \
		and F.moving(_garden()) and _ferry().posts[1]<0 and glen.flush(),"Step back to the known bank"):
		return false
	clock.world_minutes = float(start+F.DRIFT)
	await _beat(.41)
	if not await _go("untie_boat"):
		return false
	await _accept(.42)
	await _back()
	if not _check(F.moving(_garden()) and _ferry().side==F.EAST and not glen.busy(),"Call the boat without a passenger"):
		return false
	clock.world_minutes = float(_ferry().cast+F.DRIFT)
	await _beat(.44)
	if not await _bare_seat() or not await _release_empty():
		return false
	clock.world_minutes = float(start+F.DRIFT)
	await _beat(1.38)
	if not _check(glen.busy() and not glen.flush() and not player._controls_enabled,
			"No movement or manual page while stepping off"):
		return false
	if not _check(glen.card.second=="Step ashore","Once tied the post stays on this side"):
		return false
	await _back()
	return _check(path.local_feet.distance_to(SHORE.mark(F.WEST))<.16 and _ferry().posts[1]>=0 \
		and _ferry().first<0 and _ferry().pair.is_empty() and _ferry().aboard.is_empty() \
		and player._controls_enabled and not glen.busy() and glen.flush(),
		"Discover the opposite shore with no phantom plants or visit")
