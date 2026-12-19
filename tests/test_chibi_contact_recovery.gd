extends "res://tests/sandboxed_test.gd"

## Exercise contact lifetimes through the live Chibi, station and pose receiver.
## A raised perch can be removed without removing the landing floor below it.

const CHIBI := preload("res://features/character/chibi.tscn")
const INTERACTOR := preload("res://features/stations/core/chibi_station_interactor.gd")
const FEET := [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]

var _checks := 0
var _failures := 0
var _released: Array[StringName] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	current_scene = fixture
	_box(fixture, Vector3(0, -0.5, 0), Vector3(20, 1, 20))
	var perch := _perch(fixture)
	var actor := CHIBI.instantiate() as ShCharacter3D
	fixture.add_child(actor)
	var interactor := INTERACTOR.new()
	actor.add_child(interactor)
	interactor.station_released.connect(func(_mode: ParkourStationOffer.Mode, reason: StringName): _released.append(reason))
	interactor.set_perch_hold_override(true)
	await _ticks(3)
	var presenter := actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.IDLE_AND_SLOPES
	presenter.pose_modifier.use_physics_interpolation = false
	var receiver := presenter.pose_receiver
	_check(receiver != null and interactor.get_pose_receiver() == receiver, "Station uses the live Chibi receiver")

	await _enter(actor, interactor, perch)
	var first := _station_token(receiver, perch)
	_check(first > 0 and interactor.has_active_station(), "Perch acquires station contacts")
	if first == 0:
		await _cleanup(fixture)
		quit(1)
		return

	# Paused physics and presentation must retain the same contact and pose.
	var position_before := actor.global_position
	var target_before := receiver.slot_target(FEET[0]).resolve_world_transform(false)
	paused = true
	for _frame in 8:
		await process_frame
	var frozen := actor.global_position.is_equal_approx(position_before) \
		and receiver.slot_token(FEET[0]) == first \
		and receiver.slot_target(FEET[0]) != null \
		and receiver.slot_target(FEET[0]).resolve_world_transform(false).is_equal_approx(target_before)
	paused = false
	await _ticks(4)
	_check(frozen and _station_token(receiver, perch) == first, "Pause and resume preserve the station contact")

	# Detaching the optional receiver must clear its ownership even while the station stays active.
	interactor.set_pose_receiver(null)
	var detached := _station_token(receiver, perch) == 0 and interactor.has_active_station()
	interactor.clear_pose_receiver_override()
	await _ticks(4)
	var rebound := _station_token(receiver, perch)
	_check(detached and rebound > 0 and rebound != first, "Receiver detach and rebind acquires fresh station contacts")

	# A cancelled target loses ownership immediately. Re-entry must acquire fresh tokens.
	_released.clear()
	var cancelled := interactor.release_active_station(&"cancelled")
	var cleared := _station_token(receiver, perch) == 0
	for _tick in 20:
		await _ticks(1)
		if interactor.has_active_station():
			await _ticks(5)
			break
	var second := _station_token(receiver, perch)
	_check(cancelled and cleared and _released.has(&"cancelled") and second > 0 and second != rebound,
		"Cancellation releases ownership and immediate re-entry acquires fresh contacts")

	# Reset clears the station and both active contacts, then normal ground locking resumes.
	_released.clear()
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(4, 0.12, 0)))
	await _ticks(12)
	var ground := _ground_tokens(receiver)
	_check(not interactor.has_active_station() and _released.has(&"reset") and ground[0] > 0 and ground[1] > 0,
		"Reset releases the station and reacquires ground contacts")

	# Removing the support while planted must release station ownership and allow a fall.
	await _enter(actor, interactor, perch)
	var before_loss := _station_token(receiver, perch)
	_released.clear()
	var body := perch.get_parent()
	body.free()
	await _ticks(3)
	var fell := not actor.is_on_floor() and actor.velocity.y < 0.0
	var no_station := not interactor.has_active_station() and _released.has(&"support_lost")
	await _ticks(45)
	ground = _ground_tokens(receiver)
	_check(before_loss > 0 and no_station and fell and actor.is_on_floor() and ground[0] > 0 and ground[1] > 0,
		"Removing a planted support releases the station, falls and recovers on the floor")

	# Jumping also drops ground contacts; landing permits a new generation.
	var old_ground := ground.duplicate()
	actor.set_intent(Vector3.ZERO, true, false)
	await _ticks(5)
	actor.set_intent(Vector3.ZERO, false, false)
	var airborne := not actor.is_on_floor() and _ground_tokens(receiver) == [0, 0]
	await _ticks(90)
	ground = _ground_tokens(receiver)
	_check(airborne and actor.is_on_floor() and ground[0] > 0 and ground[1] > 0 \
		and ground[0] != old_ground[0] and ground[1] != old_ground[1],
		"Jump releases ground contacts and landing acquires new ones")

	# A new support at the same location must never inherit the removed support's target.
	perch = _perch(fixture)
	await _ticks(3)
	await _enter(actor, interactor, perch)
	var replacement := _station_token(receiver, perch)
	_check(replacement > 0 and replacement != before_loss and interactor.get_active_support() == perch,
		"Replacement support acquires its own station contact")
	await _cleanup(fixture)
	print("=== CHIBI CONTACT RECOVERY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures else 0)


func _enter(actor: ShCharacter3D, interactor: ParkourStationInteractor, perch: ParkourPerchCapability) -> void:
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(4, 0.12, 0)))
	await _ticks(3)
	actor.reset_to(Transform3D(Basis.IDENTITY, perch.get_perch_attachment_world() + Vector3.UP * 0.12))
	actor.velocity = Vector3.DOWN * 2.0
	for _tick in 20:
		await _ticks(1)
		if interactor.has_active_station():
			await _ticks(5)
			return


func _station_token(receiver: ShPoseReceiver, perch: ParkourPerchCapability) -> int:
	if not is_instance_valid(perch):
		return 0
	for slot: StringName in FEET:
		var target := receiver.slot_target(slot)
		if target != null and target.source == ShSupportTarget.Source.STATION \
			and target.get_support() == perch.get_parent():
			return target.token
	return 0


func _ground_tokens(receiver: ShPoseReceiver) -> Array:
	var tokens := []
	for slot: StringName in FEET:
		var target := receiver.slot_target(slot)
		tokens.append(target.token if target != null and target.source == ShSupportTarget.Source.GROUND else 0)
	return tokens


func _box(parent: Node3D, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body


func _perch(parent: Node3D) -> ParkourPerchCapability:
	var body := _box(parent, Vector3(0, 0.3, 0), Vector3(1.6, 0.6, 1.6))
	var perch := ParkourPerchCapability.new()
	perch.position.y = 0.3
	perch.usable_radius = 0.8
	body.add_child(perch)
	return perch


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		await process_frame


func _cleanup(fixture: Node3D) -> void:
	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
