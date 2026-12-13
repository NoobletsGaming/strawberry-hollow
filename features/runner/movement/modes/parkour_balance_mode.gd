class_name ParkourBalanceMode
extends RefCounted

static func _commit_balance_entry(
	_actor: ParkourController,
	offer: ParkourStationOffer, support: ParkourStationBalanceSupport
) -> bool:
	if support == null:
		return false
	var progress := ParkourStationEntryMode._balance_entry_progress(_actor, offer.mode, support, offer.contact.actor_position)
	var target := support.get_balance_feet_at(progress)
	if not _actor.try_move_traversal(target):
		return false
	_actor._balance_support = support
	_actor._beam_progress = progress
	_actor._rope_previous_progress = progress
	_actor._beam_direction = 1.0 if (-_actor.global_basis.z).dot(support.get_balance_axis_at(progress)) >= 0.0 else -1.0
	_actor._beam_footing.reset(progress, _actor._beam_direction, support.get_balance_length())
	_actor._rope_guide_bend = null
	_actor.velocity = Vector3.ZERO
	_actor._play_anim("BeamIdle")
	var target_id := ParkourController.ParkourMotionGraph.state_id(
		&"BalanceBeam" if offer.mode == ParkourStationOffer.Mode.BALANCE_BEAM else &"BalanceRope"
	)
	_actor._request_motion_transition_to(target_id)
	return true

static func _try_mount_balance_rope_from_approach(
	_actor: ParkourController,
	wish: Vector3, impact_velocity: float, was_on_floor: bool
) -> bool:
	if wish.length_squared() < 0.16 or (not was_on_floor and impact_velocity > 1.5):
		return false
	if _actor._station_registry == null:
		return false
	var contact := ParkourStationEntryMode.capture_station_contact(_actor,
		ParkourStationContact.Opportunity.ENDPOINT,
		impact_velocity,
		was_on_floor,
		Vector3(wish.x, 0.0, wish.z).normalized()
	)
	var offers: Array[ParkourStationOffer] = []
	for candidate in _actor._station_registry.get_balance_endpoint_capabilities():
		var support := candidate as ParkourStationBalanceSupport
		if support == null or support.get_station_mode() != ParkourStationOffer.Mode.BALANCE_ROPE:
			continue
		for offer in support.make_endpoint_offers(contact):
			if offer != null:
				offers.append(offer)
	var winner := ParkourStationEntryMode.choose_station_offer(_actor, offers)
	return ParkourStationEntryMode.request_station_entry(_actor, winner).accepted if winner != null else false

static func has_balance_footing(_actor: ParkourController) -> bool:
	return _actor.current_state in ["BalanceBeam", "BalanceRope"] and is_instance_valid(_actor._balance_support) \
		and _actor._balance_support.is_available()

static func get_balance_foot_target(_actor: ParkourController, side: int) -> Transform3D:
	var foot := _actor._beam_footing.foot_at(side, Engine.get_physics_interpolation_fraction())
	return _actor._balance_support.get_balance_foot_surface(foot) if is_instance_valid(_actor._balance_support) else Transform3D.IDENTITY

static func _update_balance_rope(_actor: ParkourController, delta: float) -> void:
	if not is_instance_valid(_actor._balance_support) or not _actor._balance_support.is_available() \
		or _actor._balance_support.get_balance_length() <= 0.0:
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN * 1.5)
		return
	_actor._rope_previous_progress = _actor._beam_progress
	var move_input := _actor.chibi_input.move_vec if _actor.chibi_input else Vector2.ZERO
	var wish := Vector3.ZERO
	if move_input.length() > 0.1 and _actor.camera_ctrl != null:
		wish = _actor.camera_ctrl.get_right_xz() * move_input.x - _actor.camera_ctrl.get_forward_xz() * move_input.y
	var axis := _actor._balance_support.get_balance_axis_at(_actor._beam_progress)
	var along := wish.dot(axis)
	var bend := _actor._balance_support.get_balance_bend_at(
		_actor._beam_progress, _actor._balance_support.get_balance_bend_exit_distance()
	)
	var bend_identity := bend.identity if bend != null else -1
	if bend_identity != _actor._rope_guide_bend_identity:
		_actor._rope_guide_bend = bend
		_actor._rope_guide_bend_identity = bend_identity
		if bend != null:
			var entry := bend.start - 0.14 if _actor._beam_direction > 0.0 else bend.end + 0.14
			_actor._rope_guide_axis = _actor._balance_support.get_balance_axis_at(entry)
	if bend != null:
		var guide := wish.dot(_actor._rope_guide_axis)
		if absf(guide) >= absf(along):
			along = guide
	var speed := 0.0
	if absf(along) > 0.12:
		_actor._beam_direction = signf(along)
		speed = clampf(along, -1.0, 1.0) * ParkourController.BALANCE_WALK_SPEED
	var face := axis * _actor._beam_direction
	var yaw := atan2(-face.x, -face.z)
	var turn_angle := absf(angle_difference(_actor.rotation.y, yaw))
	if turn_angle > 0.65:
		if _actor._beam_footing.prepare_turn(_actor._beam_progress):
			_actor.rotation.y = rotate_toward(_actor.rotation.y, yaw, ParkourController.BALANCE_TURN_SPEED * delta)
		speed = 0.0
	else:
		_actor.rotation.y = rotate_toward(_actor.rotation.y, yaw, ParkourController.BALANCE_TURN_SPEED * delta)
	if _actor._beam_footing.is_settling():
		speed = 0.0
	var balance_length := _actor._balance_support.get_balance_length()
	var next := clampf(_actor._beam_progress + speed * delta, 0.0, balance_length)
	if not is_zero_approx(speed) and _actor.try_move_traversal(_actor._balance_support.get_balance_feet_at(next)):
		_actor._beam_progress = next
	_actor._beam_footing.advance(_actor._rope_previous_progress, _actor._beam_progress, delta)
	if not is_equal_approx(_actor._beam_progress, _actor._rope_previous_progress):
		if _actor.anim_ctrl != null:
			_actor.anim_ctrl.set_balance_walk_phase(_actor._beam_footing.walk_phase(), _actor.current_anim_label != "BeamWalk")
		_actor._play_anim("BeamWalk")
		if _actor._beam_progress <= 0.001 or _actor._beam_progress >= balance_length - 0.001:
			_actor.beam_cooldown = 0.35
			_actor.velocity = _actor._balance_support.get_balance_axis_at(_actor._beam_progress) * speed
			_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
	else:
		_actor._play_anim("BeamIdle")

static func get_balance_rope_grip(_actor: ParkourController, side: int) -> Vector4:
	if _actor.current_state != "BalanceRope" or not is_instance_valid(_actor._balance_support):
		return Vector4.ZERO
	var progress := lerpf(_actor._rope_previous_progress, _actor._beam_progress, Engine.get_physics_interpolation_fraction())
	return _actor._balance_support.get_balance_grip(side, _actor._rope_previous_progress, progress, _actor._beam_direction)

static func get_balance_rope_grip_normal(_actor: ParkourController, wrist: Vector3) -> Vector3:
	if not is_instance_valid(_actor._balance_support):
		return _actor.global_basis.x
	return _actor._balance_support.get_balance_grip_normal(wrist, _actor._beam_progress)

static func _update_balance_beam(_actor: ParkourController, delta: float) -> void:
	if not is_instance_valid(_actor._balance_support) or not _actor._balance_support.is_available() \
		or _actor._balance_support.get_balance_length() <= 0.0:
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN * 1.5)
		return
	var axis := _actor._balance_support.get_balance_axis_at(_actor._beam_progress)
	var move_in := _actor.chibi_input.move_vec if _actor.chibi_input else Vector2.ZERO
	var wish := Vector3.ZERO
	if move_in.length() > 0.1 and _actor.camera_ctrl != null:
		wish = _actor.camera_ctrl.get_right_xz() * move_in.x - _actor.camera_ctrl.get_forward_xz() * move_in.y
	var along := clampf(wish.dot(axis), -1.0, 1.0)
	var speed := 0.0
	if absf(along) > 0.12:
		_actor._beam_direction = signf(along)
		speed = along * ParkourController.BALANCE_WALK_SPEED
	var face := axis * _actor._beam_direction
	var yaw := atan2(-face.x, -face.z)
	var turn_angle := absf(angle_difference(_actor.rotation.y, yaw))
	if turn_angle > 0.01:
		# Give the swing foot time to settle, then turn over two fixed contacts.
		var ready := _actor._beam_footing.prepare_turn(_actor._beam_progress) if turn_angle > 0.65 else _actor._beam_footing.is_settled()
		if ready:
			_actor.rotation.y = rotate_toward(_actor.rotation.y, yaw, ParkourController.BALANCE_TURN_SPEED * delta)
		speed = 0.0
	elif _actor._beam_footing.is_settling():
		speed = 0.0

	var previous_progress := _actor._beam_progress
	var balance_length := _actor._balance_support.get_balance_length()
	var next_progress := clampf(_actor._beam_progress + speed * delta, 0.0, balance_length)
	if not _actor.try_move_traversal(_actor._balance_support.get_balance_feet_at(next_progress)):
		speed = 0.0
	else:
		_actor._beam_progress = next_progress
	_actor._beam_footing.advance(previous_progress, _actor._beam_progress, delta)

	if not is_zero_approx(speed):
		if _actor.anim_ctrl != null:
			_actor.anim_ctrl.set_balance_walk_phase(_actor._beam_footing.walk_phase(), _actor.current_anim_label != "BeamWalk")
		_actor._play_anim("BeamWalk")
	else:
		_actor._play_anim("BeamIdle")

	if not is_zero_approx(speed) and (_actor._beam_progress <= 0.05 or _actor._beam_progress >= balance_length - 0.05):
		_actor.beam_cooldown = 0.35
		_actor.velocity = axis * speed
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))

static func _jump_off_beam(_actor: ParkourController) -> void:
	_actor.beam_cooldown = 0.35
	var fwd := (-_actor.global_transform.basis.z).normalized()
	_actor.velocity = fwd * 3.8 + Vector3(0.0, _actor.config.jump_velocity, 0.0)
	if _actor.juice:
		_actor.juice.play_sfx("Jump")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
	ParkourAirMode._start_air_animation(_actor, "JumpStart", ParkourController.JUMP_POSE_DURATION, 0.62)
