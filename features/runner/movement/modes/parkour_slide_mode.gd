class_name ParkourSlideMode
extends RefCounted

static func _start_slide(_actor: ParkourController) -> void:
	var horiz := Vector3(_actor.velocity.x, 0.0, _actor.velocity.z)
	_actor._slide_dir = horiz.normalized() if horiz.length_squared() > 0.01 else (-_actor.global_transform.basis.z).normalized()
	_actor._slide_speed = maxf(horiz.length() + 1.2, _actor.config.slide_boost_speed)
	_actor._slide_timer = _actor.config.slide_duration
	_actor._wind_field_slide_latched = _actor._wind_field_inside
	_actor._wind_slide_elapsed = 0.0
	_actor._slide_dive_time = 0.0
	_actor._set_capsule_slide(true)
	if _actor.pose_mod:
		_actor.pose_mod.slide_dive_active = true
		_actor.pose_mod.slide_dive_phase = 0.0
	_actor.add_flow_boost(_actor.config.slide_flow_boost)
	if _actor.juice:
		_actor.juice.trigger_squash(1.15, 0.85)
		_actor.juice.play_sfx("Slide")
		_actor.juice.spawn_dust(_actor.global_position)
	_actor._play_action("Slide", 0.53)
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Slide"))

static func _has_headroom(_actor: ParkourController) -> bool:
	var standing := PhysicsShapeQueryParameters3D.new()
	standing.shape = _actor._standing_clearance
	standing.collision_mask = ParkourController.WORLD_MASK
	standing.exclude = [_actor.get_rid()]
	# A slight lift keeps the floor outside the check at a settled slide height.
	var center := _actor.global_position + Vector3.UP * (_actor._standing_clearance.height * 0.5 + 0.025)
	standing.transform = Transform3D(Basis.IDENTITY, center)
	return _actor.get_world_3d().direct_space_state.intersect_shape(standing, 1).is_empty()

static func _try_end_slide(_actor: ParkourController) -> void:
	if _has_headroom(_actor):
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))

static func _update_slide(_actor: ParkourController, delta: float) -> void:
	var wind_field_slide := _actor._wind_field_slide_latched and _actor._wind_field_inside
	var steer_x := _actor.chibi_input.move_vec.x if _actor.chibi_input else 0.0
	_actor._slide_dir = _actor._slide_dir.rotated(Vector3.UP, deg_to_rad(-steer_x * 65.0 * delta)).normalized()

	var space := _actor.get_world_3d().direct_space_state
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		_actor.global_position + Vector3(0.0, 0.25, 0.0),
		_actor.global_position - Vector3(0.0, 0.45, 0.0),
		ParkourController.WORLD_MASK, [_actor.get_rid()]
	))
	var floor_n := (floor_hit["normal"] as Vector3) if not floor_hit.is_empty() else Vector3.UP
	var slope_dot := _actor._slide_dir.dot(floor_n)
	var downhill := slope_dot > 0.08
	if downhill:
		_actor._slide_speed = clampf(_actor._slide_speed + slope_dot * 5.4 * delta, 2.6, 8.2)
		if not wind_field_slide:
			_actor._slide_timer = maxf(_actor._slide_timer, 0.30)
	else:
		_actor._slide_speed = clampf(_actor._slide_speed - 3.2 * delta, 1.8, 8.2)
		if not wind_field_slide:
			_actor._slide_timer -= delta

	var low_ceiling := not _has_headroom(_actor)
	if low_ceiling:
		_actor._slide_speed = maxf(_actor._slide_speed, 2.8)
	if wind_field_slide:
		_actor._slide_speed = maxf(_actor._slide_speed, ParkourController.WIND_SLIDE_MIN_SPEED)

	var slide_velocity := _actor._slide_dir * _actor._slide_speed
	if wind_field_slide:
		var flow_direction := ParkourWindMode._wind_flow_direction(_actor)
		if not flow_direction.is_zero_approx():
			var side_direction := flow_direction.cross(Vector3.UP).normalized()
			var target_speed := ParkourController.WIND_SLIDE_MIN_SPEED + ParkourController.WIND_SLIDE_CARRY_SPEED * ParkourWindMode._wind_gust_weight(_actor)
			var target_side_speed := _actor._slide_dir.dot(side_direction) * target_speed * 0.65
			var downwind_target := flow_direction * target_speed + side_direction * target_side_speed
			var turn_weight := smoothstep(0.0, ParkourController.WIND_SLIDE_TURN_DURATION, _actor._wind_slide_elapsed)
			slide_velocity = slide_velocity.lerp(downwind_target, turn_weight)
			_actor._wind_slide_elapsed += delta
		slide_velocity = slide_velocity.limit_length(ParkourController.WIND_SLIDE_SPEED_LIMIT)
	_actor.velocity.x = slide_velocity.x
	_actor.velocity.z = slide_velocity.z
	_actor.velocity.y -= _actor.config.gravity * delta
	_actor.move_and_slide()

	var facing_direction := _actor._slide_dir
	if wind_field_slide and slide_velocity.length_squared() > 0.25 * 0.25:
		facing_direction = slide_velocity.normalized()
	var target_yaw := atan2(-facing_direction.x, -facing_direction.z)
	_actor.rotation.y = lerp_angle(_actor.rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))

	# Dive arc progress (0.38s matching ChibiLedgeAnimInstance)
	_actor._slide_dive_time += delta
	if _actor.pose_mod:
		_actor.pose_mod.slide_dive_phase = clampf(_actor._slide_dive_time / 0.38, 0.0, 1.0)
		if _actor._slide_dive_time >= 0.38:
			_actor.pose_mod.slide_dive_active = false

	if _actor.juice and _actor.juice.slide_dust_cooldown <= 0.0:
		_actor.juice.slide_dust_cooldown = 0.11
		_actor.juice.spawn_dust(_actor.global_position)

	if not _actor.is_on_floor():
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
	elif not wind_field_slide and not low_ceiling and (_actor._slide_timer <= 0.0 or _actor._slide_speed <= 2.1):
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
