extends "res://tests/sandboxed_test.gd"

## Exercises the fresh character playground, its shared input route and the
## ramp-to-ledge-to-landing path.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only test_character_playground

const SCENE_PATH := "res://levels/character_playground/character_playground.tscn"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)


func _run() -> void:
	var original_mouse_mode := Input.mouse_mode
	var packed := load(SCENE_PATH) as PackedScene
	_check(packed != null, "The playground scene loads")
	if packed == null:
		quit(1)
		return
	var playground := packed.instantiate() as Node3D
	root.add_child(playground)
	await process_frame
	await physics_frame
	await physics_frame

	var player := playground.get_node_or_null(^"Player") as ChibiPlayer
	var chibi := player.chibi if player != null else null
	var camera_arm := player.get_node_or_null(^"CameraRig/SpringArm3D") as SpringArm3D \
		if player != null else null
	_check(chibi != null and chibi.has_method("set_intent") and chibi.has_method("reset_to")
		and chibi.has_method("snapshot"), "The playable preset uses the fresh character API")
	var animation_tree := chibi.get_node_or_null(^"AnimationTree") as AnimationTree \
		if chibi != null else null
	_check(animation_tree != null and animation_tree.active,
		"The playable wrapper keeps Chibi's animation integration active")
	_check(player != null and player.has_method("set_controls_enabled")
		and player.has_method("reset_player") and player.has_method("set_touch_move")
		and player.has_method("look_by") and player.has_method("set_touch_actions"),
		"The wrapper exposes the game-adapter control API")
	_check(chibi != null and chibi.snapshot().grounded, "Chibi starts grounded at foot level")
	_check(camera_arm != null and is_equal_approx(camera_arm.spring_length, 5.4),
		"The camera frames the character at the intended close distance")
	_check(playground.get_node_or_null(^"HUD/Controls/Hints") is Label,
		"Readable keyboard, gamepad and orbit hints are present")
	_check(playground.get_node_or_null(^"Course/Ramp/CollisionShape3D") is CollisionShape3D
		and playground.get_node_or_null(^"Course/Deck/CollisionShape3D") is CollisionShape3D
		and playground.get_node_or_null(^"Course/Wall/CollisionShape3D") is CollisionShape3D,
		"The ramp, raised deck and wall have matching collision shapes")
	var bare_scene := load("res://features/character/chibi.tscn") as PackedScene
	var bare_actor := bare_scene.instantiate() if bare_scene != null else null
	_check(bare_actor != null and bare_actor.get_node_or_null(^"CameraRig") == null
		and not bare_actor.has_method("_unhandled_input")
		and not bare_actor.has_method("set_controls_enabled"),
		"A bare Chibi actor does not claim input or a camera")
	if bare_actor != null:
		bare_actor.free()
	var player_scene := load("res://features/character/chibi_player.tscn") as PackedScene
	var second_player := player_scene.instantiate() as ChibiPlayer if player_scene != null else null
	if second_player != null:
		var forward_bindings := _action_event_texts(&"move_forward")
		InputMap.erase_action(&"move_back")
		second_player.position = Vector3(40.0, 0.0, 0.0)
		playground.add_child(second_player)
		await process_frame
		_check(player._owns_local_controls and not second_player._owns_local_controls
			and player.camera.current and not second_player.camera.current,
			"One wrapper owns input and the active camera in its viewport")
		_check(InputMap.has_action(&"move_back")
			and InputMap.action_get_events(&"move_back").size() >= 3,
			"Missing actions receive usable keyboard and gamepad defaults")
		_check(_action_event_texts(&"move_forward") == forward_bindings,
			"Existing action bindings remain unchanged")
		second_player.free()

	if chibi != null:
		var spawn := chibi.global_transform
		Input.action_press(&"move_left")
		for _frame in 42:
			await physics_frame
		Input.action_release(&"move_left")
		for _frame in 12:
			await physics_frame
		Input.action_press(&"move_forward")
		for _frame in 90:
			await physics_frame
		var ramp_position := chibi.global_position
		_check(ramp_position.x < -2.2 and ramp_position.x > -5.0
			and ramp_position.z < 1.0 and ramp_position.y > 0.4,
			"Camera-relative movement reaches and climbs the ramp (%s)" % ramp_position)

		for _frame in 77:
			await physics_frame
		Input.action_release(&"move_forward")
		for _frame in 50:
			await physics_frame
		var landing_position := chibi.global_position
		var landing := chibi.snapshot()
		var landing_distance := Vector2(
			landing_position.x + 3.4,
			landing_position.z + 8.15
		).length()
		_check(landing.grounded and landing_position.y < 0.15
			and landing_position.z < -7.0 and landing_distance < 1.8,
			"Walking off the ledge lands in the marked landing area (%s, distance %.2f)"
			% [landing_position, landing_distance])

		player.reset_player()
		for _frame in 3:
			await physics_frame
		_check(chibi.global_position.distance_to(spawn.origin) < 0.02
			and chibi.velocity.is_zero_approx(), "Reset restores the spawn pose and clears velocity")

		Input.action_press(&"jump")
		await physics_frame
		var jump_first_tick := chibi.snapshot()
		_check(jump_first_tick.grounded
			and is_equal_approx(jump_first_tick.jump_anticipation, 1.0 / 3.0)
			and not jump_first_tick.just_jumped,
			"Space or gamepad A starts grounded jump anticipation on its first physics tick")
		await physics_frame
		var jump_second_tick := chibi.snapshot()
		_check(jump_second_tick.grounded
			and is_equal_approx(jump_second_tick.jump_anticipation, 2.0 / 3.0)
			and not jump_second_tick.just_jumped,
			"Held jump advances its second grounded anticipation tick")
		await physics_frame
		var jump_third_tick := chibi.snapshot()
		_check(jump_third_tick.grounded
			and is_equal_approx(jump_third_tick.jump_anticipation, 1.0)
			and not jump_third_tick.just_jumped,
			"Held jump completes its third grounded anticipation tick")
		await physics_frame
		var jump_started := chibi.snapshot()
		for _frame in 44:
			await physics_frame
		Input.action_release(&"jump")
		var after_held_jump := chibi.snapshot()
		_check(jump_started.just_jumped and is_zero_approx(jump_started.jump_anticipation)
			and jump_started.vertical_speed > 0.5,
			"Space or gamepad A launches after three grounded ticks (vy %.2f)"
			% jump_started.vertical_speed)
		_check(after_held_jump.grounded and chibi.global_position.y < 0.15,
			"Holding jump does not repeat after landing")

		player.reset_player()
		for _frame in 3:
			await physics_frame
		Input.action_press(&"move_forward")
		for _frame in 30:
			await physics_frame
		Input.action_press(&"slide_roll")
		for _frame in 3:
			await physics_frame
		_check(chibi.snapshot().sliding, "C or Ctrl sends the shared slide action to Chibi")
		Input.action_release(&"slide_roll")
		Input.action_release(&"move_forward")
		for _frame in 6:
			await physics_frame
		var has_c := false
		var has_ctrl := false
		for event: InputEvent in InputMap.action_get_events(&"slide_roll"):
			if event is InputEventKey:
				has_c = has_c or event.physical_keycode == KEY_C
				has_ctrl = has_ctrl or event.physical_keycode == KEY_CTRL
		_check(has_c and has_ctrl, "C and Ctrl share the slide_roll action")

		player.reset_player()
		for _frame in 3:
			await physics_frame
		var touch_start := chibi.global_position
		player.set_touch_move(Vector2(0.0, -1.0))
		for _frame in 24:
			await physics_frame
		player.set_touch_move(Vector2.ZERO)
		var touch_delta := chibi.global_position - touch_start
		_check(touch_delta.z < -0.2,
			"Touch movement uses the same forward locomotion path")
		player.set_touch_actions(false, true)
		await physics_frame
		await physics_frame
		_check(chibi.snapshot().sliding, "Touch slide reaches the shared motor action")
		player.set_touch_actions(false, false)
		player.reset_player()
		for _frame in 3:
			await physics_frame
		player.set_touch_actions(true, false)
		player.set_touch_actions(false, false)
		await physics_frame
		var touch_first_tick := chibi.snapshot()
		_check(touch_first_tick.grounded
			and is_equal_approx(touch_first_tick.jump_anticipation, 1.0 / 3.0)
			and not touch_first_tick.just_jumped,
			"A quick touch tap survives as grounded anticipation after release")
		await physics_frame
		var touch_second_tick := chibi.snapshot()
		_check(is_equal_approx(touch_second_tick.jump_anticipation, 2.0 / 3.0)
			and not touch_second_tick.just_jumped,
			"Released touch tap advances its second anticipation tick")
		await physics_frame
		var touch_third_tick := chibi.snapshot()
		_check(is_equal_approx(touch_third_tick.jump_anticipation, 1.0)
			and not touch_third_tick.just_jumped,
			"Released touch tap completes grounded anticipation")
		await physics_frame
		var touch_jump := chibi.snapshot()
		_check(touch_jump.just_jumped and is_zero_approx(touch_jump.jump_anticipation)
			and touch_jump.vertical_speed > 0.5,
			"A quick touch jump tap launches on the fourth physics tick")
		player.reset_player()
		for _frame in 3:
			await physics_frame
		var paused_position := chibi.global_position
		var paused_zoom := camera_arm.spring_length
		player.set_controls_enabled(false)
		player.set_touch_move(Vector2(1.0, 0.0))
		player.set_touch_actions(true, true)
		_send_wheel(player, MOUSE_BUTTON_WHEEL_UP)
		for _frame in 12:
			await physics_frame
		_check(Vector2(chibi.global_position.x - paused_position.x,
			chibi.global_position.z - paused_position.z).length() < 0.02
			and is_equal_approx(camera_arm.spring_length, paused_zoom),
			"Disabling controls suppresses touch movement and camera zoom")
		player.set_controls_enabled(true)

		player.reset_player()
		for _frame in 3:
			await physics_frame
		await _hold_action(&"move_forward", 40)
		await _hold_action(&"move_right", 90)
		var wall_position := chibi.global_position
		_check(wall_position.x > 2.2 and wall_position.x < 3.3
			and wall_position.z > 0.7 and wall_position.z < 4.2,
			"The wall blocks movement without pushing through its collision (%s)" % wall_position)

		player.reset_player()
		for _frame in 3:
			await physics_frame
		player.set_camera_settings(1.0, false)
		player.set("_camera_yaw", 0.0)
		player.set("_camera_pitch", -0.22)
		player.set("_display_yaw", 0.0)
		player.set("_display_pitch", -0.22)
		player.set("_look_accum", Vector2.ZERO)
		player.call("_apply_camera_orbit")
		# Headless runs cannot own the operating-system pointer. Mark the test
		# input path captured explicitly without asserting a platform mouse mode.
		player.set("_owns_mouse_capture", true)
		var normal_start := chibi.global_position
		_send_mouse_motion(player, Vector2(60.0, 0.0))
		_check(is_zero_approx(float(player.get("_camera_yaw"))),
			"Mouse deltas wait for the next physics input sample")
		player.call("_physics_process", 1.0 / 60.0)
		var steering_yaw := float(player.get("_camera_yaw"))
		_check(is_equal_approx(steering_yaw, -60.0 * 0.0028),
			"Mouse look uses the Gym yaw sensitivity")
		_check(is_zero_approx(camera_arm.global_rotation.y),
			"Mouse input updates the camera target without snapping the displayed view")
		player.call("_process", 1.0 / 60.0)
		var display_yaw_before_release := camera_arm.global_rotation.y
		var display_error_before_release := absf(angle_difference(display_yaw_before_release, steering_yaw))
		_check(display_yaw_before_release < -0.01 and display_error_before_release > 0.01,
			"The rendered camera eases toward its steering target")
		_send_mouse_button(player, MOUSE_BUTTON_RIGHT, true)
		_send_mouse_button(player, MOUSE_BUTTON_RIGHT, false)
		player.call("_physics_process", 1.0 / 60.0)
		_check(is_equal_approx(float(player.get("_camera_yaw")), steering_yaw),
			"Right mouse release keeps the current camera steering target")
		player.call("_process", 1.0 / 60.0)
		var display_error_after_release := absf(angle_difference(camera_arm.global_rotation.y, steering_yaw))
		_check(display_error_after_release < display_error_before_release
			and display_error_after_release > 0.001,
			"Releasing mouse look continues the smooth camera ease without a snap")
		Input.action_press(&"move_forward")
		for _frame in 20:
			await physics_frame
		Input.action_release(&"move_forward")
		var normal_delta := chibi.global_position - normal_start
		var normal_ratio := absf(normal_delta.x / normal_delta.z)
		_check(normal_delta.z < -0.15
			and absf(normal_ratio - absf(tan(steering_yaw))) < 0.2,
			"Forward movement follows the camera steering target after mouse release")
		_check(absf(angle_difference(camera_arm.global_rotation.y, steering_yaw)) < 0.01,
			"The displayed camera finishes easing to its steering target")

		player.set("_camera_yaw", PI - 0.02)
		player.set("_display_yaw", PI - 0.02)
		player.call("_apply_camera_orbit")
		_send_mouse_motion(player, Vector2(-20.0, 0.0))
		player.call("_physics_process", 1.0 / 60.0)
		var wrapped_target_yaw := float(player.get("_camera_yaw"))
		_check(wrapped_target_yaw < -3.0 and absf(wrapped_target_yaw) <= PI,
			"Mouse yaw target crosses the wrap boundary without a long turn")
		player.call("_process", 1.0 / 60.0)
		_check(absf(angle_difference(camera_arm.global_rotation.y, PI - 0.02)) < 0.05,
			"Rendered yaw takes the short path across the wrap boundary")
		_send_mouse_motion(player, Vector2(0.0, -10000.0))
		player.call("_physics_process", 1.0 / 60.0)
		_check(is_equal_approx(float(player.get("_camera_pitch")), deg_to_rad(58.0)),
			"Camera pitch clamps at the Gym's upper limit")
		_send_mouse_motion(player, Vector2(0.0, 10000.0))
		player.call("_physics_process", 1.0 / 60.0)
		_check(is_equal_approx(float(player.get("_camera_pitch")), deg_to_rad(-72.0)),
			"Camera pitch clamps at the Gym's lower limit")

		_send_key(player, KEY_ALT, true)
		_check(not bool(player.get("_owns_mouse_capture")),
			"Holding Alt releases pointer ownership")
		_send_key(player, KEY_ALT, false)
		if DisplayServer.get_name() == "headless":
			_check(not bool(player.get("_owns_mouse_capture")),
				"Headless tests do not claim operating-system mouse capture")
		else:
			_check(bool(player.get("_owns_mouse_capture"))
				and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED,
				"Releasing Alt restores desktop mouse capture")
		player.set("_owns_mouse_capture", true)
		_send_key(player, KEY_ESCAPE, true)
		_check(not bool(player.get("_owns_mouse_capture")),
			"Escape releases the captured pointer")
		_send_mouse_button(player, MOUSE_BUTTON_LEFT, true)
		if DisplayServer.get_name() != "headless":
			_check(bool(player.get("_owns_mouse_capture")),
				"A click recaptures the desktop pointer")
		player.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		_check(not bool(player.get("_owns_mouse_capture")),
			"Losing application focus releases mouse capture")
		_send_key(player, KEY_ALT, true)
		player.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		_send_key(player, KEY_ALT, false)
		_check(not bool(player.get("_owns_mouse_capture")),
			"An Alt release after focus loss does not recapture the pointer")
		player.set("_owns_mouse_capture", true)
		chibi.global_position = spawn.origin + Vector3.RIGHT
		_send_key(player, KEY_R, true)
		_check(chibi.global_position.distance_to(spawn.origin) < 0.02,
			"R resets Chibi to the spawn pose")
		chibi.global_position = spawn.origin + Vector3.RIGHT
		var reset_button := InputEventJoypadButton.new()
		reset_button.button_index = JOY_BUTTON_BACK
		reset_button.pressed = true
		player.call("_unhandled_input", reset_button)
		_check(chibi.global_position.distance_to(spawn.origin) < 0.02,
			"Gamepad View resets Chibi to the spawn pose")

		var default_zoom := camera_arm.spring_length
		_send_wheel(player, MOUSE_BUTTON_WHEEL_UP)
		_check(camera_arm.spring_length < default_zoom,
			"Mouse wheel up brings the camera closer")
		_send_wheel(player, MOUSE_BUTTON_WHEEL_DOWN)
		_check(is_equal_approx(camera_arm.spring_length, default_zoom),
			"Mouse wheel down returns the camera to its prior distance")
		_send_wheel(player, MOUSE_BUTTON_WHEEL_UP, 0.25)
		_check(is_equal_approx(camera_arm.spring_length, default_zoom - 0.65 * 0.25),
			"High-precision wheel input preserves its fractional factor")
		_send_wheel(player, MOUSE_BUTTON_WHEEL_DOWN, 0.25)
		_check(is_equal_approx(camera_arm.spring_length, default_zoom),
			"Fractional wheel zoom returns to its prior distance")
		_send_wheel(player, MOUSE_BUTTON_WHEEL_UP, 0.0)
		_check(is_equal_approx(camera_arm.spring_length, default_zoom - 0.65),
			"Unsupported wheel factors retain the standard step")
		_send_wheel(player, MOUSE_BUTTON_WHEEL_DOWN, 0.0)
		_check(is_equal_approx(camera_arm.spring_length, default_zoom),
			"Standard wheel step returns to its prior distance")

		for capture_state in [false, true]:
			player.set("_owns_mouse_capture", capture_state)
			var before_gesture := camera_arm.spring_length
			_send_pan(player, Vector2(32.0, 0.0))
			_check(is_equal_approx(camera_arm.spring_length, before_gesture),
				"Horizontal pan is ignored with capture=%s" % capture_state)
			_send_pan(player, Vector2(0.0, -0.5))
			_check(is_equal_approx(camera_arm.spring_length, before_gesture - 0.08),
				"Vertical pan smoothly zooms closer with capture=%s" % capture_state)
			_send_pan(player, Vector2(0.0, 0.5))
			_check(is_equal_approx(camera_arm.spring_length, before_gesture),
				"Vertical pan smoothly zooms back out with capture=%s" % capture_state)
			_send_magnify(player, 1.1)
			_check(camera_arm.spring_length < before_gesture,
				"Pinching outward zooms closer with capture=%s" % capture_state)
			_send_magnify(player, 1.0 / 1.1)
			_check(is_equal_approx(camera_arm.spring_length, before_gesture),
				"Pinching inward zooms back out with capture=%s" % capture_state)

		var duplicate_pan := InputEventPanGesture.new()
		duplicate_pan.delta = Vector2(0.0, -0.5)
		var before_duplicate := camera_arm.spring_length
		player.call("_on_window_input", duplicate_pan)
		player.call("_on_window_input", duplicate_pan)
		_check(is_equal_approx(camera_arm.spring_length, before_duplicate - 0.08),
			"Duplicate delivery of one pan event zooms only once")
		_send_pan(player, Vector2(0.0, 0.5))
		var before_same_deltas := camera_arm.spring_length
		_send_pan(player, Vector2(0.0, -0.5))
		_send_pan(player, Vector2(0.0, -0.5))
		_check(is_equal_approx(camera_arm.spring_length, before_same_deltas - 0.16),
			"Separate equal pan events both contribute")
		_send_pan(player, Vector2(0.0, 1.0))

		_send_pan(player, Vector2(0.0, -1000.0))
		_check(is_equal_approx(camera_arm.spring_length, 2.4),
			"Pan zoom respects the close limit")
		_send_pan(player, Vector2(0.0, 1000.0))
		_check(is_equal_approx(camera_arm.spring_length, 9.5),
			"Pan zoom respects the wide limit")
		_send_magnify(player, 100.0)
		_check(is_equal_approx(camera_arm.spring_length, 2.4),
			"Pinch zoom respects the close limit")
		_send_magnify(player, 0.01)
		_check(is_equal_approx(camera_arm.spring_length, 9.5),
			"Pinch zoom respects the wide limit")
		for _step in 20:
			_send_wheel(player, MOUSE_BUTTON_WHEEL_UP)
		_check(is_equal_approx(camera_arm.spring_length, 2.4),
			"Camera zoom stops at its close limit")
		for _step in 20:
			_send_wheel(player, MOUSE_BUTTON_WHEEL_DOWN)
		_check(is_equal_approx(camera_arm.spring_length, 9.5),
			"Camera zoom stops at its wide limit")

	for action in [&"move_left", &"move_right", &"move_forward", &"move_back", &"jump", &"slide_roll"]:
		Input.action_release(action)
	playground.free()
	playground = null
	await process_frame
	_check(Input.mouse_mode == original_mouse_mode,
		"Leaving the playground restores the prior mouse mode")
	print("=== CHARACTER PLAYGROUND: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _hold_action(action: StringName, physics_frames: int) -> void:
	Input.action_press(action)
	for _frame in physics_frames:
		await physics_frame
	Input.action_release(action)
	await physics_frame


func _action_event_texts(action: StringName) -> PackedStringArray:
	var descriptions := PackedStringArray()
	if not InputMap.has_action(action):
		return descriptions
	for event: InputEvent in InputMap.action_get_events(action):
		descriptions.append(event.as_text())
	return descriptions


func _send_wheel(player: Node, button: MouseButton, factor: float = 1.0) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.factor = factor
	event.pressed = true
	player.call("_unhandled_input", event)


func _send_pan(player: Node, delta: Vector2) -> void:
	var event := InputEventPanGesture.new()
	event.delta = delta
	player.call("_on_window_input", event)


func _send_magnify(player: Node, factor: float) -> void:
	var event := InputEventMagnifyGesture.new()
	event.factor = factor
	player.call("_on_window_input", event)


func _send_mouse_button(player: Node, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	player.call("_unhandled_input", event)


func _send_mouse_motion(player: Node, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	player.call("_unhandled_input", event)


func _send_key(player: Node, keycode: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	player.call("_unhandled_input", event)
