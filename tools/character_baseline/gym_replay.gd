extends SceneTree

## Enter Rooftop Gym through the configured Title and Atlas, then capture fixed
## 60 Hz movement routes. Optional args: --output=<absolute-json-path> and
## --frames=<absolute-directory>.

const TITLE_SCENE := "res://ui/menu/main_menu.tscn"
const GYM_SCENE := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const TickCapture := preload("res://tools/character_baseline/gym_tick_capture.gd")

var _runner: ChibiPlayer
var _gym: RooftopGymController
var _capture: Variant
var _checks := 0
var _failures := 0
var _wind_checks := 0
var _wind_failures := 0
var _station_checks := 0
var _station_failures := 0
var _output_path := ""
var _frames_dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_parse_args()
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 1
	Engine.max_fps = 60
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	ProjectSettings.set_setting("chibi/lan/port", 32000 + OS.get_process_id() % 20000)
	var startup_scene := str(ProjectSettings.get_setting("application/run/main_scene", TITLE_SCENE))
	_check(change_scene_to_file(startup_scene) == OK, "Configured normal startup scene can be requested")
	if not await _wait_for_scene(TITLE_SCENE):
		_fail("Configured startup reaches the interactive Title")
		_finish(1)
		return
	await _ticks(2)
	var menu := current_scene
	var play := menu.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if not _check(play != null and play.is_visible_in_tree(), "Title presents Play"):
		_finish(1)
		return
	_click(_center(play))
	if not await _wait_for_control(menu, "AtlasPreview"):
		_fail("Play opens Atlas")
		_finish(1)
		return
	await create_timer(0.5).timeout
	var atlas := menu.get_node("AtlasPreview") as Control
	var map_viewport := atlas.get_node("DesignCanvas/MapViewport") as Control
	var postcard := atlas.get_node("DesignCanvas/Postcard") as Control
	var launch := postcard.get_node("LaunchButton") as BaseButton
	var rooftop_pin := atlas.get_node("DesignCanvas/MapViewport/WorldMap/RooftopGymPin") as BaseButton
	_check(rooftop_pin != null and launch != null, "Atlas has its Rooftop Gym pin and postcard Play")
	if not await _move_pin_into_view(atlas, map_viewport, &"rooftop_gym"):
		_fail("Atlas can bring the Rooftop Gym pin into view")
		_finish(1)
		return
	_click(atlas.call("get_pin_center_screen", &"rooftop_gym"))
	await process_frame
	_check(StringName(atlas.get("selected_destination_id")) == &"rooftop_gym"
		and StringName(postcard.get("current_destination")) == &"rooftop_gym"
		and not launch.disabled,
		"Selecting Rooftop Gym prepares its postcard")
	_click(_center(launch))
	if not await _wait_for_scene(GYM_SCENE):
		_fail("Atlas postcard launches Rooftop Gym")
		_finish(1)
		return
	for _frame in 180:
		if root.get_node_or_null("AtlasCloudTransition") == null \
				and root.get_node_or_null("TransitionRevealOwner") == null:
			break
		await process_frame
	_gym = current_scene as RooftopGymController
	_runner = _gym.get_node_or_null("Player") as ChibiPlayer if _gym != null else null
	_check(_gym != null and _runner != null, "Normal Atlas entry provides the live gym controller and runner")
	if _runner == null:
		_finish(1)
		return
	_runner.release_pointer_for_touch()
	_capture = TickCapture.new()
	_capture.runner = _runner
	_capture.frames_dir = _frames_dir
	root.add_child(_capture as Node)
	await _ticks(8)
	await _capture_ground_run()
	await _capture_ground_jump()
	await _capture_wall_run()
	await _capture_pool_swim()
	await _capture_interrupted_reset()
	await _capture.finish_capture_queue()
	_capture.end_case()
	var report := _build_report()
	_write_report(report)
	_print_summary(report)
	_finish(1 if _failures > 0 or _wind_failures > 0 or _station_failures > 0 else 0)


func _parse_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			_output_path = arg.trim_prefix("--output=")
		elif arg.begins_with("--frames="):
			_frames_dir = arg.trim_prefix("--frames=")
	if _output_path.is_empty():
		_output_path = OS.get_environment("CHIBI_GYM_REPLAY_OUTPUT")
	if _frames_dir.is_empty():
		_frames_dir = OS.get_environment("CHIBI_GYM_REPLAY_FRAMES")
	if not _frames_dir.is_empty():
		if not _frames_dir.is_absolute_path():
			_fail("--frames expects an absolute directory")
			_frames_dir = ""
		else:
			var mkdir_error := DirAccess.make_dir_recursive_absolute(_frames_dir)
			if mkdir_error != OK and not DirAccess.dir_exists_absolute(_frames_dir):
				_fail("Frame directory could not be created: %s" % error_string(mkdir_error))
				_frames_dir = ""


func _capture_ground_run() -> void:
	await _reset_runner(Vector3(4.0, 0.06, 21.0), 8)
	_capture.begin_case("ground_run", false)
	_runner.set_touch_move(Vector2(0.0, -0.5))
	await _ticks(52)
	_runner.set_touch_move(Vector2.UP)
	await _ticks(55)
	_runner.set_touch_move(Vector2.ZERO)
	_capture.end_case()
	_check(_runner.chibi.is_on_floor(), "Open-deck ground run ends supported")


func _capture_ground_jump() -> void:
	await _reset_runner(Vector3(4.0, 0.06, 21.0), 18)
	_capture.begin_case("ground_jump", true)
	_runner.set_touch_actions(true, false)
	await _ticks(2)
	_runner.set_touch_actions(false, false)
	await _ticks(55)
	_capture.end_case()
	_check(_runner.chibi.is_on_floor(), "Ordinary jump lands")


func _capture_wall_run() -> void:
	var wall := _gym.get_node("Zone2_WallRunAndLedges/WallRun_Left1") as StaticBody3D
	var collider := _find_type(wall, "CollisionShape3D") as CollisionShape3D
	var wall_face := collider.global_position.x + (collider.shape as BoxShape3D).size.x * 0.5
	await _reset_runner(Vector3(wall_face + 0.44, 0.06, -3.0), 18)
	_capture.begin_case("wall_run_and_kick", true)
	_runner.set_touch_move(Vector2.UP)
	await _ticks(11)
	_runner.set_touch_actions(true, false)
	await _ticks(2)
	_runner.set_touch_actions(false, false)
	await _ticks(21)
	_runner.set_touch_move(Vector2(0.70, -0.714))
	_runner.set_touch_actions(true, false)
	await _ticks(2)
	_runner.set_touch_actions(false, false)
	await _ticks(40)
	_runner.set_touch_move(Vector2.ZERO)
	_capture.end_case()


func _capture_pool_swim() -> void:
	var pool := _gym.get_node("Zone5_SlopedSwimPool") as ChibiPool
	var water := pool.water_body
	var pose := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(25.35, water.get_surface_height() - 1.03, -34.90))
	await _reset_runner(pose.origin, 12, -PI * 0.5)
	_capture.begin_case("zone5_pool_to_tunnel_swim", false)
	_runner.set_touch_actions(false, true)
	_runner.set_touch_move(Vector2.UP)
	var water_adapter := _gym.find_child("WaterAdapter", true, false) as ChibiWaterAdapter
	var entered_water := false
	for _tick in 129:
		await _ticks(1)
		entered_water = entered_water or (water_adapter != null and bool(water_adapter.get_water_state().get("in_water", false)))
	_runner.set_touch_move(Vector2.ZERO)
	_runner.set_touch_actions(false, false)
	_capture.end_case()
	_check(entered_water, "Pool route enters water")


func _capture_interrupted_reset() -> void:
	await _reset_runner(Vector3(4.0, 0.06, 21.0), 18)
	_capture.begin_case("jump_interrupted_by_reset", false)
	_runner.set_touch_actions(true, false)
	await _ticks(2)
	_runner.set_touch_actions(false, false)
	await _ticks(8)
	var airborne := not _runner.chibi.is_on_floor()
	await _reset_runner(Vector3(4.0, 0.06, 21.0), 8)
	_capture.end_case()
	_check(airborne and _runner.chibi.is_on_floor() and _runner.chibi.velocity.length() < 0.01,
		"Reset interrupts an airborne action and restores the open-deck spawn")


func _reset_runner(position: Vector3, settle_ticks: int, yaw := 0.0) -> void:
	var pose := Transform3D(Basis(Vector3.UP, yaw), position)
	_runner.travel_to(pose)
	_runner.orient_camera_to(pose)
	_runner.set_touch_move(Vector2.ZERO)
	_runner.set_touch_actions(false, false)
	await _ticks(settle_ticks)


func _find_type(node: Node, class_filter: String) -> Node:
	if node.is_class(class_filter):
		return node
	for child: Node in node.get_children():
		var found := _find_type(child, class_filter)
		if found != null:
			return found
	return null


func _move_pin_into_view(atlas: Control, map_viewport: Control, destination: StringName) -> bool:
	var viewport_rect := Rect2(Vector2.ZERO, map_viewport.size)
	var min_x := float(atlas.get("map_scroll_min_x"))
	var max_x := float(atlas.get("map_scroll_max_x"))
	var min_y := float(atlas.get("map_scroll_min_y")) if atlas.get("map_scroll_min_y") != null else 0.0
	var max_y := float(atlas.get("map_scroll_max_y"))
	for _attempt in 12:
		var screen_point: Vector2 = atlas.call("get_pin_center_screen", destination)
		var local_point := map_viewport.get_global_transform_with_canvas().affine_inverse() * screen_point
		if viewport_rect.has_point(local_point):
			return true
		var scroll_x := float(atlas.get("map_scroll_x"))
		var scroll_y := float(atlas.get("map_scroll_y"))
		if local_point.x < viewport_rect.position.x and scroll_x > min_x + 0.01:
			await _drag_map_axis(map_viewport, &"x", 1.0)
		elif local_point.x >= viewport_rect.end.x and scroll_x < max_x - 0.01:
			await _drag_map_axis(map_viewport, &"x", -1.0)
		elif local_point.y < viewport_rect.position.y and scroll_y > min_y + 0.01:
			await _drag_map_axis(map_viewport, &"y", 1.0)
		elif local_point.y >= viewport_rect.end.y and scroll_y < max_y - 0.01:
			await _drag_map_axis(map_viewport, &"y", -1.0)
		else:
			return false
	return false


func _drag_map_axis(map_viewport: Control, axis: StringName, direction: float) -> void:
	var transform := map_viewport.get_global_transform_with_canvas()
	var start_local := Vector2.ZERO
	var delta_local := Vector2.ZERO
	if axis == &"x":
		start_local = Vector2(map_viewport.size.x * (0.10 if direction > 0.0 else 0.90), map_viewport.size.y * 0.5)
		delta_local = Vector2(map_viewport.size.x * 0.75 * direction, 0.0)
	else:
		start_local = Vector2(map_viewport.size.x * 0.5, map_viewport.size.y * (0.10 if direction > 0.0 else 0.90))
		delta_local = Vector2(0.0, map_viewport.size.y * 0.75 * direction)
	var start := transform * start_local
	var delta := transform.basis_xform(delta_local)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.position = start
	press.global_position = start
	press.pressed = true
	root.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	motion.position = start + delta
	motion.global_position = start + delta
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = start + delta
	release.global_position = start + delta
	root.push_input(release, true)
	await process_frame


func _click(position: Vector2) -> void:
	for pressed in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		mouse.position = position
		mouse.global_position = position
		mouse.pressed = pressed
		root.push_input(mouse, true)
	await process_frame


func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _wait_for_control(parent: Node, path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		if is_instance_valid(parent) and parent.get_node_or_null(path) != null:
			return true
		await process_frame
	return false


func _wait_for_scene(scene_path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == scene_path:
			return true
		await process_frame
	return false


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame


func _wind_check(condition: bool, message: String) -> void:
	_wind_checks += 1
	if condition:
		print("[WIND PASS] ", message)
	else:
		_wind_failures += 1
		printerr("[WIND FAIL] ", message)


func _station_check(condition: bool, message: String) -> void:
	_station_checks += 1
	if condition:
		print("[STATION PASS] ", message)
	else:
		_station_failures += 1
		printerr("[STATION FAIL] ", message)


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
	return condition


func _fail(message: String) -> void:
	_failures += 1
	printerr("[FAIL] ", message)


func _build_report() -> Dictionary:
	var cases: Array[Dictionary] = _capture.get_report_cases()
	return {
		"schema_version": 2,
		"frozen_revision": "adaptive",
		"physics_hz": 60,
		"render_cap_fps": 60,
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"display_server": DisplayServer.get_name(),
		"viewport": [root.size.x, root.size.y],
		"engine_version": Engine.get_version_info().get("string", "unknown"),
		"entry_route": ["configured main scene", "Title", "Play", "Atlas", "Rooftop Gym"],
		"character": "existing GameSettings selection (stock default in an isolated user data directory)",
		"checks": {"passed": _checks - _failures, "failed": _failures,
			"wind_passed": _wind_checks - _wind_failures, "wind_failed": _wind_failures,
			"station_passed": _station_checks - _station_failures, "station_failed": _station_failures},
		"frame_capture": _capture.get_frame_summary(),
		"cases": cases,
	}


func _write_report(report: Dictionary) -> void:
	if _output_path.is_empty():
		print("[CAPTURE] no output path selected; JSON tick rows remain in the run log")
		return
	if not _output_path.is_absolute_path():
		_fail("--output expects an absolute JSON file path")
		return
	var parent_dir := _output_path.get_base_dir()
	var mkdir_error := DirAccess.make_dir_recursive_absolute(parent_dir)
	if mkdir_error != OK and not DirAccess.dir_exists_absolute(parent_dir):
		_fail("Replay output directory could not be created: %s" % error_string(mkdir_error))
		return
	var file := FileAccess.open(_output_path, FileAccess.WRITE)
	if file == null:
		_fail("Could not write replay JSON: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("[CAPTURE] ", _output_path)


func _print_summary(report: Dictionary) -> void:
	print("=== FROZEN GYM REPLAY: %s ===" % report.frozen_revision)
	for case: Dictionary in report.cases:
		var start: Dictionary = case.get("start", {})
		var finish: Dictionary = case.get("end", {})
		print("[ROUTE] %s ticks=%d states=%s start=%s end=%s" % [
			case.name,
			case.physics_ticks,
			str(case.state_animation_sequence.map(func(row: Dictionary) -> String: return "%s/%s" % [row.state, row.animation])),
			str(start.get("position", [])), str(finish.get("position", [])),
		])
	print("[RESULT] checks=%d failed=%d station_checks=%d station_failed=%d wind_checks=%d wind_failed=%d jpg=%d" % [
		_checks, _failures, _station_checks, _station_failures, _wind_checks, _wind_failures, _capture.get_frame_summary().frames_saved,
	])


func _finish(exit_code: int) -> void:
	if is_instance_valid(_capture):
		_capture.queue_free()
	if is_instance_valid(_gym):
		for player: Node in _gym.find_children("*", "AudioStreamPlayer3D", true, false):
			player.stop()
		if current_scene == _gym:
			unload_current_scene()
		else:
			_gym.queue_free()
	await process_frame
	await process_frame
	quit(exit_code)
