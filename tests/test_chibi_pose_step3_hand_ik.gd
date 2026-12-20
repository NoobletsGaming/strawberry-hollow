extends "res://tests/sandboxed_test.gd"

const CHIBI_SCENE := preload("res://features/character/chibi.tscn")
const MAX_ERROR_CM := 3.0

var _failed := false
var _rows: Array[String] = []
var _stress_rows: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var floor_body := _make_static_box(Vector3(40.0, 1.0, 40.0), Vector3(0.0, -0.5, 0.0))
	root.add_child(floor_body)

	var actor := CHIBI_SCENE.instantiate() as ShCharacter3D
	root.add_child(actor)
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _step_physics(6)
	await process_frame

	var presenter := actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var modifier := presenter.pose_modifier
	var receiver := presenter.pose_receiver
	modifier.use_physics_interpolation = false
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF
	receiver.clear_all()
	await _step_physics(3)
	await process_frame

	await _test_rotating_grip_and_free_release(actor, modifier, receiver)
	await _test_corner_transfer_and_late_release(actor, modifier, receiver)
	await _test_four_limb_simultaneous_hold(actor, modifier, receiver)
	await _test_soft_brace_and_impossible_reach_stress(actor, modifier, receiver)
	await _test_mantle_vault_root_rock_fixtures(actor, modifier, receiver)
	await _test_removal_pause_respawn_replacement_and_two_actors(actor, modifier, receiver)

	print("=== STEP 3 HAND IK & MULTI-LIMB MEASUREMENTS ===")
	print("Case / limb / mode | Expected / captured | Max cm / worst tick | Result | Coverage")
	for row in _rows:
		print(row)
	print("--- Deliberate Impossible-Reach Stress Tests (separate from pass gate) ---")
	for srow in _stress_rows:
		print(srow)

	if _failed:
		quit(1)
		return
	print("PASS chibi_pose_step3_hand_ik: all loaded contacts <= %.1f cm, 0 missing samples" % MAX_ERROR_CM)
	quit(0)


func _test_rotating_grip_and_free_release(
	actor: ShCharacter3D,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver
) -> void:
	var base_palm: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_HAND)["position"]
	var grip_center := base_palm + Vector3(0.0, 0.10, -0.14)
	var grip := AnimatableBody3D.new()
	grip.sync_to_physics = true
	root.add_child(grip)
	grip.global_transform = Transform3D(Basis.IDENTITY, grip_center)

	var local_contact := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.04))
	var token := receiver.acquire(ShSupportTarget.new(
		ShSupportTarget.SLOT_LEFT_HAND,
		grip,
		local_contact,
		ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.FIXTURE
	))
	_check(token > 0, "rotating grip acquires left hand")
	await _step_physics(6)
	await process_frame

	var expected_ticks := 20
	var captured := 0
	var max_cm := 0.0
	var worst_tick := -1

	for tick in range(expected_ticks):
		var t := float(tick) / float(expected_ticks - 1)
		var rot := Basis.from_euler(Vector3(sin(t * PI) * deg_to_rad(25.0), sin(t * TAU) * deg_to_rad(30.0), 0.0))
		grip.global_transform = Transform3D(rot, grip_center)
		await physics_frame
		await process_frame

		var sample := modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_HAND)
		if sample.get("valid", false):
			captured += 1
			var expected_world := (grip.global_transform * local_contact).origin
			var err_cm := (sample["position"] as Vector3).distance_to(expected_world) * 100.0
			if err_cm > max_cm:
				max_cm = err_cm
				worst_tick = tick

	var ok := captured == expected_ticks and max_cm <= MAX_ERROR_CM
	_rows.append("Rotating grip / left palm / LOCKED | %d / %d | %.2f cm / tick %d | %s | Fixture-only" % [
		expected_ticks, captured, max_cm, worst_tick, "PASS" if ok else "FAIL"
	])
	_check(ok, "rotating grip left palm stayed <= %.1f cm (max %.2f cm)" % [MAX_ERROR_CM, max_cm])

	# Release and verify immediate free movement response.
	_check(receiver.release(ShSupportTarget.SLOT_LEFT_HAND, token), "rotating grip releases left hand")
	await _step_physics(8)
	await process_frame
	_check(receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE, "released hand returns to free")

	var start_pos := actor.global_position
	for _i in range(15):
		actor.set_intent(Vector3.FORWARD, false, false)
		await physics_frame
	actor.set_intent(Vector3.ZERO, false, false)
	_check(actor.global_position.distance_to(start_pos) > 0.35, "first free movement after hand release responds immediately")

	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	grip.queue_free()
	await _step_physics(4)
	await process_frame


func _test_corner_transfer_and_late_release(
	_actor: ShCharacter3D,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver
) -> void:
	var base_palm: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_HAND)["position"]
	var grip_a := Node3D.new()
	var grip_b := Node3D.new()
	root.add_child(grip_a)
	root.add_child(grip_b)
	grip_a.global_transform = Transform3D(Basis.IDENTITY, base_palm + Vector3(-0.04, 0.08, -0.14))
	grip_b.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), base_palm + Vector3(0.06, 0.10, -0.10))

	var tok_a := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, grip_a, Transform3D.IDENTITY, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE))
	await _step_physics(6)
	await process_frame
	_check(receiver.is_slot_loaded(ShSupportTarget.SLOT_LEFT_HAND), "grip A settles to loaded")

	# Direct transfer A -> B around corner.
	var tok_b := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, grip_b, Transform3D.IDENTITY, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE))
	_check(tok_b > tok_a, "corner transfer issues newer token B")
	_check(receiver.is_slot_transferring(ShSupportTarget.SLOT_LEFT_HAND), "corner transfer activates transfer blend")
	# Late release of A must not disturb B!
	_check(not receiver.release(ShSupportTarget.SLOT_LEFT_HAND, tok_a), "late release for A is ignored during transfer")
	_check(receiver.slot_token(ShSupportTarget.SLOT_LEFT_HAND) == tok_b, "token B stays active after late release of A")

	# Advance past acquire_blend_seconds to settle on B.
	var transfer_ticks := 0
	for _i in range(10):
		await physics_frame
		await process_frame
		if receiver.is_slot_transferring(ShSupportTarget.SLOT_LEFT_HAND):
			transfer_ticks += 1
		if receiver.is_slot_loaded(ShSupportTarget.SLOT_LEFT_HAND):
			break
	_check(transfer_ticks >= 1, "corner transfer spans >= 1 smooth blend tick (%d)" % transfer_ticks)
	_check(receiver.is_slot_loaded(ShSupportTarget.SLOT_LEFT_HAND), "corner transfer settles onto grip B")

	var expected_ticks := 15
	var captured := 0
	var max_cm := 0.0
	var worst_tick := -1
	for tick in range(expected_ticks):
		await physics_frame
		await process_frame
		var sample := modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_HAND)
		if sample.get("valid", false):
			captured += 1
			var err_cm := (sample["position"] as Vector3).distance_to(grip_b.global_position) * 100.0
			if err_cm > max_cm:
				max_cm = err_cm
				worst_tick = tick

	var ok := captured == expected_ticks and max_cm <= MAX_ERROR_CM
	_rows.append("Corner transfer / left palm / A->B settled | %d / %d | %.2f cm / tick %d | %s | Fixture-only" % [
		expected_ticks, captured, max_cm, worst_tick, "PASS" if ok else "FAIL"
	])
	_check(ok, "corner transfer settled B <= %.1f cm (max %.2f cm)" % [MAX_ERROR_CM, max_cm])

	receiver.release(ShSupportTarget.SLOT_LEFT_HAND, tok_b)
	grip_a.queue_free()
	grip_b.queue_free()
	await _step_physics(8)
	await process_frame


func _test_four_limb_simultaneous_hold(
	_actor: ShCharacter3D,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver
) -> void:
	var lh_base: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_HAND)["position"]
	var rh_base: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_RIGHT_HAND)["position"]
	var lf_base: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_FOOT)["position"]
	var rf_base: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_RIGHT_FOOT)["position"]

	var bar := AnimatableBody3D.new()
	var ledge := AnimatableBody3D.new()
	bar.sync_to_physics = true
	ledge.sync_to_physics = true
	root.add_child(bar)
	root.add_child(ledge)
	var bar_mid := (lh_base + rh_base) * 0.5 + Vector3(0.0, 0.08, -0.14)
	var ledge_mid := (lf_base + rf_base) * 0.5
	bar.global_position = bar_mid
	ledge.global_position = ledge_mid

	var lh_local := Transform3D(Basis.IDENTITY, (lh_base + Vector3(0.0, 0.08, -0.14)) - bar_mid)
	var rh_local := Transform3D(Basis.IDENTITY, (rh_base + Vector3(0.0, 0.08, -0.14)) - bar_mid)
	var lf_local := Transform3D(Basis.IDENTITY, lf_base - ledge_mid)
	var rf_local := Transform3D(Basis.IDENTITY, rf_base - ledge_mid)

	var t_lh := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, bar, lh_local, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE))
	var t_rh := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_RIGHT_HAND, bar, rh_local, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE))
	var t_lf := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_FOOT, ledge, lf_local, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE))
	var t_rf := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_RIGHT_FOOT, ledge, rf_local, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE))
	await _step_physics(6)
	await process_frame

	var expected_ticks := 15
	var max_err := {
		ShSupportTarget.SLOT_LEFT_HAND: 0.0,
		ShSupportTarget.SLOT_RIGHT_HAND: 0.0,
		ShSupportTarget.SLOT_LEFT_FOOT: 0.0,
		ShSupportTarget.SLOT_RIGHT_FOOT: 0.0,
	}
	var worst := {
		ShSupportTarget.SLOT_LEFT_HAND: -1,
		ShSupportTarget.SLOT_RIGHT_HAND: -1,
		ShSupportTarget.SLOT_LEFT_FOOT: -1,
		ShSupportTarget.SLOT_RIGHT_FOOT: -1,
	}
	var cap := {
		ShSupportTarget.SLOT_LEFT_HAND: 0,
		ShSupportTarget.SLOT_RIGHT_HAND: 0,
		ShSupportTarget.SLOT_LEFT_FOOT: 0,
		ShSupportTarget.SLOT_RIGHT_FOOT: 0,
	}

	for tick in range(expected_ticks):
		var t := float(tick) / float(expected_ticks - 1)
		var sway := Vector3(sin(t * PI) * 0.03, sin(t * TAU) * 0.02, 0.0)
		bar.global_position = bar_mid + sway
		ledge.global_position = ledge_mid + Vector3(sway.x * 0.5, -absf(sway.y) * 0.5, 0.0)
		await physics_frame
		await process_frame

		var pairs := [
			[ShSupportTarget.SLOT_LEFT_HAND, (bar.global_transform * lh_local).origin],
			[ShSupportTarget.SLOT_RIGHT_HAND, (bar.global_transform * rh_local).origin],
			[ShSupportTarget.SLOT_LEFT_FOOT, (ledge.global_transform * lf_local).origin],
			[ShSupportTarget.SLOT_RIGHT_FOOT, (ledge.global_transform * rf_local).origin],
		]
		for pair in pairs:
			var slot: StringName = pair[0]
			var exp_pos: Vector3 = pair[1]
			var sample := modifier.measure_slot_contact_world(slot)
			if sample.get("valid", false):
				cap[slot] += 1
				var err_cm := (sample["position"] as Vector3).distance_to(exp_pos) * 100.0
				if err_cm > max_err[slot]:
					max_err[slot] = err_cm
					worst[slot] = tick

	for slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND, ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
		var ok: bool = cap[slot] == expected_ticks and max_err[slot] <= MAX_ERROR_CM
		_rows.append("4-limb hold / %s / LOCKED | %d / %d | %.2f cm / tick %d | %s | Fixture-only" % [
			String(slot), expected_ticks, cap[slot], max_err[slot], worst[slot], "PASS" if ok else "FAIL"
		])
		_check(ok, "4-limb %s stayed <= %.1f cm (max %.2f cm)" % [String(slot), MAX_ERROR_CM, max_err[slot]])

	receiver.release(ShSupportTarget.SLOT_LEFT_HAND, t_lh)
	receiver.release(ShSupportTarget.SLOT_RIGHT_HAND, t_rh)
	receiver.release(ShSupportTarget.SLOT_LEFT_FOOT, t_lf)
	receiver.release(ShSupportTarget.SLOT_RIGHT_FOOT, t_rf)
	bar.queue_free()
	ledge.queue_free()
	await _step_physics(8)
	await process_frame


func _test_soft_brace_and_impossible_reach_stress(
	actor: ShCharacter3D,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver
) -> void:
	var base_pelvis := modifier.last_pelvis_pose_position()
	var base_actor_pos := actor.global_position
	var far_wall := Node3D.new()
	root.add_child(far_wall)
	far_wall.global_position = actor.global_position + Vector3(0.0, 0.9, -1.5)

	# SOFT_BRACE beyond reach yields without pulling pelvis.
	var soft_tok := receiver.acquire(ShSupportTarget.new(
		ShSupportTarget.SLOT_RIGHT_HAND,
		far_wall,
		Transform3D.IDENTITY,
		ShSupportTarget.Intent.SOFT_BRACE,
		ShSupportTarget.Source.FIXTURE
	))
	await _step_physics(6)
	await process_frame
	_check(modifier.last_pelvis_pose_position().distance_to(base_pelvis) < 0.005, "unreachable SOFT_BRACE hand does not pull pelvis")
	receiver.release(ShSupportTarget.SLOT_RIGHT_HAND, soft_tok)
	await _step_physics(4)

	# Deliberate impossible-reach LOCKED stress test: clamps cleanly, reports residual > 3 cm, never moves capsule or detaches.
	var lock_tok := receiver.acquire(ShSupportTarget.new(
		ShSupportTarget.SLOT_RIGHT_HAND,
		far_wall,
		Transform3D.IDENTITY,
		ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.FIXTURE
	))
	await _step_physics(6)
	await process_frame
	var sample := modifier.measure_slot_contact_world(ShSupportTarget.SLOT_RIGHT_HAND)
	var residual_cm := (sample["position"] as Vector3).distance_to(far_wall.global_position) * 100.0
	_check((sample["position"] as Vector3).is_finite(), "impossible reach keeps hand pose finite")
	_check(residual_cm > MAX_ERROR_CM, "impossible reach reports honest residual error (%.1f cm)" % residual_cm)
	_check(receiver.slot_token(ShSupportTarget.SLOT_RIGHT_HAND) == lock_tok, "IK never detaches LOCKED target on impossible reach")
	_check(actor.global_position.distance_to(base_actor_pos) < 0.001, "IK never moves capsule on impossible reach")
	_stress_rows.append("Impossible reach (1.5m) / right palm / LOCKED | 1 / 1 | %.1f cm (clamped, stayed locked, capsule fixed)" % residual_cm)

	receiver.release(ShSupportTarget.SLOT_RIGHT_HAND, lock_tok)
	far_wall.queue_free()
	await _step_physics(6)


func _test_mantle_vault_root_rock_fixtures(
	_actor: ShCharacter3D,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver
) -> void:
	# Fixture-only poses for mantle landing, vault push-off, root/rock brace (actual traversal belongs to #230).
	var lh_base: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_HAND)["position"]
	var rh_base: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_RIGHT_HAND)["position"]
	var fixtures := [
		["Mantle ledge", ShSupportTarget.SLOT_LEFT_HAND, lh_base + Vector3(0.0, 0.14, -0.12)],
		["Vault top", ShSupportTarget.SLOT_RIGHT_HAND, rh_base + Vector3(0.0, 0.06, -0.15)],
		["Root/rock brace", ShSupportTarget.SLOT_LEFT_HAND, lh_base + Vector3(-0.06, 0.02, -0.12)],
	]
	for entry in fixtures:
		var label: String = entry[0]
		var slot: StringName = entry[1]
		var pos: Vector3 = entry[2]
		var prop := Node3D.new()
		root.add_child(prop)
		prop.global_position = pos
		var samples: Array[Dictionary] = []
		var hold := {"token": 0}
		var record := func() -> void:
			if samples.size() >= 3 or hold.token <= 0 or receiver.slot_token(slot) != hold.token \
					or not receiver.is_slot_loaded(slot) or receiver.slot_error_metres(slot) < 0.0:
				return
			# This signal follows the modifier pass. Capture the first fully
			# weighted solve and the next two, regardless of their error.
			samples.append(modifier.measure_slot_contact_world(slot))
		modifier.modification_processed.connect(record)
		var tok := receiver.acquire(ShSupportTarget.new(slot, prop, Transform3D.IDENTITY, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE))
		hold.token = tok
		for _frame in range(120):
			await process_frame
			if samples.size() == 3:
				break
		modifier.modification_processed.disconnect(record)
		var err_cm := 0.0
		var valid := 0
		var worst_tick := -1
		for tick in range(samples.size()):
			var sample := samples[tick]
			if not sample.get("valid", false):
				continue
			valid += 1
			var error := (sample["position"] as Vector3).distance_to(pos) * 100.0
			if error > err_cm:
				err_cm = error
				worst_tick = tick
		var ok := valid == 3 and err_cm <= MAX_ERROR_CM
		_rows.append("%s / %s / LOCKED | 3 / %d | %.2f cm / tick %d | %s | Fixture-only (#230)" % [
			label, String(slot), valid, err_cm, worst_tick, "PASS" if ok else "FAIL"
		])
		_check(ok, "%s fixture stayed <= %.1f cm (%.2f cm)" % [label, MAX_ERROR_CM, err_cm])
		receiver.release(slot, tok)
		prop.queue_free()
		await _step_physics(6)


func _test_removal_pause_respawn_replacement_and_two_actors(
	actor_a: ShCharacter3D,
	_modifier_a: ShPoseModifier3D,
	receiver_a: ShPoseReceiver
) -> void:
	var actor_b := CHIBI_SCENE.instantiate() as ShCharacter3D
	root.add_child(actor_b)
	actor_b.reset_to(Transform3D(Basis.IDENTITY, Vector3(3.0, 0.0, 0.0)))
	await _step_physics(4)
	var presenter_b := actor_b.get_node("AnimationPresenter") as ChibiAnimationPresenter
	presenter_b.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF
	var receiver_b := presenter_b.pose_receiver

	# Support removal (freed node) clears without reading freed node.
	var temp_grip := Node3D.new()
	root.add_child(temp_grip)
	temp_grip.global_position = Vector3(0.0, 0.9, -0.15)
	var tok_a := receiver_a.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, temp_grip, Transform3D.IDENTITY))
	var tok_b := receiver_b.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, temp_grip, Transform3D.IDENTITY))
	_check(tok_a > 0 and tok_b > 0, "two actors acquire same grip independently")
	temp_grip.free()
	await _step_physics(2)
	await process_frame
	_check(receiver_a.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE, "freed grip clears actor A safely")
	_check(receiver_b.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE, "freed grip clears actor B safely")

	# Pause / resume keeps valid hold intact, respawn clears immediately.
	var solid_grip := Node3D.new()
	root.add_child(solid_grip)
	solid_grip.global_position = Vector3(0.0, 0.9, -0.15)
	var pause_tok := receiver_a.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_HAND, solid_grip, Transform3D.IDENTITY))
	await _step_physics(6)
	await process_frame
	actor_a.process_mode = Node.PROCESS_MODE_DISABLED
	await _step_physics(3)
	actor_a.process_mode = Node.PROCESS_MODE_INHERIT
	await _step_physics(2)
	_check(receiver_a.slot_token(ShSupportTarget.SLOT_LEFT_HAND) == pause_tok, "pause/resume preserves latched hand hold")

	actor_a.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _step_physics(2)
	_check(receiver_a.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE, "respawn clears actor A immediately")

	# Character replacement: freeing actor B and instantiating a fresh Chibi starts clean with no stale state.
	var b_tok := receiver_b.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_RIGHT_HAND, solid_grip, Transform3D.IDENTITY))
	_check(b_tok > 0, "actor B acquires before replacement")
	actor_b.queue_free()
	await _step_physics(2)
	var actor_c := CHIBI_SCENE.instantiate() as ShCharacter3D
	root.add_child(actor_c)
	actor_c.reset_to(Transform3D(Basis.IDENTITY, Vector3(3.0, 0.0, 0.0)))
	await _step_physics(4)
	var presenter_c := actor_c.get_node("AnimationPresenter") as ChibiAnimationPresenter
	_check(presenter_c.pose_receiver.slot_state(ShSupportTarget.SLOT_RIGHT_HAND) == ShPoseSlotFsm.STATE_FREE, "replacement Chibi starts clean with no stale anchors")

	actor_c.queue_free()
	solid_grip.queue_free()


func _make_static_box(size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	return body


func _step_physics(ticks: int) -> void:
	for _i in range(ticks):
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL chibi_pose_step3_hand_ik: " + message)
