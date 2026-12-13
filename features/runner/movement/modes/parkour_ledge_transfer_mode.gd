class_name ParkourLedgeTransferMode
extends RefCounted

static func _ledge_move_direction(_actor: ParkourController, move_input: Vector2) -> Vector3:
	var camera_forward := _actor.camera_ctrl.get_forward_xz() if _actor.camera_ctrl != null else -_actor.global_transform.basis.z
	var camera_right := _actor.camera_ctrl.get_right_xz() if _actor.camera_ctrl != null else _actor.global_transform.basis.x
	return (camera_right * move_input.x - camera_forward * move_input.y).slide(Vector3.UP)

static func _ledge_transfer_hand_separation(_actor: ParkourController) -> float:
	if _actor.pose_mod == null:
		return 0.28
	var offsets := _actor.pose_mod.get_wall_climb_limb_offsets()
	if offsets.size() < 2:
		return 0.28
	return clampf(offsets[0].distance_to(offsets[1]), 0.18, 0.48)

static func _request_ledge_traversal_jump(_actor: ParkourController) -> void:
	var raw_input := _actor.chibi_input.move_vec if _actor.chibi_input != null else Vector2.ZERO
	var upward_request := ParkourAirMode._has_upward_climb_input(_actor, raw_input)
	if upward_request:
		ParkourMantleMode.start_ledge_mantle(_actor)
		return
	if _actor.current_state != "LedgeHang":
		return
	if raw_input.length() >= 0.25 and absf(raw_input.x) < 0.35:
		return
	var blocked_direction := _actor._ledge_transfer.get_blocked_shimmy_direction()
	if blocked_direction.is_zero_approx():
		return
	var direction_sign := signf(blocked_direction.x)
	if absf(raw_input.x) > 0.35 and raw_input.x * direction_sign < -0.28:
		direction_sign = signf(raw_input.x)
		if ParkourLedgeShimmyMode._try_start_shimmy(_actor, direction_sign):
			return
		if _actor.corner_turn_cooldown <= 0.0 and ParkourLedgeCornerMode._try_start_ledge_corner(_actor, direction_sign):
			return
		_actor._ledge_transfer.remember_blocked_shimmy_direction(direction_sign)
		return
	var samples := ParkourLedgeShimmyMode._sample_ledge_shimmy_path(_actor,
		_actor.get_world_3d().direct_space_state, direction_sign,
		_actor.config.ledge_shimmy_speed * _actor.config.ledge_shimmy_step_duration
	)
	if samples.size() >= 2:
		ParkourLedgeShimmyMode._try_start_shimmy(_actor, direction_sign)
		return
	if _actor.corner_turn_cooldown <= 0.0 and ParkourLedgeCornerMode._try_start_ledge_corner(_actor, direction_sign):
		return
	var direction := -_actor.ledge_wall_normal.cross(Vector3.UP).normalized() * direction_sign
	if direction.is_zero_approx():
		return
	var hand_separation := _ledge_transfer_hand_separation(_actor)
	var target := _actor._ledge_transfer.find_best_target(
		_actor, _actor.ledge_edge_point, _actor.ledge_wall_normal, _actor.ledge_support, direction,
		Callable(_actor, "_ledge_feet"), Callable(_actor, "traversal_segment_clear"), hand_separation
	)
	if target.is_empty():
		if _actor.current_state == "LedgeShimmy":
			ParkourLedgeHangMode._hold_current_ledge(_actor)
		return
	if not _actor._ledge_transfer.begin(
		_actor, _actor.ledge_support, _actor.ledge_edge_point, _actor.ledge_wall_normal, _actor.global_position, target, direction,
		direction_sign, hand_separation
	):
		return
	_actor._ledge_transfer.clear_blocked_shimmy_direction()
	_actor.velocity = Vector3.ZERO
	_actor._play_anim("LedgeHang")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeTransfer"))

static func _update_ledge_transfer(_actor: ParkourController, delta: float) -> void:
	var move_input := _actor.chibi_input.move_vec if _actor.chibi_input != null else Vector2.ZERO
	var previous_flight_progress := _actor._ledge_transfer.progress
	var was_committed := _actor._ledge_transfer.committed
	var opposite_held := _actor._ledge_transfer.opposite_launch_input_matches(move_input)
	var opposite_pressed := opposite_held and not _actor._ledge_transfer_opposite_was_held
	if _actor._ledge_transfer.is_in_flight() and opposite_pressed:
		_actor._ledge_transfer.arm_one_hand_catch()
	_actor._ledge_transfer_opposite_was_held = opposite_held
	var result := _actor._ledge_transfer.advance(
		delta, _ledge_move_direction(_actor, move_input), Callable(_actor, "_ledge_feet"),
		Callable(_actor, "traversal_segment_clear")
	)
	var kind: StringName = result.get("kind", &"lost")
	if kind == &"lost" or kind == &"missed":
		ParkourLedgeHangMode._arm_auto_traversal_regrab_suppression(_actor)
		ParkourLedgeHangMode._drop_ledge_traversal(_actor, result.get("velocity", _actor._ledge_transfer.get_airborne_velocity()))
		return
	if kind == &"hold" or kind == &"move":
		var target_feet: Vector3 = result.get("feet", _actor.global_position)
		if not _actor.try_move_traversal(target_feet):
			ParkourLedgeHangMode._drop_ledge_traversal(_actor, _actor._ledge_transfer.get_airborne_velocity())
			return
		if _actor._ledge_transfer.committed:
			_actor.velocity = _actor._ledge_transfer.get_airborne_velocity()
			_actor.rotation.y = _actor._ledge_transfer.get_facing_yaw()
			if _actor.adaptive_grounded_movement and _actor.anim_ctrl != null:
				_update_adaptive_ledge_flight(_actor, was_committed, previous_flight_progress)
		return
	if kind == &"cancel":
		_actor.ledge_edge_point = result["edge"]
		_actor.ledge_wall_normal = result["normal"]
		_actor.ledge_support = result["support"]
		ParkourLedgeHangMode._capture_ledge_local_frame(_actor)
		_actor.velocity = Vector3.ZERO
		if not _actor.try_move_traversal(result["feet"]):
			ParkourLedgeHangMode._drop_ledge_traversal(_actor)
			return
		_actor.shimmy_path_samples.clear()
		_actor._shimmy_returning = false
		_actor._play_anim("LedgeHang")
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeHang"))
		return
	if kind == &"caught":
		_actor.ledge_edge_point = result["edge"]
		_actor.ledge_wall_normal = result["normal"]
		_actor.ledge_support = result["support"]
		_actor.ledge_capsule_pad = 0.0
		ParkourLedgeHangMode._capture_ledge_local_frame(_actor)
		if not _actor.try_move_traversal(result["feet"]):
			ParkourLedgeHangMode._drop_ledge_traversal(_actor, _actor._ledge_transfer.get_airborne_velocity())
			return
		_actor.rotation.y = _actor._ledge_transfer.get_facing_yaw()
		_actor.velocity = Vector3.ZERO
		_actor.ledge_hang_time = 0.0
		_actor.shimmy_path_samples.clear()
		_actor._ledge_catch_snapshot = _actor._ledge_transfer.make_contact_snapshot()
		_actor._ledge_catch_snapshot.phase = &"hang"
		_actor._ledge_catch_snapshot.active = true
		_actor._ledge_catch_snapshot.source_support = _actor.ledge_support
		_actor._ledge_catch_snapshot.source_local_anchor = _actor._ledge_local_edge
		_actor._ledge_catch_snapshot.source_world_anchor = _actor.ledge_edge_point
		_actor._ledge_catch_snapshot.destination_support = _actor.ledge_support
		_actor._ledge_catch_snapshot.destination_local_anchor = _actor._ledge_local_edge
		_actor._ledge_catch_snapshot.destination_world_anchor = _actor.ledge_edge_point
		_actor._ledge_catch_snapshot.progress = 1.0
		_actor._ledge_catch_snapshot.preload_progress = 1.0
		_actor._ledge_catch_snapshot.committed = true
		_actor._ledge_catch_snapshot.catch_hand_count = _actor._ledge_transfer.catch_hand_count
		_actor._ledge_catch_snapshot_time = ParkourController.LEDGE_CATCH_SNAPSHOT_WINDOW
		var catch_hand_count := _actor._ledge_transfer.catch_hand_count
		_actor._ledge_one_hand_horizontal_release_sign = signf(move_input.x) \
			if catch_hand_count == 1 and _actor._ledge_transfer.opposite_launch_input_matches(move_input) else 0.0
		_actor._ledge_catch_settle_time = 0.14 if catch_hand_count == 2 else 0.0
		_play_ledge_catch_animation(_actor)
		if _actor.juice != null:
			_actor.juice.play_sfx("LedgeGrab", 0.03)
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeHang"))

static func _play_ledge_catch_animation(_actor: ParkourController) -> void:
	_actor._adaptive_ledge_entry_duration = 0.0
	if _actor.adaptive_grounded_movement and _actor.anim_ctrl != null \
			and _actor.anim_ctrl.play_adaptive_traversal(&"climb_enter", 0.18, 0.10, 0.74):
		_actor.current_anim_label = "LedgeHang"
		_actor._adaptive_ledge_entry_duration = 0.18
	else:
		_actor._play_anim("LedgeHang")

static func _update_adaptive_ledge_flight(_actor: ParkourController, was_committed: bool, previous_progress: float) -> void:
	var push_end := 0.30
	var progress := _actor._ledge_transfer.progress
	if not was_committed:
		var push_duration := _actor._ledge_transfer.get_flight_duration() * push_end
		_actor.anim_ctrl.play_adaptive_traversal(&"jump_start", push_duration, 0.09, 0.72)
	if progress < push_end:
		return
	if previous_progress < push_end:
		_actor.anim_ctrl.play_adaptive_traversal(&"jump_flight", 0.0, 0.10, 0.10)
	var flight_pose := lerpf(0.10, 0.72, inverse_lerp(push_end, 1.0, progress))
	_actor.anim_ctrl.set_adaptive_traversal_phase(&"jump_flight", flight_pose)
