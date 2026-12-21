extends "res://tests/sandboxed_test.gd"
## Minimal ground sensing on a moving slope, using a synthetic foot rig.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var actor := CharacterBody3D.new()
	world.add_child(actor)
	var skeleton := Skeleton3D.new()
	world.add_child(skeleton)
	var foot := skeleton.add_bone("foot")
	skeleton.set_bone_rest(foot, Transform3D(Basis.IDENTITY, Vector3(0, 0.01, 0)))
	skeleton.reset_bone_poses()
	var rig := ShPoseRigProfile.new()
	rig.left_leg_bones = [&"upper", &"lower", &"foot"]

	var support := AnimatableBody3D.new()
	support.sync_to_physics = false
	var slope := Basis(Vector3.RIGHT, deg_to_rad(20.0))
	support.transform = Transform3D(slope, -slope.y * 0.1)
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4, 0.2, 4)
	collision.shape = box
	support.add_child(collision)
	world.add_child(support)
	await physics_frame
	await physics_frame

	var receiver := ShPoseReceiver.new()
	var sensor := ShGroundFootSensor.new()
	sensor.mode = ShGroundFootSensor.Mode.FULL
	var state := ShCharacterSnapshot.new(true, 1.8, 0.0, Vector3.FORWARD)
	sensor.update(actor, skeleton, rig, receiver, state, 0.02)
	# A second physics sample establishes the sole's speed on the support.
	await physics_frame
	sensor.update(actor, skeleton, rig, receiver, state, 0.02)
	var target := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT)
	var aligned := target != null and target.resolve_world_transform(false).basis.y.dot(slope.y) > 0.9999
	var token := target.token if target != null else 0
	var local := target.local_transform if target != null else Transform3D.IDENTITY

	# A planted foot follows the support while the sampled foot shifts.
	support.position.x += 0.2
	skeleton.position.x += 0.02
	await physics_frame
	await physics_frame
	sensor.update(actor, skeleton, rig, receiver, state, 0.06)
	var held := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT)
	var follows := held != null and held.token == token and held.local_transform.is_equal_approx(local)
	sensor.update(actor, skeleton, rig, receiver, state, 0.5)
	var released := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT) == null
	print("EXAMPLE: ground_aligned=%s follows=%s released=%s" % [aligned, follows, released])
	sensor.clear(receiver)
	receiver.clear_all()
	world.free()
	quit(0 if aligned and follows and released else 1)
