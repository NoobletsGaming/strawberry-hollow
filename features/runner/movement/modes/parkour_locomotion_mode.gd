class_name ParkourLocomotionMode
extends RefCounted

static func _update_locomotion(_actor: ParkourController, delta: float) -> void:
	var on_floor := _actor.is_on_floor()
	if on_floor:
		_actor._rope_swing_drop_air_control_locked = false
	var move_in := _actor.chibi_input.move_vec if _actor.chibi_input else Vector2.ZERO
	if _actor._manual_drop_recatch_active and move_in.y > 0.0:
		move_in.y = 0.0
	if _actor._rope_swing_drop_air_control_locked and not on_floor:
		move_in = Vector2.ZERO
	var cam_fwd := _actor.camera_ctrl.get_forward_xz() if _actor.camera_ctrl else -_actor.global_transform.basis.z
	var cam_right := _actor.camera_ctrl.get_right_xz() if _actor.camera_ctrl else _actor.global_transform.basis.x
	var wish := cam_right * move_in.x - cam_fwd * move_in.y
	var has_move_input := wish.length_squared() > 1e-4
	var sprinting := on_floor and _actor.chibi_input != null and _actor.chibi_input.sprint_held and has_move_input

	var max_speed := ParkourWindMode._run_speed_limit(_actor, sprinting)
	var prior_horizontal := Vector3(_actor.velocity.x, 0.0, _actor.velocity.z)
	if _actor.adaptive_grounded_movement or _actor._adaptive_ducking:
		_update_adaptive_duck_state(_actor, wish, prior_horizontal, max_speed, on_floor)
		if _actor._adaptive_ducking:
			max_speed = minf(max_speed, _actor.config.base_run_speed)
	var horiz := prior_horizontal
	var scarf_glide_control_velocity := Vector3.ZERO
	var scarf_wind_carry_requested := Vector3.ZERO
	var scarf_wind_carry_direction := Vector3.ZERO
	var glide_open := ParkourScarfMode._scarf_glide_open_amount(_actor)
	if on_floor:
		_actor._scarf_wind_carry_velocity = Vector3.ZERO
		var snap_sprint_speed := sprinting and _can_snap_sprint_speed(_actor, horiz, wish)
		if _actor._wind_field_inside and ParkourWindMode._wind_gust_weight(_actor) > 0.001:
			horiz = _steer_ground_with_wind(_actor, horiz, wish, max_speed, delta, snap_sprint_speed)
		else:
			horiz = _steer_ground(_actor, horiz, wish, max_speed, delta, snap_sprint_speed)
		if sprinting:
			# Keep the environment cap hard while allowing the authored tailwind bonus.
			horiz = horiz.limit_length(_actor.external_walk_speed_cap)
		if glide_open > 0.0:
			ParkourScarfMode._update_scarf_bank(_actor, 0.0, delta, 0.0)
	else:
		if glide_open > 0.0:
			var inside_wind_field := _actor._wind_field_inside
			if inside_wind_field:
				# Separate the previous wind contribution before the normal
				# camera-relative control step, preserving full steer authority.
				horiz -= _actor._scarf_wind_carry_velocity
			var terminal_speed := maxf(_actor.config.scarf_glide_terminal_speed, 0.01)
			var fall_ratio := clampf(maxf(-_actor.velocity.y, 0.0) / terminal_speed, 0.0, _actor.config.scarf_glide_max_drag_ratio)
			var aerodynamic_open := smoothstep(0.0, 1.0, glide_open)
			_actor.velocity.y -= _actor.config.gravity * delta
			_actor.velocity.y += _actor.config.gravity * fall_ratio * aerodynamic_open * delta
			if has_move_input:
				var input_strength := minf(wish.length(), 1.0)
				var target_v := wish.normalized() * _actor.config.scarf_glide_steer_speed * input_strength
				horiz = horiz.move_toward(target_v, _actor.config.scarf_glide_steer_accel * glide_open * delta)
			else:
				horiz = horiz.move_toward(Vector3.ZERO, _actor.config.scarf_glide_coast_decel * maxf(glide_open, 0.10) * delta)
			ParkourScarfMode._update_scarf_bank(_actor, move_in.x, delta, glide_open)

			if inside_wind_field:
				var wind_target := ParkourWindMode._wind_flow_direction(_actor) * ParkourController.WIND_SCARF_GLIDE_MAX_CARRY_SPEED \
					* ParkourWindMode._wind_gust_weight(_actor) * glide_open
				var carry_accel := ParkourController.WIND_SCARF_GLIDE_CARRY_ACCEL
				if wind_target.length_squared() < _actor._scarf_wind_carry_velocity.length_squared():
					carry_accel = ParkourController.WIND_SCARF_GLIDE_RELEASE_ACCEL
				_actor._scarf_wind_carry_velocity = _actor._scarf_wind_carry_velocity.move_toward(
					wind_target, carry_accel * delta
				).limit_length(ParkourController.WIND_SCARF_GLIDE_MAX_CARRY_SPEED)
				_actor._scarf_wind_flow_attribution_velocity = _actor._scarf_wind_carry_velocity
				scarf_glide_control_velocity = horiz
				scarf_wind_carry_requested = _actor._scarf_wind_carry_velocity
				scarf_wind_carry_direction = ParkourWindMode._wind_flow_direction(_actor)
				horiz += _actor._scarf_wind_carry_velocity
		else:
			# Cancelling/stowing stops assistance at once but leaves the horizontal
			# momentum already imparted to ordinary air movement.
			_actor._scarf_wind_carry_velocity = Vector3.ZERO
			_actor.velocity.y -= _actor.config.gravity * delta
			var drift := _actor.wind_velocity * _actor.wind_field.airborne_drift_fraction if _actor._wind_field_inside else Vector3.ZERO
			horiz -= drift
			if has_move_input:
				var target_v := wish * max_speed
				horiz = horiz.move_toward(target_v, _actor.config.ground_accel * _actor.config.air_control * delta)
			else:
				var braking := _actor.config.air_decel * delta
				var braked := horiz.move_toward(Vector3.ZERO, braking)
				if _actor._ledge_drop_coast_time > 0.0:
					var side_speed := horiz.dot(_actor._ledge_drop_coast_axis)
					var coast_speed := move_toward(side_speed, 0.0, braking * ParkourController.LEDGE_DROP_LATERAL_BRAKE_SCALE)
					braked += _actor._ledge_drop_coast_axis * (coast_speed - braked.dot(_actor._ledge_drop_coast_axis))
				horiz = braked
			horiz += drift
			if not drift.is_zero_approx():
				var control_target := wish * max_speed
				var direction := drift.normalized()
				var carried := clampf((horiz - control_target).dot(direction), 0.0, drift.length())
				scarf_wind_carry_direction = direction
				scarf_wind_carry_requested = direction * carried
				scarf_glide_control_velocity = horiz - scarf_wind_carry_requested
	if _actor._adaptive_ducking:
		horiz = horiz.limit_length(ParkourWindMode._adaptive_duck_speed_cap(_actor))

	_actor.velocity.x = horiz.x
	_actor.velocity.z = horiz.z

	if not on_floor:
		# Airborne actions retain their input-facing and wall-kick impulse.
		var facing := horiz if _actor.current_anim_label == "WallKick" and _actor._air_anim_timer > 0.0 else wish
		if facing.length_squared() > 1e-4:
			var target_yaw := atan2(-facing.x, -facing.z)
			_actor.rotation.y = lerp_angle(_actor.rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))

	# Small-curb stair step-up when grounded and moving into a step
	if on_floor and horiz.length() > 0.3:
		_try_step_up(_actor, horiz * delta)

	var vertical_speed_before_slide := _actor.velocity.y
	_actor.move_and_slide()
	var auto_traversal_regrab_suppressed := ParkourLedgeHangMode._tick_auto_traversal_regrab_suppression(_actor)

	var now_falling := not _actor.is_on_floor()
	if not now_falling:
		ParkourAirMode._clear_manual_drop_recatch(_actor)
	if not now_falling and _actor._rope_swing_backflip_active:
		ParkourSwingMode._clear_rope_swing_backflip(_actor, false)
	var actual_velocity := _actor.get_real_velocity()
	if scarf_wind_carry_requested.length_squared() > 1e-6 \
		and not scarf_wind_carry_direction.is_zero_approx():
		# A wall may cancel some or all of the requested drift. Store only the
		# part present in the resolved movement, so next frame cannot subtract an
		# unrealized carry and create an opposite impulse.
		var actual_planar_velocity := Vector3(actual_velocity.x, 0.0, actual_velocity.z)
		var requested_carry_speed := scarf_wind_carry_requested.dot(scarf_wind_carry_direction)
		var realized_carry_speed := maxf(
			(actual_planar_velocity - scarf_glide_control_velocity).dot(scarf_wind_carry_direction),
			0.0
		)
		realized_carry_speed = minf(realized_carry_speed, requested_carry_speed)
		_actor._scarf_wind_carry_velocity = scarf_wind_carry_direction * realized_carry_speed
		_actor._scarf_wind_flow_attribution_velocity = _actor._scarf_wind_carry_velocity
	if not now_falling:
		_actor._jump_sequence = ParkourController.JumpSequence.NONE
		_actor._wall_run_entry_armed = false
		_actor._ledge_drop_coast_time = 0.0
		if ParkourStationEntryMode._try_land_top_station(_actor, vertical_speed_before_slide, on_floor):
			return
		if ParkourBalanceMode._try_mount_balance_rope_from_approach(_actor, wish, vertical_speed_before_slide, on_floor):
			return
	var scarf_glide_was_used := _actor._scarf_glide_used_this_airtime
	_actor.resolved_planar_speed = Vector2(actual_velocity.x, actual_velocity.z).length()
	var planar_speed := _actor.resolved_planar_speed
	var ground_speed := planar_speed
	var ground_motion := Vector3.ZERO
	if not now_falling:
		if not auto_traversal_regrab_suppressed and on_floor \
				and wish.length_squared() > 0.18 and _actor._try_mount_wall(wish, false, true):
			return
		if not on_floor and _actor._landed_on_climbing_lip():
			var landing_heading := _actor._air_wall_approach if not _actor._air_wall_approach.is_zero_approx() else -_actor.global_basis.z
			if _actor._try_mount_wall(landing_heading, false):
				return
		_actor._air_wall_approach = Vector3.ZERO
	if now_falling:
		_clear_ground_pivot(_actor)
	else:
		var relative_ground_velocity := actual_velocity - _actor.get_platform_velocity()
		ground_motion = Vector3(relative_ground_velocity.x, 0.0, relative_ground_velocity.z)
		ground_speed = ground_motion.length()
		_update_ground_heading(_actor, prior_horizontal, ground_motion, wish, delta)

	if now_falling:
		_actor.coyote_timer = maxf(0.0, _actor.coyote_timer - delta)
		_actor.air_time += delta
		_actor.peak_fall_speed = minf(_actor.peak_fall_speed, _actor.velocity.y)
	else:
		_actor.coyote_timer = _actor.config.coyote_time_duration
		_actor.air_time = 0.0
		var dry_scarf_touchdown := false
		if _actor.was_falling and _actor.scarf_glide_phase in [&"deploy", &"glide"]:
			ParkourScarfMode._stow_scarf_glide(_actor)
			dry_scarf_touchdown = ParkourSwimMode.get_active_water(_actor) == null
			_actor.scarf_glide_touchdown = dry_scarf_touchdown
		_actor._scarf_glide_used_this_airtime = false
		_actor._air_anim_timer = 0.0
		_actor.bounce_anim_timer = 0.0
		_actor.super_bounce_active = false
		_actor.super_bounce_grace_timer = 0.0
		if _actor.was_falling:
			var backflip_landing := _actor._rope_swing_backflip_landing_pending
			_actor._rope_swing_backflip_landing_pending = false
			_actor._rope_swing_backflip_landing_time_left = 0.0
			var landing_fall_speed := _actor.peak_fall_speed
			if scarf_glide_was_used:
				landing_fall_speed = minf(vertical_speed_before_slide, 0.0)
			var do_roll := (
				(not _actor.suppress_auto_roll and landing_fall_speed < _actor.config.auto_roll_fall_speed)
				or (landing_fall_speed < _actor.config.roll_min_fall_speed and _actor.roll_buffer_timer > 0.0)
			)
			_actor.suppress_auto_roll = false
			var scarf_run_landing := dry_scarf_touchdown and ground_speed >= ParkourController.SCARF_RUNNING_LANDING_MIN_SPEED
			var landed_with_impact := landing_fall_speed <= -ParkourController.MIN_SOFT_LAND_IMPACT_SPEED
			if do_roll:
				ParkourRollMode._start_land_roll(_actor)
				_actor.peak_fall_speed = 0.0
				_actor.was_falling = false
				return
			if backflip_landing and _actor.jump_buffer_timer <= 0.0 and _actor.pose_mod != null:
				_actor.pose_mod.begin_rope_swing_landing_bounce(ground_motion)
			if _actor.jump_buffer_timer <= 0.0 and (landed_with_impact or scarf_run_landing):
				_actor.land_anim_timer = _actor.config.soft_land_anim_duration
				var seeded_scarf_strike := false
				if ground_speed < 2.2 and not scarf_run_landing:
					_actor._play_action("LandSoft", _actor.land_anim_timer, 0.06)
				elif _actor.anim_ctrl != null:
					if scarf_run_landing and _actor.pose_mod != null:
						var strike_side := _actor.pose_mod.begin_scarf_landing_contact(ground_motion)
						if strike_side >= 0:
							_actor.anim_ctrl.align_ground_strike(strike_side)
							seeded_scarf_strike = true
					var landing_duration := ChibiAnimController.SCARF_RUNNING_LANDING_DURATION \
						if scarf_run_landing else ChibiAnimController.RUNNING_LANDING_DURATION
					_actor.anim_ctrl.begin_running_landing(-landing_fall_speed, landing_duration)
				if _actor.juice and landed_with_impact:
					if ground_speed < 2.2 and not scarf_run_landing:
						_actor.juice.trigger_squash(1.15, 0.85)
					_actor.juice.spawn_dust(_actor.global_position)
					# A scarf strike uses the planted shoe's contact sound.
					if not seeded_scarf_strike:
						_actor.juice.play_sfx("Land")
		_actor.peak_fall_speed = 0.0

	_actor.was_falling = now_falling

	# After checking a vault, give marked surfaces their wall catch before generic ledges.
	if now_falling:
		if _actor._manual_drop_recatch_active:
			if _actor._manual_drop_recatch_requested:
				_actor._manual_drop_recatch_requested = false
				if ParkourAirMode._try_manual_drop_recatch(_actor):
					return
		else:
			if planar_speed > 1.2 and _actor.air_time < 0.55 and _actor.velocity.y > -2.2:
				if ParkourVaultMode._try_start_speed_vault(_actor):
					return
			if wish.length_squared() > 0.08:
				_actor._air_wall_approach = wish.normalized()
			var approach := _actor._air_wall_approach if _actor.air_time < 0.64 and not _actor._air_wall_approach.is_zero_approx() else horiz
			if not auto_traversal_regrab_suppressed and _actor.velocity.y < 2.6 \
					and approach.length_squared() > 0.25 and _actor._wall_climb_cooldown <= 0.0:
				if _actor._try_mount_wall(approach, false):
					return
			if not auto_traversal_regrab_suppressed and _actor.velocity.y < 2.4:
				if ParkourLedgeHangMode.try_grab_ledge(_actor):
					return
			if _actor._wall_run_entry_armed and ParkourWallRunMode._try_start_wall_run(_actor, wish):
				return

	# Buffered jump on touchdown
	if _actor.jump_buffer_timer > 0.0:
		if not now_falling:
			ParkourAirMode._execute_ground_jump(_actor)
			return
		else:
			_actor.jump_buffer_timer = maxf(0.0, _actor.jump_buffer_timer - delta)

	# Flow build / decay
	var flow_scoring_speed := ParkourWindMode._wind_adjusted_flow_speed(_actor, planar_speed, actual_velocity, wish, sprinting)
	if flow_scoring_speed > 3.0:
		_actor.flow_level = clampf(_actor.flow_level + _actor.config.flow_build_rate * delta, 0.0, 1.0)
	elif flow_scoring_speed < 1.2 and not now_falling:
		_actor.flow_level = clampf(_actor.flow_level - _actor.config.flow_decay_rate * delta, 0.0, 1.0)

	# Drive animations
	if now_falling:
		if _actor._swim_recovery_time > 0.0 and _actor.current_anim_label == "Swim" and ParkourSwimMode.get_active_water(_actor) != null and _actor.velocity.y <= 0.0:
			return # Finish the stroke until the nearby bank actually supports her.
		if _actor.bounce_anim_timer > 0.0 and _actor.velocity.y > -1.8:
			_actor._play_anim("BounceAir")
		elif _actor._air_anim_timer > 0.0:
			return
		elif _actor.current_anim_label == "FallFlail" or _should_flail(_actor):
			_actor._play_anim("FallFlail")
		else:
			_actor._play_anim("FallLoop")
	elif _actor.land_anim_timer <= 0.0 or ground_speed >= 2.2 or _actor.current_anim_label != "LandSoft":
		if _actor.anim_ctrl != null:
			_actor.current_anim_label = _actor.anim_ctrl.set_locomotion_gait(
				ground_speed, _actor.config, delta, _actor._swim_controller.get_wade_pose_weight(),
				_actor.adaptive_grounded_movement
			)

	if not now_falling and _actor.anim_ctrl != null:
		var support_normal := _actor.get_floor_normal() if _actor.is_on_floor() else Vector3.UP
		var visual_forward := (-_actor.global_basis.z).slide(support_normal).normalized()
		if _actor.pose_mod != null:
			visual_forward = _actor.pose_mod.get_adaptive_visual_forward()
		var local_travel_direction := Vector2.ZERO
		if _actor.adaptive_grounded_movement and _actor._adaptive_ducking and ground_motion.length() > 0.05 \
			and visual_forward.length_squared() > 0.001:
			var tangent_travel := ground_motion.slide(support_normal).normalized()
			var visual_right := visual_forward.cross(support_normal).normalized()
			local_travel_direction = Vector2(
				tangent_travel.dot(visual_right), -tangent_travel.dot(visual_forward)
			).limit_length(1.0)
		_actor.anim_ctrl.set_adaptive_crouch_animation(
			_actor.adaptive_grounded_movement, _actor._adaptive_ducking, ground_speed,
			local_travel_direction, delta
		)
	elif _actor.anim_ctrl != null:
		_actor.anim_ctrl.set_adaptive_crouch_animation(
			_actor.adaptive_grounded_movement, false, 0.0, Vector2.ZERO, delta
		)

static func _steer_ground(
	_actor: ParkourController,
	horizontal: Vector3, wish: Vector3, max_speed: float, delta: float, sprint_immediate: bool = false
) -> Vector3:
	var input_strength := minf(wish.length(), 1.0)
	if input_strength < 0.01:
		return horizontal.move_toward(Vector3.ZERO, _actor.config.ground_decel * delta)
	var direction := wish.normalized()
	var target_speed := max_speed * input_strength
	var speed := horizontal.length()
	if sprint_immediate and speed < target_speed:
		return direction * target_speed
	if speed > target_speed * 1.01:
		horizontal = horizontal.move_toward(horizontal.normalized() * target_speed, _actor.config.ground_decel * delta)
		speed = horizontal.length()

	# Retain some momentum while steering its direction toward the held input.
	var traction := minf(_actor.config.ground_directional_friction * delta, 1.0)
	horizontal = horizontal.lerp(direction * speed, traction)
	var speed_limit := maxf(horizontal.length(), target_speed)
	return (horizontal + direction * input_strength * _actor.config.ground_accel * delta).limit_length(speed_limit)

static func _can_snap_sprint_speed(_actor: ParkourController, horizontal: Vector3, wish: Vector3) -> bool:
	# Sprint adds speed immediately from rest or along the current heading. A sharp
	# turn keeps the usual ground traction and acceleration response.
	if horizontal.length_squared() <= 0.01:
		return true
	return horizontal.normalized().dot(wish.normalized()) >= 0.98

static func _steer_ground_with_wind(
	_actor: ParkourController,
	horizontal: Vector3, wish: Vector3, max_speed: float, delta: float, sprint_immediate: bool = false
) -> Vector3:
	var flow_direction := ParkourWindMode._wind_flow_direction(_actor)
	var gust_weight := ParkourWindMode._wind_gust_weight(_actor)
	if flow_direction.is_zero_approx() or gust_weight <= 0.001:
		return _steer_ground(_actor, horizontal, wish, max_speed, delta, sprint_immediate)
	var input_strength := minf(wish.length(), 1.0)
	if input_strength <= 0.01:
		var carry_target := flow_direction * ParkourController.WIND_IDLE_CARRY_SPEED * gust_weight
		return _steer_ground_toward_velocity(_actor, horizontal, carry_target, gust_weight, delta)

	var input_direction := wish.normalized()
	var wind_alignment := input_direction.dot(flow_direction)
	var headwind_alignment := maxf(-wind_alignment, 0.0)
	var tailwind_bonus := ParkourWindMode._wind_tailwind_bonus(_actor, max_speed, wind_alignment, input_strength)
	var desired_velocity := input_direction * max_speed * input_strength
	if tailwind_bonus > 0.0:
		desired_velocity += input_direction * tailwind_bonus
	# At the gust peak, a full upwind push settles just 0.8 m/s downwind. The
	# directional term leaves lateral steering intact and keeps the player's facing on input.
	desired_velocity += flow_direction * (max_speed + ParkourController.WIND_MAX_BACKSTEP_SPEED) \
		* gust_weight * headwind_alignment * input_strength
	return _steer_ground_toward_velocity(_actor,
		horizontal, desired_velocity, input_strength, delta, sprint_immediate
	)

static func _steer_ground_toward_velocity(
	_actor: ParkourController,
	horizontal: Vector3, target_velocity: Vector3, acceleration_scale: float, delta: float,
	sprint_immediate: bool = false
) -> Vector3:
	var target_speed := target_velocity.length()
	if target_speed <= 0.001:
		return horizontal.move_toward(Vector3.ZERO, _actor.config.ground_decel * delta)
	var speed := horizontal.length()
	if sprint_immediate and speed < target_speed:
		return target_velocity
	var target_direction := target_velocity / target_speed
	if speed > target_speed * 1.01:
		horizontal = horizontal.move_toward(horizontal.normalized() * target_speed, _actor.config.ground_decel * delta)
		speed = horizontal.length()
	var traction := minf(_actor.config.ground_directional_friction * delta, 1.0)
	horizontal = horizontal.lerp(target_direction * speed, traction)
	var speed_limit := maxf(horizontal.length(), target_speed)
	return (horizontal + target_direction * acceleration_scale * _actor.config.ground_accel * delta).limit_length(speed_limit)

static func _update_ground_heading(_actor: ParkourController, previous: Vector3, travel: Vector3, wish: Vector3, delta: float) -> void:
	var direction := wish.normalized() if wish.length_squared() > 1e-4 else Vector3.ZERO
	if direction == Vector3.ZERO:
		_clear_ground_pivot(_actor)
	elif _actor._ground_pivot_elapsed >= ParkourController.GROUND_PIVOT_DURATION and previous.length_squared() > 2.2 * 2.2 and previous.normalized().dot(direction) < -0.65:
		_actor._ground_pivot_elapsed = 0.0
		var stride_phase := _actor.anim_ctrl.get_ground_phase() if _actor.anim_ctrl != null else 0.0
		_actor.ground_pivot_side = 0 if stride_phase < 0.25 or stride_phase >= 0.75 else 1

	var speed := travel.length()
	var facing := travel
	if _actor._ground_pivot_elapsed < ParkourController.GROUND_PIVOT_DURATION:
		_actor._ground_pivot_elapsed += delta
		var settle := smoothstep(0.015, 0.055, _actor._ground_pivot_elapsed)
		var release := 1.0 - smoothstep(0.10, ParkourController.GROUND_PIVOT_DURATION, _actor._ground_pivot_elapsed)
		_actor.ground_pivot_weight = settle * release * (1.0 - smoothstep(1.4, 4.0, speed))
		facing = direction
	else:
		_actor.ground_pivot_weight = 0.0
		if direction != Vector3.ZERO and _actor.wind_brace_weight <= 0.001:
			facing = direction if speed < 0.25 else travel + direction * minf(speed * 0.4, 1.6)
		elif direction != Vector3.ZERO:
			facing = direction

	if facing.length_squared() > 0.01:
		var target_yaw := atan2(-facing.x, -facing.z)
		_actor.rotation.y = rotate_toward(_actor.rotation.y, target_yaw, deg_to_rad(_actor.config.ground_turn_rate_deg) * delta)

static func _clear_ground_pivot(_actor: ParkourController) -> void:
	_actor._ground_pivot_elapsed = ParkourController.GROUND_PIVOT_DURATION
	_actor.ground_pivot_weight = 0.0

static func _should_flail(_actor: ParkourController) -> bool:
	if _actor.velocity.y >= 0.0 or (_actor.velocity.y >= _actor.config.flail_fall_speed_threshold and _actor.air_time <= _actor.config.flail_air_time_threshold):
		return false
	# Avoid flashing the long-fall pose just before an everyday jump touches down.
	var landing_check := PhysicsRayQueryParameters3D.create(
		_actor.global_position, _actor.global_position + Vector3.DOWN * 0.30, ParkourController.WORLD_MASK, [_actor.get_rid()]
	)
	return _actor.get_world_3d().direct_space_state.intersect_ray(landing_check).is_empty()

static func _try_step_up(_actor: ParkourController, motion: Vector3) -> void:
	if _actor._adaptive_ducking:
		# Use the reduced capsule's actual lift and travel path under a roof.
		_try_step_up_adaptive(_actor, motion)
		return
	var motion_xz := Vector3(motion.x, 0.0, motion.z)
	if motion_xz.length_squared() < 1e-6:
		return
	if not _actor.test_move(_actor.global_transform, motion_xz):
		return
	var raised := _actor.global_transform
	raised.origin.y += _actor.config.max_step_height
	if _actor.test_move(raised, motion_xz):
		return
	var space := _actor.get_world_3d().direct_space_state
	var probe := _actor.global_position + motion_xz.normalized() * (_actor.config.capsule_radius + 0.08)
	var q := PhysicsRayQueryParameters3D.create(
		probe + Vector3.UP * _actor.config.max_step_height,
		probe - Vector3.UP * 0.05,
		ParkourController.WORLD_MASK, [_actor.get_rid()]
	)
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.75:
		var step_h: float = (hit["position"] as Vector3).y - _actor.global_position.y
		if step_h > 0.02 and step_h <= _actor.config.max_step_height:
			_actor.try_move_traversal(_actor.global_position + Vector3.UP * step_h)

static func _try_step_up_adaptive(_actor: ParkourController, motion: Vector3) -> void:
	var motion_xz := Vector3(motion.x, 0.0, motion.z)
	if motion_xz.length_squared() < 1e-6 or not _actor.test_move(_actor.global_transform, motion_xz):
		return
	var max_step := maxf(_actor.config.max_step_height, 0.0)
	if max_step <= 0.0:
		return
	var direction := motion_xz.normalized()
	var active_capsule := _actor.collision_shape.shape as CapsuleShape3D if _actor.collision_shape != null else null
	for candidate: Dictionary in _adaptive_step_candidates(_actor,
		direction, max_step, motion_xz.length() + _actor.config.capsule_radius + 0.02
	):
		if not _adaptive_step_path_clear(_actor,
			direction, candidate, motion_xz, active_capsule
		):
			continue
		_actor.try_move_traversal(_actor.global_position + Vector3.UP * float(candidate["step_h"]))
		return

static func _adaptive_step_candidates(
	_actor: ParkourController,
	direction: Vector3, max_step: float, min_probe_distance: float = 0.0
) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	var space := _actor.get_world_3d().direct_space_state
	var max_walkable_y := cos(deg_to_rad(_actor.config.walkable_floor_angle_deg))
	var probe_distances: Array[float] = [
		_actor.config.capsule_radius + 0.04,
		_actor.config.capsule_radius + 0.14,
		_actor.config.capsule_radius + 0.24,
	]
	if min_probe_distance > _actor.config.capsule_radius + 0.24:
		probe_distances.append(min_probe_distance)
	for probe_distance: float in probe_distances:
		var probe := _actor.global_position + direction * probe_distance
		var ray := PhysicsRayQueryParameters3D.create(
			probe + Vector3.UP * (max_step + 0.05),
			probe - Vector3.UP * 0.08,
			ParkourController.WORLD_MASK, [_actor.get_rid()]
		)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var normal: Vector3 = hit["normal"]
		if normal.dot(Vector3.UP) + 0.001 < max_walkable_y:
			continue
		var support: Vector3 = hit["position"]
		var step_h := support.y - _actor.global_position.y
		if step_h <= 0.02 or step_h > max_step + 0.005:
			continue
		candidates.append({
			"probe_distance": probe_distance,
			"support": support,
			"step_h": step_h,
		})
	return candidates

static func _adaptive_step_path_clear(
	_actor: ParkourController,
	direction: Vector3, candidate: Dictionary, motion_xz: Vector3,
	capsule: CapsuleShape3D = null
) -> bool:
	var active_capsule := capsule
	if active_capsule == null and _actor.collision_shape != null:
		active_capsule = _actor.collision_shape.shape as CapsuleShape3D
	if active_capsule == null:
		return false
	var step_h := float(candidate["step_h"])
	var probe_distance := float(candidate["probe_distance"])
	var support: Vector3 = candidate["support"]
	var lift_target := _actor.global_position + Vector3.UP * step_h
	if not bool(_adaptive_capsule_sweep(_actor, active_capsule, _actor.global_position, lift_target - _actor.global_position).get("clear", false)):
		return false
	var travel_target := lift_target + motion_xz
	if not bool(_adaptive_capsule_sweep(_actor, active_capsule, lift_target, motion_xz).get("clear", false)):
		return false
	var probe_xz := _actor.global_position + direction * probe_distance
	var landing_target := Vector3(probe_xz.x, support.y, probe_xz.z)
	return bool(_adaptive_capsule_sweep(_actor,
		active_capsule, travel_target, landing_target - travel_target
	).get("clear", false))

static func _update_adaptive_duck_state(
	_actor: ParkourController,
	wish: Vector3, prior_horizontal: Vector3, max_speed: float, on_floor: bool
) -> void:
	var active_capsule := _actor.collision_shape.shape as CapsuleShape3D if _actor.collision_shape != null else null
	var reduced_capsule_active := active_capsule != null \
		and active_capsule.height < _actor._standing_clearance.height - 0.001
	if not _actor.adaptive_grounded_movement and not _actor._adaptive_ducking and not reduced_capsule_active:
		return
	if not _actor._adaptive_ducking and not reduced_capsule_active \
		and (not on_floor or (wish.length_squared() <= 0.0001 and not _actor._adaptive_reset_check_pending)):
		return
	var probe_motion := Vector3.ZERO
	if on_floor and wish.length_squared() > 0.0001:
		var input_strength := minf(wish.length(), 1.0)
		var predicted_speed := maxf(prior_horizontal.length(), max_speed * input_strength)
		var probe_distance := clampf(predicted_speed * 0.16, ParkourController.ADAPTIVE_DUCK_PROBE_MIN, ParkourController.ADAPTIVE_DUCK_PROBE_MAX)
		probe_motion = wish.normalized() * probe_distance
		var platform_motion := _actor.get_platform_velocity()
		platform_motion.y = 0.0
		probe_motion += platform_motion * 0.16
		probe_motion = probe_motion.limit_length(ParkourController.ADAPTIVE_DUCK_PROBE_MAX)

	var standing_result := _adaptive_capsule_sweep(_actor,
		_actor._standing_clearance, _actor.global_position, probe_motion
	)
	var obstruction_normal: Vector3 = standing_result.get("normal", Vector3.ZERO)
	var overhead_blocked: bool = not bool(standing_result.get("clear", false)) \
		and (obstruction_normal.dot(Vector3.DOWN) > 0.20 or _adaptive_overhead_obstructs(_actor, probe_motion))
	var should_duck := _actor.adaptive_grounded_movement and on_floor and overhead_blocked \
		and _adaptive_duck_route_clear(_actor, probe_motion)
	_actor._adaptive_reset_check_pending = false
	if should_duck:
		_actor._adaptive_ducking = true
		_actor._set_capsule_height(_actor._adaptive_duck_clearance.height)
		return
	if (_actor._adaptive_ducking or reduced_capsule_active) \
		and _adaptive_capsule_fits_at(_actor, _actor.global_position, _actor._standing_clearance):
		_actor._adaptive_ducking = false
		_actor._set_capsule_height(_actor.config.capsule_height)

static func _adaptive_duck_route_clear(_actor: ParkourController, motion: Vector3) -> bool:
	var direct_clear := bool(
		_adaptive_capsule_sweep(_actor, _actor._adaptive_duck_clearance, _actor.global_position, motion).get("clear", false)
	)
	if direct_clear:
		return _adaptive_support_path_clear(_actor, motion)
	var motion_xz := Vector3(motion.x, 0.0, motion.z)
	if motion_xz.length_squared() < 0.0001:
		return false
	var direction := motion_xz.normalized()
	var landing_probe_distance := motion_xz.length() + _actor._adaptive_duck_clearance.radius + 0.02
	for candidate: Dictionary in _adaptive_step_candidates(_actor,
		direction, maxf(_actor.config.max_step_height, 0.0), landing_probe_distance
	):
		if not _adaptive_step_path_clear(_actor,
			direction, candidate, motion_xz, _actor._adaptive_duck_clearance
		):
			continue
		var support_distance := float(candidate["probe_distance"])
		if _adaptive_support_path_clear(_actor, direction * support_distance):
			return true
	return false

static func _adaptive_overhead_obstructs(_actor: ParkourController, motion: Vector3) -> bool:
	if _actor.collision_shape == null or not _actor.collision_shape.shape is CapsuleShape3D:
		return false
	var active_capsule := _actor.collision_shape.shape as CapsuleShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	_actor._traversal_capsule.radius = maxf(
		_actor._adaptive_overhead_clearance.radius - ParkourController.TRAVERSAL_CONTACT_SLOP, 0.01
	)
	_actor._traversal_capsule.height = maxf(
		_actor._adaptive_overhead_clearance.height - ParkourController.TRAVERSAL_CONTACT_SLOP * 2.0,
		_actor._traversal_capsule.radius * 2.0
	)
	query.shape = _actor._traversal_capsule
	query.collision_mask = _actor.collision_mask
	query.exclude = [_actor.get_rid()]
	var query_basis := _actor.collision_shape.global_basis
	var center_offset := _actor.collision_shape.global_position - _actor.global_position
	var clearance_center_y := (
		_actor._standing_clearance.height + _actor._adaptive_duck_clearance.height
	) * 0.5
	center_offset += query_basis.y.normalized() * (clearance_center_y - active_capsule.height * 0.5)
	var space := _actor.get_world_3d().direct_space_state
	var sample_count := maxi(1, ceili(motion.length() / 0.06))
	for sample_index in range(sample_count + 1):
		var point := _actor.global_position + motion * (float(sample_index) / float(sample_count))
		query.transform = Transform3D(query_basis, point + center_offset)
		if not space.intersect_shape(query, 1).is_empty():
			return true
	return false

static func _adaptive_support_path_clear(_actor: ParkourController, motion: Vector3) -> bool:
	var distance := motion.length()
	var sample_count := maxi(1, ceili(distance / ParkourController.ADAPTIVE_SUPPORT_SAMPLE_SPACING))
	var previous_support_y := _actor.global_position.y
	var max_walkable_y := cos(deg_to_rad(_actor.config.walkable_floor_angle_deg))
	var max_step := maxf(_actor.config.max_step_height, 0.0) + 0.02
	for sample_index in range(sample_count + 1):
		var point := _actor.global_position + motion * (float(sample_index) / float(sample_count))
		var ray_from := point + Vector3.UP * (max_step + 0.06)
		var ray_to := point - Vector3.UP * (max_step + 0.12)
		var ray := PhysicsRayQueryParameters3D.create(ray_from, ray_to, ParkourController.WORLD_MASK, [_actor.get_rid()])
		var hit := _actor.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return false
		var normal: Vector3 = hit["normal"]
		if normal.dot(Vector3.UP) + 0.001 < max_walkable_y:
			return false
		var support: Vector3 = hit["position"]
		if sample_index > 0 and absf(support.y - previous_support_y) > max_step:
			return false
		previous_support_y = support.y
	return true

static func _adaptive_capsule_fits_at(_actor: ParkourController, feet_position: Vector3, capsule: CapsuleShape3D) -> bool:
	return bool(_adaptive_capsule_sweep(_actor, capsule, feet_position, Vector3.ZERO).get("clear", false))

static func _adaptive_capsule_sweep(
	_actor: ParkourController,
	capsule: CapsuleShape3D, from_feet: Vector3, motion: Vector3
) -> Dictionary:
	if _actor.collision_shape == null or capsule == null:
		return {"clear": false, "normal": Vector3.ZERO}
	var query := PhysicsShapeQueryParameters3D.new()
	_actor._traversal_capsule.radius = maxf(capsule.radius - ParkourController.TRAVERSAL_CONTACT_SLOP, 0.01)
	_actor._traversal_capsule.height = maxf(
		capsule.height - ParkourController.TRAVERSAL_CONTACT_SLOP * 2.0, _actor._traversal_capsule.radius * 2.0
	)
	query.shape = _actor._traversal_capsule
	query.collision_mask = _actor.collision_mask
	query.exclude = [_actor.get_rid()]
	var active_capsule := _actor.collision_shape.shape as CapsuleShape3D
	var center_offset := _actor.collision_shape.global_position - _actor.global_position
	if active_capsule != null:
		center_offset += _actor.collision_shape.global_basis.y.normalized() \
			* (capsule.height - active_capsule.height) * 0.5
	var query_basis := _actor.collision_shape.global_basis
	query.transform = Transform3D(query_basis, from_feet + center_offset)
	var space := _actor.get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		var current_contact := space.get_rest_info(query)
		return {"clear": false, "normal": current_contact.get("normal", Vector3.ZERO)}
	if motion.length_squared() > 0.00000001:
		query.motion = motion
		var travel := space.cast_motion(query)
		query.motion = Vector3.ZERO
		if travel.size() != 2 or travel[0] < 0.999:
			var collision_fraction := float(travel[1]) if travel.size() == 2 else 0.0
			var contact_origin := from_feet + center_offset + motion * collision_fraction
			var contact_transform := Transform3D(query_basis, contact_origin + motion.normalized() * 0.004)
			query.transform = contact_transform
			var contact := space.get_rest_info(query)
			return {"clear": false, "normal": contact.get("normal", Vector3.ZERO)}
	query.transform = Transform3D(query_basis, from_feet + motion + center_offset)
	if not space.intersect_shape(query, 1).is_empty():
		var end_contact := space.get_rest_info(query)
		return {"clear": false, "normal": end_contact.get("normal", Vector3.ZERO)}
	return {"clear": true, "normal": Vector3.ZERO}
