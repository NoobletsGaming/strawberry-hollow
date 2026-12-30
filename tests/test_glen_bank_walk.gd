extends "res://tests/test_glen_walk.gd"
## Verify the winding route with real character and camera collision.
const HILL := [Vector2(47.55,41.5), Vector2(49.6,41.75), Vector2(51.5,41.9), Vector2(53.5,41.8),
	Vector2(55.15,40.8),Vector2(55.9,39.2),Vector2(56.1,37.2),Vector2(58.6,38.2),
	Vector2(59.25,38.65),Vector2(60.5,37.5),Vector2(62.3,37.1),Vector2(64.4,37.5),Vector2(65,36.9)]

func _here(index: int) -> void:
	await _wait(.08)

func _trail(points: Array) -> bool:
	for k in points.size():
		var point: Vector2 = points[k]
		var target := Vector3(point.x,2.24,-point.y)
		var reached := false
		for i in ceili(3.2/dt):
			await physics_frame
			scene.advance(dt)
			var v: Vector3 = target - path.local_feet
			v.y = 0
			if v.length() < .17:
				reached = true
				break
			var move := v.normalized().rotated(Vector3.UP,-player._camera_yaw)
			player.set_touch_move(Vector2(move.x,move.z)*clampf(v.length(),.32,.80))
		player.set_touch_move(Vector2.ZERO)
		await _wait(.16)
		if not reached or not path.grounded or not glen.contains(path.local_feet):
			return _check(false,"Approach to %s stopped at %s, grounded %s" % [target,path.local_feet,path.grounded])
		var landing: Vector3 = glen.safe_point(path.local_feet)
		if not _check(landing.distance_to(path.local_feet)<.15,"Landing near %s holds %s" % [path.local_feet,landing]):
			return false
		await _here(k)
	return true

func _settle() -> bool:
	if not _fixture() or not await _reload():
		return false
	for action in ["arrive","tickle","mend","brush","mend"]:
		if not glen._commit(action,6 if action == "tickle" else -1):
			return _check(false,"Before the walk, %s failed. %s / %s" % [action,glen._brief,glen.record.problem])
	path.at_mark(Vector3(46.5,2.24,-41.25),-PI/2)
	await _wait(.68)
	return true

func _visit() -> bool:
	if not await _settle() or not await _trail(HILL):
		return false
	if not _check(path.local_feet.distance_to(glen.LAND.resident()) < 1.4,"Reached the fern hollow on foot"):
		return false
	var back := HILL.duplicate()
	back.reverse()
	return await _trail(back)
