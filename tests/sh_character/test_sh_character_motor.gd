extends "res://tests/sandboxed_test.gd"

const CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")

var _checks: int = 0
var _failures: int = 0
var _nested_callbacks: int = 0
var _reset_signal_count: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_add_floor(world)
	_add_wall(world, Vector3(8.0, 1.0, -1.5))
	_add_slope(world, Vector3(15.0, 1.5, 0.0))
	_add_ledge(world, Vector3(-20.0, 2.0, 0.0))

	var walker := _add_character(world, Vector3.ZERO)
	var partner := _add_character(world, Vector3(5.0, 0.0, 0.0))
	var slope_walker := _add_character(world, Vector3(15.0, 1.5 + 0.25 * cos(deg_to_rad(15.0)), 0.0))
	await _ticks(4)
	_check(walker.snapshot().grounded, "Character resolves grounded contact after the first physics ticks")
	_check(partner.snapshot().grounded, "Second character resolves grounded contact independently")
	_check(slope_walker.snapshot().grounded, "Character resolves contact on a gentle slope")
	var walker_capsule := (walker.get_node("CollisionShape3D") as CollisionShape3D).shape
	var partner_capsule := (partner.get_node("CollisionShape3D") as CollisionShape3D).shape
	_check(walker_capsule != partner_capsule, "Each motor instance owns its own capsule resource")
	_check(walker.snapshot().facing.is_equal_approx(Vector3.FORWARD), "Default facing is local -Z in world space")
	var slope_start_y := slope_walker.global_position.y
	for _tick in 30:
		slope_walker.set_intent(Vector3.FORWARD * slope_walker.walk_input_magnitude, false)
		await physics_frame
	_check(slope_walker.snapshot().grounded and slope_walker.global_position.y > slope_start_y + 0.1,
		"Walking forward follows and climbs the gentle slope")

	for _tick in 45:
		walker.set_intent(Vector3.FORWARD * walker.walk_input_magnitude, false)
		await physics_frame
	var walk_snapshot := walker.snapshot()
	_check(walk_snapshot.grounded, "Walk remains grounded")
	_check(absf(walk_snapshot.speed - 1.8) < 0.25, "Analog walk input resolves near 1.8 m/s")
	_check(walk_snapshot.speed < walker.jog_speed, "Walk speed stays below jog speed")
	_check(partner.snapshot().speed < 0.01, "An idle second body remains stopped")
	_check(partner.global_position.distance_to(Vector3(5.0, 0.0, 0.0)) < 0.01,
		"One character's intent does not move the other")

	walker.reset_to(Transform3D(Basis.IDENTITY, walker.global_position))
	await _ticks(3)
	for _tick in 30:
		walker.set_intent(Vector3.RIGHT * 0.1, false)
		await physics_frame
	var slow_snapshot := walker.snapshot()
	_check(slow_snapshot.speed < 0.6, "Small analog input remains below walk speed")
	_check(slow_snapshot.facing.dot(Vector3.RIGHT) > 0.9,
		"Body faces slow analog travel below 1 m/s")

	for _tick in 50:
		walker.set_intent(Vector3(1.0, 0.0, -1.0), false)
		await physics_frame
	var jog_snapshot := walker.snapshot()
	var expected_diagonal := Vector3(1.0, 0.0, -1.0).normalized()
	_check(absf(jog_snapshot.speed - walker.jog_speed) < 0.3,
		"Diagonal jog input is clamped to the configured jog speed")
	_check(jog_snapshot.facing.dot(expected_diagonal) > 0.96,
		"Body facing follows resolved diagonal travel")
	var reverse_direction := -expected_diagonal
	walker.set_intent(reverse_direction, false)
	await _ticks(6)
	_check(walker.velocity.dot(reverse_direction) > 0.0,
		"A full reversal crosses zero within 100 ms")
	_check(walker.snapshot().facing.dot(expected_diagonal) < 0.3,
		"Facing starts pivoting while the old momentum brakes")
	await _ticks(12)
	var reverse_snapshot := walker.snapshot()
	_check(absf(reverse_snapshot.speed - walker.jog_speed) < 0.3,
		"Reversal decelerates and accelerates to the same jog speed")
	_check(reverse_snapshot.facing.dot(reverse_direction) > 0.95,
		"Facing follows travel after a full direction reversal")

	var perpendicular := reverse_direction.cross(Vector3.UP)
	walker.set_intent(perpendicular, false)
	await _ticks(8)
	_check(walker.velocity.dot(perpendicular) > 4.0 and walker.snapshot().facing.dot(perpendicular) > 0.99,
		"A right-angle turn redirects most speed and finishes facing in eight ticks")
	await _ticks(6)
	var release_position := walker.global_position
	walker.set_intent(Vector3.ZERO, false)
	await _ticks(9)
	_check(walker.global_position.distance_to(release_position) < 0.34,
		"Releasing a jog stops within a capsule radius")
	_check(walker.snapshot().speed < 0.1, "Ground braking stops the character")
	walker.set_intent(Vector3.FORWARD, false)
	await _ticks(6)
	_check(absf(walker.snapshot().speed - 2.4) < 0.05, "Restart keeps straight-line acceleration")
	await _ticks(6)
	_check(absf(walker.snapshot().speed - walker.jog_speed) < 0.05, "Restart reaches jog in twelve ticks")
	walker.set_intent(Vector3.ZERO, false)
	await _ticks(9)
	_check(partner.snapshot().grounded, "Partner retains an independent grounded state")

	await _check_independent_facing(walker)

	var blocker := _add_character(world, Vector3(8.0, 0.0, 0.0))
	await _ticks(4)
	for _tick in 85:
		blocker.set_intent(Vector3.FORWARD, false)
		await physics_frame
	_check(blocker.global_position.z > -1.5, "The capsule stops at a solid wall")
	_check(blocker.snapshot().speed < 0.15, "Resolved speed becomes zero when blocked")

	for jumping in [false, true]:
		for lateral in [0.0, 0.05, 1.0]:
			blocker.reset_to(Transform3D(Basis.IDENTITY, Vector3(8.0, 0.0, -1.04)))
			await _ticks(3)
			var approach := Vector3(lateral, 0.0, -1.0).normalized()
			blocker.set_intent(approach, jumping)
			await _ticks(12)
			_check(blocker.is_on_wall() and blocker.snapshot().grounded != jumping,
				"Wall contact during approach %s, jump %s" % [approach, jumping])
			var heading := Vector3.RIGHT if lateral == 1.0 else approach
			_check(blocker.snapshot().facing.dot(heading) > 0.99,
				"Wall heading for approach %s, jump %s" % [approach, jumping])
			blocker.set_intent(Vector3.LEFT, false)
			await _ticks(14)
			_check(blocker.snapshot().facing.dot(Vector3.LEFT) > 0.99,
				"Explicit parallel steering takes effect beside the wall")
			blocker.set_intent(Vector3.BACK, false)
			await _ticks(8)
			_check(blocker.snapshot().facing.dot(Vector3.BACK) > 0.99,
				"Steering away turns the body off the wall")
	await _check_independent_wall_heading(blocker)
	blocker.queue_free()

	var slider := _add_character(world, Vector3(25.0, 0.0, 0.0))
	await _ticks(4)
	for _tick in 50:
		slider.set_intent(Vector3.RIGHT, false)
		await physics_frame
	var standing_y := slider.global_position.y
	var ceiling := _add_ceiling(world, slider.global_position + Vector3.UP * 1.1)
	slider.set_intent(Vector3.ZERO, false, true)
	await physics_frame
	var slide_shape := (slider.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	_check(slider.snapshot().sliding and not slider.snapshot().rolling,
		"A moving grounded slide press starts the bounded slide action")
	_check(slider.snapshot().speed > 6.0, "Jog slide launches at the configured minimum speed")
	_check(absf(slide_shape.height - slider.slide_capsule_height) < 0.001,
		"Slide switches to the low capsule")
	_check(absf(slider.global_position.y - standing_y) < 0.03
		and absf((slider.get_node("CollisionShape3D") as CollisionShape3D).position.y - slide_shape.height * 0.5) < 0.001,
		"Changing capsule height preserves the foot origin")
	slider.set_intent(Vector3.ZERO, false, false)
	await physics_frame
	_check(not slider.snapshot().sliding, "Releasing the slide action ends it early")
	_check(slide_shape.height < slider._standing_capsule_height,
		"The motor stays low when overhead clearance is blocked")
	ceiling.queue_free()
	await _ticks(2)
	_check(absf(slide_shape.height - slider._standing_capsule_height) < 0.001,
		"The motor restores standing height after clearance opens")
	slider.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 10.0)))
	await _ticks(4)
	for _tick in 50:
		slider.set_intent(Vector3.FORWARD, false)
		await physics_frame
	for _tick in 65:
		slider.set_intent(Vector3.FORWARD, false, true)
		await physics_frame
	_check(not slider.snapshot().sliding and slider.snapshot().grounded,
		"The slide ends at its duration limit while the shared action remains held")
	slider.set_intent(Vector3.ZERO, false, false)
	await physics_frame

	var roll_faller := _add_character(world, Vector3(-25.0, 3.0, 0.0))
	await _ticks(1)
	var approach_ticks := 0
	while roll_faller.global_position.y > 0.75 and approach_ticks < 60:
		roll_faller.set_intent(Vector3.FORWARD * 0.25, false)
		await physics_frame
		approach_ticks += 1
	_check(not roll_faller.snapshot().grounded and roll_faller.snapshot().vertical_speed < 0.0,
		"Roll fixture approaches the floor while falling")
	roll_faller.set_intent(Vector3.ZERO, false, true)
	await physics_frame
	var buffered_roll_started := false
	for _tick in 20:
		if roll_faller.snapshot().rolling:
			buffered_roll_started = true
			break
		roll_faller.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(buffered_roll_started and roll_faller.snapshot().grounded,
		"A recent airborne slide press starts a landing roll")
	_check(not roll_faller.snapshot().sliding, "The landing action is a roll rather than a slide")
	var roll_shape := (roll_faller.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D
	_check(absf(roll_shape.height - roll_faller.slide_capsule_height) < 0.001,
		"Landing roll uses the low capsule")
	roll_faller.reset_to(Transform3D(Basis.IDENTITY, Vector3(-25.0, 0.0, 0.0)))
	_check(not roll_faller.snapshot().rolling and not roll_faller.snapshot().sliding
		and roll_faller.snapshot().was_reset, "Reset clears the active roll and marks the pose reset")
	await _ticks(4)
	for _tick in 20:
		roll_faller.set_intent(Vector3.RIGHT * 0.25, false)
		await physics_frame
	_check(roll_faller.snapshot().grounded and not roll_faller.snapshot().rolling
		and roll_faller.snapshot().speed > 0.7, "Fresh movement works after reset cancels a landing roll")

	var jump_roller := _add_character(world, Vector3(-26.0, 0.0, 0.0))
	await _ticks(4)
	jump_roller.set_intent(Vector3.ZERO, true)
	await physics_frame
	var pressed_after_apex := false
	for _tick in 60:
		var state := jump_roller.snapshot()
		if state.vertical_speed < 0.0:
			var height := maxf(0.0, jump_roller.global_position.y)
			var discriminant := state.vertical_speed * state.vertical_speed \
				+ 2.0 * jump_roller.gravity * height
			var time_to_landing := (state.vertical_speed + sqrt(discriminant)) / jump_roller.gravity
			if time_to_landing >= 0.2 and time_to_landing <= 0.26:
				pressed_after_apex = true
				jump_roller.set_intent(Vector3.ZERO, false, true)
				await physics_frame
				break
		jump_roller.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(pressed_after_apex, "Air roll press is accepted shortly after the jump apex")
	var apex_roll_started := false
	for _tick in 30:
		if jump_roller.snapshot().rolling:
			apex_roll_started = true
			break
		jump_roller.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(apex_roll_started, "A post-apex press rolls on a sufficiently fast landing")

	var stepper := _add_character(world, Vector3(-28.0, 0.35, 0.0))
	await _ticks(1)
	stepper.set_intent(Vector3.ZERO, false, true)
	await physics_frame
	for _tick in 12:
		stepper.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(stepper.snapshot().grounded and not stepper.snapshot().rolling,
		"A spawn-height drop does not trigger a buffered landing roll")

	var jump_count := 0
	var was_rising := false
	var highest_y := walker.global_position.y
	var landed_into_movement := false
	for _tick in 100:
		walker.set_intent(Vector3.FORWARD * walker.walk_input_magnitude, true)
		await physics_frame
		var state := walker.snapshot()
		if state.vertical_speed > 0.2 and not was_rising:
			jump_count += 1
		was_rising = state.vertical_speed > 0.2
		highest_y = maxf(highest_y, walker.global_position.y)
		if jump_count > 0 and state.grounded and state.speed > 1.0:
			landed_into_movement = true
	_check(jump_count == 1, "A held jump produces exactly one rising phase")
	_check(highest_y > 0.7, "Accepted jump leaves the floor")
	_check(walker.snapshot().grounded, "The character lands after the held jump")
	_check(walker.snapshot().vertical_speed <= 0.01, "Landing resolves vertical velocity")
	_check(landed_into_movement, "Held movement continues cleanly through landing")

	var ledge_walker := _add_character(world, Vector3(-20.0, 2.25, 0.0))
	await _ticks(4)
	var saw_ledge_fall := false
	var landed_below_ledge := false
	for _tick in 90:
		ledge_walker.set_intent(Vector3.FORWARD, false)
		await physics_frame
		var state := ledge_walker.snapshot()
		if not state.grounded:
			saw_ledge_fall = true
		elif saw_ledge_fall:
			landed_below_ledge = true
			break
	_check(saw_ledge_fall, "Walking off the ledge enters airborne motion")
	_check(landed_below_ledge and ledge_walker.global_position.y < 0.1,
		"The ledge fall lands on the lower floor")
	_check(ledge_walker.snapshot().speed > 1.0, "Travel continues through the ledge landing")

	var faller := _add_character(world, Vector3(-8.0, 5.0, 0.0))
	await _ticks(20)
	_check(not faller.snapshot().grounded and faller.snapshot().vertical_speed < 0.0,
		"A high spawn is falling before it reaches the floor")
	_check(faller.snapshot().vertical_speed <= -faller.roll_min_fall_speed,
		"Mid-fall reset fixture has enough speed to arm a roll")
	faller.motion_updated.connect(_on_reset_motion, CONNECT_ONE_SHOT)
	faller.set_intent(Vector3.FORWARD, true, true)
	faller.reset_to(Transform3D(Basis.IDENTITY, Vector3(-8.0, 0.0, 0.0)))
	var reset_snapshot := faller.snapshot()
	_check(not reset_snapshot.grounded, "Mid-fall reset remains airborne until support resolves")
	_check(reset_snapshot.was_reset, "Reset snapshot marks the discontinuous pose change")
	_check(reset_snapshot.speed == 0.0 and reset_snapshot.vertical_speed == 0.0,
		"Reset clears resolved planar speed, velocity and queued jump")
	_check(_reset_signal_count == 1, "Reset emits one motion snapshot")
	await _ticks(4)
	_check(faller.snapshot().grounded, "The reset pose resolves support on the next physics ticks")
	_check(not faller.snapshot().was_reset, "The reset marker clears after physics resolution")
	_check(not faller.snapshot().rolling, "Reset clears the airborne roll buffer")
	_check(faller.global_position.distance_to(Vector3(-8.0, 0.0, 0.0)) < 0.01,
		"Reset clears queued directional intent")
	for _tick in 20:
		faller.set_intent(Vector3.FORWARD, false)
		await physics_frame
	_check(faller.snapshot().speed > 1.0, "New movement input works after a mid-fall reset")

	var nested_probe := _add_character(world, Vector3(-12.0, 0.0, 0.0))
	await _ticks(3)
	nested_probe.motion_updated.connect(_on_nested_motion.bind(nested_probe), CONNECT_ONE_SHOT)
	var nested_pose := Transform3D(Basis.IDENTITY, Vector3(-11.5, 0.0, 0.0))
	nested_probe.reset_to(nested_pose)
	_check(_nested_callbacks == 1, "Reset snapshot reaches a late connected observer")
	_check(absf(nested_probe.global_position.x - nested_pose.origin.x) < 0.01,
		"Nested reset from a reset signal is rejected")
	await _ticks(2)
	_check(absf(nested_probe.global_position.z) < 0.01,
		"Nested intent from a reset signal is rejected")
	_check(nested_probe.snapshot().grounded, "Late snapshot observation sees the resolved state")

	print("=== SH_CHARACTER MOTOR: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check_independent_wall_heading(blocker: ShCharacter3D) -> void:
	var start := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(8.0, 0.0, -0.95))
	blocker.reset_to(start)
	await _ticks(3)
	var approach := Vector3(0.05, 0.0, -1.0).normalized()
	blocker.set_intent(approach, true, false, Vector3.RIGHT)
	await _ticks(3)
	_check(not blocker.is_on_wall() and blocker.snapshot().facing.dot(Vector3.RIGHT) > 0.99,
		"Airborne strafe retains independent facing before the wall")
	for _tick in 18:
		if blocker.is_on_wall():
			break
		await physics_frame
	_check(blocker.is_on_wall() and not blocker.snapshot().grounded,
		"The independent heading fixture first meets the wall in midair")
	await _ticks(3)
	var frontal := blocker.snapshot()
	_check(frontal.facing.dot(approach) > 0.99,
		"A near-frontal wall jump aligns within four contact ticks even when starting sideways")
	_check(frontal.local_travel.length() <= 0.01,
		"A wall-blocked snapshot reports only resolved residual travel")

	blocker.reset_to(start)
	await _ticks(3)
	blocker.set_intent(Vector3(1.0, 0.0, -1.0), false, false, Vector3.BACK)
	await _ticks(16)
	_check(blocker.is_on_wall() and blocker.global_position.x > start.origin.x + 0.35,
		"A glancing approach continues sideways along the wall")
	_check(blocker.snapshot().facing.dot(Vector3.BACK) > 0.99,
		"A glancing approach retains independent facing beside the wall")


func _check_independent_facing(walker: ShCharacter3D) -> void:
	walker.reset_to(Transform3D(Basis.IDENTITY, Vector3(-5.0, 0.0, 0.0)))
	await _ticks(4)
	walker.set_intent(Vector3.RIGHT, false, false, Vector3.FORWARD)
	await _ticks(20)
	var strafe := walker.snapshot()
	_check(strafe.facing.dot(Vector3.FORWARD) > 0.99 and strafe.local_velocity.x > 4.7,
		"Explicit facing allows full-speed strafe")
	_check(absf(strafe.local_travel.x * 60.0 - strafe.speed) < 0.01 and absf(strafe.local_travel.y) < 0.001,
		"Resolved snapshot travel is measured per physics tick in the facing frame")
	walker.set_intent(Vector3.BACK, false, false, Vector3.FORWARD)
	await _ticks(20)
	var backwards := walker.snapshot()
	_check(backwards.local_intent.y < -0.99 and backwards.local_velocity.y < -4.7,
		"Explicit facing yields signed rearward travel after the turn from a strafe")
	walker.set_intent(Vector3.ZERO, false, false, Vector3.BACK)
	await _ticks(6)
	var turning := walker.snapshot()
	_check(turning.yaw_delta > 0.0 and turning.facing.x < 0.0,
		"A 180-degree pivot chooses a stable initial turn side")
	await _ticks(10)
	_check(walker.snapshot().facing.dot(Vector3.BACK) > 0.99, "The pivot reaches the new heading")
	walker.set_intent(Vector3.FORWARD, true, true, Vector3.RIGHT)
	walker.clear_intent()
	await _ticks(3)
	var cleared := walker.snapshot()
	_check(cleared.grounded and not cleared.sliding and cleared.local_intent.is_zero_approx()
		and cleared.yaw_delta == 0.0 and cleared.facing.dot(Vector3.BACK) > 0.99,
		"Clearing intent drops queued actions and the independent facing request")
	walker.reset_to(Transform3D(Basis.IDENTITY, Vector3(-5.0, 0.0, 0.0)))
	var reset := walker.snapshot()
	_check(reset.local_travel.is_zero_approx() and reset.local_velocity.is_zero_approx()
		and reset.local_intent.is_zero_approx() and reset.yaw_delta == 0.0,
		"Reset clears all angle, intent and travel facts")
	_check(strafe.local_velocity.x > 4.7, "Later writes leave an earlier snapshot detached")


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


func _add_floor(parent: Node3D) -> void:
	var floor := StaticBody3D.new()
	floor.position.y = -0.5
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(60.0, 1.0, 60.0)
	collision.shape = shape
	floor.add_child(collision)
	parent.add_child(floor)


func _add_wall(parent: Node3D, position: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.position = position
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 2.0, 0.2)
	collision.shape = shape
	wall.add_child(collision)
	parent.add_child(wall)


func _add_slope(parent: Node3D, position: Vector3) -> void:
	var slope := StaticBody3D.new()
	slope.position = position
	slope.rotation.x = deg_to_rad(15.0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(8.0, 0.5, 8.0)
	collision.shape = shape
	slope.add_child(collision)
	parent.add_child(slope)


func _add_ledge(parent: Node3D, position: Vector3) -> void:
	var ledge := StaticBody3D.new()
	ledge.position = position
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0, 0.5, 4.0)
	collision.shape = shape
	ledge.add_child(collision)
	parent.add_child(ledge)


func _add_ceiling(parent: Node3D, position: Vector3) -> StaticBody3D:
	var ceiling := StaticBody3D.new()
	ceiling.position = position
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6.0, 0.2, 6.0)
	collision.shape = shape
	ceiling.add_child(collision)
	parent.add_child(ceiling)
	return ceiling


func _on_nested_motion(_state: ShCharacterSnapshot, character: ShCharacter3D) -> void:
	_nested_callbacks += 1
	character.set_intent(Vector3.FORWARD, false)
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(50.0, 0.0, 0.0)))


func _on_reset_motion(_state: ShCharacterSnapshot) -> void:
	_reset_signal_count += 1
