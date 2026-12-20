extends "res://tests/sandboxed_test.gd"

var failures := 0

func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", description)


func _run() -> void:
	var gym = load("res://levels/rooftop_gym/rooftop_parkour_gym.tscn").instantiate()
	gym.set("legacy_gym", true)
	root.add_child(gym)
	current_scene = gym
	await process_frame
	var player = gym.get_node("ChibiRunner")
	var director = player.get_node("ExpressionDirector")
	var hud: TouchControlsHUD = player.touch_hud
	var picker_nodes := hud.find_children("EmojiPicker", "", true, false)
	var picker: Node = hud.find_child("EmojiPicker", true, false)
	var expressions_button := hud.find_child("Expressions", true, false) as Control
	check(picker_nodes.size() == 1 and picker != null and hud.is_ancestor_of(picker),
		"Rooftop exposes exactly one picker through the shared runner HUD")
	check(expressions_button != null
		and str(expressions_button.get("accessibility_name")).contains("Expressions"),
		"The shared HUD touch target exposes the Expressions accessibility name")
	var key := InputEventKey.new()
	key.keycode = KEY_F
	key.pressed = true
	root.push_input(key)
	await process_frame
	check(picker.call("is_open") and picker.find_child("ExpressionPicker", true, false).is_visible_in_tree(),
		"F opens the shared picker in the rooftop")
	check("Esc" in picker._input_hint_label.text, "Keyboard input shows the keyboard guide")
	var touch := InputEventScreenTouch.new()
	touch.position = picker._popup.get_global_rect().get_center()
	touch.pressed = true
	root.push_input(touch)
	check("Tap a cloud" in picker._input_hint_label.text and not "F" in picker._input_hint_label.text,
		"Touch removes keyboard-only shortcuts")
	touch.pressed = false
	root.push_input(touch)
	var joy := InputEventJoypadButton.new()
	joy.button_index = JOY_BUTTON_DPAD_RIGHT
	joy.pressed = true
	root.push_input(joy)
	check("D-pad" in picker._input_hint_label.text, "Controller input replaces the touch guide")
	joy.pressed = false
	root.push_input(joy)
	check(picker._grid.get_child_count() == 20, "All twenty menu choices appear")
	if picker._grid.get_child_count() == 20:
		var button: Button = picker._grid.get_child(19)
		button.pressed.emit()
		var held_request: Dictionary = director._requests.get(picker._active_handle, {})
		check(director._face_index == 19 and director._cloud_index == 19
			and held_request.get("output") == &"both" and not held_request.get("timed", true),
			"Crying applies both outputs as a held picker request")
		picker.call("open_picker")
		picker._auto_button.pressed.emit()
		check(director._face_index == director._automatic_face and director._cloud_index == -1, "Auto releases the manual hold")
	joy.button_index = JOY_BUTTON_B
	joy.pressed = true
	root.push_input(joy)
	check(not picker.call("is_open"), "The East button closes the expression picker")
	joy.pressed = false
	root.push_input(joy)
	check(not hud.menu_open and not player.chibi_input.is_menu_open()
		and hud.is_processing_input() and picker.get("_game_input_suspended") == false,
		"Closing Expressions restores HUD and runner input without opening Pause")
	picker.call("open_picker")
	picker._mode_buttons[&"face"].pressed.emit()
	(picker._grid.get_child(2) as Button).pressed.emit()
	var face_request: Dictionary = director._requests.get(int(picker.get("_active_handle")), {})
	check(director._face_index == 2 and director._cloud_index == -1
		and face_request.get("output") == &"face",
		"Face mode changes only the face channel")
	picker.call("open_picker")
	picker._mode_buttons[&"cloud"].pressed.emit()
	(picker._grid.get_child(3) as Button).pressed.emit()
	var cloud_request: Dictionary = director._requests.get(int(picker.get("_active_handle")), {})
	check(director._face_index == director._automatic_face and director._cloud_index == 3
		and cloud_request.get("output") == &"cloud",
		"Cloud mode changes only the cloud channel")
	picker.call("open_picker")
	picker._mode_buttons[&"both"].pressed.emit()
	picker._timed_button.pressed.emit()
	(picker._grid.get_child(4) as Button).pressed.emit()
	var timed_handle := int(picker.get("_active_handle"))
	var timed_request: Dictionary = director._requests.get(timed_handle, {})
	check(director._face_index == 4 and director._cloud_index == 4
		and timed_request.get("output") == &"both" and timed_request.get("timed", false)
		and is_equal_approx(float(timed_request.get("remaining", 0.0)), 2.5),
		"The timed Both choice applies to both channels for 2.5 seconds")
	director._process(2.51)
	check(not director.has_request(timed_handle)
		and director._face_index == director._automatic_face and director._cloud_index == -1,
		"The timed picker choice returns both channels to Auto")
	picker.call("open_picker")
	picker._auto_button.pressed.emit()
	picker.call("close_picker")
	for i in director.IDS.size():
		var handle: int = director.request_expression(director.IDS[i])
		check(handle > 0 and director._face_index == i and director._cloud_index == i, "Linked " + str(director.IDS[i]))
		await process_frame
		director.release_expression(handle)
	var closed: int = director.request_expression(&"crying")
	var open: int = director.request_expression(&"neutral")
	var mesh: MeshInstance3D = player.juice.character_mesh
	for surface in mesh.mesh.get_surface_count():
		var material := mesh.mesh.surface_get_material(surface)
		if material.resource_name == "M_Chibi_EyeDark":
			var active := mesh.get_active_material(surface) as BaseMaterial3D
			check(active != null and active.albedo_color.a > 0.0, "Eyes reopen when a held crying pose is replaced")
	director.release_expression(open)
	director.release_expression(closed)
	var baseline: int = director.request_expression(&"sad")
	var overlay: int = director.request_expression(&"angry", 0.0, 3, &"cloud")
	var wink: int = director.request_expression(&"playful_wink", 0.1, 2, &"face")
	check(director._face_index == 5 and director._cloud_index == 17, "Independent channels")
	director._process(0.11)
	check(director._face_index == 18, "Timed overlay returns to held face")
	director.release_expression(wink)
	director.release_expression(overlay)
	check(director._cloud_index == 18, "Cloud returns to held pose")
	director.release_expression(baseline)
	check(director._face_index == director._automatic_face and director._cloud_index == -1, "Auto restored")
	check(director.request_expression(&"missing") == -1, "Invalid ID rejected")
	director.request_expression(&"crying")
	player.reset_for_respawn(player.global_position)
	check(director._requests.is_empty() and director._face_index == -1 and director._cloud_index == -1, "Respawn clears all requests")
	var prior_quit_policy := quit_on_go_back
	quit_on_go_back = true
	picker.call("open_picker")
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	var duplicate_back := InputEventAction.new()
	duplicate_back.action = &"ui_cancel"
	duplicate_back.pressed = true
	root.push_input(duplicate_back, true)
	duplicate_back.pressed = false
	root.push_input(duplicate_back, true)
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	var focus_owner := root.gui_get_focus_owner()
	check(not picker.call("is_open") and not hud.menu_open and not paused
		and not quit_on_go_back and (focus_owner == null or not picker.is_ancestor_of(focus_owner)),
		"Android Back and its duplicate ui_cancel close only Expressions during the quit guard")
	await create_timer(TouchControlsHUD.SYSTEM_BACK_INTERVAL + 0.05).timeout
	check(quit_on_go_back,
		"The Android Back guard restores the original quit policy after Expressions closes")
	quit_on_go_back = prior_quit_policy
	picker.call("open_picker")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not picker.call("is_open") and not player.chibi_input.is_menu_open()
		and hud.is_processing_input() and quit_on_go_back == prior_quit_policy,
		"Losing application focus closes Expressions and restores input and quit policy")
	# Let the audio server release the gym's looping wind voices before shutdown.
	for voice in gym.find_children("*", "AudioStreamPlayer3D", true, false):
		voice.stop()
	gym.queue_free()
	# Fixed-fps runs accelerate game timers, while the audio mixer uses wall time.
	var settle_until := Time.get_ticks_msec() + 350
	while Time.get_ticks_msec() < settle_until:
		await process_frame
	await process_frame
	print("Manual expression checks: ", failures, " failures")
	quit(1 if failures else 0)
