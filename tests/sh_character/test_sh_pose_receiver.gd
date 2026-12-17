extends "res://tests/sandboxed_test.gd"

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_acquire_transform_and_fsm()
	_test_transfer_token_safety_and_duplicate_release()
	_test_station_priority_over_ground()
	_test_expiry_tree_exit_and_freed_support()
	_test_reset_and_two_independent_receivers()
	_test_target_blend_durations()
	_test_effective_target_lifetime()

	if _failed:
		quit(1)
		return
	print("PASS sh_pose_receiver: contract, tokens, priority, expiry, cleanup and isolation verified")
	quit(0)


func _test_acquire_transform_and_fsm() -> void:
	var receiver := ShPoseReceiver.new()
	var support := Node3D.new()
	root.add_child(support)
	support.global_transform = Transform3D(Basis.IDENTITY, Vector3(1.0, 2.0, 3.0))

	# Reject invalid slot and out-of-tree support.
	var bad_slot := ShSupportTarget.new(&"invalid_slot", support, Transform3D.IDENTITY)
	_check(receiver.acquire(bad_slot, 1) == 0, "invalid slot is rejected")
	var orphan := Node3D.new()
	var bad_support := ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, orphan, Transform3D.IDENTITY)
	_check(receiver.acquire(bad_support, 1) == 0, "out-of-tree support is rejected")
	orphan.free()

	# Acquire fixed local contact on a rotating/translating support.
	var local_pose := Transform3D(Basis.IDENTITY, Vector3(0.5, 0.0, 0.0))
	var target := ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, support, local_pose)
	var token := receiver.acquire(target, 1)
	_check(token > 0, "valid acquire returns positive token")
	_check(receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_ACQUIRING, "acquire enters acquiring state")

	# Advance to settled (held).
	receiver.validate_and_advance(0.10, 2, 0.06, 0.10, false)
	_check(receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_HELD, "settled transitions acquiring to held")
	_check(is_equal_approx(receiver.slot_weight(ShSupportTarget.SLOT_LEFT_HAND), 1.0), "held weight reaches 1.0")

	# Rotate support 90 degrees around Y without refreshing target; world contact must follow.
	support.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.0, 2.0, 3.0))
	receiver.validate_and_advance(0.016, 3, 0.06, 0.10, false)
	var expected := support.global_transform * local_pose
	var resolved := receiver.slot_world_transform(ShSupportTarget.SLOT_LEFT_HAND)
	_check(resolved.origin.distance_to(expected.origin) < 0.0001, "rotating support updates world contact without refresh")

	# Slide along support with matching token.
	var slid_local := Transform3D(Basis.IDENTITY, Vector3(0.25, 0.0, 0.0))
	_check(receiver.update_local_transform(ShSupportTarget.SLOT_LEFT_HAND, token, slid_local), "matching token updates local transform")
	_check(not receiver.update_local_transform(ShSupportTarget.SLOT_LEFT_HAND, token + 99, local_pose), "wrong token update is rejected")
	var slid_expected := support.global_transform * slid_local
	_check(
		receiver.slot_world_transform(ShSupportTarget.SLOT_LEFT_HAND).origin.distance_to(slid_expected.origin) < 0.0001,
		"updated local transform immediately reflects in world contact"
	)

	support.queue_free()


func _test_transfer_token_safety_and_duplicate_release() -> void:
	var receiver := ShPoseReceiver.new()
	var grip_a := Node3D.new()
	var grip_b := Node3D.new()
	root.add_child(grip_a)
	root.add_child(grip_b)
	grip_a.global_position = Vector3(0.0, 1.0, 0.0)
	grip_b.global_position = Vector3(1.0, 1.0, 0.0)

	var token_a := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, grip_a, Transform3D.IDENTITY), 10)
	receiver.validate_and_advance(0.10, 11, 0.06, 0.10, false)
	var token_b := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, grip_b, Transform3D.IDENTITY), 12)
	_check(token_b > token_a, "transfer issues a newer monotonic token")

	# Late release for A must leave B held.
	_check(not receiver.release(ShSupportTarget.SLOT_LEFT_HAND, token_a), "late release for A is ignored")
	_check(receiver.slot_token(ShSupportTarget.SLOT_LEFT_HAND) == token_b, "B remains active after late release of A")

	# Release B once, then duplicate release must be harmless.
	receiver.validate_and_advance(0.10, 13, 0.06, 0.10, false)
	_check(receiver.release(ShSupportTarget.SLOT_LEFT_HAND, token_b), "release for B succeeds once")
	_check(receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_RELEASING, "normal release enters releasing fade")
	_check(not receiver.release(ShSupportTarget.SLOT_LEFT_HAND, token_b), "duplicate release is harmless")

	receiver.validate_and_advance(0.15, 14, 0.06, 0.10, false)
	_check(receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE, "release fade finishes in free state")
	_check(is_equal_approx(receiver.slot_weight(ShSupportTarget.SLOT_LEFT_HAND), 0.0), "free weight returns to 0")

	grip_a.queue_free()
	grip_b.queue_free()


func _test_station_priority_over_ground() -> void:
	var receiver := ShPoseReceiver.new()
	var station_box := Node3D.new()
	var floor_box := Node3D.new()
	root.add_child(station_box)
	root.add_child(floor_box)

	var station_target := ShSupportTarget.new(
		ShSupportTarget.SLOT_LEFT_FOOT,
		station_box,
		Transform3D.IDENTITY,
		ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.STATION
	)
	var station_token := receiver.acquire(station_target, 20)
	_check(station_token > 0, "station lock acquires left foot")

	var ground_target := ShSupportTarget.new(
		ShSupportTarget.SLOT_LEFT_FOOT,
		floor_box,
		Transform3D.IDENTITY,
		ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.GROUND
	)
	_check(receiver.acquire(ground_target, 20) == 0, "ground target cannot preempt active station lock")
	_check(not receiver.release_source(ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.Source.GROUND), "ground stride release cannot cancel station lock")
	_check(receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT) == station_token, "station lock remains intact")

	station_box.queue_free()
	floor_box.queue_free()


func _test_expiry_tree_exit_and_freed_support() -> void:
	var receiver := ShPoseReceiver.new()
	var transient_support := Node3D.new()
	root.add_child(transient_support)

	# Transient target expires on first tick after valid_until_physics_frame.
	var transient := ShSupportTarget.new(
		ShSupportTarget.SLOT_RIGHT_HAND,
		transient_support,
		Transform3D.IDENTITY,
		ShSupportTarget.Intent.SOFT_BRACE,
		ShSupportTarget.Source.STATION,
		0,
		30
	)
	var token := receiver.acquire(transient, 29)
	_check(token > 0, "transient target acquires before expiry")
	receiver.validate_and_advance(0.016, 30, 0.06, 0.10, false)
	_check(receiver.slot_token(ShSupportTarget.SLOT_RIGHT_HAND) == token, "transient target stays valid on its last valid frame")
	receiver.validate_and_advance(0.016, 31, 0.06, 0.10, false)
	_check(receiver.slot_state(ShSupportTarget.SLOT_RIGHT_HAND) == ShPoseSlotFsm.STATE_FREE, "transient target auto-clears on first frame after expiry")

	# Tree exit clears target safely.
	var exit_token := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_RIGHT_FOOT, transient_support, Transform3D.IDENTITY), 32)
	_check(exit_token > 0, "acquire before tree exit succeeds")
	root.remove_child(transient_support)
	receiver.validate_and_advance(0.016, 33, 0.06, 0.10, false)
	_check(receiver.slot_state(ShSupportTarget.SLOT_RIGHT_FOOT) == ShPoseSlotFsm.STATE_FREE, "tree exit clears target safely")

	# Freed support never causes invalid read.
	root.add_child(transient_support)
	var free_token := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_FOOT, transient_support, Transform3D.IDENTITY), 34)
	_check(free_token > 0, "acquire before free succeeds")
	transient_support.free()
	receiver.validate_and_advance(0.016, 35, 0.06, 0.10, false)
	_check(receiver.slot_state(ShSupportTarget.SLOT_LEFT_FOOT) == ShPoseSlotFsm.STATE_FREE, "freed support clears target safely without error")


func _test_reset_and_two_independent_receivers() -> void:
	var a := ShPoseReceiver.new()
	var b := ShPoseReceiver.new()
	var support := Node3D.new()
	root.add_child(support)

	var tok_a := a.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, support, Transform3D.IDENTITY), 40)
	var tok_b := b.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, support, Transform3D.IDENTITY), 40)
	a.validate_and_advance(0.10, 41, 0.06, 0.10, false)
	b.validate_and_advance(0.10, 41, 0.06, 0.10, false)
	_check(tok_a > 0 and tok_b > 0, "both receivers acquire independently")

	a.on_reset()
	_check(a.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE, "reset clears receiver A immediately")
	_check(is_equal_approx(a.slot_weight(ShSupportTarget.SLOT_LEFT_HAND), 0.0), "reset zeroes receiver A weight immediately")
	_check(b.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_HELD, "resetting receiver A leaves receiver B held")

	support.queue_free()


func _test_effective_target_lifetime() -> void:
	var receiver := ShPoseReceiver.new()
	var support := Node3D.new()
	root.add_child(support)
	var slot := ShSupportTarget.SLOT_LEFT_HAND
	_check(receiver.slot_effective_target(slot) == null, "free slot has no effective target")
	var soft := ShSupportTarget.new(slot, support, Transform3D.IDENTITY,
		ShSupportTarget.Intent.SOFT_BRACE, ShSupportTarget.Source.FIXTURE)
	var token := receiver.acquire(soft)
	receiver.validate_and_advance(0.1, 61, 0.06, 0.1, false)
	receiver.release(slot, token)
	receiver.validate_and_advance(0.025, 62, 0.06, 0.1, false)
	var fading := receiver.slot_effective_target(slot)
	_check(receiver.slot_target(slot) == null and fading != null
		and fading.intent == ShSupportTarget.Intent.SOFT_BRACE and fading.token == token,
		"release retains the original target intent and token")
	var locked := ShSupportTarget.new(slot, support)
	var locked_token := receiver.acquire(locked)
	var effective := receiver.slot_effective_target(slot)
	_check(locked_token > token and effective != null and effective.intent == ShSupportTarget.Intent.LOCKED,
		"new acquisition replaces cached release metadata")
	receiver.release(slot, locked_token)
	receiver.validate_and_advance(0.2, 63, 0.06, 0.1, false)
	_check(receiver.slot_effective_target(slot) == null, "finished release clears effective metadata")
	receiver.clear_all()
	support.free()


func _test_target_blend_durations() -> void:
	var receiver := ShPoseReceiver.new()
	var support := Node3D.new()
	root.add_child(support)
	var slot := ShSupportTarget.SLOT_LEFT_FOOT
	var target := ShSupportTarget.new(slot, support)
	target.acquire_blend_seconds = 0.2
	target.release_blend_seconds = 0.4
	var token := receiver.acquire(target, 50)
	# The receiver owns a copy, including the optional durations.
	target.acquire_blend_seconds = 0.0
	target.release_blend_seconds = 0.0
	receiver.validate_and_advance(0.05, 51, 0.05, 0.1, false)
	_check(is_equal_approx(receiver.slot_weight(slot), 0.25), "target overrides acquire duration")
	receiver.validate_and_advance(0.15, 52, 0.05, 0.1, false)
	_check(receiver.slot_state(slot) == ShPoseSlotFsm.STATE_HELD, "override reaches held")
	receiver.release(slot, token)
	receiver.validate_and_advance(0.1, 53, 0.05, 0.1, false)
	_check(is_equal_approx(receiver.slot_weight(slot), 0.75), "cached target overrides release duration")
	receiver.validate_and_advance(0.3, 54, 0.05, 0.1, false)
	_check(receiver.slot_state(slot) == ShPoseSlotFsm.STATE_FREE, "overridden release completes")

	var default_token := receiver.acquire(ShSupportTarget.new(slot, support), 55)
	receiver.validate_and_advance(0.05, 56, 0.1, 0.2, false)
	_check(is_equal_approx(receiver.slot_weight(slot), 0.5), "default target uses caller acquire duration")
	receiver.release(slot, default_token)
	receiver.validate_and_advance(0.05, 57, 0.1, 0.2, false)
	_check(is_equal_approx(receiver.slot_weight(slot), 0.25), "default target uses caller release duration")
	receiver.clear_all()

	var instant := ShSupportTarget.new(slot, support)
	instant.acquire_blend_seconds = 0.0
	instant.release_blend_seconds = 0.0
	var instant_token := receiver.acquire(instant, 58)
	receiver.validate_and_advance(0.0, 59, 0.1, 0.2, false)
	_check(is_equal_approx(receiver.slot_weight(slot), 1.0), "zero acquire duration applies immediately")
	receiver.release(slot, instant_token)
	receiver.validate_and_advance(0.0, 60, 0.1, 0.2, false)
	_check(receiver.slot_state(slot) == ShPoseSlotFsm.STATE_FREE, "zero release duration applies immediately")
	receiver.clear_all()
	support.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL sh_pose_receiver: " + message)
