extends RefCounted

## Input-driven regression coverage for the generated rooftop aerial stations.

const OPEN_DECK := Vector3(4.0, 0.08, 21.0)
const ParkourSwingSolver := preload("res://features/stations/movement/parkour_swing_solver.gd")

var _tree: SceneTree
var _gym: Node3D
var _chibi: ParkourController
var _check: Callable


func run(tree: SceneTree, gym: Node3D, chibi: ParkourController, check: Callable) -> void:
	_tree = tree
	_gym = gym
	_chibi = chibi
	_check = check
	_chibi.chibi_input.clear_touch_input()
	_chibi.rotation.y = 0.0
	_chibi.camera_ctrl.yaw = 0.0

	await _test_trampoline_landings_and_rejections()
	await _test_beam_approaches_and_step_off()
	await _test_first_pole_cap_and_hop()
	await _test_sloth_line_approach_and_block()
	await _test_sloth_line_release()
	await _test_zip_line_approach_and_side_rejection()
	await _test_swing_approach_and_side_rejection()

	_chibi.chibi_input.clear_touch_input()
	_chibi.reset_for_respawn(OPEN_DECK)
	await _ticks(3)
	_check = Callable()
	_chibi = null
	_gym = null
	_tree = null


func _test_trampoline_landings_and_rejections() -> void:
	var trampoline := _gym.get_node("Zone4_AerialCircuit/Trampoline_01") as ParkourTrampoline
	_reset(trampoline.global_position + Vector3.UP * 2.35)
	for _frame in 70:
		await _ticks(1)
		if _chibi.trampoline_cooldown > 0.20:
			break
	var normal_launch_height := absf(_chibi.global_position.y - ParkourTrampoline.PAD_TOP) <= 0.08
	_check.call(_chibi.trampoline_cooldown > 0.20 and not _chibi.super_bounce_active
		and is_equal_approx(_chibi.last_trampoline_velocity, trampoline.base_bounce_velocity)
		and normal_launch_height,
			"A falling touch-controlled runner gets a normal trampoline bounce")

	_reset(trampoline.global_position + Vector3.UP * 2.35)
	_chibi.chibi_input.set_touch_jump(true)
	for _frame in 75:
		await _ticks(1)
		if _chibi.trampoline_cooldown > 0.20:
			break
	var super_bounce := _chibi.trampoline_cooldown > 0.20 and _chibi.super_bounce_active
	var super_launch_height := absf(_chibi.global_position.y - ParkourTrampoline.PAD_TOP) <= 0.08
	_chibi.chibi_input.set_touch_jump(false)
	_check.call(super_bounce and is_equal_approx(_chibi.velocity.y,
		trampoline.base_bounce_velocity * trampoline.super_bounce_multiplier) and super_launch_height,
		"Holding touch Jump through contact triggers the trampoline super bounce")

	_reset(trampoline.global_position + Vector3.UP * ParkourTrampoline.PAD_TOP)
	_chibi.velocity = Vector3.UP * 2.0
	var rising_contact := _chibi.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, _chibi.velocity.y, false
	)
	var rising_offer: ParkourStationOffer = trampoline.make_landing_offer(rising_contact)
	var rising_rejected := rising_offer == null or not _chibi.request_station_entry(rising_offer).accepted
	var rising_unchanged := _chibi.trampoline_cooldown <= 0.001 and not _chibi.super_bounce_active
	_reset(trampoline.global_position + Vector3(ParkourTrampoline.PAD_RADIUS + _chibi.config.capsule_radius + 0.20,
		ParkourTrampoline.PAD_TOP, 0.0))
	var flyby_contact := _chibi.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -6.0, false
	)
	var flyby_offer: ParkourStationOffer = trampoline.make_landing_offer(flyby_contact)
	var flyby_rejected := flyby_offer == null or not _chibi.request_station_entry(flyby_offer).accepted
	_check.call(rising_rejected and rising_unchanged and flyby_rejected,
		"Rising contacts and high-speed edge flybys do not activate the trampoline")


func _test_beam_approaches_and_step_off() -> void:
	var beam := _gym.get_node("Zone4_AerialCircuit/BalanceBeam_01") as ParkourBalanceBeam
	var start_pad := _gym.get_node("Zone4_AerialCircuit/BeamStartPad") as StaticBody3D
	var end_pad := _gym.get_node("Zone4_AerialCircuit/BeamEndPad") as StaticBody3D

	_reset(start_pad.global_position + Vector3(0.0, 0.80, -1.08))
	_chibi.chibi_input.set_touch_move(Vector2.UP)
	var mounted_from_start := await _move_until_state("BalanceBeam", 75)
	_chibi.chibi_input.set_touch_move(Vector2.ZERO)
	if mounted_from_start:
		_chibi.chibi_input.set_touch_move(Vector2.UP)
		for _frame in 340:
			await _ticks(1)
			if _chibi.current_state == "Locomotion" and _chibi.global_position.z < beam.global_position.z - beam.beam_length + 0.18:
				break
		var stepped_off_end := _chibi.current_state == "Locomotion" \
			and _chibi.global_position.z < beam.global_position.z - beam.beam_length + 0.35
		_chibi.chibi_input.set_touch_move(Vector2.ZERO)
		_check.call(stepped_off_end,
			"Walking from the start pad crosses the beam and steps onto the end pad")
	else:
		_check.call(false, "Walking from the start pad mounts the balance beam")

	_reset(end_pad.global_position + Vector3(0.0, 0.80, 1.08))
	_chibi.chibi_input.set_touch_move(Vector2.DOWN)
	var mounted_from_end := await _move_until_state("BalanceBeam", 75)
	_chibi.chibi_input.set_touch_move(Vector2.ZERO)
	if mounted_from_end:
		_chibi.chibi_input.set_touch_move(Vector2.DOWN)
		for _frame in 340:
			await _ticks(1)
			if _chibi.current_state == "Locomotion" and _chibi.global_position.z > beam.global_position.z + 0.18:
				break
		var stepped_off_start := _chibi.current_state == "Locomotion" \
			and _chibi.global_position.z > beam.global_position.z - 0.35
		_chibi.chibi_input.set_touch_move(Vector2.ZERO)
		_check.call(stepped_off_start,
			"Walking from the end pad crosses the beam and steps onto the start pad")
	else:
		_check.call(false, "Walking from the end pad mounts the balance beam")

	_reset(start_pad.global_position + Vector3(0.88, 0.80, -1.08))
	_chibi.chibi_input.set_touch_move(Vector2.UP)
	await _ticks(90)
	var side_flyby_rejected := _chibi.current_state != "BalanceBeam"
	_chibi.chibi_input.set_touch_move(Vector2.ZERO)
	_check.call(side_flyby_rejected,
		"A parallel approach outside the beam rails cannot mount from a flyby")


func _test_first_pole_cap_and_hop() -> void:
	var pole_1 := _gym.get_node("Zone4_AerialCircuit/ParkourPole_01") as ParkourPole
	var pole_2 := _gym.get_node("Zone4_AerialCircuit/ParkourPole_02") as ParkourPole
	_reset(Vector3(0.0, 0.64, -22.40))
	await _ticks(10)
	_chibi.chibi_input.set_touch_move(Vector2.UP)
	for _frame in 35:
		if _chibi.global_position.z <= -22.75:
			break
		await _ticks(1)
	var reached_takeoff := _chibi.global_position.z <= -22.75 and _chibi.is_on_floor()
	_chibi.chibi_input.set_touch_jump(true)
	await _ticks(1)
	_chibi.chibi_input.set_touch_jump(false)
	var landed_on_first_cap := await _move_until_state("PolePerch", 55)
	_check.call(reached_takeoff and landed_on_first_cap
		and _chibi.global_position.distance_to(pole_1.get_top_world_position()) < 0.12,
		"A run-up jump from the 0.60 m starter step lands on the first pole cap")
	if landed_on_first_cap:
		_chibi.chibi_input.set_touch_jump(true)
		await _ticks(1)
		_chibi.chibi_input.set_touch_jump(false)
		var hopped_to_second := await _move_until_position(pole_2.get_top_world_position(), 50)
		_check.call(hopped_to_second and _chibi.current_state == "PolePerch",
			"Touch Jump hops from the first pole to the next pole cap")
	else:
		_check.call(false, "Touch Jump hops from the first pole to the next pole cap")


func _test_sloth_line_approach_and_block() -> void:
	var line := _gym.get_node("Zone4_AerialCircuit/SlothLine_01") as ParkourLine
	var rope_point := line.get_rope_world_pos_at_t(0.5)
	var target_feet := rope_point - Vector3.UP * 0.616
	_reset(Vector3(12.0, 2.20, -22.85))
	await _ticks(10)
	_chibi.chibi_input.set_touch_move(Vector2.UP)
	for _frame in 100:
		if _chibi.global_position.z <= -25.00:
			break
		await _ticks(1)
	_chibi.chibi_input.set_touch_jump(true)
	await _ticks(1)
	_chibi.chibi_input.set_touch_jump(false)
	var mounted := await _move_until_state("RopeLine", 40)
	_check.call(mounted and _chibi._active_line == line and line._has_rider,
		"A run-up jump from the sloth tower catches the crawl line")

	# Keep the area capture active but block the short body sweep from an offset approach.
	_reset(target_feet + Vector3(0.55, 0.0, 0.0))
	var blocker := _test_collision_box(_gym, target_feet + Vector3(0.25, 0.55, 0.0), Vector3(0.10, 1.05, 0.55))
	_chibi.chibi_input.set_touch_move(Vector2.LEFT * 0.2)
	await _ticks(8)
	var blocked := _chibi.current_state == "Locomotion" and _chibi._active_line == null
	blocker.queue_free()
	_chibi.chibi_input.set_touch_move(Vector2.ZERO)
	_check.call(blocked, "A side approach blocked by a collider cannot snap onto the sloth line")


func _test_sloth_line_release() -> void:
	var line := _gym.get_node("Zone4_AerialCircuit/SlothLine_01") as ParkourLine
	var start_t := 0.60
	_reset(_chibi._line_feet_at(line, start_t, false))
	var line_contact := _chibi.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB)
	var line_offer := line.make_grab_offer(line_contact)
	var attached := line_offer != null and _chibi.request_station_entry(line_offer).accepted
	for tick in 50:
		await _tree.physics_frame
	var middle: MeshInstance3D = line._seg_meshes[line.SEGMENTS / 2]
	var loaded_height := middle.global_position.y
	var loaded_sag := line._current_sag
	_chibi.chibi_input.set_touch_jump(true)
	await _tree.physics_frame
	_chibi.chibi_input.set_touch_jump(false)
	await _tree.physics_frame
	var rise := middle.global_position.y - loaded_height
	_check.call(attached and loaded_sag > 0.3 and not line._has_rider and _chibi.current_state == "Locomotion"
		and rise >= 0.0 and rise < 0.10,
		"The loaded crawl rope starts rebounding smoothly when Chibi jumps off (two-tick rise %.3f m)" % rise)
	_reset(OPEN_DECK)
	for tick in 200:
		await _tree.physics_frame
	_check.call(absf(line._rider_t - 0.5) < 0.002 and absf(line._current_sag - line.rest_sag) < 0.002,
		"The released crawl rope settles back to its centered resting curve")


func _test_zip_line_approach_and_side_rejection() -> void:
	var line := _gym.get_node("Zone4_AerialCircuit/ZipLine_01") as ParkourLine
	var t := 0.45
	var rope_point := line.get_rope_world_pos_at_t(t)
	var forward := Vector3(line.get_line_direction().x, 0.0, line.get_line_direction().z).normalized()
	var target_feet := rope_point - forward * 0.29 - Vector3.UP * 1.325
	_reset(Vector3(16.5, 2.90, -22.65))
	await _ticks(10)
	_chibi.chibi_input.set_touch_move(Vector2.UP)
	for _frame in 100:
		if _chibi.global_position.z <= -25.20:
			break
		await _ticks(1)
	_chibi.chibi_input.set_touch_jump(true)
	await _ticks(1)
	_chibi.chibi_input.set_touch_jump(false)
	var mounted := await _move_until_state("ZipLine", 40)
	_check.call(mounted and _chibi._active_line == line and line._has_rider,
		"A run-up jump from the zip tower connects to the handle and pulley")
	if mounted:
		var zip_start_distance := _chibi._line_distance
		await _ticks(12)
		_check.call(_chibi.current_state == "ZipLine" and _chibi._active_line == line
			and line._has_rider and _chibi._line_distance > zip_start_distance + 0.50,
			"A mounted zip rider travels down the line during the first 12 physics ticks")
	else:
		_check.call(false, "A mounted zip rider travels down the line during the first 12 physics ticks")

	_reset(target_feet + Vector3.RIGHT * 1.40)
	_chibi.velocity = Vector3.DOWN * 0.3
	_chibi.chibi_input.set_touch_move(Vector2.RIGHT * 0.10)
	await _ticks(12)
	var side_rejected := _chibi.current_state != "ZipLine" and _chibi._active_line == null
	_chibi.chibi_input.set_touch_move(Vector2.ZERO)
	_check.call(side_rejected, "A side flyby outside the zip handle reach cannot attach")


func _test_swing_approach_and_side_rejection() -> void:
	var swing := _gym.get_node("Zone4_AerialCircuit/RopeSwing_01") as ParkourRopeSwing
	var rest_connector := swing.get_connector_world()
	var mounted := await _run_up_to_swing()
	_check.call(mounted and _chibi._active_swing == swing and swing.is_ridden,
		"A jump from the swing pad catches the low rope connector at base Flow")
	if mounted:
		await _test_swing_grip_contact(swing)
		await _test_swing_release_and_regrab(swing, rest_connector)
	else:
		_check.call(false, "The swing keeps both hands on its grips and the head clear of the rope")
		_check.call(false, "Touch Jump releases the settled swing and clears its rider state")
	_chibi.chibi_input.set_touch_move(Vector2.ZERO)

	_reset(swing.get_connector_world() + Vector3.RIGHT * 1.40)
	_chibi.velocity = Vector3.DOWN * 0.3
	_chibi.chibi_input.set_touch_move(Vector2.RIGHT * 0.10)
	await _ticks(12)
	var side_rejected := _chibi.current_state != "RopeSwing" and _chibi._active_swing == null
	_chibi.chibi_input.set_touch_move(Vector2.ZERO)
	_check.call(side_rejected, "A side flyby beyond connector reach cannot attach to the swing")
	await _test_swing_keyboard_crossing()
	await _test_swing_forward_release_window()
	await _test_swing_backflip_release_timing()
	await _test_swing_neutral_jump_releases()
	await _test_swing_double_jump_release_window()
	await _test_swing_backflip_cleanup()


func _run_up_to_swing() -> bool:
	_reset(Vector3(-11.5, 2.24, -23.25))
	_chibi.chibi_input.set_touch_move(Vector2.UP)
	for _frame in 100:
		if _chibi.global_position.z <= -25.97:
			break
		await _ticks(1)
	var reached_jump_point := _chibi.global_position.z <= -25.97
	_chibi.chibi_input.set_touch_jump(true)
	await _ticks(1)
	_chibi.chibi_input.set_touch_jump(false)
	return reached_jump_point and await _move_until_state("RopeSwing", 45)


func _test_swing_release_and_regrab(swing: ParkourRopeSwing, rest_connector: Vector3) -> void:
	var settled_on_swing := _chibi.current_state == "RopeSwing" and swing.is_ridden
	var before_position := swing.get_connector_world()
	var before_velocity := swing.get_connector_velocity()
	_chibi.chibi_input.set_touch_jump(true)
	await _ticks(1)
	_chibi.chibi_input.set_touch_jump(false)
	_check.call(settled_on_swing and _chibi.current_state == "Locomotion" and _chibi._active_swing == null
		and not swing.is_ridden and _chibi.swing_cooldown > 0.40
		and not _chibi._rope_swing_backflip_active,
		"Touch Jump releases on the next physics tick and starts the usual swing cooldown")
	var released_motion := swing.get_connector_world() - before_position
	_check.call(before_velocity.length() > 0.75 and released_motion.length() < 0.15
		and released_motion.dot(before_velocity.normalized()) > 0.01,
		"The empty handle continues in the release direction (one-tick travel %.3f m)" % released_motion.length())

	_reset(OPEN_DECK)
	await _ticks(30)
	var caught_moving := await _run_up_to_swing()
	var catch_speed := swing.get_connector_velocity().length()
	_check.call(caught_moving and swing.is_ridden and catch_speed > 0.25,
		"A second pad jump regrabs the moving handle (%.2f m/s at catch)" % catch_speed)
	if caught_moving:
		var catch_position := swing.get_connector_world()
		await _ticks(1)
		_check.call(swing.get_connector_world().distance_to(catch_position) < 0.12,
			"The moving handle stays continuous as the rider takes its load")
		await _test_swing_grip_contact(swing)
		var blocker := _test_collision_box(_gym, _chibi.get_capsule_center(), Vector3(0.45, 0.75, 0.45))
		await _ticks(3)
		_check.call(not swing.is_ridden and _chibi._active_swing == null,
			"An obstruction during the swing frees the handle from its rider")
		blocker.queue_free()
		_reset(OPEN_DECK)

	await _ticks(480)
	var settling_offset := swing.get_connector_world().distance_to(rest_connector)
	var settling_speed := swing.get_connector_velocity().length()
	_check.call(settling_offset < 0.06 and settling_speed < 0.08,
		"The empty rope settles near vertical (offset %.3f m, speed %.3f m/s)" % [settling_offset, settling_speed])


func _test_swing_keyboard_crossing() -> void:
	_reset(Vector3(-11.5, 2.24, -23.25))
	Input.action_press(&"move_forward")
	for _tick in 100:
		if _chibi.global_position.z <= -25.97:
			break
		await _ticks(1)
	_swing_keyboard_jump(true)
	await _ticks(1)
	_swing_keyboard_jump(false)
	var mounted := await _move_until_state("RopeSwing", 45)
	for _tick in 100:
		if not mounted or _chibi._swing_angle > 0.42:
			break
		await _ticks(1)
	var reached_release := _chibi.current_state == "RopeSwing" and _chibi._swing_angle > 0.42
	_swing_keyboard_jump(true)
	await _ticks(1)
	var early_release_kept_normal_pose := not _chibi._rope_swing_backflip_active
	_swing_keyboard_jump(false)
	for _tick in 110:
		if _chibi.is_on_floor():
			break
		await _ticks(1)
	Input.action_release(&"move_forward")
	var feet := _chibi.global_position
	_check.call(reached_release and early_release_kept_normal_pose and _chibi.is_on_floor()
		and feet.y > 2.15 and feet.z < -33.75,
		"An early keyboard release keeps its normal launch and reaches the far pad (height %.2f m, z %.2f m)" % [feet.y, feet.z])


func _test_swing_forward_release_window() -> void:
	var early := await _run_keyboard_swing_release_at_angle(deg_to_rad(-4.0))
	var later := await _run_keyboard_swing_release_at_angle(deg_to_rad(12.0), true)
	var edge_z := -33.75
	var early_position: Vector3 = early["position"]
	var early_z := early_position.z
	var early_miss: bool = early["reached"] and not early["backflip"] \
		and early["on_floor"] and early_z > edge_z \
		and early_z < edge_z + 0.55
	_check.call(early_miss,
		"Holding forward after an early low-angle release comes up just short of the far pad (z %.2f)" % early_z)
	var later_position: Vector3 = later["position"]
	var later_z := later_position.z
	var later_y := later_position.y
	var later_lands_on_edge: bool = later["reached"] and later["on_floor"] and later_z <= edge_z \
		and later_z > edge_z - 0.45 and absf(later_y - 2.20) < 0.08
	_check.call(later_lands_on_edge,
		"Holding forward after a later low-angle release just lands on the far-pad edge (y %.2f, z %.2f)" % [later_y, later_z])


func _run_keyboard_swing_release_at_angle(
	target_angle: float,
	continue_forward_to_pad: bool = false
) -> Dictionary:
	_reset(Vector3(-11.5, 2.24, -23.25))
	Input.action_press(&"move_forward")
	for _tick in 100:
		if _chibi.global_position.z <= -25.97:
			break
		await _ticks(1)
	_swing_keyboard_jump(true)
	await _ticks(1)
	_swing_keyboard_jump(false)
	var mounted := await _move_until_state("RopeSwing", 45)
	var reached := false
	for _tick in 220:
		if not mounted:
			break
		if _chibi._swing_angle >= target_angle and _chibi._swing_ang_vel > 0.0:
			reached = true
			break
		await _ticks(1)
	var backflip := false
	if reached:
		_swing_keyboard_jump(true)
		await _ticks(1)
		_swing_keyboard_jump(false)
		backflip = _chibi._rope_swing_backflip_active
		for _tick in 110:
			if _chibi.is_on_floor():
				if not continue_forward_to_pad \
					or (_chibi.global_position.y >= 2.19 and _chibi.global_position.z <= -33.75):
					break
			await _ticks(1)
	var on_floor := _chibi.is_on_floor()
	var position := _chibi.global_position
	Input.action_release(&"move_forward")
	return {
		"reached": reached,
		"on_floor": on_floor,
		"position": position,
		"backflip": backflip,
	}


func _test_swing_backflip_release_timing() -> void:
	var mounted := await _run_up_to_swing()
	if not mounted:
		_check.call(false, "An early rising-arc touch release starts one visual backflip")
		_check.call(false, "The full-swing backflip preserves the original release velocity")
		return

	_test_swing_backflip_release_gate_directions()
	var reached_early_rising_arc := await _pump_to_swing_backflip_window()
	var swing_cap := ParkourSwingSolver.maximum_arc(_chibi._swing_max_angle)
	var release_angle := _chibi._swing_angle
	var release_angular_speed := _chibi._swing_ang_vel
	_chibi.chibi_input.set_touch_move(Vector2.UP)
	var release_pose := _chibi.visual_pivot.transform
	var expected_velocity := _swing_release_velocity()
	var expected_after_physics := expected_velocity
	var expected_planar := Vector3(expected_velocity.x, 0.0, expected_velocity.z)
	var forward_target := _chibi.camera_ctrl.get_forward_xz() * _chibi._run_speed_limit(false)
	expected_planar = expected_planar.move_toward(
		forward_target, _chibi.config.ground_accel * _chibi.config.air_control / 60.0
	)
	expected_after_physics.x = expected_planar.x
	expected_after_physics.y -= _chibi.config.gravity / 60.0
	expected_after_physics.z = expected_planar.z
	var rising_gate_passed := reached_early_rising_arc and _chibi._is_rope_swing_backflip_release_eligible()
	_chibi.chibi_input.set_touch_jump(true)
	await _ticks(1)
	_chibi.chibi_input.set_touch_jump(false)
	var backflip_started := _chibi._rope_swing_backflip_active
	var launch_preserved := _chibi.velocity.distance_to(expected_after_physics) < 0.03
	_check.call(rising_gate_passed and backflip_started,
		"Jump starts its backflip on the early rising arc (%.1f%% cap, %.2f rad/s)" % [
			absf(release_angle) / swing_cap * 100.0, absf(release_angular_speed)
		])
	_check.call(launch_preserved,
		"The full-swing backflip follows tangent velocity without an initiation boost")
	_check.call(_chibi.current_anim_label != "JumpStart",
		"A valid flip flows directly into the turn without a jump-start pose")
	if not backflip_started:
		return
	var first_progress := _chibi.get_rope_swing_backflip_progress()
	_chibi._set_rope_swing_backflip_pose(0.0)
	var release_continuity := _chibi.visual_pivot.transform.is_equal_approx(release_pose)
	_chibi._set_rope_swing_backflip_pose(first_progress)
	_check.call(release_continuity,
		"The eased turn starts from the exact leaned release pose")
	var release_rate_blended := _chibi._rope_swing_backflip_initial_turn_slope > 0.0 \
		and ParkourController._rope_swing_backflip_turn_progress(
			0.02, _chibi._rope_swing_backflip_initial_turn_slope
		) > ParkourController._rope_swing_backflip_turn_progress(0.02)
	var turn_follows_swing_direction := signf(_chibi._rope_swing_backflip_target_pitch) \
		== signf(_chibi._swing_ang_vel)
	_check.call(release_rate_blended and turn_follows_swing_direction,
		"The flip carries signed swing motion into its opening and matches its rise direction")

	await _ticks(4)
	var early_start_basis := _chibi.visual_pivot.transform.basis
	await _ticks(9)
	var early_end_basis := _chibi.visual_pivot.transform.basis
	var early_delta := _swing_visual_pitch_delta(early_start_basis, early_end_basis)
	var release_basis := release_pose.basis.orthonormalized()
	var relative_to_release := release_basis.inverse() * _chibi.visual_pivot.transform.basis.orthonormalized()
	var observed_turn := atan2(relative_to_release.y.z, relative_to_release.y.y)
	var release_rotation := (_chibi._visual_rest_transform.basis.inverse() * release_pose.basis).orthonormalized()
	var release_pitch := atan2(release_rotation.y.z, release_rotation.y.y)
	var turn_progress := _chibi.get_rope_swing_backflip_progress()
	var expected_turn := (_chibi._rope_swing_backflip_target_pitch - release_pitch) \
		* ParkourController._rope_swing_backflip_turn_progress(
			turn_progress, _chibi._rope_swing_backflip_initial_turn_slope
		)
	var turn_error := absf(wrapf(observed_turn - expected_turn + PI, 0.0, TAU) - PI)
	var turn_matches_curve := turn_progress > 0.25 and turn_error < 0.05
	_check.call(_chibi._rope_swing_backflip_active and turn_matches_curve,
		"The backflip follows its front-loaded turn curve (error %.3f rad)" % turn_error)
	await _ticks(14)
	var late_start_basis := _chibi.visual_pivot.transform.basis
	await _ticks(9)
	var late_end_basis := _chibi.visual_pivot.transform.basis
	var late_delta := _swing_visual_pitch_delta(late_start_basis, late_end_basis)
	_check.call(early_delta > late_delta * 1.5,
		"The backflip rotates farther early than late (%.1f° vs %.1f°)" % [
			rad_to_deg(early_delta), rad_to_deg(late_delta)
	])
	var reached_far_pad := _chibi.is_on_floor() and _chibi.global_position.y > 2.15 \
		and _chibi.global_position.z < -33.75
	_chibi.chibi_input.set_touch_move(Vector2.ZERO)
	await _ticks(12)
	_check.call(not _chibi._rope_swing_backflip_active
		and _chibi.visual_pivot.transform.is_equal_approx(_chibi._visual_rest_transform),
		"The backflip returns to the normal airborne pose after one turn")
	_check.call(reached_far_pad,
		"A tangent-only flip release reaches the far pad before the turn finishes")
	var release_weights := ChibiPoseModifier.rope_swing_backflip_pose_weights(0.0)
	var tuck_weights := ChibiPoseModifier.rope_swing_backflip_pose_weights(0.20)
	var landing_weights := ChibiPoseModifier.rope_swing_backflip_pose_weights(0.92)
	_check.call(release_weights.x > 0.95 and release_weights.y < 0.02
		and tuck_weights.y > 0.95 and landing_weights.z > 0.75 and landing_weights.y < 0.10,
		"The backflip tucks early and gradually opens toward landing")
	var bounce_start := ChibiPoseModifier.rope_swing_landing_bounce_weights(0.0)
	var bounce_rebound := ChibiPoseModifier.rope_swing_landing_bounce_weights(
		ChibiPoseModifier.ROPE_SWING_LANDING_BOUNCE_DURATION * 0.17
	)
	var bounce_end := ChibiPoseModifier.rope_swing_landing_bounce_weights(
		ChibiPoseModifier.ROPE_SWING_LANDING_BOUNCE_DURATION
	)
	_check.call(bounce_start.x > 0.99 and bounce_start.y < 0.01
		and bounce_rebound.y > 0.99 and bounce_end.x < 0.01 and bounce_end.y < 0.01,
		"The landing bounce compresses first, rebounds, then settles")


func _test_swing_neutral_jump_releases() -> void:
	var swing := _gym.get_node("Zone4_AerialCircuit/RopeSwing_01") as ParkourRopeSwing
	var full_arc := ParkourSwingSolver.maximum_arc(swing.get_swing_max_angle())
	var low_neutral := await _run_controlled_swing_release(full_arc * 0.20, 1.1, Vector2.ZERO)
	var flip_neutral := await _run_controlled_swing_release(full_arc * 0.70, 1.2, Vector2.ZERO)
	var late_forward := await _run_controlled_swing_release(full_arc * 0.85, -0.4, Vector2.UP)
	var near_apex_forward := await _run_controlled_swing_release(full_arc * 0.92, 0.2, Vector2.UP)
	_check.call(low_neutral.no_flip and low_neutral.locked and low_neutral.falling,
		"Neutral Jump on the low arc releases without a boost")
	_check.call(flip_neutral.no_flip and flip_neutral.locked and flip_neutral.falling,
		"Neutral Jump in the flip window releases without starting a flip")
	_check.call(late_forward.no_flip and late_forward.locked and late_forward.falling \
		and late_forward.keeps_tangent,
		"A held-forward late release falls while preserving tangent momentum and suppressing air steer")
	_check.call(near_apex_forward.no_flip and near_apex_forward.locked and near_apex_forward.falling,
		"A held-forward release just before the apex drops without a hop")


func _pump_to_swing_backflip_window() -> bool:
	var swing_cap := ParkourSwingSolver.maximum_arc(_chibi._swing_max_angle)
	var release_threshold := swing_cap * ParkourController.ROPE_SWING_BACKFLIP_ARC_RATIO
	var release_arc_limit := swing_cap * ParkourController.ROPE_SWING_BACKFLIP_ARC_MAX_RATIO
	for _tick in 400:
		_chibi.chibi_input.set_touch_move(Vector2.UP if _chibi._swing_ang_vel >= 0.0 else Vector2.DOWN)
		await _ticks(1)
		var moving_upward := _chibi._swing_angle * _chibi._swing_ang_vel > 0.0
		if absf(_chibi._swing_angle) >= release_threshold \
			and absf(_chibi._swing_angle) < release_arc_limit and moving_upward \
			and absf(_chibi._swing_ang_vel) >= ParkourController.ROPE_SWING_BACKFLIP_RISING_MIN_ANGULAR_SPEED \
			and absf(_chibi._swing_ang_vel) <= ParkourController.ROPE_SWING_BACKFLIP_RISING_MAX_ANGULAR_SPEED:
			return true
	return false


func _test_swing_double_jump_release_window() -> void:
	var swing := _gym.get_node("Zone4_AerialCircuit/RopeSwing_01") as ParkourRopeSwing
	var full_arc := ParkourSwingSolver.maximum_arc(swing.get_swing_max_angle())

	await _run_controlled_swing_release(full_arc * 0.20, 1.1, Vector2.UP)
	var early_release_y := _chibi.velocity.y
	_chibi.request_jump()
	_check.call(early_release_y > 0.0 and _chibi.velocity.y <= early_release_y
		and not _chibi._rope_swing_backflip_active,
		"An early swing release grants no extra jump")

	await _run_controlled_swing_release(full_arc * 0.85, -0.4, Vector2.UP)
	var late_release_y := _chibi.velocity.y
	_chibi.request_jump()
	_check.call(_chibi.velocity.y <= late_release_y and not _chibi._rope_swing_backflip_active,
		"A late swing release grants no extra jump")

	if not await _run_up_to_swing() or not await _pump_to_swing_backflip_window():
		_check.call(false, "Chibi reaches the live rope's backflip window")
		return
	_chibi.chibi_input.set_touch_move(Vector2.UP)
	_chibi.chibi_input.set_touch_jump(true)
	await _ticks(1)
	_chibi.chibi_input.set_touch_jump(false)
	# Let the release carry Chibi over the gap so the turn can finish before landing.
	_chibi.chibi_input.set_touch_move(Vector2.ZERO)
	var turning := _chibi._rope_swing_backflip_active
	var before_turn_y := _chibi.velocity.y
	_chibi.request_jump()
	_check.call(turning and _chibi.velocity.y <= before_turn_y,
		"A timed swing release grants no extra jump while the flip is turning")
	for frame in ceili(ParkourController.ROPE_SWING_BACKFLIP_DURATION * 60.0) + 2:
		if not _chibi._rope_swing_backflip_active:
			break
		await _ticks(1)

	var finished_in_air := turning and not _chibi._rope_swing_backflip_active and not _chibi.is_on_floor()
	_chibi.chibi_input.set_touch_jump(true)
	await _ticks(2)
	_chibi.chibi_input.set_touch_jump(false)
	_check.call(finished_in_air and _chibi.velocity.y > 0.0 and _chibi.current_anim_label == "JumpStart",
		"Jump adds a midair lift after a correctly timed swing flip completes")
	await _ticks(3)
	var before_extra_press := _chibi.velocity.y
	_chibi.request_jump()
	_check.call(_chibi.velocity.y <= before_extra_press,
		"A completed flip grants only one extra jump")


func _run_controlled_swing_release(angle: float, angular_speed: float, move: Vector2) -> Dictionary:
	_reset(Vector3(4.0, 8.0, 21.0))
	_chibi.chibi_input.set_touch_move(move)
	await _ticks(1)
	var swing := _gym.get_node("Zone4_AerialCircuit/RopeSwing_01") as ParkourRopeSwing
	_chibi._swing_length = swing.rope_length
	_chibi._swing_max_angle = deg_to_rad(swing.max_swing_angle_deg)
	_chibi._swing_plane_fwd = Vector3.FORWARD
	_chibi._swing_angle = angle
	_chibi._swing_ang_vel = angular_speed
	_chibi.transition_to("RopeSwing")
	var expected := _swing_release_velocity()
	_chibi._jump_off_rope_swing()
	var no_flip := not _chibi._rope_swing_backflip_active \
		and not _chibi._rope_swing_backflip_landing_pending
	var locked := _chibi._rope_swing_drop_air_control_locked
	await _ticks(1)
	var expected_planar := Vector3(expected.x, 0.0, expected.z)
	expected_planar = expected_planar.move_toward(Vector3.ZERO, _chibi.config.air_decel / 60.0)
	var actual_planar := Vector3(_chibi.velocity.x, 0.0, _chibi.velocity.z)
	return {
		"no_flip": no_flip and _chibi.current_anim_label != "JumpStart",
		"locked": locked,
		"falling": _chibi.velocity.y < 0.0,
		"keeps_tangent": actual_planar.distance_to(expected_planar) < 0.03,
	}


func _test_swing_backflip_release_gate_directions() -> void:
	var saved_angle := _chibi._swing_angle
	var saved_velocity := _chibi._swing_ang_vel
	var full_arc := ParkourSwingSolver.maximum_arc(_chibi._swing_max_angle)
	var threshold := full_arc * ParkourController.ROPE_SWING_BACKFLIP_ARC_RATIO
	var upper_limit := full_arc * ParkourController.ROPE_SWING_BACKFLIP_ARC_MAX_RATIO
	var angle := threshold * 1.02
	_chibi._swing_angle = angle
	_chibi._swing_ang_vel = 1.2
	var positive_rising := _chibi._is_rope_swing_backflip_release_eligible()
	_chibi._swing_angle = -angle
	_chibi._swing_ang_vel = -1.2
	var negative_rising := _chibi._is_rope_swing_backflip_release_eligible()
	_chibi._swing_angle = angle
	_chibi._swing_ang_vel = -1.2
	var high_descent_rejected := not _chibi._is_rope_swing_backflip_release_eligible() \
		and not _chibi._is_rope_swing_low_jump_release()
	_chibi._swing_angle = threshold * 0.98
	_chibi._swing_ang_vel = 1.2
	var low_arc_rejected := not _chibi._is_rope_swing_backflip_release_eligible()
	var low_rising_keeps_jump := _chibi._is_rope_swing_low_jump_release()
	_chibi._swing_angle = full_arc * 0.88
	_chibi._swing_ang_vel = 0.10
	var apex_release_drops := not _chibi._is_rope_swing_backflip_release_eligible() \
		and not _chibi._is_rope_swing_low_jump_release()
	_chibi._swing_angle = upper_limit * 1.01
	_chibi._swing_ang_vel = 1.2
	var full_extension_rejected := not _chibi._is_rope_swing_backflip_release_eligible() \
		and not _chibi._is_rope_swing_low_jump_release()
	_chibi._swing_angle = threshold * 0.50
	_chibi._swing_ang_vel = -1.2
	var low_descending_drops := not _chibi._is_rope_swing_low_jump_release()
	_chibi._swing_angle = deg_to_rad(2.0)
	_chibi._swing_ang_vel = -0.8
	var near_bottom_keeps_jump := _chibi._is_rope_swing_low_jump_release()
	_chibi._swing_angle = saved_angle
	_chibi._swing_ang_vel = saved_velocity
	_check.call(positive_rising and negative_rising and high_descent_rejected
		and low_arc_rejected and low_rising_keeps_jump and apex_release_drops
		and full_extension_rejected and low_descending_drops and near_bottom_keeps_jump,
		"The gate flips only in the rising window, keeps low rising jumps, and drops late presses")


func _swing_visual_pitch_delta(from_basis: Basis, to_basis: Basis) -> float:
	var relative := from_basis.orthonormalized().inverse() * to_basis.orthonormalized()
	return absf(atan2(relative.y.z, relative.y.y))


func _swing_release_velocity() -> Vector3:
	var tangent := _chibi._swing_plane_fwd * cos(_chibi._swing_angle) + Vector3.UP * sin(_chibi._swing_angle)
	return tangent * (_chibi._swing_ang_vel * _chibi._swing_length)


func _test_swing_backflip_cleanup() -> void:
	_reset(OPEN_DECK)
	await _ticks(12)
	_chibi._start_rope_swing_backflip(_chibi.visual_pivot.transform)
	await _ticks(1)
	var landing_cleared := _chibi.is_on_floor() and not _chibi._rope_swing_backflip_active \
		and _chibi.visual_pivot.transform.is_equal_approx(_chibi._visual_rest_transform)
	_check.call(landing_cleared, "Landing interrupts the backflip and restores the normal pose")

	_chibi._start_rope_swing_backflip(_chibi.visual_pivot.transform)
	_chibi.transition_to("Slide")
	var interruption_cleared := not _chibi._rope_swing_backflip_active \
		and not _chibi._rope_swing_backflip_landing_pending \
		and is_zero_approx(_chibi._rope_swing_backflip_landing_time_left) \
		and _chibi.visual_pivot.transform.is_equal_approx(_chibi._visual_rest_transform)
	_check.call(interruption_cleared,
		"A movement-state interruption clears the backflip pose and pending landing")

	_chibi.transition_to("Locomotion")
	_chibi._rope_swing_backflip_active = false
	_chibi._rope_swing_backflip_landing_pending = true
	_chibi._rope_swing_backflip_landing_time_left = 0.5
	_chibi._rope_swing_drop_air_control_locked = true
	_chibi.transition_to("PoolSwim")
	var finished_turn_interruption_cleared := not _chibi._rope_swing_backflip_landing_pending \
		and is_zero_approx(_chibi._rope_swing_backflip_landing_time_left) \
		and not _chibi._rope_swing_drop_air_control_locked
	_check.call(finished_turn_interruption_cleared,
		"A state change after the turn clears its pending landing and drop control")
	_reset(OPEN_DECK)


func _swing_keyboard_jump(pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = &"jump"
	event.pressed = pressed
	Input.parse_input_event(event)


func _test_swing_grip_contact(swing: ParkourRopeSwing) -> void:
	var skeleton := _chibi.pose_mod.get_skeleton()
	var hands := [skeleton.find_bone(&"hand_l"), skeleton.find_bone(&"hand_r")]
	var head_bone := skeleton.find_bone(&"head")
	var samples := [0, 0.0, INF, 0.0, 0.0]
	var sample_contact := func():
		if _chibi.get_rope_swing_grip_weight() < 0.999:
			return
		var world := skeleton.global_transform
		for side in 2:
			var wrist := (world * skeleton.get_bone_global_pose(hands[side])).origin
			samples[1] = maxf(samples[1], wrist.distance_to(swing.get_hand_grip_world(side)))
		var head := (world * skeleton.get_bone_global_pose(head_bone)).origin
		var points := swing.get_rope_centerline_world(true)
		var cable_length := 0.0
		for i in range(1, points.size()):
			cable_length += points[i].distance_to(points[i - 1])
			var rope_point := Geometry3D.get_closest_point_to_segment(head, points[i - 1], points[i])
			samples[2] = minf(samples[2], head.distance_to(rope_point))
			var chord_point := Geometry3D.get_closest_point_to_segment(points[i], points[0], points[-1])
			samples[3] = maxf(samples[3], points[i].distance_to(chord_point))
		samples[4] = maxf(samples[4], cable_length)
		samples[0] += 1
	skeleton.skeleton_updated.connect(sample_contact)
	await _ticks(22)
	skeleton.skeleton_updated.disconnect(sample_contact)
	_check.call(samples[0] > 0 and samples[1] < 0.035 and samples[2] > 0.23,
		"The swing keeps both hands on its grips and the head clear of the rope (hand %.3f m, head %.3f m)" % [samples[1], samples[2]])
	_check.call(samples[3] > 0.015 and samples[3] < 0.25 and samples[4] < swing.rope_length * 1.06,
		"The loaded rope flexes with limited stretch (bend %.3f m, length %.3f m)" % [samples[3], samples[4]])


func _move_until_state(state: String, frame_limit: int) -> bool:
	for _frame in frame_limit:
		if _chibi.current_state == state:
			return true
		await _ticks(1)
	return _chibi.current_state == state


func _move_until_position(target: Vector3, frame_limit: int) -> bool:
	for _frame in frame_limit:
		if _chibi.current_state == "PolePerch" and _chibi.global_position.distance_to(target) < 0.12:
			return true
		await _ticks(1)
	return _chibi.current_state == "PolePerch" and _chibi.global_position.distance_to(target) < 0.12


func _reset(position: Vector3) -> void:
	_chibi.chibi_input.clear_touch_input()
	_chibi.reset_for_respawn(position)
	_chibi.rotation.y = 0.0
	_chibi.camera_ctrl.yaw = 0.0


func _ticks(count: int) -> void:
	for _frame in count:
		await _tree.physics_frame


func _test_collision_box(parent: Node3D, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	body.global_position = center
	return body
