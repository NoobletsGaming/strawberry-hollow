extends "res://tests/test_glen_mouse_visit.gd"
## In one adventure, exchange a real seed, offer shelter, watch the same
## mouse move in, lift and move the roof, then exchange another seed.
const S := preload("res://features/hollow/glen/sites.gd")

func _door(i: int) -> bool:
	var frame := S.design_frame(i,0)
	path.at_mark(frame*Vector3(.02,.04,1.25),frame.basis.get_euler().y)
	await _wait(.57)
	return _check(glen.zone == "site%d-"%i,"Find door %s" % i)

func _shelter() -> bool:
	var choice := S.M.choice(glen.record.state)
	choice.merge({"turn":1,"roof":1,"line":"1111"},true)
	if not glen._commit("design",1,choice):
		return false
	for n in 3:
		if not glen._commit("gather_patch",n):
			return false
	if not glen._commit("put_down",1) or not glen._commit("start_home",1,"own"):
		return false
	return glen._commit("fit_home",1,1) and glen._commit("fit_home",1,2)

func _sew(cancel: bool) -> bool:
	for n in glen.entries.size():
		if glen._current.verb == "sew_pocket" and glen.card.armed:
			break
		_tap(KEY_Q)
		await _wait(.24)
	if not _check(glen._current.verb == "sew_pocket","An unlocked seam"):
		return false
	var before: int = glen.record.state.house.pockets
	_tap(KEY_E)
	await _step(26)
	await _wait(.11)
	await _snap("sew")
	var errors: Vector2 = glen.stitch.palm_errors()
	var local: Vector3 = glen.stitch._rig.to_local(glen.cottage.bag.global_position)
	print("BAG ",local," hand gaps ",errors, " needle ",glen.stitch._thread.visible)
	if not _check(local.z > .10 and glen.stitch._thread.is_visible_in_tree() and not player._controls_enabled,"The pouch actually leaves Chibi’s back and the thread is in view"):
		return false
	if not _check(glen.mode == "sew_pocket" and errors.is_finite() and maxf(errors.x,errors.y) < .03 \
			and glen.record.state.house.pockets == before,"Both hands at the cloth before the knot %s" % errors):
		return false
	if cancel:
		_tap(KEY_Q)
	else:
		await _step(20)
		await _wait(.06)
		await _snap("knot")
		await _step(29)
	await _wait(.45)
	return _check(not glen.busy() and glen.cottage.bag.get_parent() is BoneAttachment3D \
			and glen.record.state.house.pockets == before+(0 if cancel else 1),"Restore the strap and keep only a finished seam")

func _in_bed(index: int) -> bool:
	var c = glen.cottage
	var hedgerow = glen.hedge
	var expected: Vector3 = c.house.transform*c.house.anchor("rest").origin
	var actual: Vector3 = hedgerow.position+hedgerow.mouse.position
	return _check(hedgerow.home.settled() and hedgerow.mouse._curl > .96 and hedgerow.mouse.visible \
			and expected.distance_to(actual) < .005 and glen.record.state.house.site == index, \
			"One guest curled in her own bed at %s actual %s" % [expected,actual])

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	path.at_mark(Vector3(39.7,2.24,-34.2),.1)
	await _wait(.57)
	if not glen._commit("plant",2,"0000") or not _shelter() or not await _front() or not await _watch():
		return false
	_tap(KEY_E)
	await _step(36)
	_tap(KEY_Q)
	await _wait(.34)
	clock.advance_minutes(N.WAIT)
	await _wait(.21)
	if not await _watch():
		return false
	_tap(KEY_E)
	await _step(38)
	if not _check(glen.record.state.nest.visits == 1,"Accepted the seed in her paws"):
		return false
	_tap(KEY_Q)
	await _wait(.42)
	var friend: int = glen.hedge.mouse.get_instance_id()
	if not await _door(1) or not await _choose("welcome"):
		return false
	await _snap("welcome")
	_tap(KEY_E)
	await _step(16)
	await _snap("run")
	if not _check(glen.mode == "visit_home" and glen.hedge.home.distance > .5 and not glen.hedge.home.settled(),"She goes round the seed case"):
		return false
	await _step(26)
	await _snap("threshold")
	await _step(15)
	await _snap("enter")
	await _step(38)
	await _snap("settled")
	if not _in_bed(1) or not _check(friend == glen.hedge.mouse.get_instance_id(),"The same mouse"):
		return false
	_tap(KEY_Q)
	await _wait(.34)
	if not await _sew(true) or not await _sew(false) or not await _door(0) or not await _choose("relocate"):
		return false
	_tap(KEY_E)
	await _step(26)
	if not _in_bed(0) or not glen.flush() or not await _reload() or not await _door(0):
		return false
	if not _in_bed(0) or not await _choose("visit_home"):
		return false
	await _step(15)
	await _snap("moved")
	_tap(KEY_Q)
	await _wait(.40)
	if not await _sew(false):
		return false
	clock.advance_minutes(glen.G.DAY)
	if not await _front() or not await _choose("mouse"):
		return false
	_tap(KEY_E)
	await _step(10)
	await _snap("coming")
	if not _check(glen.hedge.prompt(glen.record.state) == "" and not N.pending(glen.record.state),"Wait for her to reach the gift"):
		return false
	await _step(64)
	await _snap("crossing")
	await _step(94)
	if not _check(glen.hedge.home.beside_leaf() and glen.hedge.prompt(glen.record.state) == "Leave one seed","She comes the long way round, ready for another seed"):
		return false
	_tap(KEY_E)
	await _step(38)
	await _snap("offered")
	if not _check(N.pending(glen.record.state) and glen.hedge.mouse.has_seed(),"Guest can receive another seed"):
		return false
	_tap(KEY_Q)
	await _wait(.43)
	clock.advance_minutes(N.WAIT)
	await _wait(.33)
	if not await _watch():
		return false
	_tap(KEY_E)
	await _step(38)
	_tap(KEY_Q)
	await _wait(.34)
	return _check(glen.record.state.nest.visits == 2 and not glen.busy() and glen.record.state.house.pockets == 2 \
			and glen.record.state.house.resident >= 0 and glen.flush(),"Two visits and two seams survive in the adventure")
