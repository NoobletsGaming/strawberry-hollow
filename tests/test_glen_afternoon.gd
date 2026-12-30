extends "res://tests/test_glen_walk.gd"
## Sit beside, leave, or simply walk past a real meeting. The route to the
## strawberry always has priority and no tea is taken from Chibi's basket.
const BREAK := preload("res://features/hollow/glen/visitors/afternoon.gd")

func _snap(_label: String) -> void:
	pass

func _step(t: float) -> void:
	for i in ceili(t/.05):
		scene.advance(.05)
	await process_frame

func _phase(goal: float) -> bool:
	for i in 510:
		if not glen.tea.active():
			break
		if glen.tea._phase >= goal:
			await process_frame
			return true
		scene.advance(.05)
	return _check(false,"Did not reach %s. Phase %s / %s / %s" % [goal,glen.tea._phase,glen._visit,glen.record.state.habitat])

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	path.at_mark(Vector3(35.55,2.24,-33.46),PI)
	await _wait(.66)
	if not _check(glen.record.state.seen and not glen.tea.active(),"A quiet breakfast table"):
		return false
	var trial: Dictionary = glen.G.new_garden(600)
	glen.G.apply(trial,"arrive")
	if not _check(not BREAK.off_duty(trial,{"bee":-1,"snail":-2}) and not BREAK.off_duty(trial,{"bee":0,"snail":-1}),"No duplicate postman or delayed pollination"):
		return false
	trial.habitat.carry = "0000"
	if not _check(not BREAK.off_duty(trial,{"bee":-1,"snail":-1}),"No tea with pollen"):
		return false
	clock.advance_minutes(10)
	await _wait(.18)
	if not glen._commit("prop",glen.G.H.BERRY):
		return _check(false,"Could not raise the berry")
	clock.advance_minutes(612.0-fposmod(clock.world_minutes,1440.0))
	await _step(2.3)
	if not _check(glen.record.state.habitat.berry.fed >= 0 and glen.tea.active(),"After the last berry flight, both friends call in. %s / %s / %s" % [glen.record.state.habitat,glen._visit,glen.tea._phase]):
		return false
	var honey: int = glen.record.state.honey
	var fed: int = glen.record.state.habitat.berry.fed
	if not await _phase(.11):
		return false
	await _snap("arrival")
	if not await _choose("two_cups"):
		return false
	for phase: float in [.23,.35,.51,.522,.67,.76,.83]:
		if not await _phase(phase):
			return false
		await _snap("cup")
		if phase == .35 and not _check(not glen.record.state.memories.has("cups"),"Greeting alone is not a memory of two sips"):
			return false
		if phase == .522 and not _check(glen.record.state.memories.has("cups") and glen.keepsakes().size() == 1,"Remember only what I watched"):
			return false
	await _step(6.35)
	if not _check(not glen.busy() and not glen.tea.active() and glen.record.state.honey == honey and glen.record.state.habitat.berry.fed == fed,"Back at work without spending honey or altering fruit"):
		return false
	await _snap("gone")
	clock.advance_minutes(278)
	await _step(1.5)
	if not _check(glen.tea.active(),"They can meet again later") or not await _phase(.32):
		return false
	if not await _choose("two_cups"):
		return false
	_tap(KEY_Q)
	await _wait(.41)
	if not _check(not glen.busy() and glen.tea.active(),"I can walk away without sending my friends away"):
		return false
	clock.advance_minutes(90)
	await _step(.3)
	if not _check(not glen.tea.active() and glen.flush(),"A skipped afternoon does not strand an actor"):
		return false
	if not await _reload():
		return false
	return _check(not glen.tea.active() and glen.keepsakes().size() == 1 and glen.keepsakes()[0].id == "glen_kept_cups","A single memory comes home")
