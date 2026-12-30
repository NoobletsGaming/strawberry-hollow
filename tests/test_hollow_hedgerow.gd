extends "res://tests/test_immersion_walk.gd"
## The perch is on the ordinary morning route. The book, clock and travel
## idle should agree about pause, departure and reconstruction of this walk.

func _paused_page(key: Key) -> bool:
	var at:Vector3=path.local_feet
	var then:float=clock.world_minutes
	var time:float=day.immersion._elapsed
	var n:=calls.size()
	var rest:float=scene.hollow.attending._rest
	_tap(key)
	for frame in 5:
		await process_frame
		scene.advance(.1)
	var open:bool=paused and scene.book.journal.visible and day.immersion._quiet(path.local_feet)
	var silent:bool=not day.immersion.sounds._on and calls.size()==n and time==day.immersion._elapsed
	var still:bool=clock.world_minutes==then and path.local_feet.distance_to(at)<.001 and scene.hollow.attending._rest==rest
	_tap(KEY_ESCAPE)
	for frame in 2:await process_frame
	return _check(open and silent and still and not paused,"Reading stops calls, time and gestures. %s" % [[open,silent,still,not paused]])


func _visit() -> bool:
	if not _fixture() or not await _reload():return false
	if not _check(not scene.bank._wisp.visible and scene.bank.control_restored,
			"Reopening a morning releases the bank camera"):return false
	_listen()
	await _pass(8.)
	if not await _walk(OUT+[TURN,WATCH]):return false
	player.orient_camera_to(Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO))
	await _wait(.43)
	await _pass(6.3)
	var acting=scene.hollow.attending
	if not _check(_still() and &"wren" in calls and &"answer" in calls and acting.active and acting._mode==&"free",
			"Listen freely after settling on the path. %s" % [[calls,acting._mode,acting._rest,day._free_hands]]):return false
	var n:=calls.size()
	scene.hollow.talk.say("Pip","Let's stop here for a moment.",8.)
	await _pass(6.)
	if not _check(calls.size()==n and not day.immersion.sounds._on and scene.hollow.talk.visible,
			"Pip can finish her thought before the answering song"):return false
	if not await _paused_page(KEY_J):return false
	if not _check(scene.hollow.talk.visible,"A live caption returns with the scene"):return false
	await _wait(.36)
	if not await _paused_page(KEY_M):return false
	await _wait(.36)
	var what:WeakRef=weakref(day.immersion)
	if not _check(scene.album.slots.manual(1,"Two wrens"),"Save this spot after both pauses"):return false
	if not await _walk([Vector2(20.64,30.05)]):return false
	if not _check(not acting.active and acting._mode==&"off" and player._controls_enabled,"Walking takes over cleanly"):return false
	if not scene.album.slots.activate(1) or not await _reload():return false
	var perch=day.immersion
	if not _check(what.get_ref()==null and _still() and not scene.bank._wisp.visible and perch.birds.size()==2 and
			day.get_children().filter(func(item):return item.get_script()==perch.get_script()).size()==1,
			"Exactly one perch after reopening the saved page"):return false
	calls.clear()
	_listen()
	# A bird may peck or pick up a strand between the call and its
	# answer. Listen across three phrases, including the 32 s rest.
	for second in 100:
		await _pass(1.)
		if &"answer" in calls and &"wren" in calls:break
		if second in [10,42,74,99]:
			print("HEDGE ",second," quiet ",perch._quiet(path.local_feet)," hour ",day._hour(),
				" feet ",path.local_feet," words ",scene.hollow.talk.visible," meal ",glen.breakfast_active(),
				" door ",day.cutaway," wait ",day._wait," hearing ",perch.chorus._hearing," calls ",calls)
	return _check(&"answer" in calls and &"wren" in calls and player._controls_enabled,"The walk and duet resume")
