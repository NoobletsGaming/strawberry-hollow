extends RefCounted
## Drive the Adaptive player from the authored dry spawn through the creek and out.

func run(tree: SceneTree, check: Callable) -> void:
	var level := preload("res://tests/fixtures/river_course_fixture.tscn").instantiate() as Node3D
	tree.root.add_child(level)
	for _tick in 8:
		await tree.physics_frame
	var player := level.get_node("Player") as ChibiPlayer
	var water := level.get_node("CreekWater") as WaterBody3D
	var spawn := level.get_node("SafeSpawn") as Marker3D
	var adapter := ChibiWaterAdapter.new()
	level.add_child(adapter)
	adapter.bind(player.chibi, player.chibi.get_node("AnimationPresenter"), player,
		Callable(), player.chibi.get_node("TraversalController"))
	player.orient_camera_to(Transform3D.IDENTITY)
	check.call(Vector2(player.chibi.global_position.x - spawn.global_position.x,
		player.chibi.global_position.z - spawn.global_position.z).length() < 0.35
		and adapter.get_active_water() == null, "The creek walk starts on dry ground")
	var observations := {"wade": false, "swim": false, "distance": 0.0}
	var approach: Array[Vector2] = [Vector2(-5, 18), Vector2(-10, 8), Vector2(-15, 0), Vector2(-18, -8)]
	var reached := await _drive(tree, player, adapter, approach, observations)
	check.call(reached and adapter.get_active_water() == null, "The player follows the dry trail to the creek")
	var entry: Array[Vector2] = [Vector2(-18, -10.5), Vector2(-18, -12.5), Vector2(-17, -14.5),
		Vector2(-16, -16), Vector2(-14, -18), Vector2(-8.5, -17.5)]
	reached = await _drive(tree, player, adapter, entry, observations)
	check.call(reached and observations.wade and observations.swim and adapter.get_active_water() == water,
		"The trail enters the wading shelf and swimming bend")
	check.call(float(observations.distance) > 40.0, "The route uses continuous movement over 40 metres")
	var before_dive := player.chibi.global_position.y
	player.set_touch_actions(false, true)
	for _tick in 30:
		await tree.physics_frame
	var dive := player.chibi.global_position.y
	player.set_touch_actions(true, false)
	for _tick in 60:
		await tree.physics_frame
	player.set_touch_actions(false, false)
	check.call(dive < before_dive - 0.15 and player.chibi.global_position.y > dive + 0.15
		and adapter.get_active_water() == water, "The player dives and rises in the creek")
	var exit_route: Array[Vector2] = [Vector2(-2.5, -22), Vector2(1, -19.9), Vector2(5.5, -17.3), Vector2(7, -16)]
	reached = await _drive(tree, player, adapter, exit_route, observations)
	check.call(reached and adapter.get_active_water() == null, "The player walks up the east bank")
	var exit_position := player.chibi.global_position
	var dry_route: Array[Vector2] = [Vector2(8.5, -15)]
	reached = await _drive(tree, player, adapter, dry_route, observations)
	check.call(reached and player.chibi.global_position.distance_to(exit_position) > 0.8,
		"Ground movement remains responsive after leaving water")
	var reentry: Array[Vector2] = [Vector2(5.5, -17.3), Vector2(-2.5, -22), Vector2(-8.5, -17.5)]
	reached = await _drive(tree, player, adapter, reentry, observations)
	check.call(reached and adapter.get_active_water() == water
		and adapter.get_water_state().get("swimming", false), "The player can swim back into the creek")
	reached = await _drive(tree, player, adapter, exit_route, observations)
	check.call(reached and adapter.get_active_water() == null, "A second swim returns to dry ground")
	level.queue_free()
	await tree.process_frame

func _drive(tree: SceneTree, player: ChibiPlayer, adapter: ChibiWaterAdapter,
		points: Array[Vector2], observations: Dictionary) -> bool:
	for target in points:
		var reached := false
		for _tick in 500:
			var pos := player.chibi.global_position
			var delta := target - Vector2(pos.x, pos.z)
			if delta.length() <= 1.1:
				reached = true
				break
			player.set_touch_move(delta.normalized())
			await tree.physics_frame
			await tree.process_frame
			var next := player.chibi.global_position
			observations.distance = float(observations.distance) + Vector2(next.x - pos.x, next.z - pos.z).length()
			var state := adapter.get_water_state()
			observations.wade = observations.wade or (state.in_water and not state.swimming)
			observations.swim = observations.swim or state.swimming
			if next.y < -10:
				break
		player.set_touch_move(Vector2.ZERO)
		if not reached:
			return false
	return true
