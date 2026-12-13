class_name ParkourLineMode
extends RefCounted

static func _commit_line_entry(
	_actor: ParkourController,
	offer: ParkourStationOffer, support: ParkourStationLineSupport
) -> bool:
	if support == null:
		return false
	var plan := support.make_line_entry_plan(offer.contact)
	if not plan.valid or not _actor.traversal_segment_clear(_actor.global_position, plan.target_feet):
		return false
	_actor._active_line = support
	_actor._line_is_zip = offer.mode == ParkourStationOffer.Mode.ZIP_LINE
	_actor._line_length = plan.length
	_actor._line_distance = clampf(plan.progress * _actor._line_length, 0.28, maxf(0.28, _actor._line_length - 0.28))
	_actor._line_time = 0.0
	_actor._rope_climb_sfx_timer = 0.0
	var line_xz := Vector3(plan.direction.x, 0.0, plan.direction.z).normalized()
	var facing := Vector3(-_actor.global_transform.basis.z.x, 0.0, -_actor.global_transform.basis.z.z).normalized()
	_actor._line_facing_sign = 1.0 if facing.dot(line_xz) >= 0.0 else -1.0
	_actor._zip_min = plan.speed_limits.x
	_actor._zip_max = plan.speed_limits.y
	_actor._zip_speed = clampf(Vector2(_actor.velocity.x, _actor.velocity.z).length(), _actor._zip_min, _actor._zip_max)
	_actor.coyote_timer = 0.0
	_actor.jump_buffer_timer = 0.0
	_actor.velocity = Vector3.ZERO
	support.notify_rider_attach(clampf(_actor._line_distance / _actor._line_length, 0.0, 1.0))
	_actor.add_flow_boost(0.08)
	if _actor.juice:
		_actor.juice.trigger_squash(0.92, 1.10)
		_actor.juice.play_sfx("LedgeGrab")
	if _actor._line_is_zip:
		_actor._play_anim("ZipGlide")
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"ZipLine"))
	else:
		_actor._play_anim("RopeHang")
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"RopeLine"))
	return true

static func _line_feet_at(_actor: ParkourController, line: ParkourStationLineSupport, progress: float, is_zip: bool) -> Vector3:
	return line.get_line_feet_at(progress, is_zip)

static func _move_line_rider(_actor: ParkourController, progress: float, is_zip: bool, delta: float) -> bool:
	var target := _line_feet_at(_actor, _actor._active_line, progress, is_zip)
	var settle_time := 0.08 if is_zip else 0.10
	if _actor._line_time < settle_time:
		var settle_rate := 30.0 if is_zip else 24.0
		target = _actor.global_position.lerp(target, 1.0 - exp(-settle_rate * delta))
	if not _actor.try_move_traversal(target):
		_drop_from_parkour_line(_actor)
		_actor.velocity = Vector3.DOWN
		return false
	_actor._active_line.set_rider_progress(progress)
	return true

static func _update_rope_line(_actor: ParkourController, delta: float) -> void:
	if not is_instance_valid(_actor._active_line) or not _actor._active_line.is_available():
		_release_parkour_line(_actor)
		_actor.line_cooldown = 0.50
		_actor.suppress_auto_roll = true
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN * 1.5)
		return
	var line_dir := _actor._active_line.get_line_direction()
	var line_xz := Vector3(line_dir.x, 0.0, line_dir.z).normalized()
	var move_in := _actor.chibi_input.move_vec if _actor.chibi_input else Vector2.ZERO
	var wish := Vector3.ZERO
	if move_in.length() > 0.1 and _actor.camera_ctrl != null:
		wish = _actor.camera_ctrl.get_right_xz() * move_in.x - _actor.camera_ctrl.get_forward_xz() * move_in.y
	var along := clampf(wish.dot(line_xz), -1.0, 1.0)
	var step_dir := 1.0 if along > 0.22 else (-1.0 if along < -0.22 else 0.0)

	_actor._line_time += delta
	_actor._rope_climb_sfx_timer -= delta
	if step_dir != 0.0:
		_actor._line_facing_sign = step_dir

	_actor._line_distance = clampf(_actor._line_distance + step_dir * 0.92 * delta, 0.0, _actor._line_length)

	# End-of-line dismount launch (matches Unreal UpdateRopeLine at 0.24 m from ends)
	if _actor._line_distance <= 0.24 or _actor._line_distance >= _actor._line_length - 0.24:
		var exit_sign := 1.0 if _actor._line_distance >= _actor._line_length - 0.24 else -1.0
		_release_parkour_line(_actor)
		_actor.suppress_auto_roll = true
		_actor.line_cooldown = 0.50
		_actor.velocity = line_xz * (exit_sign * 2.10) + Vector3(0.0, 2.30, 0.0)
		_actor.add_flow_boost(0.08)
		if _actor.juice:
			_actor.juice.play_sfx("Jump")
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
		ParkourAirMode._start_air_animation(_actor, "RopeDrop", 0.28)
		return

	var t := clampf(_actor._line_distance / _actor._line_length, 0.0, 1.0)
	if not _move_line_rider(_actor, t, false, delta):
		return

	if absf(step_dir) > 0.5:
		_actor._play_anim("RopeClimb")
		if _actor._rope_climb_sfx_timer <= 0.0:
			_actor._rope_climb_sfx_timer = 0.25
			if _actor.juice:
				_actor.juice.play_sfx("Shimmy")
	else:
		_actor._play_anim("RopeHang")

	var face := line_xz * _actor._line_facing_sign
	_actor.rotation.y = lerp_angle(_actor.rotation.y, atan2(-face.x, -face.z), 1.0 - exp(-18.0 * delta))

static func _release_parkour_line(_actor: ParkourController) -> void:
	if is_instance_valid(_actor._active_line):
		_actor._active_line.notify_rider_release()
	_actor._active_line = null

static func _drop_from_parkour_line(_actor: ParkourController) -> void:
	var was_on_zipline := _actor.current_state == "ZipLine"
	var drop_velocity := Vector3.ZERO
	if was_on_zipline and is_instance_valid(_actor._active_line):
		var line_dir := _actor._active_line.get_line_direction()
		drop_velocity = Vector3(line_dir.x, 0.0, line_dir.z) * _actor._zip_speed
	_release_parkour_line(_actor)
	_actor.line_cooldown = 0.50
	_actor.suppress_auto_roll = true
	_actor.velocity = drop_velocity
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
	if was_on_zipline:
		_actor._play_anim("FallLoop")
	else:
		ParkourAirMode._start_air_animation(_actor, "RopeDrop", 0.28)

static func _jump_off_rope_line(_actor: ParkourController) -> void:
	_release_parkour_line(_actor)
	_actor.line_cooldown = 0.45
	var fwd := (-_actor.global_transform.basis.z).normalized()
	_actor.velocity = fwd * 3.2 + Vector3(0.0, 2.8, 0.0)
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
	ParkourAirMode._start_air_animation(_actor, "RopeDrop", 0.28)

static func _update_zip_line(_actor: ParkourController, delta: float) -> void:
	if not is_instance_valid(_actor._active_line) or not _actor._active_line.is_available():
		_release_parkour_line(_actor)
		_actor.line_cooldown = 0.50
		_actor.suppress_auto_roll = true
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN * 1.5)
		return
	var line_dir := _actor._active_line.get_line_direction()
	var line_xz := Vector3(line_dir.x, 0.0, line_dir.z).normalized()
	_actor._line_time += delta
	_actor._zip_speed = clampf(_actor._zip_speed + 3.6 * delta, _actor._zip_min, _actor._zip_max)
	_actor._line_distance += _actor._zip_speed * delta
	var t := clampf(_actor._line_distance / _actor._line_length, 0.0, 1.0)
	if _actor._line_distance >= _actor._line_length - 0.36:
		_finish_zip_line(_actor, false)
		return
	if not _move_line_rider(_actor, t, true, delta):
		return
	_actor.rotation.y = lerp_angle(_actor.rotation.y, atan2(-line_xz.x, -line_xz.z), 1.0 - exp(-22.0 * delta))
	_actor._play_anim("ZipGlide")

static func _jump_off_zip_line(_actor: ParkourController) -> void:
	_finish_zip_line(_actor, true)

static func _finish_zip_line(_actor: ParkourController, jumped_off: bool) -> void:
	var dir := (-_actor.global_transform.basis.z).normalized()
	if is_instance_valid(_actor._active_line):
		var ld := _actor._active_line.get_line_direction()
		dir = Vector3(ld.x, 0.0, ld.z).normalized()
	_release_parkour_line(_actor)
	_actor.line_cooldown = 0.50 if jumped_off else 0.55
	_actor.suppress_auto_roll = true
	# Exact Unreal JumpOffZipLine (0.85x + 4.40 m/s up) vs UpdateZipLine end dismount (0.72x + 1.90 m/s up)
	var fwd_mult := 0.85 if jumped_off else 0.72
	var up_vel := 4.40 if jumped_off else 1.90
	_actor.velocity = Vector3(dir.x * _actor._zip_speed * fwd_mult, up_vel, dir.z * _actor._zip_speed * fwd_mult)
	_actor.add_flow_boost(0.14 if jumped_off else 0.22)
	if _actor.juice:
		_actor.juice.trigger_squash(0.88 if jumped_off else 0.90, 1.18 if jumped_off else 1.14)
		_actor.juice.spawn_dust(_actor.global_position)
		_actor.juice.spawn_flow_sparkle(_actor.get_capsule_center())
		_actor.juice.play_sfx("Jump" if jumped_off else "Whee")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
	ParkourAirMode._start_air_animation(_actor, "JumpStart", ParkourController.JUMP_POSE_DURATION, 0.62)
