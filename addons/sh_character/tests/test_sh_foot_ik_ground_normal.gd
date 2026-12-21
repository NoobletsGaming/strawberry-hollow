extends "res://tests/sandboxed_test.gd"
## Check the final solved sole frame using the same support normal as ground targets.

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var skeleton := Skeleton3D.new()
	root.add_child(skeleton)
	var upper := skeleton.add_bone("upper")
	var lower := skeleton.add_bone("lower")
	var foot := skeleton.add_bone("foot")
	skeleton.set_bone_parent(lower, upper)
	skeleton.set_bone_parent(foot, lower)
	skeleton.set_bone_rest(upper, Transform3D(Basis.IDENTITY, Vector3(0, 0.9, 0)))
	skeleton.set_bone_rest(lower, Transform3D(Basis.IDENTITY, Vector3(0, -0.45, 0)))
	skeleton.set_bone_rest(foot, Transform3D(Basis.IDENTITY, Vector3(0, -0.45, 0)))
	var rig := ShPoseRigProfile.new()
	rig.left_leg_bones = [&"upper", &"lower", &"foot"]
	rig.left_sole_offset = Transform3D(Basis.IDENTITY, Vector3(0, -0.03, 0))
	var support := Node3D.new()
	root.add_child(support)
	var receiver := ShPoseReceiver.new()
	for degrees in [-20.0, 20.0]:
		skeleton.reset_bone_poses()
		var contact := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(degrees)), Vector3(0, -0.03, 0))
		var token := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_FOOT, support, contact))
		receiver.validate_and_advance(0.1, Engine.get_physics_frames(), 0.06, 0.1, false)
		ShFootIKSolver.solve_feet(skeleton, rig, receiver, skeleton.global_transform.affine_inverse())
		var sole := skeleton.global_transform * skeleton.get_bone_global_pose(foot) * rig.left_sole_offset
		_check(token > 0 and sole.basis.y.normalized().dot(contact.basis.y) > 0.9999,
			"solved sole normal matches %.0f degree contact" % degrees)
		_check(sole.origin.distance_to(contact.origin) < 0.03,
			"solved sole reaches %.0f degree contact" % degrees)
		receiver.clear_all()
	support.free()
	skeleton.free()
	print("=== SH FOOT IK GROUND NORMAL: %s ===" % ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL ", message)
