extends "res://tests/test_glen_reed_visit.gd"
## Simulate the actual scene leaving the tree at each side of the one
## durable transaction. Interruption never serialises a seated transform.
func _clear(old: WeakRef, mark: Vector3) -> bool:
	await _beat(.34)
	var ride = glen.ferry.play.ride
	return _check(old.get_ref()==null and not glen.busy() and not ride.active \
		and not ride.ramp.visible and not ride.saddle.visible and player._controls_enabled \
		and scene.gameplay_camera.current and path.local_feet.distance_to(mark)<.10 and glen.flush(),
		"One active runner on its own shore after interruption")

func _dismiss() -> bool:
	if not await _go("ride_reed"):
		return false
	var mark: Vector3 = path.local_feet
	var old = weakref(glen.ferry.play.ride.actor)
	await _answer_on(KEY_E,.73)
	if not await _cancel() or not await _clear(old,mark):
		return false
	if not _check(_ferry().cast<0 and _tagged() and _ferry().posts[1]<0,
		"Stepping back on the ramp keeps the rope, tags and hidden shore"):
		return false
	if not await _sit():
		return false
	old = weakref(glen.ferry.play.ride.actor)
	glen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	if not await _clear(old,mark) or not _check(_ferry().cast<0 and _tagged(),"Focus lost before the rope releases"):
		return false
	if not await _go("ride_reed"):
		return false
	await _answer_on(KEY_E,.94)
	old = weakref(glen.ferry.play.ride.actor)
	if not await _reload() or not await _post(F.EAST):
		return false
	return _check(old.get_ref()==null and _ferry().cast<0 and _tagged(),"Leave for title while boarding")

func _leave_midstream() -> bool:
	if not await _sit() or not await _untie():
		return false
	var old = weakref(glen.ferry.play.ride.actor)
	var mark: Vector3 = path.local_feet
	clock.world_minutes = float(start)+4.375
	await _beat(.39)
	var here: float = glen.ferry.t
	if not _check(here>.29 and here<.49 and not glen.flush(),"Cannot save a position in the water"):
		return false
	glen.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	if not await _clear(old,mark) or not _check(F.moving(_garden()) and _tagged(),"Interrupted cast still carries the plants"):
		return false
	if not await _resume_voyage(here):
		return false
	if not _check(not SHORE.can_ride(_garden(),0) and not SHORE.can_ride(_garden(),1),
			"A moving boat offers neither a seat nor a second cast"):
		return false
	clock.world_minutes = float(start+F.DRIFT)
	await _beat(.32)
	return await _post(F.WEST) and _check(_tagged() and F.waiting(_garden())=="1101","Same seed and pots after release")

func _leave_travelling() -> bool:
	if not await _sit() or not await _untie():
		return false
	clock.world_minutes = float(start)+5.0
	await _beat(.34)
	var old = weakref(glen.ferry.play.ride.actor)
	var minute: float = clock.world_minutes
	if not await _reload() or not await _post(F.WEST):
		return false
	if not _check(old.get_ref()==null and _tagged() and not glen.busy() \
			and _ferry().cast==start and _ferry().side==F.EAST and absf(clock.world_minutes-minute)<.001,
			"Leave for title in transit, restore the one committed crossing and a dry player"):
		return false
	clock.world_minutes = float(start+F.DRIFT)
	await _beat(.32)
	return await _post(F.EAST)

func _leave_landing() -> bool:
	if not await _sit() or not await _untie():
		return false
	clock.world_minutes = float(start+F.DRIFT)
	await _beat(1.3)
	var old = weakref(glen.ferry.play.ride.actor)
	if not _check(glen.ferry.play.stage==TRIP.LAND and glen.busy(),"Walking to the far post"):
		return false
	if not await _reload() or not await _post(F.EAST):
		return false
	return _check(old.get_ref()==null and not glen.busy() and _tagged() and _ferry().cast==start \
		and _ferry().side==F.WEST and R.valid(_garden()),"Title during landing has no second cargo or rider")

func _focus_ashore() -> bool:
	if not await _post(F.WEST) or not await _sit() or not await _untie():
		return false
	clock.world_minutes = float(start+F.DRIFT)
	await _beat(2.34)
	var old: WeakRef = weakref(glen.ferry.play.ride.actor)
	if not _check(glen.ferry.play.ride.docked() and glen.busy(), "Boat tied, both controls held"):
		return false
	glen.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	if not await _clear(old,SHORE.mark(F.EAST)):
		return false
	return _check(_tagged() and F.at(_garden(),F.EAST), "Focus loss on the last step keeps us on the arrival shore")

func _visit() -> bool:
	return await _load() and await _dismiss() and await _leave_midstream() \
		and await _leave_travelling() and await _leave_landing() and await _focus_ashore()
