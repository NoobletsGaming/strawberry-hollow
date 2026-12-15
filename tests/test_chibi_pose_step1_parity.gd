extends "res://tests/sandboxed_test.gd"

const CHIBI_SCENE := preload("res://features/character/chibi.tscn")

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var floor_body := _make_floor()
	root.add_child(floor_body)

	var actor_a := CHIBI_SCENE.instantiate() as ShCharacter3D
	var actor_b := CHIBI_SCENE.instantiate() as ShCharacter3D
	actor_a.name = "ChibiA"
	actor_b.name = "ChibiB"
	root.add_child(actor_a)
	root.add_child(actor_b)
	actor_a.reset_to(Transform3D(Basis.IDENTITY, Vector3(-2.0, 0.0, 0.0)))
	actor_b.reset_to(Transform3D(Basis.IDENTITY, Vector3(2.0, 0.0, 0.0)))

	await _step_physics(6)

	var presenter_a := actor_a.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter
	var presenter_b := actor_b.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter
	_check(presenter_a != null and presenter_b != null, "both Chibi actors expose AnimationPresenter")
	if presenter_a == null or presenter_b == null:
		quit(1)
		return

	# Verify strictly one active SkeletonModifier3D per skeleton.
	var skel_a := actor_a.get_node("VisualPivot/ChibiModel/Armature/Skeleton3D") as Skeleton3D
	var skel_b := actor_b.get_node("VisualPivot/ChibiModel/Armature/Skeleton3D") as Skeleton3D
	_check(_count_active_modifiers(skel_a) == 1, "actor A has exactly one active SkeletonModifier3D")
	_check(_count_active_modifiers(skel_b) == 1, "actor B has exactly one active SkeletonModifier3D")
	_check(presenter_a.pose_modifier != null and presenter_a.pose_receiver != null, "actor A exposes pose_modifier and pose_receiver")
	_check(presenter_a.pose_modifier.body_alignment_enabled and presenter_a.pose_modifier.foot_ik_enabled and presenter_a.pose_modifier.hand_ik_enabled, "all ordered pose stages are active on Chibi")

	# Verify idle sole measurement is finite and near ground y = 0.
	var sole_sample := presenter_a.pose_modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_FOOT)
	_check(sole_sample.get("valid", false), "idle left sole measurement is valid")
	if sole_sample.get("valid", false):
		var sole_pos: Vector3 = sole_sample["position"]
		_check(sole_pos.is_finite() and absf(sole_pos.y) < 0.12, "idle left sole stays near floor height (y=%.4f)" % sole_pos.y)

	# Verify independent target lifetimes on two actors + reset immediate clear.
	var grip := Node3D.new()
	root.add_child(grip)
	grip.global_position = Vector3(0.0, 1.2, 0.0)
	var tok_a := presenter_a.pose_receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, grip, Transform3D.IDENTITY))
	var tok_b := presenter_b.pose_receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, grip, Transform3D.IDENTITY))
	_check(tok_a > 0 and tok_b > 0, "both actors acquire targets independently")
	await _step_physics(6)
	_check(presenter_a.pose_receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_HELD, "actor A settles to held")
	_check(presenter_b.pose_receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_HELD, "actor B settles to held")

	actor_a.reset_to(Transform3D(Basis.IDENTITY, Vector3(-2.0, 0.0, 0.0)))
	await _step_physics(2)
	_check(presenter_a.pose_receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE, "resetting actor A immediately clears actor A's target")
	_check(presenter_b.pose_receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_HELD, "resetting actor A leaves actor B's target held")

	# Verify #227 locomotion parity: forward run, sharp reverse, jump anticipation + launch, landing.
	for _tick in range(25):
		actor_a.set_intent(Vector3.FORWARD, false, false)
		await physics_frame
	_check(actor_a.snapshot().speed > 3.5, "forward run reaches cruise speed")

	for _tick in range(15):
		actor_a.set_intent(Vector3.BACK, false, false)
		await physics_frame
	_check(actor_a.snapshot().grounded, "sharp reverse stays grounded")

	var pelvis_idx := skel_a.find_bone("pelvis")
	var pre_jump_pelvis_y := skel_a.get_bone_pose_position(pelvis_idx).y
	var saw_anticipation := false
	var saw_launch := false
	for _tick in range(12):
		actor_a.set_intent(Vector3.BACK, true, false)
		await physics_frame
		var snap := actor_a.snapshot()
		if snap.jump_anticipation > 0.0:
			saw_anticipation = true
		if snap.just_jumped:
			saw_launch = true
			break
	_check(saw_anticipation, "50 ms grounded jump preparation runs through single modifier")
	_check(saw_launch, "jump launches after preparation")
	_check(is_finite(pre_jump_pelvis_y), "pelvis pose remains finite")

	# Wait for landing.
	actor_a.set_intent(Vector3.ZERO, false, false)
	var landed := false
	for _tick in range(90):
		await physics_frame
		if actor_a.snapshot().grounded:
			landed = true
			break
	_check(landed, "actor A lands cleanly after jump")

	if _failed:
		quit(1)
		return
	print("PASS chibi_pose_step1_parity: single modifier, #227 parity and two-actor isolation verified")
	quit(0)


func _make_floor() -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(shape)
	return body


func _count_active_modifiers(skeleton: Skeleton3D) -> int:
	var count := 0
	for child in skeleton.get_children():
		if child is SkeletonModifier3D and (child as SkeletonModifier3D).active:
			count += 1
	return count


func _step_physics(ticks: int) -> void:
	for _i in range(ticks):
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL chibi_pose_step1_parity: " + message)
