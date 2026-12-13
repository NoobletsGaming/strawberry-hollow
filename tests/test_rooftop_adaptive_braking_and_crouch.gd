extends SceneTree

## Runtime regressions for matched-profile braking and 0.90 m crouch contacts.

const LAB_HELPERS := preload("res://tests/movement_lab_test_helpers.gd")
const REFERENCE_INPUTS := "res://tests/fixtures/character_movement_reference.json"
const REFERENCE_CASE := "flat-walk-run-brake"
const MAX_REFERENCE_PLANAR_ERROR := 0.01
const MAX_REFERENCE_VERTICAL_ERROR := 0.02
const MAX_PROFILE_PLANAR_ERROR := 0.01
const MAX_SPEED_ERROR := 0.15
const MAX_SOLE_ERROR := 0.025
const MAX_PLANTED_TARGET_STEP := 0.004
const MIN_STANCE_STREAK := 2
const MIN_BRAKE_TRAVEL_SPEED := 0.8
const MIN_FORWARD_SUPPORT_OFFSET := 0.02
const MIN_DUCK_SWING_REACH := -0.12
const MAX_DUCK_SWING_REACH := 0.11
const MIN_DUCK_SWING_CLEARANCE := 0.006
const MAX_DUCK_SWING_CLEARANCE := 0.10
const MIN_DUCK_KNEE_ANGLE := 105.0
const MAX_DUCK_KNEE_ABOVE_HIP_FALLBACK := 0.045
const MAX_DUCK_ANKLE_ANGLE := 20.0
const DUCK_REACH_TOLERANCE := 0.01
const DUCK_CLEARANCE_TOLERANCE := 0.002
const DUCK_ANKLE_ANGLE_TOLERANCE := 1.0

var _checks := 0
var _failures := 0
var _gym: Node3D
var _lab: Node3D
var _runner: ParkourController
var _flat_start: Marker3D
var _overhang_start: Marker3D
var _overhang_frame: Node3D
var _overhang_z_min := 0.0
var _overhang_z_max := 0.0
var _overhang_center_x := 0.0
var _overhang_floor_top := 0.0
var _overhang_half_width := 0.0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 60
	call_deferred("_run")


func _run() -> void:
	var reference_case := _load_reference_case()
	if reference_case.is_empty():
		_finish()
		return
	_gym = await _open_gym()
	if _gym == null:
		_finish()
		return
	_runner = LAB_HELPERS.runner(_gym)
	_lab = LAB_HELPERS.lab(_gym)
	_flat_start = LAB_HELPERS.route_start(_lab, "FlatReference")
	_overhang_start = LAB_HELPERS.route_start(_lab, "Overhang90")
	if not _check(_flat_start != null and _overhang_start != null
		and _initialize_overhang_geometry(),
		"Movement Lab exposes stable flat and 0.90 m overhang starts and geometry"):
		_finish()
		return
	var start_offset := _vector_from_array(reference_case.get("start_offset", []))
	var end_offset := _vector_from_array(reference_case.get("end_offset", []))
	var reference_start := _flat_start.to_global(start_offset)
	var reference_end := _flat_start.to_global(end_offset)
	var reference_max_speed := float(reference_case.get("maximum_observed_planar_speed_mps", 0.0))

	_set_profile(false)
	var baseline := await _run_flat_reference(_runner, reference_case, false)
	_set_profile(true)
	var adaptive := await _run_flat_reference(_runner, reference_case, true)
	var baseline_start: Vector3 = baseline["start"]
	var adaptive_start: Vector3 = adaptive["start"]
	var baseline_end: Vector3 = baseline["end"]
	var adaptive_end: Vector3 = adaptive["end"]
	_check(_planar_distance(baseline_start, reference_start) <= MAX_REFERENCE_PLANAR_ERROR
		and absf(baseline_start.y - reference_start.y) <= MAX_REFERENCE_VERTICAL_ERROR
		and _planar_distance(adaptive_start, reference_start) <= MAX_REFERENCE_PLANAR_ERROR
		and absf(adaptive_start.y - reference_start.y) <= MAX_REFERENCE_VERTICAL_ERROR
		and _planar_distance(adaptive_start, baseline_start) <= MAX_PROFILE_PLANAR_ERROR,
		"Both profiles restore the pinned start position before replay")
	_check(_planar_distance(baseline_end, reference_end) <= MAX_REFERENCE_PLANAR_ERROR
		and absf(baseline_end.y - reference_end.y) <= MAX_REFERENCE_VERTICAL_ERROR,
		"Production Baseline replays the pinned 59 tick path within 1 cm horizontally and 2 cm vertically")
	_check(_planar_distance(adaptive_end, reference_end) <= MAX_REFERENCE_PLANAR_ERROR
		and absf(adaptive_end.y - reference_end.y) <= MAX_REFERENCE_VERTICAL_ERROR,
		"Adaptive preserves the pinned 59 tick final path within 1 cm horizontally and 2 cm vertically")
	_check(_planar_distance(adaptive_end, baseline_end) <= MAX_PROFILE_PLANAR_ERROR,
		"Adaptive and Baseline finish the same scripted movement within 1 cm")
	_check(absf(float(baseline["max_speed"]) - reference_max_speed) <= MAX_SPEED_ERROR
		and absf(float(adaptive["max_speed"]) - reference_max_speed) <= MAX_SPEED_ERROR,
		"Both profiles retain the pinned run speed within %.2f m/s (Baseline %.3f, Adaptive %.3f)"
		% [MAX_SPEED_ERROR, float(baseline["max_speed"]), float(adaptive["max_speed"])])
	_check(not bool(baseline["saw_crouch_branch"]) and not bool(adaptive["saw_crouch_branch"]),
		"The UAL crouch branch stays inactive during ordinary grounded movement in both profiles")
	_check(bool(adaptive["saw_grounded_release"]),
		"Intentional travel releases a foot after observing its accepted planted stance")
	_check(float(adaptive["max_brake_weight"]) >= 0.10
		and float(adaptive["max_brake_contact_weight"]) >= 0.15
		and bool(adaptive["brake_support_weighted"])
		and bool(adaptive["brake_support_ahead"])
		and bool(adaptive["brake_contact_weight_risen"])
		and bool(adaptive["brake_sole_approached"]),
		"While speed declines, forward support weight rises ahead of travel and its visible sole approaches target (pose %.3f, foot %.3f, ahead %.3f m, error %.3f→%.3f m)"
		% [float(adaptive["max_brake_weight"]), float(adaptive["max_brake_contact_weight"]),
			float(adaptive["max_brake_forward_offset"]), float(adaptive["brake_initial_sole_error"]),
			float(adaptive["brake_min_sole_error"])])
	_check(int(adaptive["stopped_pair_streak"]) >= 3
		and float(adaptive["settle_weight_with_pair"]) >= 0.10
		and float(adaptive["stopped_sole_error"]) <= MAX_SOLE_ERROR,
		"After braking, both accepted feet reacquire a post-modifier stance (streak %d, weight %.3f, sole error %.4f m)"
		% [int(adaptive["stopped_pair_streak"]), float(adaptive["settle_weight_with_pair"]),
			float(adaptive["stopped_sole_error"])])
	print("[MOVEMENT LAB STOP] baseline_end=%s adaptive_end=%s baseline_speed=%.3f adaptive_speed=%.3f brake=%.3f settle=%.3f" % [
		str(baseline["end"]), str(adaptive["end"]), float(baseline["max_speed"]),
		float(adaptive["max_speed"]), float(adaptive["max_brake_weight"]),
		float(adaptive["settle_weight_with_pair"]),
	])

	await _test_stop_then_resume(_runner)
	await _test_real_overhang_crouch(_runner)
	_gym.queue_free()
	await process_frame
	await process_frame
	_finish()


func _load_reference_case() -> Dictionary:
	var source := FileAccess.get_file_as_string(REFERENCE_INPUTS)
	if not _check(not source.is_empty(), "The test-owned character reference inputs are available"):
		return {}
	var parsed: Variant = JSON.parse_string(source)
	if not _check(parsed is Dictionary, "The character reference inputs parse as JSON"):
		return {}
	var case: Dictionary = parsed
	var steps: Array = case.get("steps", [])
	var matches_reference: bool = str(case.get("name", "")) == REFERENCE_CASE \
		and steps.size() == 3 \
		and steps[0].get("actions", []) == ["move_forward"] \
		and int(steps[0].get("ticks", 0)) == 19 \
		and is_equal_approx(float(steps[0].get("strength", 1.0)), 0.38) \
		and steps[1].get("actions", []) == ["move_forward"] \
		and int(steps[1].get("ticks", 0)) == 16 \
		and steps[2].get("actions", []).is_empty() \
		and int(steps[2].get("ticks", 0)) == 24
	_check(matches_reference,
		"The test case matches 19 partial, 16 full, then 24 neutral ticks")
	return case if matches_reference else {}


func _open_gym() -> Node3D:
	var gym := await LAB_HELPERS.open_gym(self)
	if not _check(gym != null, "Rooftop Gym loads for the matched braking run"):
		return null
	var runner := LAB_HELPERS.runner(gym)
	_lab = LAB_HELPERS.lab(gym)
	if not _check(runner != null and _lab != null and runner.is_on_floor(),
		"Rooftop Gym owns its runner and shared Movement Lab"):
		gym.queue_free()
		return null
	return gym


func _set_profile(use_adaptive: bool) -> void:
	LAB_HELPERS.set_profile(_runner, use_adaptive)
	_check(_runner.adaptive_grounded_movement
		== use_adaptive and _runner.anim_ctrl.is_adaptive_traversal_enabled() == use_adaptive,
		"The same Gym visit selects the requested %s profile" % ("Adaptive" if use_adaptive else "Baseline"))


func _run_flat_reference(runner: ParkourController, reference_case: Dictionary, use_adaptive: bool) -> Dictionary:
	_clear_scripted_input(runner)
	LAB_HELPERS.respawn_at(runner, _flat_start)
	_check(runner.is_on_floor(),
		"Flat Reference resets before each %s replay" % ("Adaptive" if use_adaptive else "Baseline"))
	await _ticks(12)
	var start_position := runner.global_position
	var max_speed := 0.0
	var saw_grounded_release := false
	var saw_crouch_branch := false
	var seen_planted_side: Array[bool] = [
		runner.pose_mod.is_ground_foot_planted(0),
		runner.pose_mod.is_ground_foot_planted(1),
	]
	var max_brake_weight := 0.0
	var max_brake_contact_weight := 0.0
	var brake_support_weighted := false
	var stopped_pair_streak := 0
	var current_pair_streak := 0
	var settle_weight_with_pair := 0.0
	var stopped_sole_error := 0.0
	var recorded_brake_side := -1
	var max_brake_forward_offset := -INF
	var brake_support_ahead := false
	var brake_contact_weight_risen := false
	var brake_sole_approached := false
	var initial_brake_sole_error := INF
	var minimum_brake_sole_error := INF
	var previous_contact_weight: Array[float] = [0.0, 0.0]
	var previous_contact_error: Array[float] = [INF, INF]
	var previous_planar_speed := -1.0
	var adaptive_profile := use_adaptive
	var steps: Array = reference_case.get("steps", [])
	for step_value: Variant in steps:
		if not (step_value is Dictionary):
			continue
		var step: Dictionary = step_value
		var actions: Array = step.get("actions", [])
		var move := _movement_from_actions(actions)
		var strength := float(step.get("strength", 1.0))
		var tick_count := int(step.get("ticks", 0))
		for action: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back", &"sprint"]:
			Input.action_release(action)
		for action_value: Variant in actions:
			var action := StringName(str(action_value))
			if action == &"sprint":
				Input.action_press(action)
			else:
				Input.action_press(action, strength)
		runner.chibi_input.set_touch_move(Vector2.ZERO)
		for _tick in tick_count:
			await physics_frame
			var horizontal_velocity := Vector3(runner.get_real_velocity().x, 0.0, runner.get_real_velocity().z)
			var planar_speed := horizontal_velocity.length()
			var crouch_clip_state: Dictionary = runner.anim_ctrl.get_adaptive_crouch_clip_state()
			saw_crouch_branch = saw_crouch_branch or bool(crouch_clip_state.get("active", false))
			var speed_declining := previous_planar_speed >= 0.0 \
				and planar_speed < previous_planar_speed - 0.0001
			max_speed = maxf(max_speed, planar_speed)
			if not adaptive_profile:
				previous_planar_speed = planar_speed
				continue
			var left_planted := runner.pose_mod.is_ground_foot_planted(0)
			var right_planted := runner.pose_mod.is_ground_foot_planted(1)
			if not move.is_zero_approx():
				for side in 2:
					var planted := left_planted if side == 0 else right_planted
					if planted:
						seen_planted_side[side] = true
					elif seen_planted_side[side]:
						saw_grounded_release = true
			var brake_weight := float(runner.pose_mod.call("get_adaptive_brake_pose_weight"))
			var brake_side := int(runner.pose_mod.call("get_adaptive_brake_support_side"))
			if move.is_zero_approx() and speed_declining and planar_speed > MIN_BRAKE_TRAVEL_SPEED \
				and brake_weight >= 0.10 and brake_side >= 0:
				max_brake_weight = maxf(max_brake_weight, brake_weight)
				var contact_weight := float(runner.pose_mod.call("get_ground_foot_contact_weight", brake_side))
				max_brake_contact_weight = maxf(max_brake_contact_weight, contact_weight)
				if contact_weight >= 0.15:
					recorded_brake_side = brake_side
					brake_support_weighted = true
					var target := runner.pose_mod.get_ground_contact_target_world(brake_side)
					var travel_direction := horizontal_velocity.normalized()
					var forward_offset := Vector3(target.x - runner.global_position.x, 0.0,
						target.z - runner.global_position.z).dot(travel_direction)
					max_brake_forward_offset = maxf(max_brake_forward_offset, forward_offset)
					if forward_offset >= MIN_FORWARD_SUPPORT_OFFSET:
						brake_support_ahead = true
					var sole := runner.pose_mod.get_ground_sole_world(brake_side)
					var sole_error := sole.distance_to(target)
					if initial_brake_sole_error == INF:
						initial_brake_sole_error = sole_error
					minimum_brake_sole_error = minf(minimum_brake_sole_error, sole_error)
					if (previous_contact_weight[brake_side] <= 0.05 and contact_weight > 0.05) \
						or contact_weight > previous_contact_weight[brake_side] + 0.01:
						brake_contact_weight_risen = true
						if previous_contact_weight[brake_side] > 0.05 \
							and sole_error < previous_contact_error[brake_side] - 0.001:
							brake_sole_approached = true
					if sole_error <= 0.015:
						brake_sole_approached = true
					previous_contact_weight[brake_side] = contact_weight
					previous_contact_error[brake_side] = sole_error
			var settle_weight := float(runner.pose_mod.call("get_adaptive_stop_settle_weight"))
			var stopped := runner.current_state == "Locomotion" and runner.is_on_floor() \
				and runner.get_real_velocity().length() <= 0.12
			if stopped and left_planted and right_planted and settle_weight >= 0.10:
				current_pair_streak += 1
				stopped_pair_streak = maxi(stopped_pair_streak, current_pair_streak)
				settle_weight_with_pair = maxf(settle_weight_with_pair, settle_weight)
				for side in 2:
					var target := runner.pose_mod.get_ground_contact_target_world(side)
					var final_sole := runner.pose_mod.get_ground_sole_world(side)
					stopped_sole_error = maxf(stopped_sole_error, final_sole.distance_to(target))
			else:
				current_pair_streak = 0
			previous_planar_speed = planar_speed
	return {
		"start": start_position,
		"end": runner.global_position,
		"max_speed": max_speed,
		"saw_crouch_branch": saw_crouch_branch,
		"saw_grounded_release": saw_grounded_release,
		"max_brake_weight": max_brake_weight,
		"max_brake_contact_weight": max_brake_contact_weight,
		"brake_support_weighted": brake_support_weighted,
		"brake_support_ahead": brake_support_ahead,
		"brake_contact_weight_risen": brake_contact_weight_risen,
		"brake_sole_approached": brake_sole_approached,
		"max_brake_forward_offset": max_brake_forward_offset,
		"brake_initial_sole_error": initial_brake_sole_error,
		"brake_min_sole_error": minimum_brake_sole_error,
		"stopped_pair_streak": stopped_pair_streak,
		"settle_weight_with_pair": settle_weight_with_pair,
		"stopped_sole_error": stopped_sole_error,
		"brake_support_side": recorded_brake_side,
	}


func _vector_from_array(values: Array) -> Vector3:
	if values.size() != 3:
		return Vector3.INF
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _initialize_overhang_geometry() -> bool:
	var floor_body := _lab.find_child("OverhangFloor90", true, false) as Node3D
	var roof_body := _lab.find_child("OverhangRoof90", true, false) as Node3D
	if floor_body == null or roof_body == null:
		return false
	var floor_collision := floor_body.find_child("CollisionShape3D", true, false) as CollisionShape3D
	var roof_collision := roof_body.find_child("CollisionShape3D", true, false) as CollisionShape3D
	if floor_collision == null or roof_collision == null:
		return false
	var floor_shape := floor_collision.shape as BoxShape3D
	var roof_shape := roof_collision.shape as BoxShape3D
	if floor_shape == null or roof_shape == null:
		return false
	_overhang_frame = floor_body.get_parent() as Node3D
	if _overhang_frame == null:
		return false
	var floor_center := _overhang_frame.to_local(floor_collision.global_position)
	var roof_center := _overhang_frame.to_local(roof_collision.global_position)
	_overhang_z_min = floor_center.z - floor_shape.size.z * 0.5
	_overhang_z_max = floor_center.z + floor_shape.size.z * 0.5
	_overhang_center_x = floor_center.x
	_overhang_floor_top = floor_center.y + floor_shape.size.y * 0.5
	_overhang_half_width = floor_shape.size.x * 0.5
	var underside_y := roof_center.y - roof_shape.size.y * 0.5
	return _check(absf(underside_y - _overhang_floor_top - 0.90) <= 0.02,
		"The deck's clearance control measures 0.90 m from floor top to roof underside")


func _overhang_local_point(world_point: Vector3) -> Vector3:
	return _overhang_frame.to_local(world_point)


func _test_real_overhang_crouch(runner: ParkourController) -> void:
	_set_profile(true)
	_clear_scripted_input(runner)
	runner.flow_level = 0.0
	runner.velocity = Vector3.ZERO
	LAB_HELPERS.respawn_at(runner, _overhang_start)
	await _ticks(12)
	_check(runner.is_on_floor(), "The runner settles at the approach to the Gym 0.90 m overhang")

	var duck_ticks := 0
	var duck_samples_in_lane := 0
	var smallest_duck_capsule := INF
	var target_streak: Array[int] = [0, 0]
	var longest_target_streak: Array[int] = [0, 0]
	var previous_target: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var previous_valid: Array[bool] = [false, false]
	var previous_contact_weight: Array[float] = [0.0, 0.0]
	var target_sample_count: Array[int] = [0, 0]
	var planted_sample_count: Array[int] = [0, 0]
	var contact_weight_rise: Array[bool] = [false, false]
	var contact_weight_fall: Array[bool] = [false, false]
	var target_jitter: Array[float] = [0.0, 0.0]
	var max_sole_error: Array[float] = [0.0, 0.0]
	var forward_crouch_clip_samples := 0
	var forward_crouch_motion_weight := 0.0
	var duck_pose_metrics := _new_duck_pose_metrics()
	var duck_pose_callback := Callable(self, "_capture_duck_pose_sample").bind(runner, duck_pose_metrics)
	runner.pose_mod.modification_processed.connect(duck_pose_callback)
	var duck_exit := false
	var entered_lane := false
	runner.chibi_input.set_touch_move(Vector2(0.0, -1.0))
	for _tick in 150:
		await physics_frame
		var root_point := _overhang_local_point(runner.global_position)
		var root_in_overhang := root_point.z >= _overhang_z_min - 0.25 \
			and root_point.z <= _overhang_z_max + 0.25
		entered_lane = entered_lane or root_in_overhang
		if runner.is_adaptive_ducking():
			duck_ticks += 1
			var capsule := runner.collision_shape.shape as CapsuleShape3D
			if capsule != null:
				smallest_duck_capsule = minf(smallest_duck_capsule, capsule.height)
		if runner.is_adaptive_ducking() and root_in_overhang and runner.is_on_floor():
			duck_samples_in_lane += 1
			var crouch_clip_state: Dictionary = runner.anim_ctrl.get_adaptive_crouch_clip_state()
			if bool(crouch_clip_state.get("active", false)) \
				and str(crouch_clip_state.get("clip", "")) == "ual/Crouch_Fwd":
				var motion_weight := float(crouch_clip_state.get("motion_weight", 0.0))
				if motion_weight > 0.5:
					forward_crouch_clip_samples += 1
					forward_crouch_motion_weight = maxf(forward_crouch_motion_weight, motion_weight)
			for side in 2:
				var contact_weight := float(runner.pose_mod.call("get_ground_foot_contact_weight", side))
				if contact_weight <= 0.001:
					target_streak[side] = 0
					previous_valid[side] = false
					previous_contact_weight[side] = 0.0
					continue
				var target := runner.pose_mod.get_ground_contact_target_world(side)
				var target_local := _overhang_local_point(target)
				var target_on_fixture := absf(target_local.x - _overhang_center_x) <= _overhang_half_width + 0.05 \
					and target_local.z >= _overhang_z_min - 0.04 and target_local.z <= _overhang_z_max + 0.04 \
					and absf(target_local.y - _overhang_floor_top) <= 0.06
				if not target_on_fixture:
					target_streak[side] = 0
					previous_valid[side] = false
					continue
				target_sample_count[side] += 1
				if contact_weight > previous_contact_weight[side] + 0.01:
					contact_weight_rise[side] = true
				elif contact_weight < previous_contact_weight[side] - 0.01:
					contact_weight_fall[side] = true
				previous_contact_weight[side] = contact_weight
				if contact_weight >= 0.85 and runner.pose_mod.is_ground_foot_planted(side):
					planted_sample_count[side] += 1
					var final_sole := runner.pose_mod.get_ground_sole_world(side)
					var sole_error := final_sole.distance_to(target)
					max_sole_error[side] = maxf(max_sole_error[side], sole_error)
				if previous_valid[side]:
					var target_step := target.distance_to(previous_target[side])
					if target_step <= MAX_PLANTED_TARGET_STEP:
						target_jitter[side] = maxf(target_jitter[side], target_step)
						target_streak[side] += 1
					else:
						# A target change begins a new natural stance. Measure drift only
						# while the same accepted support remains anchored.
						target_streak[side] = 1
				else:
					target_streak[side] = 1
				previous_target[side] = target
				previous_valid[side] = true
				longest_target_streak[side] = maxi(longest_target_streak[side], target_streak[side])
		if entered_lane and root_point.z < _overhang_z_min - 0.25 \
			and not runner.is_adaptive_ducking():
			break
	runner.pose_mod.modification_processed.disconnect(duck_pose_callback)
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	for _tick in 80:
		await physics_frame
		if not runner.is_adaptive_ducking() and runner.collision_shape.shape is CapsuleShape3D:
			var standing := runner.collision_shape.shape as CapsuleShape3D
			if is_equal_approx(standing.height, runner.config.capsule_height):
				duck_exit = true
				break
	var final_capsule := runner.collision_shape.shape as CapsuleShape3D
	var final_local := _overhang_local_point(runner.global_position)
	var cleared_lane := runner.is_on_floor() and final_local.z < _overhang_z_min - 0.25
	_check(duck_samples_in_lane >= 15 and smallest_duck_capsule <= 0.82,
		"Adaptive sustains its reduced capsule under the actual 0.90 m roof (%d lane ticks of %d, %.3f m capsule)"
		% [duck_samples_in_lane, duck_ticks, smallest_duck_capsule])
	_check(forward_crouch_clip_samples >= 8,
		"Straight travel under the actual roof uses the contributing UAL Crouch_Fwd clip (%d qualifying samples, motion weight %.3f)"
		% [forward_crouch_clip_samples, forward_crouch_motion_weight])
	for side in 2:
		_check(target_sample_count[side] > 0 and longest_target_streak[side] >= MIN_STANCE_STREAK
			and planted_sample_count[side] > 0,
			"Foot %d retains its deck-floor target through a loaded crouched stance (%d anchored samples, %d planted samples, streak %d, weight rise/fall %s/%s)"
			% [side, target_sample_count[side], planted_sample_count[side], longest_target_streak[side],
				str(contact_weight_rise[side]), str(contact_weight_fall[side])])
		_check(planted_sample_count[side] > 0 and max_sole_error[side] <= MAX_SOLE_ERROR
			and target_jitter[side] <= MAX_PLANTED_TARGET_STEP,
			"Foot %d keeps accepted full-load post-modifier sole error %.4f m and target motion %.4f m within limits"
			% [side, max_sole_error[side], target_jitter[side]])
	_check(cleared_lane and duck_exit and not runner.is_adaptive_ducking()
		and final_capsule != null and is_equal_approx(final_capsule.height, runner.config.capsule_height),
		"After crossing the actual roof, controller clearance safely restores the standing capsule")
	var crouch_branch_released := false
	for _tick in 24:
		await physics_frame
		var crouch_clip_state: Dictionary = runner.anim_ctrl.get_adaptive_crouch_clip_state()
		if not bool(crouch_clip_state.get("active", false)):
			crouch_branch_released = true
			break
	_check(crouch_branch_released,
		"After standing clearance returns, Adaptive releases its UAL crouch branch to the regular gait")
	_check_duck_pose_bounds(duck_pose_metrics)
	print("[MOVEMENT LAB DUCK] duck_ticks=%d lane_ticks=%d crouch_forward_samples=%d crouch_motion_weight=%.3f branch_released=%s target_samples=%s planted_samples=%s stance_streak=%s rise=%s fall=%s sole_error=%s target_step=%s exit=%s cleared=%s z=%.3f" % [
		duck_ticks, duck_samples_in_lane, forward_crouch_clip_samples, forward_crouch_motion_weight,
		str(crouch_branch_released), str(target_sample_count), str(planted_sample_count),
		str(longest_target_streak), str(contact_weight_rise), str(contact_weight_fall),
		str(max_sole_error), str(target_jitter),
		str(duck_exit), str(cleared_lane), final_local.z,
	])
	await _test_stop_reverse_under_overhang(runner)


func _new_duck_pose_metrics() -> Dictionary:
	return {
		"samples": [0, 0],
		"min_reach": INF,
		"max_reach": -INF,
		"min_clearance": INF,
		"max_clearance": -INF,
		"min_knee_angle": INF,
		"max_knee_above_hip": -INF,
		"knee_infeasible_samples": 0,
		"knee_feasible_samples": 0,
		"knee_feasible_deficit_samples": 0,
		"min_feasible_knee_angle": INF,
		"max_feasible_knee_deficit": 0.0,
		"max_pitch": 0.0,
		"max_roll": 0.0,
	}


func _capture_duck_pose_sample(runner: ParkourController, metrics: Dictionary) -> void:
	if runner == null or not is_instance_valid(runner.pose_mod) \
		or not runner.is_adaptive_ducking() or not runner.is_on_floor() \
		or float(runner.pose_mod._adaptive_duck_weight) <= 0.85:
		return
	var root_local := _overhang_local_point(runner.global_position)
	var root_in_overhang := root_local.z >= _overhang_z_min - 0.25 \
		and root_local.z <= _overhang_z_max + 0.25
	if not root_in_overhang:
		return
	var binder := runner.get_node_or_null("ChibiRigBinder") as ChibiRigBinder
	if binder == null or binder.skeleton == null:
		return
	var skeleton := binder.skeleton
	var bones := [
		[skeleton.find_bone("thigh_l"), skeleton.find_bone("calf_l"), skeleton.find_bone("foot_l")],
		[skeleton.find_bone("thigh_r"), skeleton.find_bone("calf_r"), skeleton.find_bone("foot_r")],
	]
	var skeleton_world := skeleton.get_global_transform_interpolated()
	var sample_counts: Array = metrics["samples"]
	for side in 2:
		var foot_state: Variant = runner.pose_mod._ground_feet[side]
		if bool(foot_state.anchored):
			continue
		var sole := runner.pose_mod.get_visible_sole_world(side)
		if not sole.is_finite():
			continue
		var support_hit: Dictionary = runner.pose_mod.call("_raycast_walkable_ground", sole)
		if support_hit.is_empty():
			continue
		var support_normal: Vector3 = (support_hit["normal"] as Vector3).normalized()
		var travel: Vector3 = runner.pose_mod._adaptive_support_velocity.slide(support_normal)
		if travel.length() < MIN_BRAKE_TRAVEL_SPEED:
			continue
		var runner_origin := runner.get_global_transform_interpolated().origin
		var reach := (sole - runner_origin).slide(support_normal).dot(travel.normalized())
		var clearance := (sole - (support_hit["position"] as Vector3)).dot(support_normal)
		var hip := (skeleton_world * skeleton.get_bone_global_pose(int(bones[side][0]))).origin
		var knee := (skeleton_world * skeleton.get_bone_global_pose(int(bones[side][1]))).origin
		var ankle := (skeleton_world * skeleton.get_bone_global_pose(int(bones[side][2]))).origin
		var upper_segment := hip - knee
		var lower_segment := ankle - knee
		if upper_segment.length_squared() < 1e-8 or lower_segment.length_squared() < 1e-8:
			continue
		var knee_angle := rad_to_deg(upper_segment.angle_to(lower_segment))
		var knee_above_hip := (knee - hip).dot(support_normal)
		var minimum_knee_reach_squared := upper_segment.length_squared() + lower_segment.length_squared() \
			- 2.0 * upper_segment.length() * lower_segment.length() \
			* cos(deg_to_rad(MIN_DUCK_KNEE_ANGLE))
		var minimum_knee_reach := sqrt(maxf(minimum_knee_reach_squared, 0.0))
		var actual_hip_ankle_reach := hip.distance_to(ankle)
		# Law of cosines: a shorter hip-to-ankle span cannot meet the desired
		# internal angle without changing the supported sole or the leg lengths.
		if actual_hip_ankle_reach + 0.005 < minimum_knee_reach:
			metrics["knee_infeasible_samples"] = int(metrics["knee_infeasible_samples"]) + 1
		else:
			metrics["knee_feasible_samples"] = int(metrics["knee_feasible_samples"]) + 1
			metrics["min_feasible_knee_angle"] = minf(
				float(metrics["min_feasible_knee_angle"]), knee_angle
			)
			if knee_angle < MIN_DUCK_KNEE_ANGLE:
				metrics["knee_feasible_deficit_samples"] = int(metrics["knee_feasible_deficit_samples"]) + 1
				metrics["max_feasible_knee_deficit"] = maxf(
					float(metrics["max_feasible_knee_deficit"]),
				MIN_DUCK_KNEE_ANGLE - knee_angle
				)
		var sole_basis := runner.pose_mod.get_visible_sole_basis_world(side).orthonormalized()
		var sole_up := sole_basis.y.normalized()
		var sole_forward := -sole_basis.z.normalized()
		var sole_right := sole_basis.x.normalized()
		var pitch := absf(rad_to_deg(atan2(sole_forward.dot(support_normal), sole_up.dot(support_normal))))
		var roll := absf(rad_to_deg(atan2(sole_right.dot(support_normal), sole_up.dot(support_normal))))
		sample_counts[side] = int(sample_counts[side]) + 1
		metrics["min_reach"] = minf(float(metrics["min_reach"]), reach)
		metrics["max_reach"] = maxf(float(metrics["max_reach"]), reach)
		metrics["min_clearance"] = minf(float(metrics["min_clearance"]), clearance)
		metrics["max_clearance"] = maxf(float(metrics["max_clearance"]), clearance)
		metrics["min_knee_angle"] = minf(float(metrics["min_knee_angle"]), knee_angle)
		metrics["max_knee_above_hip"] = maxf(float(metrics["max_knee_above_hip"]), knee_above_hip)
		metrics["max_pitch"] = maxf(float(metrics["max_pitch"]), pitch)
		metrics["max_roll"] = maxf(float(metrics["max_roll"]), roll)
	metrics["samples"] = sample_counts


func _check_duck_pose_bounds(metrics: Dictionary) -> void:
	var samples: Array = metrics["samples"]
	var have_both_sides := int(samples[0]) > 0 and int(samples[1]) > 0
	var reach_in_bounds := float(metrics["min_reach"]) >= MIN_DUCK_SWING_REACH - DUCK_REACH_TOLERANCE \
		and float(metrics["max_reach"]) <= MAX_DUCK_SWING_REACH + DUCK_REACH_TOLERANCE
	var clearance_in_bounds := float(metrics["min_clearance"]) >= MIN_DUCK_SWING_CLEARANCE - DUCK_CLEARANCE_TOLERANCE \
		and float(metrics["max_clearance"]) <= MAX_DUCK_SWING_CLEARANCE + DUCK_CLEARANCE_TOLERANCE
	_check(have_both_sides,
		"Post-modifier bounds sample both genuinely free feet above 0.85 duck weight (samples %s)" % [str(samples)])
	_check(have_both_sides and reach_in_bounds,
		"Free swing soles stay within %.2f..%.2f m along travel, allowing %.2f m sample tolerance (observed %.3f..%.3f m)"
		% [MIN_DUCK_SWING_REACH, MAX_DUCK_SWING_REACH, DUCK_REACH_TOLERANCE,
			float(metrics["min_reach"]), float(metrics["max_reach"])])
	_check(have_both_sides and clearance_in_bounds,
		"Free swing soles clear the floor by %.3f..%.2f m, allowing %.3f m sample tolerance (observed %.3f..%.3f m)"
		% [MIN_DUCK_SWING_CLEARANCE, MAX_DUCK_SWING_CLEARANCE, DUCK_CLEARANCE_TOLERANCE,
			float(metrics["min_clearance"]), float(metrics["max_clearance"])])
	_check(have_both_sides and float(metrics["max_knee_above_hip"]) <= MAX_DUCK_KNEE_ABOVE_HIP_FALLBACK,
		"Measured swing knee rise stays within the 4.5 cm fallback envelope (observed %.3f m; baseline capture peaked 10.2 cm above pelvis)"
		% float(metrics["max_knee_above_hip"]))
	_check(have_both_sides and float(metrics["max_pitch"]) <= MAX_DUCK_ANKLE_ANGLE + DUCK_ANKLE_ANGLE_TOLERANCE \
		and float(metrics["max_roll"]) <= MAX_DUCK_ANKLE_ANGLE + DUCK_ANKLE_ANGLE_TOLERANCE,
		"Free shoe pitch/roll stay within %.0f° of the local floor plus %.0f° sample tolerance (observed %.1f°/%.1f°)"
		% [MAX_DUCK_ANKLE_ANGLE, DUCK_ANKLE_ANGLE_TOLERANCE,
			float(metrics["max_pitch"]), float(metrics["max_roll"])])
	print("[MOVEMENT LAB DUCK POSE] samples=%s reach=%.3f..%.3f clearance=%.3f..%.3f knee_internal_min=%.1f° knee_rise=%.3f m knee_target_feasibility=infeasible:%d feasible:%d feasible_below_105:%d min_feasible_angle=%.3f° max_deficit=%.3f° pitch=%.1f° roll=%.1f°" % [
		str(samples), float(metrics["min_reach"]), float(metrics["max_reach"]),
		float(metrics["min_clearance"]), float(metrics["max_clearance"]),
		float(metrics["min_knee_angle"]), float(metrics["max_knee_above_hip"]),
		int(metrics["knee_infeasible_samples"]), int(metrics["knee_feasible_samples"]),
		int(metrics["knee_feasible_deficit_samples"]), float(metrics["min_feasible_knee_angle"]),
		float(metrics["max_feasible_knee_deficit"]),
		float(metrics["max_pitch"]), float(metrics["max_roll"]),
	])


func _test_stop_reverse_under_overhang(runner: ParkourController) -> void:
	_clear_scripted_input(runner)
	runner.flow_level = 0.0
	runner.velocity = Vector3.ZERO
	LAB_HELPERS.respawn_at(runner, _overhang_start)
	await _ticks(12)
	runner.chibi_input.set_touch_move(Vector2(0.0, -1.0))
	var reached_roof := false
	for _tick in 110:
		await physics_frame
		if runner.is_adaptive_ducking() \
			and _overhang_local_point(runner.global_position).z <= _overhang_z_max - 0.85:
			reached_roof = true
			break
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	var stopped_under_roof := false
	for _tick in 60:
		await physics_frame
		var local_root := _overhang_local_point(runner.global_position)
		if runner.is_adaptive_ducking() and runner.is_on_floor() \
			and local_root.z >= _overhang_z_min + 0.25 \
			and local_root.z <= _overhang_z_max - 0.85 \
			and runner.get_real_velocity().length() <= 0.12:
			stopped_under_roof = true
			break
	_check(reached_roof and stopped_under_roof,
		"Adaptive stays ducked and supported when it stops beneath the real roof")
	var stopped_crouch_idle_samples := 0
	for _tick in 12:
		await physics_frame
		var crouch_clip_state: Dictionary = runner.anim_ctrl.get_adaptive_crouch_clip_state()
		if bool(crouch_clip_state.get("active", false)) \
			and str(crouch_clip_state.get("clip", "")) == "ual/Crouch_Idle":
			stopped_crouch_idle_samples += 1
	_check(stopped_under_roof and stopped_crouch_idle_samples >= 6,
		"A supported stop beneath the roof selects the contributing UAL Crouch_Idle clip (%d samples)"
		% stopped_crouch_idle_samples)
	var reverse_start_local_z := _overhang_local_point(runner.global_position).z
	runner.chibi_input.set_touch_move(Vector2(0.0, 1.0))
	var reversed_in_lane := false
	for _tick in 24:
		await physics_frame
		if _overhang_local_point(runner.global_position).z > reverse_start_local_z + 0.05:
			reversed_in_lane = true
			break
	var stayed_ducked_after_reverse := runner.is_adaptive_ducking() and runner.is_on_floor() \
		and _overhang_local_point(runner.global_position).z >= _overhang_z_min + 0.25 \
		and _overhang_local_point(runner.global_position).z <= _overhang_z_max - 0.35
	_check(reversed_in_lane and stayed_ducked_after_reverse,
		"A brief reversal beneath the roof changes travel while Adaptive stays ducked and grounded")
	var resumed_forward_from_z := _overhang_local_point(runner.global_position).z
	runner.chibi_input.set_touch_move(Vector2(0.0, -1.0))
	var cleared_after_resume := false
	for _tick in 100:
		await physics_frame
		var capsule := runner.collision_shape.shape as CapsuleShape3D
		if _overhang_local_point(runner.global_position).z < _overhang_z_min - 0.25 \
			and not runner.is_adaptive_ducking() and runner.is_on_floor() \
			and capsule != null and is_equal_approx(capsule.height, runner.config.capsule_height):
			cleared_after_resume = true
			break
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	print("[MOVEMENT LAB DUCK STOP/REVERSE] reached=%s stopped=%s reverse_z=%.3f resumed_z=%.3f cleared=%s final_z=%.3f duck=%s floor=%s" % [
		str(reached_roof), str(stopped_under_roof), reverse_start_local_z, resumed_forward_from_z,
		str(cleared_after_resume), _overhang_local_point(runner.global_position).z, str(runner.is_adaptive_ducking()),
		str(runner.is_on_floor()),
	])
	_check(cleared_after_resume and _overhang_local_point(runner.global_position).z < resumed_forward_from_z,
		"After the stop and reversal, forward travel exits and restores standing after clearance")


func _test_stop_then_resume(runner: ParkourController) -> void:
	_set_profile(true)
	_clear_scripted_input(runner)
	LAB_HELPERS.respawn_at(runner, _flat_start)
	_check(runner.is_on_floor(), "Flat Reference resets before the separate stop-resume replay")
	await _ticks(12)
	runner.chibi_input.set_touch_move(Vector2(0.0, -1.0))
	await _ticks(22)
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	var brake_support_side := -1
	var settled := false
	for _tick in 36:
		await physics_frame
		if float(runner.pose_mod.call("get_adaptive_brake_pose_weight")) >= 0.10:
			var candidate_side := int(runner.pose_mod.call("get_adaptive_brake_support_side"))
			if candidate_side >= 0:
				brake_support_side = candidate_side
		var both_planted := runner.pose_mod.is_ground_foot_planted(0) \
			and runner.pose_mod.is_ground_foot_planted(1)
		if runner.current_state == "Locomotion" and runner.is_on_floor() \
			and runner.get_real_velocity().length() <= 0.12 and both_planted \
			and float(runner.pose_mod.call("get_adaptive_stop_settle_weight")) >= 0.10:
			settled = true
			break
	_check(settled and brake_support_side >= 0,
		"A repeatable run/brake reaches the two-foot stop settle after accepting a forward support")
	if not settled or brake_support_side < 0:
		return
	runner.chibi_input.set_touch_move(Vector2(0.0, -1.0))
	var resumed_speed := false
	var settle_cancelled := false
	var brake_support_released := false
	for _tick in 20:
		await physics_frame
		if runner.get_real_velocity().length() > 0.28:
			resumed_speed = true
			settle_cancelled = float(runner.pose_mod.call("get_adaptive_stop_settle_weight")) <= 0.001
			brake_support_released = int(runner.pose_mod.call("get_adaptive_brake_support_side")) == -1
			if settle_cancelled and brake_support_released:
				break
	_check(resumed_speed and settle_cancelled,
		"Resumed travel above 0.28 m/s immediately cancels the idle stop pose")
	_check(brake_support_released,
		"Resuming movement hands control back from the temporary braking support")
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	await _ticks(3)


func _movement_from_actions(actions: Array) -> Vector2:
	var move := Vector2.ZERO
	for action_value: Variant in actions:
		match str(action_value):
			"move_left":
				move.x -= 1.0
			"move_right":
				move.x += 1.0
			"move_forward":
				move.y -= 1.0
			"move_back":
				move.y += 1.0
	return move.limit_length(1.0)


func _planar_distance(left: Vector3, right: Vector3) -> float:
	return Vector2(left.x - right.x, left.z - right.z).length()


func _clear_scripted_input(runner: ParkourController) -> void:
	for action: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back", &"sprint"]:
		Input.action_release(action)
	runner.chibi_input.set_touch_move(Vector2.ZERO)


func _ticks(count: int) -> void:
	for _frame in count:
		await physics_frame


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: " + description)
		return true
	_failures += 1
	printerr("FAIL: " + description)
	return false


func _finish() -> void:
	if is_instance_valid(_gym):
		_gym.queue_free()
		await process_frame
		await process_frame
	print("=== ROOFTOP ADAPTIVE BRAKING + CROUCH: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
