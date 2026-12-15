extends SceneTree

const CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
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
	quit(0 if walked and strafed and pose_ok and released else 1)


func _add_floor(parent: Node3D) -> void:
	var floor := StaticBody3D.new()
	floor.position.y = -0.5
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(30.0, 1.0, 30.0)
	collision.shape = shape
	floor.add_child(collision)
	parent.add_child(floor)
