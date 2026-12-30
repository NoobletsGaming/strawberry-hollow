extends "res://tests/test_glen_walk.gd"
## Exercise the actual spring arm in the first unwatered garden as well
## as the restored hill. The player's full up range includes 58 degrees.
var samples := 0
var nearest := 99.0

func _snap(_label: String) -> void:
	pass

func _floor_height(eye: Vector3) -> float:
	var floor_y: float = glen.LAND.GROUND.render_height(eye.x,eye.z)
	if eye.x < 34.5 and eye.z > -37.4 and eye.z < -33.4:
		floor_y = 2.194
	if glen.LAND.BANK.contains(eye,2):
		floor_y = maxf(floor_y,glen.LAND.BANK.height_at(Vector2(eye.x,eye.z)))
	return floor_y

func _look(face: float, pitch: float, label := "") -> bool:
	player._camera_yaw = face
	player._display_yaw = face
	player._camera_pitch = pitch
	player._display_pitch = pitch
	player._apply_camera_orbit()
	for i in 3:
		await physics_frame
		scene.advance(dt)
	var eye: Vector3 = glen.to_local(scene.gameplay_camera.global_position)
	var floor_y := _floor_height(eye)
	samples += 1
	nearest = minf(nearest,eye.y-floor_y)
	if label != "":
		print("Orbit ",label," at ",eye," floor ",floor_y," hit ",player.camera_arm.get_hit_length())
		await _snap(label)
	if eye.x > 31.45 and eye.y < floor_y+.02:
		return _check(false,"Lens under garden at %s floor %s, from %s yaw %s pitch %s" % [eye,floor_y,path.local_feet,face,pitch])
	return true

func _at(feet: Vector3, label: String) -> bool:
	path.at_mark(feet,-2.18)
	await _wait(.41)
	var ok := await _look(-2.18,.49,label)
	for pitch: float in [.32,.49,.78,deg_to_rad(58)]:
		for i in 8:
			if not await _look(-PI+i*TAU/8.0,pitch,"high" if label == "crown" and i == 3 and pitch > .8 else ""):
				ok = false
	return ok

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	var ok := await _at(Vector3(38.4,2.24,-37.85),"crown")
	if not await _at(Vector3(32.26,2.24,-35.4),"threshold"):
		ok = false
	if not await _at(Vector3(46.92,2.24,-30.28),"south"):
		ok = false
	if not await _at(Vector3(38.75,2.24,-41.98),"north"):
		ok = false
	for action in ["tickle","mend","brush","mend"]:
		if not glen._commit(action,6 if action == "tickle" else -1):
			return _check(false,"Cannot prepare restored path")
	for stop: Array in [[Vector3(52.7,2.24,-41.86),"field"],[glen.LAND.BANK.still_view(),"still"],[glen.LAND.resident(),"far"]]:
		if not await _at(stop[0],stop[1]):
			ok = false
	print("Orbit ",samples," camera positions, nearest measured ground clearance ",nearest)
	return _check(ok,"Floor under the lens throughout the full sweep")
