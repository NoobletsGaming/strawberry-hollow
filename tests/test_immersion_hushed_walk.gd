extends "res://tests/test_immersion_walk.gd"
## Exercise the active morning around a short controlled reposition,
## then make a normal on-foot approach with the real movement adapter.


func _perch_frame(_mark: String) -> void:
	pass


func _reposition() -> bool:
	var base:Vector3 = path.local_feet
	var life=day.immersion
	var bird=life.visitors[1]
	var before:Dictionary=scene.trip.read()
	var end:Vector3=bird.seat+Vector3(.04,.0,-2.27)
	end.y=base.y
	var start:Vector3=end-Vector3(.0,.0,.80)
	var n:=calls.size()
	player.set_controls_enabled(false)
	# Feed contact samples on the traversal side of the same seam that
	# conversations use. No camera, body or authored movement is replaced.
	path.local_feet=start
	life.advance(1./60.)
	var still := true
	for frame in 12:
		path.local_feet=start.lerp(end,float(frame+1)/12.)
		life.advance(1./60.)
		still = still and _still() and life._occupied() and life._speed<.001
	player.set_controls_enabled(true)
	life.advance(1./60.)
	var free:bool = not life._occupied() and _still() and life._speed<.001
	path.local_feet=base
	life.advance(1./60.)
	return _check(still and free and calls.size()==n and before==scene.trip.read(),
			"A held move and the first free frame keep two feet and a silent perch")


func _visit() -> bool:
	if not _fixture() or not await _reload() or not await _walk(OUT+[TURN,WATCH]):
		return false
	_listen()
	await _pass(2.1)
	if not _check(_still() and player._controls_enabled and day.immersion.sounds._on,
			"Start together at the bells") or not _reposition():
		return false
	await _pass(.83)
	await _perch_frame("before")
	_tap(KEY_J)
	for j in 4:await process_frame
	var forest = day.immersion
	var hush:bool=paused and scene.book.journal.visible and not forest.sounds._on \
			and forest.sounds._gain==.0 and not forest.lookout(path.local_feet).is_finite()
	await _perch_frame("reading")
	_tap(KEY_ESCAPE)
	for j in 2:await process_frame
	await _pass(.92)
	if not _check(hush and not paused and _still() and forest.sounds._gain>.99,
			"The book quiets the perch and closing fades it up again"):
		return false
	await _perch_frame("listening")
	if not await _walk([Vector2(20.64,30.05)]):
		return false
	await _pass(2.1)
	if not _check(forest.visitors[1].phase==VISIT.Phase.AWAY and not forest.birds[1].visible,
			"A voluntary quick approach still sets one bird in flight"):
		return false
	await _perch_frame("closer")
	if not await _walk([WATCH]):
		return false
	calls.clear()
	await _pass(21.)
	return _check(_still() and player._controls_enabled and &"wren" in calls,
			"Give the birds room to return and hear a fresh call")
