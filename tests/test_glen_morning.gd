extends "res://tests/test_glen_walk.gd"
## Ordinary walking and real controller buttons. The clock stays on the
## first morning until we explicitly advance it to watch a scheduled job.
var meal
var desk

func _push(primary := true) -> void:
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_X if primary else JOY_BUTTON_B
	pad.pressed = true
	root.push_input(pad,true)
	pad.pressed = false
	root.push_input(pad,true)

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	meal = glen.breakfast
	desk = glen.card
	await _wait(.5)
	if not await _walk([OUT[0],OUT[1],Vector2(26.93,38.12)]):
		return false
	if not _check(meal.prompt == "call" and desk.armed and not day.rounds.armed,"Invitation clear of letters and gifts"):
		return false
	_push()
	await _wait(.32)
	if not _check(meal.table.visible and not glen.record.state.seen and glen.flush(),"Accept before discovering glen"):
		return false
	if not await _walk([Vector2(27,36.8),Vector2(27.56,35.37),Vector2(27.4,33.7),Vector2(26.05,33.22)]):
		return false
	for i in 25:
		if meal.prompt == "join" and desk.armed:
			break
		await _wait(.1)
	if not _check(meal.prompt == "join" and desk.armed and not day.rounds.armed,"Invitation at stool"):
		return false
	var feet: Vector3 = path.local_feet
	_push()
	await _wait(.84)
	if not _check(glen.mode == "meal" and glen.busy() and not glen.flush(),"Sit before camera"):
		return false
	await _wait(1.0)
	await _wait(1.0)
	if not _check(meal._chapter == 1 and desk.armed,"A bite can wait"):
		return false
	_push()
	await _wait(.52)
	await _wait(.39)
	await _wait(1.7)
	await _wait(1.35)
	if not _check(meal._chapter == 2 and desk.armed and feet.distance_to(path.local_feet)<.03,"Ask to come along without moving capsule"):
		return false
	_push()
	await _wait(.5)
	if not _check(glen.G.WALK.together(glen.record.state) and player._controls_enabled and not glen.busy() and not glen.breakfast_active(),"Resume movement, meal saved"):
		return false
	if not await _walk([Vector2(27.5,33.59),Vector2(28.01,35.31),Vector2(31.33,35.37),Vector2(35.52,35.35)]):
		return false
	if not await _walk([Vector2(36.09,38.75)]):
		return false
	await _wait(1.2)
	await _wait(1.95)
	if not _check("puddle" in glen.record.state.outing.stops and meal.company.lesson >= 2.4,"Pip tries twice and leaves space for Chibi"):
		return false
	if not _check(glen.record.owns() and glen.flush(),"Outing belongs to this adventure"):
		return false
	if not await _reload():
		return false
	var d: Dictionary = glen.record.state
	return _check(glen.G.WALK.together(d) and d.outing.stops == ["puddle"] and not glen.breakfast_active() \
			and glen.day.rounds.neighbours.pip == glen.route.guide.pip,"One Pip and the same outing after reloading")
