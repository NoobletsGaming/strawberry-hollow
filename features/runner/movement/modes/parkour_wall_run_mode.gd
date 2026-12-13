class_name ParkourWallRunMode
extends RefCounted

static func _try_start_wall_run(_actor: ParkourController, wish: Vector3) -> bool:
	if _actor.wall_run_cooldown > 0.0 or _actor.air_time <= 0.06 or _actor.air_time > _actor.config.wall_run_entry_window:
		return false
	if wish.length_squared() < _actor.config.wall_run_entry_min_input * _actor.config.wall_run_entry_min_input:
		return false
	var horiz := Vector3(_actor.velocity.x, 0.0, _actor.velocity.z)
	if horiz.length_squared() < _actor.config.wall_run_entry_min_speed * _actor.config.wall_run_entry_min_speed or _actor.velocity.y < -7.80:
		return false
	var horiz_dir := horiz.normalized()
	var space := _actor.get_world_3d().direct_space_state
	var exc: Array[RID] = [_actor.get_rid()]
	var center := _actor.get_capsule_center()
	var right := _actor.global_transform.basis.x.normalized()
	var fwd := (-_actor.global_transform.basis.z).normalized()
	var d := _actor.config.wall_run_entry_distance

	var probes := [
		[right, d],
		[(right + fwd * 0.6).normalized(), d + 0.08],
		[-right, d],
		[(-right + fwd * 0.6).normalized(), d + 0.08],
	]
	for p in probes:
		var dir: Vector3 = p[0]
		var dist: float = p[1]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			center, center + dir * dist, ParkourController.WORLD_MASK, exc
		))
		if hit.is_empty():
			continue
		var wn: Vector3 = hit["normal"]
		if absf(wn.y) >= 0.28:
			continue
		var wn_xz := Vector3(wn.x, 0.0, wn.z).normalized()
		var wall_point: Vector3 = hit["position"]
		if (center - wall_point).dot(wn_xz) > d or absf(horiz_dir.dot(wn_xz)) >= 0.78:
			continue
		var tangent := Vector3.UP.cross(wn_xz).normalized()
		var along_speed := horiz.dot(tangent)
		if absf(along_speed) < _actor.config.wall_run_entry_min_speed:
			continue
		var run_dir := tangent * signf(along_speed)
		if wish.dot(run_dir) < _actor.config.wall_run_entry_min_input:
			continue
		# Confirm wall extends upward (+0.58 m)
		var hi_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			center + Vector3.UP * 0.58, center + Vector3.UP * 0.58 - wn_xz * (d + 0.16), ParkourController.WORLD_MASK, exc
		))
		if hi_hit.is_empty():
			continue

		# Wall is on Chibi's RIGHT if right_of_run.dot(-wn) > 0
		var run_right := run_dir.cross(Vector3.UP).normalized()
		var wall_on_right := 1.0 if run_right.dot(-wn_xz) > 0.0 else -1.0

		_actor._wall_run_normal = wn_xz
		_actor._wall_run_dir = run_dir
		_actor._wall_run_side = wall_on_right
		_actor._wall_run_timer = 0.0
		_actor.air_time = 0.0
		_actor.peak_fall_speed = 0.0
		_actor.coyote_timer = 0.0
		_actor.jump_buffer_timer = 0.0
		if _actor.camera_ctrl:
			_actor.camera_ctrl.target_roll_deg = _actor.config.wall_run_camera_roll_deg * wall_on_right
		_actor.add_flow_boost(0.10)
		_actor._play_anim("WallRunR" if wall_on_right > 0.0 else "WallRunL")
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"WallRun"))
		return true
	return false

static func _update_wall_run(_actor: ParkourController, delta: float) -> void:
	_actor._wall_run_timer += delta
	var speed := lerpf(_actor.config.wall_run_base_speed, _actor.config.wall_run_base_speed * 1.28, _actor.flow_level)
	var arc_y := lerpf(0.85, -1.15, clampf(_actor._wall_run_timer / _actor.config.wall_run_max_duration, 0.0, 1.0))
	var move_y := _actor.chibi_input.move_vec.y if _actor.chibi_input else 0.0
	var space := _actor.get_world_3d().direct_space_state
	var center := _actor.get_capsule_center()
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		center, center - _actor._wall_run_normal * _actor.config.wall_run_detect_distance, ParkourController.WORLD_MASK, [_actor.get_rid()]
	))
	if hit.is_empty() or _actor._wall_run_timer >= _actor.config.wall_run_max_duration or move_y > 0.55:
		_actor.wall_run_cooldown = 0.28
		_actor.velocity = _actor._wall_run_dir * speed + Vector3(0.0, arc_y, 0.0)
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
		return

	var hit_n: Vector3 = hit["normal"]
	if absf(hit_n.y) >= 0.28:
		_actor.wall_run_cooldown = 0.28
		_actor.velocity = _actor._wall_run_dir * speed + Vector3(0.0, arc_y, 0.0)
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
		return

	var wn := Vector3(hit_n.x, 0.0, hit_n.z).normalized()
	var tangent := Vector3.UP.cross(wn).normalized()
	var run_dir := tangent * (1.0 if tangent.dot(_actor._wall_run_dir) >= 0.0 else -1.0)
	_actor._wall_run_normal = wn
	_actor._wall_run_dir = run_dir

	# Keep the capsule clear of the wall and approach over several physics ticks.
	var hit_pt: Vector3 = hit["position"]
	var wall_distance := (_actor.global_position - hit_pt).dot(wn)
	var capsule := _actor.collision_shape.shape as CapsuleShape3D if _actor.collision_shape != null else null
	var clearance := (capsule.radius if capsule != null else _actor.config.capsule_radius) + maxf(_actor.safe_margin, 0.015)
	var approach := (clearance - wall_distance) * (1.0 - exp(-24.0 * delta)) / delta
	_actor.velocity = run_dir * speed + Vector3.UP * arc_y + wn * clampf(approach, -3.0, 3.0)
	_actor.move_and_slide()
	_actor.rotation.y = lerp_angle(_actor.rotation.y, atan2(-run_dir.x, -run_dir.z), 1.0 - exp(-16.0 * delta))
	_actor.add_flow_boost(0.24 * delta)
	if _actor.is_on_floor():
		_actor.wall_run_cooldown = 0.25
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))

static func _start_wall_kick(_actor: ParkourController) -> void:
	_actor.wall_run_cooldown = 0.16
	_actor.air_time = 0.0
	_actor.peak_fall_speed = 0.0
	var run_spd := lerpf(_actor.config.wall_run_base_speed, _actor.config.max_flow_speed, _actor.flow_level) * 0.94
	var kick_horiz := _actor._wall_run_normal * _actor.config.wall_kick_side_force + _actor._wall_run_dir * run_spd
	_actor.velocity = Vector3(kick_horiz.x, _actor.config.wall_kick_up_force, kick_horiz.z)
	_actor.add_flow_boost(_actor.config.wall_run_flow_boost)
	if _actor.juice:
		_actor.juice.trigger_squash(0.86, 1.18)
		_actor.juice.play_sfx("WallKick")
		_actor.juice.spawn_dust(_actor.get_capsule_center() - _actor._wall_run_normal * 0.28)
		_actor.juice.spawn_flow_sparkle(_actor.get_capsule_center())
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
	_actor._wall_run_entry_armed = true
	var beat := &"wallrun_jump_r" if _actor._wall_run_side > 0.0 else &"wallrun_jump_l"
	if not ParkourAirMode._play_adaptive_air_beat(_actor, beat, "WallKick", 0.42):
		ParkourAirMode._start_air_animation(_actor, "WallKick", 0.42)
