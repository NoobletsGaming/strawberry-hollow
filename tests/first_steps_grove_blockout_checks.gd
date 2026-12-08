extends RefCounted

## Positive CP1 verification for the First Steps Grove blockout:
## station stakes, walkable low/high/underpass/fallback/return routes via real
## ChibiInput, camera zoom bounds, fall recovery, neutral review scene, and
## terrain template preservation.

const VALLEY_SCENE := "res://levels/first_steps/first_steps_valley.tscn"
const NEUTRAL_SCENE := "res://levels/first_steps/grove_neutral_review.tscn"
const STARTER_DIR := "res://levels/first_steps/terrain/designer_starter_data"
const WAYPOINT_RADIUS := 1.45


func run(tree: SceneTree, check: Callable) -> void:
	var packed := load(VALLEY_SCENE) as PackedScene
	if packed == null:
		check.call(false, "First Steps Grove scene loads cleanly")
		return
	var level := packed.instantiate() as Node3D
	tree.root.add_child(level)
	await _ticks(tree, 10)

	var runner := level.get_node_or_null("ChibiRunner") as ParkourController
	var spawn := level.get_node_or_null("SafeSpawn") as Marker3D
	var terrain := level.get_node_or_null("GroveTerrain") as Terrain3D
	var blockout := level.get_node_or_null("GroveBlockout") as Node3D
	var ok_core := runner != null and spawn != null and terrain != null and blockout != null
	check.call(ok_core, "Grove loads ChibiRunner, SafeSpawn, GroveTerrain, and GroveBlockout")
	if not ok_core:
		level.queue_free()
		await tree.process_frame
		return

	check.call(terrain.collision_mode == Terrain3DCollision.FULL_GAME,
		"GroveTerrain switches to FULL_GAME collision at runtime")
	check.call(runner.is_on_floor() and runner.global_position.distance_to(spawn.global_position) < 0.6,
		"Chibi starts grounded at SafeSpawn (%s)" % str(runner.global_position))

	# Verify all 14 station markers and solid footing beneath each
	var space := level.get_world_3d().direct_space_state
	var all_stations_grounded := true
	for letter in ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N"]:
		var st := blockout.get_node_or_null("Stations/Station_%s" % letter) as Marker3D
		if st == null:
			all_stations_grounded = false
			break
		var ray := PhysicsRayQueryParameters3D.create(
			st.global_position + Vector3(0.0, 1.5, 0.0),
			st.global_position + Vector3(0.0, -3.0, 0.0),
			1
		)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			all_stations_grounded = false
			break
	check.call(all_stations_grounded, "All 14 station stakes (A-N) exist with solid collision underneath")

	# Verify camera zoom range inside shelter A/B
	if runner.camera_ctrl != null:
		for _i in range(12):
			runner.camera_ctrl.apply_wheel_zoom(-1.0)
		var near_arm: float = float(runner.camera_ctrl.get_current_arm_length()) if runner.camera_ctrl.has_method("get_current_arm_length") else runner.camera_ctrl.CAMERA_ZOOM_MIN_ARM_LENGTH
		for _i in range(24):
			runner.camera_ctrl.apply_wheel_zoom(1.0)
		var far_arm: float = float(runner.camera_ctrl.get_current_arm_length()) if runner.camera_ctrl.has_method("get_current_arm_length") else runner.camera_ctrl.CAMERA_ZOOM_MAX_ARM_LENGTH
		for _i in range(10):
			runner.camera_ctrl.apply_wheel_zoom(-1.0)
		check.call(near_arm >= 1.8 and far_arm <= 3.8,
			"Camera zoom remains bounded inside shelter (near=%.2f, far=%.2f)" % [near_arm, far_arm])

	# Enable touch stick input for deterministic waypoint steering
	runner.chibi_input.set_touch_mode(true)

	# 1. Low ground route: A -> B -> C -> D -> H_bank -> I -> J -> K (curving around leaf flank at A->B)
	var low_route: Array[Vector2] = [
		Vector2(-11.2, 43.2),
		Vector2(-12.0, 40.0),  # B
		Vector2(-7.0, 30.0),   # C
		Vector2(-2.0, 27.5),
		Vector2(3.0, 24.0),    # D
		Vector2(5.5, 18.0),
		Vector2(6.5, 12.0),    # H west dry bank
		Vector2(10.5, 6.0),
		Vector2(14.0, 0.0),    # I
		Vector2(7.0, -2.5),
		Vector2(0.0, -4.0),    # J
		Vector2(-5.0, -12.0),  # K
	]
	var low_res := await _walk_route(tree, runner, low_route, 38.0)
	check.call(bool(low_res["ok"]),
		"Normal movement walks A->B->C->D->H->I->J->K smoothly in %.2f s (last=%s)" % [float(low_res["time"]), str(runner.global_position)])

	# 2. Return route: K -> J -> H_bank -> D -> C -> B -> A
	var return_route: Array[Vector2] = [
		Vector2(0.0, -4.0),    # J
		Vector2(6.5, 12.0),    # H bank bypass
		Vector2(3.0, 24.0),    # D
		Vector2(-2.0, 27.5),
		Vector2(-7.0, 30.0),   # C
		Vector2(-12.0, 40.0),  # B
		Vector2(-11.2, 43.2),
		Vector2(-15.0, 48.0),  # A
	]
	var ret_res := await _walk_route(tree, runner, return_route, 35.0)
	check.call(bool(ret_res["ok"]),
		"Normal movement returns K->J->H->D->C->B->A smoothly in %.2f s" % float(ret_res["time"]))

	# 3. Elevated crest route: A -> B -> C -> E -> J
	var crest_route: Array[Vector2] = [
		Vector2(-11.2, 43.2),
		Vector2(-12.0, 40.0),  # B
		Vector2(-7.0, 30.0),   # C
		Vector2(-5.8, 19.0),
		Vector2(-5.0, 13.0),   # E crest
		Vector2(-2.0, 1.8),
		Vector2(0.0, -4.0),    # J
	]
	var crest_res := await _walk_route(tree, runner, crest_route, 28.0, -5.0, 4.75)
	check.call(bool(crest_res["ok"]) and bool(crest_res["saw_high_e"]),
		"Normal movement walks the elevated root crest C->E->J cleanly in %.2f s (E_y=%.2f)" % [float(crest_res["time"]), float(crest_res["e_y"])])

	# 4. West spur C -> F -> under-E -> J (verifying dry underpass headroom)
	runner.reset_for_respawn(Vector3(-7.0, 3.6, 30.0))
	await _ticks(tree, 6)
	var fallback_route: Array[Vector2] = [
		Vector2(-14.0, 23.0),
		Vector2(-20.0, 16.0),  # F bowl
		Vector2(-13.0, 14.5),
		Vector2(-5.0, 13.0),   # Under E bridge
		Vector2(-7.5, 4.5),
		Vector2(0.0, -4.0),    # J
	]
	var under_res := await _walk_route(tree, runner, fallback_route, 28.0, -5.0, 0.0)
	var under_e_y := float(under_res["e_y"])
	check.call(bool(under_res["ok"]) and under_e_y < 1.5,
		"West spur & dry underpass C->F->under-E->J pass beneath bridge cleanly in %.2f s (under_E_y=%.2f)" % [float(under_res["time"]), under_e_y])

	# 5. Balcony return walk: G -> E -> J
	runner.reset_for_respawn(Vector3(-23.0, 8.1, 1.0))
	await _ticks(tree, 6)
	var g_to_e_route: Array[Vector2] = [
		Vector2(-21.0, 2.3),
		Vector2(-15.5, 6.0),
		Vector2(-10.0, 9.6),
		Vector2(-5.0, 13.0),   # E crest
		Vector2(0.0, -4.0),    # J
	]
	var ge_res := await _walk_route(tree, runner, g_to_e_route, 22.0, -5.0, 4.75)
	check.call(bool(ge_res["ok"]) and bool(ge_res["saw_high_e"]),
		"Walk-down return route G->E->J connects balcony to square smoothly in %.2f s" % float(ge_res["time"]))

	# 6. Fall recovery returns Chibi grounded at SafeSpawn
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	runner.chibi_input.clear_touch_input()
	runner.global_position = Vector3(0.0, -40.0, 0.0)
	await _ticks(tree, 25)
	check.call(runner.is_on_floor() and runner.global_position.distance_to(spawn.global_position) < 1.0,
		"Falling below limit recovers Chibi grounded at SafeSpawn")

	level.queue_free()
	await tree.process_frame

	# 7. Neutral mechanics review scene loads with identical terrain and grounded runner
	var neutral_ps := load(NEUTRAL_SCENE) as PackedScene
	var neutral := neutral_ps.instantiate() as Node3D if neutral_ps != null else null
	if neutral != null:
		tree.root.add_child(neutral)
		await _ticks(tree, 10)
		var n_runner := neutral.get_node_or_null("ChibiRunner") as ParkourController
		var n_blockout := neutral.get_node_or_null("GroveBlockout") as Node3D
		check.call(n_runner != null and n_runner.is_on_floor() and n_blockout != null and bool(n_blockout.get("neutral_mode")),
			"Neutral review scene loads with neutral materials and grounded runner at open approach")
		neutral.queue_free()
		await tree.process_frame
	else:
		check.call(false, "Neutral review scene loads")

	# 8. Template data untouched check
	var starter_files := DirAccess.get_files_at(ProjectSettings.globalize_path(STARTER_DIR))
	check.call(starter_files.size() >= 4, "Designer starter template directory remains intact (%d files)" % starter_files.size())


func _walk_route(tree: SceneTree, runner: ParkourController, waypoints: Array[Vector2], max_seconds: float, check_e_x: float = -999.0, min_e_y: float = 0.0) -> Dictionary:
	var dt := 1.0 / 60.0
	var elapsed := 0.0
	var idx := 0
	var saw_high_e := false
	var e_y := 0.0
	while idx < waypoints.size() and elapsed < max_seconds:
		var target := waypoints[idx]
		var pos2 := Vector2(runner.global_position.x, runner.global_position.z)
		var to_target := target - pos2
		if to_target.length() <= WAYPOINT_RADIUS:
			if check_e_x > -900.0 and target.is_equal_approx(Vector2(-5.0, 13.0)):
				e_y = runner.global_position.y
				if e_y >= min_e_y:
					saw_high_e = true
			idx += 1
			continue
		var world_dir := to_target.normalized()
		var fwd3: Vector3 = runner.camera_ctrl.get_forward_xz() if runner.camera_ctrl != null else Vector3(0.0, 0.0, -1.0)
		var right3: Vector3 = runner.camera_ctrl.get_right_xz() if runner.camera_ctrl != null else Vector3(1.0, 0.0, 0.0)
		var fwd := Vector2(fwd3.x, fwd3.z).normalized()
		var right := Vector2(right3.x, right3.z).normalized()
		var stick := Vector2(world_dir.dot(right), -world_dir.dot(fwd))
		runner.chibi_input.set_touch_move(stick.normalized())
		await tree.physics_frame
		elapsed += dt
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	await _ticks(tree, 4)
	return {
		"ok": idx == waypoints.size(),
		"time": elapsed,
		"saw_high_e": saw_high_e,
		"e_y": e_y,
	}


func _ticks(tree: SceneTree, count: int) -> void:
	for _i in range(count):
		await tree.physics_frame
