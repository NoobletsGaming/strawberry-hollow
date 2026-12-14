extends "res://tests/sandboxed_test.gd"

const PLAYGROUND := preload("res://levels/character_playground/character_playground.tscn")
const BACKWARD_DELAY_TICKS_AT_60_HZ := 18

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var playground := PLAYGROUND.instantiate()
	root.add_child(playground)
	var player := playground.get_node("Player") as ChibiPlayer
	Engine.physics_ticks_per_second = 60
	var directions: Array[Vector2] = [
		Vector2.DOWN,
		Vector2.LEFT,
		Vector2.RIGHT,
		Vector2.UP,
		Vector2(-1.0, -1.0).normalized(),
		Vector2(1.0, -1.0).normalized(),
	]
	for kind in ["controller", "keyboard", "touch"]:
		for direction: Vector2 in directions:
			await _check_input(player, kind, direction)
	await _check_interruption(player)
	await _check_partial_steering(player)
	await _check_stick_noise(player)
	playground.queue_free()
	await process_frame
	print("=== CHARACTER MANUAL STEERING: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check_input(player: ChibiPlayer, kind: String, direction: Vector2) -> void:
	player.reset_player()
	player.set_camera_settings(1.0, false)
	_set_camera_heading(player, 0.0)
	await _ticks(4)
	var is_forward := -direction.normalized().y >= cos(deg_to_rad(55.0))
	if is_forward:
		# Keep the camera frame fixed while the actor begins from a turned pose.
		player.chibi.global_rotation.y = PI * 0.5
		await _ticks(1)
	var label := "%s %s" % [kind, direction]
	var start := player.chibi.global_position
	var facing := player.chibi.snapshot().facing
	var yaw := player.camera_arm.global_rotation.y
	_set_move(player, kind, direction, true)
	await _ticks(1)
	_check(_travel_along(player, start, direction) > 0.003, "%s starts moving on its first tick" % label)
	var sustained := Vector3(direction.x, 0.0, direction.y)
	if is_forward:
		_check(absf(player.chibi.snapshot().yaw_delta) > 0.04,
			"%s starts turning on its first tick from a rotated pose" % label)
		_check(player.chibi.snapshot().facing.dot(facing) < 0.9999,
			"%s changes heading immediately from its rotated pose" % label)
		await _ticks(46)
	else:
		var is_lateral := not is_zero_approx(direction.x)
		if is_lateral:
			var opening_step := absf(player.chibi.snapshot().yaw_delta)
			_check(player.chibi.snapshot().yaw_delta * -signf(direction.x) > 0.001,
				"%s starts turning toward lateral travel on its first tick" % label)
			var peak_step := opening_step
			for _tick in 13:
				await _ticks(1)
				peak_step = maxf(peak_step, absf(player.chibi.snapshot().yaw_delta))
			var turn_angle := _facing_angle(player, facing)
			_check(turn_angle >= 80.0 and turn_angle <= 92.0,
				"%s turns about 80–90° toward travel by tick 14 (actual %.1f°)" % [label, turn_angle])
			_check(player.chibi.snapshot().facing.dot(sustained) > 0.94,
				"%s faces into lateral travel instead of holding a strafe heading" % label)
			_check(peak_step > opening_step * 1.2
				and absf(player.chibi.snapshot().yaw_delta) < peak_step,
				"%s eases into and starts braking out of the lateral turn" % label)
			await _ticks(48 - 14)
		else:
			await _ticks(BACKWARD_DELAY_TICKS_AT_60_HZ - 2)
			_check(player.chibi.snapshot().facing.dot(facing) > 0.9999,
				"%s keeps heading before the 300 ms backward-turn delay" % label)
			await _ticks(1)
			var first_step := absf(player.chibi.snapshot().yaw_delta)
			_check(first_step > 0.01 and first_step < 0.04,
				"%s begins backward alignment gradually at 300 ms" % label)
			var turn_ticks := 1
			var peak_step := first_step
			while player.chibi.snapshot().facing.dot(sustained) < 0.9999 and turn_ticks < 29:
				await _ticks(1)
				turn_ticks += 1
				peak_step = maxf(peak_step, absf(player.chibi.snapshot().yaw_delta))
			_check(turn_ticks >= 21 and turn_ticks <= 26,
				"%s settles in 21–26 turning ticks after the backward delay (actual %d)" % [label, turn_ticks])
			_check(peak_step > first_step * 3.0
				and absf(player.chibi.snapshot().yaw_delta) < peak_step * 0.75,
				"%s accelerates into and brakes out of the backward turn" % label)
			await _ticks(48 - BACKWARD_DELAY_TICKS_AT_60_HZ - turn_ticks)
	_check(player.chibi.snapshot().facing.dot(sustained) > 0.99, "%s faces sustained travel" % label)
	_check(_travel_along(player, start, direction) > 3.0, "%s continues along the original input frame" % label)
	_check(absf(angle_difference(yaw, player.camera_arm.global_rotation.y)) < 0.001,
		"%s leaves camera yaw unchanged" % label)
	_set_move(player, kind, direction, false)
	await _ticks(1)


func _check_interruption(player: ChibiPlayer) -> void:
	player.reset_player()
	await _ticks(4)
	player.set_touch_move(Vector2.LEFT)
	await _ticks(4)
	var turning := player.chibi.snapshot().facing
	_check(absf(player.chibi.snapshot().yaw_delta) > 0.04, "The reversal fixture starts with a turn in progress")
	player.set_touch_move(Vector2.RIGHT)
	await _ticks(1)
	var reverse_step := player.chibi.snapshot().yaw_delta
	_check(reverse_step < -0.001,
		"A lateral reversal starts turning toward its new direction immediately")
	await _ticks(13)
	_check(player.chibi.snapshot().facing.dot(Vector3.RIGHT) > 0.94,
		"A lateral reversal turns into the new direction within fourteen ticks")
	_check(_facing_angle(player, turning) > 70.0,
		"The reversal leaves the old heading without a partial-turn hold")
	var released := player.chibi.snapshot().facing
	player.set_touch_move(Vector2.ZERO)
	await _ticks(4)
	_check(player.chibi.snapshot().facing.dot(released) > 0.9999,
		"Release stops an active turn while physical movement brakes")

	player.set_touch_move(Vector2.DOWN)
	await _ticks(12)
	player.reset_player()
	var reset := player.chibi.snapshot().facing
	player.set_touch_move(Vector2.DOWN)
	await _ticks(BACKWARD_DELAY_TICKS_AT_60_HZ - 1)
	_check(player.chibi.snapshot().facing.dot(reset) > 0.9999,
		"Reset clears the backward-turn timer")
	player.set_touch_move(Vector2.ZERO)
	await _ticks(1)


func _check_partial_steering(player: ChibiPlayer) -> void:
	player.reset_player()
	await _ticks(4)
	var initial := player.chibi.snapshot().facing
	player.set_touch_move(Vector2.LEFT)
	await _ticks(14)
	_check(_facing_angle(player, initial) >= 80.0 and _facing_angle(player, initial) <= 92.0,
		"A sustained lateral input turns directly into travel within fourteen ticks")
	var stopped := player.chibi.snapshot().facing
	player.set_touch_move(Vector2.ZERO)
	await _ticks(2)
	_check(player.chibi.snapshot().facing.dot(stopped) > 0.9999,
		"Releasing after a lateral turn preserves the achieved facing")

	for starting_angle in [65.0, 90.0]:
		player.reset_player()
		player.chibi.global_rotation.y = deg_to_rad(starting_angle)
		await _ticks(3)
		var starting_facing := player.chibi.snapshot().facing
		player.set_touch_move(Vector2.LEFT)
		await _ticks(14)
		_check(player.chibi.snapshot().facing.dot(Vector3.LEFT) > 0.94,
			"Starting at %.0f° toward travel still aligns to the lateral input" % starting_angle)
		_check(player.chibi.snapshot().facing.dot(starting_facing) > 0.0,
			"Starting at %.0f° toward travel does not turn back toward the camera" % starting_angle)
		player.set_touch_move(Vector2.ZERO)
		await _ticks(1)

	player.reset_player()
	player.chibi.global_rotation.y = deg_to_rad(-91.0)
	await _ticks(3)
	player.set_touch_move(Vector2.LEFT)
	for tick in BACKWARD_DELAY_TICKS_AT_60_HZ - 1:
		await _ticks(1)
		var step := player.chibi.snapshot().yaw_delta
		_check(step <= 0.001 and step >= -0.22, "An opposite lateral turn takes a stable, smooth side")
	player.set_touch_move(Vector2.ZERO)
	await _ticks(1)


func _check_stick_noise(player: ChibiPlayer) -> void:
	player.reset_player()
	await _ticks(4)
	var facing := player.chibi.snapshot().facing
	var first_step := 0.0
	for tick in 14:
		var jitter := 0.12 if tick % 2 == 0 else -0.12
		_set_move(player, "controller", Vector2(-0.9, jitter), true)
		await _ticks(1)
		if tick == 0:
			first_step = absf(player.chibi.snapshot().yaw_delta)
	_check(_facing_angle(player, facing) >= 75.0
		and absf(player.chibi.snapshot().yaw_delta) > first_step,
		"Small analog direction jitter still produces an immediate eased lateral turn")
	_set_move(player, "controller", Vector2.ZERO, false)
	await _ticks(1)


func _facing_angle(player: ChibiPlayer, initial: Vector3) -> float:
	return rad_to_deg(initial.angle_to(player.chibi.snapshot().facing))


func _travel_along(player: ChibiPlayer, start: Vector3, direction: Vector2) -> float:
	var travel := player.chibi.global_position - start
	return Vector2(travel.x, travel.z).dot(direction)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)


func _set_move(player: ChibiPlayer, kind: String, direction: Vector2, held: bool) -> void:
	match kind:
		"keyboard":
			var bindings := {
				&"move_left": direction.x < -0.2,
				&"move_right": direction.x > 0.2,
				&"move_forward": direction.y < -0.2,
				&"move_back": direction.y > 0.2,
			}
			for action: StringName in bindings:
				if held and bindings[action]:
					Input.action_press(action)
				else:
					Input.action_release(action)
		"touch":
			player.set_touch_move(direction if held else Vector2.ZERO)
		"controller":
			_send_axis(JOY_AXIS_LEFT_X, direction.x if held else 0.0)
			_send_axis(JOY_AXIS_LEFT_Y, direction.y if held else 0.0)
			Input.flush_buffered_events()


func _set_camera_heading(player: ChibiPlayer, yaw: float) -> void:
	player.set("_camera_yaw", yaw)
	player.set("_display_yaw", yaw)
	player.call("_apply_camera_orbit")


func _send_axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	event.device = 0
	Input.parse_input_event(event)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
