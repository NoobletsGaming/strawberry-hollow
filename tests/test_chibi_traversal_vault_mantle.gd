extends "res://tests/sandboxed_test.gd"
## Integration test for Checkpoint 1 (#230):
## - VaultBar_Low: two-hand dive-through Kong Vault (crosses to far side)
## - VaultBar_Med: one-hand Speed Vault (crosses to far side with 1 hand locked)
## - VaultBar_High: two-hand pull-up Mantle (stands on top of bar)
## - LedgeFlat_180: jump-reach Ledge Catch & Hang, then W + Jump climb-up onto top

const GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")

var _checks: int = 0
var _failures: int = 0
var _gym: Node3D
var _player: ChibiPlayer
var _chibi: ShCharacter3D
var _traversal: ShTraversalController
var _station_interactor: Node
var _pose_receiver: ShPoseReceiver


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gym = GYM_SCENE.instantiate() as Node3D
	root.add_child(_gym)
	await _step_frames(5)

	_player = _gym.get_node_or_null("Player") as ChibiPlayer
	_chibi = _player.chibi if _player != null else null
	_traversal = _chibi.get_node_or_null("TraversalController") as ShTraversalController if _chibi != null else null
	_station_interactor = _player.get_node_or_null("StationInteractor") if _player != null else null
	var presenter := _chibi.get_node_or_null("AnimationPresenter") if _chibi != null else null
	_pose_receiver = presenter.get("pose_receiver") as ShPoseReceiver if presenter != null else null

	_check(_chibi != null and _traversal != null, "Rooftop Gym (New Chibi) exposes TraversalController on Chibi")
	_check(_station_interactor != null and not _traversal.external_priority_owner_path.is_empty(),
		"TraversalController is wired with StationInteractor priority owner")
	_check(_pose_receiver != null, "Chibi exposes live #129 ShPoseReceiver")

	if _chibi != null and _traversal != null:
		_player.set_controls_enabled(false)
		await _verify_vault_bar_low_kong()
		await _verify_vault_bar_med_speed()
		await _verify_vault_bar_high_mantle()
		await _verify_zone2_ledge_hang_and_climb()

	print("=== CHIBI TRAVERSAL VAULT/MANTLE/LEDGE (GYM): %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _verify_vault_bar_low_kong() -> void:
	var bar := _gym.get_node_or_null("Zone1_FlowAndSlides/VaultBar_Low") as Node3D
	if not _check(bar != null, "Found VaultBar_Low"):
		return
	_chibi.clear_intent()
	_chibi.reset_to(Transform3D(Basis.IDENTITY, Vector3(bar.global_position.x, 0.0, bar.global_position.z + 1.15)))
	await _step_frames(6)

	var saw_kong := false
	var saw_two_hands := false
	for frame in 55:
		_chibi.set_intent(Vector3.FORWARD, frame >= 4 and frame <= 8, false)
		await physics_frame
		if _traversal.get_active_kind() == ShTraversalOffer.Kind.VAULT_KONG:
			saw_kong = true
			if _pose_receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND) != null \
					and _pose_receiver.slot_target(ShSupportTarget.SLOT_RIGHT_HAND) != null:
				saw_two_hands = true
		if saw_kong and _traversal.get_state_key() == ShTraversalController.IDLE_KEY:
			break
	_chibi.clear_intent()
	await _step_frames(6)

	_check(saw_kong, "VaultBar_Low triggered VAULT_KONG (dive-through donkey kick)")
	_check(saw_two_hands, "VaultBar_Low locked both hands on bar")
	_check(_chibi.global_position.z < bar.global_position.z - 0.55,
		"VaultBar_Low crossed to far side (z=%.2f)" % _chibi.global_position.z)


func _verify_vault_bar_med_speed() -> void:
	var bar := _gym.get_node_or_null("Zone1_FlowAndSlides/VaultBar_Med") as Node3D
	if not _check(bar != null, "Found VaultBar_Med"):
		return
	_chibi.clear_intent()
	_chibi.reset_to(Transform3D(Basis.IDENTITY, Vector3(bar.global_position.x, 0.0, bar.global_position.z + 1.15)))
	await _step_frames(6)

	var saw_speed := false
	var saw_one_hand := false
	for frame in 55:
		_chibi.set_intent(Vector3.FORWARD, frame >= 4 and frame <= 8, false)
		await physics_frame
		if _traversal.get_active_kind() == ShTraversalOffer.Kind.VAULT_SPEED:
			saw_speed = true
			if _pose_receiver.slot_target(ShSupportTarget.SLOT_RIGHT_HAND) != null \
					and _pose_receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND) == null:
				saw_one_hand = true
		if saw_speed and _traversal.get_state_key() == ShTraversalController.IDLE_KEY:
			break
	_chibi.clear_intent()
	await _step_frames(6)

	_check(saw_speed, "VaultBar_Med triggered VAULT_SPEED (1-hand side vault)")
	_check(saw_one_hand, "VaultBar_Med locked only 1 hand")
	_check(_chibi.global_position.z < bar.global_position.z - 0.55,
		"VaultBar_Med crossed to far side (z=%.2f)" % _chibi.global_position.z)


func _verify_vault_bar_high_mantle() -> void:
	var bar := _gym.get_node_or_null("Zone1_FlowAndSlides/VaultBar_High") as Node3D
	if not _check(bar != null, "Found VaultBar_High"):
		return
	_chibi.clear_intent()
	_chibi.reset_to(Transform3D(Basis.IDENTITY, Vector3(bar.global_position.x, 0.0, bar.global_position.z + 1.15)))
	await _step_frames(6)

	var saw_mantle := false
	var saw_two_hands := false
	for frame in 65:
		_chibi.set_intent(Vector3.FORWARD, frame >= 4 and frame <= 8, false)
		await physics_frame
		if _traversal.get_active_kind() == ShTraversalOffer.Kind.MANTLE:
			saw_mantle = true
			if _pose_receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND) != null \
					and _pose_receiver.slot_target(ShSupportTarget.SLOT_RIGHT_HAND) != null:
				saw_two_hands = true
		if saw_mantle and _traversal.get_state_key() == ShTraversalController.IDLE_KEY:
			break
	_chibi.clear_intent()
	await _step_frames(8)

	_check(saw_mantle, "VaultBar_High triggered MANTLE (2-hand pull-up)")
	_check(saw_two_hands, "VaultBar_High locked both hands")
	_check(_chibi.global_position.y > 0.95 and absf(_chibi.global_position.z - bar.global_position.z) < 0.45,
		"Chibi stands on top of VaultBar_High (pos=%s)" % str(_chibi.global_position))


func _verify_zone2_ledge_hang_and_climb() -> void:
	var ledge := _gym.get_node_or_null("Zone2_WallRunAndLedges/LedgeFlat_180") as Node3D
	if not _check(ledge != null, "Found Zone2_WallRunAndLedges/LedgeFlat_180"):
		return
	# Jump toward LedgeFlat_180 from its east (+X) side (top is at y=1.65 m).
	var approach_dir := Vector3.LEFT
	var start_pos := Vector3(ledge.global_position.x + 2.25, 0.0, ledge.global_position.z)
	_chibi.clear_intent()
	_chibi.reset_to(Transform3D(Basis.IDENTITY, start_pos))
	await _step_frames(6)

	var saw_hang := false
	for frame in 60:
		var jump_now := frame >= 3 and frame <= 10
		_chibi.set_intent(approach_dir, jump_now, false)
		await physics_frame
		if _traversal.get_state_key() == ShTraversalController.LEDGE_HANGING_KEY:
			saw_hang = true
			break
	_check(saw_hang, "Jumping toward LedgeFlat_180 catches and hangs (LEDGE_HANG)")
	if not saw_hang:
		return

	# Hold hang briefly, then press forward + Jump to climb onto the ledge top.
	await _step_frames(12)
	var saw_climb := false
	for frame in 60:
		var press_jump := frame >= 1 and frame <= 4
		_chibi.set_intent(approach_dir, press_jump, false)
		await physics_frame
		if _traversal.get_state_key() == ShTraversalController.MANTLING_KEY:
			saw_climb = true
		if saw_climb and _traversal.get_state_key() == ShTraversalController.IDLE_KEY:
			break
	_chibi.clear_intent()
	await _step_frames(6)

	_check(saw_climb, "Pressing W + Jump from LedgeFlat_180 hang climbs up (MANTLE)")
	_check(_chibi.global_position.y > 1.55,
		"Chibi finishes standing on top of LedgeFlat_180 (y=%.2f)" % _chibi.global_position.y)


func _step_frames(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
	return condition
