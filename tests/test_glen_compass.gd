extends "res://tests/test_glen_river_visit.gd"
## Follow the next landmark exactly as a changing compass would.
func _visit() -> bool:
	if not await _settle():
		return false
	path.at_mark(Vector3(32.05,2.24,-35.4),-PI/2)
	await _wait(.48)
	return await _follow(glen.LAND.resident(),.42) and await _follow(glen.LAND.field_seat().origin,1.02) \
		and await _follow(glen.GATE,.47)
