extends "res://tests/test_glen_river_visit.gd"
## A roll from the original garden is an alternative to the stranded board.
## Asking Cress to lift the planks uses the very same repair and last knot.

func _visit() -> bool:
	if not await _settle() or not glen._commit("gather_patch",1):
		return false
	await _ready_at(MAP.position_on(glen.river.STOPS.FRIEND+Vector2(-.52,.32)),PI)
	if not await _choose("meet_cress") or not await _press("Hello") or not await _press("Listen"):
		return false
	await _wait(.37)
	var timber := FIX.near_shore(0)
	await _ready_at(timber.origin,-PI*.5)
	for take in 2:
		if not await _choose("lash_together","bark") or not await _press("Hold the rail"):
			return false
		await _beat(.68)
		if not _check(glen.river.scene.stage == 2 and glen.river.cress._mode == "cast","Cress casts across the gap"):
			return false
		await _snap("cast")
		await _beat(1.24)
		await _snap("lifted")
		if take == 0:
			if not await _cancel() or not _check(glen.record.state.house.stock[1] == 1 and \
					glen.record.state.river.timber < 0,"Keep the bark on leaving"):
				return false
			continue
		if not await _press("Pull together"):
			return false
		await _beat(.62)
		await _snap("knot")
		await _beat(2.4)
	var d: Dictionary = glen.record.state
	if not _check(not glen.busy() and d.river.together and d.river.source == "bark" and d.river.board < 0 \
			and d.house.stock[1] == 0 and glen.river.wood._bridge_open[0] and not glen.river.wood._bridge_open[1] \
			and R.valid(d),"One repair from one roll of bark"):
		return false
	if not glen.flush() or not await _reload():
		return false
	await _ready_at(timber.origin,-PI*.5)
	return _check(glen.record.state.river.together and glen.record.state.house.stock[1] == 0 and \
			glen.river.wood._bridge_open[0] and player._controls_enabled,"Cress remembers helping")
