extends "res://tests/test_glen_walk.gd"
## Rest has to reach an absolute time without replacing the normal day,
## the player's location, unopened mail or the morning's guest.

const DUSK := 18.0 + 40.0/60.0

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	if not await _walk(OUT+[Vector2(29.7,35.4),Vector2(33.6,35.4),Vector2(35.14,35.4)]):
		return false
	var trip = scene.trip
	var today: int = clock.day
	var minute: float = clock.world_minutes
	var stamps: Dictionary = trip.read()
	var feet: Vector3 = path.local_feet
	var world: SimWorld = day.garden.sim._world
	var before := world.tick
	for value in [NAN,INF,-1.,24.,23.999,clock.time_of_day,clock.time_of_day-.6]:
		if not _check(not trip.rest_today(day,value) and clock.world_minutes == minute,"Only a later time on this day"):
			return false
	trip._busy = true
	var rejected: bool = not trip.rest_today(day,DUSK)
	trip._busy = false
	if not _check(rejected, "No overlapping checkpoint"):
		return false
	glen.mode = "examine"
	rejected = not trip.rest_today(day,DUSK)
	glen.mode = ""
	if not _check(rejected and clock.world_minutes == minute,"Finish the close-up first"):
		return false
	if not trip.can_rest_today(day,DUSK):
		print("CAN REST ",day.away," ",day.beat," ",day.rounds.service.state()," ",path.grounded," ",glen.breakfast_active()," ",day.garden.sim.pending," ",minute," / ",world.tick," ",world.start_minute)
		return _check(false,"An idle host can rest")
	if not _check(trip.rest_today(day,DUSK),"Confirmed wait reaches the evening"):
		return false
	var final_minute := today*1440+1120
	if not _check(clock.day==today and int(clock.world_minutes)==final_minute \
			and world.tick>before and world.tick==floori((final_minute-world.start_minute)/SimWorld.TICK_MINUTES) \
			and glen.record.state.minute==final_minute,"Adventure clock, care and garden reach the same minute"):
		return false
	if not _check(trip.read()==stamps and not trip.rest_today(day,DUSK) and clock.day==today \
			and not trip.rest_today(day,DUSK-.2),"No extra night, no double wait, no implied story choices"):
		return false
	await _wait(.76)
	if not _check(scene.album.capture(false,true),"Save location after resting"):
		return false
	if not await _reload():
		return false
	if not _check(clock.day==today and int(clock.world_minutes)==final_minute \
			and glen.record.state.minute==final_minute and path.local_feet.distance_to(feet)<.45 \
			and not scene.trip.can_rest_today(day,DUSK),"Return to the same bank at dusk, no request in flight"):
		print("DUSK RELOAD ",clock.world_minutes," vs ",final_minute," feet ",feet," vs ",path.local_feet)
		return false
	return true
