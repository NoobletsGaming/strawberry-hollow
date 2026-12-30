extends "res://tests/test_glen_walk.gd"
## Follow an actual bee, change a route, eat the fruit, and come back.
const H := preload("res://features/hollow/glen/habitat.gd")

func _snap(_label: String) -> void:
	pass

func _settle(s: float) -> void:
	for i in ceili(s/.06):
		scene.advance(.06)
	await _wait(.12)

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	path.at_mark(Vector3(42.77,2.24,-39.56),0)
	await _wait(.65)
	if not _check(glen.record.state.seen and not glen.record.state.habitat.learned,"First steps do not mark an unseen berry"):
		return false
	if not await _walk([Vector2(45.25,39.45)]):
		return false
	if not _check(glen.record.state.habitat.learned,"Walk beside a strawberry"):
		return false
	await _snap("low")
	clock.advance_minutes(10)
	await _settle(5.0)
	if not _check(glen._visit.bee == H.RAIL,"The visitor waits at the low rail"):
		return false
	if not await _choose("berry"):
		return false
	await _settle(.4)
	await _snap("wait")
	clock.advance_minutes(10)
	_tap(KEY_Q)
	await _wait(.44)
	if not await _choose("prop"):
		return false
	await _settle(.5)
	if not _check(glen.record.state.habitat.berry.raised and glen.nursery.tin.lift() >= .31,"Stand it on the seed tin"):
		return false
	await _snap("raised")
	clock.advance_minutes(10)
	await _settle(5.0)
	if not _check(glen._visit.bee == H.BERRY,"A clear flight to the flower"):
		return false
	if not await _choose("berry"):
		return false
	await _settle(.4)
	await _snap("landing")
	clock.advance_minutes(10)
	await _settle(.25)
	await _snap("dust")
	clock.advance_minutes(98)
	await _settle(1.4)
	await _snap("blush")
	clock.advance_minutes(54)
	await _settle(.48)
	await _snap("ripe")
	_tap(KEY_Q)
	await _wait(.39)
	if not _check(H.ripe(glen.record.state),"The pollinated flower becomes a strawberry") or not await _choose("gather"):
		return false
	if not _check(glen.record.state.fruit == 1 and not H.ripe(glen.record.state),"Pick one without damaging the roots"):
		return false
	await _snap("picked")
	path.at_mark(Vector3(35.65,2.24,-33.26),PI)
	await _wait(.68)
	if not await _choose("picnic") or not _check(glen.record.state.lines.has("5555"),"A bun for two at the table"):
		return false
	if not await _reload():
		return false
	return _check(glen.record.state.habitat.berry.raised and glen.record.state.fruit == 0 \
		and glen.record.state.lines.has("5555"),"Home still remembers the seed tin and the picnic")
