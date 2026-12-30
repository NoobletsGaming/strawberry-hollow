extends "res://tests/test_glen_walk.gd"
## A legal sequence from the first morning. Place the reed, move the real
## flower, forget the time while exploring, and come back the same way.

func _snap(_label: String) -> void:
	pass

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	path.at_mark(Vector3(36.9,2.24,-37.0),0)
	await _wait(.74)
	var tag: int = glen.record.state.beds[3].tag
	if not await _choose("reed"):
		return false
	await _wait(.26)
	await _snap("reed")
	if not await _choose("move"):
		return false
	await _wait(.26)
	await _snap("loop")
	if not _check(glen.record.state.habitat.moving == 3 and glen.record.state.beds[3].tag == tag,"String stays on the original pot"):
		return false
	if not await _walk([Vector2(39.94,37.0)]) or not await _choose("place"):
		return false
	await _snap("move")
	await _wait(.74)
	await _snap("set")
	if not _check(glen.record.state.beds[3].is_empty() and glen.record.state.beds[4].tag == tag \
			and glen.record.state.habitat.reed == 3 and not glen.G.awake(glen.record.state,4), "Pot arrives with the same roots and a different light"):
		return false
	if not await _choose("reed"):
		return false
	await _wait(.38)
	await _snap("hum")
	if not _check(glen.G.awake(glen.record.state,4) and glen.record.state.habitat.reed == 4,"A humming ribbon opens it again"):
		return false
	if not await _reload():
		return false
	return _check(glen.record.state.habitat.moving == -1 and glen.record.state.habitat.reed == 4 \
		and glen.record.state.beds[4].tag == tag,"Save restored the moves and the flower")
