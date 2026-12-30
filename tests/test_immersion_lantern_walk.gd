extends "res://tests/test_immersion_walk.gd"
## The garden is allowed to catch up to each observation point. The little
## visitors must never write to a page, consume time, or block a movement.
const GLOW := preload("res://features/hollow/immersion/lantern/fireflight.gd")
var seen:=0
var off_target:=false
var replies:=0
var overlap:=false
var stopped:=false


func _when(date:int,minute:int) -> bool:
	var target:=date*1440+minute
	clock.advance_minutes(target-clock.world_minutes)
	if not day.garden.sim.sync():
		return _check(false,"Garden catch-up "+day.garden.sim.problem)
	await _wait(.51)
	var forecast:Dictionary=day.weather()
	print("LEAF ",target," ",forecast," wet ",day.immersion.lights.dusk.wet)
	return _check(clock.day==date and day.immersion.year.absolute==date and glen.flush(),"Shared clock at %d"%target)


func _look(seconds:float) -> void:
	var bed=day.immersion.lights
	for i in ceili(30.*seconds):
		scene.advance(1./30.)
		var which:int=bed._looks
		var gaze:Vector3=day.immersion.lookout(path.local_feet)
		var moving:=0
		for j in bed.dances.size():
			var dance=bed.dances[j]
			if dance.moving():moving+=1
			if dance.greeting>.26 and dance.phase==GLOW.Phase.REST:replies+=1
		overlap=overlap or moving>1
		stopped=stopped or not player._controls_enabled
		if gaze.is_finite():
			seen+=1
			if which<0 or which>=bed.guests.size():
				off_target=true
			else:
				var bug=bed.guests[which]
				off_target=off_target or not bug.visible or gaze.distance_to(bed.position+bug.transform*bug.face())>.0001
	await _wait(.045)


func _book() -> bool:
	var bed=day.immersion.lights
	var pos:Vector3=path.local_feet
	var elapsed:float=bed._now
	_tap(KEY_J)
	for i in 5:
		await process_frame
		scene.advance(.12)
	var held:bool=paused and scene.book.journal.visible and bed._now==elapsed and path.local_feet==pos \
			and not day.immersion.lookout(pos).is_finite()
	_tap(KEY_ESCAPE)
	for i in 2:await process_frame
	return _check(held and not paused,"The book holds motion and gaze")


func _visit() -> bool:
	if not _fixture() or not await _reload():return false
	if not _check(day.immersion.lights.guests.is_empty() and scene.album.slots.manual(1,"First spring"),
			"A legacy morning has no invented visitors"):return false
	if not await _walk(OUT+[TURN,WATCH]):return false
	if not await _when(26,484):return false
	var bed=day.immersion.lights
	if not _check(day.weather().drizzle>.9 and bed.dusk.wet>.95 and bed.guests.is_empty() \
			and bed.beads.all(func(b):return b.centers().size()==3),"The outdoor shower reaches all nine leaf tips"):return false
	if not await _when(28,1060):return false
	if not _check(bed.beads.all(func(b):return b.centers().is_empty()) and bed.guests.is_empty(),
			"The following clear afternoon has dry leaves"):return false
	var talk=day.route.story.talk
	talk.say("Pip","Stay a moment.",18.,true)
	if not await _when(28,1203):return false
	var then:float=clock.world_minutes
	var before:Dictionary=scene.trip.read().duplicate(true)
	var papers:Array=glen.keepsakes().duplicate(true)
	await _look(6.)
	if not _check(seen==0 and bed.guests.is_empty() and talk.visible,"New flights wait for an ordinary conversation"):return false
	talk.hush()
	stopped=false
	await _look(10.5)
	if not _check(bed.guests.size()==3 and seen>0 and not overlap and not off_target and not stopped \
			and replies>0 and bed.dances[0].visits==1 and bed.dances[1].visits==0 and player._controls_enabled,
			"Three arrivals, one invitation and answering warmth. Looks %s, replies %s, overlap %s, wrong %s, held %s"%[
			seen,replies,overlap,off_target,stopped]):return false
	if not await _book():return false
	await _wait(.25)
	if not _check(scene.trip.read()==before and glen.keepsakes()==papers and not glen.record.state.seen \
			and clock.world_minutes==then and scene.album.slots.manual(2,"Lanterns in the clover"),
			"The page can be saved. No time, inventory or discovery spent"):return false
	var saved:=FileAccess.get_file_as_string(scene.album.slots.path(2))
	var old:WeakRef=weakref(bed)
	if not scene.album.slots.activate(1) or not await _reload():return false
	if not _check(old.get_ref()==null and day.immersion.lights.guests.is_empty() and not scene.trip.read().has("immersion"),
			"The older spring is still quiet"):return false
	if not scene.album.slots.activate(2) or not await _reload():return false
	bed=day.immersion.lights
	if not _check(clock.world_minutes==then and bed.guests.size()==3 and bed.dances.all(func(d):return d.visits==0 and d.phase==GLOW.Phase.REST),"Return to three settled lights without replay"):return false
	seen=0
	await _look(4.)
	if not _check(seen>0 and not off_target and not stopped and bed.dances[0].visits==1,"They can be watched again"):return false
	if not await _walk([Vector2(19.62,30.05),WATCH]):return false
	if not await _when(67,360):return false
	if not _check(day.weather().drizzle==.0 and bed.dusk.wet>.9 and bed.guests.all(func(g):return not g.visible),
			"In winter, early dew without a summer visitor"):return false
	if not await _when(67,1210):return false
	await _look(15.)
	return _check(bed.guests.all(func(g):return not g.visible) and not day.immersion.lookout(path.local_feet).is_finite() \
			and player._controls_enabled and FileAccess.get_file_as_string(scene.album.slots.path(2))==saved,
			"Quiet at night and a summer memory left intact")
