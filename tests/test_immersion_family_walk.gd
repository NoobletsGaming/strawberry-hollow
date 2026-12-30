extends "res://tests/test_hollow_workshop_walk.gd"
## Bring one of the first real crosses and a seat cover through the same
## morning, a long absence, a visit and two independent bookmarks.
const L := preload("res://features/hollow/immersion/family/lesson.gd")
const WILLOW := Vector2(19.67,31.34)
var responses: Array[StringName] = []
var notes := 0
var glances := 0
var hands := false
var wrong := false


func _listened(kind:StringName, _variant:int, _point:Vector3, _pitch:float, _db:float) -> void:
	responses.append(kind)


func _earn() -> bool:
	if not _fixture() or not await _reload():
		return false
	if not _check(not day.immersion.family.bird and not day.immersion.family.clipping \
			and scene.album.slots.manual(1,"Before going out"),"No invented household on an old page"):
		return false
	if not await _walk(OUT+[Vector2(29.7,35.4),Vector2(33.6,35.4),Vector2(35.14,35.4)]):
		return false
	if not await _walk([Vector2(36.86,37.24)]) or not await _choose("pollen"):
		return false
	if not await _walk([Vector2(37.56,34.)]) or not await _choose("cross",1):
		return false
	if not await _walk([Vector2(40.42,34.)]) or not await _choose("plant","0100"):
		return false
	if not _check(glen.record.state.beds[1].code=="0100" and glen.flush(),"A real first cross, sown"):
		return false
	if not await _walk([Vector2(39.,35.4),Vector2(31.65,35.4),Vector2(28.7,35.4)] + WAY):
		return false
	if not await _start_piece():
		return false
	_pick(2,false)
	_pick(4,false)
	await _wait(.4)
	if not await _four():
		return false
	_tap(KEY_E)
	await _wait(1.42)
	if not _check(day.loom.seat.visible and scene.trip.read().weaving=={"stool":7,"rack":-1},
			"A rosehip seat left on the stool"):
		return false
	var back := WAY.slice(0,4)
	back.reverse()
	if not await _walk(back+[WILLOW]):
		return false
	return _check(not day.immersion.family.bird and not day.immersion.family.clipping,
			"No new clipping sprang into view today")


func _later(target: int) -> bool:
	# A staged date jump uses the same catch-up as returning to a garden.
	# Otherwise a single physics frame can only account for 240 minutes.
	clock.advance_minutes(target*1440+427-clock.world_minutes)
	if not day.garden.sim.sync():
		return _check(false,"Garden catch-up "+day.garden.sim.problem)
	await _wait(.51)
	return _check(clock.day==target and day.immersion.year.absolute==target and glen.flush(),
			"One clock after day %s"%target)


func _visit_one(second: float) -> void:
	var company = day.immersion
	var family = company.family
	for i in ceili(30.*second):
		scene.advance(1./30.)
		var child = family.bird
		if not child or not child.visible:
			continue
		if family.lesson.voice>.09:
			notes+=1
		if family.lesson.interesting() and not company._quiet(path.local_feet):
			var at: Vector3 = company.lookout(path.local_feet)
			if at.is_finite():
				glances+=1
				wrong = wrong or at.distance_to(child.transform*child.face())>.04
		hands = hands or not player._controls_enabled
	await _wait(.054)


func _visit() -> bool:
	if not await _earn() or not await _later(19):
		return false
	var collection = day.immersion
	var family = collection.family
	if not _check(family.clipping and family.clipping._cloth.visible and family.clipping._petal.visible \
			and family.brood.cloth==7 and family.brood.flower=="0100" and family.bird and family.bird.visible \
			and family.brood.maturity==0. and collection.cup._stage==3,
			"Two familiar colours, read only from that adventure"):
		return false
	var small: WeakRef = weakref(family.bird)
	await _visit_one(10.)
	if not _check(family.lesson.jumps==0 and family.lesson.phase==L.Phase.NEST,
			"Watching from the fork before trying a flight"):
		return false
	if not await _later(29):
		return false
	var clock_before: float = clock.world_minutes
	var before: Dictionary = scene.trip.read().duplicate(true)
	var pages: Array = glen.keepsakes().duplicate(true)
	notes = 0
	glances = 0
	wrong = false
	collection.chorus.cue.connect(_listened)
	var talk = day.route.story.talk
	talk.say("Pip","One moment.",12.,true)
	await _visit_one(7.3)
	if not _check(family.lesson.phase==L.Phase.NEST and responses.is_empty() and talk.visible,
			"Ordinary dialogue has the first word"):
		return false
	talk.hush()
	hands=false
	await _visit_one(8.41)
	if not _check(family.bird==small.get_ref() and family.lesson.phase==L.Phase.TWIG and family.lesson.jumps==1 \
			and family.lesson.replies==1 and notes>0 and glances>0 and not wrong and not hands \
			and &"peep" in responses and &"hop" in responses and player._controls_enabled,
			"A reply and flight with free hands and an actual gaze. %s notes %d, glances %d, jumps %d"%[
			responses,notes,glances,family.lesson.jumps]):
		return false
	var hud=scene.adaptive_actor.hud
	hud.set_menu_open(true)
	await process_frame
	await process_frame
	var quiet: bool = hud.menu_open and not collection.sounds._on and not collection.lookout(path.local_feet).is_finite()
	hud.set_menu_open(false)
	await _wait(.34)
	var replay: Dictionary = scene.trip.read()
	if not _check(quiet and clock.world_minutes==clock_before and replay==before and glen.keepsakes()==pages,
			"No time, record or discovery changed"):
		return false
	if not scene.album.slots.manual(2,"Summer on the bend"):
		print("Record failure ",scene.album.slots.problem," album ",scene.album.problem," trip ",scene.trip.problem,
			" garden ",day.garden.sim.problem," Glen ",glen.record.problem, " advance ",day.garden.sim.pending,
			" busy ",glen.busy()," position ",path.local_feet)
		_check(false,"A bookmark at the branch")
		return false
	var saved := FileAccess.get_file_as_string(scene.album.slots.path(2))
	if not await _walk([Vector2(19.62,30.05)]):
		return false
	await _visit_one(1.91)
	if not _check(family.lesson.phase==L.Phase.NEST and player._controls_enabled,
			"Step right up, leave the bird a quiet place"):
		return false
	if not scene.album.slots.activate(1) or not await _reload():
		return false
	if not _check(small.get_ref()==null and not day.immersion.family.bird and not day.immersion.family.clipping \
			and not scene.trip.read().has("weaving") and glen.keepsakes().is_empty(),
			"No colour, body or discovery can escape into the older page"):
		return false
	if not scene.album.slots.activate(2) or not await _reload():
		return false
	var again = day.immersion.family
	if not _check(again.brood.cloth==7 and again.brood.flower=="0100" and again.lesson.jumps==0 and again.bird.visible \
			and glen.keepsakes()==pages and day.loom.seat.visible and clock.day==29 and again.get_child_count()==2,
			"One of each on the page in summer"):
		return false
	await _visit_one(9.5)
	if not _check(again.lesson.jumps==1 and player._controls_enabled and not wrong,"A second visit still works"):
		return false
	if not await _later(62):
		return false
	return _check(not again.bird.visible and not again.clipping._cloth.visible and not again.clipping._petal.visible \
			and scene.trip.read().weaving.stool==7 and glen.keepsakes()==pages \
			and FileAccess.get_file_as_string(scene.album.slots.path(2))==saved,
			"The season passes. The real gifts remain.")
