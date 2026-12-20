extends "res://tests/sandboxed_test.gd"

const Wardrobe := preload("res://features/runner/appearance/runner_appearance.gd")
const TITLE := preload("res://ui/menu/main_menu.tscn")
const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const DECK := Vector3(4.0, 0.08, 21.0)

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
	for id: String in Wardrobe.load_catalog().get("presets", {}):
		Wardrobe.session_preset = id
		await _exercise(id)
	await _exercise("mixed", {"face": "jade", "top": "chibi", "hair": "jade",
		"bottoms": "shaun", "shoes": "shaun", "eyewear": "jade", "scarf": "chibi"})
	Wardrobe.session_preset = "chibi"
	await _exercise("mixed-chibi", {"hair": "shaun", "eyewear": "none", "top": "jade"})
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
	check((portrait.get_node("Face") as TextureRect).texture.resource_path.ends_with("chibi-portrait.png"),
		"The postcard starts with Chibi’s portrait")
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
	check(chibi != null and jade != null and shaun != null and create != null and not create.disabled,
		"The overlay has three presets and New Chibi")
	if jade == null:
		return
	var direction := InputEventJoypadButton.new()
	direction.button_index = JOY_BUTTON_DPAD_RIGHT
	direction.pressed = true
	root.push_input(direction, true)
	check(jade.has_focus(), "Controller navigation reaches Jade")
	_action(&"ui_cancel")
	await process_frame
	check(not is_instance_valid(picker) and portrait.has_focus(), "Cancel closes the picker and restores portrait focus")
	_click(portrait)
	await process_frame
	picker = atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker") as Control
	jade = picker.call("get_character_select_button", "jade") as Button
	await _save_atlas_capture("atlas-character-overlay")
	_click(jade)
	await process_frame
	check(Wardrobe.selected_preset() == "jade" and atlas.get("selected_destination_id") == start_destination
		and (portrait.get_node("Face") as TextureRect).texture.resource_path.ends_with("jade-portrait.png"),
		"Choosing Jade updates the portrait and keeps the same destination")
	atlas.call("_set_selected_destination", &"first_steps")
	check((portrait.get_node("Face") as TextureRect).texture.resource_path.ends_with("jade-portrait.png"),
		"The selected portrait carries over to another postcard")
	var valley_play := atlas.get_node("DesignCanvas/Postcard/LaunchButton") as BaseButton
	check(valley_play.disabled and valley_play.get_node("LaunchLabel").text == "Coming soon",
		"The retired Valley postcard stays visible without a Play action")
	atlas.call("_set_selected_destination", start_destination)
	var custom_id := await _exercise_editor(atlas, portrait)
	await _save_atlas_capture("custom-chibi-postcard")
	_click(play)
	for frame in 600:
		if current_scene != null and current_scene.scene_file_path == GYM.resource_path:
			break
		await create_timer(0.01).timeout
	if current_scene == null or current_scene.scene_file_path != GYM.resource_path:
		check(false, "Title and Atlas launch the Rooftop Gym")
		return
	if OS.get_cmdline_user_args().has("--legacy-gym"):
		var runner := current_scene.get_node("ChibiRunner") as ParkourController
		var binder := runner.get_node("ChibiRigBinder") as ChibiRigBinder
		var saved := root.get_node("GameSettings").get_custom_chibi(custom_id) as Dictionary
		var body := binder.appearance.find_child("top | *", false, false) as MeshInstance3D if binder.appearance else null
		var hair := binder.appearance.find_child("hair | *", false, false) as MeshInstance3D if binder.appearance else null
		check(not saved.is_empty() and Wardrobe.selected_preset() == custom_id and body != null
			and body.get_meta("wardrobe_style") == "jade" and hair != null
			and hair.get_meta("wardrobe_style") == "shaun",
			"The Atlas launches the saved custom Chibi with its Jade clothes and Shaun hair")
		if hair != null and saved.get("colors", {}).has("hair"):
			var material := hair.get_active_material(0) as StandardMaterial3D
			var tint: Color = saved["colors"]["hair"]
			check(material != null and material.albedo_color.is_equal_approx(tint),
				"The playable custom Chibi wears its saved hair color")
		runner.touch_hud.set_menu_open(true)
		await process_frame
		var resume := runner.touch_hud.find_child("ResumeButton", true, false) as BaseButton
		if resume != null:
			resume.pressed.emit()
		await process_frame
		check(not paused and not runner.touch_hud.menu_open, "Journal Resume returns control to the custom Chibi")
		current_scene.queue_free()
		await process_frame

		return
	var player := current_scene.get_node_or_null("Player") as ChibiPlayer
	var saved := root.get_node("GameSettings").get_custom_chibi(custom_id) as Dictionary
	check(player != null and not saved.is_empty() and Wardrobe.selected_preset() == custom_id,
		"The Atlas preserves the custom selection when launching Adaptive Rooftop Gym")
	var session := current_scene.get_node_or_null("AdaptiveSession")
	if session == null:
		check(false, "Adaptive Gym has a pause session")
		return
	session.call("pause_game")
	await process_frame
	var resume := session.find_child("ResumeButton", true, false) as BaseButton
	if resume != null:
		resume.pressed.emit()
	await process_frame
	check(not paused, "Journal Resume returns control to Adaptive Chibi")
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
	_click(editor.get_node("Panel/BaseJadeButton"))
	var category_tabs := editor.get_node("Panel/OptionsPanel/CategoryTabs")
	for category in ["Clothes", "Face", "Accessories", "Hair"]:
		_click(category_tabs.get_node(category + "Tab"))
		await process_frame
		check(editor.get("_category") == category, "The %s tab opens its category" % category)
	for style in ["Chibi", "Jade", "Shaun"]:
		var thumbnail := editor.get_node("Panel/OptionsPanel/StyleCards/Style%s/Thumbnail" % style) as TextureRect
		check(thumbnail.texture != null and thumbnail.texture.resource_path.ends_with(style.to_lower() + "-hair.png"),
			"The Hair tab uses the isolated %s hairstyle" % style)
	_click(editor.get_node("Panel/OptionsPanel/StyleCards/StyleShaun"))
	_click(editor.get_node("Panel/OptionsPanel/ColorSection/Swatches/SwatchCocoa"))
	_click(editor.get_node("Panel/OptionsPanel/ColorSection/CustomColorButton"))
	var color_panel := editor.get_node("ColorPopup") as Panel
	var color_picker := color_panel.get_node("ColorPicker") as ColorPicker
	check(color_panel.visible, "Custom color opens the picker")
	var custom_tint := Color("#795473")
	color_picker.color = custom_tint
	color_picker.color_changed.emit(custom_tint)
	_action(&"ui_cancel")
	check(not color_panel.visible and editor.is_inside_tree(), "Cancel closes the color picker before the editor")
	var preview_model := editor.find_child("ChibiModel", true, false) as Node3D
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
	check(not is_equal_approx(dragged_yaw, initial_yaw), "Dragging the preview rotates the character")
	_pointer_button(drag_start + drag_offset, false)
	_pointer_motion(drag_start, -drag_offset, false)
	check(is_equal_approx(preview_model.rotation.y, dragged_yaw), "Releasing the drag stops rotation")
	_pointer_button(drag_start + drag_offset, true)
	_pointer_motion(drag_start, -drag_offset, true)
	_pointer_button(drag_start, false)
	var face := editor.get_node("Panel/PreviewFrame/FaceViewButton") as Button
	var full_body := editor.get_node("Panel/PreviewFrame/FullBodyButton") as Button
	_click(face)
	check(editor.get("_is_face_view") and not face.tooltip_text.is_empty(), "The face control switches framing and has a tooltip")
	_click(full_body)
	check(not editor.get("_is_face_view") and not full_body.tooltip_text.is_empty(), "The full-body control restores framing and has a tooltip")
	name_edit.text = "Juniper"
	name_edit.text_changed.emit(name_edit.text)
	await _save_atlas_capture("custom-chibi-editor")
	_click(category_tabs.get_node("FaceTab"))
	_click(face)
	await process_frame
	var camera := editor.find_child("PreviewCamera", true, false) as Camera3D
	var appearance := preview_model.get_node("WardrobeAppearance")
	var hair := appearance.find_child("hair | *", false, false) as MeshInstance3D
	check(hair != null and hair.get_meta("wardrobe_style") == "shaun", "Face close-up shows the active hairstyle")
	check(_close_up_contains_head(camera, appearance), "Face close-up fits the face, hair and eyewear")
	if DisplayServer.get_name() != "headless":
		var cards := editor.get_node("Panel/OptionsPanel/StyleCards")
		await RenderingServer.frame_post_draw
		await process_frame
		var portraits := _face_card_textures(cards)
		check(not portraits.has(null) and portraits[0] != portraits[1] and portraits[1] != portraits[2]
			and portraits[2] != portraits[0], "All three face styles render their own comparison")
		await _save_atlas_capture("new-chibi-face-comparison")
		_click(category_tabs.get_node("HairTab"))
		await process_frame
		_click(cards.get_node("StyleJade"))
		_click(category_tabs.get_node("FaceTab"))
		await process_frame
		await RenderingServer.frame_post_draw
		await process_frame
		var next_portraits := _face_card_textures(cards)
		for index in portraits.size():
			check(next_portraits[index] != null and next_portraits[index] != portraits[index],
				"Face comparison %d updates after changing the selected hair" % (index + 1))
		_click(category_tabs.get_node("HairTab"))
		await process_frame
		_click(cards.get_node("StyleShaun"))
		_click(category_tabs.get_node("FaceTab"))
		await process_frame
	await _save_atlas_capture("new-chibi-face-close-up")
	var close_up_size := camera.size
	_click(editor.get_node("Panel/PreviewFrame/RotateRightButton"))
	check(is_equal_approx(camera.size, close_up_size)
		and _close_up_contains_head(camera, preview_model.get_node("WardrobeAppearance")),
		"The head stays framed at a fixed zoom while turning")
	_click(apply)
	await process_frame
	var id := Wardrobe.selected_preset()
	var saved: Dictionary = settings.get_custom_chibi(id)
	check(saved.get("name") == "Juniper" and saved.get("base") == "jade"
		and saved.get("styles", {}).get("hair") == "shaun"
		and saved.get("colors", {}).get("hair") == custom_tint, "Apply saves and selects an independent customized character")
	if saved.is_empty():
		return ""
	picker = atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker")
	var create_card := picker.find_child("NewChibi", true, false) as Button
	var rail := picker.find_child("CharacterCards", true, false) as HBoxContainer
	var scroller := picker.find_child("CharacterCardsScroll", true, false) as ScrollContainer
	check(create_card.get_parent() == rail and create_card == rail.get_child(-1)
		and picker.get_character_select_button(id).get_parent().get_index() < create_card.get_index(),
		"New Chibi comes after the saved characters in the scrolling lineup")
	picker.focus_character("")
	await process_frame
	await process_frame
	check(create_card.has_focus() and scroller.scroll_horizontal > 0
		and scroller.get_h_scroll_bar().get_theme_stylebox("grabber") is StyleBoxTexture,
		"Focusing New Chibi reveals the end of the lineup and its stitched scrollbar")
	await _save_atlas_capture("custom-chibi-picker")
	var edit_crayon: Button = picker.get_character_edit_button(id)
	check(edit_crayon.icon != null and edit_crayon.text.is_empty()
		and edit_crayon.accessibility_name == "Edit Juniper", "The crayon is the accessible Edit control")
	if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().has("--capture-atlas-picker"):
		var card: Button = picker.get_character_select_button(id)
		var art := card.find_children("*", "TextureRect", true, false)[0] as TextureRect
		check(art.texture is ImageTexture, "The saved card displays the actual customized appearance")
	_click(edit_crayon)
	await process_frame
	editor = atlas.get_node("DesignCanvas/WardrobeFlow/ChibiEditor")
	name_edit = editor.get_node("Panel/NameEdit") as LineEdit
	check(name_edit.text == "Juniper", "Editing loads the saved name")
	name_edit.text = "Discarded"
	name_edit.text_changed.emit(name_edit.text)
	_click(editor.get_node("Panel/RestoreBaseButton"))
	check(editor.get("_styles").is_empty() and editor.get("_colors").is_empty()
		and name_edit.text == "Discarded", "Restore base clears the draft styling and keeps the name")
	_action(&"ui_cancel")
	await process_frame
	check(settings.get_custom_chibi(id).get("name") == "Juniper"
		and settings.get_custom_chibi(id).get("styles", {}).get("hair") == "shaun",
		"Cancel discards the rename and style reset")
	picker = atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker")
	_click(picker.get_character_edit_button(id))
	await process_frame
	editor = atlas.get_node("DesignCanvas/WardrobeFlow/ChibiEditor")
	name_edit = editor.get_node("Panel/NameEdit") as LineEdit
	name_edit.text = "Juniper Grove"
	name_edit.text_changed.emit(name_edit.text)
	_click(editor.get_node("Panel/ApplyButton"))
	await process_frame
	var second: Dictionary = settings.save_custom_chibi({"name": "Another Jade", "base": "jade"})
	check(not second.is_empty() and second["id"] != id, "Two custom characters can share the same base")
	settings.settings_path_override = settings.settings_path_override
	Wardrobe.session_preset = ""
	check(settings.get_custom_chibis().size() == 2 and Wardrobe.selected_preset() == id
		and settings.get_custom_chibi(id).get("name") == "Juniper Grove",
		"Reload restores both characters, the edited name and the selection")
	picker = atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker")
	picker.focus_character("chibi")
	await process_frame
	_click(picker.get_character_select_button("chibi"))
	await process_frame
	_click(portrait)
	await process_frame
	picker = atlas.get_node("DesignCanvas/WardrobeFlow/CharacterPicker")
	picker.focus_character(id)
	await process_frame
	_click(picker.get_character_select_button(id))
	await process_frame
	check(Wardrobe.selected_preset() == id and portrait.accessibility_name.begins_with("Juniper Grove,"),
		"A previously saved character can be selected again from its card")
	return id


func _face_card_textures(cards: Node) -> Array[Texture2D]:
	var textures: Array[Texture2D] = []
	for style in ["Chibi", "Jade", "Shaun"]:
		var thumbnail := cards.get_node("Style%s/Thumbnail" % style) as TextureRect
		textures.append(thumbnail.texture)
	return textures


func _close_up_contains_head(camera: Camera3D, appearance: Node) -> bool:
	var frame := camera.get_viewport().get_visible_rect().grow(-2.0)
	for part: MeshInstance3D in appearance.get_children():
		if not part.visible or part.get_meta("wardrobe_slot") not in ["face", "hair", "eyewear"]:
			continue
		var bounds := part.get_aabb()
		for index in 8:
			var point := part.global_transform * bounds.get_endpoint(index)
			if not frame.has_point(camera.unproject_position(point)):
				return false
	return true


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


func _exercise(id: String, overrides := {}) -> void:
	var level := GYM.instantiate() as Node3D
	level.set("legacy_gym", true)
	var runner := level.get_node("ChibiRunner") as ParkourController
	var binder := runner.get_node("ChibiRigBinder") as ChibiRigBinder
	var colors := {"scarf": "#9b7eda", "top": "#7cab99"} if not overrides.is_empty() else {}
	binder.appearance_styles = overrides
	binder.appearance_colors = colors
	root.add_child(level)
	current_scene = level
	await _ticks(15)
	var assembly := binder.appearance
	if id == "chibi":
		check(assembly == null and binder.mesh_inst.visible, "Original Chibi uses the production model")
	else:
		check(assembly != null, "%s loads modular parts" % id)
		if assembly == null:
			level.queue_free()
			await process_frame
			return
		var look := Wardrobe.resolve_look(Wardrobe.load_catalog(), Wardrobe.selected_preset(), overrides)
		for slot: String in Wardrobe.SLOTS:
			var part := assembly.find_child(slot + " | *", false, false) as MeshInstance3D
			if look[slot] == "none":
				check(part == null, "%s uses no %s" % [id, slot])
			else:
				check(part != null and part.get_meta("wardrobe_style") == look[slot]
					and part.get_node_or_null(part.skeleton) == binder.skeleton,
					"%s binds %s to the production skeleton" % [id, slot])
	var scarf := binder.scarf_glider
	var gear := runner.pose_mod.dive_gear
	check(scarf != null and gear != null, "%s binds dive gear and the scarf canopy" % id)
	if scarf == null or gear == null:
		level.queue_free()
		await process_frame
		return
	var scarf_mesh := assembly.find_child("scarf | *", false, false) as MeshInstance3D if assembly else binder.mesh_inst
	var scarf_visible := scarf_mesh.visible
	if id == "mixed":
		var material := scarf_mesh.get_active_material(0) as StandardMaterial3D
		var tint := Color("#9b7eda")
		var canopy_tint: Color = scarf._canopy_material.get_shader_parameter("peach_cloth")
		check(material.albedo_color.is_equal_approx(tint) and canopy_tint.is_equal_approx(tint),
			"Mixed look keeps the same tint on the scarf and canopy")

	runner.reset_for_respawn(DECK)
	await _ticks(12)
	if OS.get_cmdline_user_args().has("--capture-wardrobe") and DisplayServer.get_name() != "headless":
		await _capture(level, runner, id)
	var face = runner.expression_director._face
	var handle: int = runner.expression_director.request_expression(&"little_gasp", 0.0, 100, &"face")
	check(handle >= 0 and face._pose_index == 11 and face._mouth_overlay.visible,
		"%s displays the shared gasp" % id)
	if id == "mixed-chibi":
		check(not face._mouth_only_mode and face._face.mesh.get_surface_count() == face._original_mesh.get_surface_count(),
			"Modular Chibi retains full-face expressions and its surface layout")
	runner.expression_director.release_expression(handle)
	runner.chibi_input.set_touch_jump(true)
	await _ticks(4)
	check(runner.velocity.y > 0.0, "%s jumps" % id)
	runner.chibi_input.set_touch_jump(false)

	runner.reset_for_respawn(DECK)
	runner.camera_ctrl.yaw = 0.0
	await _ticks(8)
	runner.add_flow_boost(1.0)
	runner.chibi_input.set_touch_move(Vector2.UP)
	var peak_speed := 0.0
	for tick in 38:
		await physics_frame
		peak_speed = maxf(peak_speed, runner.resolved_planar_speed)
	check(peak_speed >= runner.config.sprint_anim_threshold, "%s sprints" % id)
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	var line := level.get_node("Zone4_AerialCircuit/SlothLine_01") as ParkourLine
	line.set_rider_progress(0.5)
	runner.reset_for_respawn(line.get_rope_world_pos_at_t(0.5) - Vector3.UP * 0.616)
	var line_contact := runner.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB)
	var line_offer := line.make_grab_offer(line_contact)
	check(line_offer != null and runner.request_station_entry(line_offer).accepted,
		"%s grabs the overhead line" % id)
	await _ticks(10)

	var pool := level.get_node("Zone5_SlopedSwimPool") as ChibiPool
	runner.reset_for_respawn(pool.to_global(Vector3(15.0, ChibiPool.WATER_Y - 1.50, 0.0)))
	await _ticks(55)
	check(runner.current_state == "PoolSwim" and gear.progress >= 0.99, "%s swims with dive gear" % id)
	var eyewear := assembly.find_child("eyewear | *", false, false) as MeshInstance3D if assembly else null
	check(eyewear == null or not eyewear.visible, "%s clears cosmetic eyewear in water" % id)

	runner.reset_for_respawn(DECK + Vector3.UP * 6.2)
	for tick in 35:
		if runner.can_deploy_scarf():
			break
		await physics_frame
	runner.chibi_input.set_touch_jump(true)
	await _ticks(26)
	runner.chibi_input.set_touch_jump(false)
	check(scarf._canopy_root.visible and runner.scarf_glide_phase in [&"deploy", &"glide"],
		"%s deploys a visible canopy" % id)
	runner.reset_for_respawn(DECK)
	await _ticks(14)
	check(not scarf._canopy_root.visible and scarf_mesh.visible == scarf_visible
		and (eyewear == null or eyewear.visible), "%s restores the chosen dry look" % id)

	runner.reset_for_respawn(Vector3(-21.95, 13.0, 3.65))
	var saw_reaction := false
	for tick in 185:
		await physics_frame
		if face._pose_index in [11, 14]:
			saw_reaction = true
		if saw_reaction and runner.current_state == "LedgeHang" and face._pose_index == -1:
			break
	check(saw_reaction and face._pose_index == -1, "%s reacts to a fall and returns to rest" % id)
	level.queue_free()
	await process_frame


func _capture(level: Node3D, runner: ParkourController, id: String) -> void:
	var camera := Camera3D.new()
	level.add_child(camera)
	var model := runner.get_node("VisualPivot/ChibiModel") as Node3D
	var center := runner.global_position + Vector3.UP * 0.61
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.34
	camera.make_current()
	for layer in level.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	var directory := OS.get_temp_dir().path_join("chibi_wardrobe")
	DirAccess.make_dir_recursive_absolute(directory)
	var views := {"front": model.global_basis.z, "side": model.global_basis.x, "back": -model.global_basis.z}
	for view: String in views:
		camera.global_position = center + views[view] * 2.5 + Vector3.UP * 0.10
		camera.look_at(center)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(directory.path_join("preset-" + id + "-" + view + ".png"))
	camera.queue_free()


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + message)
