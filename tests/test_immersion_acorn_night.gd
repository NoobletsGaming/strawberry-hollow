extends "res://tests/test_immersion_acorn_walk.gd"
## Start with a legacy home and the earned lilac cover. After the winter
## fixture, only the loom, the walk home and the pillow can change this day.
const HOME_PATH := preload("res://tests/test_hollow_workshop_walk.gd").WAY
const DIAMONDS := {"stool":7,"rack":-1}


func _replace_cover() -> bool:
	await _wait(2.32)
	if not _check(day.armed and day.loom.handles(), "Briar offers a second piece"):
		return false
	_tap(KEY_E)
	await _wait(.65)
	var loom = day.loom.bench
	if not _check(day.loom.active() and loom.view().phase==&"choose" and loom.view().patterns==4
			and day.loom.sampler._bounds.size()==8, "The fourth pattern still shifts the first dye"):
		return false
	_swatch(2)
	_swatch(5)
	await _wait(.34)
	if not _check(loom.view().code==7, "Rosehip diamonds in the original nine designs"):
		return false
	for row in 4:
		if not _check(day.armed, "Ready for row %d" % (row+1)):
			return false
		_tap(KEY_E)
		await _wait(1.15)
	if not _check(day.armed and loom.ready_to_finish() and day.loom.to_stool
			and scene.trip.read().weaving.stool==23, "An unfinished replacement leaves the stool alone"):
		return false
	_tap(KEY_E)
	await _wait(.92)
	return _check(loom.record()==DIAMONDS and scene.trip.read().weaving==DIAMONDS
			and day.loom.seat.visible and player._controls_enabled,
			"The new seat is committed while the previous thread still hangs outdoors")


func _visit() -> bool:
	if not await _settle() or not _pages(false):
		return false
	if not await _first() or not await _search() or not await _post():
		return false
	if not await _tint() or not await _weave() or not _pages(true) or not await _evening(73):
		return false
	var winter = day.immersion.winter
	if not _check(winter.cloth==23 and is_instance_valid(winter.cap)
			and winter.cap.visible and winter.cap.cloth==23, "The lilac thread is on the winter twig"):
		return false
	if not await _replace_cover():
		return false
	if not _check(winter.cloth==23 and winter.cap.visible and winter.cap.cloth==23,
			"The winter display stays put until wake"):
		return false
	var route := HOME_PATH.slice(0,4)
	route.reverse()
	if not await _walk(route + BED):
		return false
	if not _check(day.armed and day._at_pillow() and clock.day==73 and winter.cloth==23,
			"Reached the pillow on the same evening"):
		return false
	_tap(KEY_E)
	for frame in 100:
		scene.advance(.16)
		if day.beat==&"morning" and clock.day==74:
			break
	await _wait(.51)
	if not _check(day.awake and day.beat==&"morning" and player._controls_enabled
			and clock.day==74 and day.immersion.year.absolute==74 and day.immersion.year.index==3
			and day.immersion.winter==winter and winter.cloth==-1 and not winter.cap.visible
			and day.loom.bench.record()==DIAMONDS and scene.trip.read().weaving==DIAMONDS,
			"The next winter morning removes the old thread and keeps the new seat"):
		return false
	var old_cap: WeakRef = weakref(winter.cap)
	if not await _reload():
		return false
	return _check(old_cap.get_ref()==null and clock.day==74 and day.immersion.winter.cloth==-1
			and not is_instance_valid(day.immersion.winter.cap) and day.loom.seat.visible
			and day.loom.bench.record()==DIAMONDS and scene.trip.read().weaving==DIAMONDS,
			"The overnight save restores a legacy design without recreating the cup")
