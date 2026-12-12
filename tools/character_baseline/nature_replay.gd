extends SceneTree

## Repeatable Nature Course baseline capture through the normal title and Atlas.
##
## Adaptive: godot --headless --path . --script res://tools/character_baseline/nature_replay.gd
## Baseline: godot --headless --path . --script res://tools/character_baseline/nature_replay.gd -- --nature-baseline
## Add --output=/absolute/path/to/trace.json to select the trace destination.

const TITLE_SCENE := "res://ui/menu/main_menu.tscn"
const COURSE_SCENE := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const WALL_MOTION := preload("res://features/runner/climbing/wall_climb_motion.gd")
const CONTACT_WEIGHT := 0.85
const CONTACT_LIMIT_M := 0.03
const VIEWPORT_SIZE := Vector2i(1280, 720)

var _course: Node3D
var _runner: ParkourController
var _skeleton: Skeleton3D
var _profile := "adaptive"
var _output_path := ""
var _physics_tick := 0
var _active_case: Dictionary = {}
var _expected_support: Node3D
var _expected_limbs := 0
var _tracking := false
var _strict := false
var _mantle_seen := false
var _render_frame := 0
var _cases: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	Engine.max_fps = 60
	root.size = VIEWPORT_SIZE
	var args := OS.get_cmdline_user_args()
	_profile = "baseline" if args.has("--nature-baseline") else "adaptive"
	_strict = args.has("--strict")
	for arg: String in args:
		if arg.begins_with("--output="):
			_output_path = arg.trim_prefix("--output=")
	if _output_path.is_empty():
		_output_path = OS.get_user_data_dir().path_join("nature_replay_%s.json" % _profile)

	var startup := str(ProjectSettings.get_setting("application/run/main_scene"))
	if startup.is_empty() or change_scene_to_file(startup) != OK:
		printerr("Could not open project startup scene: %s" % startup)
		quit(1)
		return
	if not await _wait_for_scene(TITLE_SCENE):
		quit(1)
		return
	await _ticks(25)
	var title := current_scene as Node
	var play := title.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as Control
	if play == null:
		printerr("Startup reached Title without its Play button")
		quit(1)
		return
	_click(play)
	await _ticks(46)
	var atlas := title.get_node_or_null("AtlasPreview") as Control
	if atlas == null:
		printerr("Title Play did not open the Atlas")
		quit(1)
		return
	var pin := atlas.get_node_or_null("DesignCanvas/MapViewport/WorldMap/NatureObstacleCoursePin") as Control
	var launch := atlas.get_node_or_null("DesignCanvas/Postcard/LaunchButton") as Control
	if pin == null or launch == null:
		printerr("Nature pin or postcard Play is missing from Atlas")
		quit(1)
		return
	_click(pin)
	await _ticks(30)
	if StringName(atlas.get("selected_destination_id")) != &"nature_obstacle_course":
		printerr("Atlas did not select Nature Obstacle Course")
		quit(1)
		return
	_click(launch)
	if not await _wait_for_scene(COURSE_SCENE):
		quit(1)
		return
	_course = current_scene as Node3D
	_runner = _course.get_node_or_null("Runner") as ParkourController
	if _runner == null:
		printerr("Launched Nature Course has no production Runner")
		quit(1)
		return
	await _ticks(15)
	_skeleton = _runner.pose_mod.get_skeleton()
	if _skeleton == null:
		printerr("Production runner skeleton is unavailable")
		quit(1)
		return
	_skeleton.skeleton_updated.connect(_capture_post_pose)
	_runner.chibi_input.mouse_sensitivity = 0.0
	var actual_profile := str(_course.call("get_active_movement_profile"))
	if actual_profile != _profile:
		printerr("Requested %s but Atlas launched %s" % [_profile, actual_profile])
		quit(1)
		return

	await _run_ramp_stance()
	await _run_root_stride()
	await _run_rock_stride()
	await _run_moving_platform_stride()
	await _run_fixed_platform_stride()
	await _run_ruin_landing("RuinWallPier", 8.6)
	await _run_ruin_landing("RuinWallBrokenLintel", 9.35)
	_tracking = false
	_release_inputs()
	_skeleton.skeleton_updated.disconnect(_capture_post_pose)
	var wrote_trace := _write_trace(actual_profile)
	var failed_cases := _failed_case_count()
	_course.queue_free()
	await _ticks(2)
	quit(1 if not wrote_trace or (_strict and failed_cases > 0) else 0)


func _run_ramp_stance() -> void:
	var support := _course.get_node("FixtureRoutes/GradeLanes/Grade30") as Node3D
	_reset_runner(Vector3(-1.5, 0.78, 7.0), -PI * 0.5)
	await _ticks(24)
	_begin_case("grade30_settled_stance", support, 2, {
		"start": _vector(_runner.global_position),
		"yaw_rad": _runner.global_rotation.y,
		"setup_ticks": 24,
		"purpose": "Repeated settled two-foot windows on the 30 degree cross-slope",
		"expectation_mode": "scheduled",
	})
	await _phase([], 72, 2, 1.0, 30)
	_right_mouse(true)
	await _phase([], 72, 2, 1.0, 36)
	_right_mouse(false)
	await _phase([], 28, 2, 1.0, 12)
	_end_case()


func _run_root_stride() -> void:
	var support := _course.get_node("FixtureRoutes/IrregularRootCrossings") as Node3D
	_reset_runner(Vector3(-0.68, 0.54, -22.45), -PI * 0.5)
	await _ticks(24)
	_begin_case("low_root_stride", support, 2, {
		"start": _vector(_runner.global_position),
		"yaw_rad": _runner.global_rotation.y,
		"setup_ticks": 24,
		"purpose": "Settled stance and short stride on the fitted root route",
		"expectation_mode": "floor_support",
	})
	await _phase([], 52, 2)
	await _phase(["move_forward"], 32, 1)
	await _phase([], 20, 2)
	_end_case()


func _run_rock_stride() -> void:
	var support := _course.get_node("FittedWoodlandProps/CreekBankBoulder") as Node3D
	_reset_runner(Vector3(-9.15, 0.85, -11.12), -PI * 0.5)
	await _ticks(24)
	_begin_case("boulder_raised_moss_stride", support, 2, {
		"start": _vector(_runner.global_position),
		"yaw_rad": _runner.global_rotation.y,
		"setup_ticks": 24,
		"purpose": "Settled stance and short stride over the raised moss collision",
		"expectation_mode": "floor_support",
	})
	await _phase([], 52, 2)
	await _phase(["move_forward"], 24, 1, 0.63)
	await _phase([], 20, 2)
	_end_case()


func _run_moving_platform_stride() -> void:
	var checkpoint := _checkpoint_index(&"wind_and_motion")
	var support := _course.get_node("FixtureRoutes/Moving/MovingPlatform") as Node3D
	_runner.wind_field = null
	if checkpoint < 0 or not bool(_course.call("restart_from_checkpoint", checkpoint)):
		printerr("Could not restore Wind and Motion checkpoint")
		return
	await _ticks(4)
	_begin_case("translating_platform_stride_and_coast", support, 1, {
		"start": _vector(_runner.global_position),
		"fixture_phase_seconds": support.call("fixture_phase_seconds"),
		"setup_ticks": 4,
		"purpose": "One loaded sole is expected while translating and coasting on the moving support",
		"expectation_mode": "floor_support",
	})
	await _phase(["move_left"], 24, 1, 0.35)
	await _phase([], 18, 1)
	_end_case()


func _run_fixed_platform_stride() -> void:
	var support := _course.get_node("FixtureRoutes/Moving/FixedPlatform") as Node3D
	_reset_runner(support.global_position + Vector3.UP * 0.1, 0.0)
	await _ticks(4)
	_begin_case("fixed_platform_matched_stride", support, 1, {
		"start": _vector(_runner.global_position),
		"setup_ticks": 4,
		"purpose": "Matched fixed platform control for the translating-support route",
		"expectation_mode": "floor_support",
	})
	await _phase(["move_left"], 24, 1, 0.35)
	await _phase([], 18, 1)
	_end_case()


func _run_ruin_landing(fixture: String, x: float) -> void:
	var support := _course.get_node("FixtureRoutes/" + fixture) as Node3D
	_mantle_seen = false
	var start := Vector3(x, 0.1, -24.3)
	_runner.reset_for_respawn(start)
	_runner.rotation.y = 0.0
	_runner.camera_ctrl.yaw = 0.0
	_runner.camera_ctrl.reset_after_teleport(true)
	_begin_case("%s_mantle_landing" % fixture.to_snake_case(), support, 0, {
		"start": _vector(start),
		"setup_ticks": 2,
		"approach": "Up + fresh Jump 2 ticks; hold up to 30 ticks for wall HOLD; neutral 10 ticks",
		"mantle_input": "Up + fresh Jump 2 ticks",
		"fixture": fixture,
		"expectation_mode": "scheduled",
		"expect_landing_contact_once_locomotion": true,
		"landing_ticks_after_mantle": 45,
		"known_follow_up": "#136 real ruin mantle handoff probe",
	})

	await _advance_case_ticks(2)
	_runner.chibi_input.set_touch_move(Vector2.UP)
	_runner.chibi_input.set_touch_jump(true)
	await _advance_case_ticks(2)
	_runner.chibi_input.set_touch_jump(false)
	var wall_hold := false
	for _tick in 30:
		await _advance_case_ticks(1)
		if _runner.is_wall_climbing() and _runner._wall_climb.phase == WALL_MOTION.Phase.HOLD:
			wall_hold = true
			break
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	await _advance_case_ticks(10)
	_active_case["wall_hold_reached"] = wall_hold
	_active_case["wall_hold_state"] = _runner.current_state
	_active_case["wall_hold_phase"] = WALL_MOTION.Phase.keys()[_runner._wall_climb.phase]
	_active_case["wall_hold_clip"] = str(_runner.anim_ctrl.current_state)

	var mantle_started := false
	var mantle_state := ""
	var mantle_clip := ""
	var mantle_player_clip := ""
	var mantle_rise := 0.0
	if wall_hold:
		_runner.chibi_input.set_touch_move(Vector2.UP)
		_runner.chibi_input.set_touch_jump(true)
		await _advance_case_ticks(2)
		_runner.chibi_input.set_touch_jump(false)
		_runner.chibi_input.set_touch_move(Vector2.ZERO)
		mantle_state = _runner.current_state
		mantle_clip = str(_runner.anim_ctrl.current_state)
		mantle_player_clip = String(_runner.anim_ctrl.anim_player.current_animation) \
			if _runner.anim_ctrl.anim_player != null else ""
		mantle_rise = _runner._mantle_end.y - _runner._mantle_start.y
		mantle_started = mantle_state == "MantleUp"
		_active_case["mantle_start"] = _vector(_runner._mantle_start)
		_active_case["mantle_end"] = _vector(_runner._mantle_end)
		_active_case["mantle_rise_m"] = mantle_rise
		_active_case["mantle_state_after_input"] = mantle_state
		_active_case["mantle_clip_after_input"] = mantle_clip
		_active_case["animation_player_clip_after_input"] = mantle_player_clip
		_active_case["events"].append({
			"event": "mantle_input_result",
			"tick": _active_case["ticks"],
			"state": mantle_state,
			"animation_state": mantle_clip,
			"animation_player_clip": mantle_player_clip,
			"rise_m": mantle_rise,
		})

	var mantle_left_state := false
	if mantle_started:
		for _tick in 100:
			await _advance_case_ticks(1)
			if _runner.current_state != "MantleUp":
				mantle_left_state = true
				break
	_active_case["wall_hold_reached"] = wall_hold
	_active_case["mantle_started"] = mantle_started
	_active_case["mantle_left_state_within_100_ticks"] = mantle_left_state
	_active_case["mantle_rise_m"] = mantle_rise
	_active_case["mantle_state"] = mantle_state
	_active_case["mantle_clip"] = mantle_clip
	_active_case["animation_player_clip"] = mantle_player_clip
	await _advance_case_ticks(45)
	_active_case["landing_ticks"] = 45
	_active_case["landing_state"] = _runner.current_state
	_active_case["landing_clip"] = str(_runner.anim_ctrl.current_state)
	_active_case["landing_animation_player_clip"] = String(_runner.anim_ctrl.anim_player.current_animation) \
		if _runner.anim_ctrl.anim_player != null else ""
	_active_case["landed_on_floor"] = _runner.current_state == "Locomotion" and _runner.is_on_floor()
	_active_case["landing_position"] = _vector(_runner.global_position)
	_release_inputs()
	_end_case()


func _begin_case(case_name: String, support: Node3D, expected_per_frame: int, details: Dictionary) -> void:
	details["camera_yaw"] = _runner.camera_ctrl.yaw
	details["camera_pitch"] = _runner.camera_ctrl.pitch
	details["runner_rotation"] = _vector(_runner.global_rotation)
	_active_case = {
		"name": case_name,
		"support_path": str(_course.get_path_to(support)),
		"expected_contacts_per_frame": expected_per_frame,
		"details": details,
		"events": [],
		"phases": [],
		"pose_frames": [],
		"expected_contact_opportunities": 0,
		"scheduled_contact_opportunities": 0,
		"loaded_final_pose_contacts": 0,
		"contact_misses": 0,
		"over_tolerance_contacts": 0,
		"wrong_support_contacts": 0,
		"wrong_support_names": {},
		"candidate_loaded_contacts": 0,
		"full_weight_landing_samples": 0,
		"max_landing_anchor_error_m": 0.0,
		"landing_anchor_misses": 0,
		"candidate_not_planted_contacts": 0,
		"release_frame_contacts": 0,
		"max_final_pose_error_m": null,
		"ticks": 0,
	}
	_expected_support = support
	_expected_limbs = expected_per_frame
	_tracking = true


func _phase(actions: Array, ticks: int, expected_per_frame: int, strength: float = 1.0,
		expect_after_ticks: int = 0) -> void:
	var case_phase := {
		"actions": actions.duplicate(),
		"ticks": ticks,
		"expected_contacts_per_frame": expected_per_frame,
		"expect_after_ticks": expect_after_ticks,
		"strength": strength,
		"start_tick": int(_active_case["ticks"]),
	}
	_set_actions(actions, strength)
	for index in ticks:
		await physics_frame
		_physics_tick += 1
		_active_case["ticks"] = int(_active_case["ticks"]) + 1
		var expected := expected_per_frame if index >= expect_after_ticks else 0
		var details: Dictionary = _active_case.get("details", {})
		if str(details.get("expectation_mode", "")) == "floor_support":
			expected = 1 if _floor_is_on_expected_support() else 0
		_expected_limbs = expected
		_active_case["scheduled_contact_opportunities"] = int(_active_case.get("scheduled_contact_opportunities", 0)) + expected
		await process_frame
	case_phase["end_tick"] = int(_active_case["ticks"])
	_active_case["phases"].append(case_phase)
	_set_actions([], 1.0)


func _end_case() -> void:
	_tracking = false
	var frames: Array = _active_case["pose_frames"]
	if not frames.is_empty():
		_active_case["end"] = frames.back().get("position", [])
		_active_case["state_sequence"] = _unique_states(frames)
		_active_case["sampled_final_pose_frames"] = frames.size()
	else:
		_active_case["end"] = _vector(_runner.global_position)
		_active_case["state_sequence"] = [str(_runner.current_state)]
		_active_case["sampled_final_pose_frames"] = 0
	_active_case["nonzero_loaded_samples"] = int(_active_case["loaded_final_pose_contacts"]) > 0
	_active_case["contact_tolerance_m"] = CONTACT_LIMIT_M
	var expected_total := int(_active_case["expected_contact_opportunities"])
	var loaded_total := int(_active_case["loaded_final_pose_contacts"])
	var misses := int(_active_case["contact_misses"])
	var over := int(_active_case["over_tolerance_contacts"])
	_active_case["miss_count_status"] = "measured" if _profile == "adaptive" else "unavailable_without_adaptive_contact_telemetry"
	_active_case["unmeasured_expected_contact_opportunities"] = expected_total if _profile == "baseline" else 0
	if _profile == "baseline":
		_active_case["contact_misses"] = 0
	_active_case["sample_status"] = "telemetry_unavailable" if _profile == "baseline" \
		else "observed_only" if expected_total == 0 \
		else "pass" if loaded_total > 0 and misses == 0 and over == 0 \
		else "insufficient_samples" if loaded_total == 0 \
		else "misses" if misses > 0 else "over_tolerance"
	if _active_case["full_weight_landing_samples"] == 0:
		_active_case["max_landing_anchor_error_m"] = null
	if _profile == "adaptive":
		if _active_case["landing_anchor_misses"] > 0:
			_active_case["sample_status"] = "landing_anchor_over_tolerance"
		if frames.size() != _active_case["ticks"] or expected_total == 0:
			_active_case["sample_status"] = "insufficient_samples"
	_cases.append(_active_case)
	print("NATURE REPLAY %s/%s status=%s expected=%d loaded=%d misses=%d wrong_support=%d >3cm=%d max=%s" % [
		_profile, _active_case["name"],
		_active_case["sample_status"],
		int(_active_case["expected_contact_opportunities"]),
		int(_active_case["loaded_final_pose_contacts"]),
		int(_active_case["contact_misses"]),
		int(_active_case["wrong_support_contacts"]),
		int(_active_case["over_tolerance_contacts"]),
		str(_active_case["max_final_pose_error_m"]),
	])
	_active_case = {}
	_expected_support = null
	_expected_limbs = 0


func _capture_post_pose() -> void:
	if not _tracking or _active_case.is_empty() or not is_instance_valid(_runner):
		return
	var pose: ChibiPoseModifier = _runner.pose_mod
	var landing_case := bool(_active_case["details"].get("expect_landing_contact_once_locomotion", false))
	var landing_window := landing_case and _mantle_seen and _runner.current_state == "Locomotion" and _runner.is_on_floor()
	var limbs: Array[Dictionary] = []
	var loaded_count := 0
	var wrong_support_count := 0
	for side in 2:
		var foot: Object = pose._ground_feet[side]
		var actual: Vector3 = pose.get_visible_sole_world(side)
		var accepted_support := foot.get("support") as Node3D
		var on_expected_support := is_instance_valid(accepted_support) and _is_expected_support(accepted_support)
		var weight := float(foot.get("weight")) if foot.get("anchored") else 0.0
		var anchored := bool(foot.get("anchored"))
		var planted := bool(foot.get("planted"))
		var releasing := bool(foot.get("releasing"))
		var candidate := anchored and weight >= CONTACT_WEIGHT and is_instance_valid(accepted_support)
		var release_frame := releasing and weight >= CONTACT_WEIGHT
		# Keep both candidate anchors and the first full-weight release frame in
		# the trace. Intended-load selection does not inspect measured error.
		var loaded := _runner.adaptive_grounded_movement and candidate and (planted or release_frame) and on_expected_support and (not landing_case or landing_window)
		var item := {
			"side": "left" if side == 0 else "right",
			"on_expected_support": on_expected_support,
			"loaded": loaded,
			"support": str(accepted_support.get_path()) if is_instance_valid(accepted_support) else "",
			"weight": weight,
			"anchored": anchored,
			"planted": planted,
			"releasing": releasing,
			"release_frame": release_frame,
			"candidate_anchor": candidate,
			"visible_sole_world": _vector(actual),
		}
		if candidate:
			_active_case["candidate_loaded_contacts"] = int(_active_case.get("candidate_loaded_contacts", 0)) + 1
			if not planted and not release_frame:
				_active_case["candidate_not_planted_contacts"] = int(_active_case["candidate_not_planted_contacts"]) + 1
			if release_frame:
				_active_case["release_frame_contacts"] = int(_active_case["release_frame_contacts"]) + 1
			if not on_expected_support and (not landing_case or landing_window):
				wrong_support_count += 1
				_active_case["wrong_support_contacts"] = int(_active_case["wrong_support_contacts"]) + 1
				var wrong_names: Dictionary = _active_case["wrong_support_names"]
				var support_name := str(accepted_support.get_path())
				wrong_names[support_name] = int(wrong_names.get(support_name, 0)) + 1
				item["wrong_support"] = true
			var candidate_target: Vector3 = pose.get_ground_contact_target_world(side)
			var candidate_error_m := candidate_target.distance_to(actual)
			var actual_support_inverse := accepted_support.get_global_transform_interpolated().affine_inverse()
			item["candidate_target_world"] = _vector(candidate_target)
			item["candidate_target_support_local"] = _vector(actual_support_inverse * candidate_target)
			item["candidate_sole_support_local"] = _vector(actual_support_inverse * actual)
			item["candidate_error_m"] = candidate_error_m
			if landing_window and weight >= 0.999:
				_active_case["full_weight_landing_samples"] += 1
				_active_case["max_landing_anchor_error_m"] = maxf(_active_case["max_landing_anchor_error_m"], candidate_error_m)
				if candidate_error_m > CONTACT_LIMIT_M:
					_active_case["landing_anchor_misses"] += 1
		if loaded:
			var final_target: Vector3 = pose.get_ground_contact_target_world(side)
			var error_m := final_target.distance_to(actual)
			item["target_world"] = _vector(final_target)
			item["final_pose_error_m"] = error_m
			item["over_3cm"] = error_m > CONTACT_LIMIT_M
			loaded_count += 1
			_active_case["loaded_final_pose_contacts"] = int(_active_case["loaded_final_pose_contacts"]) + 1
			_active_case["over_tolerance_contacts"] = int(_active_case["over_tolerance_contacts"]) + int(error_m > CONTACT_LIMIT_M)
			var worst: Variant = _active_case["max_final_pose_error_m"]
			if worst == null or error_m > float(worst):
				_active_case["max_final_pose_error_m"] = error_m
		limbs.append(item)
	var expected := (1 if landing_window else 0) if landing_case else _expected_limbs
	if _runner.current_state == "MantleUp":
		_mantle_seen = true
	_active_case["expected_contact_opportunities"] = int(_active_case["expected_contact_opportunities"]) + expected
	if _profile == "adaptive":
		_active_case["contact_misses"] = int(_active_case["contact_misses"]) + maxi(0, expected - loaded_count)
	_active_case["pose_frames"].append({
		"render_frame": _render_frame,
		"tick": _physics_tick,
		"position": _vector(_runner.global_position),
		"velocity": _vector(_runner.get_real_velocity()),
		"state": str(_runner.current_state),
		"animation": str(_runner.anim_ctrl.current_state),
		"on_floor": _runner.is_on_floor(),
		"expected_contacts": expected,
		"loaded_contacts": loaded_count,
		"wrong_support_contacts": wrong_support_count,
		"misses": maxi(0, expected - loaded_count) if _profile == "adaptive" else 0,
		"unmeasured_expected_contacts": expected if _profile == "baseline" else 0,
		"limbs": limbs,
	})
	_render_frame += 1


func _is_expected_support(support: Node3D) -> bool:
	return support == _expected_support or _expected_support.is_ancestor_of(support)


func _floor_is_on_expected_support() -> bool:
	if not _runner.is_on_floor():
		return false
	for collision_index in _runner.get_slide_collision_count():
		var collision := _runner.get_slide_collision(collision_index)
		var collider := collision.get_collider() as Node3D
		if collision.get_normal().dot(Vector3.UP) > 0.65 and is_instance_valid(collider) \
			and _is_expected_support(collider):
			return true
	return false


func _run_trace_header() -> Dictionary:
	return {
		"schema": "chibi.nature_movement_baseline_replay.v1",
		"baseline_revision": "cda4c6c0286a6068181b6d2441a07abe8dbae69f",
		"profile": _profile,
		"entry_flow": ["Title", "Play", "Roaming Atlas", "Nature Obstacle Course", "Play"],
		"engine": Engine.get_version_info(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"viewport": [VIEWPORT_SIZE.x, VIEWPORT_SIZE.y],
		"physics_hz": Engine.physics_ticks_per_second,
		"contact_rule": {
			"loaded": "Adaptive only: accepted anchor on the intended support, weight >= 0.85, and planted or first full-weight release",
			"final_pose": "visible sole after Skeleton3D.skeleton_updated",
			"support_frame": "support get_global_transform_interpolated() for local coordinates",
			"tolerance_m": CONTACT_LIMIT_M,
			"miss_count": "expected contact opportunities minus accepted loaded contacts, floored at zero per frame",
			"error_filter": false,
		},
		"ground_contact_telemetry_available": _runner.adaptive_grounded_movement,
		"ground_contact_telemetry_note": "Baseline exposes final sole positions but no Adaptive accepted-anchor telemetry; Baseline contact status is unavailable, not a pass.",
		"cases": _cases,
	}


func _write_trace(actual_profile: String) -> bool:
	var trace := _run_trace_header()
	trace["launched_profile"] = actual_profile
	trace["physics_ticks_elapsed"] = _physics_tick
	trace["strict_mode"] = _strict
	trace["failed_case_count"] = _failed_case_count()
	trace["status"] = "pass" if _failed_case_count() == 0 else "recorded_with_missing_or_out_of_tolerance_contacts"
	var file := FileAccess.open(_output_path, FileAccess.WRITE)
	if file == null:
		printerr("Could not write trace at %s (error %s)" % [_output_path, str(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(trace, "\t") + "\n")
	file.close()
	print("NATURE REPLAY TRACE %s" % _output_path)
	print("NATURE REPLAY RESULT: %s" % str(trace["status"]))
	return true


func _failed_case_count() -> int:
	var failed := maxi(0, 7 - _cases.size())
	for case: Dictionary in _cases:
		if str(case.get("sample_status", "insufficient_samples")) != "pass":
			failed += 1
	return failed


func _set_actions(actions: Array, strength: float) -> void:
	var movement := Vector2.ZERO
	for action: String in actions:
		match action:
			"move_left": movement.x -= strength
			"move_right": movement.x += strength
			"move_forward": movement.y -= strength
			"move_back": movement.y += strength
	_runner.chibi_input.set_touch_move(movement.limit_length(1.0))


func _reset_runner(position: Vector3, yaw: float) -> void:
	_release_inputs()
	_runner.global_rotation.y = yaw
	_runner.reset_for_respawn(position)
	_runner.camera_ctrl.reset_after_teleport(true)


func _right_mouse(pressed: bool) -> void:
	if not _active_case.is_empty():
		_active_case["events"].append({
			"case_tick": int(_active_case["ticks"]),
			"button": "right_mouse",
			"pressed": pressed,
		})
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.position = Vector2(640, 360)
	event.global_position = event.position
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT if pressed else 0
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _release_inputs() -> void:
	if not is_instance_valid(_runner):
		return
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_runner.chibi_input.set_touch_jump(false)


func _checkpoint_index(id: StringName) -> int:
	for index in _course.get_checkpoint_count():
		if _course.get_checkpoint_id(index) == id:
			return index
	return -1


func _click(control: Control) -> void:
	var point := control.get_global_transform_with_canvas() * (control.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(event, true)


func _wait_for_scene(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			return true
	printerr("Timed out waiting for scene %s" % path)
	return false


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		_physics_tick += 1
		await process_frame


func _vector(value: Vector3) -> Array:
	return [snappedf(value.x, 0.0001), snappedf(value.y, 0.0001), snappedf(value.z, 0.0001)]


func _unique_states(frames: Array) -> Array[String]:
	var states: Array[String] = []
	for frame: Dictionary in frames:
		var state := str(frame.get("state", ""))
		if states.is_empty() or states.back() != state:
			states.append(state)
	return states


func _advance_case_ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		_physics_tick += 1
		_active_case["ticks"] = int(_active_case["ticks"]) + 1
		await process_frame
