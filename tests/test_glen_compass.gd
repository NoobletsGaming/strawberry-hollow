extends "res://tests/test_glen_bank_walk.gd"
## Follow the next landmark exactly as a changing compass would.
func _follow(goal: Vector3, radius: float) -> bool:
	for i in ceili(32.0/dt):
		await physics_frame
		scene.advance(dt)
		var here: Vector3 = path.local_feet
		var distance := Vector2(here.x-goal.x,here.z-goal.z).length()
		if distance <= radius:
			player.set_touch_move(Vector2.ZERO)
			await _wait(.24)
			return _check(path.grounded and glen.contains(path.local_feet),"Walked to %s at %s" % [goal,path.local_feet])
		var marks: PackedVector3Array = glen.trail_points(here,goal)
		if marks.is_empty():
			return _check(false,"No direction from %s to %s" % [here,goal])
		var next := marks[0]-here
		next.y = 0
		var direction := next.normalized().rotated(Vector3.UP,-player._camera_yaw)
		player.set_touch_move(Vector2(direction.x,direction.z)*clampf(distance,.30,.78))
		if i % 120 == 0:
			print("Compass ",here," to ",marks[0]," -> ",goal)
	return _check(false,"Stopped on the way to %s at %s" % [goal,path.local_feet])

func _visit() -> bool:
	if not await _settle():
		return false
	path.at_mark(Vector3(32.05,2.24,-35.4),-PI/2)
	await _wait(.48)
	return await _follow(glen.LAND.resident(),.42) and await _follow(glen.LAND.field_seat().origin,1.02) \
		and await _follow(glen.GATE,.47)
