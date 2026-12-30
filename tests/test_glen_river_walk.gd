extends "res://tests/test_glen_compass.gd"
## Cross both ways with the real runner and a compass that changes while
## walking. Each side can be the sole connection on a restored page.
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const FIX := preload("res://features/hollow/glen/land/bridge_repair.gd")
const DRIFT := preload("res://features/hollow/glen/land/stormfall.gd")

func _visit() -> bool:
	if not await _settle():
		return false
	path.at_mark(glen.LAND.resident(),-PI*.72)
	await _wait(.52)
	var river = glen.river
	if not _check(river._ready_to_play,"A high-bank restore has its complete path"):
		return false
	var timber := FIX.near_shore(0).origin
	var living := FIX.near_shore(1).origin
	var far := MAP.overlook_pose(1).origin
	if not _check(not glen.contains(far) and glen.safe_point(far).x < 82.2 and \
			glen.trail_points(path.local_feet,far).is_empty(),"No stranded restore or directions across a missing bridge"):
		return false
	if not await _follow(DRIFT.stance().origin,.31):
		return false
	if not _check(glen.record.state.river.arrived >= 0 and glen._commit("lift_board"),"Walk to the old board"):
		return false
	if not await _follow(timber,.35) or not glen._commit("build_crossing",-1,"drift"):
		return false
	await _wait(.25)
	if not await _follow(far,.40):
		return false
	if not _check(glen.record.state.river.east >= 0 and glen.contains(far),"A real crossing opens the far bank"):
		return false
	if not await _follow(living,.35):
		return false
	if not glen._commit("meet_cress") or not glen._commit("grow_crossing",-1,"1111"):
		return false
	await _wait(.25)
	if not await _follow(far,.42):
		return false
	return await _follow(glen.LAND.resident(),.47)
