class_name ParkourWindMode
extends RefCounted

static func _sample_wind_field(_actor: ParkourController) -> void:
	var sample_position := _actor.get_capsule_center()
	var field := _actor.wind_field if is_instance_valid(_actor.wind_field) else null
	var inside := field != null and field.contains_point(sample_position)
	_actor._wind_field_inside = inside
	if inside:
		_actor.wind_velocity = field.flow_velocity_at(sample_position)
		_actor.wind_velocity.y = 0.0
		if _actor.current_state == "Slide" and not _actor._wind_field_slide_latched:
			_actor._wind_field_slide_latched = true
			_actor._wind_slide_elapsed = 0.0
	else:
		_actor.wind_velocity = Vector3.ZERO
		if _actor._wind_field_slide_latched:
			_actor._wind_field_slide_latched = false
			_actor._wind_slide_elapsed = 0.0
			if _actor.current_state == "Slide":
				ParkourSlideMode._try_end_slide(_actor)
	_update_scarf_wind_readouts(_actor)
	_update_wind_pose_weights(_actor)

static func _is_scarf_wind_glide_active(_actor: ParkourController) -> bool:
	return _actor.current_state == "Locomotion" and not _actor.is_on_floor() \
		and _actor.scarf_glide_phase in [&"deploy", &"glide"]

static func _update_scarf_wind_readouts(_actor: ParkourController) -> void:
	_actor.scarf_wind_load = 0.0
	_actor.scarf_wind_velocity = Vector3.ZERO
	if not _is_scarf_wind_glide_active(_actor):
		return
	var opening := ParkourScarfMode._scarf_glide_open_amount(_actor)
	if opening <= 0.0:
		return
	_actor.scarf_wind_load = _wind_gust_weight(_actor) * opening
	_actor.scarf_wind_velocity = _actor.wind_velocity * opening

static func _wind_flow_direction(_actor: ParkourController) -> Vector3:
	if not is_instance_valid(_actor.wind_field):
		return Vector3.ZERO
	var direction := _actor.wind_field.get_flow_direction()
	direction.y = 0.0
	return direction.normalized() if direction.length_squared() > 1e-5 else Vector3.ZERO

static func _wind_gust_weight(_actor: ParkourController) -> float:
	if not _actor._wind_field_inside or not is_instance_valid(_actor.wind_field):
		return 0.0
	# Lull flow remains gameplay-relevant: it braces and slows an upwind walk,
	# while the peak still brings a full push to the specified 0.8 m/s backstep.
	return clampf(_actor.wind_velocity.length() / maxf(_actor.wind_field.get_reference_speed(), 0.001), 0.0, 1.0)

static func _run_speed_limit(_actor: ParkourController, sprinting: bool) -> float:
	var flow_speed := lerpf(_actor.config.base_run_speed, _actor.config.max_flow_speed, _actor.flow_level)
	if sprinting:
		flow_speed = _actor.config.max_flow_speed
	if _actor._adaptive_ducking:
		flow_speed = minf(flow_speed, _actor.config.base_run_speed)
	return minf(flow_speed, _actor.external_walk_speed_cap)

static func _adaptive_duck_speed_cap(_actor: ParkourController) -> float:
	return maxf(0.0, minf(_actor.config.base_run_speed, _actor.external_walk_speed_cap))

static func _update_wind_pose_weights(_actor: ParkourController) -> void:
	_actor.wind_brace_weight = 0.0
	_actor.wind_recoil_weight = 0.0
	if not _actor._wind_field_inside or _actor.current_state != "Locomotion" or not _actor.is_on_floor() \
		or _actor.chibi_input == null:
		return
	var gust_weight := _wind_gust_weight(_actor)
	if gust_weight <= 0.001:
		return
	var flow_direction := _wind_flow_direction(_actor)
	if flow_direction.is_zero_approx():
		return
	var move_in := _actor.chibi_input.move_vec
	var camera_forward := _actor.camera_ctrl.get_forward_xz() if _actor.camera_ctrl != null else -_actor.global_transform.basis.z
	var camera_right := _actor.camera_ctrl.get_right_xz() if _actor.camera_ctrl != null else _actor.global_transform.basis.x
	var wish := camera_right * move_in.x - camera_forward * move_in.y
	var input_strength := minf(wish.length(), 1.0)
	if input_strength <= 0.01:
		return
	var move_direction := wish.normalized()
	var headwind_alignment := clampf(-move_direction.dot(flow_direction), 0.0, 1.0)
	if headwind_alignment <= 0.001:
		return
	_actor.wind_brace_weight = gust_weight * headwind_alignment * input_strength
	var sprinting := _actor.chibi_input.sprint_held and _actor.chibi_input.move_vec.length_squared() > 1e-4
	var requested_speed := _run_speed_limit(_actor, sprinting) * input_strength
	var actual_planar := Vector3(_actor.get_real_velocity().x, 0.0, _actor.get_real_velocity().z)
	var actual_progress := actual_planar.dot(move_direction)
	var progress_loss := clampf(
		(requested_speed - actual_progress) / maxf(requested_speed + ParkourController.WIND_MAX_BACKSTEP_SPEED, 0.01),
		0.0,
		1.0
	)
	_actor.wind_recoil_weight = _actor.wind_brace_weight * progress_loss

static func _wind_tailwind_bonus(_actor: ParkourController, max_speed: float, heading_alignment: float, input_strength: float) -> float:
	return max_speed * ParkourController.WIND_TAILWIND_BONUS_RATIO * _wind_gust_weight(_actor) \
		* clampf(heading_alignment, 0.0, 1.0) * clampf(input_strength, 0.0, 1.0)

static func _wind_adjusted_flow_speed(
	_actor: ParkourController,
	actual_planar_speed: float, actual_velocity: Vector3, wish: Vector3, sprinting: bool = false
) -> float:
	var player_velocity := actual_velocity - _actor._scarf_wind_flow_attribution_velocity
	var player_planar_speed := Vector2(player_velocity.x, player_velocity.z).length()
	if not _actor._wind_field_inside or not _actor.is_on_floor():
		return player_planar_speed
	var gust_weight := _wind_gust_weight(_actor)
	if gust_weight <= 0.001:
		return player_planar_speed
	var flow_direction := _wind_flow_direction(_actor)
	if flow_direction.is_zero_approx():
		return player_planar_speed
	var planar_velocity := Vector3(player_velocity.x, 0.0, player_velocity.z)
	var input_strength := minf(wish.length(), 1.0)
	var assistance_speed := 0.0
	if input_strength <= 0.01:
		assistance_speed = minf(
			ParkourController.WIND_IDLE_CARRY_SPEED * gust_weight,
			maxf(planar_velocity.dot(flow_direction), 0.0)
		)
	else:
		var alignment := wish.normalized().dot(flow_direction)
		var max_speed := _run_speed_limit(_actor, sprinting)
		if alignment > 0.0:
			assistance_speed = _wind_tailwind_bonus(_actor, max_speed, alignment, input_strength)
			if sprinting:
				var bonus_room := maxf(_actor.external_walk_speed_cap - max_speed * input_strength, 0.0)
				assistance_speed = minf(assistance_speed, bonus_room)
		elif alignment < 0.0:
			var headwind_push := (max_speed + ParkourController.WIND_MAX_BACKSTEP_SPEED) * gust_weight \
				* -alignment * input_strength
			assistance_speed = minf(maxf(planar_velocity.dot(flow_direction), 0.0), headwind_push)
	return maxf(0.0, player_planar_speed - assistance_speed)
