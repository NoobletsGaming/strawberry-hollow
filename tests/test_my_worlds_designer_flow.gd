extends "res://tests/test_local_worlds_real_store_flow.gd"
## Proves the normal Title → My Worlds → local world → Designer → Pause → Atlas route.
##
## Source checkout:
##   godot --headless --path . --script res://tests/test_my_worlds_designer_flow.gd
##
## Native export QA can copy this script and its parent driver to res://phase164_qa,
## update the parent path above, then select this script as the QA main loop.

var _title_berry_opted_in := false


func _run_single_process_phase() -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(LOCAL_ROOT)):
		_check(true, "the isolated profile starts without authored worlds")
	else:
		var local_directory := DirAccess.open(LOCAL_ROOT)
		if local_directory != null and not local_directory.get_directories().is_empty():
			_check(false, "the focused flow requires an isolated profile with no local worlds")
			return
	var policy := root.get_node_or_null("DeveloperConsolePolicy")
	if not _check(is_instance_valid(policy)
			and not bool(policy.call("is_developer_mode_enabled")),
			"a fresh app session begins without developer opt-in"):
		return
	if not await _boot_and_open_library():
		return
	if not await _create_and_rename_worlds():
		return
	if not await _launch_and_return(_world_ids.standard, STANDARD_BOUNDS, 4):
		return
	_phase_completed = true


func _activate_button(button: BaseButton) -> void:
	var title_play: BaseButton
	if is_instance_valid(current_scene) \
			and current_scene.scene_file_path == TITLE_SCENE_PATH:
		title_play = current_scene.get_node_or_null(
			"ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if not _title_berry_opted_in and button == title_play:
		var policy := root.get_node_or_null("DeveloperConsolePolicy")
		if not _check(is_instance_valid(policy)
				and not bool(policy.call("is_developer_mode_enabled")),
				"Title berry opt-in is still required before Play"):
			return
		var berry := current_scene.get_node_or_null(
			"ArtworkCanvas/TitleArt/BerryButton") as BaseButton
		if not _check(is_instance_valid(berry) and berry.is_visible_in_tree(),
				"Title exposes its real strawberry control before Play"):
			return
		for _press in range(3):
			await super._activate_button(berry)
		_title_berry_opted_in = _check(
			bool(policy.call("is_developer_mode_enabled")),
			"three Title strawberry presses enable developer access for this app session")
		if not _title_berry_opted_in:
			return
	await super._activate_button(button)


func _return_to_atlas(world_id: String) -> bool:
	var world := current_scene
	var host := world.get_node_or_null("WorldDesignerHost") if is_instance_valid(world) else null
	var runner := world.get("runner") as Node if is_instance_valid(world) else null
	var hud: Node = runner.get("touch_hud") if is_instance_valid(runner) else null
	var console_hud := hud.get_node_or_null("HUDRoot/GameConsoleHUD") as Control \
		if is_instance_valid(hud) else null
	var session := hud.get_node_or_null("GameConsoleSession") if is_instance_valid(hud) else null
	var registry: Object = session.get("registry") if is_instance_valid(session) else null
	if not _check(is_instance_valid(host) and is_instance_valid(console_hud)
			and is_instance_valid(registry),
			"the published local world binds its Designer host and real game Console"):
		return false
	if not _check(_title_berry_opted_in,
			"the local-world launch follows actual Title strawberry opt-in"):
		return false
	var gameplay_camera := (runner.get("camera_ctrl") as Object).get("active_camera") as Camera3D
	if not await _submit_designer(console_hud, registry, host):
		return false
	var editor := host.call("get_editor_session") as Node
	if not _check(bool(host.call("is_open")) and is_instance_valid(editor),
			"the real Console dispatch opens Designer in the local world"):
		return false
	var toolbar := editor.get("toolbar") as Node
	var exit_button := toolbar.get("exit_button") as BaseButton if is_instance_valid(toolbar) else null
	if not _check(is_instance_valid(exit_button),
			"the local Designer session exposes its normal Exit control"):
		return false
	await _activate_button(exit_button)
	var close_deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < close_deadline and bool(host.call("is_open")):
		await process_frame
	if not _check(not bool(host.call("is_open"))
			and host.call("get_editor_session") == null,
			"Exit closes and releases the local Designer session"):
		return false
	if not _check(root.get_camera_3d() == gameplay_camera,
			"Exit restores Chibi's gameplay camera before opening Pause"):
		return false
	return await super._return_to_atlas(world_id)


func _submit_designer(console_hud: Control, registry: Object, host: Node) -> bool:
	var log_before: Array = registry.call("get_log")
	if _mobile:
		var runner := current_scene.get("runner") as Node
		var hud := runner.get("touch_hud") as Node
		var console_button := hud.get_node_or_null("HUDRoot/TouchConsole") as Button
		if not _check(is_instance_valid(console_button) and console_button.visible,
				"Title opt-in reveals the touch Console opener"):
			return false
		await _activate_button(console_button)
		var touch_input := console_hud.find_child("CommandInput", true, false) as LineEdit
		if not _check(is_instance_valid(touch_input)
				and bool(console_hud.call("is_editor_open")) and touch_input.has_focus(),
				"touch opens and focuses the live Console composer"):
			return false
		touch_input.text = "/designer"
		touch_input.text_changed.emit(touch_input.text)
		var composer := console_hud.find_child("EditorComposer", true, false) as HBoxContainer
		var send := composer.get_node_or_null("SendCommand") as Button \
			if is_instance_valid(composer) else null
		if not _check(is_instance_valid(send) and not send.disabled,
				"the touch composer enables its normal Send control"):
			return false
		await _activate_button(send)
	else:
		_push_console_key(KEY_SLASH, "/".unicode_at(0), true)
		await process_frame
		_push_console_key(KEY_SLASH, 0, false)
		await process_frame
		var command_input := console_hud.find_child("CommandInput", true, false) as LineEdit
		if not _check(is_instance_valid(command_input)
				and bool(console_hud.call("is_editor_open")),
				"keyboard slash opens the real Console composer"):
			return false
		for letter in "designer":
			var letter_text := str(letter)
			var letter_key := _designer_letter_key(letter_text)
			_push_console_key(letter_key, letter_text.unicode_at(0), true)
			await process_frame
			_push_console_key(letter_key, 0, false)
			await process_frame
		if not _check(command_input.text == "/designer",
				"keyboard enters the zero-argument /designer command"):
			return false
		_push_console_key(KEY_ENTER, 13, true)
		await process_frame
		_push_console_key(KEY_ENTER, 0, false)
	var result_deadline := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < result_deadline:
		if registry.call("get_log").size() > log_before.size() and bool(host.call("is_open")):
			break
		await process_frame
	var log_after: Array = registry.call("get_log")
	if not _check(log_after.size() > log_before.size(),
			"the shipped Console registry records the /designer command"):
		return false
	var result: Object = log_after.back()
	return _check(bool(result.get("succeeded")) and bool(host.call("is_open")),
		"/designer succeeds through the actual Console dispatch and local host")


func _push_console_key(key: Key, unicode_value: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.unicode = unicode_value
	event.pressed = pressed
	root.push_input(event, true)


func _designer_letter_key(letter: String) -> Key:
	match letter.to_lower():
		"d": return KEY_D
		"e": return KEY_E
		"s": return KEY_S
		"i": return KEY_I
		"g": return KEY_G
		"n": return KEY_N
		"r": return KEY_R
		_: return KEY_NONE
