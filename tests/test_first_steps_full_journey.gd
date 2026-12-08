extends "res://tests/test_first_steps_dry_crossing.gd"

## Configured startup -> interactive Title -> First Steps Grove (continuous touch-stick
## walk A -> B -> J -> K wedge -> welcomed ceremony) -> Quit to Title -> Atlas -> Rooftop Gym.
## Never invokes developer station starts, section Retry, or direct runner transform writes.
## Kept compatible as base class for tests/test_footstep_trails.gd.

const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const FIRST_STEPS_SCENE := "res://levels/first_steps/first_steps_valley.tscn"
const ROOFTOP_GYM_SCENE := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const CLIMB_HELPER := preload("res://tests/first_steps_grove_climb_checks.gd")

const GROVE_WAYPOINTS: Array[Vector2] = [
	Vector2(-12.0, 40.0), # Station B (title & reveal trigger)
	Vector2(-7.0, 30.0),  # Open low path past TorsoSeedC
	Vector2(-2.0, 27.5),  # Curve east around central arch
	Vector2(3.0, 24.0),   # Lower east approach
	Vector2(5.5, 18.0),   # Graded low corridor
	Vector2(6.5, 12.0),   # East bypass clear of WalkRootBridge
	Vector2(3.5, 4.0),    # Turn toward square
	Vector2(0.0, -4.0),   # Station J square approach
	Vector2(-5.0, -12.0), # Wedge K-Low seat
]


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	ProjectSettings.set_setting("chibi/lan/port", 25000 + OS.get_process_id() % 20000)
	_capture_dir = ""
	var startup_path: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if not await _expect(startup_path.ends_with(".tscn"), "Project config supplies a startup scene"):
		await _abort_run()
		return
	if not await _expect(change_scene_to_file(startup_path) == OK,
			"The configured startup scene loads through SceneTree"):
		await _abort_run()
		return
	await scene_changed
	if not await _wait_for_scene(TITLE_SCENE_PATH, 600):
		_check(false, "The configured startup reaches the interactive Title")
		await _abort_run()
		return
	await _ticks(3)
	var title := current_scene
	var play_button := title.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if not await _expect(title.scene_file_path == TITLE_SCENE_PATH and play_button != null
			and play_button.has_focus(),
			"The configured startup opens the Title with Play focused"):
		await _abort_run()
		return

	play_button.pressed.emit()
	await _ticks(24)
	var atlas := title.get_node_or_null("AtlasPreview") as Control
	var atlas_back := atlas.get_node_or_null("DesignCanvas/BackButton") as BaseButton \
		if atlas != null else null
	if not await _expect(atlas != null and atlas.is_visible_in_tree() and atlas_back != null
			and root.gui_get_focus_owner() == atlas_back,
			"Play opens the real atlas with Back focused"):
		await _abort_run()
		return

	atlas_back.pressed.emit()
	await _ticks(24)
	if not await _expect(title.get_node_or_null("AtlasPreview") == null
			and play_button.is_visible_in_tree() and play_button.has_focus(),
			"Atlas Back returns to the title and restores Play focus"):
		await _abort_run()
		return

	play_button.pressed.emit()
	await _ticks(24)
	atlas = title.get_node_or_null("AtlasPreview") as Control
	var postcard := atlas.get_node_or_null("DesignCanvas/Postcard") as Control \
		if atlas != null else null
	var launch_button := postcard.get_node_or_null("LaunchButton") as BaseButton \
		if postcard != null else null
	if not await _expect(atlas != null and atlas.is_visible_in_tree()
			and StringName(atlas.get("selected_destination_id")) == &"first_steps"
			and launch_button != null and not launch_button.disabled,
			"Reopening the atlas selects the playable First Steps postcard"):
		await _abort_run()
		return
	launch_button.pressed.emit()
	if not await _wait_for_scene(FIRST_STEPS_SCENE, 600):
		_check(false, "First Steps postcard launches the valley scene")
		await _abort_run()
		return
	_check(true, "First Steps postcard launches the valley scene")

	var level := current_scene as Node3D
	var player := level.get_node_or_null("ChibiRunner") as ParkourController
	var input := player.chibi_input if player != null else null
	var camera := player.camera_ctrl if player != null else null
	if not await _expect(player != null and input != null and camera != null,
			"The live valley exposes Chibi, touch input, and camera controls"):
		await _abort_run()
		return
	var hud := player.touch_hud
	if not await _expect(hud != null
			and hud.find_child("SectionRetryPrompt", true, false) == null
			and hud.find_child("RetryButton", true, false) == null
			and level.find_child("CheckpointArea", true, false) == null
			and get_nodes_in_group(&"first_steps_section_checkpoints").is_empty(),
			"The normal Valley route has no Retry HUD or invisible recovery trigger"):
		await _abort_run()
		return
	var safe_spawn := level.get_node_or_null("SafeSpawn") as Marker3D
	if not await _expect(safe_spawn != null and player.global_position.distance_to(
			safe_spawn.global_position) < 1.0,
			"The route begins at the authored First Steps trailhead"):
		await _abort_run()
		return
	if not await _exercise_pause_resume(player):
		await _abort_run()
		return
	input.call("set_touch_mode", true)

	var framing := level.get_node_or_null("OpeningFraming")
	var director := level.get_node_or_null("GroveMorningDirector") as GroveMorningDirector
	if not await _expect(framing != null and director != null,
			"First Steps Grove exposes OpeningFraming and GroveMorningDirector"):
		await _abort_run()
		return

	# Continuous touch-stick walk A -> B -> J -> Wedge K-Low
	for idx in GROVE_WAYPOINTS.size():
		var pt := GROVE_WAYPOINTS[idx]
		var target := Vector3(pt.x, player.global_position.y, pt.y)
		if not await _drive_to_point(player, input, camera, target, 1.15, 1800):
			_check(false, "Continuous touch input reaches grove waypoint %s" % str(pt))
			await _abort_run()
			return
		if idx == 0:
			await _ticks(20)
			_check(bool(framing.call("has_triggered_opening")),
				"Walking past Station B triggers the one-time opening framing")
	input.call("set_touch_move", Vector2.ZERO)
	_check(true, "Continuous touch-stick walk traverses from Trailhead A to Wedge K without teleports")

	# Remain at Wedge K until the shared invitation completes to welcomed (D10)
	var welcomed_ok := false
	for _t in range(1200):
		await _ticks(1)
		if director.get_session().square_phase == &"welcomed" and bool(director.get_discovery_status().get("D10_birth_welcomed", false)):
			welcomed_ok = true
			break
	_check(welcomed_ok, "Waiting at Wedge K completes the grove ceremony to welcomed (D10)")
	if not welcomed_ok:
		await _abort_run()
		return

	# Return to Title & transfer to Rooftop Gym cleanly
	hud.set_menu_open(true)
	await _ticks(4)
	var options_btn := hud.find_child("OptionsTabButton", true, false) as BaseButton
	if options_btn != null:
		options_btn.pressed.emit()
		await process_frame
	var quit_btn := hud.find_child("QuitToMainMenuButton", true, false) as BaseButton
	if not await _expect(quit_btn != null and quit_btn.is_visible_in_tree(),
			"Pause journal Options exposes Quit to Main Menu"):
		await _abort_run()
		return
	quit_btn.pressed.emit()
	if not await _wait_for_scene(TITLE_SCENE_PATH, 600):
		_check(false, "Quit returns from First Steps Grove directly to Title")
		await _abort_run()
		return
	_check(true, "Quit returns from First Steps Grove directly to Title")

	await _ticks(12)
	title = current_scene
	play_button = title.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if play_button != null:
		play_button.pressed.emit()
		await _ticks(24)
	atlas = title.get_node_or_null("AtlasPreview") as Control
	postcard = atlas.get_node_or_null("DesignCanvas/Postcard") as Control if atlas != null else null
	launch_button = postcard.get_node_or_null("LaunchButton") as BaseButton if postcard != null else null
	var world_map := atlas.get_node_or_null("DesignCanvas/MapViewport/WorldMap") as Control if atlas != null else null
	var gym_pin := world_map.get_node_or_null("RooftopGymPin") as BaseButton if world_map != null else null
	if not await _expect(gym_pin != null and launch_button != null, "Returned Atlas exposes Rooftop Gym pin and Launch button"):
		await _abort_run()
		return
	gym_pin.pressed.emit()
	await process_frame
	if not await _expect(StringName(atlas.get("selected_destination_id")) == &"rooftop_gym"
			and not launch_button.disabled and current_scene == title,
			"Pressing the Gym pin selects its available postcard without launching"):
		await _abort_run()
		return
	launch_button.pressed.emit()
	if not await _wait_for_scene(ROOFTOP_GYM_SCENE, 600):
		_check(false, "The Gym postcard launches Rooftop Gym")
		await _abort_run()
		return
	_check(true, "The Gym postcard launches Rooftop Gym")
	var gym_runner := current_scene.get_node_or_null("ChibiRunner") as ParkourController
	if not await _expect(gym_runner != null and gym_runner.touch_hud != null,
			"Rooftop Gym provides the runner and pause HUD"):
		await _abort_run()
		return
	for _frame in 240:
		if root.get_node_or_null("AtlasCloudTransition") == null \
				and root.get_node_or_null("TransitionRevealOwner") == null:
			break
		await process_frame
	if not await _exercise_pause_resume(gym_runner):
		await _abort_run()
		return

	await _clean_teardown()
	print("=== FULL FIRST STEPS JOURNEY: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _expect(condition: bool, message: String) -> bool:
	_check(condition, message)
	return condition


func _states_include(states: Variant, state_name: String) -> bool:
	if not states is Array:
		return false
	for entry in states as Array:
		if entry is Dictionary and String(entry.get("state", "")) == state_name:
			return true
	return false


func _push_action(action_name: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action_name
	event.pressed = pressed
	root.push_input(event)


func _exercise_pause_resume(runner: ParkourController) -> bool:
	if runner.touch_hud == null:
		return _expect(false, "Runner exposes the pause journal")
	_push_action(&"ui_cancel", true)
	_push_action(&"ui_cancel", false)
	await process_frame
	var resume := runner.touch_hud.find_child("ResumeButton", true, false) as BaseButton
	var opened: bool = paused and runner.touch_hud.menu_open and resume != null
	_check(opened, "Pause opens the journal and exposes Resume")
	if not opened:
		if paused:
			paused = false
		return false
	resume.pressed.emit()
	await process_frame
	var resumed: bool = not paused and not runner.touch_hud.menu_open
	_check(resumed, "Resume returns input to active gameplay")
	return resumed


func _wait_for_scene(path: String, max_frames: int) -> bool:
	for _frame in range(max_frames):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return current_scene != null and current_scene.scene_file_path == path


func _clean_teardown() -> void:
	if paused:
		paused = false
	if current_scene != null:
		var runner := current_scene.get_node_or_null("ChibiRunner") as ParkourController
		if runner != null and runner.chibi_input != null:
			runner.chibi_input.clear_touch_input()
		unload_current_scene()
	var settle_until := Time.get_ticks_msec() + 350
	while Time.get_ticks_msec() < settle_until:
		await process_frame


func _abort_run() -> void:
	await _clean_teardown()
	print("=== FULL FIRST STEPS JOURNEY: %d passed, %d failed ===" % [_passed, _failed])
	quit(1)
