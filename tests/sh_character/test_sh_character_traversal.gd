extends "res://tests/sandboxed_test.gd"
## Verifies generic ShTraversalController / ShVaultMantleProbe Kong vault,
## 1-hand speed vault, two-hand pull-up mantle, ledge catch/hang/climb-up,
## safe rejections, station priority, cancellation, and #129 hand locks.

const CharacterScene := preload("res://addons/sh_character/sh_character_3d.tscn")

var _checks: int = 0
var _failures: int = 0
var _world_root: Node3D
var _character: ShCharacter3D
var _controller: ShTraversalController


class _MockStationOwner extends Node:
	var active: bool = false

	func has_active_station() -> bool:
		return active


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_setup_scene()
	await _test_kong_vault_without_pose_receiver()
	await _test_speed_vault_one_hand_lock()
	await _test_high_bar_mantle_stands_on_top()
	await _test_ledge_hang_climb_and_drop()
	await _test_safe_rejections()
	await _test_station_priority_and_preemption()
	await _test_reset_and_support_loss()
	print("=== SH_CHARACTER TRAVERSAL: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _setup_scene() -> void:
	_world_root = Node3D.new()
	_world_root.name = "TraversalTestWorld"
	root.add_child(_world_root)

	_add_box("Floor", Vector3(0.0, -0.5, 0.0), Vector3(80.0, 1.0, 80.0))

	_character = CharacterScene.instantiate() as ShCharacter3D
	_character.name = "Actor"
	_world_root.add_child(_character)

	_controller = ShTraversalController.new()
	_controller.name = "TraversalController"
	_controller.character_path = NodePath("..")
	_character.add_child(_controller)


func _test_kong_vault_without_pose_receiver() -> void:
	var bar := _add_box("KongBar", Vector3(0.0, 0.32, -2.0), Vector3(4.0, 0.64, 0.55))
	_controller.set_pose_receiver_override(null)
	_reset_actor(Vector3(0.0, 0.0, -0.95))
	await _step_frames(6)

	var offer := _controller.probe_vault_or_mantle(Vector3.FORWARD)
	_check(offer.is_valid() and offer.kind == ShTraversalOffer.Kind.VAULT_KONG,
		"0.64 m thin bar produces VAULT_KONG (kind=%d reason=%s)" % [offer.kind, offer.rejection_reason])

	var started := _controller.try_vault_or_mantle(Vector3.FORWARD)
	_check(started and _controller.get_state_key() == ShTraversalController.VAULTING_KEY
		and _controller.get_active_kind_key() == ShTraversalController.KIND_KEY_VAULT_KONG,
		"Kong vault starts cleanly without a ShPoseReceiver")
	await _step_frames(36)

	_check(_controller.get_state_key() == ShTraversalController.IDLE_KEY,
		"Kong vault completes back to idle")
	_check(_character.global_position.z < -2.4,
		"Actor lands cleanly on far side of Kong bar (z=%.2f)" % _character.global_position.z)
	bar.queue_free()
	await _step_frames(2)


func _test_speed_vault_one_hand_lock() -> void:
	var bar := _add_box("SpeedBar", Vector3(0.0, 0.44, -2.0), Vector3(4.0, 0.88, 0.60))
	var receiver := ShPoseReceiver.new()
	_controller.set_pose_receiver_override(receiver)
	_reset_actor(Vector3(0.0, 0.0, -0.95))
	await _step_frames(6)

	var offer := _controller.probe_vault_or_mantle(Vector3.FORWARD)
	_check(offer.is_valid() and offer.kind == ShTraversalOffer.Kind.VAULT_SPEED,
		"0.88 m thin bar produces VAULT_SPEED (kind=%d)" % offer.kind)

	var started := _controller.try_vault_or_mantle(Vector3.FORWARD)
	_check(started and _controller.get_active_kind_key() == ShTraversalController.KIND_KEY_VAULT_SPEED,
		"1-hand speed vault starts with ShPoseReceiver attached")
	var left_target := receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND)
	var right_target := receiver.slot_target(ShSupportTarget.SLOT_RIGHT_HAND)
	_check(left_target == null and right_target != null
		and right_target.source == ShSupportTarget.Source.TRAVERSAL
		and right_target.intent == ShSupportTarget.Intent.LOCKED,
		"Speed vault locks only 1 hand (right hand LOCKED, left hand free)")

	await _step_frames(34)
	_check(receiver.slot_target(ShSupportTarget.SLOT_RIGHT_HAND) == null
		and _character.global_position.z < -2.4,
		"Speed vault releases hand lock and crosses to far side (z=%.2f)" % _character.global_position.z)
	_controller.clear_pose_receiver_override()
	bar.queue_free()
	await _step_frames(2)


func _test_high_bar_mantle_stands_on_top() -> void:
	var bar := _add_box("HighBar", Vector3(6.0, 0.52, -2.0), Vector3(4.0, 1.04, 0.65))
	var receiver := ShPoseReceiver.new()
	_controller.set_pose_receiver_override(receiver)
	_reset_actor(Vector3(6.0, 0.0, -0.95))
	await _step_frames(6)

	var offer := _controller.probe_vault_or_mantle(Vector3.FORWARD)
	_check(offer.is_valid() and offer.kind == ShTraversalOffer.Kind.MANTLE,
		"1.04 m high bar produces MANTLE onto top (kind=%d reason=%s)" % [offer.kind, offer.rejection_reason])

	var started := _controller.try_vault_or_mantle(Vector3.FORWARD)
	_check(started and _controller.get_state_key() == ShTraversalController.MANTLING_KEY,
		"High bar mantle starts cleanly")
	_check(receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND) != null
		and receiver.slot_target(ShSupportTarget.SLOT_RIGHT_HAND) != null,
		"High bar mantle locks both hands")
	await _step_frames(40)

	_check(_controller.get_state_key() == ShTraversalController.IDLE_KEY,
		"High bar mantle completes back to idle")
	_check(_character.global_position.y > 0.95
		and absf(_character.global_position.z - (-2.0)) < 0.40,
		"Actor stands cleanly on top of high bar (pos=%s)" % str(_character.global_position))
	_controller.clear_pose_receiver_override()
	bar.queue_free()
	await _step_frames(2)


func _test_ledge_hang_climb_and_drop() -> void:
	var ledge := _add_box("HighLedge", Vector3(12.0, 0.85, -3.0), Vector3(4.0, 1.70, 2.0))
	var receiver := ShPoseReceiver.new()
	_controller.set_pose_receiver_override(receiver)

	# Airborne approach reaching a 1.70 m ledge (feet at y=0.40 -> top is 1.30 m above feet)
	_reset_actor(Vector3(12.0, 0.40, -1.35))
	await _step_frames(2)

	var offer := _controller.probe_vault_or_mantle(Vector3.FORWARD, true)
	_check(offer.is_valid() and offer.kind == ShTraversalOffer.Kind.LEDGE_HANG,
		"Airborne high ledge produces LEDGE_HANG (kind=%d reason=%s)" % [offer.kind, offer.rejection_reason])

	var started := _controller.try_vault_or_mantle(Vector3.FORWARD, true)
	_check(started and _controller.get_state_key() == ShTraversalController.LEDGE_HANGING_KEY,
		"Ledge hang catches cleanly")
	_check(receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND) != null
		and receiver.slot_target(ShSupportTarget.SLOT_RIGHT_HAND) != null,
		"Ledge hang locks both hands")

	# Hold hang briefly, shimmy right along the ledge, then press W + Jump to climb up.
	await _step_frames(10)
	var x_before_shimmy := _character.global_position.x
	for _i in 24:
		_character.set_intent(Vector3.RIGHT, false, false)
		await physics_frame
	_check(_controller.get_state_key() == ShTraversalController.LEDGE_HANGING_KEY
		and _character.global_position.x > x_before_shimmy + 0.30,
		"Ledge shimmy moves side-to-side while staying hung (dx=%.2f)" % (_character.global_position.x - x_before_shimmy))

	_character.set_intent(Vector3.FORWARD, true, false)
	await _step_frames(3)
	_character.set_intent(Vector3.FORWARD, false, false)
	_check(_controller.get_state_key() == ShTraversalController.MANTLING_KEY,
		"W + Jump from ledge hang transitions into mantling")
	await _step_frames(38)
	_check(_controller.get_state_key() == ShTraversalController.IDLE_KEY
		and _character.global_position.y > 1.60,
		"Climbing from ledge hang stands cleanly on top (y=%.2f)" % _character.global_position.y)

	# Verify Slide drops cleanly from ledge hang.
	_reset_actor(Vector3(12.0, 0.40, -1.35))
	await _step_frames(2)
	_check(_controller.try_vault_or_mantle(Vector3.FORWARD, true), "Re-catch ledge for drop test")
	await _step_frames(4)
	_character.set_intent(Vector3.ZERO, false, true)
	await _step_frames(3)
	_character.clear_intent()
	_check(_controller.get_state_key() == ShTraversalController.IDLE_KEY
		and receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND) == null,
		"Slide drops cleanly from ledge hang and releases hands")

	_controller.clear_pose_receiver_override()
	ledge.queue_free()
	await _step_frames(2)


func _test_safe_rejections() -> void:
	var low := _add_box("TooLow", Vector3(-6.0, 0.165, -2.0), Vector3(3.0, 0.33, 0.50))
	_reset_actor(Vector3(-6.0, 0.0, -1.05))
	await _step_frames(4)
	var low_offer := _controller.probe_vault_or_mantle(Vector3.FORWARD)
	_check(not low_offer.is_valid() and low_offer.rejection_reason == &"too_low",
		"0.33 m curb rejects with too_low (got=%s)" % low_offer.rejection_reason)
	low.queue_free()

	var tall := _add_box("TooHigh", Vector3(-6.0, 1.2, -2.0), Vector3(3.0, 2.4, 0.60))
	_reset_actor(Vector3(-6.0, 0.0, -1.0))
	await _step_frames(4)
	var tall_offer := _controller.probe_vault_or_mantle(Vector3.FORWARD)
	_check(not tall_offer.is_valid() and (tall_offer.rejection_reason == &"too_high"
		or tall_offer.rejection_reason == &"no_top_surface"),
		"2.40 m wall rejects safely (got=%s)" % tall_offer.rejection_reason)
	tall.queue_free()

	var bar := _add_box("BlockedVaultBar", Vector3(-6.0, 0.45, -2.0), Vector3(3.0, 0.90, 0.55))
	var ceiling := _add_box("LowCeiling", Vector3(-6.0, 1.35, -2.0), Vector3(3.0, 0.30, 2.0))
	_reset_actor(Vector3(-6.0, 0.0, -1.0))
	await _step_frames(4)
	var blocked_offer := _controller.probe_vault_or_mantle(Vector3.FORWARD)
	_check(not blocked_offer.is_valid() and blocked_offer.rejection_reason == &"no_top_clearance",
		"Low ceiling above bar rejects with no_top_clearance (got=%s)" % blocked_offer.rejection_reason)
	bar.queue_free()
	ceiling.queue_free()
	await _step_frames(2)


func _test_station_priority_and_preemption() -> void:
	var station_owner := _MockStationOwner.new()
	station_owner.name = "MockStationOwner"
	_world_root.add_child(station_owner)
	_controller.external_priority_owner_path = _controller.get_path_to(station_owner)

	var bar := _add_box("StationPriorityBar", Vector3(18.0, 0.44, -2.0), Vector3(3.0, 0.88, 0.55))
	_reset_actor(Vector3(18.0, 0.0, -1.0))
	await _step_frames(4)

	station_owner.active = true
	var blocked := _controller.probe_vault_or_mantle(Vector3.FORWARD)
	_check(not blocked.is_valid() and blocked.rejection_reason == &"station_active",
		"Active station blocks adaptive traversal probe")

	station_owner.active = false
	_check(_controller.try_vault_or_mantle(Vector3.FORWARD), "Vault starts when station is inactive")
	station_owner.active = true
	await _step_frames(2)
	_check(_controller.get_state_key() == ShTraversalController.IDLE_KEY
		and _character.is_external_control_active(),
		"Station preemption cancels traversal without clobbering motor external control")
	_character.end_external_control(Vector3.ZERO)
	_controller.external_priority_owner_path = NodePath()
	station_owner.queue_free()
	bar.queue_free()
	await _step_frames(2)


func _test_reset_and_support_loss() -> void:
	var receiver := ShPoseReceiver.new()
	_controller.set_pose_receiver_override(receiver)

	var bar1 := _add_box("CancelBar1", Vector3(24.0, 0.32, -2.0), Vector3(3.0, 0.64, 0.55))
	_reset_actor(Vector3(24.0, 0.0, -1.0))
	await _step_frames(4)
	_check(_controller.try_vault_or_mantle(Vector3.FORWARD), "Vault starts before reset test")
	await _step_frames(3)
	_character.reset_to(Transform3D(Basis.IDENTITY, Vector3(24.0, 0.0, 0.0)))
	await _step_frames(2)
	_check(_controller.get_state_key() == ShTraversalController.IDLE_KEY
		and receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND) == null,
		"Reset mid-vault returns to idle and releases hand locks")
	bar1.queue_free()

	var bar2 := _add_box("CancelBar2", Vector3(24.0, 0.32, -2.0), Vector3(3.0, 0.64, 0.55))
	_reset_actor(Vector3(24.0, 0.0, -1.0))
	await _step_frames(4)
	_check(_controller.try_vault_or_mantle(Vector3.FORWARD), "Vault starts before support-loss test")
	await _step_frames(3)
	bar2.queue_free()
	await _step_frames(3)
	_check(_controller.get_state_key() == ShTraversalController.IDLE_KEY
		and not _character.is_external_control_active()
		and receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND) == null,
		"Freed support mid-vault cancels safely and releases hand locks")
	_controller.clear_pose_receiver_override()
	await _step_frames(2)


func _add_box(node_name: String, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	_world_root.add_child(body)
	return body


func _reset_actor(pos: Vector3) -> void:
	_character.clear_intent()
	_character.reset_to(Transform3D(Basis.IDENTITY, pos))


func _step_frames(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
