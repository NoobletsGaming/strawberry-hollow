extends "res://tests/test_immersion_family_walk.gd"
## The spring cross belongs to the adventure. Watching a lesson is optional.
## The inherited fixture, walking input and page restore use a private home.
const AUTUMN_BANK := preload("res://features/hollow/immersion/rise.gd")
const EAST_VIEW := Vector2(22.89,31.10)
const CORNER := Vector2(26.75,31.16)


func _autumn_frame(_tag: String) -> void:
	pass


func _first_flower() -> int:
	for entry: Dictionary in glen.keepsakes():
		if entry.id == "glen_kept_flower":
			return int(entry.day)
	return -1


func _bare_fork() -> bool:
	var plume = day.immersion.family.feather
	return not is_instance_valid(plume) or not plume.visible


func _at_fork(tag: String, source: int, stage: int) -> bool:
	await _wait(.52)
	var life = day.immersion
	var plume = life.family.feather
	if not _check(life.year.index==2 and life.cup._stage==stage and is_instance_valid(plume) \
			and plume.visible and plume.source_day==source and _first_flower()==source \
			and player._controls_enabled, "An earned feather with free hands at "+tag):
		return false
	var tip: Vector3 = plume.tip()
	if not _check(tip.is_finite() and tip.distance_to(life.cup.target())<1.,
			"The feather stays by the fork in bank space at "+tag):
		return false
	print("AUTUMN ",tag," feet ",path.local_feet," tip ",AUTUMN_BANK.MARK+tip," source ",source)
	await _autumn_frame(tag)
	return true


func _visit() -> bool:
	# Real pollen, cross, sowing and weaving. Slot 1 predates all of them.
	if not await _earn():
		return false
	var source := _first_flower()
	if not _check(source>=0 and source<36 and _bare_fork(),"A spring cross before the summer cut-off"):
		return false
	if not await _walk([CORNER]+BED):
		return false
	# Let summer pass at home, out of sight of the fork. No visit counter,
	# bird lesson or synthetic keepsake is needed to unlock the return.
	if not await _later(41):
		return false
	if not _check(day.immersion.year.index==1 and day.immersion.cup._stage==3 and _bare_fork(),
			"The full summer nest still belongs to the family"):
		return false
	if not await _later(42) or not await _walk(OUT+[CORNER,EAST_VIEW]):
		return false
	if not await _at_fork("east",source,3):
		return false
	if not await _walk([WILLOW]) or not await _at_fork("first",source,3):
		return false
	if not _check(scene.album.slots.manual(2,"By the autumn willow"),"Save on the first autumn morning"):
		return false
	var page := FileAccess.get_file_as_string(scene.album.slots.path(2))
	var memories: Array = glen.keepsakes().duplicate(true)
	var old: WeakRef = weakref(day.immersion.family.feather)
	if not scene.album.slots.activate(1) or not await _reload():
		return false
	if not _check(old.get_ref()==null and _first_flower()==-1 and not day.immersion.family.feather,
			"The old home has neither the cross nor a borrowed feather"):
		return false
	if not await _later(42) or not await _walk(OUT+[CORNER,WILLOW]):
		return false
	await _wait(.52)
	if not _check(day.immersion.cup._stage==3 and _first_flower()==-1 and not day.immersion.family.feather,
			"The same date and fork without a first cross"):
		return false
	await _autumn_frame("without")
	if not scene.album.slots.activate(2) or not await _reload():
		return false
	var mark := Vector3(WILLOW.x,2.2,-WILLOW.y)
	if not _check(clock.day==42 and path.local_feet.distance_to(mark)<.4 and glen.keepsakes()==memories,
			"Restore the actual crossing and the player's place on the path"):
		return false
	if not await _at_fork("restored",source,3):
		return false
	if not await _later(47) or not await _at_fork("thinner",source,2):
		return false
	if not await _later(52) or not await _at_fork("last",source,2):
		return false
	if not await _later(53):
		return false
	await _wait(.52)
	if not _check(day.immersion.cup._stage==1 and _bare_fork() and player._controls_enabled,
			"Autumn day eleven leaves just the outer strands"):
		return false
	await _autumn_frame("gone")
	return _check(glen.keepsakes()==memories and not page.is_empty() \
			and FileAccess.get_file_as_string(scene.album.slots.path(2))==page,
			"Passing the willow leaves the real pages unchanged")
