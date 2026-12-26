extends "res://tests/sandboxed_test.gd"
## Exercise keyboard and gamepad sprint and analog movement through the local player wrapper.

const PLAYER_SCENE := preload("res://features/character/chibi_player.tscn")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var floor_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100.0, 1.0, 100.0)
	collision.shape = box
	collision.position.y = -0.5
	floor_body.add_child(collision)
	root.add_child(floor_body)
	var player := PLAYER_SCENE.instantiate() as ChibiPlayer
	player.capture_pointer_on_ready = false
	root.add_child(player)
	for _tick in range(8):
		await physics_frame
	var base_speed := player.chibi.jog_speed
	_shift(true)
	for _tick in range(8):
		await physics_frame
	_check(is_zero_approx(player._sprint_trail.strength), "Holding Shift while idle creates no trail")
	_shift(false)
	for _tick in range(2):
		await physics_frame
	Input.action_press(&"move_forward")
	for _tick in range(35):
		await physics_frame
	var normal := player.chibi.snapshot().speed
	_check(absf(normal - base_speed) < 0.15, "Full input reaches normal speed")
	_shift(true)
	for _tick in range(35):
		await physics_frame
	var sprint := player.chibi.snapshot().speed
	_check(absf(sprint - base_speed * 1.25) < 0.15, "Shift reaches 1.25 times normal speed")
	_check(is_equal_approx(player._sprint_trail.strength, 1.0), "Actual sprint enables the trail")
	_shift(false)
	for _tick in range(35):
		await physics_frame
	_check(absf(player.chibi.snapshot().speed - base_speed) < 0.15, "Release restores normal speed")
	_check(is_zero_approx(player._sprint_trail.strength), "Trail fades after sprint release")
	_stick_click(true)
	for _tick in range(35):
		await physics_frame
	_check(absf(player.chibi.snapshot().speed - base_speed * 1.25) < 0.15,
		"Clicking the left stick reaches the same sprint speed as Shift")
	_stick_click(false)
	for _tick in range(35):
		await physics_frame
	_check(absf(player.chibi.snapshot().speed - base_speed) < 0.15,
		"Releasing the stick click restores normal speed")
	Input.action_release(&"move_forward")
	player.set_touch_move(Vector2(0.0, -0.375))
	for _tick in range(35):
		await physics_frame
	_check(absf(player.chibi.snapshot().speed - base_speed * 0.375) < 0.15,
		"Analog input retains proportional walking speed")
	_shift(true)
	for _tick in range(4):
		await physics_frame
	player.set_controls_enabled(false)
	_check(is_equal_approx(player.chibi.jog_speed, base_speed), "Disabling controls restores authored speed")
	_shift(false)
	player.chibi.jog_speed = 5.2
	player.set_controls_enabled(true)
	_shift(true)
	for _tick in range(4):
		await physics_frame
	_check(is_equal_approx(player.chibi.jog_speed, 6.5), "Sprint uses current authored tuning")
	_shift(false)
	for _tick in range(4):
		await physics_frame
	_check(is_equal_approx(player.chibi.jog_speed, 5.2), "Release restores custom tuning")
	Input.action_press(&"move_forward")
	_shift(true)
	for _tick in range(35):
		await physics_frame
	_check(player._sprint_trail.strength > 0.0, "Custom-speed sprint enables the trail")
	_check(player.chibi.begin_external_control(), "External control begins")
	for _tick in range(3):
		await physics_frame
	_check(is_zero_approx(player._sprint_trail.strength), "External control clears the trail")
	player.travel_to(Transform3D.IDENTITY)
	_check(is_zero_approx(player._sprint_trail.strength), "Travel clears the trail")
	_shift(false)
	Input.action_release(&"move_forward")
	player.queue_free()
	floor_body.queue_free()
	for _tick in range(3):
		await physics_frame
	print("CHIBI PLAYER SPRINT: %d failures" % _failures)
	quit(1 if _failures else 0)


func _shift(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SHIFT
	event.physical_keycode = KEY_SHIFT
	event.location = KEY_LOCATION_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)


func _stick_click(pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_LEFT_STICK
	event.pressed = pressed
	Input.parse_input_event(event)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
