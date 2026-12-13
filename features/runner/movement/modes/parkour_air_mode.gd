class_name ParkourAirMode
extends RefCounted

static func _handle_global_actions(_actor: ParkourController) -> void:
	if _actor.chibi_input == null:
		return
	var hanging_drop_chord := _actor.chibi_input.jump_just_pressed and _can_drop_with_down_jump(_actor)
	var manual_recatch_press := _actor._manual_drop_recatch_active \
		and _actor.current_state == "Locomotion" and _actor.chibi_input.jump_just_pressed and not _actor.is_on_floor()
	if _actor.chibi_input.pickup_just_pressed:
		var pickup := _actor._nearest_pickup()
		if pickup != null:
			pickup.take(_actor, _actor.get_capsule_center())
	if _actor.chibi_input.jump_just_pressed:
		if hanging_drop_chord:
			_begin_manual_drop_recatch(_actor)
			_actor.request_slide_or_roll()
		elif manual_recatch_press:
			_actor._manual_drop_recatch_requested = true
		else:
			request_jump(_actor)
	if _actor.chibi_input.slide_just_pressed and not hanging_drop_chord:
		_actor.request_slide_or_roll()
	if _actor.chibi_input.slide_just_released and _actor.current_state == "Slide" and not _actor._wind_field_slide_latched:
		ParkourSlideMode._try_end_slide(_actor)

static func _can_drop_with_down_jump(_actor: ParkourController) -> bool:
	if _actor.chibi_input == null or _actor.chibi_input.move_vec.y <= 0.65:
		return false
	match _actor.current_state:
		"LedgeHang", "LedgeShimmy", "LedgeCorner":
			return true
		"Climbing":
			return _actor.is_wall_climbing() and _actor._wall_climb.phase in [
				ParkourController.WallClimbMotion.Phase.ATTACH,
				ParkourController.WallClimbMotion.Phase.HOLD,
				ParkourController.WallClimbMotion.Phase.REACH,
				ParkourController.WallClimbMotion.Phase.CORNER,
			]
	return false

static func _begin_manual_drop_recatch(_actor: ParkourController) -> void:
	_actor._manual_drop_recatch_active = true
	_actor._manual_drop_recatch_requested = false
	_actor._manual_drop_source_height = _actor.global_position.y
	var outward := Vector3.ZERO
	match _actor.current_state:
		"LedgeHang", "LedgeShimmy":
			_actor._manual_drop_source_height = _actor.ledge_edge_point.y
			outward = _actor.ledge_wall_normal
		"LedgeCorner":
			_actor._manual_drop_source_height = _actor.ledge_edge_point.y
			outward = _actor.global_basis.z
		"Climbing":
			if _actor.is_wall_climbing():
				_actor._manual_drop_source_height = _actor._wall_climb.get_drop_source_hand_height()
				outward = _actor._wall_climb.frame.z
	_actor._manual_drop_approach = -outward.normalized() if not outward.is_zero_approx() else -_actor.global_basis.z.normalized()

static func _clear_manual_drop_recatch(_actor: ParkourController) -> void:
	_actor._manual_drop_recatch_active = false
	_actor._manual_drop_recatch_requested = false
	_actor._manual_drop_source_height = -INF
	_actor._manual_drop_approach = Vector3.ZERO

static func _manual_drop_max_target_height(_actor: ParkourController) -> float:
	return _actor._manual_drop_source_height - ParkourController.LEDGE_DROP_REGRAB_MIN_DROP

static func _try_manual_drop_recatch(_actor: ParkourController) -> bool:
	var approach := _actor._manual_drop_approach
	if approach.length_squared() <= 0.25:
		approach = _actor._air_wall_approach if not _actor._air_wall_approach.is_zero_approx() else -_actor.global_basis.z
	if _actor.velocity.y < 2.6 and _actor._try_mount_wall(approach, false, false, true):
		return true
	if _actor.velocity.y < 2.4 and ParkourLedgeHangMode.try_grab_ledge(_actor, true):
		return true
	return false

static func request_jump(_actor: ParkourController) -> void:
	# Super-bounce grace window right after trampoline hit
	if _actor.super_bounce_grace_timer > 0.0 and not _actor.super_bounce_active:
		_actor.super_bounce_active = true
		_actor.super_bounce_grace_timer = 0.0
		_actor.velocity.y = _actor.last_trampoline_velocity * _actor.last_trampoline_super_mult
		_actor.bounce_anim_timer = 0.75
		_actor.add_flow_boost(0.18)
		if _actor.juice:
			_actor.juice.trigger_squash(0.84, 1.24)
			_actor.juice.play_sfx("Whee")
			_actor.juice.spawn_super_bounce_wind(_actor.global_position)
		return
	if ParkourScarfMode._consume_scarf_glide_cancel_action(_actor):
		return

	match _actor.current_state:
		"Locomotion":
			if _actor.is_on_floor() or _actor.coyote_timer > 0.0:
				_execute_ground_jump(_actor)
			elif _actor._jump_sequence == ParkourController.JumpSequence.FIRST_JUMP:
				_execute_midair_jump(_actor)
			elif ParkourScarfMode.can_deploy_scarf(_actor):
				ParkourScarfMode._start_scarf_deploy(_actor)
			else:
				_actor.jump_buffer_timer = _actor.config.jump_buffer_duration
		"Slide":
			if ParkourSlideMode._has_headroom(_actor):
				_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
				_execute_ground_jump(_actor)
		"WallRun":
			ParkourWallRunMode._start_wall_kick(_actor)
		"LedgeHang", "LedgeShimmy":
			ParkourLedgeTransferMode._request_ledge_traversal_jump(_actor)
		"LedgeTransfer":
			if _actor._ledge_transfer.launch_input_matches(_actor.chibi_input.move_vec):
				_actor._ledge_transfer.request_two_hand_catch()
		"PolePerch":
			ParkourPerchHopMode._jump_or_hop_off_pole(_actor)
		"BalanceBeam", "BalanceRope":
			ParkourBalanceMode._jump_off_beam(_actor)
		"RopeLine":
			ParkourLineMode._jump_off_rope_line(_actor)
		"ZipLine":
			ParkourLineMode._jump_off_zip_line(_actor)
		"RopeSwing":
			ParkourSwingMode._jump_off_rope_swing(_actor)
		"Climbing":
			if _actor.is_wall_climbing():
				if _actor._wall_climb.get_lateral_gap_catch_hand_count() == 2:
					return
				var move := _actor.chibi_input.move_vec if _actor.chibi_input != null else Vector2.ZERO
				var upward_request := _has_upward_climb_input(_actor, move)
				# A HOLD processes Up + Jump through the regular mantle/reach planner.
				if _actor._wall_climb.is_lateral_gap_flight() \
						or (not upward_request and _actor._wall_climb.has_pending_lateral_gap()) \
						or (upward_request and _actor._wall_climb.phase != ParkourController.WallClimbMotion.Phase.HOLD):
					_actor._request_wall_climb_jump()

static func _has_upward_climb_input(_actor: ParkourController, move: Vector2) -> bool:
	return move.y < -ParkourController.UPWARD_CLIMB_INPUT_THRESHOLD

static func _execute_ground_jump(_actor: ParkourController) -> void:
	_actor._air_wall_approach = -_actor.global_basis.z
	_actor._wall_run_entry_armed = Vector2(_actor.velocity.x, _actor.velocity.z).length() >= _actor.config.wall_run_entry_min_speed
	_actor.jump_buffer_timer = 0.0
	_actor.coyote_timer = 0.0
	_actor._rope_swing_drop_air_control_locked = false
	if _actor.pose_mod != null:
		_actor.pose_mod.clear_rope_swing_landing_bounce()
	_actor._jump_sequence = ParkourController.JumpSequence.FIRST_JUMP
	if _actor.anim_ctrl != null:
		_actor.anim_ctrl.end_running_landing()
	_actor.velocity.y = _actor.config.jump_velocity
	ParkourLocomotionMode._clear_ground_pivot(_actor)
	_actor.add_flow_boost(0.05)
	if _actor.juice:
		_actor.juice.trigger_squash(0.91, 1.13)
		_actor.juice.play_sfx("Jump")
		_actor.juice.spawn_dust(_actor.global_position)
	var rise_duration := clampf(_actor.config.jump_velocity / maxf(_actor.config.gravity, 0.001), 0.12, 0.45)
	_start_air_animation(_actor, "JumpStart", rise_duration, 0.62)

static func _execute_midair_jump(_actor: ParkourController) -> void:
	_actor._jump_sequence = ParkourController.JumpSequence.SECOND_JUMP
	_actor.jump_buffer_timer = 0.0
	if _actor._rope_swing_backflip_landing_pending:
		_actor._rope_swing_backflip_landing_pending = false
		_actor._rope_swing_backflip_landing_time_left = 0.0
	_actor.velocity.y = _actor.config.jump_velocity
	if _actor.juice:
		_actor.juice.trigger_squash(0.91, 1.13)
		_actor.juice.play_sfx("Jump")
		_actor.juice.spawn_dust(_actor.global_position, 0.55)
	var rise_duration := clampf(_actor.config.jump_velocity / maxf(_actor.config.gravity, 0.001), 0.12, 0.45)
	_start_air_animation(_actor, "JumpStart", rise_duration, 0.62)

static func _start_air_animation(_actor: ParkourController, key: String, duration: float, clip_fraction: float = 1.0) -> void:
	_actor._air_anim_timer = duration
	_actor.land_anim_timer = 0.0
	_actor._play_action(key, duration, 0.055, clip_fraction)

static func _play_adaptive_air_beat(
	_actor: ParkourController,
	beat: StringName, label: String, duration: float, start_phase: float = 0.0
) -> bool:
	if not _actor.adaptive_grounded_movement or _actor.anim_ctrl == null \
			or not _actor.anim_ctrl.play_adaptive_traversal(beat, duration, 0.09, start_phase):
		return false
	_actor._air_anim_timer = duration
	_actor.land_anim_timer = 0.0
	_actor.current_anim_label = label
	return true
