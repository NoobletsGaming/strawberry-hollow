extends "res://tests/sandboxed_test.gd"

const Wardrobe := preload("res://features/runner/appearance/runner_appearance.gd")
const TITLE := preload("res://ui/menu/main_menu.tscn")
const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var settings := root.get_node("GameSettings")
	var test_path := "user://wardrobe-check-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var prepared := FileAccess.open(test_path, FileAccess.WRITE)
	check(prepared != null, "Prepared an isolated wardrobe settings file")
	prepared.store_string(JSON.stringify({"sh_save": 1, "key": "settings", "version": 1,
		"data": {"test_metadata": {"keep": "unchanged"}}, "set_aside": []}))
	prepared.close()
	settings.settings_path_override = test_path
	Wardrobe.session_preset = "chibi"
	await _check_title_launch()
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(test_path))
	check(saved is Dictionary and saved.get("data", {}).get("test_metadata", {}).get("keep", "") == "unchanged"
		and saved["data"].get("wardrobe", {}).get("custom_chibis", []).size() > 0,
		"Saving custom characters preserves unrelated settings")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path + suffix))
	print("Wardrobe presets: %d failures" % failures)
	quit(1 if failures else 0)


func _check_title_launch() -> void:
	change_scene_to_packed(TITLE)
	await scene_changed
	var title := current_scene
	var controls := title.get_node("ArtworkCanvas/TitleControls")
	check(not controls.has_node("CharacterSelect"), "Character selection lives on the Atlas")
	controls.play_requested.emit()
	await create_timer(0.5).timeout
	var atlas := title.get_node_or_null("AtlasPreview")
	if atlas == null:
		check(false, "Title opens the Atlas")
		return
	atlas.call("_set_selected_destination", &"rooftop_gym")
	var portrait := atlas.get_node("DesignCanvas/Postcard/CharacterPortrait") as Button
	var play := atlas.get_node("DesignCanvas/Postcard/LaunchButton") as BaseButton
	var start_destination: StringName = atlas.get("selected_destination_id")
	var face := portrait.get_node("Face") as TextureRect
	check(face.has_meta(&"wardrobe_thumbnail"), "The postcard requests the Rooftop Chibi")
	play.grab_focus()
	_action(&"ui_left")
	check(portrait.has_focus(), "Keyboard navigation moves from Play to the portrait")
	_click(portrait)
	await process_frame
	var picker := atlas.get_node_or_null("DesignCanvas/WardrobeFlow/CharacterPicker") as Control
	check(picker != null, "The portrait opens the character picker")
	if picker == null:
		return
	var chibi := picker.call("get_character_select_button", "chibi") as Button
	var jade := picker.call("get_character_select_button", "jade") as Button
	var shaun := picker.call("get_character_select_button", "shaun") as Button
	var create := picker.find_child("NewChibi", true, false) as Button
	check(chibi != null and jade == null and shaun == null and create != null and not create.disabled,
		"Fresh players see Chibi and New Chibi")
	if create == null:
		return
	create.grab_focus()
	_action(&"ui_cancel")
	await process_frame
	check(not is_instance_valid(picker) and portrait.has_focus(), "Cancel closes the picker and restores portrait focus")

	# A previously used preset keeps its own adventure and remains selectable.
	var identity := root.get_node("AdventureIdentity")
	check(identity.select_character("jade"), "Prepared an existing Jade adventure")
	_click(portrait)
	await process_frame
	picker = atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker") as Control
	jade = picker.call("get_character_select_button", "jade") as Button
	check(jade != null and picker.call("get_character_select_button", "shaun") == null,
		"Only the existing legacy adventure is shown")
	await _save_atlas_capture("atlas-character-overlay")
	if jade == null:
		return
	_click(jade)
	await process_frame
	check(Wardrobe.selected_preset() == "jade" and atlas.get("selected_destination_id") == start_destination
		and face.has_meta(&"wardrobe_thumbnail"), "Selecting an old adventure preserves the destination and visual")
	atlas.call("_set_selected_destination", &"first_steps")
	check(face.has_meta(&"wardrobe_thumbnail"), "The shared portrait carries over to another postcard")
	var valley_play := atlas.get_node("DesignCanvas/Postcard/LaunchButton") as BaseButton
	check(valley_play.disabled and valley_play.get_node("LaunchLabel").text == "Coming soon",
		"The retired Valley postcard stays visible without a Play action")
	atlas.call("_set_selected_destination", start_destination)
	var custom_id := await _exercise_editor(atlas, portrait)
	check(not custom_id.is_empty(), "The custom character was saved")
	await _save_atlas_capture("custom-chibi-postcard")
	_click(play)
	for frame in 600:
		if current_scene != null and current_scene.scene_file_path == GYM.resource_path:
			break
		await create_timer(0.01).timeout
	if current_scene == null or current_scene.scene_file_path != GYM.resource_path:
		check(false, "Title and Atlas launch the Rooftop Gym")
		return
	var player := current_scene.get_node_or_null("Player") as ChibiPlayer
	# Cosmetic refitting is deferred in #224. A legacy selection must still
	# launch with the production Chibi visible.
	var actor := player.chibi if player != null else null
	var model := actor.get_node_or_null("VisualPivot/ChibiModel") as Node3D if actor != null else null
	var visible_mesh := false
	if model != null:
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh != null and mesh.is_visible_in_tree():
				visible_mesh = true
				break
	var saved := root.get_node("GameSettings").get_custom_chibi(custom_id) as Dictionary
	check(actor != null and actor.is_visible_in_tree() and visible_mesh,
		"Launching with a saved legacy choice shows the production Chibi")
	check(not saved.is_empty() and saved.get("base") == "chibi" and Wardrobe.selected_preset() == custom_id,
		"The Atlas preserves the custom selection when launching Rooftop Gym")
	var session := current_scene.get_node_or_null("AdaptiveSession")
	if session == null:
		check(false, "Rooftop Gym has a pause session")
		return
	session.call("pause_game")
	await process_frame
	var journal := session.get("_journal") as Control
	var resume := journal.find_child("ResumeButton", true, false) as BaseButton if journal != null else null
	check(paused and resume != null and resume.is_visible_in_tree(), "Pause opens the journal with Resume")
	if resume != null:
		resume.pressed.emit()
	await process_frame
	check(not paused, "Journal Resume returns control to Chibi")
	current_scene.queue_free()
	await process_frame


func _exercise_editor(atlas: Node, portrait: Button) -> String:
	var settings := root.get_node("GameSettings")
	_click(portrait)
	await process_frame
	var picker := atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker")
	_click(picker.find_child("NewChibi", true, false))
	await process_frame
	var editor := atlas.get_node_or_null("DesignCanvas/WardrobeFlow/ChibiEditor")
	check(editor != null, "New Chibi opens the editor from the Atlas")
	if editor == null:
		return ""
	var name_edit := editor.get_node("Panel/NameEdit") as LineEdit
	var apply := editor.get_node("Panel/ApplyButton") as Button
	name_edit.text = ""
	name_edit.text_changed.emit("")
	_click(apply)
	check(settings.get_custom_chibis().is_empty() and editor.is_inside_tree(), "A blank name cannot create a character")
	check(editor.get_node_or_null("Panel/BaseJadeButton") == null
		and editor.get_node_or_null("Panel/OptionsPanel") == null, "Unsupported customization controls are absent")
	var preview_model := editor.find_child("ChibiModel", true, false) as Node3D
	check(preview_model != null and preview_model.scene_file_path == "res://features/character/chibi_visual.tscn",
		"The editor uses the Rooftop visual")
	if preview_model == null:
		return ""
	var initial_yaw := preview_model.rotation.y
	_click(editor.get_node("Panel/PreviewFrame/RotateRightButton"))
	check(not is_equal_approx(preview_model.rotation.y, initial_yaw), "The right arrow rotates the preview")
	_click(editor.get_node("Panel/PreviewFrame/RotateLeftButton"))
	check(is_equal_approx(preview_model.rotation.y, initial_yaw), "The left arrow reverses the rotation")
	var orbit := editor.get_node("Panel/PreviewFrame/OrbitSurface") as Control
	var drag_start := orbit.get_global_transform_with_canvas() * (orbit.size * 0.5)
	var drag_offset := Vector2(44, 0)
	_pointer_button(drag_start, true)
	_pointer_motion(drag_start + drag_offset, drag_offset, true)
	var dragged_yaw := preview_model.rotation.y
	check(not is_equal_approx(dragged_yaw, initial_yaw), "Dragging rotates the preview")
	_pointer_button(drag_start + drag_offset, false)
	_pointer_motion(drag_start, -drag_offset, false)
	check(is_equal_approx(preview_model.rotation.y, dragged_yaw), "Releasing the drag stops rotation")
	_click(editor.get_node("Panel/PreviewFrame/FaceViewButton"))
	check(editor.get("_is_face_view"), "The face control switches framing")
	_click(editor.get_node("Panel/PreviewFrame/FullBodyButton"))
	check(not editor.get("_is_face_view"), "The full-body control restores framing")
	name_edit.text = "Juniper"
	name_edit.text_changed.emit(name_edit.text)
	await _save_atlas_capture("custom-chibi-editor")
	_click(apply)
	await process_frame
	var id := Wardrobe.selected_preset()
	var saved: Dictionary = settings.get_custom_chibi(id)
	check(saved.get("name") == "Juniper" and saved.get("base") == "chibi"
		and saved.get("styles", {}).is_empty() and saved.get("colors", {}).is_empty(),
		"Create saves and selects a named Chibi")
	if saved.is_empty():
		return ""
	picker = atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker")
	var create_card := picker.find_child("NewChibi", true, false) as Button
	var rail := picker.find_child("CharacterCards", true, false) as HBoxContainer
	var scroller := picker.find_child("CharacterCardsScroll", true, false) as ScrollContainer
	check(create_card.get_parent() == rail and create_card == rail.get_child(-1)
		and picker.get_character_select_button(id).get_parent().get_index() < create_card.get_index(),
		"New Chibi follows saved characters")
	picker.focus_character("")
	await process_frame
	await process_frame
	check(create_card.has_focus() and scroller.is_visible_in_tree()
		and scroller.get_h_scroll_bar().get_theme_stylebox("grabber") is StyleBoxTexture,
		"Keyboard focus reaches New Chibi and the lineup keeps its stitched scrollbar")
	await _save_atlas_capture("custom-chibi-picker")
	var edit_crayon: Button = picker.get_character_edit_button(id)
	check(edit_crayon.icon != null and edit_crayon.text.is_empty()
		and edit_crayon.accessibility_name == "Edit Juniper", "The edit control is accessible")
	_click(edit_crayon)
	await process_frame
	editor = atlas.get_node("DesignCanvas/WardrobeFlow/ChibiEditor")
	name_edit = editor.get_node("Panel/NameEdit") as LineEdit
	check(name_edit.text == "Juniper", "Editing loads the saved name")
	name_edit.text = "Discarded"
	_action(&"ui_cancel")
	await process_frame
	check(settings.get_custom_chibi(id).get("name") == "Juniper", "Cancel discards the rename")

	# Legacy metadata survives a rename even though the preview is shared.
	var legacy: Dictionary = settings.save_custom_chibi({"name": "Legacy", "base": "jade",
		"styles": {"hair": "shaun"}, "colors": {"hair": "#795473"}}, false)
	check(not legacy.is_empty(), "Prepared a mixed legacy character")
	if legacy.is_empty():
		return ""
	var legacy_id: String = legacy["id"]
	_action(&"ui_cancel")
	await process_frame
	_click(portrait)
	await process_frame
	picker = atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker")
	_click(picker.get_character_edit_button(legacy_id))
	await process_frame
	editor = atlas.get_node("DesignCanvas/WardrobeFlow/ChibiEditor")
	name_edit = editor.get_node("Panel/NameEdit") as LineEdit
	check(editor.get("_base") == "jade" and editor.get("_styles") == legacy.styles
		and editor.get("_colors") == legacy.colors, "Editing retains the old appearance metadata")
	name_edit.text = "Legacy Grove"
	name_edit.text_changed.emit(name_edit.text)
	_click(editor.get_node("Panel/ApplyButton"))
	await process_frame
	var renamed: Dictionary = settings.get_custom_chibi(legacy_id)
	check(renamed.get("name") == "Legacy Grove" and renamed.get("base") == legacy.get("base")
		and renamed.get("styles") == legacy.get("styles") and renamed.get("colors") == legacy.get("colors"),
		"Renaming preserves the legacy base, styles and colors")
	settings.settings_path_override = settings.settings_path_override
	Wardrobe.session_preset = ""
	check(settings.get_custom_chibis().size() == 2 and Wardrobe.selected_preset() == legacy_id
		and settings.get_custom_chibi(legacy_id).get("name") == "Legacy Grove",
		"Reload restores both characters and the selection")
	picker = atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker")
	picker.focus_character(id)
	await process_frame
	_click(picker.get_character_select_button(id))
	await process_frame
	check(Wardrobe.selected_preset() == id and portrait.accessibility_name.begins_with("Juniper,"),
		"A saved character can be selected again")
	return id


func _click(control: Control) -> void:
	var position := control.get_global_transform_with_canvas() * (control.size * 0.5)
	_pointer_button(position, true)
	_pointer_button(position, false)


func _pointer_button(position: Vector2, down: bool) -> void:
	if OS.get_cmdline_user_args().has("--mobile-menu"):
		var touch := InputEventScreenTouch.new()
		touch.position = position
		touch.pressed = down
		root.push_input(touch, true)
	else:
		var mouse := InputEventMouseButton.new()
		mouse.position = position
		mouse.global_position = position
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		root.push_input(mouse, true)


func _pointer_motion(position: Vector2, delta: Vector2, down: bool) -> void:
	if OS.get_cmdline_user_args().has("--mobile-menu"):
		var drag := InputEventScreenDrag.new()
		drag.position = position
		drag.relative = delta
		root.push_input(drag, true)
	else:
		var motion := InputEventMouseMotion.new()
		motion.position = position
		motion.global_position = position
		motion.relative = delta
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(motion, true)


func _action(action: StringName) -> void:
	for down in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		root.push_input(event, true)


func _save_atlas_capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture-atlas-picker") or DisplayServer.get_name() == "headless":
		return
	for frame in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var folder := OS.get_temp_dir().path_join("chibi_wardrobe")
	DirAccess.make_dir_recursive_absolute(folder)
	var suffix := "-landscape" if OS.get_cmdline_user_args().has("--mobile-menu") else ""
	check(root.get_texture().get_image().save_png(folder.path_join(name + suffix + ".png")) == OK,
		"Saved %s capture" % name)


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + message)
