class_name ParkourMantleMode
extends RefCounted

static func start_ledge_mantle(_actor: ParkourController) -> bool:
	_actor._ledge_transfer.clear_blocked_shimmy_direction()
	return _try_ledge_mantle(_actor, _actor.ledge_edge_point, _actor.ledge_wall_normal, _actor.ledge_support)

static func _try_ledge_mantle(_actor: ParkourController, edge: Vector3, normal: Vector3, grip_support: Node3D) -> bool:
	var space := _actor.get_world_3d().direct_space_state
	_actor._mantle_start = _actor.global_position
	var hang_edge := edge
	if edge.distance_squared_to(_actor.ledge_edge_point) <= 0.000001:
		hang_edge += normal.normalized() * _actor.ledge_capsule_pad
	_actor._mantle_hang = ParkourLedgeHangMode._ledge_feet(_actor, hang_edge, normal)
	for inset in [0.44, 0.32, 0.24, 0.16]:
		var landing_probe: Vector3 = edge - normal * inset
		var floor := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			landing_probe + Vector3.UP * 0.40, landing_probe - Vector3.UP * 0.08, ParkourController.WORLD_MASK, [_actor.get_rid()]
		))
		if floor.is_empty() or (floor["normal"] as Vector3).y < cos(_actor.floor_max_angle):
			continue
		_actor._mantle_end = (floor["position"] as Vector3) + Vector3.UP * 0.025
		_actor._mantle_lift = Vector3(_actor._mantle_hang.x, _actor._mantle_end.y, _actor._mantle_hang.z)
		if not _actor._traversal_path_clear(func(t: float) -> Vector3: return _mantle_position(_actor, t)):
			continue
		_actor.ledge_edge_point = edge
		_actor.ledge_wall_normal = normal
		_actor.ledge_capsule_pad = 0.0
		var facing := -normal
		_actor.rotation.y = atan2(-facing.x, -facing.z)
		_capture_mantle_anchors(_actor, grip_support, floor.get("collider") as Node3D)
		_begin_mantle(_actor)
		return true
	return false

static func _capture_mantle_anchors(_actor: ParkourController, grip_support: Node3D, landing_support: Node3D) -> void:
	_actor._mantle_anchors = null
	if not _actor.adaptive_grounded_movement or not is_instance_valid(grip_support) \
			or not is_instance_valid(landing_support):
		return
	_actor._mantle_anchors = ParkourController.MantleAnchors.new()
	_actor._mantle_anchors.grip = grip_support
	_actor._mantle_anchors.landing = landing_support
	_actor._mantle_anchors.start_local = grip_support.to_local(_actor._mantle_start)
	_actor._mantle_anchors.hang_local = grip_support.to_local(_actor._mantle_hang)
	_actor._mantle_anchors.lift_local = grip_support.to_local(_actor._mantle_lift)
	_actor._mantle_anchors.edge_local = grip_support.to_local(_actor.ledge_edge_point)
	_actor._mantle_anchors.normal_local = grip_support.global_basis.transposed() * _actor.ledge_wall_normal
	_actor._mantle_anchors.landing_local = landing_support.to_local(_actor._mantle_end)

static func _refresh_mantle_anchors(_actor: ParkourController) -> bool:
	if _actor._mantle_anchors == null:
		return true
	var grip := _actor._mantle_anchors.grip
	var landing := _actor._mantle_anchors.landing
	if not is_instance_valid(grip) or not grip.is_inside_tree() \
			or not is_instance_valid(landing) or not landing.is_inside_tree():
		return false
	_actor._mantle_start = grip.to_global(_actor._mantle_anchors.start_local)
	_actor._mantle_hang = grip.to_global(_actor._mantle_anchors.hang_local)
	_actor._mantle_end = landing.to_global(_actor._mantle_anchors.landing_local)
	_actor._mantle_lift = grip.to_global(_actor._mantle_anchors.lift_local)
	_actor._mantle_lift.y = _actor._mantle_end.y
	_actor.ledge_edge_point = grip.to_global(_actor._mantle_anchors.edge_local)
	var normal := grip.global_basis.inverse().transposed() * _actor._mantle_anchors.normal_local
	_actor.ledge_wall_normal = normal.slide(Vector3.UP).normalized()
	if _actor.ledge_wall_normal.length_squared() < 0.5:
		return false
	if grip is AnimatableBody3D or landing is AnimatableBody3D:
		var query := PhysicsRayQueryParameters3D.create(
			_actor._mantle_end + Vector3.UP * 0.08, _actor._mantle_end - Vector3.UP * 0.10,
			ParkourController.WORLD_MASK, [_actor.get_rid()]
		)
		var floor := _actor.get_world_3d().direct_space_state.intersect_ray(query)
		if floor.get("collider") != landing \
				or (floor.get("normal", Vector3.ZERO) as Vector3).y < cos(_actor.floor_max_angle):
			return false
	_actor.rotation.y = atan2(_actor.ledge_wall_normal.x, _actor.ledge_wall_normal.z)
	return true

static func _begin_mantle(_actor: ParkourController) -> void:
	_actor.mantle_alpha = 0.0
	_actor._mantle_duration = clampf(lerpf(_actor.config.mantle_base_duration, _actor.config.mantle_base_duration * 0.85, _actor.flow_level), 0.25, 2.0)
	_actor._mantle_clip_start = 0.0
	if _actor.adaptive_grounded_movement and _actor.anim_ctrl != null:
		var rise := maxf(0.0, _actor._mantle_end.y - _actor._mantle_start.y)
		var lift_amount := smoothstep(0.22, 0.72, rise)
		_actor._mantle_duration *= lerpf(0.86, 1.15, lift_amount)
		_actor._mantle_clip_start = lerpf(0.15, 0.02, lift_amount)
		_actor.anim_ctrl.set_adaptive_mantle_rise(rise)
	_actor.velocity = Vector3.ZERO
	_actor.add_flow_boost(_actor.config.ledge_flow_boost)
	if _actor.juice:
		_actor.juice.play_sfx("Mantle")
	if _actor.adaptive_grounded_movement and _actor.anim_ctrl != null and _actor.anim_ctrl.play_adaptive_traversal(
		&"mantle", _actor._mantle_duration, 0.12, _actor._mantle_clip_start
	):
		_actor.current_anim_label = "MantleUp"
	else:
		_actor._play_action("MantleUp", _actor._mantle_duration)
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"MantleUp"))

static func _mantle_position(_actor: ParkourController, phase: float) -> Vector3:
	var lift_start := 0.0
	if not _actor._wall_mantle_active and not _actor._mantle_start.is_equal_approx(_actor._mantle_hang):
		lift_start = 0.16
		if phase < lift_start:
			return _actor._mantle_start.lerp(_actor._mantle_hang, smoothstep(0.0, lift_start, phase))
	var start := _actor._mantle_start if _actor._wall_mantle_active else _actor._mantle_hang
	if phase < 0.58:
		return start.lerp(_actor._mantle_lift, smoothstep(lift_start, 0.58, phase))
	return _actor._mantle_lift.lerp(_actor._mantle_end, smoothstep(0.58, 1.0, phase))

static func _update_mantle(_actor: ParkourController, delta: float) -> void:
	var phase := minf(1.0, _actor.mantle_alpha + delta / _actor._mantle_duration)
	if not _refresh_mantle_anchors(_actor) or not _actor.try_move_traversal(_mantle_position(_actor, phase)):
		if not _try_recover_mantle_grip(_actor):
			ParkourLedgeHangMode._drop_ledge_traversal(_actor)
		return
	_actor.mantle_alpha = phase
	if _actor.anim_ctrl != null:
		_actor.anim_ctrl.set_traversal_phase("MantleUp", _actor.mantle_alpha)
		if _actor.adaptive_grounded_movement:
			var clip_phase := lerpf(_actor._mantle_clip_start, 1.0, _actor.mantle_alpha)
			_actor.anim_ctrl.set_adaptive_traversal_phase(&"mantle", clip_phase)
	if _actor.mantle_alpha >= 1.0:
		_finish_traversal(_actor, Vector3.ZERO)

static func _try_recover_mantle_grip(_actor: ParkourController) -> bool:
	if _actor._mantle_anchors == null or _actor.mantle_alpha >= 0.20 or _actor._wall_mantle_active \
			or not ParkourLedgeHangMode._refresh_ledge_local_frame(_actor) or not ParkourLedgeShimmyMode._ledge_supports_current_edge(_actor):
		return false
	var hang_offset := _actor._mantle_hang - ParkourLedgeHangMode._ledge_feet(_actor, _actor.ledge_edge_point, _actor.ledge_wall_normal)
	var source_pad := maxf(0.0, hang_offset.dot(_actor.ledge_wall_normal))
	if not ParkourLedgeHangMode._try_move_to_ledge(_actor, _actor.ledge_edge_point, _actor.ledge_wall_normal, source_pad):
		return false
	_actor.ledge_capsule_pad = source_pad
	_actor._play_anim("LedgeHang")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeHang"))
	return true

static func _finish_traversal(_actor: ParkourController, exit_velocity: Vector3) -> void:
	_actor.velocity = exit_velocity
	_actor.air_time = 0.0
	_actor.peak_fall_speed = 0.0
	_actor.was_falling = false
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
