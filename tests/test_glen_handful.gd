extends "res://tests/test_glen_cottage_walk.gd"
## Cancel a lift and a set-down before and after the hands have taken the
## weight. The single saved bundle stays where the last contact put it.

func _tap_to(action: String, seconds: float) -> bool:
	for i in glen.entries.size():
		if glen._current.verb == action and glen.card.armed:
			_tap(KEY_E)
			await _step(seconds)
			if not _check(glen.mode == "tend" and glen.work.active,"Hands reached for "+action):
				return false
			_tap(KEY_ESCAPE)
			await _wait(.46)
			return _check(not glen.busy() and player._controls_enabled,"Cancel freely")
		_tap(KEY_Q)
		await _wait(.28)
	return _check(false,"Expected "+action+" among "+str(glen.entries))

func _state(stock: int, carry: bool, where: int) -> bool:
	var h: Dictionary = glen.record.state.house
	var c = glen.cottage
	for i in 2:
		if c.stacks[i].visible != (i == where) or h.heaps[i] != (1 if i == where else 0):
			return _check(false,"Wrong physical pile %s" % [h.heaps])
	return _check(h.stock[2] == stock and h.carry == carry and c.bundle.visible == carry \
		and not glen.work._seed.visible and glen.flush(),"Single armful %s in hands %s at stake %s" % [stock,carry,where])

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	path.at_mark(S.PATCH[2]+Vector3(0,.04,-1.06),PI)
	await _wait(.72)
	if not await _tap_to("gather_patch",.62) or not _state(0,false,-1) or not S.M.available(glen.record.state,2):
		return false
	if not await _tap_to("gather_patch",1.45) or not _state(0,true,-1) or S.M.available(glen.record.state,2):
		return false
	if not await _reload() or not await _front(1) or not _state(0,true,-1):
		return false
	if not await _tap_to("put_down",.83) or not _state(0,true,-1):
		return false
	if not await _tap_to("put_down",1.44) or not _state(1,false,1):
		return false
	if not await _reload() or not await _front(1) or not _state(1,false,1):
		return false
	if not await _tap_to("carry_again",.66) or not _state(1,false,1):
		return false
	if not await _choose("carry_again") or not _state(0,true,-1):
		return false
	if not await _front(0) or not await _choose("put_down") or not _state(1,false,0):
		return false
	return await _reload() and await _front(0) and _state(1,false,0)
