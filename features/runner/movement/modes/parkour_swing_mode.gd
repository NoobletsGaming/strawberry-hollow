class_name ParkourSwingMode
extends RefCounted

static func _commit_swing_entry(
	_actor: ParkourController,
	offer: ParkourStationOffer, support: ParkourStationSwingSupport
) -> bool:
	if support == null:
		return false
	var plan := support.make_swing_entry_plan(offer.contact)
	if not plan.valid or not _actor.traversal_segment_clear(_actor.global_position, plan.target_feet):
		return false
	_actor._active_swing = support
	_actor._swing_anchor = plan.anchor
	_actor._swing_length = plan.length
	_actor._swing_max_angle = plan.max_angle
	_actor._swing_plane_fwd = plan.plane_forward
	_actor._swing_angle = plan.angle
	_actor._swing_pump_accel = plan.pump_accel
	_actor._swing_launch_boost_up = plan.launch_boost_up
	_actor._swing_time = 0.0
	_actor._swing_entry_offset = plan.entry_offset
	_actor._swing_ang_vel = plan.angular_velocity
	_actor.velocity = Vector3.ZERO
	support.set_swing_ridden(true)
	support.set_swing_ridden_pose(plan.connector, _actor._swing_plane_fwd)
	_actor.add_flow_boost(0.10)
	if _actor.juice:
		_actor.juice.play_sfx("LedgeGrab")
	_actor._play_anim("RopeSwing")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"RopeSwing"))
	return true

static func _update_rope_swing(_actor: ParkourController, delta: float) -> void:
	if not is_instance_valid(_actor._active_swing) or not _actor._active_swing.is_available():
		_release_rope_swing(_actor)
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN * 1.5)
		return
	var move_in := _actor.chibi_input.move_vec if _actor.chibi_input else Vector2.ZERO
	var cam_fwd := _actor.camera_ctrl.get_forward_xz() if _actor.camera_ctrl else _actor._swing_plane_fwd
	var cam_right := _actor.camera_ctrl.get_right_xz() if _actor.camera_ctrl else _actor._swing_plane_fwd.cross(Vector3.UP).normalized()
	var wish := cam_right * move_in.x - cam_fwd * move_in.y
	var pump_in := clampf(wish.dot(_actor._swing_plane_fwd), -1.0, 1.0)
	var plane_right := _actor._swing_plane_fwd.cross(Vector3.UP).normalized()
	var steer_in := clampf(wish.dot(plane_right), -1.0, 1.0)
	_actor._swing_plane_fwd = _actor._swing_plane_fwd.rotated(Vector3.UP, deg_to_rad(-steer_in * 55.0 * delta)).normalized()

	var res := ParkourController.ParkourSwingSolver.advance(
		delta, _actor._swing_angle, _actor._swing_ang_vel, _actor._swing_length, pump_in, _actor._swing_pump_accel, _actor._swing_max_angle
	)
	_actor._swing_angle = res.x
	_actor._swing_ang_vel = res.y
	_actor._swing_time += delta

	var rope_dir := _actor._swing_plane_fwd * sin(_actor._swing_angle) - Vector3.UP * cos(_actor._swing_angle)
	var lean := _actor._swing_angle + 0.42 + (pump_in * (0.14 if pump_in >= 0.0 else 0.07))
	var knot := _actor._swing_anchor + rope_dir * _actor._swing_length
	var entering := _actor._swing_time < 0.08
	if entering:
		knot += _actor._swing_entry_offset * (1.0 - smoothstep(0.0, 0.08, _actor._swing_time))
	var target_feet := ParkourController.ParkourSwingSolver.feet_at(_actor._swing_plane_fwd, knot, lean)
	if entering:
		target_feet = _actor.global_position.lerp(target_feet, 1.0 - exp(-32.0 * delta))
	if not _actor.try_move_traversal(target_feet):
		_release_rope_swing(_actor)
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN)
		return
	_actor.rotation.y = lerp_angle(_actor.rotation.y, atan2(-_actor._swing_plane_fwd.x, -_actor._swing_plane_fwd.z), 1.0 - exp(-24.0 * delta))
	if _actor.visual_pivot != null:
		_actor.visual_pivot.rotation = Vector3(lean, 0.0, 0.0)

	if pump_in > 0.25:
		_actor._play_anim("RopeSwingFwd")
	elif pump_in < -0.25:
		_actor._play_anim("RopeSwingBack")
	else:
		_actor._play_anim("RopeSwing")

	_actor._active_swing.set_swing_ridden_pose(knot, _actor._swing_plane_fwd)

static func get_rope_swing_grip_weight(_actor: ParkourController) -> float:
	return smoothstep(0.03, 0.13, _actor._swing_time) if _actor.current_state == "RopeSwing" else 0.0

static func get_rope_swing_pump_sample(_actor: ParkourController) -> Vector2:
	if _actor.current_state != "RopeSwing":
		return Vector2.ZERO
	var angle_unit := clampf(_actor._swing_angle / maxf(_actor._swing_max_angle, 0.1), -1.0, 1.0)
	var natural_frequency := sqrt(9.8 / maxf(_actor._swing_length, 0.8))
	var peak_speed := maxf(0.35, natural_frequency * maxf(_actor._swing_max_angle, 0.25))
	var speed_unit := clampf(_actor._swing_ang_vel / peak_speed, -1.0, 1.0)
	return Vector2(angle_unit, speed_unit)

static func get_rope_swing_hand_target(_actor: ParkourController, side: int) -> Vector3:
	if not is_instance_valid(_actor._active_swing):
		return Vector3.INF
	return _actor._active_swing.get_swing_hand_grip_world(side)

static func get_rope_swing_backflip_progress(_actor: ParkourController) -> float:
	if not _actor._rope_swing_backflip_active:
		return -1.0
	return clampf(_actor._rope_swing_backflip_elapsed / ParkourController.ROPE_SWING_BACKFLIP_DURATION, 0.0, 1.0)

static func _release_rope_swing(_actor: ParkourController) -> void:
	if is_instance_valid(_actor._active_swing):
		_actor._active_swing.set_swing_ridden(false)
	_actor._active_swing = null
	_actor.swing_cooldown = 0.45
	_actor.suppress_auto_roll = true

static func _jump_off_rope_swing(_actor: ParkourController) -> void:
	var has_forward_input := _has_rope_swing_forward_input(_actor)
	var do_backflip := has_forward_input and _is_rope_swing_backflip_release_eligible(_actor)
	var do_jump_boost := has_forward_input and _is_rope_swing_low_jump_release(_actor)
	_actor._rope_swing_drop_air_control_locked = not do_backflip and not do_jump_boost
	var release_pose := _actor.visual_pivot.transform if do_backflip and _actor.visual_pivot != null else _actor._visual_rest_transform
	_release_rope_swing(_actor)
	var tangent := _actor._swing_plane_fwd * cos(_actor._swing_angle) + Vector3.UP * sin(_actor._swing_angle)
	var lin_vel := tangent * (_actor._swing_ang_vel * _actor._swing_length)
	_actor.velocity = lin_vel
	if do_jump_boost:
		_actor.velocity.y += _actor._swing_launch_boost_up
	elif _actor._rope_swing_drop_air_control_locked:
		_actor.velocity.y = minf(_actor.velocity.y, 0.0)
	if _actor.juice:
		_actor.juice.play_sfx("Whee")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
	if do_backflip:
		_start_rope_swing_backflip(_actor, release_pose)
	elif do_jump_boost:
		ParkourAirMode._start_air_animation(_actor, "JumpStart", ParkourController.JUMP_POSE_DURATION, 0.62)

static func _has_rope_swing_forward_input(_actor: ParkourController) -> bool:
	return _actor.chibi_input != null \
		and _actor.chibi_input.move_vec.y < -ParkourController.ROPE_SWING_FORWARD_INPUT_DEADZONE

static func _is_rope_swing_low_jump_release(_actor: ParkourController) -> bool:
	var full_arc := ParkourController.ParkourSwingSolver.maximum_arc(_actor._swing_max_angle)
	if absf(_actor._swing_angle) >= full_arc * ParkourController.ROPE_SWING_BACKFLIP_ARC_RATIO:
		return false
	var rising_away_from_bottom := _actor._swing_angle * _actor._swing_ang_vel > 0.0
	var near_bottom_touch_release := absf(_actor._swing_angle) < deg_to_rad(10.0)
	return rising_away_from_bottom or near_bottom_touch_release

static func _is_rope_swing_backflip_release_eligible(_actor: ParkourController) -> bool:
	var full_arc := ParkourController.ParkourSwingSolver.maximum_arc(_actor._swing_max_angle)
	var arc_ratio := absf(_actor._swing_angle) / maxf(full_arc, 0.1)
	if arc_ratio < ParkourController.ROPE_SWING_BACKFLIP_ARC_RATIO \
		or arc_ratio >= ParkourController.ROPE_SWING_BACKFLIP_ARC_MAX_RATIO:
		return false
	var angular_speed := absf(_actor._swing_ang_vel)
	var rising_away_from_bottom := _actor._swing_angle * _actor._swing_ang_vel > 0.0
	return rising_away_from_bottom \
		and angular_speed >= ParkourController.ROPE_SWING_BACKFLIP_RISING_MIN_ANGULAR_SPEED \
		and angular_speed <= ParkourController.ROPE_SWING_BACKFLIP_RISING_MAX_ANGULAR_SPEED

static func _start_rope_swing_backflip(_actor: ParkourController, release_pose: Transform3D) -> void:
	if _actor.visual_pivot == null:
		return
	_actor._rope_swing_backflip_active = true
	_actor._rope_swing_backflip_elapsed = 0.0
	_actor._rope_swing_backflip_landing_pending = true
	_actor._rope_swing_backflip_landing_time_left = ParkourController.ROPE_SWING_BACKFLIP_LANDING_WINDOW
	var release_rotation := (_actor._visual_rest_transform.basis.inverse() * release_pose.basis).orthonormalized()
	_actor._rope_swing_backflip_release_pitch = atan2(release_rotation.y.z, release_rotation.y.y)
	var turn_direction := -1.0 if _actor._swing_ang_vel < 0.0 else 1.0
	_actor._rope_swing_backflip_target_pitch = turn_direction * TAU
	var remaining_turn := absf(_actor._rope_swing_backflip_target_pitch - _actor._rope_swing_backflip_release_pitch)
	_actor._rope_swing_backflip_initial_turn_slope = clampf(
		0.60 * absf(_actor._swing_ang_vel) * ParkourController.ROPE_SWING_BACKFLIP_DURATION / maxf(remaining_turn, 0.1),
		0.0,
		ParkourController.ROPE_SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE
	)
	var center := Vector3.UP * _actor.config.capsule_height * 0.5
	_actor._rope_swing_backflip_start_center = release_pose * center
	_set_rope_swing_backflip_pose(_actor, 0.0)

static func _update_rope_swing_backflip(_actor: ParkourController, delta: float) -> void:
	if not _actor._rope_swing_backflip_active:
		return
	if _actor.current_state != "Locomotion" or _actor.visual_pivot == null:
		_clear_rope_swing_backflip(_actor)
		return
	if _actor.is_on_floor():
		_clear_rope_swing_backflip(_actor, false)
		return
	_actor._rope_swing_backflip_elapsed += delta
	var progress := get_rope_swing_backflip_progress(_actor)
	_set_rope_swing_backflip_pose(_actor, progress)
	if progress >= 1.0:
		_clear_rope_swing_backflip(_actor, false)
		# A full airborne turn counts as the first jump in the sequence.
		_actor._jump_sequence = ParkourController.JumpSequence.FIRST_JUMP

static func _set_rope_swing_backflip_pose(_actor: ParkourController, progress: float) -> void:
	var t := clampf(progress, 0.0, 1.0)
	var angle := lerpf(
		_actor._rope_swing_backflip_release_pitch,
		_actor._rope_swing_backflip_target_pitch,
		_rope_swing_backflip_turn_progress(t, _actor._rope_swing_backflip_initial_turn_slope)
	)
	var flip_basis := _actor._visual_rest_transform.basis * Basis(Vector3.RIGHT, angle)
	var center := Vector3.UP * _actor.config.capsule_height * 0.5
	var rest_center := _actor._visual_rest_transform * center
	var turn_center := _actor._rope_swing_backflip_start_center.lerp(rest_center, smoothstep(0.0, 1.0, t))
	_actor.visual_pivot.transform = Transform3D(flip_basis, turn_center - flip_basis * center)

static func _clear_rope_swing_backflip(_actor: ParkourController, clear_landing_pending: bool = true) -> void:
	_actor._rope_swing_backflip_active = false
	_actor._rope_swing_backflip_elapsed = 0.0
	_actor._rope_swing_backflip_release_pitch = 0.0
	_actor._rope_swing_backflip_target_pitch = 0.0
	_actor._rope_swing_backflip_initial_turn_slope = 0.0
	_actor._rope_swing_backflip_start_center = Vector3.ZERO
	if _actor.visual_pivot != null:
		_actor.visual_pivot.transform = _actor._visual_rest_transform
	if clear_landing_pending:
		_actor._rope_swing_backflip_landing_pending = false
		_actor._rope_swing_backflip_landing_time_left = 0.0

static func _rope_swing_backflip_turn_progress(progress: float, initial_slope: float = 0.0) -> float:
	var t := clampf(progress, 0.0, 1.0)
	# Carry a little release pitch rate into a fast main turn and a slow upright finish.
	var front_loaded := 1.0 - pow(1.0 - t, 5.0) * (1.0 + 5.0 * t)
	return clampf(
		front_loaded + clampf(initial_slope, 0.0, ParkourController.ROPE_SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE) \
		* t * pow(1.0 - t, 5.0),
		0.0,
		1.0
	)
