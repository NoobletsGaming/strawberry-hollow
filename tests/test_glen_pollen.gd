extends "res://tests/test_glen_walk.gd"
## Real hand, real brush, real line. A pause before the stroke should
## never leave a seed or take a brushful of pollen.
func _frame(_label: String) -> void:
	pass

func _reach(action: String, cancel: bool) -> bool:
	for i in glen.entries.size():
		if glen._current.verb == action and glen.card.armed:
			_tap(KEY_E)
			break
		_tap(KEY_Q)
		await _wait(.3)
	if not _check(glen.mode == action,"Start "+action):
		return false
	var before: Dictionary = glen.record.state.duplicate(true)
	await _wait(.40)
	if not _check(glen.busy() and before == glen.record.state,"No change while approaching "+action):
		return false
	if cancel:
		_tap(KEY_Q)
		await _wait(.32)
		return _check(not glen.busy() and player._controls_enabled and before == glen.record.state,"Step away from "+action)
	await _frame(action+"-ready")
	while glen._touching and glen._time < .90 and not glen._touching._contact:
		await _wait(dt)
	if not _check(glen._touching and glen._touching._contact and glen._success,"Contact for "+action):
		return false
	var tip: float = glen._touching.contact_error
	print("BRISTLES ",action," ",tip)
	await _frame(action+"-touch")
	await _wait(.16)
	await _frame(action+"-dust")
	await _wait(.75)
	return _check(tip < .051 and not glen.busy() and player._controls_enabled and not glen.has_node("TwigBrush"),"Bristles met the flower and Chibi put her brush away")

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	if not glen._commit("arrive"):
		return false
	path.at_mark(Vector3(36.86,2.24,-37.24),-PI/2)
	await _wait(.76)
	if not await _reach("pollen",true) or not await _reach("pollen",false):
		return false
	path.at_mark(Vector3(37.56,2.24,-34.0),PI)
	await _wait(.54)
	if not await _reach("cross",true) or not await _reach("cross",false):
		return false
	return _check(glen.record.state.lines.has("0100") and glen.record.state.brush == "", "The stroke kept one Bumblecup")
