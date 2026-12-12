extends SceneTree

## Regression for short keyboard taps, planted support transfer, and level idle.
## Run with: godot --headless --path . --script res://tests/run_all.gd -- --filter nature_adaptive_gentle_taps --jobs 1

const COURSE_SCENE := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const FLAT_CHECKPOINT := &"flat_approach"
const FLAT_TAP_START := Vector3(0.0, 0.1, 22.75)
const MOVEMENT_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_forward", &"move_back", &"sprint",
]
const TAP_CASES: Array[Dictionary] = [
	{
		"name": "isolated forward tap",
		"steps": [
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [], "ticks": 30},
		],
		"check_transfer": true,
	},
	{
		"name": "rapid continuation taps",
		"steps": [
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [], "ticks": 1},
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [], "ticks": 30},
		],
		"check_transfer": true,
	},
	{
		"name": "spaced taps",
		"steps": [
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [], "ticks": 8},
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [], "ticks": 30},
		],
		"check_transfer": true,
	},
	{
		"name": "relaxed repeated gentle taps",
		"steps": [
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [], "ticks": 14},
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [], "ticks": 14},
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [], "ticks": 66},
		],
		"check_transfer": true,
		"check_relaxed_coast": true,
	},
	{
		"name": "forward to backward tap",
		"steps": [
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [], "ticks": 3},
			{"actions": [&"move_back"], "ticks": 4},
			{"actions": [], "ticks": 30},
		],
		"check_transfer": true,
	},
	{
		"name": "tap continues into held run",
		"steps": [
			{"actions": [&"move_forward"], "ticks": 4},
			{"actions": [&"move_forward"], "ticks": 24},
			{"actions": [], "ticks": 30},
		],
		"check_transfer": false,
	},
	{
		"name": "idle after backward approach",
		"steps": [
			{"actions": [&"move_back"], "ticks": 4},
			{"actions": [], "ticks": 30},
		],
		"check_transfer": true,
	},
	{
		"name": "idle after left-diagonal approach",
		"steps": [
			{"actions": [&"move_forward", &"move_left"], "ticks": 4},
			{"actions": [], "ticks": 30},
		],
		"check_transfer": true,
	},
	{
		"name": "idle after right-diagonal approach",
		"steps": [
			{"actions": [&"move_forward", &"move_right"], "ticks": 4},
			{"actions": [], "ticks": 30},
		],
		"check_transfer": true,
	},
]
const RESET_SETTLE_TICKS := 12
const IDLE_WINDOW_TICKS := 12
const REQUIRED_IDLE_STREAK := 8
const REQUIRED_TRANSFER_TICKS := 2
const MAX_BODY_PLANAR_TRACE_ERROR := 0.01
const MAX_BODY_VERTICAL_TRACE_ERROR := 0.02
const MAX_BODY_VERTICAL_EXCURSION := 0.025
const MIN_HELD_RUN_SPEED := 3.0
const MAX_TAP_SPEED := 3.0
const MAX_SOLE_ERROR := 0.03
const MAX_SOLE_TILT_DEGREES := 5.0
const MAX_IDLE_TARGET_STEP := 0.004
const MIN_NEUTRAL_STANCE_WIDTH := 0.10
const MAX_NEUTRAL_STANCE_WIDTH := 0.55
const MAX_NEUTRAL_FORE_AFT_SEPARATION := 0.45
const MIN_REPOSITION_DISTANCE := 0.02
const MAX_PLANTED_TARGET_DRIFT_AFTER_TAP := 0.08
const MAX_LEFT_SOLE_DISPLACEMENT_AFTER_REST := 0.06
const SECOND_TAP_COAST_TICKS := 14
const COAST_SUPPORT_GRACE_TICKS := 2

var _checks := 0
var _failures := 0
var _latest_post_ik_runner_id := 0
var _latest_post_ik_feet: Array[Dictionary] = []


func _initialize() -> void:
	Engine.physics_ticks_per_second = 60
	call_deferred("_run")


func _run() -> void:
	_check(Engine.physics_ticks_per_second == 60, "Gentle-tap replay uses deterministic 60 Hz physics ticks")
	var baseline_course := await _open_course(false)
	if baseline_course == null:
		_finish()
		return
	var baseline_results: Dictionary = {}
	for case_value: Dictionary in TAP_CASES:
		baseline_results[str(case_value["name"])] = await _play_case(baseline_course, case_value, false)
	baseline_course.queue_free()
	await process_frame
	await process_frame

	var adaptive_course := await _open_course(true)
	if adaptive_course == null:
		_finish()
		return
	var adaptive_runner := adaptive_course.get_node("Runner") as ParkourController
	_check(adaptive_runner.adaptive_grounded_movement
		and adaptive_course.get_active_movement_profile() == &"adaptive",
		"The real Flat Reference lane uses the course-only Adaptive profile")

	var adaptive_results: Dictionary = {}
	for case_value: Dictionary in TAP_CASES:
		var case_name := str(case_value["name"])
		var adaptive_result: Dictionary = await _play_case(adaptive_course, case_value, true)
		adaptive_results[case_name] = adaptive_result
		var baseline_result: Dictionary = baseline_results.get(case_name, {})
		_check_body_trace_matches(case_name, baseline_result, adaptive_result)
		_check_grounded_no_hop(case_name, adaptive_result)
		_check_settled_idle(case_name, adaptive_result)
		if bool(case_value.get("check_transfer", false)):
			_check_short_transfer(case_name, adaptive_result)
		if bool(case_value.get("check_relaxed_coast", false)):
			_check_relaxed_tap_coast(adaptive_result)
		_print_case_summary(case_name, adaptive_result)
	_check_repeated_tap_continues(adaptive_results)

	adaptive_course.queue_free()
	await process_frame
	await process_frame
	_finish()


func _open_course(use_adaptive: bool) -> Node3D:
	var packed := load(COURSE_SCENE) as PackedScene
	if not _check(packed != null, "The Nature Course scene resource loads"):
		return null
	var course := packed.instantiate() as Node3D
	course.set("adaptive_grounded_movement_enabled", use_adaptive)
	root.add_child(course)
	current_scene = course
	await physics_frame
	var runner := course.get_node_or_null("Runner") as ParkourController
	if not _check(runner != null, "The course contains its shared production runner"):
		course.queue_free()
		return null
	if use_adaptive:
		_bind_post_ik_sampler(runner)
	else:
		_latest_post_ik_runner_id = 0
		_latest_post_ik_feet.clear()
	return course


func _play_case(course: Node3D, case_data: Dictionary, capture_pose: bool) -> Dictionary:
	var runner := course.get_node("Runner") as ParkourController
	_clear_actions(runner)
	var checkpoint_index := _find_flat_checkpoint(course)
	if not _check(checkpoint_index >= 0
		and bool(course.call("restart_from_checkpoint", checkpoint_index)),
		"%s restores Flat Reference before %s" % [
			"Adaptive" if capture_pose else "Baseline", str(case_data["name"]),
		]):
		return {}
	runner.flow_level = 0.0
	runner.reset_for_respawn(FLAT_TAP_START)
	runner.camera_ctrl.reset_after_teleport(true)
	await _ticks(RESET_SETTLE_TICKS)
	var start_position := runner.global_position
	var initial_feet: Array[Dictionary] = []
	if capture_pose:
		initial_feet = _copy_post_ik_feet(runner)
	var samples: Array[Dictionary] = []
	var phases: Array[Dictionary] = []
	var active_actions: Array[StringName] = []
	for step_value: Dictionary in case_data["steps"]:
		var next_actions := _to_action_names(step_value.get("actions", []))
		if not _same_action_set(active_actions, next_actions):
			_apply_actions(next_actions)
			active_actions = next_actions
		var phase_start := samples.size()
		for _tick in int(step_value.get("ticks", 0)):
			await physics_frame
			samples.append(_capture_sample(runner, capture_pose))
		phases.append({
			"actions": next_actions.duplicate(),
			"start": phase_start,
			"end": samples.size(),
		})
	_clear_actions(runner)
	return {
		"start": start_position,
		"samples": samples,
		"phases": phases,
		"initial_feet": initial_feet,
		"adaptive": capture_pose,
	}


func _capture_sample(runner: ParkourController, capture_pose: bool) -> Dictionary:
	var sample := {
		"position": runner.global_position,
		"velocity": runner.get_real_velocity(),
		"state": str(runner.current_state),
		"on_floor": runner.is_on_floor(),
	}
	if capture_pose:
		sample["feet"] = _copy_post_ik_feet(runner)
	return sample


func _bind_post_ik_sampler(runner: ParkourController) -> void:
	_latest_post_ik_runner_id = runner.get_instance_id()
	_latest_post_ik_feet.clear()
	var callback := Callable(self, "_on_pose_modifier_processed").bind(runner)
	if not runner.pose_mod.modification_processed.is_connected(callback):
		runner.pose_mod.modification_processed.connect(callback)


func _on_pose_modifier_processed(runner: ParkourController) -> void:
	_latest_post_ik_feet = _capture_post_ik_feet(runner)
	_latest_post_ik_runner_id = runner.get_instance_id()


func _copy_post_ik_feet(runner: ParkourController) -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	if _latest_post_ik_runner_id != runner.get_instance_id():
		return copy
	for foot: Dictionary in _latest_post_ik_feet:
		copy.append(foot.duplicate(true))
	return copy


func _capture_post_ik_feet(runner: ParkourController) -> Array[Dictionary]:
	var pose := runner.pose_mod
	var feet: Array[Dictionary] = []
	var runner_inverse := runner.global_transform.affine_inverse()
	for side in 2:
		var planted := pose.is_ground_foot_planted(side)
		var weight := pose.get_ground_foot_contact_weight(side)
		var target := pose.get_ground_contact_target_world(side)
		var ground_sole := pose.get_ground_sole_world(side)
		var visible_sole: Vector3 = pose.call("get_visible_sole_world", side)
		var sole_basis: Basis = pose.call("get_visible_sole_basis_world", side)
		var support_normal: Vector3 = pose.call("get_ground_foot_contact_normal_world", side)
		var target_valid := weight > 0.001 or planted
		var sole_for_contact := ground_sole if target_valid else visible_sole
		feet.append({
			"planted": planted,
			"weight": weight,
			"target": target,
			"target_local": runner_inverse * target,
			"sole": sole_for_contact,
			"visible_sole": visible_sole,
			"visible_local": runner_inverse * visible_sole,
			"visible_up": sole_basis.y.normalized(),
			"support_normal": support_normal.normalized(),
			"target_valid": target_valid,
			"sole_error": ground_sole.distance_to(target) if target_valid else INF,
		})
	return feet


func _check_body_trace_matches(case_name: String, baseline: Dictionary, adaptive: Dictionary) -> void:
	var baseline_samples: Array = baseline.get("samples", [])
	var adaptive_samples: Array = adaptive.get("samples", [])
	if not _check(baseline_samples.size() > 0 and baseline_samples.size() == adaptive_samples.size(),
		"Baseline and Adaptive replay the same number of scheduled ticks for %s" % case_name):
		return
	var max_planar_error := 0.0
	var max_vertical_error := 0.0
	var max_planar_speed := 0.0
	var states_match := true
	var floor_match := true
	for index in baseline_samples.size():
		var baseline_sample: Dictionary = baseline_samples[index]
		var adaptive_sample: Dictionary = adaptive_samples[index]
		var baseline_position: Vector3 = baseline_sample["position"]
		var adaptive_position: Vector3 = adaptive_sample["position"]
		max_planar_error = maxf(max_planar_error, _planar_distance(baseline_position, adaptive_position))
		max_vertical_error = maxf(max_vertical_error, absf(baseline_position.y - adaptive_position.y))
		max_planar_speed = maxf(max_planar_speed, _planar_velocity(adaptive_sample["velocity"]))
		states_match = states_match and baseline_sample["state"] == adaptive_sample["state"]
		floor_match = floor_match and baseline_sample["on_floor"] == adaptive_sample["on_floor"]
	_check(max_planar_error <= MAX_BODY_PLANAR_TRACE_ERROR
		and max_vertical_error <= MAX_BODY_VERTICAL_TRACE_ERROR
		and states_match and floor_match,
		"Adaptive preserves Baseline capsule motion for %s (max path error %.4f m, vertical %.4f m, peak %.3f m/s)"
		% [case_name, max_planar_error, max_vertical_error, max_planar_speed])


func _check_grounded_no_hop(case_name: String, result: Dictionary) -> void:
	var start_position: Vector3 = result.get("start", Vector3.ZERO)
	var samples: Array = result.get("samples", [])
	var stayed_grounded := samples.size() > 0
	var max_vertical_excursion := 0.0
	var max_speed := 0.0
	for sample_value: Dictionary in samples:
		var position: Vector3 = sample_value["position"]
		max_vertical_excursion = maxf(max_vertical_excursion, absf(position.y - start_position.y))
		max_speed = maxf(max_speed, _planar_velocity(sample_value["velocity"]))
		stayed_grounded = stayed_grounded and bool(sample_value["on_floor"]) \
			and str(sample_value["state"]) == "Locomotion"
	_check(stayed_grounded and max_vertical_excursion <= MAX_BODY_VERTICAL_EXCURSION,
		"Adaptive %s stays in grounded locomotion without a hop (vertical excursion %.4f m)"
		% [case_name, max_vertical_excursion])
	if case_name == "tap continues into held run":
		_check(max_speed >= MIN_HELD_RUN_SPEED,
			"Holding the forward action after the tap reaches normal run speed (%.3f m/s)" % max_speed)
	else:
		_check(max_speed < MAX_TAP_SPEED,
			"The gentle tap schedule stays below normal run speed (%.3f m/s)" % max_speed)


func _check_settled_idle(case_name: String, result: Dictionary) -> void:
	var samples: Array = result.get("samples", [])
	if not _check(samples.size() >= IDLE_WINDOW_TICKS,
		"Adaptive %s includes a complete neutral settling window" % case_name):
		return
	var first_idle_sample := samples.size() - IDLE_WINDOW_TICKS
	var valid_streak := 0
	var best_streak := 0
	var max_sole_error := 0.0
	var max_sole_tilt := 0.0
	var max_target_step := 0.0
	var previous_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var previous_targets_valid: Array[bool] = [false, false]
	var final_feet: Array = []
	for index in range(first_idle_sample, samples.size()):
		var sample_value: Dictionary = samples[index]
		var feet: Array = sample_value.get("feet", [])
		var speed := Vector3(sample_value["velocity"]).length()
		var frame_valid := bool(sample_value["on_floor"]) \
			and str(sample_value["state"]) == "Locomotion" and speed <= 0.12 and feet.size() == 2
		for side in 2:
			if feet.size() != 2:
				frame_valid = false
				continue
			var foot: Dictionary = feet[side]
			var target: Vector3 = foot["target"]
			var sole: Vector3 = foot["sole"]
			var sole_up: Vector3 = foot["visible_up"]
			var support_normal: Vector3 = foot["support_normal"]
			if not bool(foot["target_valid"]):
				frame_valid = false
				continue
			var sole_error := sole.distance_to(target)
			var sole_tilt := rad_to_deg(acos(clampf(sole_up.dot(support_normal), -1.0, 1.0)))
			max_sole_error = maxf(max_sole_error, sole_error)
			max_sole_tilt = maxf(max_sole_tilt, sole_tilt)
			frame_valid = frame_valid and bool(foot["planted"]) and float(foot["weight"]) >= 0.85 \
				and bool(foot["target_valid"]) and sole_error <= MAX_SOLE_ERROR \
				and sole_tilt <= MAX_SOLE_TILT_DEGREES
			if previous_targets_valid[side]:
				var target_step := target.distance_to(previous_targets[side])
				max_target_step = maxf(max_target_step, target_step)
				if target_step > MAX_IDLE_TARGET_STEP:
					frame_valid = false
			previous_targets[side] = target
			previous_targets_valid[side] = bool(foot["target_valid"])
		final_feet = feet
		if frame_valid:
			valid_streak += 1
			best_streak = maxi(best_streak, valid_streak)
		else:
			valid_streak = 0
	var natural_stance := false
	var stance_width := 0.0
	var fore_aft_separation := 0.0
	if final_feet.size() == 2:
		var left: Dictionary = final_feet[0]
		var right: Dictionary = final_feet[1]
		var left_local: Vector3 = left["target_local"]
		var right_local: Vector3 = right["target_local"]
		stance_width = absf(right_local.x - left_local.x)
		fore_aft_separation = absf(right_local.z - left_local.z)
		natural_stance = left_local.x < right_local.x \
			and stance_width >= MIN_NEUTRAL_STANCE_WIDTH \
			and stance_width <= MAX_NEUTRAL_STANCE_WIDTH \
			and fore_aft_separation <= MAX_NEUTRAL_FORE_AFT_SEPARATION
	_check(best_streak >= REQUIRED_IDLE_STREAK,
		"Adaptive %s returns to a steady two-foot idle with level sole contact (%d/%d stable ticks, max error %.4f m, tilt %.2f°, target step %.4f m)"
		% [case_name, best_streak, IDLE_WINDOW_TICKS, max_sole_error, max_sole_tilt, max_target_step])
	_check(natural_stance,
		"Adaptive %s finishes with a neutral, uncrossed foot stance (width %.3f m, fore/aft %.3f m)"
		% [case_name, stance_width, fore_aft_separation])


func _check_short_transfer(case_name: String, result: Dictionary) -> void:
	var samples: Array = result.get("samples", [])
	var initial_feet: Array = result.get("initial_feet", [])
	var single_support_streak := 0
	var best_single_support_streak := 0
	var max_relative_sole_motion := 0.0
	var max_relative_target_motion := 0.0
	for index in mini(18, samples.size()):
		var sample_value: Dictionary = samples[index]
		var feet: Array = sample_value.get("feet", [])
		if feet.size() != 2:
			continue
		var supported_side := -1
		for side in 2:
			var foot: Dictionary = feet[side]
			if bool(foot["planted"]) and float(foot["weight"]) >= 0.85:
				var other: Dictionary = feet[1 - side]
				if not bool(other["planted"]) or float(other["weight"]) < 0.85:
					supported_side = side
					break
		if supported_side >= 0:
			single_support_streak += 1
			best_single_support_streak = maxi(best_single_support_streak, single_support_streak)
			if initial_feet.size() == 2:
				var moving_side := 1 - supported_side
				var moving_foot: Dictionary = feet[moving_side]
				var initial_foot: Dictionary = initial_feet[moving_side]
				max_relative_sole_motion = maxf(max_relative_sole_motion,
					(Vector3(moving_foot["visible_local"]) - Vector3(initial_foot["visible_local"])).length())
				if bool(moving_foot["target_valid"]) and bool(initial_foot["target_valid"]):
					max_relative_target_motion = maxf(max_relative_target_motion,
						(Vector3(moving_foot["target_local"]) - Vector3(initial_foot["target_local"])).length())
		else:
			single_support_streak = 0
	_check(best_single_support_streak >= REQUIRED_TRANSFER_TICKS,
		"Adaptive %s keeps one planted shoe supporting the brief opposite-foot transfer (%d ticks)"
		% [case_name, best_single_support_streak])
	_check(max_relative_sole_motion >= MIN_REPOSITION_DISTANCE
		or max_relative_target_motion >= MIN_REPOSITION_DISTANCE,
		"Adaptive %s visibly repositions a shoe relative to the body (sole %.3f m, target %.3f m)"
		% [case_name, max_relative_sole_motion, max_relative_target_motion])


func _check_repeated_tap_continues(results: Dictionary) -> void:
	var isolated: Dictionary = results.get("isolated forward tap", {})
	var repeated: Dictionary = results.get("rapid continuation taps", {})
	var isolated_travel := _result_planar_travel(isolated)
	var repeated_travel := _result_planar_travel(repeated)
	_check(repeated_travel >= isolated_travel + MIN_REPOSITION_DISTANCE,
		"The second gentle tap advances the step already underway (isolated %.3f m, repeated %.3f m)"
		% [isolated_travel, repeated_travel])


func _check_relaxed_tap_coast(result: Dictionary) -> void:
	var phases: Array = result.get("phases", [])
	var samples: Array = result.get("samples", [])
	if not _check(phases.size() == 6 and samples.size() > 0,
		"Repeated gentle-tap replay records all six scheduled press and coast phases"):
		return
	# Phase 3 is the 14-tick coast after tap two, where the previous capture
	# lost firm support around tick 36 and moved a planted target 19 cm at tick 38.
	var coast: Dictionary = phases[3]
	var coast_start := int(coast["start"])
	var coast_end := int(coast["end"])
	var unsupported_coast_ticks := 0
	var checked_coast_ticks := 0
	var max_planted_target_drift := 0.0
	var max_left_sole_displacement := 0.0
	var target_anchors: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var anchor_valid: Array[bool] = [false, false]
	var first_rest_feet: Array = samples[coast_start].get("feet", [])
	var left_first_rest_sole := Vector3.ZERO
	var can_measure_left_sole := first_rest_feet.size() == 2
	if can_measure_left_sole:
		left_first_rest_sole = Vector3(first_rest_feet[0]["visible_sole"])
	for sample_index in range(coast_start, coast_end):
		var sample_value: Dictionary = samples[sample_index]
		var feet: Array = sample_value.get("feet", [])
		if sample_index > coast_start and feet.size() == 2:
			# Side zero is the left shoe; this checks the visible post-IK sole even
			# when it leaves its target and is no longer marked planted.
			var left_sole: Vector3 = feet[0]["visible_sole"]
			max_left_sole_displacement = maxf(max_left_sole_displacement,
				left_sole.distance_to(left_first_rest_sole))
		var has_steady_support := false
		if feet.size() == 2:
			for side in 2:
				var foot: Dictionary = feet[side]
				var stable_contact := bool(foot["planted"]) and bool(foot["target_valid"]) \
					and float(foot["weight"]) >= 0.85 and float(foot["sole_error"]) <= MAX_SOLE_ERROR
				if stable_contact:
					has_steady_support = true
					var target: Vector3 = foot["target"]
					if anchor_valid[side]:
						max_planted_target_drift = maxf(max_planted_target_drift,
							target.distance_to(target_anchors[side]))
					else:
						target_anchors[side] = target
						anchor_valid[side] = true
				else:
					# A true swing/replant may choose a new contact. The regression
					# constrains drift only while the same foot remains planted.
					anchor_valid[side] = false
		if sample_index - coast_start >= COAST_SUPPORT_GRACE_TICKS:
			checked_coast_ticks += 1
			if not has_steady_support:
				unsupported_coast_ticks += 1
	_check(coast_end - coast_start == SECOND_TAP_COAST_TICKS
		and checked_coast_ticks == SECOND_TAP_COAST_TICKS - COAST_SUPPORT_GRACE_TICKS
		and unsupported_coast_ticks == 0,
		"The second-tap coast keeps a planted foot under Chibi (%d unsupported ticks of %d)"
		% [unsupported_coast_ticks, checked_coast_ticks])
	_check(max_planted_target_drift <= MAX_PLANTED_TARGET_DRIFT_AFTER_TAP,
		"The second-tap stop does not pull a continuously planted foot into a catch-up step (%.3f m drift)"
		% max_planted_target_drift)
	_check(can_measure_left_sole and max_left_sole_displacement <= MAX_LEFT_SOLE_DISPLACEMENT_AFTER_REST,
		"The left post-IK shoe stays within 6 cm of its first rest sample (%.3f m max displacement)"
		% max_left_sole_displacement)


func _result_planar_travel(result: Dictionary) -> float:
	var samples: Array = result.get("samples", [])
	if samples.is_empty():
		return 0.0
	var start: Vector3 = result.get("start", Vector3.ZERO)
	var last_sample: Dictionary = samples[samples.size() - 1]
	return _planar_distance(start, last_sample["position"])


func _print_case_summary(case_name: String, result: Dictionary) -> void:
	var samples: Array = result.get("samples", [])
	if samples.is_empty():
		return
	var start_position: Vector3 = result["start"]
	var final_sample: Dictionary = samples[samples.size() - 1]
	var max_speed := 0.0
	var max_tilt := 0.0
	for sample_value: Dictionary in samples:
		max_speed = maxf(max_speed, _planar_velocity(sample_value["velocity"]))
		for foot_value: Dictionary in sample_value.get("feet", []):
			var foot: Dictionary = foot_value
			if not bool(foot["target_valid"]):
				continue
			var up: Vector3 = foot["visible_up"]
			var normal: Vector3 = foot["support_normal"]
			max_tilt = maxf(max_tilt, rad_to_deg(acos(clampf(up.dot(normal), -1.0, 1.0))))
	print("[TAPS] %s end=%s travel=%.3f m peak=%.3f m/s max_sole_tilt=%.2f°" % [
		case_name,
		str(final_sample["position"]),
		_planar_distance(start_position, final_sample["position"]),
		max_speed,
		max_tilt,
	])


func _find_flat_checkpoint(course: Node3D) -> int:
	for index in int(course.call("get_checkpoint_count")):
		if StringName(course.call("get_checkpoint_id", index)) == FLAT_CHECKPOINT:
			return index
	return -1


func _to_action_names(actions: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	for action_value: Variant in actions:
		result.append(StringName(str(action_value)))
	return result


func _same_action_set(left: Array[StringName], right: Array[StringName]) -> bool:
	if left.size() != right.size():
		return false
	for action: StringName in left:
		if not right.has(action):
			return false
	return true


func _apply_actions(actions: Array[StringName]) -> void:
	for action: StringName in MOVEMENT_ACTIONS:
		Input.action_release(action)
	for action: StringName in actions:
		Input.action_press(action, 1.0)


func _clear_actions(runner: ParkourController) -> void:
	for action: StringName in MOVEMENT_ACTIONS:
		Input.action_release(action)
	runner.chibi_input.set_touch_move(Vector2.ZERO)


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame


func _planar_distance(left: Vector3, right: Vector3) -> float:
	return Vector2(left.x - right.x, left.z - right.z).length()


func _planar_velocity(velocity: Vector3) -> float:
	return Vector2(velocity.x, velocity.z).length()


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if condition:
		print("[PASS] ", description)
		return true
	_failures += 1
	printerr("[FAIL] ", description)
	return false


func _finish() -> void:
	print("=== NATURE ADAPTIVE GENTLE TAPS: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
