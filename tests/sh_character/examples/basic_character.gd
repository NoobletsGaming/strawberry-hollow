extends SceneTree

const CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")

class LegacyActing:
	extends ShPoseActingAdapter

	func compute_pelvis_offset_y(_skeleton: Skeleton3D) -> float:
		return 0.01


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	# Existing Y-only adapters retain their behavior through the vector hook.
	var acting := LegacyActing.new()
	var offset := acting.compute_pelvis_offset(null, Vector3(0.02, 0.0, 0.0))
	var acting_ok := offset.is_equal_approx(Vector3(0.02, 0.01, 0.0))
	_add_floor(world)
	var character := CHARACTER_SCENE.instantiate() as ShCharacter3D
	world.add_child(character)
	for _tick in 90:
		character.set_intent(Vector3.FORWARD * character.walk_input_magnitude, false)
		await physics_frame
	var state := character.snapshot()
	print("EXAMPLE: grounded=%s speed=%.2f" % [state.grounded, state.speed])
	var walked := state.grounded and absf(state.speed - 1.8) < 0.15
	for _tick in 45:
		character.set_intent(Vector3.RIGHT * character.walk_input_magnitude, false, false, Vector3.FORWARD)
		await physics_frame
	var strafe := character.snapshot()
	print("EXAMPLE: strafe=%.2f facing_forward=%s" % [strafe.local_velocity.x, strafe.facing.is_equal_approx(Vector3.FORWARD)])
	var strafed := absf(strafe.local_velocity.x - 1.8) < 0.15 and strafe.facing.dot(Vector3.FORWARD) > 0.99

	# Grounded speed caps and drift can be supplied by an environmental adapter.
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(8.0, 0.0, 0.0)))
	var cap_set := character.set_external_speed_cap(1.6)
	for _tick in 30:
		character.set_intent(Vector3.FORWARD, false)
		await physics_frame
	var capped := character.snapshot()
	var cap_ok := cap_set and capped.grounded and absf(capped.speed - 1.6) < 0.1
	character.clear_external_speed_cap()
	for _tick in 30:
		character.set_intent(Vector3.FORWARD, false)
		await physics_frame
	cap_ok = cap_ok and character.get_external_speed_cap() == INF \
		and absf(character.snapshot().speed - character.jog_speed) < 0.1

	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(8.0, 0.0, 0.0)))
	var drift_set := character.set_external_drift_velocity(Vector3(1.5, 4.0, 0.0))
	var drift_start := character.global_position
	for _tick in 30:
		character.set_intent(Vector3.ZERO, false)
		await physics_frame
	var drift := character.global_position.x - drift_start.x
	character.clear_external_drift_velocity()
	for _tick in 30:
		await physics_frame
	var drift_ok := drift_set and drift > 0.35 and character.get_external_drift_velocity().is_zero_approx() \
		and character.snapshot().speed < 0.05
	print("EXAMPLE: cap_ok=%s drift_ok=%s drift=%.3f" % [cap_ok, drift_ok, drift])

	# External velocity steps use the motor's collision resolution.
	var wall := StaticBody3D.new()
	wall.position = Vector3(8.0, 1.0, -2.0)
	var wall_col := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(3.0, 2.0, 0.2)
	wall_col.shape = wall_box
	wall.add_child(wall_col)
	world.add_child(wall)
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(8.0, 0.0, 0.0)))
	var external_started := character.begin_external_control(true)
	var steps_accepted := true
	for _tick in 45:
		steps_accepted = character.step_external_velocity(Vector3.FORWARD * 4.0, Vector3.FORWARD, true) and steps_accepted
		await physics_frame
	var before := character.global_position
	await physics_frame
	var blocked := character.snapshot()
	var measured_speed := Vector2(character.global_position.x - before.x,
		character.global_position.z - before.z).length() * Engine.physics_ticks_per_second
	var collision_ok := external_started and steps_accepted and character.is_on_wall() and blocked.speed < 0.15 \
		and absf(blocked.speed - measured_speed) < 0.05 and blocked.local_velocity.length() < 0.15
	var external_ended := character.end_external_control()
	collision_ok = collision_ok and external_ended
	print("EXAMPLE: collision_ok=%s speed=%.2f measured=%.2f" % [collision_ok, blocked.speed, measured_speed])

	# Exercise optional pose receiver with a rotating support outside Strawberry Hollow.
	var receiver := ShPoseReceiver.new()
	var grip := Node3D.new()
	world.add_child(grip)
	grip.global_position = Vector3(1.0, 1.0, 0.0)
	var local_pose := Transform3D(Basis.IDENTITY, Vector3(0.25, 0.0, 0.0))
	var token := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, grip, local_pose), 1)
	grip.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.0, 1.0, 0.0))
	receiver.validate_and_advance(0.10, 2, 0.06, 0.10, false)
	var expected := (grip.global_transform * local_pose).origin
	var pose_ok := token > 0 and receiver.slot_world_transform(ShSupportTarget.SLOT_LEFT_HAND).origin.distance_to(expected) < 0.001
	var released := receiver.release(ShSupportTarget.SLOT_LEFT_HAND, token)
	print("EXAMPLE: pose_ok=%s released=%s" % [pose_ok, released])

	# Exercise optional adaptive traversal probe outside Strawberry Hollow.
	var bar := StaticBody3D.new()
	bar.position = Vector3(0.0, 0.30, -2.0)
	var bar_col := CollisionShape3D.new()
	var bar_box := BoxShape3D.new()
	bar_box.size = Vector3(2.4, 0.60, 0.40)
	bar_col.shape = bar_box
	bar.add_child(bar_col)
	world.add_child(bar)
	var traversal := ShTraversalController.new()
	character.add_child(traversal)
	traversal.character_path = traversal.get_path_to(character)
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -1.25)))
	await physics_frame
	await physics_frame
	var offer := traversal.probe_vault_or_mantle(Vector3.FORWARD)
	var traversal_ok := offer.is_valid() and offer.is_vault() and traversal.try_vault_or_mantle(Vector3.FORWARD)
	traversal.cancel_traversal(&"example_done")
	print("EXAMPLE: traversal_ok=%s" % traversal_ok)
	quit(0 if walked and strafed and cap_ok and drift_ok and collision_ok and pose_ok and released and traversal_ok and acting_ok else 1)


func _add_floor(parent: Node3D) -> void:
	var floor := StaticBody3D.new()
	floor.position.y = -0.5
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(30.0, 1.0, 30.0)
	collision.shape = shape
	floor.add_child(collision)
	parent.add_child(floor)
