extends SceneTree

## Replays the frozen Nature Course inputs through the configured startup scene
## and ordinary Title → Atlas → Nature Course launch. Run once per profile:
##   godot --fixed-fps 60 --path . --script res://tools/character_baseline/course_inputs.gd
##   godot --fixed-fps 60 --path . --script res://tools/character_baseline/course_inputs.gd -- --nature-baseline
## Optional user arguments: --case=<name>, --output=<path>, --frames=<existing absolute directory>

const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const COURSE_SCENE_PATH := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const INPUTS_PATH := "res://docs/benchmarks/nature-obstacle-course/reference-inputs.json"
const NATURE_ID: StringName = &"nature_obstacle_course"
const DESKTOP_SIZE := Vector2i(1280, 720)
const SCENE_TIMEOUT_MSEC := 60000
const INTERACTION_TIMEOUT_MSEC := 15000
const PEBBLE_ID: StringName = &"material.river_pebble"
const RESETTABLE_GROUP: StringName = &"nature_course_resettable"
const PLACE_SPOT_GROUP: StringName = &"nature_course_place_spot"

var _profile := "adaptive"
var _only_case := ""
var _frames_dir := ""
var _output_arg := ""
var _output_path := ""
var _output: FileAccess
var _held_actions: Dictionary = {}
var _sim_tick := 0
var _run_started_usec := 0
var _failed := false
var _records := PackedStringArray()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_parse_args()
	Engine.physics_ticks_per_second = 60
	if DisplayServer.get_name() == "headless":
		root.size = DESKTOP_SIZE
		if not _frames_dir.is_empty():
			_fail("--frames requires a rendered window; this run is headless.")
			_finish(1)
			return
	if not _validate_frames_dir():
		_finish(1)
		return
	if not _open_output():
		_finish(1)
		return
	_run_started_usec = Time.get_ticks_usec()
	ProjectSettings.set_setting("chibi/lan/port", 31000 + OS.get_process_id() % 20000)
	var settings := root.get_node_or_null("GameSettings")
	if settings != null:
		settings.set("settings_path_override", "user://character-baseline-%d-%d.cfg" % [
			OS.get_process_id(), Time.get_ticks_usec(),
		])
	_write({
		"event": "session_start",
		"profile": _profile,
		"engine": Engine.get_version_info().get("string", "unknown"),
		"os": OS.get_name(),
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method", "unknown"),
		"adapter": RenderingServer.get_video_adapter_name(),
		"viewport": [root.size.x, root.size.y],
		"physics_hz": Engine.physics_ticks_per_second,
		"seed": null,
		"seed_note": "No RNG use found in the Nature Course fixture scripts; input and fixture resets are tick-driven.",
		"fixture_reset": "Course.restart_from_checkpoint resets nature_course_resettable fixtures to authored phase.",
		"frames_dir": _frames_dir,
		"inputs": INPUTS_PATH,
		"output": _output_path,
	})

	if not await _launch_from_startup_and_atlas():
		_finish(1)
		return
	var course := current_scene as Node3D
	var runner := course.get_node_or_null("Runner") as ParkourController if course != null else null
	if runner == null:
		_fail("Atlas launch did not provide the production ParkourController at Runner.")
		_finish(1)
		return
	# These inputs have no look events. Ignore live cursor motion during playback.
	runner.chibi_input.mouse_sensitivity = 0.0
	var actual_profile := String(course.call("get_active_movement_profile"))
	if actual_profile != _profile:
		_fail("Requested %s but Atlas launch initialized %s." % [_profile, actual_profile])
		_finish(1)
		return
	_write({
		"event": "course_ready",
		"profile": actual_profile,
		"scene": COURSE_SCENE_PATH,
		"runner_path": str(course.get_path_to(runner)),
		"live_mouse_look": false,
		"camera_yaw": runner.camera_ctrl.yaw,
		"camera_pitch": runner.camera_ctrl.pitch,
		"fixture_phases": _fixture_phases(course),
	})

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(INPUTS_PATH))
	if not parsed is Dictionary:
		_fail("Could not parse %s as a JSON object." % INPUTS_PATH)
		_finish(1)
		return
	var cases: Array = parsed.get("cases", [])
	var replayed := 0
	var active_checkpoint := "Start"
	for case_variant: Variant in cases:
		var case: Dictionary = case_variant
		var case_name := str(case.get("name", ""))
		var case_inputs: Dictionary = case.get("inputs", {})
		if not str(case_inputs.get("checkpoint", "")).is_empty():
			active_checkpoint = str(case_inputs["checkpoint"])
		if not _only_case.is_empty() and case_name != _only_case:
			continue
		if not await _run_case(course, runner, case, active_checkpoint):
			_failed = true
			break
		replayed += 1
	if replayed == 0 and not _failed:
		_fail("No reference case matched --case=%s." % _only_case)
	_write({"event": "session_end", "profile": _profile, "replayed_cases": replayed,
		"failed": _failed, "simulation_ticks": _sim_tick,
		"elapsed_usec": Time.get_ticks_usec() - _run_started_usec})
	_finish(1 if _failed else 0)


func _parse_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--nature-baseline":
			_profile = "baseline"
		elif arg.begins_with("--case="):
			_only_case = arg.trim_prefix("--case=")
		elif arg.begins_with("--frames="):
			_frames_dir = arg.trim_prefix("--frames=").simplify_path()
		elif arg.begins_with("--output="):
			_output_arg = arg.trim_prefix("--output=")


func _validate_frames_dir() -> bool:
	if _frames_dir.is_empty():
		return true
	if not _frames_dir.is_absolute_path():
		_fail("--frames must name an absolute directory path.")
		return false
	if not DirAccess.dir_exists_absolute(_frames_dir):
		_fail("--frames directory must already exist: %s" % _frames_dir)
		return false
	return true


func _open_output() -> bool:
	if _output_arg.is_empty():
		var timestamp := Time.get_datetime_string_from_system(true).replace(":", "-")
		_output_path = OS.get_user_data_dir().path_join("character-baseline/%s-%s.jsonl" % [_profile, timestamp])
	else:
		_output_path = ProjectSettings.globalize_path(_output_arg).simplify_path()
	var error := DirAccess.make_dir_recursive_absolute(_output_path.get_base_dir())
	if error != OK and error != ERR_ALREADY_EXISTS:
		_fail("Could not create output directory %s: %s" % [_output_path.get_base_dir(), error_string(error)])
		return false
	_output = FileAccess.open(_output_path, FileAccess.WRITE)
	if _output == null:
		_fail("Could not open replay output %s: %s" % [_output_path, error_string(FileAccess.get_open_error())])
		return false
	return true


func _launch_from_startup_and_atlas() -> bool:
	var startup_scene := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if startup_scene.is_empty() or change_scene_to_file(startup_scene) != OK:
		_fail("Could not load the configured startup scene %s." % startup_scene)
		return false
	await scene_changed
	if not await _wait_for_scene(TITLE_SCENE_PATH):
		_fail("Configured startup did not reach the Title scene.")
		return false
	await process_frame
	var title := current_scene
	var play := title.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if play == null or not play.is_visible_in_tree():
		_fail("Title Play button was not available.")
		return false
	await _click(_center(play))
	if not await _wait_until(func() -> bool: return is_instance_valid(title) and title.get_node_or_null("AtlasPreview") != null):
		_fail("Title Play did not open Roaming Atlas.")
		return false
	var atlas := title.get_node_or_null("AtlasPreview") as Control
	if not await _wait_until(func() -> bool:
		return is_instance_valid(atlas) and bool(atlas.get("_interaction_enabled")), INTERACTION_TIMEOUT_MSEC):
		_fail("Roaming Atlas did not become interactive.")
		return false
	var world_map := atlas.get_node_or_null("DesignCanvas/MapViewport/WorldMap") as Control
	var postcard := atlas.get_node_or_null("DesignCanvas/Postcard") as Control
	var pin := world_map.get_node_or_null("NatureObstacleCoursePin") as BaseButton if world_map != null else null
	var first_steps_pin := world_map.get_node_or_null("FirstStepsPin") as BaseButton if world_map != null else null
	var launch := postcard.get_node_or_null("LaunchButton") as BaseButton if postcard != null else null
	if pin == null or first_steps_pin == null or launch == null:
		_fail("Roaming Atlas did not expose the Nature Course pin and Play control.")
		return false
	first_steps_pin.grab_focus()
	await process_frame
	_send_action(&"ui_up")
	await process_frame
	await _click(_center(pin))
	await process_frame
	if StringName(atlas.get("selected_destination_id")) != NATURE_ID or launch.disabled:
		_fail("Selecting the Nature Course pin did not enable its postcard Play control.")
		return false
	await _click(_center(launch))
	if not await _wait_for_scene(COURSE_SCENE_PATH):
		_fail("Nature Course postcard Play did not open its standalone scene.")
		return false
	await _wait_for_transition_reveal()
	return true


func _run_case(course: Node3D, runner: ParkourController, case: Dictionary,
		active_checkpoint: String) -> bool:
	var case_name := str(case.get("name", "unnamed"))
	var inputs: Dictionary = case.get("inputs", {})
	_release_all_actions()
	var checkpoint := str(inputs.get("checkpoint", ""))
	var checkpoint_index := -1
	if not checkpoint.is_empty():
		for index in int(course.call("get_checkpoint_count")):
			var checkpoint_id := String(course.call("get_checkpoint_id", index))
			if _normalize_checkpoint_name(checkpoint_id) == _normalize_checkpoint_name(checkpoint):
				checkpoint_index = index
				break
		if checkpoint_index < 0:
			_fail("%s names missing course checkpoint %s." % [case_name, checkpoint])
			return false
		if not bool(course.call("restart_from_checkpoint", checkpoint_index)):
			_fail("Could not reset %s to checkpoint %s." % [case_name, checkpoint])
			return false
	elif inputs.has("position"):
		var camera_checkpoint_index := _checkpoint_index(course, active_checkpoint)
		if camera_checkpoint_index < 0 or not bool(course.call("restart_from_checkpoint", camera_checkpoint_index)):
			_fail("Could not reset %s to its preceding camera checkpoint %s." % [case_name, active_checkpoint])
			return false
		var target: Vector3 = _as_vector3(inputs["position"])
		runner.reset_for_respawn(target)
		if inputs.has("yaw"):
			var yaw := float(inputs["yaw"])
			runner.global_rotation = Vector3(0.0, yaw, 0.0)
			runner.camera_ctrl.yaw = yaw
		if not await _settle_custom_start(course, runner, case_name, 18):
			return false
	else:
		_fail("%s has neither a named checkpoint nor a custom position." % case_name)
		return false

	var start_transform := runner.global_transform
	var expected_start: Variant = case.get("start", null)
	var start_tick := _sim_tick
	var pebble_start := _pebble_count(runner)
	var phases_start := _fixture_phases(course)
	var camera_start := _camera_record(runner)
	var placements_start := _placement_counts(course)
	var peak_pebble_count := pebble_start
	var state_sequence: Array[String] = []
	var state_ticks: Array[int] = []
	var previous_state := runner.current_state
	var previous_clip := _current_clip(runner)
	var max_planar_speed := 0.0
	_write({
		"event": "case_start", "case": case_name, "profile": _profile,
		"checkpoint": checkpoint, "position_input": inputs.get("position", null),
		"camera_checkpoint": active_checkpoint,
		"checkpoint_id": String(course.call("get_checkpoint_id", checkpoint_index)) if checkpoint_index >= 0 else "",
		"expected_start": expected_start, "start_transform": _transform_record(start_transform),
		"start_state": runner.current_state, "start_animation_label": runner.current_anim_label,
		"start_clip": previous_clip, "camera": camera_start,
		"pebble_count": pebble_start, "fixture_phases": phases_start,
		"simulation_tick": start_tick, "timestamp_usec": Time.get_ticks_usec(),
		"random_seed": null,
	})

	for step_index in inputs.get("steps", []).size():
		var step: Dictionary = inputs["steps"][step_index]
		var actions: Array = step.get("actions", [])
		var strength := float(step.get("strength", 1.0))
		_set_actions(actions, strength)
		var placement_available := false
		if bool(step.get("place", false)):
			placement_available = bool(course.call("can_place_carried_item"))
			_tap_place()
		_write({
			"event": "step_start", "case": case_name, "profile": _profile,
			"step_index": step_index, "actions": actions, "strength": strength,
			"ticks": int(round(float(step.get("ticks", 0)))),
			"contextual_f_place": bool(step.get("place", false)),
			"placement_available_at_press": placement_available,
			"simulation_tick": _sim_tick, "timestamp_usec": Time.get_ticks_usec(),
		})
		var tick_count := int(round(float(step.get("ticks", 0))))
		for _tick in tick_count:
			if not await _advance_one_physics_tick(case_name, "replay"):
				return false
			var state := runner.current_state
			var clip := _current_clip(runner)
			if state_sequence.is_empty() or state_sequence.back() != state:
				state_sequence.append(state)
				state_ticks.append(1)
			else:
				state_ticks[state_ticks.size() - 1] += 1
			var planar_speed := Vector2(runner.velocity.x, runner.velocity.z).length()
			max_planar_speed = maxf(max_planar_speed, planar_speed)
			peak_pebble_count = maxi(peak_pebble_count, _pebble_count(runner))
			_write(_tick_record(course, runner, case_name, "replay", step_index,
				state, clip, previous_state, previous_clip, planar_speed))
			previous_state = state
			previous_clip = clip
		_write({"event": "step_end", "case": case_name, "profile": _profile,
			"step_index": step_index, "simulation_tick": _sim_tick,
			"timestamp_usec": Time.get_ticks_usec(), "position": _vec3(runner.global_position),
			"state": runner.current_state, "clip": previous_clip})

	_release_all_actions()
	var end_transform := runner.global_transform
	var expected_end: Variant = case.get("end", null)
	var endpoint_error := Vector3.ZERO
	if expected_end is Array:
		endpoint_error = runner.global_position - _as_vector3(expected_end)
	var phase_end := _fixture_phases(course)
	var pebble_end := _pebble_count(runner)
	var placement_counts := _placement_counts(course)
	var placed_count := _placement_delta(placements_start, placement_counts)
	var result := {
		"event": "case_end", "case": case_name, "profile": _profile,
		"start_tick": start_tick, "end_tick": _sim_tick, "elapsed_ticks": _sim_tick - start_tick,
		"start_transform": _transform_record(start_transform),
		"end_transform": _transform_record(end_transform),
		"expected_start": expected_start, "expected_end": expected_end,
		"endpoint_error_m": _vec3(endpoint_error),
		"state_sequence": state_sequence, "state_ticks": state_ticks,
		"end_state": runner.current_state, "end_animation_label": runner.current_anim_label,
		"end_clip": _current_clip(runner), "max_planar_speed_mps": max_planar_speed,
		"flow_level": runner.flow_level, "camera_start": camera_start,
		"camera_end": _camera_record(runner),
		"pebble_count_start": pebble_start, "pebble_count_end": pebble_end,
		"peak_pebble_count": peak_pebble_count,
		"placement_committed_counts": placement_counts,
		"successful_placement_count": placed_count,
		"carry_outcome": {"picked_up": pebble_start == 0 and (pebble_end > 0 or placed_count > 0),
			"held_at_end": pebble_end > 0, "placed": placed_count > 0, "placed_count": placed_count},
		"fixture_phases_start": phases_start, "fixture_phases_end": phase_end,
		"timestamp_usec": Time.get_ticks_usec(),
	}
	_write(result)
	print("[%s] %s: %s -> %s; %d ticks; endpoint Δ %s" % [
		_profile, case_name, str(_vec3(start_transform.origin)),
		str(_vec3(end_transform.origin)), _sim_tick - start_tick, str(_vec3(endpoint_error)),
	])
	return true


func _checkpoint_index(course: Node3D, requested_name: String) -> int:
	for index in int(course.call("get_checkpoint_count")):
		var checkpoint_id := String(course.call("get_checkpoint_id", index))
		if _normalize_checkpoint_name(checkpoint_id) == _normalize_checkpoint_name(requested_name):
			return index
	return -1


func _settle_custom_start(course: Node3D, runner: ParkourController, case_name: String, count: int) -> bool:
	var state_before := runner.current_state
	var clip_before := _current_clip(runner)
	for settle_tick in count:
		if not await _advance_one_physics_tick(case_name, "settle"):
			return false
		var state := runner.current_state
		var clip := _current_clip(runner)
		_write(_tick_record(course, runner, case_name, "settle", -1,
			state, clip, state_before, clip_before,
			Vector2(runner.velocity.x, runner.velocity.z).length()))
		state_before = state
		clip_before = clip
	return true


func _advance_one_physics_tick(case_name: String, phase: String) -> bool:
	var physics_frame_before := Engine.get_physics_frames()
	await physics_frame
	await process_frame
	var physics_frame_after := Engine.get_physics_frames()
	if physics_frame_after != physics_frame_before + 1:
		_fail("%s/%s expected one physics frame, got %d → %d; rerun with --fixed-fps 60 and an unthrottled visible window." % [
			case_name, phase, physics_frame_before, physics_frame_after,
		])
		return false
	_sim_tick += 1
	if _frames_dir != "" and _sim_tick % 2 == 0:
		RenderingServer.force_draw(false)
	return true


func _tick_record(course: Node3D, runner: ParkourController, case_name: String,
		phase: String, step_index: int, state: String, clip: String,
		previous_state: String, previous_clip: String, planar_speed: float) -> Dictionary:
	return {
		"event": "tick", "case": case_name, "profile": _profile,
		"phase": phase, "step_index": step_index, "simulation_tick": _sim_tick,
		"timestamp_usec": Time.get_ticks_usec(),
		"elapsed_run_usec": Time.get_ticks_usec() - _run_started_usec,
		"state": state, "state_changed": state != previous_state,
		"animation_label": runner.current_anim_label,
		"animation_state_alias": runner.anim_ctrl.current_state if runner.anim_ctrl != null else "",
		"animation_tree_node": _animation_tree_node(runner),
		"animation_player_current_animation": _player_animation(runner),
		"clip": clip, "clip_changed": clip != previous_clip,
		"position": _vec3(runner.global_position),
		"transform": _transform_record(runner.global_transform),
		"velocity": _vec3(runner.velocity), "planar_speed_mps": planar_speed,
		"camera": _camera_record(runner),
		"flow_level": runner.flow_level,
		"pebble_count": _pebble_count(runner),
		"contact": _contact_record(runner),
		"fixture_phases": _fixture_phases(course),
		"frame": _capture_frame(case_name) if _frames_dir != "" and _sim_tick % 2 == 0 else "",
	}


func _contact_record(runner: ParkourController) -> Dictionary:
	var snapshot: ParkourContactSnapshot = runner.get_contact_snapshot()
	if snapshot == null:
		return {"active": false}
	return {
		"active": snapshot.active, "phase": String(snapshot.phase),
		"support_side": snapshot.support_side, "lead_limb": snapshot.lead_limb,
		"catch_hand_count": snapshot.catch_hand_count,
		"source_support": str(snapshot.source_support.get_path()) if is_instance_valid(snapshot.source_support) else "",
		"destination_support": str(snapshot.destination_support.get_path()) if is_instance_valid(snapshot.destination_support) else "",
		"progress": snapshot.progress, "preload_progress": snapshot.preload_progress,
		"committed": snapshot.committed,
	}


func _fixture_phases(course: Node3D) -> Array[Dictionary]:
	var phases: Array[Dictionary] = []
	for node: Node in get_nodes_in_group(RESETTABLE_GROUP):
		if is_instance_valid(node) and course.is_ancestor_of(node) and node.has_method("fixture_phase_seconds"):
			phases.append({"path": str(course.get_path_to(node)),
				"phase_seconds": float(node.call("fixture_phase_seconds"))})
	return phases


func _placement_counts(course: Node3D) -> Dictionary:
	var counts: Dictionary = {}
	for node: Node in get_nodes_in_group(PLACE_SPOT_GROUP):
		if is_instance_valid(node) and course.is_ancestor_of(node) and node.has_method("committed_placement_count"):
			counts[str(course.get_path_to(node))] = int(node.call("committed_placement_count"))
	return counts


func _pebble_count(runner: ParkourController) -> int:
	return int(runner.inventory.get_quantity(PEBBLE_ID)) if runner.inventory != null else 0


func _camera_record(runner: ParkourController) -> Dictionary:
	if runner.camera_ctrl == null:
		return {}
	return {"yaw": runner.camera_ctrl.yaw, "pitch": runner.camera_ctrl.pitch,
		"roll_target_deg": runner.camera_ctrl.target_roll_deg}


func _current_clip(runner: ParkourController) -> String:
	var player_animation := _player_animation(runner)
	if not player_animation.is_empty():
		return "player:" + player_animation
	var tree_node := _animation_tree_node(runner)
	return "tree:" + tree_node if not tree_node.is_empty() else ""


func _player_animation(runner: ParkourController) -> String:
	if runner.anim_ctrl == null or runner.anim_ctrl.anim_player == null:
		return ""
	return String(runner.anim_ctrl.anim_player.current_animation)


func _animation_tree_node(runner: ParkourController) -> String:
	if runner.anim_ctrl == null or runner.anim_ctrl.anim_tree == null:
		return ""
	var playback := runner.anim_ctrl.anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	return String(playback.get_current_node()) if playback != null and playback.is_playing() else ""


func _set_actions(actions: Array, strength: float) -> void:
	var wanted: Dictionary = {}
	for action_value: Variant in actions:
		wanted[StringName(action_value)] = clampf(strength, 0.0, 1.0)
	for held: Variant in _held_actions.keys():
		if not wanted.has(held):
			Input.action_release(held)
	for action: Variant in wanted.keys():
		if not _held_actions.has(action) or not is_equal_approx(float(_held_actions[action]), float(wanted[action])):
			Input.action_press(action, float(wanted[action]))
	_held_actions = wanted


func _release_all_actions() -> void:
	for held: Variant in _held_actions.keys():
		Input.action_release(held)
	_held_actions.clear()
	for action: StringName in [&"move_forward", &"move_back", &"move_left", &"move_right",
		&"jump", &"sprint", &"slide_roll", &"pick_up"]:
		Input.action_release(action)


func _tap_place() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_F
		event.keycode = KEY_F
		event.pressed = pressed
		root.push_input(event, true)


func _click(position: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = position
		event.global_position = position
		event.pressed = pressed
		root.push_input(event, true)
	await process_frame


func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _wait_for_scene(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + SCENE_TIMEOUT_MSEC
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _wait_until(predicate: Callable, timeout_msec: int = 10000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_msec
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await process_frame
	return false


func _wait_for_transition_reveal() -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if root.get_node_or_null("AtlasCloudTransition") == null \
				and root.get_node_or_null("TransitionRevealOwner") == null:
			return
		await process_frame


func _capture_frame(case_name: String) -> String:
	var safe_name := case_name.to_lower().replace(" ", "_")
	var path := _frames_dir.path_join("%s_%s_tick%06d.jpg" % [_profile, safe_name, _sim_tick])
	var viewport_image := root.get_texture().get_image()
	if viewport_image == null or viewport_image.is_empty():
		_fail("Missing rendered viewport at tick %d" % _sim_tick)
		return ""
	var error := viewport_image.save_jpg(path, 0.90)
	if error != OK:
		_fail("Could not save frame %s: %s" % [path, error_string(error)])
		return ""
	return path


func _transform_record(value: Transform3D) -> Dictionary:
	var q := value.basis.get_rotation_quaternion()
	return {"origin": _vec3(value.origin), "rotation_quaternion_xyzw": [q.x, q.y, q.z, q.w],
		"scale": _vec3(value.basis.get_scale())}


func _vec3(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]


func _as_vector3(value: Variant) -> Vector3:
	var coords: Array = value
	return Vector3(float(coords[0]), float(coords[1]), float(coords[2]))


func _normalize_checkpoint_name(value: String) -> String:
	return value.to_lower().replace("_", "").replace("-", "").replace(" ", "")


func _placement_delta(before: Dictionary, after: Dictionary) -> int:
	var total := 0
	for path: Variant in after.keys():
		total += maxi(0, int(after[path]) - int(before.get(path, 0)))
	return total


func _write(record: Dictionary) -> void:
	_records.append(JSON.stringify(record))


func _fail(message: String) -> void:
	_failed = true
	printerr("[character-baseline] ", message)
	_write({"event": "error", "message": message, "timestamp_usec": Time.get_ticks_usec()})


func _finish(code: int) -> void:
	print("[character-baseline] profile=%s output=%s cases=%s" % [_profile, _output_path, "failed" if code != 0 else "complete"])
	if _output != null:
		for line: String in _records:
			_output.store_line(line)
		_output.flush()
		_output.close()
	quit(code)


func _send_action(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event)
