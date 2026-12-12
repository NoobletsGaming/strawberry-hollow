extends SceneTree

const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const NATURE_SCENE_PATH := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const NATURE_ID: StringName = &"nature_obstacle_course"
const FIRST_STEPS_ID: StringName = &"first_steps"
const ATLAS_CATALOG = preload("res://ui/menu/atlas/atlas_catalog.gd")
const MAIN_MENU_SCRIPT = preload("res://ui/menu/scripts/main_menu.gd")
const DESKTOP_SIZE := Vector2i(1280, 720)
const LANDSCAPE_TOUCH_SIZE := Vector2i(844, 390)
const SCENE_LOAD_TIMEOUT_MSEC := 60000


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var touch_input := OS.get_cmdline_user_args().has("--mobile-menu")
	var baseline_requested := OS.get_cmdline_user_args().has("--nature-baseline")
	if DisplayServer.get_name() == "headless":
		root.size = LANDSCAPE_TOUCH_SIZE if touch_input else DESKTOP_SIZE
	ProjectSettings.set_setting("chibi/lan/port", 31000 + OS.get_process_id() % 20000)
	var settings := root.get_node_or_null("GameSettings")
	if settings != null:
		settings.set("settings_path_override", "user://nature-atlas-flow-%d-%d.cfg" % [
			OS.get_process_id(), Time.get_ticks_usec(),
		])

	var entry: String = ProjectSettings.get_setting("application/run/main_scene")
	if not _check(change_scene_to_file(entry) == OK, "The configured startup scene should load."):
		return
	await scene_changed
	if not await _wait_for_scene(TITLE_SCENE_PATH):
		_fail("The configured startup did not reach the Title screen.")
		return
	await process_frame

	var title := current_scene
	var play := title.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if not _check(play != null and play.is_visible_in_tree(), "Title Play should be available."):
		return
	await _click(_center(play), touch_input)
	if not await _wait_until(func() -> bool: return title.get_node_or_null("AtlasPreview") != null):
		_fail("Title Play should open the Roaming Atlas.")
		return

	var atlas := title.get_node_or_null("AtlasPreview") as Control
	if not await _wait_for_atlas_interaction(atlas):
		_fail("The Roaming Atlas should finish opening before accepting input.")
		return
	var world_map := atlas.get_node_or_null("DesignCanvas/MapViewport/WorldMap") as Control
	var postcard := atlas.get_node_or_null("DesignCanvas/Postcard") as Control
	var launch_button := postcard.get_node_or_null("LaunchButton") as BaseButton if postcard != null else null
	var nature_pin := world_map.get_node_or_null("NatureObstacleCoursePin") as BaseButton if world_map != null else null
	var first_steps_pin := world_map.get_node_or_null("FirstStepsPin") as BaseButton if world_map != null else null
	var rooftop_pin := world_map.get_node_or_null("RooftopGymPin") as BaseButton if world_map != null else null
	var join_button := postcard.get_node_or_null("JoinByIPButton") as BaseButton if postcard != null else null
	if not _check(atlas != null and world_map != null and postcard != null and launch_button != null
			and nature_pin != null and first_steps_pin != null and rooftop_pin != null and join_button != null,
		"The Atlas should show Rooftop, the retired Valley pin, and the solo Nature Course controls."):
		return
	if not _check(
		StringName(atlas.get("selected_destination_id")) == &"rooftop_gym"
		and StringName(postcard.get("current_destination")) == &"rooftop_gym"
		and not launch_button.disabled and join_button.visible,
		"A fresh Title-to-Play Atlas should select playable Rooftop Gym with Join by IP."
	):
		return

	var nature: Dictionary = atlas.get("catalog").destinations.get(NATURE_ID, {})
	if not _check(
		nature.get("title") == "Nature Obstacle Course"
		and ATLAS_CATALOG.launch_scene(nature) == NATURE_SCENE_PATH
		and not ATLAS_CATALOG.supports_lan(nature),
		"Nature Obstacle Course should launch its enabled solo scene and reject LAN participation."
	):
		return

	# An old explicit Valley selection still resolves to its disabled postcard.
	atlas.call("_set_selected_destination", FIRST_STEPS_ID)
	await process_frame
	if not _check(StringName(atlas.get("selected_destination_id")) == FIRST_STEPS_ID
			and StringName(postcard.get("current_destination")) == FIRST_STEPS_ID
			and launch_button.disabled and launch_button.get_node("LaunchLabel").text == "Coming soon"
			and not join_button.visible,
		"A stale explicit Valley selection should show its Coming soon postcard without Play or Join."):
		return
	atlas.call("_set_selected_destination", &"rooftop_gym")
	await process_frame

	# The fresh default remains the Back neighbor. Nature stays reachable as a
	# playable solo postcard through controller and keyboard focus.
	atlas.call("focus_back")
	await process_frame
	_gamepad_axis(JOY_AXIS_LEFT_X, 1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == rooftop_pin, "Controller Right from Atlas Back should focus default Rooftop Gym."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_Y, 1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == world_map.get_node_or_null("IntroPin"),
		"Controller Down from Rooftop should move focus to the nearby Intro pin."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_Y, 1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == first_steps_pin
			and StringName(atlas.get("selected_destination_id")) == FIRST_STEPS_ID
			and launch_button.disabled and launch_button.get_node("LaunchLabel").text == "Coming soon",
		"Controller Down from Intro should keep the old Valley pin unavailable."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_Y, -1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == nature_pin
			and StringName(atlas.get("selected_destination_id")) == NATURE_ID,
		"Controller Up from Valley should select Nature Obstacle Course."):
		return
	_gamepad_axis(JOY_AXIS_LEFT_X, 1.0)
	await process_frame
	if not _check(root.gui_get_focus_owner() == launch_button,
		"Controller Right from the selected Nature pin should focus postcard Play."):
		return
	if not _check(current_scene == title, "Selecting the Nature Course pin should not launch the scene."):
		return

	# Keyboard can still focus the retired pin and move to Nature. Touch and
	# mouse use the real Nature pin hit area after focus reveals it.
	first_steps_pin.grab_focus()
	await process_frame
	_action(&"ui_up", true)
	_action(&"ui_up", false)
	await process_frame
	if not _check(root.gui_get_focus_owner() == nature_pin
			and StringName(postcard.get("current_destination")) == NATURE_ID,
		"Keyboard Up from the old Valley pin should select Nature Obstacle Course."):
		return
	_action(&"ui_right", true)
	_action(&"ui_right", false)
	await process_frame
	if not _check(root.gui_get_focus_owner() == launch_button,
		"Keyboard Right from the selected Nature pin should focus postcard Play."):
		return
	await _click(_center(nature_pin), touch_input)
	if not _check(StringName(atlas.get("selected_destination_id")) == NATURE_ID
			and StringName(postcard.get("current_destination")) == NATURE_ID
			and not launch_button.disabled
			and not join_button.visible,
		"The course pin should show its playable solo postcard with Join by IP hidden."):
		return

	# Hosted region travel must also refuse this solo destination.
	atlas.call("set_region_transfer_mode", true)
	atlas.call("_set_selected_destination", NATURE_ID)
	await process_frame
	if not _check(launch_button.disabled and not join_button.visible
			and str(postcard.get("availability_label")) == "Solo only",
		"A LAN host's region-transfer Atlas should keep the solo course unavailable."):
		return
	atlas.call("set_region_transfer_mode", false)
	atlas.call("_set_selected_destination", NATURE_ID)
	await process_frame
	if not _check(not launch_button.disabled, "Ordinary solo Atlas Play should be restored after region-transfer mode ends."):
		return

	await _click(_center(launch_button), touch_input)
	if not await _wait_for_scene(NATURE_SCENE_PATH):
		_fail("The Nature Obstacle Course postcard Play should open its standalone scene.")
		return
	await _wait_for_transition_reveal()

	var course := current_scene
	var runner := course.get_node_or_null("Runner") as ParkourController
	var hud: Node = runner.get("touch_hud") if runner != null else null
	var course_controls := course.get_node_or_null("CourseControls") as CanvasLayer
	if not _check(runner != null and hud != null and course_controls != null,
		"The course should provide its production runner, standard pause HUD, and course controls."):
		return
	var expected_profile: StringName = &"baseline" if baseline_requested else &"adaptive"
	if not _check(course.call("get_active_movement_profile") == expected_profile,
		"The ordinary Atlas course entry should use Adaptive, with the developer Baseline argument selecting the comparison."):
		return

	if not await _open_pause(hud, touch_input):
		_fail("The course pause action should open the pause panel.")
		return
	var course_page := hud.find_child("CourseContent", true, false) as Control
	if not _check(course_page != null and course_page.is_visible_in_tree(), "Pause should open the Course journal page."):
		return
	var resume := hud.find_child("ResumeButton", true, false) as BaseButton
	if not _check(resume != null and resume.is_visible_in_tree(), "The course pause panel should provide Resume."):
		return
	await _click(_center(resume), touch_input)
	if not await _wait_until(func() -> bool: return not paused and not bool(hud.get("menu_open"))):
		_fail("Resume should return to the course.")
		return

	if not await _open_pause(hud, touch_input):
		_fail("The course pause panel should reopen.")
		return
	var checkpoint_label := course_page.find_child("CheckpointLabel", true, false) as Label
	var previous_checkpoint := course_page.find_child("PreviousCheckpointButton", true, false) as BaseButton
	var next_checkpoint := course_page.find_child("NextCheckpointButton", true, false) as BaseButton
	var reset_button := course_page.find_child("ResetButton", true, false) as BaseButton
	var return_button := course_page.find_child("ReturnToAtlasButton", true, false) as BaseButton
	if not _check(checkpoint_label != null and previous_checkpoint != null and next_checkpoint != null
			and reset_button != null and return_button != null,
		"The paused course controls should show Checkpoint, Reset, and Return to Atlas."):
		return
	if not _check(checkpoint_label.is_visible_in_tree() and reset_button.is_visible_in_tree()
			and return_button.is_visible_in_tree(),
		"The Checkpoint, Reset, and Return to Atlas controls should be visible while paused."):
		return
	var checkpoint_count := int(course.call("get_checkpoint_count"))
	var checkpoint_index := int(course.call("get_selected_checkpoint_index"))
	if not _check(checkpoint_count > 0, "The course should provide at least one restart checkpoint."):
		return
	if checkpoint_count > 1:
		if touch_input:
			await _click(_center(next_checkpoint), true)
		else:
			_key(KEY_BRACKETRIGHT)
			await process_frame
		var next_index := (checkpoint_index + 1) % checkpoint_count
		if not _check(int(course.call("get_selected_checkpoint_index")) == next_index,
			"Next Checkpoint should select the following course start."):
			return
		if touch_input:
			await _click(_center(previous_checkpoint), true)
		else:
			_gamepad_button(JOY_BUTTON_LEFT_SHOULDER)
			await process_frame
		if not _check(int(course.call("get_selected_checkpoint_index")) == checkpoint_index,
			"Previous Checkpoint should restore the original course start."):
			return
	var marker := course.get_node("Checkpoints").get_child(checkpoint_index) as Marker3D
	runner.global_position = marker.global_position + Vector3.UP
	if touch_input:
		await _click(_center(reset_button), true)
	else:
		_key(KEY_R)
		await process_frame
		if not _check(runner.global_position.is_equal_approx(marker.global_position),
			"Keyboard R should restore the selected checkpoint spawn."):
			return
		runner.global_position = marker.global_position + Vector3.UP
		_gamepad_button(JOY_BUTTON_LEFT_STICK)
		await process_frame
	if not _check(current_scene == course and paused and bool(hud.get("menu_open"))
			and int(course.call("get_selected_checkpoint_index")) == checkpoint_index
			and runner.global_position.is_equal_approx(marker.global_position),
		"Reset should restart the selected checkpoint without leaving the paused course."):
		return
	await _click(_center(return_button), touch_input)
	if not await _wait_for_scene(TITLE_SCENE_PATH):
		_fail("Return to Atlas should return through the normal Title and Atlas route.")
		return
	if not _check(not is_instance_valid(runner),
		"Returning from the course frees its visit-local Adaptive runner and input owner."):
		return
	if not await _wait_until(func() -> bool: return current_scene.get_node_or_null("AtlasPreview") != null):
		_fail("Return to Atlas should restore the course postcard.")
		return
	atlas = current_scene.get_node_or_null("AtlasPreview") as Control
	title = current_scene
	if not await _wait_for_atlas_interaction(atlas):
		_fail("The returned course postcard should finish opening before Atlas Back.")
		return
	postcard = atlas.get_node_or_null("DesignCanvas/Postcard") as Control if atlas != null else null
	launch_button = postcard.get_node_or_null("LaunchButton") as BaseButton if postcard != null else null
	if not _check(atlas != null and postcard != null and launch_button != null
			and StringName(atlas.get("selected_destination_id")) == NATURE_ID
			and StringName(postcard.get("current_destination")) == NATURE_ID
			and not launch_button.disabled,
		"Returning from the course should show its playable postcard again."):
		return

	var back := atlas.get_node_or_null("DesignCanvas/BackButton") as BaseButton
	if not _check(back != null, "Atlas Back should remain available after returning from the course."):
		return
	await _click(_center(back), touch_input)
	if not await _wait_until(func() -> bool: return current_scene == title and title.get_node_or_null("AtlasPreview") == null):
		_fail("Atlas Back should return to Title.")
		return
	play = title.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if not _check(play != null and play.is_visible_in_tree(), "Title Play should be available after Atlas Back."):
		return
	await _click(_center(play), touch_input)
	if not await _wait_until(func() -> bool: return title.get_node_or_null("AtlasPreview") != null):
		_fail("A fresh Title-to-Play entry should reopen the Atlas.")
		return
	atlas = title.get_node_or_null("AtlasPreview") as Control
	if not await _wait_for_atlas_interaction(atlas):
		_fail("The fresh Atlas should finish opening.")
		return
	if not _check(atlas != null and StringName(atlas.get("selected_destination_id")) == &"rooftop_gym",
		"A fresh Atlas should open on Rooftop Gym after the course return flow."):
		return

	back = atlas.get_node_or_null("DesignCanvas/BackButton") as BaseButton
	await _click(_center(back), touch_input)
	if not await _wait_until(func() -> bool: return current_scene.get_node_or_null("AtlasPreview") == null):
		_fail("Atlas Back should close before stale region returns are checked.")
		return
	for requested_id: StringName in [FIRST_STEPS_ID, &"", &"removed_region"]:
		var expected_id: StringName = FIRST_STEPS_ID if requested_id == FIRST_STEPS_ID else &"rooftop_gym"
		if not await _verify_return_selection(requested_id, expected_id):
			return

	print("PASS: Rooftop Atlas default, retired Valley postcard and return, Nature solo route, controller and keyboard navigation, touch or mouse Play, pause/resume, and LAN exclusion")
	quit(0)


func _verify_return_selection(requested_id: StringName, expected_id: StringName) -> bool:
	MAIN_MENU_SCRIPT.request_atlas_return(requested_id)
	if not _check(change_scene_to_file(TITLE_SCENE_PATH) == OK, "A fresh Title scene should load for the Atlas return check."):
		return false
	await scene_changed
	if not await _wait_for_scene(TITLE_SCENE_PATH):
		return _check(false, "The Title should load after an Atlas return request.")
	var title := current_scene
	if not await _wait_until(func() -> bool: return title.get_node_or_null("AtlasPreview") != null):
		return _check(false, "An Atlas return request should reopen the Atlas.")
	var atlas := title.get_node_or_null("AtlasPreview") as Control
	if not await _wait_for_atlas_interaction(atlas):
		return _check(false, "The returned Atlas should finish opening.")
	var postcard := atlas.get_node_or_null("DesignCanvas/Postcard") as Control
	var play := postcard.get_node_or_null("LaunchButton") as BaseButton if postcard != null else null
	var join := postcard.get_node_or_null("JoinByIPButton") as BaseButton if postcard != null else null
	if expected_id == FIRST_STEPS_ID:
		return _check(StringName(atlas.get("selected_destination_id")) == expected_id
				and StringName(postcard.get("current_destination")) == expected_id
				and play != null and play.disabled and play.get_node("LaunchLabel").text == "Coming soon"
				and join != null and not join.visible,
			"A known retired region should return to its disabled Valley postcard.")
	return _check(StringName(atlas.get("selected_destination_id")) == expected_id
			and StringName(postcard.get("current_destination")) == expected_id
			and play != null and not play.disabled and join != null and join.visible,
		"An empty or unknown return region should open default Rooftop Gym with LAN actions.")


func _wait_for_transition_reveal() -> void:
	var deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < deadline:
		if root.get_node_or_null("AtlasCloudTransition") == null \
				and root.get_node_or_null("TransitionRevealOwner") == null:
			return
		await process_frame


func _wait_for_scene(path: String) -> bool:
	var deadline := Time.get_ticks_msec() + SCENE_LOAD_TIMEOUT_MSEC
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


func _wait_for_atlas_interaction(atlas: Control) -> bool:
	return await _wait_until(func() -> bool:
		return is_instance_valid(atlas) and atlas.is_visible_in_tree() and bool(atlas.get("_interaction_enabled"))
	)


func _open_pause(hud: Node, touch_input: bool) -> bool:
	if touch_input:
		var pause_gear := hud.find_child("PauseGear", true, false) as Control
		if pause_gear == null or not pause_gear.is_visible_in_tree():
			return false
		await _click(_center(pause_gear), true)
	else:
		_action(&"ui_cancel", true)
		_action(&"ui_cancel", false)
		await process_frame
	return await _wait_until(func() -> bool: return paused and bool(hud.get("menu_open")))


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
	await process_frame


func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	root.push_input(event)


func _key(keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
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


func _gamepad_button(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	printerr("FAIL: ", message)
	quit(1)
