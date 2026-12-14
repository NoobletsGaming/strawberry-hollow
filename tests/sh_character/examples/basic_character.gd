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
	quit(0 if walked and strafed else 1)


func _add_floor(parent: Node3D) -> void:
	var floor := StaticBody3D.new()
	floor.position.y = -0.5
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(30.0, 1.0, 30.0)
	collision.shape = shape
	floor.add_child(collision)
	parent.add_child(floor)
