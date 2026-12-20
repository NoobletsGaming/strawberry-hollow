extends "res://tests/sandboxed_test.gd"

const LANDSCAPE_SIZES := {
	"reference": Vector2i(1280, 720),
	"fold5-cover": Vector2i(2316, 904),
	"fold5-inner": Vector2i(2176, 1812),
	"tab-s11-ultra": Vector2i(2960, 1848),
}
const ATLAS_TOUCH_LANDSCAPE_SIZE := Vector2i(844, 390)
const HOTBAR_KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
const ROOFTOP_MAP_IDS: Array[StringName] = [&"flow", &"wall_run", &"climb_tower", &"aerial", &"swim"]
const ROOFTOP_MAP_LABELS := {
	&"flow": "Flow, Vaults & Slides",
	&"wall_run": "Wall-Run & Beveled Ledges",
	&"climb_tower": "Climb Tower",
	&"aerial": "Aerial Apparatus",
	&"swim": "Swim Training Basin",
}
const SAFE_AREA := preload("res://ui/layout/safe_area.gd")
const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const INTRO_SCENE_PATH := "res://levels/intro_home/intro_home.tscn"
const ROOFTOP_SCENE_PATH := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const SCENE_LOAD_TIMEOUT_MSEC := 60000
const SettingsStore := preload("res://settings/game_settings.gd")
const MAP_TEST_CHARACTER_NAME := "Juniper"

## Run on desktop for mouse input and with --mobile-menu for touch input.
## Add --responsive-layouts to resize through the Android test sizes. In a
## graphical run, CHIBI_LAYOUT_CAPTURE_DIR saves the same views as PNGs.
## CHIBI_MENU_TEST_SETTINGS_DIR can point the test saves to a writable scratch directory.
func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var touch_input := args.has("--mobile-menu")
	var review_layouts := args.has("--responsive-layouts")
	if review_layouts and not _check(touch_input, "Run --responsive-layouts with --mobile-menu."):
		return
	if DisplayServer.get_name() == "headless" or review_layouts:
		root.size = LANDSCAPE_SIZES["reference"]
	ProjectSettings.set_setting("chibi/lan/port", 31000 + OS.get_process_id() % 20000)
	var settings := root.get_node("GameSettings") as SettingsStore
	var settings_dir := OS.get_environment("CHIBI_MENU_TEST_SETTINGS_DIR")
	if settings_dir.is_empty():
		settings_dir = "user://"
	settings.settings_path_override = settings_dir.path_join("menu-options-%d-%d.cfg") % [
		OS.get_process_id(), Time.get_ticks_usec()]
	var map_test_character := settings.save_custom_chibi({
		"name": MAP_TEST_CHARACTER_NAME,
		"base": "jade",
		"styles": {"face": "jade", "hair": "shaun"},
		"colors": {"hair": "#33809b"},
	}, true)
	if not _check(not map_test_character.is_empty()
			and settings.get_selected_chibi() == str(map_test_character.get("id", "")),
			"The normal Title-to-Rooftop route should use a saved, customized character named Juniper."):
		return
	var entry: String = ProjectSettings.get_setting("application/run/main_scene")
	if change_scene_to_file(entry) != OK:
		_fail("The configured startup scene could not be loaded.")
		return
	await scene_changed
	if not await _wait_for_scene(TITLE_SCENE_PATH):
		_fail("The configured startup did not reach the interactive Title.")
		return
	await process_frame
	var main_menu := current_scene
	var controls := main_menu.get_node_or_null("ArtworkCanvas/TitleControls")
	var play := controls.get_node_or_null("PlayButton") as BaseButton if controls != null else null
	if not _check(play != null and play.has_focus(), "Play should have focus on the title screen."):
		return
	if not await _verify_title_options(main_menu, touch_input):
		return

	if review_layouts and not await _review_title_layouts(main_menu, play):
		return
	var play_position := _center(play)
	_click(play_position, touch_input)
	_click(play_position, touch_input)
	await create_timer(0.5).timeout
	var atlas := main_menu.get_node_or_null("AtlasPreview") as Control
	if not _check(atlas != null and atlas.is_visible_in_tree(), "Play should open the working atlas, including after a double activation."):
		return
	var map_viewport := atlas.get_node_or_null("DesignCanvas/MapViewport") as Control
	var world_map := atlas.get_node_or_null("DesignCanvas/MapViewport/WorldMap") as Control
	var postcard := atlas.get_node_or_null("DesignCanvas/Postcard") as Control
	var launch_button := postcard.get_node_or_null("LaunchButton") as BaseButton if postcard != null else null
	if not _check(map_viewport != null and world_map != null and launch_button != null, "The atlas map and postcard Play control should be present."):
		return

	var first_steps_pin := world_map.get_node_or_null("FirstStepsPin") as BaseButton
	var intro_pin := world_map.get_node_or_null("IntroPin") as BaseButton
	var lake_pin := world_map.get_node_or_null("LakePin") as BaseButton
	var rooftop_pin := world_map.get_node_or_null("RooftopGymPin") as BaseButton
	if not _check(first_steps_pin != null and intro_pin != null and lake_pin != null and rooftop_pin != null, "All four destination pins should be present."):
		return
	if not _check(StringName(atlas.get("selected_destination_id")) == &"rooftop_gym", "Rooftop Gym should be selected when the atlas opens."):
		return
	var default_join := postcard.get_node_or_null("JoinByIPButton") as BaseButton
	if not _check(StringName(postcard.get("current_destination")) == &"rooftop_gym"
			and not launch_button.disabled and default_join != null and default_join.visible,
		"Rooftop Gym should open with playable Play and Join by IP actions."):
		return
	if not _check_rooftop_ribbon(map_viewport, "On first Atlas open"):
		return
	if review_layouts and not await _capture_layout("tab-s11-ultra", "atlas-first-open"):
		return
	if not await _verify_atlas_zoom_input(main_menu, atlas, map_viewport, world_map, postcard, touch_input):
		return
	atlas = main_menu.get_node_or_null("AtlasPreview") as Control
	map_viewport = atlas.get_node_or_null("DesignCanvas/MapViewport") as Control if atlas != null else null
	world_map = atlas.get_node_or_null("DesignCanvas/MapViewport/WorldMap") as Control if atlas != null else null
	postcard = atlas.get_node_or_null("DesignCanvas/Postcard") as Control if atlas != null else null
	launch_button = postcard.get_node_or_null("LaunchButton") as BaseButton if postcard != null else null
	first_steps_pin = world_map.get_node_or_null("FirstStepsPin") as BaseButton if world_map != null else null
	intro_pin = world_map.get_node_or_null("IntroPin") as BaseButton if world_map != null else null
	lake_pin = world_map.get_node_or_null("LakePin") as BaseButton if world_map != null else null
	rooftop_pin = world_map.get_node_or_null("RooftopGymPin") as BaseButton if world_map != null else null
	if not _check(atlas != null and map_viewport != null and world_map != null and postcard != null
			and launch_button != null and first_steps_pin != null and intro_pin != null
			and lake_pin != null and rooftop_pin != null,
		"The reopened Atlas should restore its map and destination controls."):
		return
	if review_layouts and not await _review_atlas_layouts(atlas, map_viewport, postcard, launch_button):
		return

	# Confirming a pin selects it. Only its postcard launches the level.
	_gamepad_axis(JOY_AXIS_LEFT_X, 1.0)
	await process_frame
	var initial_pin_focus := root.gui_get_focus_owner()
	if not _check(initial_pin_focus == rooftop_pin, "Controller stick right should focus the selected Rooftop pin (focus: %s)." % (str(initial_pin_focus.get_path()) if initial_pin_focus != null else "<none>")):
		return
	_gamepad_button(JOY_BUTTON_A)
	await process_frame
	if not _check(current_scene == main_menu and atlas.is_visible_in_tree(), "Confirming a pin should select it without launching a level."):
		return

	_action(&"ui_right", true)
	_action(&"ui_right", false)
	await process_frame
	if not _check(root.gui_get_focus_owner() == launch_button, "Rooftop should offer postcard Play from its focused pin."):
		return
	if not await _check_focus_berry_interactions(atlas, postcard, launch_button, true):
		return

	# A drag that begins on a different pin must pan without selecting that pin.
	var pin_drag_scroll := float(atlas.get("map_scroll_x"))
	if not _check(is_equal_approx(pin_drag_scroll, float(atlas.get("map_scroll_max_x"))), "The pin-drag regression should begin at the eastern map bound."):
		return
	var rooftop_pin_center := _pin_center(atlas, &"rooftop_gym")
	await _drag_pointer(rooftop_pin_center, Vector2(60.0, 0.0), touch_input)
	if not _check(float(atlas.get("map_scroll_x")) < pin_drag_scroll, "Dragging from a pin should pan the map."):
		return
	if not _check(StringName(atlas.get("selected_destination_id")) == &"rooftop_gym" and StringName(postcard.get("current_destination")) == &"rooftop_gym", "Dragging from another pin should not select it or change the postcard."):
		return
	if not _check(current_scene == main_menu, "Dragging from a pin must not launch a destination."):
		return

	# Drag across the clipped map in each direction. The map must stop at both
	# authored ends even when the drag requests more travel than the available span.
	var map_scroll_min := float(atlas.get("map_scroll_min_x"))
	var map_scroll_max := float(atlas.get("map_scroll_max_x"))
	var expected_map_scroll_max := maxf(0.0, world_map.size.x - map_viewport.size.x / world_map.scale.x)
	if not _check(is_zero_approx(map_scroll_min) and is_equal_approx(map_scroll_max, expected_map_scroll_max),
		"The map should expose the scroll range derived from its current responsive viewport."):
		return
	var current_scroll := float(atlas.get("map_scroll_x"))
	if not _check(current_scroll >= map_scroll_min and current_scroll <= map_scroll_max, "Pointer movement should keep map_scroll_x inside the authored range."):
		return
	await _drag_map(map_viewport, 1.0, touch_input)
	if not _check(is_equal_approx(float(atlas.get("map_scroll_x")), map_scroll_min), "Dragging past the western edge should clamp map_scroll_x to zero."):
		return
	await _drag_map(map_viewport, -1.0, touch_input)
	if not _check(is_equal_approx(float(atlas.get("map_scroll_x")), map_scroll_max), "Dragging past the eastern edge should clamp map_scroll_x to 600."):
		return

	# Select each destination through its real pin hit area. Pending destinations
	# update the fixed postcard but never switch the scene.
	var intro_selected := await _select_pin(atlas, map_viewport, postcard, launch_button, &"intro", intro_pin, main_menu, touch_input)
	if not intro_selected:
		return
	if not _check_pin_title(intro_pin, "Change can be scary..."):
		return
	if not _check_postcard_copy(postcard, "Change can be scary...", "...but it doesn't always have to be."):
		return
	var intro_join := postcard.get_node_or_null("JoinByIPButton") as Button
	if not _check(not launch_button.disabled and intro_join != null and not intro_join.visible, "Intro should offer Play without Join by IP."):
		return
	var lake_selected := await _select_pin(atlas, map_viewport, postcard, launch_button, &"lake", lake_pin, main_menu, touch_input)
	if not lake_selected:
		return
	if not _check_pin_title(lake_pin, "We fear what we cannot see..."):
		return
	if not _check_postcard_copy(postcard, "We fear what we cannot see...", "...but beneath the surface lies a world of wonder."):
		return
	if not await _check_focus_berry_interactions(atlas, postcard, launch_button, false):
		return
	var lake_tip_screen: Vector2 = atlas.call("get_pin_tip_screen", &"lake")
	var lake_tip_local := map_viewport.get_global_transform_with_canvas().affine_inverse() * lake_tip_screen
	if not _check(float(atlas.get("map_scroll_x")) == map_scroll_min and lake_tip_local.distance_to(Vector2(145.0, 496.0)) < 0.1, "LakePin should reveal at its west-lake anchor (145, 496)."):
		return
	var first_steps_selected := await _select_pin(atlas, map_viewport, postcard, launch_button, &"first_steps", first_steps_pin, main_menu, touch_input)
	if not first_steps_selected:
		return
	if not _check_pending_cta(postcard, launch_button, &"first_steps"):
		return
	var rooftop_selected := await _select_pin(atlas, map_viewport, postcard, launch_button, &"rooftop_gym", rooftop_pin, main_menu, touch_input)
	if not rooftop_selected:
		return
	if not _check(not launch_button.disabled and not str(postcard.get("availability_label")).is_empty(), "Rooftop Gym should be the available destination."):
		return
	var rooftop_join := postcard.get_node_or_null("JoinByIPButton") as BaseButton
	if not _check(rooftop_join != null and rooftop_join.visible, "Rooftop Gym should offer Join by IP."):
		return
	# Launch the solo Intro home through its postcard and exercise a fresh title entry.
	if not await _select_pin(atlas, map_viewport, postcard, launch_button, &"intro", intro_pin, main_menu, touch_input):
		return
	if not await _check_atlas_launch_failure_recovery(main_menu, atlas, postcard, launch_button):
		return
	var launch_scene_changes := [0]
	var on_launch_scene_changed := func() -> void:
		launch_scene_changes[0] += 1
	scene_changed.connect(on_launch_scene_changed)
	var postcard_start_x := postcard.position.x
	var postcard_max_x := postcard_start_x
	var cloud_cover_seen := false
	_click(_center(launch_button), touch_input)
	_click(_center(launch_button), touch_input)
	var launch_deadline := Time.get_ticks_msec() + SCENE_LOAD_TIMEOUT_MSEC
	while Time.get_ticks_msec() < launch_deadline:
		await process_frame
		if is_instance_valid(postcard):
			postcard_max_x = maxf(postcard_max_x, postcard.position.x)
		cloud_cover_seen = cloud_cover_seen or root.get_node_or_null("AtlasCloudTransition") != null
		if current_scene != null and current_scene != main_menu \
				and current_scene.scene_file_path == INTRO_SCENE_PATH:
			break
	if not await _wait_for_scene(INTRO_SCENE_PATH):
		scene_changed.disconnect(on_launch_scene_changed)
		_fail("Intro Play should launch the solo home level.")
		return
	for _frame in range(180):
		if root.get_node_or_null("AtlasCloudTransition") == null \
				and root.get_node_or_null("TransitionRevealOwner") == null:
			break
		await process_frame
	scene_changed.disconnect(on_launch_scene_changed)
	if not _check(launch_scene_changes[0] == 1, "Two postcard activations during one launch should change scenes only once."):
		return
	if not _check(postcard_max_x > postcard_start_x + 80.0, "Launching should slide the postcard out of the atlas before the scene changes."):
		return
	if not _check(cloud_cover_seen, "A successful atlas launch should add its cloud cover to the root during the transition."):
		return
	if not _check(root.get_node_or_null("AtlasCloudTransition") == null and root.get_node_or_null("TransitionRevealOwner") == null,
		"The cloud cover and reveal owner should be freed after the transition completes."):
		return
	if not _check(not is_instance_valid(main_menu) or not main_menu.is_inside_tree(),
		"A successful launch should free the old title and atlas scene tree."):
		return
	if change_scene_to_file(TITLE_SCENE_PATH) != OK:
		_fail("Could not reenter the title after the Intro route.")
		return
	await scene_changed
	main_menu = current_scene
	play = main_menu.get_node("ArtworkCanvas/TitleControls/PlayButton")
	_click(_center(play), touch_input)
	await create_timer(0.5).timeout
	# Return to the title with controller Cancel, then reopen with keyboard confirm.
	_gamepad_button(JOY_BUTTON_B)
	await create_timer(0.5).timeout
	if not _check(main_menu.get_node_or_null("AtlasPreview") == null and play.is_visible_in_tree() and play.has_focus(), "Atlas Back should return to focused title Play."):
		return
	_action(&"ui_accept", true)
	_action(&"ui_accept", false)
	await create_timer(0.5).timeout
	atlas = main_menu.get_node_or_null("AtlasPreview") as Control
	if not _check(atlas != null and atlas.is_visible_in_tree(), "Keyboard confirm should reopen the atlas from title Play."):
		return
	map_viewport = atlas.get_node_or_null("DesignCanvas/MapViewport") as Control
	world_map = atlas.get_node_or_null("DesignCanvas/MapViewport/WorldMap") as Control
	postcard = atlas.get_node_or_null("DesignCanvas/Postcard") as Control
	launch_button = postcard.get_node_or_null("LaunchButton") as BaseButton if postcard != null else null
	first_steps_pin = world_map.get_node_or_null("FirstStepsPin") as BaseButton if world_map != null else null
	intro_pin = world_map.get_node_or_null("IntroPin") as BaseButton if world_map != null else null
	lake_pin = world_map.get_node_or_null("LakePin") as BaseButton if world_map != null else null
	rooftop_pin = world_map.get_node_or_null("RooftopGymPin") as BaseButton if world_map != null else null
	var practice_pin := world_map.get_node_or_null("CharacterPracticePin") as BaseButton if world_map != null else null
	if not _check(map_viewport != null and launch_button != null and first_steps_pin != null and intro_pin != null and lake_pin != null and rooftop_pin != null and practice_pin != null, "The reopened atlas should restore its map and all destination controls."):
		return

	# The New Chibi pin sits between Rooftop and Valley on the downward route.
	_gamepad_axis(JOY_AXIS_LEFT_X, 1.0)
	await process_frame
	var rooftop_focus := root.gui_get_focus_owner()
	if not _check(rooftop_focus == rooftop_pin, "Controller stick right should focus default Rooftop Gym from Back."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_Y, 1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == practice_pin
			and StringName(atlas.get("selected_destination_id")) == &"character_practice"
			and not launch_button.disabled,
		"Controller stick down should navigate from Rooftop to New Chibi."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_Y, 1.0)
	await process_frame
	var valley_focus := root.gui_get_focus_owner()
	if not _check(valley_focus == first_steps_pin
			and StringName(atlas.get("selected_destination_id")) == &"first_steps"
			and launch_button.disabled and launch_button.get_node("LaunchLabel").text == "Coming soon",
		"Controller stick down should reach the retired Valley postcard without enabling Play."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_Y, -1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == practice_pin
			and StringName(atlas.get("selected_destination_id")) == &"character_practice",
		"Controller stick up from Valley should reach New Chibi."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_Y, -1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == rooftop_pin
			and StringName(atlas.get("selected_destination_id")) == &"rooftop_gym",
		"Controller stick up from New Chibi should reach Rooftop Gym."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_X, -1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == intro_pin
			and StringName(atlas.get("selected_destination_id")) == &"intro"
			and not launch_button.disabled,
		"Controller stick left from Rooftop Gym should reach the playable Intro postcard."):
		return
	if not _check(current_scene == main_menu, "Controller pin selection must not launch Rooftop Gym."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_Y, -1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == rooftop_pin
			and StringName(atlas.get("selected_destination_id")) == &"rooftop_gym"
			and not launch_button.disabled,
		"Controller stick up from Intro should restore the playable Rooftop postcard."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_X, 1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == launch_button, "Rooftop Gym focus navigation should reach postcard Play."):
		return
	_gamepad_button(JOY_BUTTON_A)
	var rooftop_opened := await _wait_for_scene(ROOFTOP_SCENE_PATH)
	if not rooftop_opened:
		_fail("Postcard Play should launch Rooftop Gym.")
		return

	for _frame in range(180):
		if root.get_node_or_null("AtlasCloudTransition") == null and root.get_node_or_null("TransitionRevealOwner") == null:
			break
		await process_frame

	if OS.get_cmdline_user_args().has("--legacy-gym"):
		var runner := current_scene.get_node_or_null("ChibiRunner") as ParkourController
		var rooftop_gym := current_scene as RooftopGymController
		if not _check(runner != null and runner.touch_hud != null and rooftop_gym != null, "Rooftop Gym should provide its controller, playable runner, and HUD."):
			return
		var lan := root.get_node_or_null("ColonyLan") as LanRuntime
		if not _check(lan != null and not lan.is_guest() and not lan.is_host()
				and lan.hosting_state == LanRuntime.HOSTING_SOLO and lan.current_region_id == &"rooftop_gym",
				"Opening Rooftop Gym from the Atlas should start solo with no LAN listener."):
			return
		if not await _verify_gameplay_wheel_zoom(runner, touch_input, "Rooftop Gym"):
			return
		if not await _verify_expressions_access(runner, touch_input, "Rooftop Gym"):
			return
		if not await _verify_gameplay_menu_shortcuts(runner.touch_hud, touch_input, "Rooftop Gym"):
			return
		if not await _verify_inventory_flow(runner, touch_input):
			return
		if not await _verify_rooftop_debug_shortcuts(runner, rooftop_gym):
			return
		if review_layouts and not await _review_gameplay_layouts(runner.touch_hud, "Rooftop Gym"):
			return
		_action(&"ui_cancel", true)
		await process_frame
		_action(&"ui_cancel", false)
		if not await _wait_for_pause_capture(runner.touch_hud, "Rooftop Gym"):
			return
		var resume := runner.touch_hud.find_child("ResumeButton", true, false) as BaseButton
		if not _check(paused and resume != null, "Pause should open the journal with a Resume button."):
			return
		_click(_center(resume), touch_input)
		await process_frame
		if not _check(not paused and not runner.touch_hud.menu_open, "Resume should return input to Rooftop Gym."):
			return

		_action(&"ui_cancel", true)
		await process_frame
		_action(&"ui_cancel", false)
		if not await _wait_for_pause_capture(runner.touch_hud, "Rooftop Map"):
			return
		if not await _verify_rooftop_map(runner.touch_hud, runner, rooftop_gym, touch_input):
			return
		_action(&"ui_cancel", true)
		await process_frame
		_action(&"ui_cancel", false)
		if not await _wait_for_pause_capture(runner.touch_hud, "Rooftop Map review"):
			return
		if not _check(paused and runner.touch_hud.menu_open, "The map travel route should leave the gym ready to reopen its pause journal."):
			return
		if not await _verify_pause_pages(runner.touch_hud, touch_input):
			return
		var options_tab := runner.touch_hud.find_child("OptionsTabButton", true, false) as BaseButton
		if not _check(options_tab != null and options_tab.is_visible_in_tree(), "The paused journal should show Options."):
			return
		_click(_center(options_tab), touch_input)
		await process_frame
		var quit_button := runner.touch_hud.find_child("QuitToMainMenuButton", true, false) as Button
		if not _check(quit_button != null and quit_button.is_visible_in_tree() and quit_button.text == "Quit to Main Menu", "Options should show Quit to Main Menu."):
			return
		if touch_input:
			_click(_center(quit_button), true)
		else:
			options_tab.grab_focus()
			_action(&"ui_down", true)
			_action(&"ui_down", false)
			_gamepad_button(JOY_BUTTON_DPAD_RIGHT)
			for step in 3:
				_action(&"ui_focus_next", true)
				_action(&"ui_focus_next", false)
			await process_frame
			if not _check(quit_button.has_focus(), "Options navigation should reach Quit to Main Menu from the active page."):
				return
			_gamepad_button(JOY_BUTTON_A)

	else:
		if not await _verify_adaptive_rooftop_flow(touch_input):
			return

	if not await _wait_for_scene(TITLE_SCENE_PATH):
		_fail("Quit to Main Menu should return to the title.")
		return
	if not OS.get_cmdline_user_args().has("--legacy-gym"):
		await create_timer(0.5).timeout
		var returned_atlas := current_scene.get_node_or_null("AtlasPreview") as Control
		if not _check(returned_atlas != null and returned_atlas.is_visible_in_tree()
				and StringName(returned_atlas.get("selected_destination_id")) == &"rooftop_gym",
				"Returning from Adaptive restores the Rooftop Atlas selection."):
			return
		var replay := returned_atlas.get_node_or_null("DesignCanvas/Postcard/LaunchButton") as BaseButton
		if not _check(replay != null, "The returned Atlas offers Play."):
			return
		replay.grab_focus()
		replay.pressed.emit()
		if not await _wait_for_scene(ROOFTOP_SCENE_PATH):
			_fail("Adaptive Rooftop Gym should be playable again.")
			return
		await create_timer(0.5).timeout
		unload_current_scene()
		print("PASS: Title, Atlas, Adaptive pause, Gear, map travel, return and replay")
		quit(0)
		return
	play = current_scene.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if not _check(not paused and play != null and play.has_focus(), "The title should be unpaused with Play focused."):
		return
	if not await _verify_reopened_settings(current_scene, settings, touch_input):
		return
	play.grab_focus()
	_click(_center(play), touch_input)
	await create_timer(0.5).timeout
	launch_button = current_scene.get_node_or_null("AtlasPreview/DesignCanvas/Postcard/LaunchButton") as BaseButton
	if not _check(launch_button != null and launch_button.is_visible_in_tree(), "Play should reopen the Atlas after quitting a level."):
		return
	if review_layouts:
		if not await _resize_for_review(LANDSCAPE_SIZES["fold5-inner"]):
			return
		if not _check_controls_fit([launch_button], "Fold5 inner Atlas replay"):
			return
	_click(_center(launch_button), touch_input)
	if not await _wait_for_scene(ROOFTOP_SCENE_PATH):
		_fail("A level should be playable after quitting to the title.")
		return

	await create_timer(0.5).timeout
	unload_current_scene()
	# Let the audio mixer release level playback on its own clock.
	var settle_until := Time.get_ticks_msec() + 350
	while Time.get_ticks_msec() < settle_until:
		await process_frame
	print("PASS: Title, Rooftop default, Valley Coming soon, Intro solo, Lake pending, Rooftop launch, pause/resume, Gear and hotbar, quit to title and replay")
	quit(0)


func _verify_adaptive_rooftop_flow(touch_input: bool) -> bool:
	var gym := current_scene as RooftopGymController
	var session := current_scene.get_node_or_null("AdaptiveSession")
	var player := current_scene.get_node_or_null("Player") as ChibiPlayer
	if not _check(gym != null and gym.is_adaptive_gym() and session != null and player != null,
			"Rooftop Gym should open its Adaptive player and session by default."):
		return false
	var journal := session.get("_journal") as Control
	if not _check(journal != null, "Adaptive Gym should provide its pause journal."):
		return false
	_key_event(KEY_ESCAPE, true)
	_key_event(KEY_ESCAPE, false)
	await process_frame
	var resume := journal.find_child("ResumeButton", true, false) as BaseButton
	if not _check(paused and resume != null and resume.is_visible_in_tree(), "Adaptive pause opens Resume."):
		return false
	_click(_center(resume), touch_input)
	await process_frame
	if not _check(not paused, "Adaptive Resume restores gameplay."):
		return false
	_key_event(KEY_ESCAPE, true)
	_key_event(KEY_ESCAPE, false)
	await process_frame
	var gear_tab := journal.find_child("GearTabButton", true, false) as BaseButton
	if not _check(gear_tab != null and gear_tab.is_visible_in_tree(), "Adaptive journal offers Gear."):
		return false
	_click(_center(gear_tab), touch_input)
	await process_frame
	var map_tab := journal.find_child("MapTabButton", true, false) as BaseButton
	if not _check(map_tab != null, "Adaptive journal offers Map."):
		return false
	_click(_center(map_tab), touch_input)
	await process_frame
	var pin := journal.find_child("MapWaypointPin_climb_tower", true, false) as BaseButton
	var travel := journal.find_child("MapTravelButton", true, false) as BaseButton
	if not _check(pin != null and travel != null, "Adaptive map offers tower travel."):
		return false
	pin.pressed.emit()
	await process_frame
	travel.pressed.emit()
	await physics_frame
	await process_frame
	if not _check(not paused and player.chibi.global_position.distance_to(gym.to_global(gym.zone_spawns[2])) < 1.0,
			"Adaptive map travel resumes at the tower."):
		return false
	_key_event(KEY_ESCAPE, true)
	_key_event(KEY_ESCAPE, false)
	await process_frame
	var options := journal.find_child("OptionsTabButton", true, false) as BaseButton
	if not _check(options != null and options.is_visible_in_tree(), "Adaptive journal offers Options."):
		return false
	_click(_center(options), touch_input)
	await process_frame
	var quit_button := journal.find_child("ReturnToAtlasButton", true, false) as BaseButton
	if not _check(quit_button != null and quit_button.is_visible_in_tree(), "Adaptive journal offers return to Atlas."):
		return false
	quit_button.pressed.emit()
	return true


func _verify_title_options(menu: Node, touch_input: bool) -> bool:
	var opener := menu.get_node("ArtworkCanvas/TitleControls/OptionsButton") as BaseButton
	_click(_center(opener), touch_input)
	await process_frame
	await process_frame
	var options := menu.get_node_or_null("Options") as Control
	if not _check(options != null, "Title Options should open."):
		return false
	var book_art := options.get_node("Book/Background") as TextureRect
	if not _check(book_art.texture == OptionsContent.book_art(touch_input), "Title Options should use the shared book for its layout."):
		return false
	var audio := options.find_child("AudioSectionButton", true, false) as Button
	var camera := options.find_child("CameraSectionButton", true, false) as Button
	var graphics := options.find_child("GraphicsSectionButton", true, false) as Button
	if not _check(audio.has_focus() and audio.accessibility_description == "Current section"
			and camera.is_visible_in_tree() and graphics.is_visible_in_tree(),
			"Title Options should open on Audio and show Camera and Graphics in its index."):
		return false
	_gamepad_button(JOY_BUTTON_DPAD_RIGHT)
	var master := options.find_child("MasterVolumeSlider", true, false) as HSlider
	if not _check(master.has_focus(), "Right from the Audio index should focus Master Volume."):
		return false
	var master_bus := AudioServer.get_bus_index(&"Master")
	var starts_muted := OS.has_feature("editor") or OS.is_debug_build()
	var starting_volume := 0.0 if starts_muted else 1.0
	if not _check(is_equal_approx(master.value, starting_volume)
			and AudioServer.is_bus_mute(master_bus) == starts_muted,
			"Fresh Options should show and apply the startup volume for the current build."):
		return false
	master.value = 0.45
	_key_event(KEY_LEFT, true)
	_key_event(KEY_LEFT, false)
	if not _check(is_equal_approx(master.value, 0.44)
			and not AudioServer.is_bus_mute(master_bus)
			and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(master_bus)), 0.44),
			"Left should adjust the focused slider, and raising it should make audio audible."):
		return false
	var profile := "title-" + _input_layout(touch_input)
	if not await _capture_layout(profile, "audio"):
		return false

	_click(_center(camera), touch_input)
	await process_frame
	var sensitivity := options.find_child("SensitivitySlider", true, false) as HSlider
	var invert := options.find_child("InvertYToggle", true, false) as Button
	sensitivity.value = 1.25
	_click(_center(invert), touch_input)
	var guide_button := options.find_child("ViewControlsButton", true, false) as Button
	if not await _capture_layout(profile, "camera"):
		return false
	_click(_center(guide_button), touch_input)
	await process_frame
	await process_frame
	var guide := options.find_child("ControlsGuide", true, false) as Control
	var close := guide.find_child("CloseControlsGuideButton", true, false) as Button
	if not _check(close.has_focus(), "Title View Controls should focus its Back action."):
		return false
	if not await _capture_layout(profile, "view-controls"):
		return false
	_action(&"ui_cancel", true)
	_action(&"ui_cancel", false)
	await process_frame
	if not _check(guide_button.has_focus() and not guide.visible and options.visible,
			"Back should only dismiss View Controls and return focus to its opener."):
		return false

	_click(_center(graphics), touch_input)
	await process_frame
	var medium := options.find_child("QualityMediumButton", true, false) as Button
	_click(_center(medium), touch_input)
	if not await _capture_layout(profile, "graphics"):
		return false
	var back := options.find_child("BackButton", true, false) as Button
	_click(_center(back), touch_input)
	await process_frame
	return _check(opener.has_focus() and opener.is_visible_in_tree(), "Title Back should restore Options focus.")


func _verify_reopened_settings(menu: Node, settings: SettingsStore, touch_input: bool) -> bool:
	settings.settings_path_override = settings.settings_path_override
	var opener := menu.get_node("ArtworkCanvas/TitleControls/OptionsButton") as BaseButton
	_click(_center(opener), touch_input)
	await process_frame
	var options := menu.get_node("Options") as Control
	var master := options.find_child("MasterVolumeSlider", true, false) as HSlider
	if not _check(is_equal_approx(master.value, 0.65), "The saved Pause volume should load in Title."):
		return false
	_click(_center(options.find_child("BackButton", true, false) as Button), touch_input)
	await process_frame
	return _check(opener.has_focus(), "Reopened Options should return focus to its Title opener.")


func _input_layout(touch_input: bool) -> String:
	return "touch" if touch_input else "desktop"


func _wait_for_pause_capture(hud: TouchControlsHUD, context: String) -> bool:
	for _frame in range(12):
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
		await process_frame
		var resume := hud.find_child("ResumeButton", true, false) as BaseButton
		if paused and hud.menu_open and resume != null and resume.is_visible_in_tree():
			return true
	return _check(false, "%s pause journal should be visible after its backdrop capture." % context)


func _verify_rooftop_debug_shortcuts(runner: ParkourController, gym: RooftopGymController) -> bool:
	# Start far enough from every legacy destination to catch a hidden Rooftop
	# Shift+1–5 poll while leaving the shared First Steps developer actions alone.
	var start_position := gym.to_global(Vector3(3.0, 0.1, 6.0))
	runner.reset_for_respawn(start_position)
	for _frame in range(8):
		await physics_frame
	var stable_position := runner.global_position
	if not _check(stable_position.distance_to(gym.to_global(gym.zone_spawns[0])) > 2.0,
			"The legacy-key regression should start away from the first Rooftop arrival."):
		return false
	var legacy_keys: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]
	for index in legacy_keys.size():
		var key: Key = legacy_keys[index]
		_key_event(key, true, false, false, true)
		await process_frame
		await physics_frame
		_key_event(key, false, false, false, true)
		await process_frame
		await physics_frame
		if not _check(not paused and runner.global_position.distance_to(stable_position) < 0.25,
				"Shift+%d should leave Chibi in place in Rooftop Gym." % (index + 1)):
			return false
	return true


func _check_map_surface(map: LevelMapView, scene_path: String) -> bool:
	var geometry := map.get_map_geometry()
	var surface := map.find_child("MapSurface", true, false) as TextureRect
	if not _check(geometry != null and geometry.mesh != null and geometry.mesh.get_surface_count() > 0
			and geometry.resource_path == LevelMapGeometry.path_for_scene(scene_path)
			and geometry.bounds_xz.has_area() and surface != null and surface.size.x > 0.0
			and surface.size.y > 0.0,
			"The journal should bind generated mesh geometry with level-local bounds for %s." % scene_path):
		return false
	var bounds := geometry.bounds_xz
	if not _check(map.world_position_to_map_position(Vector3(bounds.position.x, 0.0, bounds.position.y)).is_zero_approx()
			and map.world_position_to_map_position(Vector3(bounds.end.x, 0.0, bounds.end.y)).is_equal_approx(Vector2.ONE),
			"The overhead camera and pin projection should put −Z at the top of the map."):
		return false
	if DisplayServer.get_name() == "headless":
		return true
	var texture := surface.texture as ViewportTexture
	var image := texture.get_image() if texture != null else null
	if not _check(image != null and not image.is_empty(), "The map mesh should render into an isolated viewport texture."):
		return false
	var colors := {}
	for row in 12:
		for column in 12:
			var pixel := image.get_pixel(floori((column + 0.5) * image.get_width() / 12.0),
				floori((row + 0.5) * image.get_height() / 12.0))
			if pixel.a > 0.5:
				colors[pixel.to_rgba32()] = true
	return _check(colors.size() >= 4, "The cached viewport should contain shaded map faces in several colors.")


func _verify_rooftop_map(
	hud: TouchControlsHUD,
	runner: ParkourController,
	gym: RooftopGymController,
	touch_input: bool
) -> bool:
	if not _check(paused and hud.menu_open, "The Rooftop map should open inside the paused journal."):
		return false
	var map_tab := hud.find_child("MapTabButton", true, false) as BaseButton
	var resume := hud.find_child("ResumeButton", true, false) as BaseButton
	if not _check(map_tab != null and resume != null, "The paused Rooftop journal should keep Map and Resume controls."):
		return false
	_click(_center(map_tab), touch_input)
	await process_frame
	var journal := map_tab.get_parent().get_parent() as Control
	var map := journal.get_node_or_null("DesignCanvas/LevelMapContent") as LevelMapView
	var map_viewport := map.find_child("MapViewport", true, false) as Control if map != null else null
	var world_map := map_viewport.find_child("WorldMap", true, false) as Control if map_viewport != null else null
	var map_heading := map.find_child("MapHeading", true, false) as Label if map != null else null
	var selection_card := map.find_child("MapSelectionCard", true, false) as Control if map != null else null
	var selected_label := map.find_child("MapSelectedWaypointLabel", true, false) as Label if map != null else null
	var travel_button := map.find_child("MapTravelButton", true, false) as BaseButton if map != null else null
	var zoom_label := map.find_child("MapZoomLabel", true, false) as Label if map != null else null
	var zoom_slider := map.find_child("MapZoomSlider", true, false) as VSlider if map != null else null
	var map_tooltip := map.find_child("MapWaypointTooltip", true, false) as Control if map != null else null
	var map_tooltip_label := map.find_child("MapWaypointTooltipLabel", true, false) as Label if map != null else null
	var player_marker := world_map.find_child("MapCharacterMarker_local_player", true, false) as Button if world_map != null else null
	var player_portrait := player_marker.get_node_or_null("Portrait") as TextureRect if player_marker != null else null
	var cloud_cover := map.find_child("MapCloudCover", true, false) as Control if map != null else null
	var book_crease := map.find_child("MapBookCrease", true, false) as Control if map != null else null
	var map_surface := world_map.find_child("MapSurface", true, false) as TextureRect if world_map != null else null
	if not _check(map != null and map.is_visible_in_tree()
			and map_viewport != null and world_map != null and map_surface != null
			and map_heading != null and map_heading.text == "Rooftop Gym"
			and selection_card != null and selected_label != null
			and travel_button != null and zoom_label != null and zoom_slider != null
			and map_tooltip != null and map_tooltip_label != null and cloud_cover != null
			and book_crease != null,
			"Rooftop Map should show its two-page render, zoom slider, waypoint overlays, and Travel action."):
		return false
	if not _check(map_viewport.clip_contents and map_viewport.size.x > 0.0 and map_viewport.size.y > 0.0
			and world_map.is_visible_in_tree() and world_map.size.x > 0.0 and world_map.size.y > 0.0,
			"The overhead map should render inside a nonempty clipped viewport."):
		return false
	var player_marker_snapshot := gym.get_map_character_marker()
	var marker_visibility := player_marker.visible if player_marker != null else false
	var marker_focus_mode := player_marker.focus_mode if player_marker != null else Control.FOCUS_NONE
	var marker_accessible_name := player_marker.accessibility_name if player_marker != null else "<missing>"
	var marker_map_id: Variant = player_marker.get_meta("map_marker_id", "<missing>") if player_marker != null else "<missing>"
	if not _check(player_marker != null and player_portrait != null
			and player_marker.visible and player_marker.focus_mode == Control.FOCUS_ALL
			and player_marker.accessibility_name == MAP_TEST_CHARACTER_NAME
			and player_marker.get_meta("map_marker_id", &"") == &"local_player",
			"The map should bind the local character's saved name to a focusable portrait marker (button=%s, visible=%s, focus=%d, name=%s, marker_id=%s, provider_name=%s, provider_base=%s)."
			% [player_marker != null, marker_visibility, marker_focus_mode, marker_accessible_name,
				str(marker_map_id), str(player_marker_snapshot.get("display_name", "<missing>")),
				str(player_marker_snapshot.get("appearance", {}).get("base", "<missing>"))]):
		return false
	for _frame in range(4):
		await process_frame
	var runner_binder := runner.get_node_or_null("ChibiRigBinder") as ChibiRigBinder
	var resolved_appearance: Dictionary = runner_binder.resolved_appearance_record if runner_binder != null else {}
	var resolved_hair_color: Color = resolved_appearance.get("colors", {}).get("hair", Color.TRANSPARENT)
	var current_local_position := gym.to_local(runner.global_position)
	var expected_player_map_position: Vector2 = map.call("world_position_to_map_position", current_local_position)
	var player_map_position: Vector2 = map.call("get_local_marker_map_position", &"local_player")
	var player_marker_center := Vector2(map.call("get_local_marker_screen_position", &"local_player"))
	var player_anchor_screen := Vector2(map.call("map_to_screen", expected_player_map_position))
	var nearest_waypoint: Dictionary = {}
	var nearest_waypoint_distance := INF
	for waypoint: Dictionary in gym.get_map_waypoints():
		var distance := current_local_position.distance_to(Vector3(waypoint.get("position", Vector3.ZERO)))
		if distance < nearest_waypoint_distance:
			nearest_waypoint = waypoint
			nearest_waypoint_distance = distance
	var player_portrait_image := player_portrait.texture.get_image() if player_portrait.texture != null else null
	var portrait_loaded := DisplayServer.get_name() == "headless" \
		or (player_portrait_image != null and not player_portrait_image.is_empty())
	var portrait_rendered_when_available := DisplayServer.get_name() == "headless" or player_portrait.texture != null
	if not _check(runner_binder != null
			and runner_binder.character_display_name == MAP_TEST_CHARACTER_NAME
			and resolved_appearance.get("base", "") == "jade"
			and resolved_appearance.get("styles", {}).get("hair", "") == "shaun"
			and resolved_hair_color.is_equal_approx(Color("#33809b"))
			and portrait_rendered_when_available,
			"The portrait should render Juniper from the actual in-level resolved appearance using the cached Atlas thumbnail path."):
		return false
	if not _check(player_map_position.distance_to(expected_player_map_position) < 0.001
			and player_marker_center.x >= 0.0 and player_marker_center.y >= 0.0
			and portrait_loaded,
			"The local marker should retain the runner's exact projected map position and render its face portrait when graphics are available."):
		return false
	if nearest_waypoint_distance < 0.05:
		var overlapping_pin := world_map.find_child(
			"MapWaypointPin_%s" % StringName(nearest_waypoint.get("id", &"")), true, false
		) as Control
		var player_leader := world_map.find_child("MapCharacterMarkerLeader", true, false) as Line2D
		if not _check(overlapping_pin != null
				and not _viewport_rect(player_marker).intersects(_viewport_rect(overlapping_pin))
				and player_marker_center.distance_to(player_anchor_screen) > 4.0
				and player_leader != null and player_leader.is_visible_in_tree()
				and _viewport_rect(map_viewport).encloses(_viewport_rect(player_marker)),
				"At an overlapping arrival the portrait should move aside, retain its true position with a leader, and remain inside the clipped map beside the reachable waypoint."):
			return false
	var marker_position_before_reveal := runner.global_position
	if touch_input:
		_click(_center(player_marker), true)
	else:
		await _move_mouse_to(_center(player_marker))
	await process_frame
	if not _check(map_tooltip.is_visible_in_tree()
			and map_tooltip_label.text == MAP_TEST_CHARACTER_NAME
			and _viewport_rect(map_viewport).encloses(_viewport_rect(map_tooltip))
			and not _viewport_rect(map_tooltip).intersects(_viewport_rect(player_marker))
			and player_portrait.visible and portrait_loaded
			and StringName(map.call("get_selected_map_waypoint_id")).is_empty()
			and paused and runner.global_position.distance_to(marker_position_before_reveal) < 0.05,
			"Tapping or hovering the portrait should reveal Juniper without selecting a waypoint, travelling, or resuming play."):
		return false
	if not await _capture_layout(_input_layout(touch_input), "rooftop-map-player-name"):
		return false
	player_marker.grab_focus()
	await process_frame
	if not _check(root.gui_get_focus_owner() == player_marker
			and map_tooltip.is_visible_in_tree() and map_tooltip_label.text == MAP_TEST_CHARACTER_NAME
			and StringName(map.call("get_selected_map_waypoint_id")).is_empty()
			and runner.global_position.distance_to(marker_position_before_reveal) < 0.05,
			"Keyboard focus on the portrait should also reveal Juniper and leave the runner in place."):
		return false
	map_tab.grab_focus()
	if not touch_input:
		await _move_mouse_to(_center(map_heading))
	else:
		var blank_map_tap := map_viewport.get_global_transform_with_canvas() * Vector2(14.0, 14.0)
		_click(blank_map_tap, true)
	await process_frame
	if touch_input and not _check(not map_tooltip.is_visible_in_tree()
			and StringName(map.call("get_selected_map_waypoint_id")).is_empty()
			and paused and runner.global_position.distance_to(marker_position_before_reveal) < 0.05,
			"A blank map tap should dismiss the character name without selecting or travelling."):
		return false
	if not _check_map_surface(map, gym.scene_file_path):
		return false
	var map_rect := _viewport_rect(map_viewport)
	var resume_rect := _viewport_rect(resume)
	var map_tab_rect := _viewport_rect(map_tab)
	var heading_rect := _viewport_rect(map_heading)
	var cloud_rect := _viewport_rect(cloud_cover)
	var crease_rect := _viewport_rect(book_crease)
	var crease_x := crease_rect.get_center().x
	if not _check(SAFE_AREA.view_bounds(root).grow(2.0).encloses(map_rect)
			and not map_rect.intersects(resume_rect) and not map_rect.intersects(map_tab_rect)
			and map_rect.position.x < crease_x and map_rect.end.x > crease_x
			and heading_rect.get_center().x < crease_x and heading_rect.end.y < map_rect.position.y
			and cloud_cover.is_visible_in_tree() and cloud_rect.encloses(map_rect),
			"The two-page map should sit below its left-page title, span the crease, keep cloud margins, and fit above fixed tabs and Resume (%s)." % map_rect):
		return false
	if not _check(zoom_slider.focus_mode == Control.FOCUS_ALL
			and is_equal_approx(zoom_slider.min_value, 1.0)
			and is_equal_approx(zoom_slider.max_value, 1.6)
			and is_equal_approx(zoom_slider.value, 1.0)
			and zoom_label.text == "100%"
			and map_tooltip.get_parent() != null
			and not map_tooltip.is_visible_in_tree()
			and not selection_card.is_visible_in_tree()
			and StringName(map.call("get_selected_map_waypoint_id")).is_empty()
			and travel_button.disabled,
			"The opening map should show 100% in its slider, keep its hover tooltip and selection card hidden, and leave Travel disabled."):
		return false
	var waypoints: Array[Dictionary] = gym.get_map_waypoints()
	if not _check(waypoints.size() == ROOFTOP_MAP_IDS.size()
			and gym.zone_spawns.size() == ROOFTOP_MAP_IDS.size(),
			"The Rooftop map should expose all five existing practice arrivals."):
		return false
	var waypoints_by_id: Dictionary = {}
	for index in waypoints.size():
		var waypoint: Dictionary = waypoints[index]
		var id := StringName(waypoint.get("id", &""))
		var expected_label := String(ROOFTOP_MAP_LABELS.get(id, ""))
		if not _check(id == ROOFTOP_MAP_IDS[index]
				and String(waypoint.get("label", "")) == expected_label
				and Vector3(waypoint.get("position", Vector3.ZERO)).is_equal_approx(gym.zone_spawns[index]),
				"Rooftop waypoint %d should preserve its stable name and original arrival point." % (index + 1)):
			return false
		waypoints_by_id[id] = waypoint
	var climb_tower := gym.get_node_or_null("ClimbTower") as Node3D
	var climb_waypoint: Dictionary = waypoints_by_id.get(&"climb_tower", {})
	if not _check(climb_tower != null and not climb_waypoint.is_empty()
			and String(climb_waypoint.get("label", "")) == "Climb Tower",
		"The Climb Tower waypoint should target the existing rooftop tower."):
		return false
	var tower_approach_local: Vector3 = climb_tower.to_local(
		gym.to_global(Vector3(climb_waypoint.get("position", Vector3.ZERO)))
	)
	if not _check(absf(tower_approach_local.x) < 0.5
			and tower_approach_local.z > 3.0
			and is_equal_approx(tower_approach_local.y, 0.1),
		"Climb Tower travel should arrive on open roof south of the tower, clear of its masonry base."):
		return false
	var marker_screen_sizes: Dictionary = {}
	for id in ROOFTOP_MAP_IDS:
		var pin := world_map.find_child("MapWaypointPin_%s" % id, true, false) as BaseButton
		var marker_ring := pin.get_node_or_null("PinRing") as Control if pin != null else null
		var marker_dot := pin.get_node_or_null("PinDot") as Control if pin != null else null
		var pin_body := pin.get_node_or_null("PinBody") as Polygon2D if pin != null else null
		var pin_outline := pin.get_node_or_null("PinOutline") as Line2D if pin != null else null
		if not _check(pin != null and pin.is_visible_in_tree()
				and pin.focus_mode == Control.FOCUS_ALL
				and pin.accessibility_name == String(ROOFTOP_MAP_LABELS[id])
				and marker_ring != null and marker_dot != null and pin_body != null and pin_outline != null
				and marker_ring.is_visible_in_tree() and marker_dot.is_visible_in_tree()
				and not pin_body.visible and not pin_outline.visible
				and _viewport_rect(map_viewport).encloses(_viewport_rect(pin)),
				"The unselected %s marker should show a small dot and ring, keep its accessible name, and remain inside the two-page map." % id):
			return false
		var ring_style := marker_ring.get_theme_stylebox("panel") as StyleBoxFlat
		var dot_style := marker_dot.get_theme_stylebox("panel") as StyleBoxFlat
		if not _check(ring_style != null and dot_style != null
				and dot_style.bg_color.is_equal_approx(Color("#dc8f9e"))
				and ring_style.border_color.a < 1.0,
				"The resting %s dot-and-ring marker should use the faded journal pink." % id):
			return false
		marker_screen_sizes[id] = {
			"ring": _viewport_rect(marker_ring).size,
			"dot": _viewport_rect(marker_dot).size,
		}
	marker_screen_sizes["player"] = {"badge": _viewport_rect(player_marker).size}
	if not _check_rooftop_map_pin_alignment(map, map_viewport, waypoints, "Opening view"):
		return false
	if not await _capture_layout(_input_layout(touch_input), "rooftop-map-no-selection"):
		return false

	# Controller confirmation selects a destination without accepting Travel.
	var initial_position := runner.global_position
	var flow_pin := world_map.find_child("MapWaypointPin_flow", true, false) as BaseButton
	map_tab.grab_focus()
	_action(&"ui_down", true)
	_action(&"ui_down", false)
	await process_frame
	if not _check(root.gui_get_focus_owner() == flow_pin,
			"Down from the Map tab should focus the first physical Rooftop pin."):
		return false
	map_tab.grab_focus()
	_action(&"ui_focus_next", true)
	_action(&"ui_focus_next", false)
	await process_frame
	if not _check(root.gui_get_focus_owner() == flow_pin,
			"Tab from the Map tab should focus the first physical Rooftop pin."):
		return false
	_gamepad_button(JOY_BUTTON_A)
	await process_frame
	if not _check(StringName(map.call("get_selected_map_waypoint_id")) == &"flow"
			and selected_label.text.contains(String(ROOFTOP_MAP_LABELS[&"flow"]))
			and not travel_button.disabled and paused and current_scene == gym
			and selection_card.is_visible_in_tree()
			and runner.global_position.distance_to(initial_position) < 0.05,
			"Confirming Flow should select and name it without resuming or moving Chibi."):
		return false
	var focus_outline := zoom_slider.find_child("MapZoomSliderFocusOutline", true, false) as Control
	var focus_targets: Array[Control] = []
	for id in ROOFTOP_MAP_IDS.slice(1):
		focus_targets.append(world_map.find_child("MapWaypointPin_%s" % id, true, false) as Control)
	focus_targets.append(player_marker)
	focus_targets.append(zoom_slider)
	focus_targets.append(travel_button)
	focus_targets.append(resume)
	for target in focus_targets:
		_action(&"ui_focus_next", true)
		_action(&"ui_focus_next", false)
		await process_frame
		if not _check(root.gui_get_focus_owner() == target,
				"Keyboard focus should continue from the selected pin through every marker, the zoom slider, Travel, and Resume (expected %s, got %s)."
				% [target.name, str(root.gui_get_focus_owner().name) if root.gui_get_focus_owner() != null else "<none>"]):
			return false
		if target == zoom_slider and not _check(focus_outline != null and focus_outline.is_visible_in_tree(),
				"The zoom slider should show its visible keyboard focus cue."):
			return false
	if not _check(focus_outline != null and not focus_outline.is_visible_in_tree()
			and zoom_slider.accessibility_name == "Map zoom"
			and not zoom_slider.accessibility_description.is_empty(),
			"The focused slider should expose its accessible name and description, then clear its focus cue when focus moves on."):
		return false
	zoom_slider.grab_focus()
	var keyboard_zoom_start := zoom_slider.value
	_action(&"ui_up", true)
	_action(&"ui_up", false)
	await process_frame
	if not _check(zoom_slider.has_focus() and zoom_slider.value > keyboard_zoom_start
			and is_equal_approx(float(map.call("get_map_zoom")), zoom_slider.value),
			"A focused vertical slider should respond to keyboard input and keep its displayed zoom synchronized."):
		return false
	_action(&"ui_down", true)
	_action(&"ui_down", false)
	await process_frame
	if not _check(is_equal_approx(zoom_slider.value, 1.0)
			and is_equal_approx(float(map.call("get_map_zoom")), 1.0),
			"Keyboard zoom should return the slider to 100%."):
		return false
	map_tab.grab_focus()
	await process_frame
	_click(_center(flow_pin), touch_input)
	await process_frame
	if not _check(StringName(map.call("get_selected_map_waypoint_id")) == &"flow"
			and selection_card.is_visible_in_tree()
			and selected_label.text == String(ROOFTOP_MAP_LABELS[&"flow"])
			and paused and runner.global_position.distance_to(initial_position) < 0.05,
			"A pin tap should select the waypoint without traveling by itself."):
		return false
	if touch_input:
		_click(_center(player_marker), true)
	else:
		await _move_mouse_to(_center(player_marker))
	await process_frame
	if not _check(StringName(map.call("get_selected_map_waypoint_id")) == &"flow"
			and selected_label.text == String(ROOFTOP_MAP_LABELS[&"flow"])
			and not travel_button.disabled and map_tooltip.is_visible_in_tree()
			and map_tooltip_label.text == MAP_TEST_CHARACTER_NAME
			and paused and runner.global_position.distance_to(initial_position) < 0.05,
			"Revealing the character name beside a selected Flow pin should preserve the waypoint selection and its Travel action."):
		return false
	var flow_card_rect := _viewport_rect(selection_card)
	var flow_slider_rect := _viewport_rect(zoom_slider)
	if not _check(flow_card_rect.encloses(_viewport_rect(selected_label))
			and flow_card_rect.encloses(_viewport_rect(travel_button))
			and not flow_card_rect.intersects(flow_slider_rect)
			and SAFE_AREA.view_bounds(root).grow(2.0).encloses(flow_slider_rect),
			"The selected-area card should fit its name and Travel beside the reachable zoom slider."):
		return false

	# Drag the real vertical slider endpoints through desktop or touch input. The
	# map must zoom without taking the drag as a pan or changing the selection.
	var slider_anchor_before := Vector2(map.call("map_to_screen", Vector2(0.5, 0.5)))
	await _drag_vertical_slider(zoom_slider, true, touch_input, 91)
	if not _check(is_equal_approx(float(map.call("get_map_zoom")), 1.6)
			and is_equal_approx(zoom_slider.value, 1.6) and zoom_label.text == "160%"
			and StringName(map.call("get_selected_map_waypoint_id")) == &"flow"
			and Vector2(map.call("map_to_screen", Vector2(0.5, 0.5))).distance_to(slider_anchor_before) < 2.0
			and paused and travel_button.is_visible_in_tree(),
			"Dragging the zoom slider to its maximum should update the map around its center without panning, selecting, or traveling (zoom %.2f, slider %.2f, selected %s, scroll %.2f/%.2f)."
			% [float(map.call("get_map_zoom")), zoom_slider.value,
				String(map.call("get_selected_map_waypoint_id")),
				float(map.get("map_scroll_x")), float(map.get("map_scroll_y"))]):
		return false
	if not _check_rooftop_marker_screen_sizes(world_map, marker_screen_sizes, "Slider zoom"):
		return false
	await _drag_vertical_slider(zoom_slider, false, touch_input, 91)
	if not _check(is_equal_approx(float(map.call("get_map_zoom")), 1.0)
			and is_equal_approx(zoom_slider.value, 1.0) and zoom_label.text == "100%"
			and StringName(map.call("get_selected_map_waypoint_id")) == &"flow"
			and paused and runner.global_position.distance_to(initial_position) < 0.05,
			"Dragging the zoom slider back to its minimum should restore the whole-map view and keep Flow selected."):
		return false

	var opening_zoom := float(map.call("get_map_zoom"))
	if not _check(is_equal_approx(opening_zoom, 1.0), "Rooftop Map should open at its whole-rooftop 1× scale."):
		return false
	await _send_wheel_zoom(_center(selection_card), true)
	if not _check(is_equal_approx(float(map.call("get_map_zoom")), opening_zoom),
			"Wheel input over the selection parchment should not become a map gesture."):
		return false
	if touch_input:
		var card_scroll_before := Vector2(float(map.get("map_scroll_x")), float(map.get("map_scroll_y")))
		await _pinch_map(selection_card, Vector2(selection_card.size.x * 0.5, 27.0), 9.0, 28.0, 87, 88)
		if not _check(is_equal_approx(float(map.call("get_map_zoom")), opening_zoom)
				and Vector2(float(map.get("map_scroll_x")), float(map.get("map_scroll_y"))).distance_to(card_scroll_before) < 0.05
				and StringName(map.call("get_selected_map_waypoint_id")) == &"flow"
				and paused and runner.global_position.distance_to(initial_position) < 0.05,
				"A two-finger gesture starting on the selection card should stay with the card and never become a map pinch or Travel action."):
			return false
	var map_fixed_rect := map_rect
	var tab_fixed_rect := map_tab_rect
	var resume_fixed_rect := resume_rect
	var card_fixed_rect := _viewport_rect(selection_card)
	var slider_fixed_rect := _viewport_rect(zoom_slider)
	var zoom_fixed_rect := _viewport_rect(zoom_label)
	var midpoint_local := map_viewport.size * Vector2(0.52, 0.5)
	var midpoint_screen := map_viewport.get_global_transform_with_canvas() * midpoint_local
	var start_radius := minf(60.0, map_viewport.size.x * 0.12)
	var end_radius := map_viewport.size.x * 0.38
	var anchor_local := world_map.get_global_transform_with_canvas().affine_inverse() * midpoint_screen
	var anchor_normalized := (anchor_local - map_surface.position) / map_surface.size
	var pinch_midpoint_delta := Vector2(24.0, 12.0)
	if touch_input:
		await _pinch_map(map_viewport, midpoint_local, start_radius, end_radius, 71, 72, false, pinch_midpoint_delta)
	else:
		await _send_wheel_zoom(midpoint_screen, true)
	var expected_anchor := midpoint_screen
	if touch_input:
		expected_anchor = map_viewport.get_global_transform_with_canvas() * (midpoint_local + pinch_midpoint_delta)
	if not _check(float(map.call("get_map_zoom")) > 1.0
			and float(map.call("get_map_zoom")) <= 1.6
			and is_equal_approx(zoom_slider.value, float(map.call("get_map_zoom")))
			and zoom_label.text == "%d%%" % roundi(float(map.call("get_map_zoom")) * 100.0)
			and map.call("map_to_screen", anchor_normalized).distance_to(expected_anchor) < 2.0,
			"Wheel or pinch should update the visible zoom controls and anchor the rooftop point to the cursor or moving midpoint."):
		return false
	if not touch_input:
		for _step in range(32):
			if is_equal_approx(float(map.call("get_map_zoom")), 1.6):
				break
			await _send_wheel_zoom(midpoint_screen, true)
	if not _check(is_equal_approx(float(map.call("get_map_zoom")), 1.6)
			and is_equal_approx(zoom_slider.value, 1.6) and zoom_label.text == "160%",
			"Rooftop Map should stop at the Atlas-matched 1.6× close-up limit."):
		return false
	if not _check_rooftop_marker_screen_sizes(world_map, marker_screen_sizes, "Wheel/pinch zoom"):
		return false
	if not _check(float(map.get("map_scroll_max_x")) > 0.0
			and float(map.get("map_scroll_max_y")) > 0.0,
			"The close-up rooftop map should expose bounded horizontal and vertical panning."):
		return false
	if not await _capture_layout(_input_layout(touch_input), "rooftop-map-1_6x"):
		return false
	if not _check_rooftop_map_pin_alignment(map, map_viewport, waypoints, "Close-up view"):
		return false

	# A gesture that starts on another pin must pan or zoom without selecting it.
	var gesture_pin := _nearest_visible_rooftop_pin(map_viewport, ROOFTOP_MAP_IDS.slice(1))
	if not _check(gesture_pin != null, "A nonselected Rooftop pin should remain available for gesture-cancellation coverage."):
		return false
	if touch_input:
		var pin_local := map_viewport.get_global_transform_with_canvas().affine_inverse() * _center(gesture_pin)
		var pinch_radius := minf(30.0, minf(pin_local.x * 0.75, (map_viewport.size.x - pin_local.x) * 0.25))
		if not _check(pinch_radius > 8.0, "The touch-layout test pin should have room for a two-finger gesture."):
			return false
		await _pinch_map(map_viewport, pin_local + Vector2(pinch_radius, 0.0), pinch_radius, pinch_radius * 1.8, 75, 76)
		if not _check(StringName(map.call("get_selected_map_waypoint_id")) == &"flow"
				and paused and runner.global_position.distance_to(initial_position) < 0.05,
				"A pinch that begins on an unselected Rooftop pin should cancel its pending press."):
			return false
	var pan_pin := _nearest_visible_rooftop_pin(map_viewport, ROOFTOP_MAP_IDS.slice(1))
	if not _check(pan_pin != null, "A nonselected Rooftop pin should remain available for a swipe."):
		return false
	var scroll_before_drag := Vector2(float(map.get("map_scroll_x")), float(map.get("map_scroll_y")))
	var scroll_middle_x := (float(map.get("map_scroll_min_x")) + float(map.get("map_scroll_max_x"))) * 0.5
	var drag_delta := Vector2(-map_viewport.size.x * 0.3 if float(map.get("map_scroll_x")) <= scroll_middle_x else map_viewport.size.x * 0.3, 0.0)
	await _drag_pointer(_center(pan_pin), drag_delta, touch_input)
	var scroll_after_drag := Vector2(float(map.get("map_scroll_x")), float(map.get("map_scroll_y")))
	var selected_after_drag := StringName(map.call("get_selected_map_waypoint_id"))
	if not _check(scroll_after_drag.distance_to(scroll_before_drag) > 0.1
			and StringName(map.call("get_selected_map_waypoint_id")) == &"flow"
			and paused and runner.global_position.distance_to(initial_position) < 0.05,
			"Dragging or swiping from an unselected Rooftop pin should pan without selecting or traveling (scroll %s→%s; selected %s; delta %s)."
			% [scroll_before_drag, scroll_after_drag, selected_after_drag, drag_delta]):
		return false
	if touch_input:
		await _pinch_map(map_viewport, midpoint_local, end_radius, start_radius, 77, 78)
	else:
		for _step in range(32):
			if is_equal_approx(float(map.call("get_map_zoom")), 1.0):
				break
			await _send_wheel_zoom(midpoint_screen, false)
	if not _check(is_equal_approx(float(map.call("get_map_zoom")), 1.0),
			"Wheel or pinch zoom should return Rooftop Map to its 1× opening scale."):
		return false
	if not _check(is_equal_approx(float(map.get("map_scroll_x")), float(map.get("map_scroll_min_x")))
			and is_equal_approx(float(map.get("map_scroll_y")), float(map.get("map_scroll_min_y"))),
			"Returning to 1× should restore the whole-rooftop pan origin."):
		return false
	if not _check(_rect_matches(_viewport_rect(map_viewport), map_fixed_rect)
			and _rect_matches(_viewport_rect(map_tab), tab_fixed_rect)
			and _rect_matches(_viewport_rect(resume), resume_fixed_rect)
			and _rect_matches(_viewport_rect(selection_card), card_fixed_rect)
			and _rect_matches(_viewport_rect(zoom_slider), slider_fixed_rect)
			and _rect_matches(_viewport_rect(zoom_label), zoom_fixed_rect),
			"Zoom and pan should leave the selection card, slider, tabs, and Resume anchored."):
		return false

	# Use real map gestures to reach all four edges; every pin stays aligned to
	# its projected rooftop coordinate even while clipped and panned.
	if touch_input:
		await _pinch_map(map_viewport, midpoint_local, start_radius, end_radius, 79, 80)
	else:
		for _step in range(32):
			if is_equal_approx(float(map.call("get_map_zoom")), 1.6):
				break
			await _send_wheel_zoom(midpoint_screen, true)
	var min_x := float(map.get("map_scroll_min_x"))
	var max_x := float(map.get("map_scroll_max_x"))
	var min_y := float(map.get("map_scroll_min_y"))
	var max_y := float(map.get("map_scroll_max_y"))
	if not await _pan_map_to_bound(map, map_viewport, &"x", min_x, touch_input):
		return false
	if not await _pan_map_to_bound(map, map_viewport, &"x", max_x, touch_input):
		return false
	if not await _pan_map_to_bound(map, map_viewport, &"y", max_y, touch_input):
		return false
	if not await _pan_map_to_bound(map, map_viewport, &"y", min_y, touch_input):
		return false
	if not _check_rooftop_map_pin_alignment(map, map_viewport, waypoints, "Panned view"):
		return false
	if not touch_input:
		await _move_mouse_to(_center(map_heading))
	if not await _capture_layout(_input_layout(touch_input), "rooftop-map-panned-close-up"):
		return false
	if not _check(_rect_matches(_viewport_rect(map_viewport), map_fixed_rect)
			and _rect_matches(_viewport_rect(map_tab), tab_fixed_rect)
			and _rect_matches(_viewport_rect(resume), resume_fixed_rect)
			and _rect_matches(_viewport_rect(selection_card), card_fixed_rect)
			and _rect_matches(_viewport_rect(zoom_slider), slider_fixed_rect)
			and _rect_matches(_viewport_rect(zoom_label), zoom_fixed_rect),
			"Bounded panning should clip the roof while the selection card, slider, tabs, and Resume stay fixed."):
		return false
	var clipped_pin := _first_clipped_rooftop_pin(map_viewport, ROOFTOP_MAP_IDS.slice(1))
	if not _check(clipped_pin != null, "An edge-panned close-up should clip at least one unselected Rooftop pin for tooltip coverage."):
		return false
	var clipped_id := StringName(clipped_pin.get_meta("waypoint_id", &""))
	var focus_before := root.gui_get_focus_owner()
	if focus_before == clipped_pin:
		map_tab.grab_focus()
		await process_frame
		focus_before = root.gui_get_focus_owner()
	var clipped_rect_before := _rect_in_control(map_viewport, clipped_pin)
	var scroll_before_focus := Vector2(float(map.get("map_scroll_x")), float(map.get("map_scroll_y")))
	clipped_pin.grab_focus()
	await process_frame
	if not touch_input:
		await _move_mouse_to(_center(clipped_pin))
		var edge_ring := clipped_pin.get_node_or_null("PinRing") as Control
		var edge_dot := clipped_pin.get_node_or_null("PinDot") as Control
		var edge_ring_style := edge_ring.get_theme_stylebox("panel") as StyleBoxFlat if edge_ring != null else null
		var edge_dot_style := edge_dot.get_theme_stylebox("panel") as StyleBoxFlat if edge_dot != null else null
		var edge_hover_owner := root.gui_get_hovered_control()
		var edge_ring_color := edge_ring_style.border_color if edge_ring_style != null else Color.TRANSPARENT
		var edge_dot_color := edge_dot_style.bg_color if edge_dot_style != null else Color.TRANSPARENT
		var edge_tooltip_rect := _viewport_rect(map_tooltip)
		if not _check(edge_hover_owner == clipped_pin
				and map_tooltip.is_visible_in_tree()
				and map_tooltip_label.text == String(ROOFTOP_MAP_LABELS[clipped_id])
				and _viewport_rect(map_viewport).encloses(edge_tooltip_rect)
				and edge_ring != null and edge_ring.is_visible_in_tree()
				and edge_dot != null and edge_dot.is_visible_in_tree()
				and edge_ring_style != null
				and Color(edge_ring_color.r, edge_ring_color.g, edge_ring_color.b).is_equal_approx(Color("#e83f5b"))
				and edge_dot_style != null and edge_dot_style.bg_color.is_equal_approx(Color("#e83f5b"))
				and StringName(map.call("get_selected_map_waypoint_id")) == &"flow"
				and paused and runner.global_position.distance_to(initial_position) < 0.05,
				"Edge hover should keep the ring and dot red, show one correctly named tooltip inside the map, and preserve the selection (hover %s; tooltip %s in %s; ring %s/%s; dot %s; selected %s)."
				% [str(edge_hover_owner.get_path()) if edge_hover_owner != null else "<none>",
					map_tooltip_label.text, edge_tooltip_rect, edge_ring.is_visible_in_tree() if edge_ring != null else false,
					edge_ring_color, edge_dot_color, StringName(map.call("get_selected_map_waypoint_id"))]):
			return false
	_gamepad_button(JOY_BUTTON_A)
	for _frame in range(8):
		await process_frame
	var clipped_pin_rect := _rect_in_control(map_viewport, clipped_pin)
	var scroll_after_focus := Vector2(float(map.get("map_scroll_x")), float(map.get("map_scroll_y")))
	if not _check(root.gui_get_focus_owner() == clipped_pin
			and Rect2(Vector2.ZERO, map_viewport.size).encloses(clipped_pin_rect)
			and scroll_after_focus.distance_to(scroll_before_focus) > 0.1
			and StringName(map.call("get_selected_map_waypoint_id")) == clipped_id
			and paused and runner.global_position.distance_to(initial_position) < 0.05,
			"Controller focus should reveal %s after zoom and pan (focus %s→%s; rect %s→%s; scroll %s→%s)."
			% [clipped_id,
				str(focus_before.get_path()) if focus_before != null else "<none>",
				str(root.gui_get_focus_owner().get_path()) if root.gui_get_focus_owner() != null else "<none>",
				clipped_rect_before, clipped_pin_rect, scroll_before_focus, scroll_after_focus]):
		return false
	if not _check_rooftop_map_pin_alignment(map, map_viewport, waypoints, "Focused view"):
		return false
	if touch_input:
		await _pinch_map(map_viewport, midpoint_local, end_radius, start_radius, 81, 82)
	else:
		for _step in range(32):
			if is_equal_approx(float(map.call("get_map_zoom")), 1.0):
				break
			await _send_wheel_zoom(midpoint_screen, false)
	if not _check(is_equal_approx(float(map.call("get_map_zoom")), 1.0)
			and is_equal_approx(float(map.get("map_scroll_x")), float(map.get("map_scroll_min_x")))
			and is_equal_approx(float(map.get("map_scroll_y")), float(map.get("map_scroll_min_y"))),
			"Rooftop Map should return to its opening scale and origin before Travel."):
		return false

	var swim_pin := world_map.find_child("MapWaypointPin_swim", true, false) as BaseButton
	var position_before_swim_select := runner.global_position
	_click(_center(swim_pin), touch_input)
	await process_frame
	var swim_body := swim_pin.find_child("PinBody", true, false) as Polygon2D
	var swim_ring := swim_pin.find_child("PinRing", true, false) as Control
	var swim_dot := swim_pin.find_child("PinDot", true, false) as Control
	if not _check(StringName(map.call("get_selected_map_waypoint_id")) == &"swim"
			and selected_label.text == String(ROOFTOP_MAP_LABELS[&"swim"])
			and selection_card.is_visible_in_tree() and not travel_button.disabled
			and swim_body != null and swim_body.visible
			and swim_ring != null and not swim_ring.is_visible_in_tree()
			and swim_dot != null and not swim_dot.is_visible_in_tree()
			and paused and runner.global_position.distance_to(position_before_swim_select) < 0.05,
			"Selecting Swim should immediately reveal its full name and single pin shape without traveling."):
		return false
	var swim_card_rect := _viewport_rect(selection_card)
	if not _check(swim_card_rect.encloses(_viewport_rect(selected_label))
			and swim_card_rect.encloses(_viewport_rect(travel_button))
			and not swim_card_rect.intersects(_viewport_rect(zoom_slider))
			and not swim_card_rect.intersects(_viewport_rect(resume)),
			"The Swim selection card should fit its label and Travel beside the slider and above Resume."):
		return false
	if touch_input:
		if not await _capture_layout(_input_layout(touch_input), "rooftop-map-selected"):
			return false
	else:
		var wall_run_pin := world_map.find_child("MapWaypointPin_wall_run", true, false) as BaseButton
		var wall_run_dot := wall_run_pin.find_child("PinDot", true, false) as Control
		await _move_mouse_to(_center(wall_run_pin))
		var wall_run_dot_style := wall_run_dot.get_theme_stylebox("panel") as StyleBoxFlat if wall_run_dot != null else null
		if not _check(root.gui_get_hovered_control() == wall_run_pin
				and StringName(map.call("get_selected_map_waypoint_id")) == &"swim"
				and selected_label.text == String(ROOFTOP_MAP_LABELS[&"swim"])
				and String(ROOFTOP_MAP_LABELS[&"wall_run"]) == map_tooltip_label.text
				and map_tooltip.is_visible_in_tree()
				and _viewport_rect(map_viewport).encloses(_viewport_rect(map_tooltip))
				and wall_run_dot_style != null
				and wall_run_dot_style.bg_color.is_equal_approx(Color("#e83f5b"))
				and paused and runner.global_position.distance_to(position_before_swim_select) < 0.05,
				"Hovering Wall-Run should show one red named tooltip inside the map while Swim stays selected."):
			return false
		if not await _capture_layout(_input_layout(touch_input), "rooftop-map-selected-hover-wall-run"):
			return false
		await _move_mouse_to(_center(map_heading))
		await process_frame
		if not _check(not map_tooltip.is_visible_in_tree(), "Moving away from Wall-Run should dismiss its tooltip."):
			return false

	for index in ROOFTOP_MAP_IDS.size():
		var id := ROOFTOP_MAP_IDS[index]
		var waypoint: Dictionary = waypoints_by_id[id]
		var pin := world_map.find_child("MapWaypointPin_%s" % id, true, false) as BaseButton
		var before_select := runner.global_position
		_click(_center(pin), touch_input)
		await process_frame
		if not _check(StringName(map.call("get_selected_map_waypoint_id")) == id
				and selected_label.text == String(waypoint["label"])
				and selection_card.is_visible_in_tree()
				and _viewport_rect(selection_card).encloses(_viewport_rect(selected_label))
				and _viewport_rect(selection_card).encloses(_viewport_rect(travel_button))
				and paused and current_scene == gym
				and runner.global_position.distance_to(before_select) < 0.05,
				"Selecting %s should fit its complete name in the card without traveling." % waypoint["label"]):
			return false
		if not _check(not travel_button.disabled, "Selecting %s should enable its explicit Travel action." % waypoint["label"]):
			return false
		var expected_camera_arm := runner.camera_ctrl.parkour_pcam.spring_length
		runner.camera_ctrl.parkour_pcam.spring_length = expected_camera_arm + 0.35
		if id == &"swim":
			pin.grab_focus()
			_action(&"ui_down", true)
			_action(&"ui_down", false)
			await process_frame
			if not _check(zoom_slider.has_focus(), "Down from Swim should focus the zoom slider before Travel."):
				return false
			_action(&"ui_right", true)
			_action(&"ui_right", false)
			await process_frame
			if not _check(travel_button.has_focus(), "Right from the zoom slider should focus the explicit Travel action."):
				return false
			_gamepad_button(JOY_BUTTON_A)
		else:
			_click(_center(travel_button), touch_input)
		for _frame in range(12):
			await process_frame
			await physics_frame
			if not paused and runner.global_position.distance_to(gym.to_global(Vector3(waypoint["position"]))) < 0.25:
				break
		for _settle in range(5):
			await process_frame
			await physics_frame
		var expected_arrival: Vector3 = gym.to_global(Vector3(waypoint["position"]))
		if not _check(not paused and not hud.menu_open and current_scene == gym
				and runner.global_position.distance_to(expected_arrival) < 0.3,
				"Travel to %s should resume play at its mapped Rooftop arrival." % waypoint["label"]):
			return false
		if id == &"climb_tower":
			var approach_local := climb_tower.to_local(runner.global_position)
			if not _check(runner.is_on_floor() and approach_local.z > 3.0
					and absf(approach_local.x) < 0.5,
				"Travel to Climb Tower should leave Chibi grounded on the clear south approach."):
				return false
		var camera_arm := runner.camera_ctrl.parkour_pcam.spring_length
		if not _check(absf(camera_arm - expected_camera_arm) < 0.03,
				"Travel to %s should restore the selected gameplay camera distance (got %.2f m, expected %.2f m)."
				% [waypoint["label"], camera_arm, expected_camera_arm]):
			return false
		if index < ROOFTOP_MAP_IDS.size() - 1:
			_key_event(KEY_M, true)
			_key_event(KEY_M, false)
			if not await _wait_for_pause_capture(hud, "Rooftop Map after travel"):
				return false
			for _frame in range(8):
				if map.is_visible_in_tree() and map_tab.has_focus():
					break
				await process_frame
			if not _check(paused and hud.menu_open and map.is_visible_in_tree() and map_tab.has_focus(),
					"M should reopen Rooftop Map focused on its tab after travel."):
				return false
			var expected_travel_map_position: Vector2 = map.call(
				"world_position_to_map_position", gym.to_local(runner.global_position)
			)
			var refreshed_player_map_position: Vector2 = map.call(
				"get_local_marker_map_position", &"local_player"
			)
			if not _check(refreshed_player_map_position.distance_to(expected_travel_map_position) < 0.001
					and player_marker.accessibility_name == MAP_TEST_CHARACTER_NAME,
					"Reopening Map after Travel should refresh the portrait to the runner's new arrival without changing the saved character name."):
				return false
	return _check(not paused and not hud.menu_open,
		"The fifth accepted map Travel should leave Rooftop Gym resumed.")


func _nearest_visible_rooftop_pin(map_viewport: Control, ids: Array) -> BaseButton:
	var viewport_bounds := Rect2(Vector2.ZERO, map_viewport.size)
	var transform := map_viewport.get_global_transform_with_canvas().affine_inverse()
	var overlay_rects: Array[Rect2] = []
	for overlay_name in ["MapSelectionCard", "MapZoomControl"]:
		var overlay := map_viewport.find_child(overlay_name, true, false) as Control
		if overlay != null and overlay.is_visible_in_tree():
			overlay_rects.append(_rect_in_control(map_viewport, overlay))
	var best_pin: BaseButton
	var best_distance := INF
	for id in ids:
		var world_map := map_viewport.find_child("WorldMap", true, false) as Control
		var pin := world_map.find_child("MapWaypointPin_%s" % id, true, false) as BaseButton if world_map != null else null
		if pin == null or not pin.is_visible_in_tree():
			continue
		var center_local: Vector2 = transform * _center(pin)
		if not viewport_bounds.has_point(center_local):
			continue
		var center_is_covered := false
		for overlay_rect in overlay_rects:
			if overlay_rect.has_point(center_local):
				center_is_covered = true
				break
		if center_is_covered:
			continue
		var distance := center_local.distance_to(map_viewport.size * 0.5)
		if distance < best_distance:
			best_pin = pin
			best_distance = distance
	return best_pin


func _first_clipped_rooftop_pin(map_viewport: Control, ids: Array) -> BaseButton:
	var world_map := map_viewport.find_child("WorldMap", true, false) as Control
	if world_map == null:
		return null
	var viewport_bounds := Rect2(Vector2.ZERO, map_viewport.size)
	for id in ids:
		var pin := world_map.find_child("MapWaypointPin_%s" % id, true, false) as BaseButton
		if pin != null and not viewport_bounds.encloses(_rect_in_control(map_viewport, pin)):
			return pin
	return null


func _rect_in_control(parent: Control, child: Control) -> Rect2:
	var relative_transform := parent.get_global_transform_with_canvas().affine_inverse() \
		* child.get_global_transform_with_canvas()
	return relative_transform * Rect2(Vector2.ZERO, child.size)


func _check_rooftop_map_pin_alignment(
	map: Control,
	map_viewport: Control,
	waypoints: Array[Dictionary],
	context: String
) -> bool:
	var clip_bounds := Rect2(Vector2.ZERO, map_viewport.size)
	var viewport_transform := map_viewport.get_global_transform_with_canvas().affine_inverse()
	for waypoint: Dictionary in waypoints:
		var id := StringName(waypoint["id"])
		var world_map := map_viewport.find_child("WorldMap", true, false) as Control
		var pin := world_map.find_child("MapWaypointPin_%s" % id, true, false) as BaseButton if world_map != null else null
		if not _check(pin != null, "%s should keep the %s waypoint button." % [context, id]):
			return false
		var normalized: Vector2 = map.call("get_waypoint_map_position", id)
		var projected_screen: Vector2 = map.call("map_to_screen", normalized)
		var pin_anchor_local := pin.size * 0.5
		var pin_anchor_screen: Vector2 = pin.get_global_transform_with_canvas() * pin_anchor_local
		var pin_local: Vector2 = viewport_transform * pin_anchor_screen
		var projected_arrival: Vector2 = map.call("world_position_to_map_position", Vector3(waypoint["position"]))
		var opening_pin_inside := context != "Opening view" or clip_bounds.has_point(pin_local)
		if not _check(projected_arrival.distance_to(normalized) < 0.001
				and normalized.x >= 0.0 and normalized.x <= 1.0
				and normalized.y >= 0.0 and normalized.y <= 1.0
				and opening_pin_inside
				and projected_screen.distance_to(pin_anchor_screen) < 1.5
				and Vector2(map.call("get_pin_tip_screen", id)).distance_to(pin_anchor_screen) < 1.5,
				"%s should keep the center of the %s marker on its projected arrival and inside the clipped map frame." % [context, id]):
			return false
	return true


func _check_rooftop_marker_screen_sizes(world_map: Control, opening_sizes: Dictionary, context: String) -> bool:
	for id in ROOFTOP_MAP_IDS:
		var pin := world_map.find_child("MapWaypointPin_%s" % id, true, false) as Control
		var ring := pin.get_node_or_null("PinRing") as Control if pin != null else null
		var dot := pin.get_node_or_null("PinDot") as Control if pin != null else null
		var initial: Dictionary = opening_sizes.get(id, {})
		if not _check(pin != null and ring != null and dot != null and initial.has("ring") and initial.has("dot"),
				"%s should keep both marker shapes for %s." % [context, id]):
			return false
		if not _check(_viewport_rect(ring).size.distance_to(Vector2(initial["ring"])) < 1.5
				and _viewport_rect(dot).size.distance_to(Vector2(initial["dot"])) < 1.5,
				"%s should keep the %s dot and ring the same screen size as the map zooms." % [context, id]):
			return false
	var player_marker := world_map.find_child("MapCharacterMarker_local_player", true, false) as Control
	var player_initial: Dictionary = opening_sizes.get("player", {})
	if not _check(player_marker != null and player_initial.has("badge"),
			"%s should keep the local portrait marker." % context):
		return false
	if player_marker.visible and not _check(
			_viewport_rect(player_marker).size.distance_to(Vector2(player_initial["badge"])) < 1.5,
			"%s should keep the portrait badge the same screen size as the map zooms." % context):
		return false
	return true


func _verify_pause_pages(hud: TouchControlsHUD, touch_input: bool) -> bool:
	var tabs: Array[BaseButton] = []
	for label in ["Gear", "Map", "Journal", "Options"]:
		tabs.append(hud.find_child(label + "TabButton", true, false) as BaseButton)
	var resume := hud.find_child("ResumeButton", true, false) as Button
	if not _check(not tabs.has(null) and resume != null, "The journal exposes four tabs and one Resume action."):
		return false
	var resume_rect := _viewport_rect(resume)
	var previous: BaseButton
	var page_names := ["GearContent", "LevelMapContent", "JournalContent", "SettingsPage"]
	var journal := tabs[0].get_parent().get_parent() as Control
	var book_art := journal.get_node("DesignCanvas/JournalArtwork") as TextureRect
	var journal_art := journal.get_node("DesignCanvas/JournalContent/JournalIllustration") as TextureRect
	var capture_names := ["gear", "map", "journal", "options"]
	for index in tabs.size():
		var tab := tabs[index]
		if previous != null and not _check(
				_center(previous).x < _center(tab).x
				and previous.get_node(previous.focus_neighbor_right) == tab
				and tab.get_node(tab.focus_neighbor_left) == previous,
				"Tab bounds and navigation follow Gear, Map, Journal, Options."):
			return false
		previous = tab
		_click(_center(tab), touch_input)
		await process_frame
		var page := hud.find_child(page_names[index], true, false) as Control
		if not _check(page != null and page.is_visible_in_tree()
				and tab.accessibility_description == "Current page"
				and _viewport_rect(resume) == resume_rect and resume.text == "Resume",
				"Each selected tab shows its own page and the same Resume action."):
			return false
		if not _check(book_art.texture == OptionsContent.book_art(touch_input)
				and journal_art.texture != null and journal_art.is_visible_in_tree() == (index == 2),
				"The shared book background and Journal illustration follow the active page."):
			return false
		if not await _capture_layout(_input_layout(touch_input), "journal-" + capture_names[index]):
			return false
	if not await _verify_stitched_options(hud, touch_input):
		return false
	var controls := hud.find_child("ViewControlsButton", true, false) as Button
	if not _check(controls != null and controls.is_visible_in_tree(), "Options reaches View Controls."):
		return false
	_click(_center(controls), touch_input)
	await process_frame
	await process_frame
	var close := journal.find_child("CloseControlsGuideButton", true, false) as Button
	if not _check(close != null and close.is_visible_in_tree() and close.has_focus(),
			"Opening View Controls gives its Back button focus."):
		return false
	_click(_center(close), touch_input)
	await process_frame
	await process_frame
	return _check(not close.is_visible_in_tree() and controls.has_focus() and paused,
		"Closing View Controls returns focus to Options and keeps the game paused.")


func _verify_map_reopen(hud: TouchControlsHUD, map: LevelMapView, level_name: String) -> bool:
	var surface := map.find_child("MapSurface", true, false) as TextureRect
	var original_texture := surface.texture
	var started := Time.get_ticks_usec()
	_key_event(KEY_M, true)
	_key_event(KEY_M, false)
	if not await _wait_for_pause_capture(hud, level_name + " Map reopen"):
		return false
	print("MAP_OPEN %s repeat_ms=%.2f" % [level_name, (Time.get_ticks_usec() - started) / 1000.0])
	if not _check(map.is_visible_in_tree() and surface.texture == original_texture
			and is_equal_approx(map.get_map_zoom(), 1.0),
			"Reopening %s should retain its map render and restore opening zoom." % level_name):
		return false
	_key_event(KEY_ESCAPE, true)
	_key_event(KEY_ESCAPE, false)
	await process_frame
	return _check(not paused and not hud.menu_open, "Esc should resume after reopening %s Map." % level_name)


func _verify_gameplay_menu_shortcuts(hud: TouchControlsHUD, touch_input: bool, level_name: String) -> bool:
	var keys: Array[Key] = [KEY_M, KEY_J, KEY_I]
	var labels := ["M", "J", "I"]
	var tab_names := ["MapTabButton", "JournalTabButton", "GearTabButton"]
	var page_names := ["LevelMapContent", "JournalContent", "GearContent"]
	for index in keys.size():
		if not _check(not paused and not hud.menu_open,
				"%s shortcut %s should start from closed gameplay." % [level_name, labels[index]]):
			return false
		var shortcut_started := Time.get_ticks_usec()
		_key_event(keys[index], true)
		_key_event(keys[index], false)
		var tab := hud.find_child(tab_names[index], true, false) as Button
		var page := hud.find_child(page_names[index], true, false) as Control
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
		for _frame in 8:
			if paused and hud.menu_open and tab != null and tab.has_focus():
				break
			await process_frame
		if not _check(paused and hud.menu_open and tab != null and tab.has_focus()
				and page != null and page.is_visible_in_tree(),
				"%s %s opens its journal page and focuses the matching tab." % [level_name, labels[index]]):
			return false
		if index == 0:
			print("MAP_OPEN %s first_ms=%.2f" % [level_name, (Time.get_ticks_usec() - shortcut_started) / 1000.0])
		if index == 2:
			var inventory_grid := hud.find_child("InventoryGrid", true, false) as Control
			if not _check(inventory_grid != null and inventory_grid.is_visible_in_tree()
					and inventory_grid.get_child_count() == 24,
					"%s I opens the 24-slot live inventory grid." % level_name):
				return false
		var resume := hud.find_child("ResumeButton", true, false) as Button
		if not _check(resume != null and resume.is_visible_in_tree(),
				"%s shortcut page keeps Resume available." % level_name):
			return false
		if level_name == "Rooftop Gym" and index == 0:
			var rooftop_map := page
			var map_viewport := rooftop_map.find_child("MapViewport", true, false) as Control
			if not _check(rooftop_map.has_method("get_map_zoom") and map_viewport != null
					and map_viewport.is_visible_in_tree(),
					"Direct M should open the visible Rooftop map viewport."):
				return false
			var map_center_local := map_viewport.size * 0.5
			var opening_map_zoom := float(rooftop_map.call("get_map_zoom"))
			if touch_input:
				await _pinch_map(map_viewport, map_center_local, 20.0, 32.0, 95, 96)
			else:
				var map_center_screen := map_viewport.get_global_transform_with_canvas() * map_center_local
				await _send_wheel_zoom(map_center_screen, true)
			var direct_map_zoom := float(rooftop_map.call("get_map_zoom"))
			if not _check(direct_map_zoom > opening_map_zoom and direct_map_zoom > 1.0,
					"The direct M route should keep Rooftop map zoom active after the pause backdrop appears (%.2f→%.2f)."
					% [opening_map_zoom, direct_map_zoom]):
				return false
			if touch_input:
				await _pinch_map(map_viewport, map_center_local, 32.0, 20.0, 95, 96)
			else:
				for _step in range(8):
					if is_equal_approx(float(rooftop_map.call("get_map_zoom")), 1.0):
						break
					await _send_wheel_zoom(map_viewport.get_global_transform_with_canvas() * map_center_local, false)
			if not _check(is_equal_approx(float(rooftop_map.call("get_map_zoom")), 1.0),
					"The direct M map-interaction check should restore Rooftop to its 100% opening zoom."):
				return false
		if index == 1:
			_key_event(KEY_M, true)
			_key_event(KEY_M, false)
			await process_frame
			var map_page := hud.find_child(page_names[0], true, false) as Control
			if not _check(paused and hud.menu_open and page.is_visible_in_tree()
					and map_page != null and not map_page.is_visible_in_tree(),
					"%s ignores M while the Journal is paused." % level_name):
				return false
			_key_event(KEY_ESCAPE, true)
			_key_event(KEY_ESCAPE, false)
			await process_frame
			if not _check(not paused and not hud.menu_open,
					"%s Esc resumes after the paused key check." % level_name):
				return false
			continue
		_click(_center(resume), touch_input)
		await process_frame
		if not _check(not paused and not hud.menu_open,
				"%s Resume returns to gameplay after %s." % [level_name, labels[index]]):
			return false
		if index == 0 and not await _verify_map_reopen(hud, page as LevelMapView, level_name):
			return false

	_key_event(KEY_M, true, false, true)
	_key_event(KEY_M, false, false, true)
	await process_frame
	if not _check(not paused and not hud.menu_open,
			"%s ignores a modified Alt+M shortcut." % level_name):
		return false
	_key_event(KEY_J, true, true)
	_key_event(KEY_J, false)
	await process_frame
	if not _check(not paused and not hud.menu_open,
			"%s ignores a repeated J key event." % level_name):
		return false

	return true


func _verify_gameplay_wheel_zoom(runner: ParkourController, touch_input: bool, level_name: String) -> bool:
	var view := runner.camera_ctrl
	var camera := view.active_camera
	var orbit := view.parkour_pcam
	var cursor := root.get_visible_rect().get_center()
	var capture_name := level_name.to_snake_case() + "-gameplay-zoom-"
	if not _check(root.get_camera_3d() == camera
			and absf(orbit.spring_length - runner.config.base_arm_length) < 0.03,
		"%s should open at the authored gameplay camera distance." % level_name):
		return false
	if touch_input:
		await _send_wheel_zoom(cursor, true)
		await create_timer(0.25).timeout
		return _check(absf(orbit.spring_length - runner.config.base_arm_length) < 0.03,
			"%s should keep its usual distance in the touch layout." % level_name)
	if not await _capture_layout(_layout_capture_profile(), capture_name + "default"):
		return false
	for _step in 16:
		await _send_wheel_zoom(cursor, true)
	await create_timer(1.4).timeout
	var near_arm := orbit.spring_length
	var near_distance := camera.global_position.distance_to(runner.global_position + orbit.follow_offset)
	if not _check(absf(near_arm - 1.9) < 0.02 and absf(near_distance - near_arm) < 0.15,
		"%s should stop at a clear 1.9 m close view (arm %.2f m, lens %.2f m)." % [level_name, near_arm, near_distance]):
		return false
	var hotbar := runner.touch_hud.get_node_or_null("HUDRoot/InventoryHotbarHUD") as Control
	if not _check(hotbar != null and camera.unproject_position(runner.global_position).y < _viewport_rect(hotbar).position.y,
		"%s should frame Chibi's feet above the hotbar at the close limit." % level_name):
		return false
	if not await _capture_layout(_layout_capture_profile(), capture_name + "near"):
		return false
	await _send_wheel_zoom(cursor, false)
	await create_timer(0.45).timeout
	if not _check(orbit.spring_length > near_arm + 0.02,
		"%s should move away from the close limit after one reverse wheel step." % level_name):
		return false
	for _step in 24:
		await _send_wheel_zoom(cursor, false)
	await create_timer(1.4).timeout
	var far_arm := orbit.spring_length
	var far_distance := camera.global_position.distance_to(runner.global_position + orbit.follow_offset)
	if not _check(absf(far_arm - 3.7) < 0.02 and far_distance > near_distance + 0.9,
		"%s should stop at a 3.7 m wide view (arm %.2f m, lens %.2f m)." % [level_name, far_arm, far_distance]):
		return false
	if not await _capture_layout(_layout_capture_profile(), capture_name + "far"):
		return false
	runner.touch_hud.set_menu_open(true)
	await process_frame
	await _send_wheel_zoom(cursor, true)
	runner.touch_hud.set_menu_open(false)
	await create_timer(0.45).timeout
	if not _check(absf(orbit.spring_length - far_arm) < 0.02,
		"%s should keep the selected zoom while the journal is open." % level_name):
		return false
	view.reset_after_teleport()
	await process_frame
	if not _check(absf(orbit.spring_length - far_arm) < 0.02,
		"%s should keep the selected zoom through a retry." % level_name):
		return false
	await _send_wheel_zoom(cursor, true)
	await create_timer(0.45).timeout
	print("%s gameplay zoom: near arm %.2f m, lens %.2f m; far arm %.2f m, lens %.2f m." % [
		level_name, near_arm, near_distance, far_arm, far_distance])
	if not _check(orbit.spring_length < far_arm - 0.05,
		"%s should move away from the far limit after one reverse wheel step." % level_name):
		return false
	var start := runner.global_position
	Input.action_press(&"move_forward")
	for _step in 24:
		await _send_wheel_zoom(cursor, false)
	for _frame in 12:
		await physics_frame
	Input.action_release(&"move_forward")
	var moved := runner.global_position.distance_to(start)
	var running_arm := orbit.spring_length
	runner.reset_for_respawn(start)
	view.reset_after_teleport()
	return _check(moved > 0.5 and running_arm > 3.4 and running_arm <= 3.7 + 0.001,
		"%s should zoom out within the same cap while Chibi runs (moved %.2f m, arm %.2f m)." % [
			level_name, moved, running_arm])


func _verify_expressions_access(runner: ParkourController, touch_input: bool, level_name: String) -> bool:
	var hud := runner.touch_hud
	var picker_nodes := hud.find_children("EmojiPicker", "", true, false)
	var scene_pickers := current_scene.find_children("EmojiPicker", "", true, false)
	var picker: Node = hud.find_child("EmojiPicker", true, false)
	var expressions_button := hud.find_child("Expressions", true, false) as Control
	if not _check(picker_nodes.size() == 1 and scene_pickers.size() == 1
			and picker != null and hud.is_ancestor_of(picker),
		"%s should have one Expressions picker owned by its shared local HUD." % level_name):
		return false
	if not _check(expressions_button != null
			and str(expressions_button.get("caption")) == "Expressions"
			and str(expressions_button.get("accessibility_name")).contains("Expressions"),
		"%s should expose the labeled Expressions touch target." % level_name):
		return false
	if touch_input:
		if not _check(expressions_button.is_visible_in_tree(),
			"%s should show the Expressions target in the landscape-touch layout." % level_name):
			return false
		_click(_center(expressions_button), true)
	else:
		_key_event(KEY_F, true)
		_key_event(KEY_F, false)
	await process_frame
	var popup := picker.find_child("ExpressionPicker", true, false) as Control
	if not _check(picker.call("is_open") and popup != null and popup.is_visible_in_tree()
			and not hud.menu_open and not paused,
		"%s should open the shared Expressions picker through %s." % [level_name, "the touch target" if touch_input else "the real F key"]):
		return false
	if not await _capture_layout(_input_layout(touch_input), "%s-expressions-open" % level_name.to_snake_case()):
		return false

	var face_mode := picker.find_child("FaceMode", true, false) as Button
	var expression := picker.find_child("Expression02", true, false) as Button
	if not _check(face_mode != null and expression != null,
		"%s picker should expose its Face output and expression choices." % level_name):
		return false
	_click(_center(face_mode), touch_input)
	await process_frame
	_click(_center(expression), touch_input)
	await process_frame
	var director := runner.get_node_or_null("ExpressionDirector")
	if not _check(not picker.call("is_open") and director != null
			and int(director.get("_face_index")) == 2
			and int(director.get("_cloud_index")) == -1,
		"%s Face selection should change the face only and return to gameplay." % level_name):
		return false

	if touch_input:
		_click(_center(expressions_button), true)
	else:
		_key_event(KEY_F, true)
		_key_event(KEY_F, false)
	await process_frame
	if not _check(picker.call("is_open"), "%s Expressions can be reopened after a choice." % level_name):
		return false
	var auto_button := picker.get("_auto_button") as Button
	if not _check(auto_button != null, "%s Expressions exposes its Auto action." % level_name):
		return false
	_click(_center(auto_button), touch_input)
	await process_frame
	if not _check(director.get("_face_index") == director.get("_automatic_face")
			and int(director.get("_cloud_index")) == -1,
		"%s Auto should release the picker choice and restore the current automatic face." % level_name):
		return false

	if touch_input:
		var safe_bounds := SAFE_AREA.view_bounds(root)
		var outside := safe_bounds.position + Vector2(14.0, 14.0)
		if popup.get_global_rect().has_point(outside):
			outside = safe_bounds.end - Vector2(14.0, 14.0)
		_click(outside, true)
	else:
		_key_event(KEY_F, true)
		_key_event(KEY_F, false)
	await process_frame
	if not _check(not picker.call("is_open") and not hud.menu_open and not paused
			and not runner.chibi_input.is_menu_open() and hud.is_processing_input()
			and not bool(picker.get("_game_input_suspended")),
		"%s close should return movement and camera input without opening Pause." % level_name):
		return false
	return true


func _verify_stitched_options(hud: TouchControlsHUD, touch_input: bool) -> bool:
	var audio := hud.find_child("AudioSectionButton", true, false) as Button
	var camera := hud.find_child("CameraSectionButton", true, false) as Button
	var graphics := hud.find_child("GraphicsSectionButton", true, false) as Button
	if not _check(audio != null and camera != null and graphics != null,
			"The journal should expose all three Options categories."):
		return false
	_click(_center(audio), touch_input)
	await process_frame
	var master := hud.find_child("MasterVolumeSlider", true, false) as HSlider
	if not _check(is_equal_approx(master.value, 0.44), "Pause Audio should display the Title value."):
		return false
	master.value = 0.65
	if not await _capture_layout("pause-" + _input_layout(touch_input), "audio"):
		return false
	var audio_seam := audio.get_node_or_null("StitchedBorder") as StitchedBorder
	var camera_seam := camera.get_node_or_null("StitchedBorder") as StitchedBorder
	var graphics_seam := graphics.get_node_or_null("StitchedBorder") as StitchedBorder
	if not _check(audio_seam != null and camera_seam != null and graphics_seam != null
			and (not touch_input or not audio_seam.is_highlighted())
			and audio.accessibility_description == "Current section",
			"Touch should select Audio with no residual navigation outline."):
		return false
	var motion := InputEventMouseMotion.new()
	motion.position = _center(camera)
	root.push_input(motion, true)
	await process_frame
	if not _check(camera_seam.is_highlighted() and audio.accessibility_description == "Current section",
			"Mouse hover should highlight Camera while keeping Audio selected."):
		return false
	audio.grab_focus()
	_gamepad_button(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	if not _check(camera.has_focus() and camera_seam.is_highlighted()
			and audio.accessibility_description == "Current section",
			"The D-pad should move plum focus to Camera while keeping Audio selected."):
		return false
	_key_event(KEY_DOWN, true)
	_key_event(KEY_DOWN, false)
	await process_frame
	if not _check(graphics.has_focus() and graphics_seam.is_highlighted()
			and audio.accessibility_description == "Current section",
			"Keyboard movement should highlight Graphics without selecting it."):
		return false
	_action(&"ui_accept", true)
	_action(&"ui_accept", false)
	await process_frame
	if not _check(graphics.accessibility_description == "Current section",
			"Activating Graphics should change the selected section."):
		return false
	var quality := hud.find_child("QualityMediumButton", true, false) as Button
	if not _check(quality.accessibility_description == "Current quality",
			"Pause Graphics should display the Title quality."):
		return false
	if not await _capture_layout("pause-" + _input_layout(touch_input), "graphics"):
		return false
	_click(_center(camera), touch_input)
	await process_frame
	var invert := hud.find_child("InvertYToggle", true, false) as Button
	var sensitivity := hud.find_child("SensitivitySlider", true, false) as HSlider
	if not _check(camera.accessibility_description == "Current section"
			and (not touch_input or not camera_seam.is_highlighted())
			and invert.button_pressed and is_equal_approx(sensitivity.value, 1.25),
			"Selecting Camera should show the settings changed from Title and clear touch focus."):
		return false
	return await _capture_layout("pause-" + _input_layout(touch_input), "camera")


func _verify_inventory_flow(runner: ParkourController, touch_input: bool) -> bool:
	var hud := runner.touch_hud
	var strawberry := preload("res://features/items/inventory/strawberry.tres")
	var pebble := preload("res://features/items/inventory/river_pebble.tres")
	runner.inventory.try_add(strawberry, 2)
	runner.inventory.try_add(pebble, 3)
	hud.set_menu_open(true)
	await process_frame
	var gear_tab := hud.find_child("GearTabButton", true, false) as BaseButton
	if not _check(gear_tab != null, "The pause journal should expose its Gear tab."):
		return false
	_click(_center(gear_tab), touch_input)
	await process_frame
	var inventory_grid := hud.find_child("InventoryGrid", true, false) as Control
	var assignment_slot := hud.find_child("GearHotbarSlot6", true, false) as InventorySlotButton
	var clear_shortcut := hud.find_child("ClearShortcutButton", true, false) as Button
	var snorkel := hud.find_child("EquipmentSlot1", true, false) as BaseButton
	var scarf := hud.find_child("EquipmentSlot0", true, false) as Button
	var last_hotbar_slot := hud.find_child("GearHotbarSlot6", true, false) as InventorySlotButton
	var equipment_title := hud.find_child("GearDetailsTitle", true, false) as Label
	if not _check(inventory_grid != null and inventory_grid.get_child_count() == 24
			and assignment_slot != null and clear_shortcut != null and snorkel != null and scarf != null
			and last_hotbar_slot != null and equipment_title != null,
			"Gear should show a 24-slot grid, shortcut assignment, explicit clear, and equipment."):
		return false
	var cell_size := inventory_grid.size / Vector2(6.0, 4.0)
	var first_cell := inventory_grid.get_child(0) as Control
	var sixth_cell := inventory_grid.get_child(5) as Control
	var next_row_cell := inventory_grid.get_child(6) as Control
	var final_cell := inventory_grid.get_child(23) as Control
	if not _check(first_cell.position == Vector2.ZERO
			and sixth_cell.position == Vector2(5.0 * cell_size.x, 0.0)
			and next_row_cell.position == Vector2(0.0, cell_size.y)
			and final_cell.position == Vector2(5.0 * cell_size.x, 3.0 * cell_size.y)
			and first_cell.size == cell_size - Vector2(3.0, 3.0),
			"Gear keeps the exact 6×4 inventory grid and 24 stack slots."):
		return false
	var gear_hotbar_buttons: Array[InventorySlotButton] = []
	for slot in PlayerHotbar.SLOT_COUNT:
		var button := hud.find_child("GearHotbarSlot%d" % (slot + 1), true, false) as InventorySlotButton
		if button != null:
			gear_hotbar_buttons.append(button)
	if not _check(gear_hotbar_buttons.size() == PlayerHotbar.SLOT_COUNT
			and gear_hotbar_buttons[5].slot_number == 6,
			"Gear shows six numbered assignment buttons in its existing left column."):
		return false
	var clear_page_rect := clear_shortcut.get_rect()
	var gear_page := clear_shortcut.get_parent() as Control
	if not _check(gear_page != null and clear_shortcut.size.y >= 40.0
			and clear_page_rect.position.x >= 0.0 and clear_page_rect.position.y >= 0.0
			and clear_page_rect.end.x <= gear_page.size.x and clear_page_rect.end.y <= gear_page.size.y,
			"The Clear action keeps a 42px tap target inside the illustrated Gear page."):
		return false
	var berry_item: Button
	var pebble_item: Button
	for child in inventory_grid.get_children():
		var item_id: StringName = child.get_meta("item_id", &"")
		if item_id == strawberry.id:
			berry_item = child as Button
		if item_id == pebble.id:
			pebble_item = child as Button
	if not _check(berry_item != null and pebble_item != null and berry_item.is_visible_in_tree()
			and pebble_item.is_visible_in_tree(), "Gear should display both owned items before assignment."):
		return false
	var berry_icon := berry_item.get_node("ItemIcon") as TextureRect
	var berry_count := berry_item.get_node("StackCount") as Label
	if not _check(berry_icon.texture != null and berry_count.text == "×2"
			and not _viewport_rect(berry_icon).intersects(_viewport_rect(berry_count)),
			"Inventory keeps each count readable and separate from the item illustration."):
		return false
	_click(_center(berry_item), touch_input)
	await process_frame
	_click(_center(assignment_slot), touch_input)
	await process_frame
	var hint := hud.find_child("InventoryHint", true, false) as Label
	if not _check(runner.hotbar.slots[5] == strawberry.id and pebble.id not in runner.hotbar.slots,
			"Gear assigns the item as a shortcut (slots %s, hint %s, item rect %s, shortcut rect %s)."
			% [runner.hotbar.slots, hint.text, berry_item.get_global_rect(), assignment_slot.get_global_rect()]):
		return false
	if not _check(assignment_slot.assignment_target and not assignment_slot.selected
			and clear_shortcut.accessibility_name == "Clear shortcut 6"
			and not clear_shortcut.disabled,
			"Gear separates the gold assignment target, active shortcut marker, and enabled Clear action."):
		return false
	_click(_center(assignment_slot), touch_input)
	await process_frame
	if not _check(runner.hotbar.slots[5] == strawberry.id and assignment_slot.assignment_target,
			"Choosing an occupied shortcut without a pending item only targets it for Clear."):
		return false
	_click(_center(berry_item), touch_input)
	await process_frame
	_click(_center(assignment_slot), touch_input)
	await process_frame
	if not _check(runner.hotbar.slots[5] == strawberry.id and runner.inventory.get_quantity(strawberry.id) == 2,
			"Reassigning the same item to the same shortcut does not clear it."):
		return false
	_click(_center(clear_shortcut), touch_input)
	await process_frame
	if not _check(runner.hotbar.slots[5].is_empty() and clear_shortcut.disabled
			and runner.inventory.get_quantity(strawberry.id) == 2,
			"The separate Clear action removes the shortcut and preserves the inventory stack."):
		return false
	if touch_input:
		_click(_center(snorkel), true)
	else:
		_click(_center(berry_item), false)
		await process_frame
		_click(_center(assignment_slot), false)
		await process_frame
		assignment_slot.grab_focus()
		_gamepad_button(JOY_BUTTON_DPAD_DOWN)
		await process_frame
		if not _check(clear_shortcut.has_focus(), "Controller navigation reaches occupied Clear below the shortcut row."):
			return false
		_gamepad_button(JOY_BUTTON_A)
		await process_frame
		if not _check(runner.hotbar.slots[5].is_empty() and assignment_slot.has_focus()
				and clear_shortcut.disabled and runner.inventory.get_quantity(strawberry.id) == 2,
				"Controller Clear removes the target, preserves inventory, and restores shortcut focus."):
			return false
		_gamepad_button(JOY_BUTTON_DPAD_DOWN)
		await process_frame
		if not _check(scarf.has_focus(), "Disabled Clear is skipped so Down reaches equipment."):
			return false
		_gamepad_button(JOY_BUTTON_DPAD_LEFT)
		await process_frame
		if not _check(last_hotbar_slot.has_focus(), "Equipment navigation returns left to the sixth shortcut."):
			return false
		_gamepad_button(JOY_BUTTON_DPAD_RIGHT)
		await process_frame
		_gamepad_button(JOY_BUTTON_DPAD_RIGHT)
		await process_frame
		if not _check(snorkel.has_focus(), "Slot six navigates horizontally through equipment without Clear in the row."):
			return false
		_gamepad_button(JOY_BUTTON_A)
	await process_frame
	if not _check(equipment_title.text == "Underwater Snorkel", "Chibi's equipment slot opens its inspection."):
		return false
	var hotbar_view := hud.get_node_or_null("HUDRoot/InventoryHotbarHUD") as Control
	if not _check(hotbar_view != null and not hotbar_view.visible,
			"The gameplay hotbar hides while Gear is open."):
		return false
	await _capture_inventory("gear", touch_input)
	var preview := hud.find_child("ScarfPreview", true, false) as Control
	var lantern := hud.find_child("EquipmentSlot2", true, false) as Button
	if not _check(preview != null and int(preview.get("_selected_item")) == 1 and
			lantern != null and lantern.icon != null and scarf != null and scarf.icon != null,
			"Gear has illustrated selectors and the snorkel swim preview is active."):
		return false
	_click(_center(lantern), touch_input)
	await process_frame
	var lamp := preview.find_child("PetalLanternPreview", true, false) as Node3D
	if not _check(equipment_title.text == "Lantern" and lamp != null and lamp.visible,
			"Lantern selection puts the petal lantern in Chibi's hand."):
		return false
	_click(_center(scarf), touch_input)
	await process_frame
	if not _check(equipment_title.text == "Peach Scarf" and bool(preview.get("_gliding")) and not lamp.visible,
			"Scarf selection switches to Chibi's gliding pose."):
		return false
	_click(_center(berry_item), touch_input)
	await process_frame
	_click(_center(assignment_slot), touch_input)
	await process_frame
	var resume := hud.find_child("ResumeButton", true, false) as BaseButton
	_click(_center(resume), touch_input)
	await process_frame
	var slot_six := hotbar_view.get_node("HotbarSlot6") as InventorySlotButton
	var slot_one := hotbar_view.get_node("HotbarSlot1") as InventorySlotButton
	var slot_two := hotbar_view.get_node("HotbarSlot2") as InventorySlotButton
	var hotbar_gap := Vector2(
		(slot_one.get_global_rect().end.x + slot_two.get_global_rect().position.x) * 0.5,
		slot_one.get_global_rect().get_center().y
	)
	if not _check(hud._role_at(hotbar_gap) == TouchControlsHUD.Role.NONE,
			"A visible gap between hotbar buttons has no phantom touch slot."):
		return false
	if touch_input:
		for slot in PlayerHotbar.SLOT_COUNT:
			var touch_slot := hotbar_view.get_node("HotbarSlot%d" % (slot + 1)) as InventorySlotButton
			_click(_center(touch_slot), true)
			if not _check(runner.hotbar.selected_slot == slot,
					"Landscape touch button %d selects hotbar slot %d." % [slot + 1, slot + 1]):
				return false
		_click(_center(slot_one), true)
		if not _check(runner.hotbar.selected_slot == 0,
				"Touching slot 1 changes selection before the slot 6 multitouch check."):
			return false
		var viewport_size := root.get_visible_rect().size
		var move_origin := viewport_size * Vector2(0.13, 0.70)
		var look_origin := viewport_size * Vector2(0.72, 0.41)
		_touch(8, move_origin, true)
		_touch(9, look_origin, true)
		_drag_touch(8, move_origin, Vector2(28, 0))
		_drag_touch(9, look_origin, Vector2(15, -4))
		_click(_center(slot_six), true)
		runner.chibi_input.poll(1.0 / 60.0)
		var simultaneous := runner.chibi_input.move_vec.length() > 0.15 and runner.chibi_input.look_delta.length() > 0.0
		_touch(8, move_origin, false)
		_touch(9, look_origin, false)
		if not _check(runner.hotbar.selected_slot == 5,
				"A third touch selects slot 6 while movement and look are owned."):
			return false
		if not _check(simultaneous,
				"Movement and look remain active through the slot 6 touch."):
			return false
	elif DisplayServer.get_name() != "headless":
		_key_event(KEY_ALT, true)
		if not _check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Holding Alt should release the gameplay pointer."):
			return false
		_click(_center(slot_six), false)
		_key_event(KEY_ALT, false)
		if not _check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Releasing Alt should restore camera mouse capture."):
			return false
	else:
		_key_event(KEY_6, true)
		_key_event(KEY_6, false)
	await process_frame
	if not _check(hotbar_view.visible and runner.hotbar.selected_slot == 5
			and runner.hotbar.selected_item_id == strawberry.id,
			"Slot 6 selects its item after resuming, and the gameplay hotbar is visible."):
		return false
	if not _check(slot_six.selected and assignment_slot.selected
			and assignment_slot.get_node("ItemIcon").texture == slot_six.get_node("ItemIcon").texture
			and assignment_slot.get_node("SlotNumber").text == slot_six.get_node("SlotNumber").text
			and assignment_slot.get_node("Quantity").text == slot_six.get_node("Quantity").text,
			"Gear and gameplay show the same icon, number, quantity, and selected marker."):
		return false
	await create_timer(1.20).timeout
	await _capture_inventory("hotbar", touch_input)
	_gamepad_button(JOY_BUTTON_DPAD_RIGHT)
	await process_frame
	if not _check(runner.hotbar.selected_slot == 0, "Gamepad D-pad wraps from slot 6 to slot 1."):
		return false
	_gamepad_button(JOY_BUTTON_DPAD_LEFT)
	await process_frame
	if not _check(runner.hotbar.selected_slot == 5, "Gamepad D-pad wraps from slot 1 to slot 6."):
		return false
	for slot in HOTBAR_KEYS.size():
		var key: Key = HOTBAR_KEYS[slot]
		_key_event(key, true)
		_key_event(key, false)
		await process_frame
		if not _check(runner.hotbar.selected_slot == slot,
				"Unmodified number key %d selects matching hotbar slot %d." % [slot + 1, slot + 1]):
			return false
	_key_event(KEY_1, true, true)
	_key_event(KEY_1, false, true)
	await process_frame
	if not _check(runner.hotbar.selected_slot == 5, "Number-key echoes do not change hotbar selection."):
		return false
	_key_event(KEY_1, true, false, false, true)
	_key_event(KEY_1, false, false, false, true)
	await process_frame
	return _check(runner.hotbar.selected_slot == 5
		and runner.inventory.get_quantity(strawberry.id) == 2
		and runner.inventory.get_quantity(pebble.id) == 3,
		"Shift+1 remains independent from hotbar selection and number keys do not consume items.")


func _touch(index: int, position: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)


func _drag_touch(index: int, origin: Vector2, delta: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = origin + delta
	event.relative = delta
	event.screen_relative = delta
	root.push_input(event, true)


func _key_event(
		key: Key,
		pressed: bool,
		echo: bool = false,
		alt_pressed: bool = false,
		shift_pressed: bool = false
	) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	event.echo = echo
	event.alt_pressed = alt_pressed
	event.shift_pressed = shift_pressed
	root.push_input(event, true)


func _capture_inventory(view: String, touch_input: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--inventory-capture-dir="):
			continue
		var directory := argument.trim_prefix("--inventory-capture-dir=")
		if DirAccess.make_dir_recursive_absolute(directory) != OK:
			_fail("Could not create inventory capture directory.")
			return
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var layout := "touch" if touch_input else "desktop"
		if image.save_png(directory.path_join("%s-%s.png" % [view, layout])) != OK:
			_fail("Could not save the %s inventory capture." % view)


func _review_title_layouts(main_menu: Node, play: BaseButton) -> bool:
	var options := main_menu.get_node("ArtworkCanvas/TitleControls/OptionsButton") as BaseButton
	for profile: String in LANDSCAPE_SIZES:
		if not await _resize_for_review(LANDSCAPE_SIZES[profile]):
			return false
		if not _check_controls_fit([play, options], profile + " Title"):
			return false
		if not await _capture_layout(profile, "title"):
			return false
		_click(_center(options), true)
		await process_frame
		var back := main_menu.find_child("BackButton", true, false) as BaseButton
		var settings_page := main_menu.find_child("SettingsPage", true, false) as OptionsContent
		if not _check_options_index_bounds(settings_page, [back], profile + " Title Options"):
			return false
		if not await _capture_layout(profile, "options"):
			return false
		_click(_center(back), true)
		await process_frame
		if not _check(play.is_visible_in_tree(), profile + " Options Back should return to Title."):
			return false
	play.grab_focus()
	return await _resize_for_review(LANDSCAPE_SIZES["tab-s11-ultra"])


func _review_atlas_layouts(atlas: Control, map: Control, postcard: Control, launch: BaseButton) -> bool:
	var back := atlas.get_node("DesignCanvas/BackButton") as BaseButton
	var world_map := atlas.get_node("DesignCanvas/MapViewport/WorldMap") as Control
	var zoom_control := atlas.get_node_or_null("DesignCanvas/MapZoomControl") as Control
	var zoom_slider := atlas.get_node_or_null("DesignCanvas/MapZoomControl/MapZoomSlider") as VSlider
	var zoom_label := atlas.get_node_or_null("DesignCanvas/MapZoomControl/ZoomLabel") as Label
	if not _check(zoom_control != null and zoom_slider != null and zoom_label != null,
		"The Atlas should expose its map zoom control, slider, and percentage readout."):
		return false
	launch.grab_focus()
	for profile: String in LANDSCAPE_SIZES:
		if not await _resize_for_review(LANDSCAPE_SIZES[profile]):
			return false
		if not _check_controls_fit([back, launch, zoom_control, zoom_slider, zoom_label], profile + " Atlas"):
			return false
		if not _check_atlas_zoom_layout(atlas, map, postcard, zoom_control, zoom_slider, profile, false):
			return false
		var map_rect := _viewport_rect(map)
		var card_rect := _viewport_rect(postcard)
		if profile == "fold5-inner":
			if not _check(card_rect.get_center().y > map_rect.get_center().y and card_rect.size.x > card_rect.size.y,
				"The Fold5 inner display should put a wide postcard below the map."):
				return false
		elif not _check(card_rect.get_center().x > map_rect.get_center().x and card_rect.size.y > card_rect.size.x,
			profile + " should keep the Atlas postcard beside the map."):
			return false
		if not _check(StringName(atlas.get("selected_destination_id")) == &"rooftop_gym" and launch.has_focus(),
			profile + " Atlas resize should preserve the selected pin and Play focus."):
			return false
		if not _check_rooftop_ribbon(map, profile + " Atlas after resize"):
			return false
		if not await _capture_layout(profile, "atlas"):
			return false

	# Exercise the narrow landscape touch profile independently of the shared
	# Android device fixtures, which use the larger device presets above.
	if not await _resize_for_review(ATLAS_TOUCH_LANDSCAPE_SIZE):
		return false
	var touch_profile := "landscape-touch-844x390"
	if not _check_controls_fit([back, launch, zoom_control, zoom_slider, zoom_label], touch_profile + " Atlas"):
		return false
	if not _check_atlas_zoom_layout(atlas, map, postcard, zoom_control, zoom_slider, touch_profile, true):
		return false
	if not await _capture_layout(touch_profile, "atlas-rooftop-default"):
		return false
	var touch_center := _center(map)
	var touch_center_anchor := world_map.get_global_transform_with_canvas().affine_inverse() * touch_center
	var touch_max_samples := await _drag_atlas_zoom_slider(atlas, map, zoom_slider, 1.0, true, 73, touch_center_anchor)
	if not _check(_has_intermediate_zoom_sample(touch_max_samples)
			and is_equal_approx(float(atlas.get("map_zoom")), 1.6)
			and touch_center_anchor.distance_to(
				world_map.get_global_transform_with_canvas().affine_inverse() * touch_center) < 2.0,
		"At 844 × 390, a real touch drag should reach 160% through intermediate values around the fixed map center."):
		return false
	if not await _capture_layout(touch_profile, "atlas-zoom-slider-1_6x"):
		return false
	var touch_min_samples := await _drag_atlas_zoom_slider(atlas, map, zoom_slider, 0.0, true, 74, touch_center_anchor)
	if not _check(_has_intermediate_zoom_sample(touch_min_samples)
			and is_equal_approx(float(atlas.get("map_zoom")), 1.0)
			and zoom_label.text == "100%",
		"The touch slider should return to 100% and synchronize the percentage readout."):
		return false
	if not await _resize_for_review(LANDSCAPE_SIZES["fold5-inner"]):
		return false
	if not await _verify_atlas_bottom_zoom(atlas, map, postcard, back):
		return false
	var original_scroll := float(atlas.get("map_scroll_x"))
	var postcard_before_drag := _viewport_rect(postcard)
	var map_midpoint := float(atlas.get("map_scroll_max_x")) * 0.5
	await _drag_map(map, 1.0 if original_scroll > map_midpoint else -1.0, true)
	if not _check(not is_equal_approx(float(atlas.get("map_scroll_x")), original_scroll)
			and _viewport_rect(postcard) == postcard_before_drag
			and StringName(atlas.get("selected_destination_id")) == &"rooftop_gym",
		"The inner Fold5 map should pan without moving the postcard or changing the selected destination."):
		return false
	if not await _resize_for_review(LANDSCAPE_SIZES["reference"]):
		return false
	await _drag_map(map, -1.0, true)
	back.grab_focus()
	return true


func _verify_atlas_zoom_input(
	main_menu: Node,
	atlas: Control,
	map: Control,
	world_map: Control,
	postcard: Control,
	touch_input: bool
) -> bool:
	var back := atlas.get_node("DesignCanvas/BackButton") as BaseButton
	var landscape := atlas.get_node("DesignCanvas/Landscape") as Sprite2D
	var rooftop_pin := world_map.get_node("RooftopGymPin") as BaseButton
	var first_steps_pin := world_map.get_node("FirstStepsPin") as BaseButton
	var zoom_control := atlas.get_node_or_null("DesignCanvas/MapZoomControl") as Control
	var zoom_slider := atlas.get_node_or_null("DesignCanvas/MapZoomControl/MapZoomSlider") as VSlider
	var zoom_label := atlas.get_node_or_null("DesignCanvas/MapZoomControl/ZoomLabel") as Label
	var zoom_focus_outline := atlas.get_node_or_null("DesignCanvas/MapZoomControl/MapZoomSlider/FocusOutline") as Control
	var launch_button := postcard.get_node_or_null("LaunchButton") as BaseButton
	if not _check(zoom_control != null and zoom_slider != null and zoom_label != null
			and zoom_focus_outline != null and launch_button != null,
		"The Atlas should expose its map zoom panel, vertical slider, percentage, and postcard Play control."):
		return false
	var opening_zoom := float(atlas.get("map_zoom"))
	var opening_scroll_x := float(atlas.get("map_scroll_x"))
	var opening_scroll_y := float(atlas.get("map_scroll_y"))
	var opening_axis_scale := world_map.get_global_transform_with_canvas().x.length()
	var opening_landscape_scale := landscape.scale
	var back_rect := _viewport_rect(back)
	var postcard_rect := _viewport_rect(postcard)
	var hint_rect := _viewport_rect(atlas.get_node("DesignCanvas/DragHint") as Control)
	var zoom_control_rect := _viewport_rect(zoom_control)
	var opening_pin_metrics := _atlas_pin_screen_metrics(rooftop_pin)
	var capture_profile := _layout_capture_profile()
	if not _check(is_equal_approx(opening_zoom, 1.0), "The Atlas should open at its 1× zoom limit."):
		return false
	if not _check_atlas_zoom_layout(atlas, map, postcard, zoom_control, zoom_slider, capture_profile, touch_input):
		return false
	if not _check(zoom_slider.focus_mode == Control.FOCUS_ALL
			and is_equal_approx(zoom_slider.min_value, 1.0)
			and is_equal_approx(zoom_slider.max_value, 1.6)
			and zoom_slider.value == zoom_slider.min_value,
		"The Atlas slider should accept focus and open at 100% across the 100–160% range."):
		return false
	if not _check_atlas_zoom_readout(zoom_label, opening_zoom, "Atlas opening"):
		return false
	if not await _capture_layout(capture_profile, "atlas-zoom-1x"):
		return false

	# The slider remains keyboard-adjustable while it owns focus.
	launch_button.grab_focus()
	_gamepad_button(JOY_BUTTON_DPAD_RIGHT)
	await process_frame
	if not _check(root.gui_get_focus_owner() == zoom_slider and zoom_focus_outline.is_visible_in_tree(),
		"Postcard Play should move right to the Atlas zoom slider in the focus route."):
		return false
	var focused_zoom := zoom_slider.value
	_gamepad_button(JOY_BUTTON_DPAD_UP)
	await process_frame
	if not _check(zoom_slider.has_focus() and zoom_slider.value > focused_zoom,
		"The focused Atlas slider should respond to controller up with a fine zoom increase."):
		return false
	if not _check_atlas_zoom_readout(zoom_label, float(atlas.get("map_zoom")), "Focused slider increase"):
		return false
	_gamepad_button(JOY_BUTTON_DPAD_DOWN)
	await process_frame
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), 1.0)
			and _check_atlas_zoom_readout(zoom_label, 1.0, "Focused slider restore"),
		"The focused slider should return to its opening scale with a synchronized readout."):
		return false
	var my_worlds := atlas.get_node("DesignCanvas/MyWorldsButton") as BaseButton
	if not _check(my_worlds.is_visible_in_tree() and not my_worlds.disabled,
		"My Worlds should be available in the title Atlas."):
		return false
	_action(&"ui_focus_next", true)
	_action(&"ui_focus_next", false)
	await process_frame
	if not _check(root.gui_get_focus_owner() == my_worlds and not zoom_focus_outline.is_visible_in_tree(),
		"Tab from Atlas zoom should focus My Worlds and clear the slider outline."):
		return false
	_action(&"ui_focus_next", true)
	_action(&"ui_focus_next", false)
	await process_frame
	if not _check(root.gui_get_focus_owner() == back and not zoom_focus_outline.is_visible_in_tree(),
		"Tab should reach Back after the available Atlas controls."):
		return false
	_key_event(KEY_TAB, true, false, false, true)
	_key_event(KEY_TAB, false, false, false, true)
	await process_frame
	if not _check(root.gui_get_focus_owner() == my_worlds,
		"Shift+Tab from Back should return to My Worlds."):
		return false
	_key_event(KEY_TAB, true, false, false, true)
	_key_event(KEY_TAB, false, false, false, true)
	await process_frame
	if not _check(root.gui_get_focus_owner() == zoom_slider and zoom_focus_outline.is_visible_in_tree(),
			"Shift+Tab should return to Atlas zoom and restore its visible focus outline."):
		return false
	# In region transfer mode My Worlds is hidden and must be skipped in both directions.
	atlas.call("set_region_transfer_mode", true)
	zoom_slider.grab_focus()
	var transfer_hides_worlds := not my_worlds.is_visible_in_tree() and my_worlds.disabled \
		and my_worlds.focus_mode == Control.FOCUS_NONE
	_action(&"ui_focus_next", true)
	_action(&"ui_focus_next", false)
	await process_frame
	var transfer_forward := root.gui_get_focus_owner() == back and not zoom_focus_outline.is_visible_in_tree()
	_key_event(KEY_TAB, true, false, false, true)
	_key_event(KEY_TAB, false, false, false, true)
	await process_frame
	var transfer_reverse := root.gui_get_focus_owner() == zoom_slider and zoom_focus_outline.is_visible_in_tree()
	atlas.call("set_region_transfer_mode", false)
	if not _check(transfer_hides_worlds and transfer_forward and transfer_reverse,
		"Region transfer should skip hidden My Worlds between zoom and Back in both directions."):
		return false
	back.grab_focus()

	# A focused destination keeps its whole ribbon visible and clear of the
	# fixed zoom overlay while the map can still move to make room.
	first_steps_pin.grab_focus()
	await process_frame
	var first_steps_ribbon := first_steps_pin.get_node("Ribbon") as Control
	if not _check(_viewport_rect(map).encloses(_viewport_rect(first_steps_ribbon))
			and not _viewport_rect(first_steps_ribbon).intersects(_viewport_rect(zoom_control)),
		"Focusing First Steps should reveal its complete ribbon clear of the zoom control where map bounds allow."):
		return false
	back.grab_focus()

	# Wheel input over Atlas controls must leave the map at its opening scale.
	await _send_wheel_zoom(_center(back), true)
	await _send_wheel_zoom(_center(postcard), true)
	await _send_wheel_zoom(_center(zoom_control), true)
	await _wait_for_atlas_zoom(atlas, opening_zoom)
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), opening_zoom)
			and is_equal_approx(float(atlas.get("map_zoom_target")), opening_zoom),
		"Wheel zoom over Back, the postcard, or the slider panel should not change the map scale."):
		return false

	# Fractional wheel input eases visibly through intermediate values and keeps
	# one world point under the cursor for every displayed frame.
	var cursor_local := Vector2(map.size.x * 0.55, map.size.y * 0.52)
	var cursor := map.get_global_transform_with_canvas() * cursor_local
	var wheel_anchor_world := world_map.get_global_transform_with_canvas().affine_inverse() * cursor
	await _send_wheel_zoom(cursor, true, 0.25)
	var fractional_target := float(atlas.get("map_zoom_target"))
	if not _check(fractional_target > opening_zoom and fractional_target < 1.05,
		"A fractional wheel notch should produce a fractional target between 100% and 105%."):
		return false
	var fractional_samples: Array[float] = []
	for _frame in range(3):
		await process_frame
		var displayed := float(atlas.get("map_zoom"))
		fractional_samples.append(displayed)
		if not _check(atlas.call("map_to_screen", wheel_anchor_world).distance_to(cursor) < 2.0,
			"Fractional wheel easing should hold the world point under the cursor each frame."):
			return false
		if not _check_atlas_zoom_readout(zoom_label, displayed, "Fractional wheel easing"):
			return false
	if not _check(_has_zoom_sample_between(fractional_samples, opening_zoom, fractional_target),
		"The fractional wheel notch should display an intermediate scale before reaching its target."):
		return false
	if not await _wait_for_atlas_zoom(atlas, fractional_target):
		return false
	if not _check(float(atlas.get("map_zoom")) > opening_zoom
			and float(atlas.get("map_zoom")) < 1.05,
		"The fractional wheel notch should settle at its fractional scale."):
		return false
	if not _check(float(atlas.get("map_scroll_x")) > float(atlas.get("map_scroll_min_x"))
			and float(atlas.get("map_scroll_x")) < float(atlas.get("map_scroll_max_x"))
			and float(atlas.get("map_scroll_y")) > 0.0
			and float(atlas.get("map_scroll_y")) < float(atlas.get("map_scroll_max_y")),
		"The fractional wheel-anchor check should stay away from horizontal and vertical pan limits."):
		return false

	# Two quick same-direction notches accumulate from the pending target.
	await _send_wheel_zoom(cursor, true)
	var first_pending_target := float(atlas.get("map_zoom_target"))
	await _send_wheel_zoom(cursor, true)
	var second_pending_target := float(atlas.get("map_zoom_target"))
	if not _check(second_pending_target > first_pending_target + 0.04,
		"Rapid same-direction wheel input should accumulate from the pending target."):
		return false
	var zoom_before_reverse := float(atlas.get("map_zoom"))
	await _send_wheel_zoom(cursor, false)
	var reverse_target := float(atlas.get("map_zoom_target"))
	if not _check(reverse_target < zoom_before_reverse,
		"A wheel reversal should retarget from the displayed scale immediately."):
		return false
	var reverse_samples: Array[float] = []
	for _frame in range(4):
		await process_frame
		var displayed := float(atlas.get("map_zoom"))
		reverse_samples.append(displayed)
		if not _check(atlas.call("map_to_screen", wheel_anchor_world).distance_to(cursor) < 2.0,
			"Wheel reversal should keep the same world point under the cursor while easing."):
			return false
	if not _check(_is_non_increasing(reverse_samples),
		"After wheel reversal, the displayed zoom should begin moving down immediately."):
		return false
	if not await _wait_for_atlas_zoom(atlas, reverse_target):
		return false
	if not _check_atlas_zoom_readout(zoom_label, float(atlas.get("map_zoom")), "Wheel reversal settled"):
		return false

	# Drag the actual slider through 130% and 160%, then return to 100%. Its
	# anchor is the center of the visible map pane and pin artwork stays fixed.
	var slider_anchor_screen := _center(map)
	var slider_anchor_world := world_map.get_global_transform_with_canvas().affine_inverse() * slider_anchor_screen
	var mid_slider_samples := await _drag_atlas_zoom_slider(
		atlas, map, zoom_slider, 0.5, touch_input, 61, slider_anchor_world)
	var mid_slider_zoom := float(atlas.get("map_zoom"))
	if not _check(_has_intermediate_zoom_sample(mid_slider_samples)
			and mid_slider_zoom > 1.20 and mid_slider_zoom < 1.40,
		"Dragging the Atlas slider should pass through and settle near 130%."):
		return false
	if not _check_atlas_zoom_readout(zoom_label, mid_slider_zoom, "Slider at 130%"):
		return false
	if not _check_atlas_pin_screen_metrics(rooftop_pin, opening_pin_metrics, "130% slider zoom"):
		return false
	if not _check_atlas_pin_alignment(atlas, world_map, rooftop_pin):
		return false
	if not _check(slider_anchor_world.distance_to(
		world_map.get_global_transform_with_canvas().affine_inverse() * slider_anchor_screen) < 2.0,
		"Dragging the slider should keep the visible map center fixed."):
		return false
	if not _check(_rect_matches(_viewport_rect(zoom_control), zoom_control_rect),
		"The zoom control should stay fixed when the map slider changes scale."):
		return false
	if not await _capture_layout(capture_profile, "atlas-zoom-slider-1_3x"):
		return false
	var max_slider_samples := await _drag_atlas_zoom_slider(
		atlas, map, zoom_slider, 1.0, touch_input, 62, slider_anchor_world)
	if not _check(_has_intermediate_zoom_sample(max_slider_samples)
			and is_equal_approx(float(atlas.get("map_zoom")), 1.6),
		"Dragging the Atlas slider should reach and clamp at 160%."):
		return false
	if not _check_atlas_zoom_readout(zoom_label, 1.6, "Slider at 160%"):
		return false
	if not _check_atlas_pin_screen_metrics(rooftop_pin, opening_pin_metrics, "160% slider zoom"):
		return false
	if not _check_atlas_pin_alignment(atlas, world_map, rooftop_pin):
		return false
	if not _check(float(world_map.get_global_transform_with_canvas().x.length() / opening_axis_scale) > 1.59
			and is_equal_approx(landscape.scale.x / opening_landscape_scale.x, 1.6)
			and is_equal_approx(landscape.scale.y / opening_landscape_scale.y, 1.6),
		"The landscape artwork and map transform should follow the displayed 160% scale."):
		return false
	if not _check(float(atlas.get("map_scroll_max_x")) > 0.0
			and float(atlas.get("map_scroll_max_y")) > 0.0,
		"The 160% close-up should provide pan range on both axes."):
		return false
	if not await _check_atlas_first_steps_ribbon_clear(atlas, map, first_steps_pin, zoom_control, "160% focus"):
		return false
	if not await _capture_layout(capture_profile, "atlas-zoom-slider-1_6x"):
		return false

	# A real destination hit remains selectable at the close-up scale; selection
	# keeps its ribbon out of the slider overlay when map bounds allow.
	if not await _select_pin(atlas, map, postcard, launch_button, &"rooftop_gym", rooftop_pin, main_menu, touch_input):
		return false
	if not _check_atlas_pin_screen_metrics(rooftop_pin, opening_pin_metrics, "160% selected pin"):
		return false
	if not await _select_pin(atlas, map, postcard, launch_button, &"first_steps", first_steps_pin, main_menu, touch_input):
		return false
	if not await _check_atlas_first_steps_ribbon_clear(atlas, map, first_steps_pin, zoom_control, "160% selected pin"):
		return false

	var min_slider_samples := await _drag_atlas_zoom_slider(
		atlas, map, zoom_slider, 0.0, touch_input, 63,
		world_map.get_global_transform_with_canvas().affine_inverse() * _center(map), false)
	if not _check(_has_intermediate_zoom_sample(min_slider_samples)
			and is_equal_approx(float(atlas.get("map_zoom")), 1.0),
		"Dragging the Atlas slider down should restore the 100% minimum through intermediate values."):
		return false
	if not _check_atlas_zoom_readout(zoom_label, 1.0, "Slider at 100%"):
		return false
	if not _check_atlas_pin_screen_metrics(rooftop_pin, opening_pin_metrics, "100% restored slider zoom"):
		return false
	if touch_input and not await _verify_atlas_slider_touch_ownership(atlas, map, zoom_slider, first_steps_pin):
		return false
	if not await _capture_layout(capture_profile, "atlas-zoom-slider-1x-restored"):
		return false

	# Wheel zoom also reaches both limits. Repeated input uses the pending target;
	# the percentage follows the displayed animation rather than jumping ahead.
	for _step in range(32):
		if is_equal_approx(float(atlas.get("map_zoom_target")), 1.6):
			break
		await _send_wheel_zoom(cursor, true)
	if not _check(is_equal_approx(float(atlas.get("map_zoom_target")), 1.6),
		"Repeated wheel-up input should target the 160% close-up limit."):
		return false
	if not await _wait_for_atlas_zoom(atlas, 1.6):
		return false
	if not _check(is_equal_approx(world_map.get_global_transform_with_canvas().x.length() / opening_axis_scale, 1.6),
		"The WorldMap transform should match the settled 160% zoom."):
		return false
	if not _check_atlas_pin_screen_metrics(rooftop_pin, opening_pin_metrics, "160% wheel zoom"):
		return false
	if not _check_atlas_pin_alignment(atlas, world_map, rooftop_pin):
		return false
	if not _check(_rect_matches(_viewport_rect(back), back_rect)
			and _rect_matches(_viewport_rect(postcard), postcard_rect)
			and _rect_matches(_viewport_rect(zoom_control), zoom_control_rect)
			and _rect_matches(_viewport_rect(atlas.get_node("DesignCanvas/DragHint") as Control), hint_rect),
		"Back, postcard, zoom slider, and drag cue should stay fixed while the map zooms."):
		return false
	if not await _capture_layout(capture_profile, "atlas-zoom-wheel-1_6x"):
		return false
	await _send_wheel_zoom(cursor, true)
	if not _check(is_equal_approx(float(atlas.get("map_zoom_target")), 1.6),
		"Wheel-up input at the close-up limit should not increase the target scale."):
		return false
	await _send_wheel_zoom(cursor, false)
	if not _check(float(atlas.get("map_zoom_target")) < 1.6,
		"Wheel-down input should reverse the zoom direction from the close-up limit."):
		return false
	if not await _wait_for_atlas_zoom(atlas, float(atlas.get("map_zoom_target"))):
		return false
	for _step in range(32):
		if is_equal_approx(float(atlas.get("map_zoom_target")), 1.0):
			break
		await _send_wheel_zoom(cursor, false)
	if not _check(is_equal_approx(float(atlas.get("map_zoom_target")), 1.0),
		"Repeated wheel-down input should target the 100% opening limit."):
		return false
	if not await _wait_for_atlas_zoom(atlas, 1.0):
		return false
	await _send_wheel_zoom(cursor, false)
	if not _check(is_equal_approx(float(atlas.get("map_zoom_target")), 1.0)
			and is_equal_approx(float(atlas.get("map_zoom")), 1.0),
		"Wheel-down input at the opening limit should not lower the displayed or target scale."):
		return false
	await _send_wheel_zoom(cursor, true)
	if not _check(float(atlas.get("map_zoom_target")) > 1.0,
		"Wheel-up input should reverse from the opening limit."):
		return false
	await _send_wheel_zoom(cursor, false)
	if not await _wait_for_atlas_zoom(atlas, 1.0):
		return false
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), 1.0),
		"The wheel checks should restore the Atlas to 100% before touch zoom."):
		return false

	# Pinch around an interior midpoint and move that midpoint while zooming.
	var pinch_mid_local := Vector2(map.size.x * 0.52, map.size.y * 0.50)
	var pinch_mid_screen := map.get_global_transform_with_canvas() * pinch_mid_local
	var pinch_anchor_world := world_map.get_global_transform_with_canvas().affine_inverse() * pinch_mid_screen
	var pinch_mid_delta := Vector2(24.0, -12.0)
	await _pinch_map(map, pinch_mid_local, 60.0, 240.0, 31, 32, false, pinch_mid_delta)
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), 1.6),
		"Pinching apart should reach, and remain clamped to, 1.6×."):
		return false
	var moving_midpoint_screen := map.get_global_transform_with_canvas() * (pinch_mid_local + pinch_mid_delta)
	if not _check(atlas.call("map_to_screen", pinch_anchor_world).distance_to(moving_midpoint_screen) < 2.0,
		"Pinch zoom should keep the world point under the moving finger midpoint."):
		return false
	await _pinch_map(map, pinch_mid_local, 100.0, 90.0, 33, 34)
	if not _check(float(atlas.get("map_zoom")) < 1.6 and float(atlas.get("map_zoom")) > 1.0,
		"Pinching together should reverse zoom from the close-up limit."):
		return false
	var pinch_zoom_before_min := float(atlas.get("map_zoom"))
	await _pinch_map(map, pinch_mid_local, 90.0, 30.0, 35, 36)
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), 1.0),
		"Pinching together should stop at the 1× opening limit."):
		return false
	await _pinch_map(map, pinch_mid_local, 70.0, 35.0, 37, 38)
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), 1.0),
		"Further pinch-in input at the opening limit should not reduce the scale."):
		return false
	await _pinch_map(map, pinch_mid_local, 60.0, 80.0, 39, 40)
	if not _check(float(atlas.get("map_zoom")) > 1.0 and float(atlas.get("map_zoom")) < pinch_zoom_before_min,
		"Pinching apart should reverse zoom from the opening limit."):
		return false
	for _step in range(32):
		if is_equal_approx(float(atlas.get("map_zoom_target")), 1.0):
			break
		await _send_wheel_zoom(cursor, false)
	if not await _wait_for_atlas_zoom(atlas, 1.0):
		return false
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), 1.0),
		"Wheel zoom should return the touch gesture checks to the opening scale."):
		return false

	# Begin the pinch on an unselected pin. The synthetic one-finger press must
	# be canceled when the second contact turns it into a map gesture.
	var rooftop_local := map.get_global_transform_with_canvas().affine_inverse() * _pin_center(atlas, &"rooftop_gym")
	var pinch_mid_on_pin := rooftop_local + Vector2(72.0, 0.0)
	var selection_before_pinch := StringName(atlas.get("selected_destination_id"))
	if not _check(selection_before_pinch == &"first_steps", "The pin-pinch regression should start with First Steps selected."):
		return false
	await _pinch_map(map, pinch_mid_on_pin, 72.0, 220.0, 41, 42)
	if not _check(StringName(atlas.get("selected_destination_id")) == selection_before_pinch
			and not rooftop_pin.button_pressed and current_scene == main_menu,
		"A pinch that starts on Rooftop Gym should not activate its pin when either finger releases."):
		return false
	if not _check_atlas_pin_alignment(atlas, world_map, rooftop_pin):
		return false
	await _pinch_map(map, pinch_mid_local, 80.0, 110.0, 43, 44, true)
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), 1.6)
			and StringName(atlas.get("selected_destination_id")) == selection_before_pinch,
		"Canceled pinch releases should clear gesture state without activating pins or changing the zoom limit."):
		return false

	# Clamp four edges through real one-finger drags while the map exceeds the
	# view in both axes. Then verify the fixed Atlas controls remain in place.
	var min_x := float(atlas.get("map_scroll_min_x"))
	var max_x := float(atlas.get("map_scroll_max_x"))
	var min_y := 0.0
	if atlas.get("map_scroll_min_y") != null:
		min_y = float(atlas.get("map_scroll_min_y"))
	var max_y := float(atlas.get("map_scroll_max_y"))
	if not await _pan_map_to_bound(atlas, map, &"x", min_x, touch_input):
		return false
	if not await _pan_map_to_bound(atlas, map, &"x", max_x, touch_input):
		return false
	if not await _pan_map_to_bound(atlas, map, &"y", max_y, touch_input):
		return false
	if not await _pan_map_to_bound(atlas, map, &"y", min_y, touch_input):
		return false
	if not _check(is_equal_approx(float(atlas.get("map_scroll_x")), max_x)
			and is_equal_approx(float(atlas.get("map_scroll_y")), min_y),
		"A complete pinch and release should leave one-finger map swipes ready on both axes."):
		return false
	if not _check_atlas_pin_alignment(atlas, world_map, rooftop_pin):
		return false
	if not _check((landscape.position - map.position).is_equal_approx(world_map.position),
		"Landscape artwork and the pin layer should share the same horizontal and vertical pan offsets."):
		return false
	if not _check(_rect_matches(_viewport_rect(back), back_rect)
			and _rect_matches(_viewport_rect(postcard), postcard_rect)
			and _rect_matches(_viewport_rect(atlas.get_node("DesignCanvas/DragHint") as Control), hint_rect),
		"Panning the map should leave Back, postcard, and the drag cue fixed."):
		return false

	# The next route starts from the normal opening view, then reopens Atlas to
	# ensure zoom and two-axis pan state never survive a close.
	for _step in range(32):
		if is_equal_approx(float(atlas.get("map_zoom_target")), 1.0):
			break
		await _send_wheel_zoom(cursor, false)
	if not await _wait_for_atlas_zoom(atlas, 1.0):
		return false
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), 1.0),
		"The close-up pan check should return to the opening scale before Back."):
		return false
	_click(_center(back), touch_input)
	await create_timer(0.5).timeout
	var play := main_menu.get_node("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if not _check(main_menu.get_node_or_null("AtlasPreview") == null and play.is_visible_in_tree() and play.has_focus(),
		"Atlas Back should return to focused title Play after the zoom gestures end."):
		return false
	_click(_center(play), touch_input)
	await create_timer(0.5).timeout
	var reopened := main_menu.get_node_or_null("AtlasPreview") as Control
	if not _check(reopened != null and is_equal_approx(float(reopened.get("map_zoom")), 1.0),
		"Reopening Atlas should restore the 1× opening scale."):
		return false
	if not _check(is_equal_approx(float(reopened.get("map_scroll_x")), opening_scroll_x)
			and is_equal_approx(float(reopened.get("map_scroll_y")), opening_scroll_y),
		"Reopening Atlas should restore the opening horizontal and vertical pan position."):
		return false
	return true


func _verify_atlas_bottom_zoom(atlas: Control, map: Control, postcard: Control, back: BaseButton) -> bool:
	var postcard_rect := _viewport_rect(postcard)
	var back_rect := _viewport_rect(back)
	var midpoint := Vector2(map.size.x * 0.50, map.size.y * 0.50)
	var cursor := map.get_global_transform_with_canvas() * midpoint
	for _step in range(32):
		if is_equal_approx(float(atlas.get("map_zoom_target")), 1.6):
			break
		await _send_wheel_zoom(cursor, true)
	if not await _wait_for_atlas_zoom(atlas, 1.6):
		return false
	if not _check(is_equal_approx(float(atlas.get("map_zoom")), 1.6)
			and float(atlas.get("map_scroll_max_y")) > 0.0,
		"The Fold5-inner bottom-card layout should zoom in and expose vertical pan range."):
		return false
	if not await _capture_layout("fold5-inner", "atlas-bottom-zoom-1_6x"):
		return false
	var min_y := 0.0
	if atlas.get("map_scroll_min_y") != null:
		min_y = float(atlas.get("map_scroll_min_y"))
	if not await _pan_map_to_bound(atlas, map, &"y", float(atlas.get("map_scroll_max_y")), true):
		return false
	if not await _pan_map_to_bound(atlas, map, &"y", min_y, true):
		return false
	if not _check(_rect_matches(_viewport_rect(postcard), postcard_rect)
			and _rect_matches(_viewport_rect(back), back_rect),
		"Vertical pan should leave the bottom postcard and Back fixed in the Fold5-inner layout."):
		return false
	for _step in range(32):
		if is_equal_approx(float(atlas.get("map_zoom_target")), 1.0):
			break
		await _send_wheel_zoom(cursor, false)
	if not await _wait_for_atlas_zoom(atlas, 1.0):
		return false
	return _check(is_equal_approx(float(atlas.get("map_zoom")), 1.0)
			and is_zero_approx(float(atlas.get("map_scroll_y"))),
		"The bottom-card zoom check should restore the unzoomed vertical position.")


func _layout_capture_profile() -> String:
	for profile: String in LANDSCAPE_SIZES:
		if root.size == LANDSCAPE_SIZES[profile]:
			return profile
	if root.size == ATLAS_TOUCH_LANDSCAPE_SIZE:
		return "landscape-touch-844x390"
	return "%dx%d" % [root.size.x, root.size.y]


func _check_atlas_zoom_layout(
	atlas: Control,
	map: Control,
	postcard: Control,
	zoom_control: Control,
	zoom_slider: VSlider,
	profile: String,
	touch_profile: bool
) -> bool:
	var map_rect := _viewport_rect(map)
	var card_rect := _viewport_rect(postcard)
	var control_rect := _viewport_rect(zoom_control)
	var slider_rect := _viewport_rect(zoom_slider)
	if not _check(map_rect.encloses(control_rect) and map_rect.encloses(slider_rect),
		"%s Atlas zoom control should stay inside the visible map pane." % profile):
		return false
	if not _check(not control_rect.intersects(card_rect),
		"%s Atlas zoom control should stay clear of the open postcard." % profile):
		return false
	var stacked := card_rect.get_center().y > map_rect.get_center().y
	var card_gap := card_rect.position.y - control_rect.end.y if stacked else card_rect.position.x - control_rect.end.x
	if not _check(card_gap >= -1.0 and card_gap <= 24.0,
		"%s Atlas zoom control should sit just above or beside the postcard (gap %.1f px)." % [profile, card_gap]):
		return false
	var physical_slider_rect := root.get_final_transform() * zoom_slider.get_global_transform_with_canvas() * Rect2(
		Vector2.ZERO, zoom_slider.size
	)
	if touch_profile and not _check(physical_slider_rect.size.x >= 44.0,
		"%s Atlas slider should preserve a 44 physical px touch target (got %.1f px)." % [
		profile, physical_slider_rect.size.x]):
		return false
	if profile == "landscape-touch-844x390" and not _check(not stacked
			and card_rect.get_center().x > map_rect.get_center().x,
		"The 844 × 390 landscape touch layout should keep its open postcard beside the map."):
		return false
	return true


func _check_atlas_zoom_readout(label: Label, zoom: float, context: String) -> bool:
	var expected := "%d%%" % roundi(zoom * 100.0)
	return _check(label.text == expected,
		"%s zoom readout should match displayed scale %s (got %s)." % [context, expected, label.text])


func _atlas_pin_screen_metrics(pin: Control) -> Dictionary:
	return {
		"hit_rect": _viewport_rect(pin).size,
		"ribbon_rect": _viewport_rect(pin.get_node("Ribbon") as Control).size,
		"label_rect": _viewport_rect(pin.get_node("Ribbon/TitleLabel") as Control).size,
	}


func _check_atlas_pin_screen_metrics(pin: Control, expected: Dictionary, context: String) -> bool:
	var actual := _atlas_pin_screen_metrics(pin)
	for metric: String in ["hit_rect", "ribbon_rect", "label_rect"]:
		var actual_size: Vector2 = actual[metric]
		var expected_size: Vector2 = expected[metric]
		if not _check(actual_size.distance_to(expected_size) < 0.75,
			"%s %s should retain its on-screen size (%s, got %s)." % [context, metric, expected_size, actual_size]):
			return false
	return true


func _has_intermediate_zoom_sample(samples: Array[float]) -> bool:
	for sample in samples:
		if sample > 1.02 and sample < 1.58:
			return true
	return false


func _has_zoom_sample_between(samples: Array[float], lower: float, upper: float) -> bool:
	for sample in samples:
		if sample > lower + 0.0005 and sample < upper - 0.0005:
			return true
	return false


func _is_non_increasing(samples: Array[float]) -> bool:
	for index in range(1, samples.size()):
		if samples[index] > samples[index - 1] + 0.0001:
			return false
	return true


func _wait_for_atlas_zoom(atlas: Control, expected: float) -> bool:
	for _frame in range(120):
		if is_equal_approx(float(atlas.get("map_zoom")), expected):
			return _check(is_equal_approx(float(atlas.get("map_zoom_target")), expected),
				"Atlas zoom should settle at its current target %.3f (displayed %.3f, target %.3f)." % [
				expected, float(atlas.get("map_zoom")), float(atlas.get("map_zoom_target"))])
		await process_frame
	return _check(false,
		"Atlas zoom should settle at %.3f (displayed %.3f, target %.3f)." % [
		expected, float(atlas.get("map_zoom")), float(atlas.get("map_zoom_target"))])


func _drag_atlas_zoom_slider(
	atlas: Control,
	map: Control,
	slider: VSlider,
	target_fraction: float,
	touch_input: bool,
	finger_index: int,
	anchor_world: Vector2,
	assert_anchor: bool = true
) -> Array[float]:
	var transform := slider.get_global_transform_with_canvas()
	var current_fraction := clampf(inverse_lerp(slider.min_value, slider.max_value, slider.value), 0.0, 1.0)
	var start_fraction := lerpf(0.92, 0.08, current_fraction)
	var end_fraction := lerpf(0.92, 0.08, clampf(target_fraction, 0.0, 1.0))
	var start := transform * Vector2(slider.size.x * 0.5, slider.size.y * start_fraction)
	var finish := transform * Vector2(slider.size.x * 0.5, slider.size.y * end_fraction)
	var previous := start
	var samples: Array[float] = []
	if touch_input:
		_touch(finger_index, start, true)
		await process_frame
	else:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.button_mask = MOUSE_BUTTON_MASK_LEFT
		press.position = start
		press.global_position = start
		press.pressed = true
		root.push_input(press, true)
		await process_frame
	samples.append(float(atlas.get("map_zoom")))
	for step in range(1, 7):
		var next := start.lerp(finish, float(step) / 6.0)
		if touch_input:
			_drag_touch(finger_index, previous, next - previous)
		else:
			var motion := InputEventMouseMotion.new()
			motion.position = next
			motion.global_position = next
			motion.relative = next - previous
			motion.screen_relative = next - previous
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(motion, true)
		await process_frame
		var displayed := float(atlas.get("map_zoom"))
		samples.append(displayed)
		if not _check_atlas_zoom_readout(slider.get_node("../ZoomLabel") as Label, displayed, "Atlas slider drag"):
			return samples
		if assert_anchor:
			var center_screen := _center(map)
			if not _check(atlas.call("map_to_screen", anchor_world).distance_to(center_screen) < 2.0,
				"Atlas slider drag should keep the visible map center at its anchor."):
				return samples
		previous = next
	if touch_input:
		_touch(finger_index, finish, false)
	else:
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		release.position = finish
		release.global_position = finish
		release.pressed = false
		root.push_input(release, true)
	await process_frame
	samples.append(float(atlas.get("map_zoom")))
	return samples


func _check_atlas_first_steps_ribbon_clear(
	atlas: Control,
	map: Control,
	pin: Control,
	zoom_control: Control,
	context: String
) -> bool:
	pin.grab_focus()
	await process_frame
	var ribbon := pin.get_node("Ribbon") as Control
	var ribbon_rect := _viewport_rect(ribbon)
	return _check(_viewport_rect(map).encloses(ribbon_rect)
			and not ribbon_rect.intersects(_viewport_rect(zoom_control)),
		"%s should keep the complete focused First Steps ribbon visible and clear of the zoom panel." % context)


func _verify_atlas_slider_touch_ownership(atlas: Control, map: Control, slider: VSlider, pin: BaseButton) -> bool:
	var world_map := atlas.get_node("DesignCanvas/MapViewport/WorldMap") as Control
	var transform := slider.get_global_transform_with_canvas()
	var start := transform * Vector2(slider.size.x * 0.5, slider.size.y * 0.92)
	var middle := transform * Vector2(slider.size.x * 0.5, slider.size.y * 0.58)
	var end := transform * Vector2(slider.size.x * 0.5, slider.size.y * 0.28)
	var map_point := map.get_global_transform_with_canvas() * Vector2(map.size.x * 0.12, map.size.y * 0.72)
	var selection := StringName(atlas.get("selected_destination_id"))
	var center_screen := _center(map)
	var anchor_world := world_map.get_global_transform_with_canvas().affine_inverse() * center_screen
	_touch(81, start, true)
	await process_frame
	_drag_touch(81, start, middle - start)
	await process_frame
	var zoom_during_slider := float(atlas.get("map_zoom"))
	_touch(82, map_point, true)
	await process_frame
	_drag_touch(81, middle, end - middle)
	await process_frame
	var zoom_after_slider := float(atlas.get("map_zoom"))
	if not _check(zoom_after_slider > zoom_during_slider
			and is_equal_approx(zoom_after_slider, slider.value)
			and atlas.call("map_to_screen", anchor_world).distance_to(center_screen) < 2.0,
		"A second touch in the map should not steal or pinch a slider drag already in progress."):
		return false
	_touch(82, map_point, false)
	_touch(81, end, false)
	await process_frame
	if not _check(StringName(atlas.get("selected_destination_id")) == selection and not pin.button_pressed,
		"Ending an exclusive slider touch should not activate a map pin."):
		return false
	var reset_center := _center(map)
	var reset_anchor := world_map.get_global_transform_with_canvas().affine_inverse() * reset_center
	await _drag_atlas_zoom_slider(atlas, map, slider, 0.0, true, 83, reset_anchor)
	return _check(is_equal_approx(float(atlas.get("map_zoom")), 1.0)
			and is_equal_approx(slider.value, 1.0),
		"After checking exclusive touch ownership, the slider should return to 100%.")


func _send_wheel_zoom(position: Vector2, zoom_in: bool, factor: float = 1.0) -> void:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP if zoom_in else MOUSE_BUTTON_WHEEL_DOWN
	wheel.factor = factor
	wheel.pressed = true
	wheel.position = position
	wheel.global_position = position
	root.push_input(wheel, true)
	var wheel_release := InputEventMouseButton.new()
	wheel_release.button_index = wheel.button_index
	wheel_release.factor = factor
	wheel_release.position = position
	wheel_release.global_position = position
	wheel_release.pressed = false
	root.push_input(wheel_release, true)
	await process_frame


func _drag_vertical_slider(slider: VSlider, toward_maximum: bool, touch_input: bool, finger_index: int) -> void:
	var transform := slider.get_global_transform_with_canvas()
	var start_fraction := 0.92 if toward_maximum else 0.08
	var end_fraction := 0.08 if toward_maximum else 0.92
	var start := transform * Vector2(slider.size.x * 0.5, slider.size.y * start_fraction)
	var finish := transform * Vector2(slider.size.x * 0.5, slider.size.y * end_fraction)
	var previous := start
	if touch_input:
		_touch(finger_index, start, true)
		await process_frame
		for step in range(1, 7):
			var next := start.lerp(finish, float(step) / 6.0)
			_drag_touch(finger_index, previous, next - previous)
			await process_frame
			previous = next
		_touch(finger_index, finish, false)
		await process_frame
	else:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.button_mask = MOUSE_BUTTON_MASK_LEFT
		press.position = start
		press.global_position = start
		press.pressed = true
		root.push_input(press, true)
		await process_frame
		for step in range(1, 7):
			var next := start.lerp(finish, float(step) / 6.0)
			var motion := InputEventMouseMotion.new()
			motion.position = next
			motion.global_position = next
			motion.relative = next - previous
			motion.screen_relative = next - previous
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(motion, true)
			await process_frame
			previous = next
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		release.position = finish
		release.global_position = finish
		release.pressed = false
		root.push_input(release, true)
		await process_frame


func _move_mouse_to(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	motion.relative = Vector2.ZERO
	motion.screen_relative = Vector2.ZERO
	root.push_input(motion, true)
	await process_frame


func _pinch_map(
	map: Control,
	midpoint_local: Vector2,
	start_radius: float,
	end_radius: float,
	first_index: int,
	second_index: int,
	cancel_release: bool = false,
	midpoint_delta: Vector2 = Vector2.ZERO
) -> void:
	var transform := map.get_global_transform_with_canvas()
	var first_start := transform * (midpoint_local + Vector2(-start_radius, 0.0))
	var second_start := transform * (midpoint_local + Vector2(start_radius, 0.0))
	var first_end := transform * (midpoint_local + midpoint_delta + Vector2(-end_radius, 0.0))
	var second_end := transform * (midpoint_local + midpoint_delta + Vector2(end_radius, 0.0))
	_touch(first_index, first_start, true)
	_touch(second_index, second_start, true)
	await process_frame
	_drag_touch(first_index, first_start, first_end - first_start)
	_drag_touch(second_index, second_start, second_end - second_start)
	await process_frame
	_touch(first_index, first_end, false, cancel_release)
	_touch(second_index, second_end, false, cancel_release)
	await process_frame


func _pan_map_to_bound(atlas: Control, map: Control, axis: StringName, target: float, touch_input: bool) -> bool:
	for _drag in range(12):
		var current := float(atlas.get("map_scroll_x")) if axis == &"x" else float(atlas.get("map_scroll_y"))
		if is_equal_approx(current, target):
			break
		var increase_scroll := target > current
		var start_local := Vector2.ZERO
		var delta_local := Vector2.ZERO
		if axis == &"x":
			start_local = Vector2(map.size.x * (0.82 if increase_scroll else 0.18), map.size.y * 0.5)
			delta_local = Vector2(map.size.x * (-0.65 if increase_scroll else 0.65), 0.0)
		else:
			start_local = Vector2(map.size.x * 0.5, map.size.y * (0.82 if increase_scroll else 0.18))
			delta_local = Vector2(0.0, map.size.y * (-0.65 if increase_scroll else 0.65))
		var transform := map.get_global_transform_with_canvas()
		await _drag_pointer(transform * start_local, transform.basis_xform(delta_local), touch_input)
	var actual := float(atlas.get("map_scroll_x")) if axis == &"x" else float(atlas.get("map_scroll_y"))
	return _check(is_equal_approx(actual, target),
		"Map swipes should reach and clamp the %s pan position at %.2f (got %.2f)." % [axis, target, actual])


func _check_atlas_pin_alignment(atlas: Control, world_map: Control, pin: Control) -> bool:
	var tip_offset: Vector2 = pin.get("tip_offset")
	var pin_tip_screen := pin.get_global_transform_with_canvas() * tip_offset
	var destination_id: StringName = pin.get("destination_id")
	var authored_tips: Dictionary = atlas.get("_pin_tips_world")
	var authored_tip: Vector2 = authored_tips.get(destination_id, Vector2(-1.0, -1.0))
	var map_tip_screen: Vector2 = atlas.call("map_to_screen", authored_tip)
	var helper_tip_screen: Vector2 = atlas.call("get_pin_tip_screen", destination_id)
	return _check(pin_tip_screen.distance_to(map_tip_screen) < 1.0
			and helper_tip_screen.distance_to(map_tip_screen) < 1.0
			and world_map.get_global_transform_with_canvas().x.length() > 0.0,
		"The pin's visually transformed tip should match its authored map point through zoom and pan.")


func _rect_matches(actual: Rect2, expected: Rect2) -> bool:
	return actual.position.distance_to(expected.position) < 0.5 and actual.size.distance_to(expected.size) < 0.5


func _review_gameplay_layouts(hud: TouchControlsHUD, level_name: String) -> bool:
	var gear := hud.find_child("PauseGear", true, false) as Control
	var jump := hud.find_child("Jump", true, false) as Control
	var slide := hud.find_child("Slide", true, false) as Control
	var expression_picker := hud.find_child("Expressions", true, false) as Control
	var picker := hud.find_child("EmojiPicker", true, false)
	var gameplay_hotbar := hud.find_child("InventoryHotbarHUD", true, false) as Control
	var gear_shortcuts: Array[Control] = []
	for slot in PlayerHotbar.SLOT_COUNT:
		var button := hud.find_child("GearHotbarSlot%d" % (slot + 1), true, false) as Control
		if button != null:
			gear_shortcuts.append(button)
	for profile: String in LANDSCAPE_SIZES:
		if not await _resize_for_review(LANDSCAPE_SIZES[profile]):
			return false
		if not _check_controls_fit([gear, jump, slide, expression_picker, gameplay_hotbar], profile + " HUD"):
			return false
		if not _check(gear_shortcuts.size() == PlayerHotbar.SLOT_COUNT,
				profile + " Gear exposes all six shortcut buttons."):
			return false
		var hotbar_rect := _viewport_rect(gameplay_hotbar)
		if not _check(not hotbar_rect.intersects(_viewport_rect(jump))
				and not hotbar_rect.intersects(_viewport_rect(slide)),
				profile + " gameplay hotbar stays clear of Jump and Slide."):
			return false
		var safe_bounds := SAFE_AREA.view_bounds(root)
		var gear_rect := _viewport_rect(gear)
		if not _check(gear_rect.get_center().y <= safe_bounds.position.y + gear_rect.size.y
				and gear_rect.get_center().x >= safe_bounds.end.x - gear_rect.size.x,
			profile + " Gear should stay anchored in the top-right safe area."):
			return false
		var expression_rect := _viewport_rect(expression_picker)
		var gear_touch_rect := gear_rect.grow(float(gear.get("hit_padding")))
		var expressions_touch_rect := expression_rect.grow(float(expression_picker.get("hit_padding")))
		if not _check(expression_rect.position.y >= gear_rect.end.y
				and not gear_touch_rect.intersects(expressions_touch_rect),
			profile + " Expressions should sit below Pause with disjoint padded touch targets."):
			return false
		if not await _capture_layout(profile, "%s-hud" % level_name.to_snake_case()):
			return false
		_click(_center(expression_picker), true)
		await process_frame
		var expression_panel := picker.find_child("ExpressionPicker", true, false) as Control
		if not _check(picker.call("is_open") and expression_panel != null and expression_panel.is_visible_in_tree(),
			profile + " %s opens Expressions from the safe target." % level_name):
			return false
		if not await _capture_layout(profile, "%s-expressions-open" % level_name.to_snake_case()):
			return false
		picker.call("close_picker")
		await process_frame
		if not _check(not picker.call("is_open") and not hud.menu_open,
			profile + " closing Expressions leaves the journal closed."):
			return false
		_click(_center(gear), true)
		await process_frame
		var resume := hud.find_child("ResumeButton", true, false) as BaseButton
		if not _check(paused, profile + " HUD Pause should open the journal."):
			return false
		for _frame in range(60):
			if resume != null and resume.is_visible_in_tree():
				break
			await process_frame
		if not _check_controls_fit([resume], profile + " Pause Journal"):
			return false
		var gear_tab := hud.find_child("GearTabButton", true, false) as BaseButton
		if not _check_controls_fit([gear_tab], profile + " Journal tabs"):
			return false
		_click(_center(gear_tab), true)
		await process_frame
		var inventory_heading := hud.find_child("InventoryTitleLabel", true, false) as Control
		var inventory_grid := hud.find_child("InventoryGrid", true, false) as Control
		if not _check_controls_fit([inventory_heading, inventory_grid], profile + " Gear inventory"):
			return false
		if not _check(_viewport_rect(inventory_heading).end.y <= _viewport_rect(inventory_grid).position.y,
			profile + " Inventory heading should have its own space above the slots."):
			return false
		var inventory_hint := hud.find_child("InventoryHint", true, false) as Control
		var clear_shortcut := hud.find_child("ClearShortcutButton", true, false) as Control
		var gear_controls: Array[Control] = [inventory_hint, clear_shortcut]
		gear_controls.append_array(gear_shortcuts)
		if not _check_controls_fit(gear_controls, profile + " Gear shortcut row and Clear"):
			return false
		if not await _capture_layout(profile, "journal-gear"):
			return false
		for page_name in ["Map", "Journal"]:
			var tab := hud.find_child(page_name + "TabButton", true, false) as BaseButton
			if not _check_controls_fit([tab], profile + " Journal tabs"):
				return false
			_click(_center(tab), true)
			await process_frame
			if not await _capture_layout(profile, "journal-" + page_name.to_lower()):
				return false
		var options_tab := hud.find_child("OptionsTabButton", true, false) as BaseButton
		if not _check_controls_fit([options_tab], profile + " Journal tabs"):
			return false
		_click(_center(options_tab), true)
		await process_frame
		var quit_button := hud.find_child("QuitToMainMenuButton", true, false) as BaseButton
		var settings_page := hud.find_child("SettingsPage", true, false) as OptionsContent
		if not _check_options_index_bounds(settings_page, [quit_button, resume], profile + " Journal Options"):
			return false
		if not await _capture_layout(profile, "journal-options"):
			return false
		var audio := hud.find_child("AudioSectionButton", true, false) as Button
		_click(_center(audio), true)
		audio.grab_focus()
		_gamepad_button(JOY_BUTTON_DPAD_DOWN)
		await process_frame
		if not await _capture_layout(profile, "journal-options-camera-focus"):
			return false
		_click(_center(resume), true)
		await process_frame
		if not _check(not paused and not hud.menu_open, profile + " Resume should restore gameplay."):
			return false

	var bounds := SAFE_AREA.view_bounds(root)
	var start := bounds.position + bounds.size * Vector2(0.22, 0.78)
	var press := InputEventScreenTouch.new()
	press.index = 1
	press.position = start
	press.pressed = true
	root.push_input(press, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = start + Vector2(-35.0, 0.0)
	drag.relative = Vector2(-35.0, 0.0)
	root.push_input(drag, true)
	var jump_press := InputEventScreenTouch.new()
	jump_press.index = 2
	jump_press.position = _center(jump)
	jump_press.pressed = true
	root.push_input(jump_press, true)
	var input := hud.chibi_input
	if not _check(input.get("_touch_move") != Vector2.ZERO and input.get("_touch_jump_held"),
		"Movement and Jump should work together before resizing."):
		return false
	if not await _resize_for_review(LANDSCAPE_SIZES["reference"]):
		return false
	return _check(input.get("_touch_move") == Vector2.ZERO and not input.get("_touch_jump_held"),
		"Changing the window should release held movement and jump.")


func _resize_for_review(window_size: Vector2i) -> bool:
	root.size = window_size
	for _frame in range(10):
		await process_frame
		if root.size == window_size:
			break
	await process_frame
	return _check(root.size == window_size, "Expected window size %s, got %s." % [window_size, root.size])


func _check_rooftop_ribbon(map: Control, context: String) -> bool:
	var ribbon := map.get_node("WorldMap/RooftopGymPin/Ribbon") as Control
	var title := ribbon.get_node("TitleLabel") as Label
	var map_rect := _viewport_rect(map)
	var ribbon_rect := _viewport_rect(ribbon)
	return _check(title.text == "Rooftop Gym" and map_rect.encloses(ribbon_rect),
		"%s should show the entire Rooftop ribbon (%s within %s)." % [context, ribbon_rect, map_rect])


func _check_options_index_bounds(page: OptionsContent, controls: Array[Control], screen: String) -> bool:
	for caption in OptionsContent.SECTION_NAMES:
		controls.append(page.find_child(caption + "SectionButton", true, false) as Control)
	return _check_controls_fit(controls, screen)


func _check_controls_fit(controls: Array[Control], screen: String) -> bool:
	var bounds := SAFE_AREA.view_bounds(root).grow(2.0)
	for control in controls:
		if not _check(control != null and control.is_visible_in_tree(), screen + " should show all controls."):
			return false
		var rect := _viewport_rect(control)
		if not _check(rect.has_area() and bounds.encloses(rect),
			"%s %s should fit inside %s, got %s." % [screen, control.name, bounds, rect]):
			return false
	return true


func _viewport_rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)


func _capture_layout(profile: String, screen: String) -> bool:
	var folder := OS.get_environment("CHIBI_LAYOUT_CAPTURE_DIR")
	if folder.is_empty():
		return true
	if not _check(DisplayServer.get_name() != "headless", "Captures need a graphical run."):
		return false
	for _frame in range(3):
		await RenderingServer.frame_post_draw
	var path := folder.path_join("%s-%s.png" % [profile, screen])
	var image := root.get_texture().get_image()
	return _check(image != null and image.get_size() == root.size and image.save_png(path) == OK,
		"Could not save %s at window size %s." % [path, root.size])


func _select_pin(atlas: Control, map_viewport: Control, postcard: Control, launch_button: BaseButton, destination: StringName, pin: BaseButton, main_menu: Node, touch_input: bool) -> bool:
	var pin_visible := await _move_pin_into_view(atlas, map_viewport, destination, touch_input)
	if not pin_visible:
		return _check(false, "Destination %s should be reachable within the map bounds." % destination)
	if not _check(pin.is_visible_in_tree(), "The %s destination pin should remain visible." % destination):
		return false
	_click(_pin_center(atlas, destination), touch_input)
	await process_frame
	if not _check(StringName(atlas.get("selected_destination_id")) == destination, "Selecting %s should update atlas selection." % destination):
		return false
	if not _check(StringName(postcard.get("current_destination")) == destination, "Selecting %s should update the postcard." % destination):
		return false
	if not _check(not str(postcard.get("availability_label")).is_empty(), "The %s postcard should show availability." % destination):
		return false
	if destination in [&"lake", &"first_steps"]:
		if not _check_pending_cta(postcard, launch_button, destination):
			return false
		_click(_center(launch_button), touch_input)
		await process_frame
		if not _check(current_scene == main_menu and atlas.is_visible_in_tree(), "Selecting or clicking Play for %s must not launch it." % destination):
			return false
	else:
		if not _check(not launch_button.disabled, "%s should enable postcard Play." % destination):
			return false
		var launch_label := postcard.get_node_or_null("LaunchButton/LaunchLabel") as Label
		if not _check(postcard.get("availability_label") == "Available" and launch_label != null and launch_label.text == "Play", "%s should show its available Play CTA." % destination):
			return false
		if not _check(current_scene == main_menu and atlas.is_visible_in_tree(), "Selecting %s must not launch it." % destination):
			return false
	return true


func _check_pin_title(pin: BaseButton, expected_title: String) -> bool:
	return _check(pin.accessibility_name == expected_title and pin.tooltip_text == expected_title, "Pin title should be '%s'." % expected_title)


func _check_postcard_copy(postcard: Control, expected_title: String, expected_lead_in: String) -> bool:
	var title_label := postcard.get_node_or_null("TitleLabel") as Label
	var lead_label := postcard.get_node_or_null("LeadInLabel") as RichTextLabel
	if not _check(title_label != null and title_label.text == expected_title, "Postcard title should be '%s'." % expected_title):
		return false
	if not _check(str(postcard.get("lead_in_text")) == expected_lead_in, "Postcard lead-in should be '%s'." % expected_lead_in):
		return false
	var italic_markup := "[i]%s[/i]" % expected_lead_in
	return _check(lead_label != null and lead_label.bbcode_enabled and lead_label.text.contains(italic_markup), "Postcard lead-in should render '%s' in italics." % expected_lead_in)


func _check_focus_berry_interactions(atlas: Control, postcard: Control, launch_button: BaseButton, available: bool) -> bool:
	var focus_berry := postcard.get_node_or_null("LaunchButton/FocusBerry") as TextureRect
	var launch_label := postcard.get_node_or_null("LaunchButton/LaunchLabel") as Label
	var back_button := atlas.get_node_or_null("DesignCanvas/BackButton") as BaseButton
	if not _check(focus_berry != null and launch_label != null and back_button != null,
		"The postcard should provide its FocusBerry, centered LaunchLabel, and atlas Back control."):
		return false
	var label_position := launch_label.position
	var label_size := launch_label.size
	if not _check(label_position.is_equal_approx(Vector2.ZERO)
		and label_size.is_equal_approx(launch_button.size)
		and launch_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
		and launch_label.vertical_alignment == VERTICAL_ALIGNMENT_CENTER,
		"LaunchLabel should fill the Play button and keep its text centered behind FocusBerry."):
		return false
	launch_button.emit_signal("mouse_exited")
	back_button.grab_focus()
	await process_frame
	if not _check_focus_berry_state(focus_berry, false, "neutral", launch_label, label_position, label_size):
		return false
	if not available:
		if not _check(launch_button.disabled and launch_button.focus_mode == Control.FOCUS_NONE,
			"An unavailable destination should disable Play and remove it from keyboard focus."):
			return false
		launch_button.emit_signal("mouse_entered")
		if not _check_focus_berry_state(focus_berry, false, "hover on an unavailable destination", launch_label, label_position, label_size):
			return false
		launch_button.emit_signal("mouse_exited")
		await process_frame
		if not _check(root.gui_get_focus_owner() == back_button,
			"An unavailable Play control should reject focus."):
			return false
		return _check_focus_berry_state(focus_berry, false, "focus attempt on an unavailable destination", launch_label, label_position, label_size)

	if not _check(not launch_button.disabled and launch_button.focus_mode == Control.FOCUS_ALL,
		"An available destination should allow Play focus and hover feedback."):
		return false
	launch_button.emit_signal("mouse_entered")
	if not _check_focus_berry_state(focus_berry, true, "hover enter", launch_label, label_position, label_size):
		return false
	launch_button.emit_signal("mouse_exited")
	if not _check_focus_berry_state(focus_berry, false, "hover exit", launch_label, label_position, label_size):
		return false
	launch_button.grab_focus()
	await process_frame
	if not _check_focus_berry_state(focus_berry, true, "focus enter", launch_label, label_position, label_size):
		return false
	launch_button.emit_signal("mouse_entered")
	if not _check_focus_berry_state(focus_berry, true, "overlap before hover exit", launch_label, label_position, label_size):
		return false
	launch_button.emit_signal("mouse_exited")
	if not _check_focus_berry_state(focus_berry, true, "focus remains after hover exit", launch_label, label_position, label_size):
		return false
	back_button.grab_focus()
	await process_frame
	if not _check_focus_berry_state(focus_berry, false, "focus exit", launch_label, label_position, label_size):
		return false
	launch_button.grab_focus()
	await process_frame
	launch_button.emit_signal("mouse_entered")
	if not _check_focus_berry_state(focus_berry, true, "overlap before focus exit", launch_label, label_position, label_size):
		return false
	back_button.grab_focus()
	await process_frame
	if not _check_focus_berry_state(focus_berry, true, "hover remains after focus exit", launch_label, label_position, label_size):
		return false
	launch_button.emit_signal("mouse_exited")
	return _check_focus_berry_state(focus_berry, false, "both hover and focus exited", launch_label, label_position, label_size)


func _check_focus_berry_state(focus_berry: TextureRect, expected_visible: bool, state: String, launch_label: Label, label_position: Vector2, label_size: Vector2) -> bool:
	var button := focus_berry.get_parent() as BaseButton
	var mobile := OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")
	var zoom := 1.08 if mobile else 1.055
	var expected_scale := Vector2.ONE * zoom if expected_visible else Vector2.ONE
	if not _check(button.scale.is_equal_approx(expected_scale) and button.pivot_offset.is_equal_approx(button.size * 0.5),
		"Postcard Play should scale about its center at %s." % state):
		return false
	if not _check(focus_berry.visible == expected_visible, "FocusBerry visibility should be %s at %s." % [str(expected_visible), state]):
		return false
	return _check_launch_label_rect(launch_label, label_position, label_size, state)


func _check_launch_label_rect(launch_label: Label, expected_position: Vector2, expected_size: Vector2, state: String) -> bool:
	return _check(launch_label.position.is_equal_approx(expected_position)
		and launch_label.size.is_equal_approx(expected_size),
		"FocusBerry state '%s' should leave the centered LaunchLabel rect unchanged." % state)


func _check_pending_cta(postcard: Control, launch_button: BaseButton, destination: StringName) -> bool:
	var launch_label := postcard.get_node_or_null("LaunchButton/LaunchLabel") as Label
	if not _check(launch_button.disabled and launch_label != null and launch_label.text == "Coming soon", "Pending %s should expose one disabled Coming soon CTA." % destination):
		return false
	if not _check(postcard.get_node_or_null("AvailabilityFrame") == null, "Pending %s should not repeat Coming soon in an availability chip." % destination):
		return false
	if not _check(_count_visible_label_text(postcard, "Coming soon") == 1, "Pending %s should show exactly one Coming soon label." % destination):
		return false
	return _check(str(postcard.get("availability_label")) == "Coming soon", "Pending %s availability should be Coming soon." % destination)


func _check_atlas_launch_failure_recovery(main_menu: Node, atlas: Control, postcard: Control, launch_button: BaseButton) -> bool:
	launch_button.grab_focus()
	var previous_focus := root.gui_get_focus_owner()
	var launch_label := postcard.get_node_or_null("LaunchButton/LaunchLabel") as Label
	var error_label := postcard.get_node_or_null("LaunchErrorLabel") as Label
	# A valid texture resource exercises the failed PackedScene cast without a missing-file error.
	atlas.emit_signal("launch_requested", "res://ui/menu/art/atlas/pins/intro.png")
	var recovered := false
	for _frame in range(180):
		if not bool(main_menu.get("_transitioning")) and atlas.is_visible_in_tree() \
				and launch_label != null and launch_label.text == "Retry" \
				and error_label != null and error_label.is_visible_in_tree() \
				and root.gui_get_focus_owner() == previous_focus:
			recovered = true
			break
		await process_frame
	if not _check(recovered, "A failed atlas load should return to the visible atlas and restore the previously focused Launch control."):
		return false
	if not _check(launch_label != null and launch_label.text == "Retry" and not launch_button.disabled
		and launch_button.focus_mode == Control.FOCUS_ALL,
		"A failed load should turn postcard Play into an enabled, focusable Retry action."):
		return false
	if not _check(error_label != null and error_label.is_visible_in_tree() and not error_label.text.is_empty(),
		"A failed load should show its recovery message on the postcard."):
		return false
	if not _check(root.get_node_or_null("AtlasCloudTransition") == null
		and root.get_node_or_null("TransitionRevealOwner") == null,
		"A failed load should leave no cloud transition or reveal helper behind."):
		return false
	return _check(current_scene == main_menu and root.gui_get_focus_owner() == launch_button,
		"The atlas remains current and keyboard focus stays on Retry after a failed load.")


func _count_visible_label_text(node: Node, target_text: String) -> int:
	var count := 0
	var label := node as Label
	if label != null and label.is_visible_in_tree() and label.text == target_text:
		count += 1
	for child in node.get_children():
		count += _count_visible_label_text(child, target_text)
	return count


func _move_pin_into_view(atlas: Control, map_viewport: Control, destination: StringName, touch_input: bool) -> bool:
	var viewport_rect := Rect2(Vector2.ZERO, map_viewport.size)
	var min_x := float(atlas.get("map_scroll_min_x"))
	var max_x := float(atlas.get("map_scroll_max_x"))
	var min_y := float(atlas.get("map_scroll_min_y")) if atlas.get("map_scroll_min_y") != null else 0.0
	var max_y := float(atlas.get("map_scroll_max_y"))
	for _attempt in range(12):
		var screen_point := _pin_center(atlas, destination)
		var local_point := map_viewport.get_global_transform_with_canvas().affine_inverse() * screen_point
		if viewport_rect.has_point(local_point):
			return true
		var scroll_x := float(atlas.get("map_scroll_x"))
		var scroll_y := float(atlas.get("map_scroll_y"))
		if local_point.x < viewport_rect.position.x and scroll_x > min_x + 0.01:
			await _drag_map_axis(map_viewport, &"x", 1.0, touch_input)
		elif local_point.x >= viewport_rect.end.x and scroll_x < max_x - 0.01:
			await _drag_map_axis(map_viewport, &"x", -1.0, touch_input)
		elif local_point.y < viewport_rect.position.y and scroll_y > min_y + 0.01:
			await _drag_map_axis(map_viewport, &"y", 1.0, touch_input)
		elif local_point.y >= viewport_rect.end.y and scroll_y < max_y - 0.01:
			await _drag_map_axis(map_viewport, &"y", -1.0, touch_input)
		else:
			return false
	return false


func _drag_map_axis(map_viewport: Control, axis: StringName, direction: float, touch_input: bool) -> void:
	var transform := map_viewport.get_global_transform_with_canvas()
	var start_local := Vector2.ZERO
	var delta_local := Vector2.ZERO
	if axis == &"x":
		start_local = Vector2(map_viewport.size.x * (0.10 if direction > 0.0 else 0.90), map_viewport.size.y * 0.5)
		delta_local = Vector2(map_viewport.size.x * 0.75 * direction, 0.0)
	else:
		start_local = Vector2(map_viewport.size.x * 0.5, map_viewport.size.y * (0.10 if direction > 0.0 else 0.90))
		delta_local = Vector2(0.0, map_viewport.size.y * 0.75 * direction)
	await _drag_pointer(transform * start_local, transform.basis_xform(delta_local), touch_input)


func _pin_center(atlas: Control, destination: StringName) -> Vector2:
	return atlas.call("get_pin_center_screen", destination)


func _drag_map(map_viewport: Control, direction: float, touch_input: bool) -> void:
	var transform := map_viewport.get_global_transform_with_canvas()
	var start_fraction := 0.10 if direction > 0.0 else 0.90
	var start := transform * Vector2(map_viewport.size.x * start_fraction, map_viewport.size.y * 0.5)
	var local_delta := Vector2(map_viewport.size.x * 0.75 * direction, 0.0)
	await _drag_pointer(start, transform.basis_xform(local_delta), touch_input)


func _drag_pointer(start: Vector2, screen_delta: Vector2, touch_input: bool) -> void:
	var end := start + screen_delta
	if touch_input:
		var press := InputEventScreenTouch.new()
		press.index = 1
		press.position = start
		press.pressed = true
		root.push_input(press, true)
		var drag := InputEventScreenDrag.new()
		drag.index = 1
		drag.position = end
		drag.relative = end - start
		root.push_input(drag, true)
		var release := InputEventScreenTouch.new()
		release.index = 1
		release.position = end
		release.pressed = false
		root.push_input(release, true)
	else:
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.button_mask = MOUSE_BUTTON_MASK_LEFT
		press.position = start
		press.global_position = start
		press.pressed = true
		root.push_input(press, true)
		var motion := InputEventMouseMotion.new()
		motion.position = end
		motion.global_position = end
		motion.relative = end - start
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		release.position = end
		release.global_position = end
		release.pressed = false
		root.push_input(release, true)
	await process_frame


func _click(position: Vector2, touch_input: bool) -> void:
	if touch_input:
		for pressed in [true, false]:
			var finger := InputEventScreenTouch.new()
			finger.index = 1
			finger.position = position
			finger.pressed = pressed
			root.push_input(finger, true)
	else:
		for pressed in [true, false]:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
			mouse.position = position
			mouse.global_position = position
			mouse.pressed = pressed
			root.push_input(mouse, true)


func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	root.push_input(event)


func _gamepad_button(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)


func _gamepad_axis(axis: int, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	root.push_input(event)
	var release := InputEventJoypadMotion.new()
	release.axis = axis
	release.axis_value = 0.0
	root.push_input(release)


## Waits by the clock, not by frames: headless frames are almost instant, and a
## busy machine can run many of them before a level has finished loading.
func _wait_for_scene(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + SCENE_LOAD_TIMEOUT_MSEC
	while true:
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return false


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
