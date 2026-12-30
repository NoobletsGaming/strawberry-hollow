extends "res://tests/test_glen_bank_walk.gd"
## Integrate both sides of the gate and the route from the guest room.
## Only the actual HUD's next bearing is supplied to the walking adapter.
var crossed:=0
var previous_x:=.0
func _follow(target: Vector3, radius: float) -> bool:
	var first: Vector3=path.local_feet
	var remaining:=0.
	for j in ceili(46./dt):
		await physics_frame
		scene.advance(dt)
		var p: Vector3=path.local_feet
		if (p.x<31.48)!=(previous_x<31.48):
			crossed+=1
		previous_x=p.x
		var gap:=Vector2(p.x-target.x,p.z-target.z).length()
		if gap<=radius:
			player.set_touch_move(Vector2.ZERO)
			await _wait(.4)
			return _check(path.grounded and absf(path.local_feet.y-target.y)<1.7,
				"Following the game’s compass reached %s" % target)
		var turn: Vector3=scene.compass.direction(p,target,day.route)
		if j%120==0:print("On foot ",p," next ",turn," destination ",target)
		var step:=turn-p
		step.y=0.
		var m:=step.normalized().rotated(Vector3.UP,-player._camera_yaw)
		player.set_touch_move(Vector2(m.x,m.z)*clampf(gap,.34,.78))
		if p.distance_to(first)<.10:remaining+=dt
		else:
			first=p
			remaining=0.
		if remaining>2.:
			player.set_touch_move(Vector2.ZERO)
			return _check(false,"Compass is stuck at %s, points to %s on the way to %s"%[p,turn,target])
	return _check(false,"Stopped on the way to %s at %s" % [target,path.local_feet])

func _visit() -> bool:
	if not await _settle():return false
	path.at_mark(Vector3(26.93,2.24,-42.32),PI)
	await _wait(.64)
	previous_x=path.local_feet.x
	if not await _follow(glen.LAND.resident(),.48):return false
	if not await _follow(glen.LAND.field_seat().origin,1.02):return false
	if not await _follow(Vector3(26.61,2.2,-42.4),.75):return false
	return _check(crossed==2, "Both gate transitions worked without bouncing")
