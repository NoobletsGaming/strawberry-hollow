extends "res://tests/sandboxed_test.gd"

## Covers the game-owned pause adapter and real simultaneous touch events.
## Run through tests/run_all.gd so user:// stays in a disposable sandbox.

const PRACTICE_SCENE_PATH := "res://levels/character_playground/character_practice.tscn"
const TOUCH_ROLE_JUMP := 3
const TOUCH_ROLE_SLIDE := 4
const TOUCH_ROLE_PAUSE := 6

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
	var packed := load(PRACTICE_SCENE_PATH) as PackedScene
	_check(packed != null, "Character Practice scene loads")
	if packed == null:
		quit(1)
		return
	var practice := packed.instantiate() as Node3D
	practice.name = "CharacterPracticeTest"
	root.add_child(practice)
	current_scene = practice
	await process_frame
	await physics_frame

	var player := practice.get_node_or_null(^"Playground/Player") as ChibiPlayer
	var touch := practice.get_node_or_null(^"PracticeHUD/TouchControls") as CharacterPracticeTouchControls
	_check(player != null and player.has_method("set_controls_enabled")
		and player.has_method("set_touch_move") and player.has_method("set_touch_actions"),
		"The game adapter binds the reusable player API")
	_check(touch != null, "Character Practice provides its own touch controls")
	if player == null or touch == null:
		quit(1)
		return

	var move_values: Array[Vector2] = []
	var look_values: Array[Vector2] = []
	var jump_values: Array[bool] = []
	var slide_values: Array[bool] = []
	touch.move_changed.connect(func(value: Vector2) -> void: move_values.append(value))
	touch.look_delta.connect(func(value: Vector2) -> void: look_values.append(value))
	touch.jump_changed.connect(func(value: bool) -> void: jump_values.append(value))
	touch.slide_changed.connect(func(value: bool) -> void: slide_values.append(value))
	practice.set("_touch_layout", true)
	touch.set_touch_enabled(true)

	var bounds: Rect2 = touch.get("_bounds")
	var move_start := bounds.position + Vector2(bounds.size.x * 0.15, bounds.size.y * 0.75)
	_send_touch(touch, 1, true, move_start)
	_send_drag(touch, 1, move_start + Vector2(32.0, -24.0), Vector2(32.0, -24.0))
	_send_touch(touch, 2, true, touch.call("_button_center", TOUCH_ROLE_JUMP))
	_send_touch(touch, 3, true, touch.call("_button_center", TOUCH_ROLE_SLIDE))
	var look_start := bounds.position + Vector2(bounds.size.x * 0.62, bounds.size.y * 0.42)
	_send_touch(touch, 4, true, look_start)
	_send_drag(touch, 4, look_start + Vector2(13.0, -7.0), Vector2(13.0, -7.0))
	_check(not move_values.is_empty() and move_values.back().x > 0.0
		and move_values.back().y < 0.0,
		"A left touch stick moves diagonally with forward Y inverted")
	_check(jump_values == [true] and slide_values == [true]
		and bool(player.get("_touch_jump")) and bool(player.get("_touch_slide")),
		"Separate fingers can hold jump and slide at the same time")
	_check(not look_values.is_empty() and look_values.back().is_equal_approx(Vector2(13.0, -7.0)),
		"A second side finger sends raw pixel look deltas")

	_send_touch(touch, 2, false, touch.call("_button_center", TOUCH_ROLE_JUMP))
	_check(bool(player.get("_touch_slide")) and not bool(player.get("_touch_jump")),
		"Releasing jump keeps a separately held slide active")
	_send_touch(touch, 3, false, touch.call("_button_center", TOUCH_ROLE_SLIDE))
	_send_touch(touch, 1, false, move_start)
	_send_touch(touch, 4, false, look_start)

	var key_escape := InputEventKey.new()
	key_escape.keycode = KEY_ESCAPE
	key_escape.physical_keycode = KEY_ESCAPE
	key_escape.pressed = true
	practice.call("_input", key_escape)
	_check(practice.call("is_game_paused") and paused
		and not bool(player.get("_controls_enabled")) and not touch.is_touch_enabled(),
		"Escape pauses the scene and disables movement and touch input")
	var spring_arm := player.get_node(^"CameraRig/SpringArm3D") as SpringArm3D
	var paused_zoom := spring_arm.spring_length
	player.call("_set_camera_zoom", 1.0)
	_check(is_equal_approx(spring_arm.spring_length, paused_zoom),
		"The player camera cannot zoom while the practice is paused")

	var start_button := InputEventJoypadButton.new()
	start_button.button_index = JOY_BUTTON_START
	start_button.pressed = true
	practice.call("_input", start_button)
	_check(not practice.call("is_game_paused") and not paused
		and bool(player.get("_controls_enabled")) and touch.is_touch_enabled(),
		"Gamepad Start resumes controls and touch input")

	var returned_destinations: Array[StringName] = []
	practice.connect(&"return_to_atlas_requested", func(destination_id: StringName) -> void:
		returned_destinations.append(destination_id)
	)
	practice.call("pause_game")
	practice.call("return_to_atlas")
	_check(returned_destinations == [&"character_practice"] and not paused and not bool(player.get("_controls_enabled")),
		"Returning to the Atlas releases the player and clears pause state")

	print("Character Practice: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _send_touch(touch_controls: Node, index: int, pressed: bool, position: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	touch_controls.call("_input", event)


func _send_drag(touch_controls: Node, index: int, position: Vector2, delta: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	event.relative = delta
	event.screen_relative = delta
	touch_controls.call("_input", event)
