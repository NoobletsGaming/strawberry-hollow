extends "res://tests/test_hollow_ribbons.gd"
## Earn the design and dye on this actual adventure, then return to the
## winter branch. No wildlife progress is added to either album page.
const TWIG := preload("res://features/hollow/immersion/winter/winter.gd")
const CUP_VIEW := Vector2(19.67,31.34)


func _winter_plate(_title: String) -> void:
	pass


func _evening(date: int) -> bool:
	var moment := date*1440 + 1038
	clock.advance_minutes(moment-clock.world_minutes)
	if not day.garden.sim.sync():
		return _check(false,"Returning to the garden "+day.garden.sim.problem)
	await _wait(.56)
	return _check(clock.day==date and day.immersion.year.absolute==date and glen.flush(),
			"The same date in the garden and on the bank")


func _stop_on_sip() -> bool:
	var life = day.immersion
	var winter = life.winter
	_tap(KEY_J)
	for i in 5:
		await process_frame
	var kept: bool = is_instance_valid(winter.cap) and winter.cloth==23 and winter.cap.visible
	if not _check(paused and scene.book.journal.visible and kept and winter.age<0. \
			and not winter.pearl.visible and not life.lookout(path.local_feet).is_finite() \
			and absf(life.birds[1]._body.rotation.y)<.0001,
			"Opening the journal leaves the cap and releases the beak"):
		return false
	await _winter_plate("book")
	_tap(KEY_ESCAPE)
	for j in 3:
		await process_frame
	await _wait(.52)
	return _check(not paused and player._controls_enabled and winter.age<.0,
			"Still walking after interrupting the drink")


func _see_water(interrupt: bool) -> bool:
	var life = day.immersion
	var winter = life.winter
	var wren = life.birds[1]
	var ink: Dictionary = scene.trip.read()
	var pages: Array = glen.keepsakes()
	var before: float = clock.world_minutes
	var sip := false
	var raised := false
	var still := true
	var looked := 0
	var previous := -1.
	var moments := 0
	for frame in 600:
		scene.advance(1./30.)
		if winter.age<.0:
			if previous>=.0:
				break
			continue
		moments += 1
		var point: Vector3 = winter.tip
		var local: Vector3 = point-TWIG.POOL
		var actual: Vector3 = wren.transform*wren.beak()
		still = still and player._controls_enabled and actual.distance_to(point)<.0035 \
				and wren.position.is_equal_approx(life.visitors[1].seat)
		if life.lookout(path.local_feet).is_finite():
			looked += 1
		if previous<.89 and winter.age>=.89:
			await _winter_plate("turn")
		if not sip and winter.touched>=.0:
			sip = true
			if not _check(local.y>=-.013 and local.y<=.001 and Vector2(local.x,local.z).length()<.014,
					"The real tip of the bill touches the centre of the water"):
				return false
			if interrupt:
				return await _stop_on_sip()
			await _winter_plate("surface")
		if sip and not raised and winter.pearl.visible and local.y>.15:
			raised = true
			await _winter_plate("bead")
		if previous<2.86 and winter.age>=2.86:
			await _winter_plate("lift")
		previous = winter.age
	print("ACORN visits ",winter.visits," motion ",moments," looked ",looked," held ",life._occupied(),
			" weather ",day.weather()," ground ",path.local_feet)
	return _check(not interrupt and sip and raised and still and winter.visits==1 and looked>15 \
			and winter.age<.0 and not winter.pearl.visible and clock.world_minutes==before \
			and ink==scene.trip.read() and pages==glen.keepsakes(),
			"A whole drink on steady feet, no change to memory, inventory or time")


func _visit() -> bool:
	if not await _settle() or not _pages(false) or not scene.album.slots.manual(1,"Before the thread"):
		return false
	if not await _first() or not await _search() or not await _post():
		return false
	if not await _tint() or not await _weave() or not _pages(true):
		return false
	if not _check(day.immersion.winter.cloth==-1,"No sudden appearance while weaving"):
		return false
	if not await _evening(73):
		return false
	var winter = day.immersion.winter
	if not _check(winter.cloth==23 and is_instance_valid(winter.cap) and winter.cap.cloth==23,
			"The lilac paw-print thread belongs to the actual stool"):
		return false
	if not await _walk([Vector2(11.81,32.39),Vector2(13.92,31.23),Vector2(17.63,30.86),CUP_VIEW]):
		return false
	player.orient_camera_to(Transform3D(Basis(Vector3.UP,PI-.08),Vector3.ZERO))
	player._camera_pitch=-.18
	await _wait(.39)
	await _winter_plate("arrive")
	if not await _see_water(false) or not scene.album.slots.manual(2,"A winter evening"):
		return false
	var ink := FileAccess.get_file_as_string(scene.album.slots.path(2))
	var old_cap: WeakRef = weakref(winter.cap)
	if not scene.album.slots.activate(1) or not await _reload() or not _pages(false):
		return false
	if not _check(old_cap.get_ref()==null and day.immersion.winter.cloth==-1 and not day.immersion.winter.cap,
			"No threads in the older adventure"):
		return false
	if not scene.album.slots.activate(2) or not await _reload() or not _pages(true):
		return false
	if not _check(day.immersion.winter.cloth==23 and clock.day==73,
			"Winter and the same weaving survive reload"):
		return false
	if not await _see_water(true) or not await _evening(85):
		return false
	return _check(not day.immersion.winter.cap.visible and day.immersion.winter.cloth==-1 \
			and _pages(true) and FileAccess.get_file_as_string(scene.album.slots.path(2))==ink,
			"Spring clears the twig without touching the cloth or the saved page")
