extends "res://tests/test_glen_walk.gd"
## A plain level exit between postcards used to write only the simulation.
## Make the two saves straddle several ticks, then turn pages both ways.
func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	var initial:float=clock.world_minutes
	if not _check(scene.album.slots.manual(1,"Early mist"),"Early page"):return false
	var before:=FileAccess.get_file_as_string(scene.album.slots.path(1))
	for gap:float in [6.25,8.77,2.9]:
		clock.advance_minutes(gap)
		var now:float=clock.world_minutes
		await _wait(.38)
		var sim:SimWorld=scene.trip._simulation.sim.world
		var expected:=floori((now-sim.start_minute)/SimWorld.TICK_MINUTES)
		if not _check(sim.tick==expected,"An ordinary step, tick %s at %.3f"%[sim.tick,now]):return false
		# Intentionally no Atlas button or explicit save before the close.
		if not await _reload():return false
		if not _check(absf(clock.world_minutes-now)<.0001 and scene.trip._simulation.sim.world.tick==expected,
				"On return the same clock and garden at %.3f, got %.3f" % [now,clock.world_minutes]):return false
		if not _check(scene.album.slots.manual(2,"After the walk"),"Can still save after a plain close"):return false
	var last:float=clock.world_minutes
	if not _check(before==FileAccess.get_file_as_string(scene.album.slots.path(1)),"Early page stays intact"):return false
	for slot in [1,2,1,2]:
		if not scene.album.slots.activate(slot) or not await _reload():return false
		if not _check(absf(clock.world_minutes-(initial if slot==1 else last))<.0001,
				"Leaving one page never overwrites the time of the next"):return false
	return true
