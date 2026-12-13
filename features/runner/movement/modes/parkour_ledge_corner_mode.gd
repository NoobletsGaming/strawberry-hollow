class_name ParkourLedgeCornerMode
extends RefCounted

static func _try_start_ledge_corner(_actor: ParkourController, dir_sign: float) -> bool:
	var space := _actor.get_world_3d().direct_space_state
	var exc: Array[RID] = [_actor.get_rid()]
	var inward := (-_actor.ledge_wall_normal).normalized()
	var side := inward.cross(Vector3.UP).normalized() * dir_sign

	# Outer 90-degree corner probe: step past edge and trace back toward side face
	var around := _actor.ledge_edge_point + side * 0.34 + inward * 0.34
	var hit_side := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		around + side * 0.25 - Vector3.UP * 0.14,
		around - side * 0.45 - Vector3.UP * 0.14,
		ParkourController.WORLD_MASK, exc
	))
	if hit_side.is_empty():
		return false
	var new_wn: Vector3 = hit_side["normal"]
	var new_wn_xz := Vector3(new_wn.x, 0.0, new_wn.z).normalized()
	if absf(new_wn_xz.dot(_actor.ledge_wall_normal)) > 0.45:
		return false
	var sp: Vector3 = hit_side["position"]
	var top_xz := sp - new_wn_xz * 0.10
	var hit_top := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(top_xz.x, _actor.ledge_edge_point.y + 0.30, top_xz.z),
		Vector3(top_xz.x, _actor.ledge_edge_point.y - 0.30, top_xz.z),
		ParkourController.WORLD_MASK, exc
	))
	if hit_top.is_empty() or (hit_top["normal"] as Vector3).y < 0.65:
		return false

	_actor._corner_new_edge = Vector3(sp.x, (hit_top["position"] as Vector3).y, sp.z)
	_actor._corner_new_normal = new_wn_xz
	_actor._corner_new_support = hit_side["collider"] as Node3D
	_actor._corner_start_pos = _actor.global_position
	_actor._corner_end_pos = ParkourLedgeHangMode._ledge_feet(_actor, _actor._corner_new_edge, _actor._corner_new_normal)
	var away_from_corner := (_actor.ledge_wall_normal + _actor._corner_new_normal).normalized()
	_actor._corner_ctrl_pos = _actor._corner_start_pos.lerp(_actor._corner_end_pos, 0.5) + away_from_corner * (_actor.config.capsule_radius * 2.2)
	_actor._corner_start_yaw = _actor.rotation.y
	var end_face := (-_actor._corner_new_normal).normalized()
	_actor._corner_end_yaw = atan2(-end_face.x, -end_face.z)
	_actor._corner_alpha = 0.0
	if not _actor._traversal_path_clear(func(t: float) -> Vector3: return _ledge_corner_position(_actor, t)):
		return false

	_actor._ledge_travel_velocity = (_actor._corner_ctrl_pos - _actor._corner_start_pos).normalized() * _actor.config.ledge_shimmy_speed
	_actor._ledge_transfer.clear_blocked_shimmy_direction()
	if _actor.juice:
		_actor.juice.play_sfx("Shimmy")
	_actor._play_anim("CornerR" if dir_sign > 0.0 else "CornerL")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeCorner"))
	return true

static func _update_ledge_corner(_actor: ParkourController, delta: float) -> void:
	_actor._corner_alpha = minf(1.0, _actor._corner_alpha + delta / _actor.config.ledge_corner_duration)
	var s := _actor._corner_alpha * _actor._corner_alpha * (3.0 - 2.0 * _actor._corner_alpha)
	var previous := _actor.global_position
	if not _actor.try_move_traversal(_ledge_corner_position(_actor, _actor._corner_alpha)):
		ParkourLedgeHangMode._drop_ledge_traversal(_actor)
		return
	_remember_ledge_travel(_actor, previous, delta)
	_actor.rotation.y = lerp_angle(_actor._corner_start_yaw, _actor._corner_end_yaw, s)
	if _actor._corner_alpha >= 1.0:
		_actor.ledge_edge_point = _actor._corner_new_edge
		_actor.ledge_wall_normal = _actor._corner_new_normal
		_actor.ledge_support = _actor._corner_new_support
		_actor.ledge_capsule_pad = 0.0
		ParkourLedgeHangMode._capture_ledge_local_frame(_actor)
		_actor.shimmy_path_is_curved = false
		_actor.corner_turn_cooldown = 0.16
		_actor.shimmy_phase = 0.0
		_actor._shimmy_direction_sign = 0.0
		_actor._shimmy_returning = false
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeHang"))

static func _ledge_corner_position(_actor: ParkourController, phase: float) -> Vector3:
	return ParkourController._quad_bezier(_actor._corner_start_pos, _actor._corner_ctrl_pos, _actor._corner_end_pos, smoothstep(0.0, 1.0, phase))

static func _remember_ledge_travel(_actor: ParkourController, previous: Vector3, delta: float) -> void:
	var travel := (_actor.global_position - previous).slide(Vector3.UP)
	# Keep the direction through the brief planted poses at each end of a step.
	if not travel.is_zero_approx():
		var speed := maxf(_actor.config.ledge_shimmy_speed, travel.length() / delta)
		_actor._ledge_travel_velocity = travel.normalized() * speed
