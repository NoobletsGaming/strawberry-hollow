extends "res://tests/test_glen_orbit.gd"
## The high ground sits above the meadow shell. Sweep the same spring arm
## over water, the shoulder of each slope and both restored walkways.
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const FIX := preload("res://features/hollow/glen/land/bridge_repair.gd")

func _floor_height(eye: Vector3) -> float:
	if eye.x < 65.4:
		return super._floor_height(eye)
	var here := Vector2(eye.x,eye.z)
	var floor_y := MAP.terrain(here)
	if absf(eye.x - MAP.stream_x(eye.z)) <= MAP.stream_width(eye.z):
		floor_y = maxf(floor_y,MAP.water_y(eye.z))
	for i in 2:
		if glen.river.wood._bridge_open[i] and MAP._bridge_contains(here,i):
			floor_y = maxf(floor_y,MAP.bridge_y(here,i))
	return floor_y

func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	for action in ["arrive","tickle","mend","brush","mend"]:
		if not glen._commit(action,6 if action == "tickle" else -1):
			return _check(false,"Restore Fern Bank")
	var ok := true
	for p: Vector2 in [MAP.WEST[1],Vector2(69.55,-35.3),Vector2(71.35,-42.66),MAP.VIEWS[0]]:
		if not await _at(MAP.position_on(p,false,false),"near"+str(p.x)):
			ok = false
	var timber := FIX.near_shore(0).origin
	if not await _at(timber,"missing"):
		ok = false
	if not glen._commit("lift_board") or not glen._commit("build_crossing",-1,"drift") \
			or not glen._commit("meet_cress") or not glen._commit("grow_crossing",-1,"1111"):
		return _check(false,"Open both crossings")
	for i in 2:
		var ends := MAP.bridge_ends(i)
		for t: float in [.19,.52,.89]:
			var q := ends[0].lerp(ends[1],t)
			if not await _at(MAP.position_on(Vector2(q.x,q.z)),"bridge%s-%s" % [i,t]):
				ok = false
	for pose: Transform3D in [MAP.overlook_pose(1),MAP.plot_pose(0),MAP.plot_pose(1)]:
		if not await _at(pose.origin,"far"+str(pose.origin.z)):
			ok = false
	print("Clover Reach orbit ",samples," views, nearest measured ground clearance ",nearest)
	return _check(ok and nearest >= .02,"Neither soil nor water above the camera")
