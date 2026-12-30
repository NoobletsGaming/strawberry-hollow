extends "res://tests/test_immersion_walk.gd"
## From a restored home through a year of visits. The test clock stages
## different mornings. The wild verge can never earn a discovery or a page.

func _season(target:int) -> bool:
	clock.advance_minutes(target*1440+420-clock.world_minutes)
	await _wait(.29)
	if not glen.flush():return _check(false,"Couldn't flush garden after time change")
	var vernal:int=day.immersion.year.index
	return _check(vernal==glen.G.season(glen.record.state) and vernal==floori(float(target)/21.)%4 \
			and target==clock.day and day.immersion.year.day==target%21,
			"Both sides of the gate agree on day %d, season %d"%[target,vernal])


func _visit() -> bool:
	if not _fixture() or not await _reload():return false
	if not await _walk(OUT+[TURN,WATCH]):return false
	player.orient_camera_to(Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO))
	await _wait(.41)
	if not await _season(11):return false
	_listen()
	var talk=day.route.story.talk
	talk.say("Pip","Hush.",5.5,true)
	await _pass(3.44)
	if not _check(talk.visible and not day.immersion.lookout(path.local_feet).is_finite() and calls.is_empty() and not day.immersion.sounds._on and day.immersion.spring.view_time==0.,
			"An ordinary conversation has the player's full attention"):return false
	talk.hush()
	var collection=day.immersion
	var wrote:Dictionary=scene.trip.read().duplicate(true)
	var child_count:=int(collection.get_child_count())
	# The player can keep walking, or stay for a while.
	await _pass(39.)
	if not _check(collection.spring.throws==1 and collection.cup._wisp.visible and _still() \
			and collection.air.drops>0 and player._controls_enabled and &"wren" in calls and not glen.record.state.seen \
			and scene.trip.read().get("journal",{})==wrote.get("journal",{}),
			"One return and no page changes on a quiet spring morning %s %s %s"%[calls,collection.spring.throws,collection.air.drops]):
		return false
	if not _check(scene.album.slots.manual(1,"By the hazel"),"The ordinary album can bookmark the season"):return false
	var first:=FileAccess.get_file_as_string(scene.album.slots.path(1))
	var seen:WeakRef=weakref(collection)
	if not scene.album.slots.activate(1) or not await _reload():return false
	if not _check(seen.get_ref()==null and day.immersion.year.absolute==11 and day.immersion.cup._stage==2 \
			and not day.immersion.cup._wisp.visible and day.immersion.get_child_count()==child_count,
			"Only the lasting part of the season returns with the page"):return false
	for today in [20,21,42,72,83,84]:
		if not await _season(today):return false
		await _pass(1.1)
		if not _check(day.immersion.get_child_count()==child_count and not day.immersion.cup._wisp.visible \
				and not glen.record.state.seen and player._controls_enabled, "No new flock, discovery or work at a change of season"):return false
	return _check(day.immersion.year.index==0 and day.immersion.cup._stage==0 and FileAccess.get_file_as_string(scene.album.slots.path(1))==first,
			"Next spring has a fresh cup, first save intact")
