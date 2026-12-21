extends "res://tests/sandboxed_test.gd"

const CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_add_floor(world)
	await _ticks(3)

	await _test_precedence_and_edges(world)
	await _test_reset_and_blocked_standing(world)
	await _test_actor_timer_isolation(world)
	await _test_roll_buffer_boundaries(world)
	await _test_support_loss_exits(world)
	world.queue_free()
	await process_frame

	print("=== SH_CHARACTER TRANSITIONS: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_precedence_and_edges(world: Node3D) -> void:
	var priority := _add_character(world, Vector3(-10.0, 0.0, 0.0))
	priority.slide_duration = 0.3
	await _ticks(3)
	await _drive(priority, Vector3.FORWARD, false, false, 42)
	priority.set_intent(Vector3.FORWARD, true, true)
	await physics_frame
	var slide_first := priority.snapshot()
	_check(slide_first.sliding and not slide_first.rolling and slide_first.grounded,
		"A valid ground slide takes precedence over a simultaneous jump edge")
	_check(absf(slide_first.vertical_speed) < 0.1,
		"The ignored simultaneous jump does not add upward velocity")

	await _drive(priority, Vector3.FORWARD, true, true, 32)
	var held_after_slide := priority.snapshot()
	_check(held_after_slide.grounded and not held_after_slide.sliding,
		"Holding the accepted slide input through expiry does not restart it")
	_check(absf(held_after_slide.vertical_speed) < 0.1,
		"The simultaneous jump edge is not deferred until slide expiry")
	priority.set_intent(Vector3.ZERO, false, false)
	await physics_frame
	priority.set_intent(Vector3.ZERO, true, false)
	await physics_frame
	_check(not priority.snapshot().grounded and priority.snapshot().vertical_speed > 0.0,
		"A released and newly pressed jump starts after the slide")

	var tap := _add_character(world, Vector3(-5.0, 0.0, 0.0))
	await _ticks(3)
	await _drive(tap, Vector3.RIGHT, false, false, 42)
	tap.set_intent(Vector3.RIGHT, false, true)
	tap.set_intent(Vector3.RIGHT, false, false)
	await physics_frame
	_check(tap.snapshot().sliding,
		"A slide press and release before physics preserves its fresh edge for one tick")
	tap.set_intent(Vector3.RIGHT, false, false)
	await physics_frame
	_check(not tap.snapshot().sliding,
		"The quick slide tap exits on the following physics tick")
	tap.queue_free()

	var invalid := _add_character(world, Vector3.ZERO)
	invalid.slide_min_speed = 20.0
	await _ticks(3)
	invalid.set_intent(Vector3.ZERO, true, true)
	await physics_frame
	_check(not invalid.snapshot().sliding and not invalid.snapshot().grounded
		and invalid.snapshot().vertical_speed > 0.0,
		"An invalid ground slide leaves the simultaneous jump available")
	var landed_without_roll := false
	for _tick in 70:
		invalid.set_intent(Vector3.ZERO, true, true)
		await physics_frame
		var state := invalid.snapshot()
		if state.grounded:
			landed_without_roll = not state.rolling
			break
	_check(landed_without_roll,
		"A rejected grounded slide edge held through a jump does not become an air roll")


func _test_reset_and_blocked_standing(world: Node3D) -> void:
	var character := _add_character(world, Vector3(10.0, 0.0, 0.0))
	await _ticks(3)
	await _drive(character, Vector3.RIGHT, false, false, 42)
	var standing_height := _capsule(character).height
	var ceiling := _add_ceiling(world, character.global_position + Vector3.UP * 1.1)
	character.slide_duration = 0.8
	character.set_intent(Vector3.ZERO, true, true)
	await physics_frame
	_check(character.snapshot().sliding and _capsule(character).height < standing_height,
		"A valid slide lowers the capsule before a blocked ceiling")

	var reset_pose := Transform3D(Basis.IDENTITY, character.global_position)
	character.reset_to(reset_pose)
	var reset_state := character.snapshot()
	_check(reset_state.was_reset and not reset_state.grounded and not reset_state.sliding
		and not reset_state.rolling and reset_state.speed == 0.0 and reset_state.vertical_speed == 0.0,
		"Reset during a slide clears motion and leaves support unresolved")
	_check(_capsule(character).height < standing_height,
		"Reset keeps the low capsule while standing clearance is blocked")
	await _ticks(3)
	_check(character.snapshot().grounded and not character.snapshot().sliding
		and not character.snapshot().rolling,
		"The reset pose resolves to grounded without restarting held actions")

	ceiling.queue_free()
	await _ticks(3)
	_check(absf(_capsule(character).height - standing_height) < 0.001,
		"Standing clearance is retried and restored after the ceiling is removed")
	character.set_intent(Vector3.ZERO, true, false)
	await physics_frame
	_check(not character.snapshot().grounded and character.snapshot().vertical_speed > 0.0,
		"A fresh jump edge is accepted after reset clears held input")


func _test_actor_timer_isolation(world: Node3D) -> void:
	var first := _add_character(world, Vector3(20.0, 0.0, 0.0))
	var second := _add_character(world, Vector3(30.0, 0.0, 0.0))
	first.slide_duration = 0.45
	second.slide_duration = 0.45
	await _ticks(3)
	for _tick in 42:
		first.set_intent(Vector3.FORWARD, false, false)
		second.set_intent(Vector3.FORWARD, false, false)
		await physics_frame
	first.set_intent(Vector3.FORWARD, false, true)
	second.set_intent(Vector3.FORWARD, false, false)
	await physics_frame
	_check(first.snapshot().sliding and not second.snapshot().sliding,
		"A slide edge changes only the actor that received it")

	await _drive_pair(first, second, Vector3.FORWARD, true, Vector3.FORWARD, false, 15)
	second.set_intent(Vector3.FORWARD, false, true)
	first.set_intent(Vector3.FORWARD, false, true)
	await physics_frame
	await _drive_pair(first, second, Vector3.FORWARD, true, Vector3.FORWARD, true, 14)
	_check(not first.snapshot().sliding and second.snapshot().sliding,
		"Staggered slide timers expire independently for two actors")

	first.reset_to(Transform3D(Basis.IDENTITY, first.global_position))
	_check(not first.snapshot().sliding and second.snapshot().sliding,
		"Resetting one actor leaves the other actor's active slide intact")
	await _drive(second, Vector3.FORWARD, false, true, 16)
	_check(not second.snapshot().sliding,
		"The second actor's own slide timer continues after the other actor resets")


func _test_roll_buffer_boundaries(world: Node3D) -> void:
	var inside := _add_character(world, Vector3(40.0, 4.0, 0.0))
	inside.roll_buffer_window = 0.38
	inside.roll_duration = 0.2
	await physics_frame
	var inside_time := await _wait_until_landing_time(inside, 0.0, 0.28)
	_check(not inside.snapshot().grounded and inside_time < inside.roll_buffer_window - 0.05,
		"The accepted roll press is made safely inside the landing buffer")
	inside.set_intent(Vector3.ZERO, false, true)
	await physics_frame
	var inside_started := false
	for _tick in 35:
		if inside.snapshot().rolling:
			inside_started = true
			break
		inside.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(inside_started and inside.snapshot().grounded,
		"A fresh airborne slide edge inside the buffer starts a landing roll")
	var inside_ended := false
	for _tick in 25:
		inside.set_intent(Vector3.ZERO, false, false)
		await physics_frame
		if not inside.snapshot().rolling:
			inside_ended = inside.snapshot().grounded
			break
	_check(inside_ended,
		"A landing roll exits on its actor-local duration")

	var outside := _add_character(world, Vector3(50.0, 4.0, 0.0))
	outside.roll_buffer_window = 0.38
	await physics_frame
	var outside_time := await _wait_until_landing_time(outside, 0.0, 0.48)
	_check(not outside.snapshot().grounded and outside_time > outside.roll_buffer_window + 0.04,
		"The rejected roll press is made safely outside the landing buffer")
	outside.set_intent(Vector3.ZERO, false, true)
	await physics_frame
	var outside_rolled := false
	var outside_landed := false
	for _tick in 60:
		var state := outside.snapshot()
		outside_rolled = outside_rolled or state.rolling
		if state.grounded:
			outside_landed = true
			break
		outside.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(outside_landed and not outside_rolled,
		"A fresh air edge outside the buffer lands normally without a roll")


func _test_support_loss_exits(world: Node3D) -> void:
	_add_static_box(world, Vector3(-30.0, 1.75, 0.0), Vector3(4.0, 0.5, 4.0))
	var slider := _add_character(world, Vector3(-30.0, 2.0, 0.0))
	await _ticks(3)
	await _drive(slider, Vector3.BACK, false, false, 22)
	slider.set_intent(Vector3.BACK, false, true)
	await physics_frame
	_check(slider.snapshot().sliding, "The raised-edge fixture starts a valid grounded slide")
	var slide_lost_support := false
	for _tick in 35:
		slider.set_intent(Vector3.BACK, false, true)
		await physics_frame
		if not slider.snapshot().grounded:
			slide_lost_support = not slider.snapshot().sliding
			break
	_check(slide_lost_support,
		"A slide exits when the actor leaves its platform support")

	_add_static_box(world, Vector3(-45.0, 1.75, 0.0), Vector3(4.0, 0.5, 4.0))
	var roller := _add_character(world, Vector3(-45.0, 4.0, 1.25))
	roller.rotation.y = PI
	roller.roll_buffer_window = 0.38
	await physics_frame
	var roll_time := await _wait_until_landing_time(roller, 2.0, 0.28)
	_check(not roller.snapshot().grounded and roll_time < roller.roll_buffer_window - 0.05,
		"The platform-edge roll press is made inside the landing buffer")
	roller.set_intent(Vector3.ZERO, false, true)
	await physics_frame
	var roll_seen := false
	var roll_left_support := false
	for _tick in 70:
		var state := roller.snapshot()
		if roll_seen and not state.grounded:
			roll_left_support = not state.rolling
			break
		roll_seen = roll_seen or (state.grounded and state.rolling)
		roller.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(roll_seen and roll_left_support,
		"A landing roll exits when the actor leaves its platform support")


func _drive(character: ShCharacter3D, direction: Vector3, jump: bool, slide: bool, count: int) -> void:
	for _tick in count:
		character.set_intent(direction, jump, slide)
		await physics_frame


func _drive_pair(
	first: ShCharacter3D,
	second: ShCharacter3D,
	first_direction: Vector3,
	first_slide: bool,
	second_direction: Vector3,
	second_slide: bool,
	count: int
) -> void:
	for _tick in count:
		first.set_intent(first_direction, false, first_slide)
		second.set_intent(second_direction, false, second_slide)
		await physics_frame


func _wait_until_landing_time(
	character: ShCharacter3D,
	landing_height: float,
	maximum_time: float
) -> float:
	var remaining := _estimated_landing_time(character, landing_height)
	for _tick in 120:
		if character.snapshot().grounded or remaining <= maximum_time:
			return remaining
		character.set_intent(Vector3.ZERO, false, false)
		await physics_frame
		remaining = _estimated_landing_time(character, landing_height)
	return remaining


func _estimated_landing_time(character: ShCharacter3D, landing_height: float) -> float:
	var state := character.snapshot()
	var height := maxf(0.0, character.global_position.y - landing_height)
	var gravity := maxf(0.001, character.gravity)
	var discriminant := state.vertical_speed * state.vertical_speed + 2.0 * gravity * height
	return maxf(0.0, (state.vertical_speed + sqrt(discriminant)) / gravity)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame


func _add_character(parent: Node3D, pose: Vector3) -> ShCharacter3D:
	var character := CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.position = pose
	parent.add_child(character)
	return character


func _capsule(character: ShCharacter3D) -> CapsuleShape3D:
	return (character.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D


func _add_floor(parent: Node3D) -> void:
	_add_static_box(parent, Vector3(0.0, -0.5, 0.0), Vector3(200.0, 1.0, 200.0))


func _add_ceiling(parent: Node3D, position: Vector3) -> StaticBody3D:
	return _add_static_box(parent, position, Vector3(6.0, 0.2, 6.0))


func _add_static_box(parent: Node3D, position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body
