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
const INTRO_SCENE_PATH := "res://levels/act_i/opening.tscn"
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
			and not launch_button.disabled and default_join != null and not default_join.visible,
		"Rooftop Gym should offer Play and hide Join by IP during normal play."):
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
	if not _check(not launch_button.disabled and intro_join != null and not intro_join.visible, "Intro should offer solo Play."):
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
	if not _check(rooftop_join != null and not rooftop_join.visible, "Normal play hides Join by IP on Rooftop Gym."):
		return
	# Launch the solo Act I opening through its postcard.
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
		_fail("Intro Play should launch the Act I opening.")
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
	if not _check_intro_ride(current_scene):
		return
	if not await _exit_intro(touch_input):
		return
	var returned_atlas := current_scene.get_node_or_null("AtlasPreview") as Control
	if not _check(returned_atlas != null and returned_atlas.is_visible_in_tree()
			and StringName(returned_atlas.get("selected_destination_id")) == &"intro",
			"Leaving the ride should restore the Intro postcard."):
		return
	var returned_postcard := returned_atlas.get_node_or_null("DesignCanvas/Postcard") as Control
	var returned_play := returned_postcard.get_node_or_null("LaunchButton") as BaseButton if returned_postcard != null else null
	if not _check(returned_play != null and not returned_play.disabled, "Intro should remain playable after returning."):
		return
	_click(_center(returned_play), touch_input)
	if not await _wait_for_scene(INTRO_SCENE_PATH):
		_fail("Intro should launch again after leaving the ride.")
		return
	# The replay also uses the cloud transition. Wait for its reveal before
	# advancing the story so the house is visible to graphical captures.
	var reveal_deadline := Time.get_ticks_msec() + SCENE_LOAD_TIMEOUT_MSEC
	while (root.get_node_or_null("AtlasCloudTransition") != null
			or root.get_node_or_null("TransitionRevealOwner") != null) 			and Time.get_ticks_msec() < reveal_deadline:
		await process_frame
	if not _check(root.get_node_or_null("AtlasCloudTransition") == null
			and root.get_node_or_null("TransitionRevealOwner") == null,
			"The replay cloud cover and reveal owner should be freed before advancing."):
		return
	if not _check_intro_ride(current_scene):
		return
	# Advance the actual scene's story clock to verify the same exit inside.
	current_scene.call("advance", 98.0)
	if not _check(current_scene.get("phase") == &"wait" and current_scene.get("photo_ready"),
			"The family waits for Chibi to join the picture."):
		return
	current_scene.call("set_player_position", Vector3(0, -.45, 3.5))
	current_scene.call("request_photo_join")
	current_scene.call("advance", 22.0)
	if not _check(StringName(current_scene.get("phase")) == &"inside", "Act I should reach the house interior."):
		return
	if not await _exit_intro(touch_input):
		return
	returned_atlas = current_scene.get_node_or_null("AtlasPreview") as Control
	if not _check(returned_atlas != null and returned_atlas.is_visible_in_tree()
			and StringName(returned_atlas.get("selected_destination_id")) == &"intro",
			"Leaving the house should restore the Intro postcard."):
		return
	_gamepad_button(JOY_BUTTON_B)
	await create_timer(0.5).timeout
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
	if not _check(map_viewport != null and launch_button != null and first_steps_pin != null and intro_pin != null and lake_pin != null and rooftop_pin != null, "The reopened atlas should restore its map and all destination controls."):
		return

	_gamepad_axis(JOY_AXIS_LEFT_X, 1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == rooftop_pin, "Controller stick right should focus default Rooftop Gym from Back."):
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

	if not await _verify_adaptive_rooftop_flow(touch_input):
		return
	if not await _wait_for_scene(TITLE_SCENE_PATH):
		_fail("Return to Atlas should return to the title.")
		return
	await create_timer(0.5).timeout
	returned_atlas = current_scene.get_node_or_null("AtlasPreview") as Control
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


func _verify_adaptive_rooftop_flow(touch_input: bool) -> bool:
	var gym := current_scene as RooftopGymController
	var session := current_scene.get_node_or_null("AdaptiveSession")
	var player := current_scene.get_node_or_null("Player") as ChibiPlayer
	if not _check(gym != null and session != null and player != null,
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
	var controls := options.find_child("ControlsSectionButton", true, false) as Button
	var graphics := options.find_child("GraphicsSectionButton", true, false) as Button
	if not _check(audio.has_focus() and audio.accessibility_description == "Current section"
			and camera.is_visible_in_tree() and controls.is_visible_in_tree() and graphics.is_visible_in_tree(),
			"Title Options should open on Audio and show Camera, Controls and Graphics in its index."):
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
	if not _check(sensitivity.is_visible_in_tree() and not invert.is_visible_in_tree(),
			"Camera should hold Sensitivity, and leave Invert Y to Controls."):
		return false
	if not await _capture_layout(profile, "camera"):
		return false
	_click(_center(controls), touch_input)
	await process_frame
	_click(_center(invert), touch_input)
	var guide_button := options.find_child("ViewControlsButton", true, false) as Button
	if not await _capture_layout(profile, "controls"):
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


func _input_layout(touch_input: bool) -> String:
	return "touch" if touch_input else "desktop"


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


func _check_intro_ride(scene: Node) -> bool:
	if not _check(scene != null and scene.has_method("advance") and scene.get_script() != null,
			"Intro should load its opening controller."):
		return false
	if not _check(scene.get("phase") == &"ride",
			"Intro should begin with the Act I ride."):
		return false
	var ride := scene.get_node_or_null("Ride")
	var camera := scene.get_node_or_null("Ride/Vehicle/Camera") as Camera3D
	if not _check(ride != null and camera != null and root.get_camera_3d() == camera,
			"The real backseat camera should be active during the ride."):
		return false
	scene.set("automatic", false)
	var before := float(ride.get("elapsed"))
	scene.call("advance", 0.5)
	return _check(float(ride.get("elapsed")) > before and StringName(scene.get("phase")) == &"ride",
		"The backseat ride should advance its own route clock.")


func _exit_intro(touch_input: bool) -> bool:
	if touch_input:
		var button := current_scene.get_node_or_null("Overlay/ReturnToAtlas") as Control
		if current_scene.get("phase") != &"ride":
			button = current_scene.get("adaptive_actor").hud.get_node_or_null("HUDRoot/PauseGear") as Control
		if not _check(button != null and button.is_visible_in_tree(),
				"Act I should provide a visible touch pause control."):
			return false
		_click(_center(button), true)
	else:
		for pressed in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.physical_keycode = KEY_ESCAPE
			key.pressed = pressed
			root.push_input(key, true)
	# Escape and touch both pause the current story. Choosing to leave
	# explicitly protects the player's adventure and independent pages.
	await create_timer(.40, true).timeout
	var book = current_scene.get("book")
	if not _check(paused and book.hud.menu_open and book.journal != null,
			"The story journal opens without discarding the current game."):
		return false
	var leave := book.journal._settings_control._footer as Button
	if not _check(leave != null and leave.is_visible_in_tree(), "Options offers a return to the Atlas."):
		return false
	_click(_center(leave), touch_input)
	await create_timer(.22, true).timeout
	var confirm := book._confirm.find_child("SaveAndReturn", true, false) as Button
	if not _check(confirm != null and confirm.is_visible_in_tree(), "Leaving the story needs confirmation."):
		return false
	_click(_center(confirm), touch_input)
	if not await _wait_for_scene(TITLE_SCENE_PATH):
		_fail("The Act I return control should reopen the title and Atlas.")
		return false
	await create_timer(0.5).timeout
	return true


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
