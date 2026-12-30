extends "res://tests/test_glen_ferry_visit.gd"
const HOLLOW := MAP.RAIN

func _visit() -> bool:
	if not await _reach():
		return false
	var bank := Vector2(96.80,-33.19)
	await _ready_at(MAP.position_on(bank),-PI*.5)
	if not _check(glen.rain.installed,"An approaching player sees all the water"):
		return false
	for place: Vector2 in [HOLLOW.LEAF,HOLLOW.STONE,HOLLOW.LAUNCH,HOLLOW.WATCH,HOLLOW.LOOK,HOLLOW.TURN]:
		var mark := HOLLOW.point(place)
		if not await _follow(mark,.22):
			return false
		if not _check(glen.floor_tag(path.local_feet.x,path.local_feet.z) == &"soil" and glen.safe_point(path.local_feet).distance_to(path.local_feet)<.14,"Feet beside the pool on solid ground"):
			return false
	var prior: Vector3 = path.local_feet
	if not glen.flush() or not await _reload():
		return false
	await _ready_at(glen.safe_point(prior),PI)
	if not _check(glen.rain.visible and glen.rain.installed and glen.contains(path.local_feet) \
		and prior.distance_to(path.local_feet)<.13,"Restore to the original side of the water"):
		return false
	return await _follow(MAP.position_on(Vector2(98.0,-41.6)),.45)
