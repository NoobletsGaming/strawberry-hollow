extends "res://tests/test_relationships_walk.gd"
## Play two mornings on the same old home. Keep a page before the first
## conversation and another after paying, then alternate between the two.
## Only the mouse house construction and the supply gathering are arranged
## through the Glen's real commands. The player walks to each encounter.

const SITES := preload("res://features/hollow/glen/sites.gd")
const EAST := [Vector2(29.7,35.4), Vector2(33.6,35.4), Vector2(35.14,35.4)]
const CROSSING := [Vector2(39,35.4), Vector2(31.65,35.4), Vector2(28.7,35.4)]
const WILLOW := Vector2(19.67,31.34)
const FRONT := Vector2(38.10,40.57)
var _calls: Array[StringName] = []


func _hear(kind: StringName, _variant: int, _at: Vector3, _pitch: float, _level: float) -> void:
	_calls.append(kind)


func _garden() -> bool:
	if not await _walk(OUT + EAST):
		return false
	if not await _walk([Vector2(36.86,37.24)]) or not await _choose("pollen"):
		return false
	if not await _walk([Vector2(37.56,34)]) or not await _choose("cross",1):
		return false
	if not await _walk([Vector2(40.42,34)]) or not await _choose("plant","0100"):
		return false
	var plan := SITES.M.choice(glen.record.state)
	for task: Array in [["design",1,plan], ["gather_patch",0,""], ["gather_patch",1,""],
			["gather_patch",2,""], ["put_down",1,""], ["start_home",1,"own"],
			["fit_home",1,1], ["fit_home",1,2]]:
		if not _check(glen._commit(task[0],task[1],task[2]), "First garden, %s" % task[0]):
			return false
	return _check(glen.record.state.beds[1].code == "0100" and glen.flush(),
		"Keep the new flower family beside the completed house")


func _visitors() -> bool:
	var life = day.immersion
	life.chorus.cue.connect(_hear)
	if not await _walk(CROSSING + [Vector2(26.75,31.16), GATE, WILLOW]):
		return false
	player.orient_camera_to(Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO))
	await _wait(6.7)
	if not _check(is_instance_valid(life) and life.visitors.size() == 2 and &"wren" in _calls \
			and &"answer" in _calls, "Two birds answer on the way from the cottage. %s" % [_calls]):
		return false
	if not _check(scene.album.slots.manual(1, "Beside the willow"), "First morning before meeting Briar"):
		return false
	if not await _approach() or not await _offer(true):
		return false
	var camera: Camera3D = scene.gameplay_camera
	var eyes: Vector3 = day.route.moss.mouse.eyes.global_position
	var crown: Vector3 = scene.player_position() + Vector3.UP * .9
	var separation := absf(camera.unproject_position(eyes).x - camera.unproject_position(crown).x)
	if not _check(path.listening_at_nest and camera.current and camera.is_position_in_frustum(eyes)
			and separation > root.get_visible_rect().size.y * .15, "The mouse is visible beside Chibi at the choice"):
		return false
	# A conversation leaves the book available. A page must only store
	# committed choices, even while the question is still on screen.
	if not _check(scene.album.slots.manual(4,"Unanswered") and scene.trip.briar_nest().is_empty(),
			"A page at the nest records neither answer until one is given"):
		return false
	_tap(KEY_Q)
	if not await _finished() or not await _outside():
		return false
	return _check(not path.listening_at_nest and path._listening < .001 and path._beside < .002
		and player._controls_enabled, "Leave the meadow with the ordinary walking camera")


func _carve() -> bool:
	if not await _walk(OUT + EAST):
		return false
	for i in [0,1]:
		if not _check(glen._commit("gather_patch", i), "Fresh supplies after sleeping, patch %d" % i):
			return false
	if not await _walk([Vector2(39,35.2), Vector2(39,38.5), FRONT]) or not await _choose("wren"):
		return false
	_tap(KEY_RIGHT)
	await _wait(.56)
	var house: Dictionary = glen.record.state.house
	if not _check(glen.busy() and not scene.adaptive_actor.hud.story_book.can_open() \
			and not scene.album.slots.manual(2,"A draft") and not house.has("bark_wren") \
			and house.stock == [1,1,0], "Preview leaves both supplies in the bag and cannot be saved"):
		return false
	_tap(KEY_E)
	await _wait(.5)
	return _check(_perched() and glen.cottage.wren.bird.is_visible_in_tree() \
		and scene.album.slots.manual(2, "A bird at the window"), "One carving, one payment and a new page")


func _perched() -> bool:
	var house: Dictionary = glen.record.state.house
	return house.get("bark_wren") == {"perch":"right","revision":1} and house.stock == [0,0,0]


func _page(index: int, date: int, memory: Dictionary, point: Vector2) -> bool:
	var old_life: WeakRef = weakref(day.immersion)
	if not _check(scene.album.slots.activate(index), "Read page %s" % index) or not await _reload():
		return false
	var same_place := Vector3(point.x, 2.2, -point.y)
	return _check(clock.day == date and scene.trip.briar_nest() == memory \
		and path.local_feet.distance_to(same_place) < .40 and glen.record.state.beds[1].code == "0100" \
		and not old_life.get_ref() and day.immersion.visitors.size() == 2 \
		and not glen.busy() and not day.briar_nest.busy(), "One day, flower, memory and flock on page %d" % index)


func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	var morning := int(clock.day)
	if not await _garden() or not await _visitors():
		return false
	var listen := {"last_day":morning,"response":"listen"}
	if not _check(scene.trip.briar_nest() == listen, "Briar heard the first answer") \
			or not await _sleep() or not await _carve():
		return false
	if not await _page(1,morning,{},WILLOW) or not _check(not glen.record.state.house.has("bark_wren"),
			"The first page predates the carving"):
		return false
	if not await _page(4,morning,{},MARK) or not await _no_offer({}, "Reload never spends a pending question"):
		return false
	if not await _page(2,morning+1,listen,FRONT) or not _check(_perched(), "The second page kept the cost once"):
		return false
	if not await _walk([Vector2(39,38.5)] + CROSSING + [Vector2(26.75,31.16), GATE]) \
			or not await _approach() or not await _line("Remember the little snore?") or not await _offer(true):
		return false
	_tap(KEY_E)
	var roof := {"last_day":morning+1,"response":"roof"}
	if not await _finished() or not _check(scene.trip.briar_nest() == roof \
			and scene.album.slots.manual(3,"The roof"), "Briar answers on a later day"):
		return false
	if not await _page(2,morning+1,listen,FRONT) or not await _page(3,morning+1,roof,MARK):
		return false
	return _check(_perched() and player._controls_enabled, "Both choices restore without another charge")
