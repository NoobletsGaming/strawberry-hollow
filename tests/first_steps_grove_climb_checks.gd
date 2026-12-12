extends RefCounted

## CP2 Automated Climb & Return Route Verification for First Steps Grove.
## Runs 10 purposeful climb/drop-retry/corner/summit attempts using Keyboard InputMap
## actions and 10 purposeful attempts using simulated Touch HUD inputs, plus
## return ridge, reverse approach, max zoom (3.7 m), and under-E clearance checks.

const VALLEY_SCENE := "res://levels/first_steps/first_steps_valley.tscn"
const NEUTRAL_SCENE := "res://levels/first_steps/grove_neutral_review.tscn"
const WALL_CLIMB_MOTION := preload("res://features/runner/climbing/wall_climb_motion.gd")

enum InputMode { KEYBOARD, TOUCH }


func run(tree: SceneTree, check: Callable) -> void:
	var packed := load(VALLEY_SCENE) as PackedScene
	if packed == null:
		check.call(false, "First Steps Valley loads for CP2 climb verification")
		return
	var level := packed.instantiate() as Node3D
	tree.root.add_child(level)
	await _ticks(tree, 12)

	var runner := level.get_node_or_null("ChibiRunner") as ParkourController
	var blockout := level.get_node_or_null("GroveBlockout") as Node3D
	var climb_wall := blockout.get_node_or_null("WestClimbSpur/BarkClimbCorner") as Node3D if blockout != null else null
	var climb_apron := blockout.get_node_or_null("WestClimbSpur/ClimbApron") as Node3D if blockout != null else null
	var ramp_f := blockout.get_node_or_null("WestClimbSpur/ApproachRampF") as Node3D if blockout != null else null
	var station_g := blockout.get_node_or_null("Stations/Station_G") as Marker3D if blockout != null else null
	var station_e := blockout.get_node_or_null("Stations/Station_E") as Marker3D if blockout != null else null

	var setup_ok := runner != null and blockout != null and climb_wall != null \
		and climb_apron != null and ramp_f != null and station_g != null and station_e != null
	check.call(setup_ok, "Grove exposes BarkClimbCorner, ClimbApron, ApproachRampF, and Station_E/G markers")
	if not setup_ok:
		level.queue_free()
		await tree.process_frame
		return

	# 1. Capability, groups, and camera envelope checks
	var cap: Object = climb_wall.call("get_climb_capability") if climb_wall.has_method("get_climb_capability") else null
	var deck := climb_wall.get_node_or_null("GeneratedCollision/SummitDeck") as StaticBody3D
	check.call(
		climb_wall.is_in_group("climbable_wall") and climb_wall.is_in_group("tower_corner_route")
		and cap != null and deck != null and deck.is_in_group("grove_climb_summit")
		and not _is_in_climbable_group(climb_apron) and not _is_in_climbable_group(ramp_f),
		"BarkClimbCorner enables corner capability while ClimbApron and ApproachRampF stay non-climbable floors"
	)

	var clearance_ok := _check_climb_camera_clearance(level, climb_wall)
	check.call(clearance_ok, "Approach (+Z) and West (-X) climb faces stay collision-free within 4.0 m outward")

	# 2. Approach walkability: Station F -> ApproachRampF -> ClimbApron
	var approach_walk_ok := await _walk_f_to_apron(tree, runner, climb_wall)
	check.call(approach_walk_ok, "Walking Station F -> ApproachRampF reaches ClimbApron cleanly without snagging")

	# 3. Ten purposeful attempts on Keyboard + ten purposeful attempts on Touch
	var kb_passes := 0
	var kb_collider_fails := 0
	for idx in 10:
		var res := await _run_attempt(tree, runner, climb_wall, InputMode.KEYBOARD, idx)
		if bool(res["ok"]):
			kb_passes += 1
		elif String(res["class"]) == "collider_issue":
			kb_collider_fails += 1

	var touch_passes := 0
	var touch_collider_fails := 0
	for idx in 10:
		var res := await _run_attempt(tree, runner, climb_wall, InputMode.TOUCH, idx)
		if bool(res["ok"]):
			touch_passes += 1
		elif String(res["class"]) == "collider_issue":
			touch_collider_fails += 1

	_release_all_inputs(runner)
	check.call(kb_passes >= 9 and kb_collider_fails == 0,
		"Keyboard climb suite completes %d/10 purposeful attempts (%d collider issues)" % [kb_passes, kb_collider_fails])
	check.call(touch_passes >= 9 and touch_collider_fails == 0,
		"Touch HUD climb suite completes %d/10 purposeful attempts (%d collider issues)" % [touch_passes, touch_collider_fails])

	# 4. Walk-down G -> E, reverse approach E -> G, grazing lip, max zoom 3.7 m, look-back under E
	var return_and_reverse_ok := await _verify_return_reverse_and_underpass(tree, runner, climb_wall, station_e, station_g)
	check.call(return_and_reverse_ok,
		"G->E return, E->G reverse climb deck entry, 3.7 m zoom, and under-E look-back stay snag-free")

	_release_all_inputs(runner)
	level.queue_free()
	await tree.process_frame

	# 5. Neutral review scene opens directly at F approach facing BarkClimbCorner
	var neutral_ps := load(NEUTRAL_SCENE) as PackedScene
	var neutral := neutral_ps.instantiate() as Node3D if neutral_ps != null else null
	if neutral != null:
		tree.root.add_child(neutral)
		await _ticks(tree, 8)
		var n_runner := neutral.get_node_or_null("ChibiRunner") as ParkourController
		var n_wall := neutral.get_node_or_null("GroveBlockout/WestClimbSpur/BarkClimbCorner") as Node3D
		var spawn_to_f := Vector2(n_runner.global_position.x + 20.0, n_runner.global_position.z - 16.0).length() if n_runner != null else 99.0
		check.call(n_runner != null and n_runner.is_on_floor() and n_wall != null and spawn_to_f < 0.75,
			"Neutral review scene starts grounded at F approach (pos=%s)" % str(n_runner.global_position if n_runner != null else Vector3.ZERO))
		neutral.queue_free()
		await tree.process_frame
	else:
		check.call(false, "Neutral review scene loads")


func _is_in_climbable_group(node: Node) -> bool:
	if node.is_in_group("climbable_wall"):
		return true
	for child in node.get_children():
		if _is_in_climbable_group(child):
			return true
	return false


func _check_climb_camera_clearance(level: Node3D, climb_wall: Node3D) -> bool:
	var space := level.get_world_3d().direct_space_state
	var probes := [
		[climb_wall.to_global(Vector3(-0.4, 2.0, 2.55)), climb_wall.to_global(Vector3(-0.4, 2.0, 6.20))],
		[climb_wall.to_global(Vector3(-2.55, 2.5, 1.4)), climb_wall.to_global(Vector3(-6.20, 2.5, 1.4))],
	]
	for pair in probes:
		var ray := PhysicsRayQueryParameters3D.create(pair[0], pair[1], 1)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			return false
	return true


func _walk_f_to_apron(tree: SceneTree, runner: ParkourController, climb_wall: Node3D) -> bool:
	runner.chibi_input.set_touch_mode(true)
	runner.reset_for_respawn(Vector3(-20.0, 2.1, 16.0))
	await _ticks(tree, 8)
	var apron_target := climb_wall.to_global(Vector3(0.0, 0.0, 4.4))
	for _t in range(420):
		var delta := Vector2(apron_target.x - runner.global_position.x, apron_target.z - runner.global_position.z)
		if delta.length() < 0.85 and runner.global_position.y >= 4.15 and runner.is_on_floor():
			runner.chibi_input.set_touch_move(Vector2.ZERO)
			await _ticks(tree, 4)
			return true
		_drive_world_dir(runner, InputMode.TOUCH, delta.normalized())
		await tree.physics_frame
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	return false


func _run_attempt(tree: SceneTree, runner: ParkourController, climb_wall: Node3D, mode: InputMode, idx: int) -> Dictionary:
	var mode_name := "keyboard" if mode == InputMode.KEYBOARD else "touch"
	var kind := ""
	if idx < 3:
		kind = "standing_full_corner_summit"
	elif idx < 6:
		kind = "diagonal_shimmy_corner_summit"
	elif idx < 8:
		kind = "drop_or_miss_retry"
	else:
		kind = "alternate_mid_hold_summit"

	var local_start := Vector3(0.0, 0.05, 3.85)
	var start_yaw_offset := 0.0
	if idx >= 3 and idx < 6:
		local_start = Vector3(0.75, 0.05, 4.35)
		start_yaw_offset = 0.35 # ~20 deg diagonal run approach toward ApproachHold_R0_Main
	var world_start := climb_wall.to_global(local_start)
	var face_yaw := climb_wall.global_rotation.y + start_yaw_offset
	if mode == InputMode.TOUCH:
		runner.chibi_input.set_touch_mode(true)
	else:
		runner.chibi_input.set_touch_mode(false)
	_release_all_inputs(runner)
	runner.reset_for_respawn(world_start)
	runner.rotation.y = face_yaw
	if runner.camera_ctrl != null:
		runner.camera_ctrl.set("yaw", face_yaw)
		runner.camera_ctrl.set("pitch", -0.18)
	await _ticks(tree, 8)

	# Step A: Approach & catch ApproachHold_R0_Main
	var approach_dir := (climb_wall.to_global(Vector3(0.0, 0.0, 2.38)) - runner.global_position)
	approach_dir.y = 0.0
	var caught := false
	if idx >= 3 and idx < 6:
		caught = await _walk_forward_stick(tree, runner, mode, "Climbing", 180)
	else:
		caught = await _walk_until_state(tree, runner, mode, approach_dir.normalized(), "Climbing", 160)
	if not caught:
		_release_all_inputs(runner)
		print("[CLIMB_ATTEMPT] mode=%s idx=%d kind=%s ok=false reason=failed_initial_catch class=collider_issue pos=%s" % [mode_name, idx, kind, str(runner.global_position)])
		return {"ok": false, "class": "collider_issue"}

	await _ticks(tree, 16) # Let ATTACH settle into HOLD
	if String(runner.current_state) != "Climbing":
		_release_all_inputs(runner)
		print("[CLIMB_ATTEMPT] mode=%s idx=%d kind=%s ok=false reason=lost_hold_after_catch class=collider_issue" % [mode_name, idx, kind])
		return {"ok": false, "class": "collider_issue"}

	# Missed grab / drop + walk-back retry attempts
	if kind == "drop_or_miss_retry":
		var t_drop_start := Time.get_ticks_msec()
		# Drop from hang -> land on apron -> (on odd idx, step back & test a missed short jump on apron) -> re-catch within 5 s
		_pulse_slide(runner, mode)
		await _ticks(tree, 2)
		if mode == InputMode.KEYBOARD and Input.is_action_pressed(&"slide_roll"):
			Input.action_release(&"slide_roll")
		elif mode == InputMode.TOUCH:
			runner.chibi_input.set_touch_slide(false)
		var landed := await _wait_floor(tree, runner, 90)
		if not landed or runner.global_position.y < 3.9:
			_release_all_inputs(runner)
			print("[CLIMB_ATTEMPT] mode=%s idx=%d kind=%s ok=false reason=bad_drop_landing class=collider_issue pos=%s" % [mode_name, idx, kind, str(runner.global_position)])
			return {"ok": false, "class": "collider_issue"}
		if idx % 2 == 1:
			var back_n := climb_wall.global_basis.z.normalized()
			_drive_world_dir(runner, mode, Vector2(back_n.x, back_n.z))
			await _ticks(tree, 14)
			_pulse_jump(runner, mode)
			await _ticks(tree, 2)
			if mode == InputMode.KEYBOARD and Input.is_action_pressed(&"jump"):
				Input.action_release(&"jump")
			elif mode == InputMode.TOUCH:
				runner.chibi_input.set_touch_jump(false)
			var miss_landed := await _wait_floor(tree, runner, 90)
			if not miss_landed or runner.global_position.y < 3.9:
				_release_all_inputs(runner)
				print("[CLIMB_ATTEMPT] mode=%s idx=%d kind=%s ok=false reason=bad_miss_jump_landing class=collider_issue pos=%s" % [mode_name, idx, kind, str(runner.global_position)])
				return {"ok": false, "class": "collider_issue"}

		_release_all_inputs(runner)
		await _ticks(tree, 28)
		var retry_target := climb_wall.to_global(Vector3(-0.1, 0.0, 2.20))
		var re_caught := await _walk_toward_until_state(tree, runner, mode, retry_target, "Climbing", 180)
		var retry_s := float(Time.get_ticks_msec() - t_drop_start) / 1000.0
		_release_all_inputs(runner)
		var retry_ok := re_caught and retry_s < 5.0
		print("[CLIMB_ATTEMPT] mode=%s idx=%d kind=%s ok=%s caught=true retry_s=%.2f reason=%s class=%s" % [
			mode_name, idx, kind, str(retry_ok), retry_s, "ok" if retry_ok else "retry_timeout", "pass" if retry_ok else "input_miss"
		])
		return {"ok": retry_ok, "class": "pass" if retry_ok else "input_miss"}

	# Step B: Climb full route -> lateral shimmy -> corner turn -> summit mantle -> G
	# Use a fresh Jump to ascend, and two fresh presses at lateral gaps.
	var saw_corner := false
	var saw_summit := false
	var saw_side_face := false
	var ticks := 0
	while ticks < 780:
		ticks += 1
		var st := String(runner.current_state)
		if st == "MantleUp":
			saw_summit = true
		if st == "Locomotion" and saw_summit and runner.is_on_floor():
			break
		if st != "Climbing":
			await tree.physics_frame
			continue

		var local_p := climb_wall.to_local(runner.global_position)
		var face_n: Vector3 = runner._wall_climb.frame.z
		var local_n := climb_wall.global_basis.inverse() * face_n
		if runner._wall_climb.phase == 5: # Phase.CORNER
			saw_corner = true

		var stick := Vector2.ZERO
		if local_n.z > 0.5:
			# Still on Approach Face (+Z): ascend to R2 (~1.3m feet y) and head LEFT (-X) to corner
			if local_p.y < 1.15:
				stick = Vector2(-0.45, -1.0).normalized()
			elif local_p.x > -2.15:
				stick = Vector2(-1.0, 0.0)
			else:
				stick = Vector2(-1.0, 0.0)
		else:
			# Around corner on West Side Face (-X)
			saw_side_face = true
			if kind == "alternate_mid_hold_summit" and local_p.y > 1.85 and local_p.y < 2.45 and local_p.z > 0.75:
				stick = Vector2(-1.0, 0.0) # shimmy north onto SideHold_R3_Mid before ascending
			elif local_p.y < 2.65:
				stick = Vector2(0.0, -1.0)
			elif local_p.z > 1.35:
				stick = Vector2(-1.0, 0.0)
			elif local_p.z < 0.25:
				stick = Vector2(1.0, 0.0)
			else:
				stick = Vector2(0.0, -1.0)

		var wall = runner._wall_climb
		var climb_ready: bool = stick.y < -0.65 and wall.phase == WALL_CLIMB_MOTION.Phase.HOLD
		var two_hands: bool = wall.can_catch_lateral_gap_two_handed(stick)
		if wall.is_lateral_gap_catch_ready() and not two_hands:
			stick = Vector2(-wall.get_lateral_gap_launch_sign(), 0.0)
		_set_climb_stick(runner, mode, stick)
		var jump_pressed: bool = (climb_ready or wall.has_pending_lateral_gap() or two_hands) and not runner.chibi_input.jump_held
		if mode == InputMode.TOUCH:
			runner.chibi_input.set_touch_jump(jump_pressed)
		else:
			_set_action(&"jump", jump_pressed)
		await tree.physics_frame

	_release_all_inputs(runner)
	await _ticks(tree, 8)
	var on_summit := String(runner.current_state) == "Locomotion" and runner.is_on_floor() and runner.global_position.y >= 7.75
	var ok := caught and saw_side_face and saw_summit and on_summit
	var reason := "ok" if ok else ("corner_failed" if not saw_side_face else ("mantle_failed" if not on_summit else "unknown"))
	print("[CLIMB_ATTEMPT] mode=%s idx=%d kind=%s ok=%s caught=%s corner=%s side_face=%s summited=%s pos=%s reason=%s class=%s" % [
		mode_name, idx, kind, str(ok), str(caught), str(saw_corner), str(saw_side_face), str(on_summit),
		str(runner.global_position), reason, "pass" if ok else "collider_issue"
	])
	return {"ok": ok, "class": "pass" if ok else "collider_issue"}


func _verify_return_reverse_and_underpass(tree: SceneTree, runner: ParkourController, climb_wall: Node3D, station_e: Marker3D, station_g: Marker3D) -> bool:
	runner.chibi_input.set_touch_mode(true)
	_release_all_inputs(runner)
	# Max zoom check (3.70 m)
	if runner.camera_ctrl != null:
		for _i in range(24):
			runner.camera_ctrl.apply_wheel_zoom(1.0)
	var start_arm := float(runner.camera_ctrl.get_current_arm_length()) if runner.camera_ctrl != null and runner.camera_ctrl.has_method("get_current_arm_length") else 3.70

	# 1. Start at G(Y=8.0), graze edge near ReturnRidge entrance, walk down G -> E(Y=5.0)
	runner.reset_for_respawn(station_g.global_position + Vector3(0.0, 0.05, 0.0))
	await _ticks(tree, 6)
	var g_to_e := [
		Vector2(-21.2, 2.2),
		Vector2(-15.8, 5.8),
		Vector2(-10.2, 9.5),
		Vector2(-5.0, 13.0),
	]
	if not await _walk_waypoints(tree, runner, g_to_e, 14.0):
		return false
	if runner.global_position.y < 4.75:
		return false

	# 2. Reverse approach E(Y=5.0) -> G(Y=8.0)
	var e_to_g := [
		Vector2(-10.2, 9.5),
		Vector2(-15.8, 5.8),
		Vector2(-21.2, 2.2),
		Vector2(-23.0, 1.0),
	]
	if not await _walk_waypoints(tree, runner, e_to_g, 14.0):
		return false
	if runner.global_position.y < 7.75:
		return false

	# 3. Walk under E from underpass west -> under_E (-5, 0.9, 13) -> H_bank and verify camera look-back & zoom stays ~3.7m
	runner.reset_for_respawn(Vector3(-13.0, 1.5, 14.5))
	await _ticks(tree, 6)
	var under_e := [
		Vector2(-5.0, 13.0),
		Vector2(2.0, 12.5),
	]
	if not await _walk_waypoints(tree, runner, under_e, 10.0):
		return false
	var arm_after := float(runner.camera_ctrl.get_current_arm_length()) if runner.camera_ctrl != null and runner.camera_ctrl.has_method("get_current_arm_length") else 3.70
	# Look back toward underpass arch at station E with look delta (must stay unobstructed & not force-recenter)
	if runner.camera_ctrl != null:
		var yaw_before := float(runner.camera_ctrl.get("yaw"))
		runner.chibi_input.add_touch_look(Vector2(180.0, -20.0))
		await _ticks(tree, 8)
		var yaw_after := float(runner.camera_ctrl.get("yaw"))
		if absf(angle_difference(yaw_before, yaw_after)) < 0.05:
			return false
	return runner.global_position.y < 1.6 and start_arm >= 3.5 and arm_after >= 3.2


func _walk_waypoints(tree: SceneTree, runner: ParkourController, waypoints: Array, max_seconds: float) -> bool:
	var dt := 1.0 / 60.0
	var elapsed := 0.0
	var idx := 0
	while idx < waypoints.size() and elapsed < max_seconds:
		var target: Vector2 = waypoints[idx]
		var p2 := Vector2(runner.global_position.x, runner.global_position.z)
		var d := target - p2
		if d.length() <= 1.25:
			idx += 1
			continue
		_drive_world_dir(runner, InputMode.TOUCH, d.normalized())
		await tree.physics_frame
		elapsed += dt
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	await _ticks(tree, 4)
	return idx == waypoints.size()


func _walk_forward_stick(tree: SceneTree, runner: ParkourController, mode: InputMode, want_state: String, max_ticks: int) -> bool:
	for _t in max_ticks:
		if String(runner.current_state) == want_state:
			return true
		_set_climb_stick(runner, mode, Vector2(0.0, -1.0))
		await tree.physics_frame
	return String(runner.current_state) == want_state


func _walk_toward_until_state(tree: SceneTree, runner: ParkourController, mode: InputMode, target: Vector3, want_state: String, max_ticks: int) -> bool:
	for _t in max_ticks:
		if String(runner.current_state) == want_state:
			return true
		var delta := Vector2(target.x - runner.global_position.x, target.z - runner.global_position.z)
		if delta.length() > 0.05:
			_drive_world_dir(runner, mode, delta.normalized())
		await tree.physics_frame
	return String(runner.current_state) == want_state


func _walk_until_state(tree: SceneTree, runner: ParkourController, mode: InputMode, world_dir: Vector3, want_state: String, max_ticks: int) -> bool:
	for _t in max_ticks:
		if String(runner.current_state) == want_state:
			return true
		_drive_world_dir(runner, mode, Vector2(world_dir.x, world_dir.z).normalized())
		await tree.physics_frame
	return String(runner.current_state) == want_state


func _wait_floor(tree: SceneTree, runner: ParkourController, max_ticks: int) -> bool:
	for _t in max_ticks:
		await tree.physics_frame
		if String(runner.current_state) == "Locomotion" and runner.is_on_floor():
			return true
	return false


func _drive_world_dir(runner: ParkourController, mode: InputMode, world_dir_xz: Vector2) -> void:
	var fwd3: Vector3 = runner.camera_ctrl.get_forward_xz() if runner.camera_ctrl != null else Vector3(0.0, 0.0, -1.0)
	var right3: Vector3 = runner.camera_ctrl.get_right_xz() if runner.camera_ctrl != null else Vector3(1.0, 0.0, 0.0)
	var fwd := Vector2(fwd3.x, fwd3.z).normalized()
	var right := Vector2(right3.x, right3.z).normalized()
	var stick := Vector2(world_dir_xz.dot(right), -world_dir_xz.dot(fwd)).normalized()
	_set_climb_stick(runner, mode, stick)


func _set_climb_stick(runner: ParkourController, mode: InputMode, stick: Vector2) -> void:
	if mode == InputMode.TOUCH:
		runner.chibi_input.set_touch_move(stick)
	else:
		_apply_kb_stick(stick)


func _apply_kb_stick(stick: Vector2) -> void:
	_set_action(&"move_left", stick.x < -0.28)
	_set_action(&"move_right", stick.x > 0.28)
	_set_action(&"move_forward", stick.y < -0.28)
	_set_action(&"move_back", stick.y > 0.28)


func _pulse_jump(runner: ParkourController, mode: InputMode) -> void:
	if mode == InputMode.TOUCH:
		runner.chibi_input.set_touch_jump(true)
	else:
		Input.action_press(&"jump")


func _pulse_slide(runner: ParkourController, mode: InputMode) -> void:
	if mode == InputMode.TOUCH:
		runner.chibi_input.set_touch_slide(true)
	else:
		Input.action_press(&"slide_roll")


func _set_action(action: StringName, pressed: bool) -> void:
	if pressed and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not pressed and Input.is_action_pressed(action):
		Input.action_release(action)


func _release_all_inputs(runner: ParkourController) -> void:
	for a: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back", &"jump", &"slide_roll"]:
		if Input.is_action_pressed(a):
			Input.action_release(a)
	if runner != null and runner.chibi_input != null:
		runner.chibi_input.clear_touch_input()


func _ticks(tree: SceneTree, count: int) -> void:
	for _i in count:
		await tree.physics_frame
