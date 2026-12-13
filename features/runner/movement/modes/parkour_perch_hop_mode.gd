class_name ParkourPerchHopMode
extends RefCounted

static func _commit_perch_entry(
	_actor: ParkourController,
	offer: ParkourStationOffer, support: ParkourStationPerchSupport
) -> bool:
	if support == null:
		return false
	var target := support.get_perch_attachment_world()
	if not _actor.try_move_traversal(target):
		return false
	_actor._active_perch = support
	_actor._pole_top_pos = target
	_actor._pole_hold_time = 0.0
	_actor.velocity = Vector3.ZERO
	_actor.add_flow_boost(0.08)
	if _actor.juice:
		_actor.juice.trigger_squash(1.12, 0.88)
		_actor.juice.play_sfx("Land")
	_actor._play_anim("PolePerch")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"PolePerch"))
	return true

static func _update_pole_perch(_actor: ParkourController, delta: float) -> void:
	if not is_instance_valid(_actor._active_perch) or not _actor._active_perch.is_available():
		_actor._active_perch = null
		_actor._pole_hop_target = null
		_actor.pole_cooldown = 0.35
		_actor.suppress_auto_roll = true
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN * 1.5)
		return
	_actor._pole_hold_time += delta
	_actor.velocity = Vector3.ZERO
	var move_in := _actor.chibi_input.move_vec if _actor.chibi_input else Vector2.ZERO
	if move_in.length() > 0.25 and _actor.camera_ctrl != null:
		var aim := (_actor.camera_ctrl.get_right_xz() * move_in.x - _actor.camera_ctrl.get_forward_xz() * move_in.y).normalized()
		_actor.rotation.y = lerp_angle(_actor.rotation.y, atan2(-aim.x, -aim.z), 1.0 - exp(-10.0 * delta))

static func _jump_or_hop_off_pole(_actor: ParkourController) -> void:
	var aim_dir := (-_actor.global_transform.basis.z).normalized()
	if _actor.chibi_input != null and _actor.chibi_input.move_vec.length() > 0.2 and _actor.camera_ctrl != null:
		aim_dir = (_actor.camera_ctrl.get_right_xz() * _actor.chibi_input.move_vec.x - _actor.camera_ctrl.get_forward_xz() * _actor.chibi_input.move_vec.y).normalized()

	var best_perch: ParkourStationPerchSupport
	if is_instance_valid(_actor._active_perch) and _actor._active_perch.is_available() \
		and _actor._active_perch.can_hop_from():
		best_perch = _find_best_pole_target(_actor, aim_dir)
	if best_perch != null:
		_actor._pole_hop_start = _actor.global_position
		_actor._pole_hop_source = _actor._active_perch
		_actor._pole_hop_target = best_perch
		_actor._pole_hop_end = best_perch.get_perch_attachment_world()
		_actor._pole_hop_alpha = 0.0
		var dist := _actor._pole_hop_start.distance_to(_actor._pole_hop_end)
		_actor._pole_hop_duration = clampf(dist / 7.2, 0.28, 0.65)
		_actor._pole_hop_arc = clampf(dist * 0.22, 0.45, 1.10)
		var dir := (_actor._pole_hop_end - _actor._pole_hop_start)
		dir.y = 0.0
		if dir.length_squared() > 0.01:
			_actor.rotation.y = atan2(-dir.x, -dir.z)
		_actor.add_flow_boost(0.12)
		if _actor.juice:
			_actor.juice.trigger_squash(0.90, 1.15)
			_actor.juice.play_sfx("Jump")
		_actor._play_action("JumpStart", _actor._pole_hop_duration, 0.055)
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"PoleHop"))
	else:
		_actor.pole_cooldown = 0.35
		_actor.velocity = aim_dir * maxf(_actor.config.base_run_speed, 5.2) + Vector3(0.0, _actor.config.jump_velocity * 1.05, 0.0)
		if _actor.juice:
			_actor.juice.play_sfx("Jump")
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
		ParkourAirMode._start_air_animation(_actor, "JumpStart", ParkourController.JUMP_POSE_DURATION, 0.62)

static func _find_best_pole_target(_actor: ParkourController, aim_dir: Vector3) -> ParkourStationPerchSupport:
	if _actor._station_registry == null:
		return null
	var contact := ParkourStationEntryMode.capture_station_contact(_actor,
		ParkourStationContact.Opportunity.HOP_TARGET, 0.0, false, aim_dir
	)
	var offers: Array[ParkourStationOffer] = []
	for node in _actor._station_registry.get_perch_hop_capabilities():
		var support := node as ParkourStationPerchSupport
		if support == null or not support.can_hop_to() or not support.is_available():
			continue
		var top := support.get_perch_attachment_world()
		var diff := top - _actor._pole_top_pos
		var distance := diff.length()
		if distance < 0.8 or distance > 6.5:
			continue
		var horizontal := Vector3(diff.x, 0.0, diff.z).normalized()
		var alignment := aim_dir.dot(horizontal)
		if alignment < 0.45:
			continue
		var score := alignment * 3.0 - distance * 0.25
		var offer := support.make_hop_offer(contact, score)
		if offer == null:
			continue
		var arc := clampf(_actor.global_position.distance_to(top) * 0.22, 0.45, 1.10)
		if not _actor._traversal_path_clear(_actor._pole_hop_position.bind(_actor.global_position, top, arc)):
			continue
		offers.append(offer)
	var winner := ParkourController.ParkourStationArbitrator.select_winner(offers)
	return winner.support as ParkourStationPerchSupport if winner != null else null

static func _pole_hop_position(_actor: ParkourController, phase: float, start: Vector3, finish: Vector3, arc: float) -> Vector3:
	return start.lerp(finish, phase) + Vector3.UP * (sin(PI * phase) * arc)

static func _update_pole_hop(_actor: ParkourController, delta: float) -> void:
	if not is_instance_valid(_actor._pole_hop_source) or not _actor._pole_hop_source.is_available() \
		or not _actor._pole_hop_source.can_hop_from() \
		or not is_instance_valid(_actor._pole_hop_target) or not _actor._pole_hop_target.is_available() \
		or not _actor._pole_hop_target.can_hop_to():
		_actor._active_perch = null
		_actor._pole_hop_source = null
		_actor._pole_hop_target = null
		_actor.pole_cooldown = 0.35
		_actor.suppress_auto_roll = true
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN * 1.5)
		return
	_actor._pole_hop_alpha = minf(1.0, _actor._pole_hop_alpha + delta / maxf(0.15, _actor._pole_hop_duration))
	if not _actor.try_move_traversal(_pole_hop_position(_actor, _actor._pole_hop_alpha, _actor._pole_hop_start, _actor._pole_hop_end, _actor._pole_hop_arc)):
		_actor._active_perch = null
		_actor._pole_hop_source = null
		_actor._pole_hop_target = null
		_actor.pole_cooldown = 0.35
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN)
		return
	if _actor._pole_hop_alpha >= 1.0:
		_actor._pole_top_pos = _actor._pole_hop_end
		_actor._active_perch = _actor._pole_hop_target
		_actor._pole_hop_target = null
		_actor._pole_hold_time = 0.0
		if _actor.juice:
			_actor.juice.trigger_squash(1.12, 0.88)
			_actor.juice.play_sfx("Land")
		_actor._play_anim("PolePerch")
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"PolePerch"))
