extends SceneTree

## Regression for independent Adaptive foot contacts on the Gym Grade30 ramp.

const LAB_HELPERS := preload("res://tests/movement_lab_test_helpers.gd")
const GRADE_START := "Grade30DualPlant"
const SIDE_ON_YAW := -PI * 0.5
const REQUIRED_STABLE_TICKS := 20
const MIN_FOOT_HEIGHT_DELTA := 0.05
const MIN_FOOT_SEPARATION := 0.08
const MAX_TARGET_STEP := 0.004
const MAX_SOLE_ERROR := 0.025

var _checks := 0
var _failures := 0
var _gym: Node3D
var _lab: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gym = await _open_gym(true)
	if _gym == null:
		_finish()
		return
	_lab = LAB_HELPERS.lab(_gym)
	if not _check(_lab != null, "Rooftop Gym includes the shared Movement Lab"):
		_finish()
		return
	var adaptive_runner := LAB_HELPERS.runner(_gym)
	var grade_start := LAB_HELPERS.route_start(_lab, GRADE_START)
	if not _check(grade_start != null, "Movement Lab provides a stable Grade30 observation start"):
		_finish()
		return
	_place_side_on_ramp(adaptive_runner, grade_start.global_position)
	await _ticks(36)

	_check(adaptive_runner.adaptive_grounded_movement
		and adaptive_runner.anim_ctrl.is_adaptive_traversal_enabled()
		and adaptive_runner.current_state == "Locomotion"
		and adaptive_runner.is_on_floor(),
		"Adaptive runner settles on the Gym Grade30 fixture")
	_check(not adaptive_runner.chibi_input.is_adaptive_facing_active()
		and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		and adaptive_runner.chibi_input.move_vec == Vector2.ZERO
		and absf(angle_difference(adaptive_runner.global_rotation.y, SIDE_ON_YAW)) < 0.03,
		"The side-on Grade30 observation has no movement or RMB facing input")

	var result := await _sample_dual_plant(adaptive_runner, 120)
	_check(int(result.get("best_streak", 0)) >= REQUIRED_STABLE_TICKS,
		"Both feet stay planted at fixed targets for %d consecutive settled ticks (observed %d)"
		% [REQUIRED_STABLE_TICKS, int(result.get("best_streak", 0))])
	_check(float(result.get("height_delta", 0.0)) >= MIN_FOOT_HEIGHT_DELTA
		and float(result.get("horizontal_separation", 0.0)) >= MIN_FOOT_SEPARATION,
		"The independently held targets occupy distinct world heights and positions (vertical separation %.3f m, horizontal separation %.3f m)"
		% [float(result.get("height_delta", 0.0)), float(result.get("horizontal_separation", 0.0))])
	_check(float(result.get("target_jitter", INF)) <= MAX_TARGET_STEP
		and float(result.get("sole_error", INF)) <= MAX_SOLE_ERROR,
		"Both accepted contacts reject swing feet and keep targets fixed (target step %.4f m, sole error %.4f m)"
		% [float(result.get("target_jitter", INF)), float(result.get("sole_error", INF))])
	print("[GRADE30] dual_streak=%d height_delta=%.3f m horizontal=%.3f m target_step=%.4f m sole_error=%.4f m" % [
		int(result.get("best_streak", 0)),
		float(result.get("height_delta", 0.0)),
		float(result.get("horizontal_separation", 0.0)),
		float(result.get("target_jitter", INF)),
		float(result.get("sole_error", INF)),
	])

	await _test_release_on_movement(adaptive_runner)
	_gym.queue_free()
	await process_frame
	await process_frame

	var baseline_gym := await _open_gym(false)
	if baseline_gym != null:
		var baseline_runner := LAB_HELPERS.runner(baseline_gym)
		var baseline_lab := LAB_HELPERS.lab(baseline_gym)
		var baseline_start := LAB_HELPERS.route_start(baseline_lab, GRADE_START)
		if baseline_start == null:
			_check(false, "Movement Lab exposes the matched Grade30 start for Baseline")
			baseline_gym.queue_free()
			_finish()
			return
		_place_side_on_ramp(baseline_runner, baseline_start.global_position)
		await _ticks(36)
		var baseline_contacts := 0
		for _frame in 12:
			await physics_frame
			await process_frame
			for side in 2:
				if baseline_runner.pose_mod.is_ground_foot_planted(side):
					baseline_contacts += 1
		_check(not baseline_runner.adaptive_grounded_movement
			and not baseline_runner.anim_ctrl.is_adaptive_traversal_enabled()
			and baseline_contacts == 0,
			"The same Grade30 setup keeps Baseline outside Adaptive dual planting")
		baseline_gym.queue_free()
		await process_frame
		await process_frame
	_finish()
	return



func _open_gym(use_adaptive: bool) -> Node3D:
	var gym := await LAB_HELPERS.open_gym(self)
	if not _check(gym != null, "Rooftop Gym loads for the matched Grade30 profile run"):
		return null
	var runner := LAB_HELPERS.runner(gym)
	if not _check(runner != null, "Rooftop Gym contains its shared production runner"):
		gym.queue_free()
		return null
	LAB_HELPERS.set_profile(runner, use_adaptive)
	return gym


func _place_side_on_ramp(runner: ParkourController, ramp_start: Vector3) -> void:
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	for action: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back", &"sprint"]:
		Input.action_release(action)
	runner.flow_level = 0.0
	runner.velocity = Vector3.ZERO
	runner.reset_for_respawn(ramp_start)
	runner.global_rotation.y = SIDE_ON_YAW
	runner.camera_ctrl.yaw = 0.0
	runner.camera_ctrl.reset_after_teleport(true)


func _sample_dual_plant(runner: ParkourController, max_ticks: int) -> Dictionary:
	var best_streak := 0
	var current_streak := 0
	var previous_left_target := Vector3.ZERO
	var previous_right_target := Vector3.ZERO
	var have_previous_pair := false
	var current_max_target_step := 0.0
	var current_max_sole_error := 0.0
	var current_min_height_delta := INF
	var current_min_horizontal_separation := INF
	var best_target_step := INF
	var best_sole_error := INF
	var best_height_delta := 0.0
	var best_horizontal_separation := 0.0
	var process_frame_id := -1
	for _tick in max_ticks:
		await physics_frame
		await process_frame
		var new_process_frame_id := Engine.get_process_frames()
		if new_process_frame_id == process_frame_id:
			continue
		process_frame_id = new_process_frame_id
		var left_planted := runner.pose_mod.is_ground_foot_planted(0)
		var right_planted := runner.pose_mod.is_ground_foot_planted(1)
		var no_input := runner.chibi_input.move_vec == Vector2.ZERO \
			and not runner.chibi_input.is_adaptive_facing_active() \
			and runner.get_real_velocity().length() < 0.05
		if not (left_planted and right_planted and no_input
			and runner.current_state == "Locomotion" and runner.is_on_floor()):
			current_streak = 0
			have_previous_pair = false
			continue

		var left_target := runner.pose_mod.get_ground_contact_target_world(0)
		var right_target := runner.pose_mod.get_ground_contact_target_world(1)
		var left_sole := runner.pose_mod.get_ground_sole_world(0)
		var right_sole := runner.pose_mod.get_ground_sole_world(1)
		var height_delta := absf(left_target.y - right_target.y)
		var horizontal_separation := Vector2(
			left_target.x - right_target.x,
			left_target.z - right_target.z
		).length()
		if height_delta < MIN_FOOT_HEIGHT_DELTA or horizontal_separation < MIN_FOOT_SEPARATION:
			current_streak = 0
			have_previous_pair = false
			continue

		var sole_error := maxf(left_sole.distance_to(left_target), right_sole.distance_to(right_target))
		if sole_error > MAX_SOLE_ERROR:
			current_streak = 0
			have_previous_pair = false
			continue

		var target_step := 0.0
		if have_previous_pair:
			target_step = maxf(
				left_target.distance_to(previous_left_target),
				right_target.distance_to(previous_right_target)
			)
		if have_previous_pair and target_step <= MAX_TARGET_STEP:
			current_streak += 1
			current_max_target_step = maxf(current_max_target_step, target_step)
			current_max_sole_error = maxf(current_max_sole_error, sole_error)
			current_min_height_delta = minf(current_min_height_delta, height_delta)
			current_min_horizontal_separation = minf(
				current_min_horizontal_separation, horizontal_separation
			)
		else:
			current_streak = 1
			current_max_target_step = 0.0
			current_max_sole_error = sole_error
			current_min_height_delta = height_delta
			current_min_horizontal_separation = horizontal_separation
		previous_left_target = left_target
		previous_right_target = right_target
		have_previous_pair = true
		if current_streak > best_streak:
			best_streak = current_streak
			best_target_step = current_max_target_step
			best_sole_error = current_max_sole_error
			best_height_delta = current_min_height_delta
			best_horizontal_separation = current_min_horizontal_separation
	return {
		"best_streak": best_streak,
		"target_jitter": best_target_step,
		"sole_error": best_sole_error,
		"height_delta": best_height_delta,
		"horizontal_separation": best_horizontal_separation,
	}


func _test_release_on_movement(runner: ParkourController) -> void:
	var start_position := runner.global_position
	runner.chibi_input.set_touch_move(Vector2(0.0, -1.0))
	var saw_grounded_release := false
	for _tick in 22:
		await physics_frame
		await process_frame
		if runner.is_on_floor() and runner.current_state == "Locomotion" \
			and (not runner.pose_mod.is_ground_foot_planted(0) \
			or not runner.pose_mod.is_ground_foot_planted(1)):
			saw_grounded_release = true
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	_check(runner.global_position.distance_to(start_position) > 0.10
		and saw_grounded_release
		and not runner.chibi_input.is_adaptive_facing_active(),
		"Intentional grounded movement travels and releases at least one idle planted foot")


func _ticks(count: int) -> void:
	for _frame in count:
		await physics_frame
		await process_frame


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: " + message)
		return true
	_failures += 1
	printerr("FAIL: " + message)
	return false


func _finish() -> void:
	if is_instance_valid(_gym):
		_gym.queue_free()
		await process_frame
		await process_frame
	print("=== ROOFTOP GRADE30 DUAL PLANT: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
