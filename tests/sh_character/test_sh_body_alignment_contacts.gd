extends "res://tests/sandboxed_test.gd"
## Body response for reachable, uneven, opposing, missing and releasing contacts.

const LEFT := ShSupportTarget.SLOT_LEFT_FOOT
const RIGHT := ShSupportTarget.SLOT_RIGHT_FOOT

var _skeleton: Skeleton3D
var _rig := ShPoseRigProfile.new()
var _receiver := ShPoseReceiver.new()
var _support: Node3D
var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_skeleton = Skeleton3D.new()
	root.add_child(_skeleton)
	_add_chain(["lh", "lk", "lf"], Vector3(-0.12, 0.85, 0), Vector3(0, -0.4, 0.2), Vector3(0, -0.4, -0.2))
	_add_chain(["rh", "rk", "rf"], Vector3(0.12, 0.85, 0), Vector3(0, -0.4, 0.2), Vector3(0, -0.4, -0.2))
	_add_chain(["la", "le", "lp"], Vector3(-0.2, 1.4, 0), Vector3(-0.25, 0, 0), Vector3(-0.25, 0, 0))
	_add_chain(["ra", "re", "rp"], Vector3(0.2, 1.4, 0), Vector3(0.25, 0, 0), Vector3(0.25, 0, 0))
	_skeleton.reset_bone_poses()
	_rig.left_leg_bones = [&"lh", &"lk", &"lf"]
	_rig.right_leg_bones = [&"rh", &"rk", &"rf"]
	_rig.left_arm_bones = [&"la", &"le", &"lp"]
	_rig.right_arm_bones = [&"ra", &"re", &"rp"]
	_support = Node3D.new()
	root.add_child(_support)
	_test_reachable_and_free()
	_test_opposing_and_unreachable()
	_test_soft_release()
	_test_recovery_and_knee()
	_test_cached_ground_replacement()
	_test_ground_recovery_response()
	_test_ground_authority()
	_receiver.clear_all()
	_support.free()
	_skeleton.free()
	print("=== SH BODY ALIGNMENT CONTACTS: %s ===" % ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)


func _add_chain(names: Array, origin: Vector3, middle: Vector3, end: Vector3) -> void:
	var a := _skeleton.add_bone(names[0])
	var b := _skeleton.add_bone(names[1])
	var c := _skeleton.add_bone(names[2])
	_skeleton.set_bone_parent(b, a)
	_skeleton.set_bone_parent(c, b)
	_skeleton.set_bone_rest(a, Transform3D(Basis.IDENTITY, origin))
	_skeleton.set_bone_rest(b, Transform3D(Basis.IDENTITY, middle))
	_skeleton.set_bone_rest(c, Transform3D(Basis.IDENTITY, end))


func _hold(slot: StringName, position: Vector3, intent: ShSupportTarget.Intent = ShSupportTarget.Intent.LOCKED) -> int:
	var target := ShSupportTarget.new(slot, _support, Transform3D(Basis.IDENTITY, position), intent, ShSupportTarget.Source.FIXTURE)
	var token := _receiver.acquire(target)
	_receiver.validate_and_advance(0.1, Engine.get_physics_frames(), 0.06, 0.1, false)
	return token


func _offset() -> Vector3:
	return ShBodyAlignmentSolver.compute_pelvis_offset(_skeleton, _rig, _receiver, Transform3D.IDENTITY)


func _test_reachable_and_free() -> void:
	# A bent leg can reach this raised sole without moving the pelvis.
	_hold(LEFT, Vector3(-0.12, 0.15, 0))
	var single := _offset()
	_check(absf(single.y) < 0.01, "reachable raised sole does not lift pelvis")
	# The unsupported leg's animated position cannot influence the correction.
	var right_foot := _skeleton.find_bone("rf")
	_skeleton.set_bone_pose_position(right_foot, Vector3(1, -0.8, 0))
	_check(_offset().distance_to(single) < 0.0001, "unsupported foot does not affect pelvis")
	_skeleton.reset_bone_poses()
	_receiver.clear_all()


func _test_opposing_and_unreachable() -> void:
	# Uneven supports at a crest, then mirrored far contacts.
	_hold(LEFT, Vector3(-0.12, -0.10, -0.10))
	_hold(RIGHT, Vector3(0.12, 0.12, 0.10))
	var uneven := _offset()
	_check(uneven.is_finite() and uneven.y >= -_rig.max_pelvis_drop and uneven.y <= _rig.max_pelvis_lift,
		"uneven support stays within vertical bounds")
	_receiver.clear_all()
	_hold(LEFT, Vector3(-0.12, 0.12, 0.10))
	_hold(RIGHT, Vector3(0.12, -0.10, -0.10))
	var mirrored := _offset()
	_check(absf(mirrored.y - uneven.y) < 0.0001 and absf(mirrored.x + uneven.x) < 0.0001
		and absf(mirrored.z - uneven.z) < 0.0001, "mirrored uneven contacts produce mirrored correction")
	_receiver.clear_all()
	_hold(LEFT, Vector3(-1.5, -0.5, 0))
	var single_far := _offset()
	_check(single_far.is_finite() and single_far.y >= -_rig.max_pelvis_drop - 0.0001
		and Vector2(single_far.x, single_far.z).length() <= _rig.max_pelvis_horizontal_shift + 0.0001,
		"single unreachable foot respects both limits")
	_receiver.clear_all()
	_hold(LEFT, Vector3(-1.5, -0.5, 0))
	_hold(RIGHT, Vector3(1.5, -0.5, 0))
	var opposing := _offset()
	_check(opposing.is_finite() and opposing.length() <= _rig.max_pelvis_drop + _rig.max_pelvis_horizontal_shift,
		"unreachable supports remain bounded")
	_check(Vector2(opposing.x, opposing.z).length() <= _rig.max_pelvis_horizontal_shift + 0.0001,
		"horizontal correction respects rig limit")
	_receiver.clear_all()
	_hold(RIGHT, Vector3(1.5, -0.5, 0))
	_hold(LEFT, Vector3(-1.5, -0.5, 0))
	_check(_offset().distance_to(opposing) < 0.0001, "contact acquisition order is immaterial")
	_check(absf(opposing.x) < 0.001, "opposing horizontal pulls cancel")
	_receiver.clear_all()


func _test_soft_release() -> void:
	for slot in [LEFT, ShSupportTarget.SLOT_LEFT_HAND]:
		var token := _hold(slot, Vector3(1.5, -0.5, 0) if slot == LEFT else Vector3(1.5, 2.5, 0),
			ShSupportTarget.Intent.SOFT_BRACE)
		_check(_offset().is_zero_approx(), "soft %s does not pull during hold" % slot)
		_receiver.release(slot, token)
		_receiver.validate_and_advance(0.025, Engine.get_physics_frames(), 0.06, 0.1, false)
		_check(_receiver.slot_weight(slot) > 0.0, "soft %s has a live release fade" % slot)
		_check(_offset().is_zero_approx(), "soft %s does not pull during release" % slot)
		_receiver.clear_all()
	# A new locked contact must use its own intent after a soft release.
	var soft := _hold(LEFT, Vector3(-1.0, -0.5, 0), ShSupportTarget.Intent.SOFT_BRACE)
	_receiver.release(LEFT, soft)
	_receiver.validate_and_advance(0.025, Engine.get_physics_frames(), 0.06, 0.1, false)
	_hold(LEFT, Vector3(-1.0, -0.5, 0))
	_check(_offset().length() > 0.01, "new locked target replaces soft release intent")
	_receiver.clear_all()


func _test_recovery_and_knee() -> void:
	_hold(LEFT, Vector3(-0.12, -0.10, -0.1))
	var offset := _offset()
	var hip := _skeleton.get_bone_global_pose(_skeleton.find_bone("lh"))
	var knee := _skeleton.get_bone_global_pose(_skeleton.find_bone("lk"))
	var foot := _skeleton.get_bone_global_pose(_skeleton.find_bone("lf"))
	hip.origin += offset
	knee.origin += offset
	foot.origin += offset
	var solution := ShTwoBoneIK.solve_chain(hip, knee, foot, _receiver.slot_world_transform(LEFT).origin, Vector3.FORWARD)
	var upper: Transform3D = solution.upper
	var lower: Transform3D = solution.lower
	var tip: Transform3D = solution.tip
	var bend := (lower.origin - upper.origin).angle_to(tip.origin - lower.origin)
	_check(bend > deg_to_rad(5.0) and bend < deg_to_rad(150.0), "reachable knee remains within a bent range")
	_receiver.release(LEFT, _receiver.slot_token(LEFT))
	_receiver.validate_and_advance(0.2, Engine.get_physics_frames(), 0.06, 0.1, false)
	_check(_offset().is_zero_approx(), "pelvis recovers after release")


func _test_cached_ground_replacement() -> void:
	var modifier := ShPoseModifier3D.new()
	modifier.rig_profile = _rig
	modifier.receiver = _receiver
	modifier.use_physics_interpolation = false
	var slot := LEFT
	var old := ShSupportTarget.new(slot, _support, Transform3D(Basis.IDENTITY, Vector3(-1.5, -0.5, 0)),
		ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.GROUND, -10)
	var token := _receiver.acquire(old)
	_receiver.validate_and_advance(0.1, 70, 0.06, 0.1, false)
	_check(modifier._solve_body_alignment(_skeleton).length() > 0.01, "ground pull is cached")
	_receiver.release(slot, token)
	var replacement := ShSupportTarget.new(slot, _support, Transform3D(Basis.IDENTITY, Vector3(1.5, -0.5, 0)),
		ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.GROUND, -10)
	var next_token := _receiver.acquire(replacement)
	_receiver.validate_and_advance(0.1, 71, 0.06, 0.1, false)
	_receiver.release(slot, next_token)
	_receiver.validate_and_advance(0.025, 72, 0.06, 0.1, false)
	_check(modifier._solve_body_alignment(_skeleton).is_zero_approx(),
		"unobserved replacement release cannot reuse the old ground pull")

	_receiver.clear_all()
	token = _receiver.acquire(old)
	_receiver.validate_and_advance(0.1, 73, 0.06, 0.1, false)
	_check(modifier._solve_body_alignment(_skeleton).length() > 0.01, "old receiver has a cached pull")
	var other := ShPoseReceiver.new()
	var other_token := other.acquire(replacement)
	other.validate_and_advance(0.1, 74, 0.06, 0.1, false)
	other.release(slot, other_token)
	other.validate_and_advance(0.025, 75, 0.06, 0.1, false)
	modifier.receiver = other
	_check(modifier._solve_body_alignment(_skeleton).is_zero_approx(), "receiver swap cannot reuse old ground pull")
	other.clear_all()
	_receiver.clear_all()
	modifier.free()


func _test_ground_recovery_response() -> void:
	var initial := Vector3(0.0, -0.0891, 0.0)
	var offset := initial
	var previous := offset
	for tick in range(60):
		offset = ShBodyAlignmentSolver.advance_pelvis_offset(offset, Vector3.ZERO, 1.0 / 60.0)
		_check(offset.length() <= previous.length() + 0.00001, "recovery moves toward neutral")
		_check(offset.distance_to(previous) <= 0.0201, "release cannot snap the pelvis")
		if tick == 0:
			_check(offset.length() > 0.06, "first release tick retains correction")
		previous = offset
	_check(offset.is_zero_approx(), "recovery settles without a persistent offset")
	var replacement := Vector3(0.0, 0.05, 0.0)
	var redirected := ShBodyAlignmentSolver.advance_pelvis_offset(initial, replacement, 1.0 / 60.0)
	_check(redirected.distance_to(initial) <= 0.0201 and redirected.y < 0.0,
		"opposing replacement contact cannot snap across the body")
	var fast := ShBodyAlignmentSolver.advance_pelvis_offset(Vector3.ZERO, initial, 1.0 / 60.0)
	_check(fast.length() > 0.02, "loading responds quickly to preserve reach")


func _test_ground_authority() -> void:
	var modifier := ShPoseModifier3D.new()
	modifier.rig_profile = _rig
	modifier.receiver = _receiver
	modifier.use_physics_interpolation = false
	var target := ShSupportTarget.new(LEFT, _support, Transform3D(Basis.IDENTITY, Vector3(-1.5, -0.5, 0)),
		ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.GROUND)
	var token := _receiver.acquire(target)
	_receiver.validate_and_advance(0.1, 80, 0.06, 0.1, false)
	_check(modifier._solve_body_alignment(_skeleton).length() > 0.01, "ground pull is available")
	modifier.ground_alignment_enabled = false
	_check(modifier._solve_body_alignment(_skeleton).is_zero_approx(), "airborne state excludes ground pull")
	_check(_receiver.slot_token(LEFT) == token, "ground gating leaves receiver ownership intact")
	_receiver.clear_all()
	_hold(LEFT, Vector3(-1.5, -0.5, 0))
	_check(modifier._has_locked_non_ground_target() and modifier._solve_body_alignment(_skeleton).length() > 0.01,
		"non-ground contacts remain available during traversal")
	modifier._alignment_offset = Vector3.DOWN
	modifier.clear_alignment_recovery()
	_check(modifier._alignment_offset.is_zero_approx(), "authority change clears recovery")
	_check(_receiver.slot_token(LEFT) > 0, "clearing recovery preserves non-ground targets")
	_receiver.clear_all()
	modifier.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL ", message)
