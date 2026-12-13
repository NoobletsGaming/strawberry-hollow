class_name ParkourLedgeHangMode
extends RefCounted

static func try_grab_ledge(_actor: ParkourController, manual_drop_recatch: bool = false) -> bool:
	if _actor.current_state != "Locomotion" \
			or (not manual_drop_recatch and (_actor.ledge_grab_cooldown > 0.0 or _actor._auto_traversal_regrab_suppressed)):
		return false
	var maximum_edge_y := ParkourAirMode._manual_drop_max_target_height(_actor) if manual_drop_recatch else INF
	var ledge := _find_ledge(_actor, maximum_edge_y)
	if ledge.is_empty() or not _try_move_to_ledge(_actor, ledge["edge"], ledge["normal"]):
		return false
	_actor.ledge_edge_point = ledge["edge"]
	_actor.ledge_wall_normal = ledge["normal"]
	_actor.ledge_support = ledge.get("support") as Node3D
	_actor._ledge_transfer.clear_blocked_shimmy_direction()
	_capture_ledge_local_frame(_actor)
	_actor.ledge_capsule_pad = 0.0
	_actor.ledge_shimmy_cooldown = 0.0
	_actor.shimmy_path_is_curved = false
	_actor.ledge_hang_time = 0.0
	_actor._ledge_travel_velocity = Vector3.ZERO
	_actor._ledge_catch_snapshot = null
	_actor._ledge_catch_snapshot_time = 0.0
	_actor.shimmy_phase = 0.0
	_actor.coyote_timer = 0.0
	_actor.jump_buffer_timer = 0.0
	_actor.velocity = Vector3.ZERO
	_actor.add_flow_boost(0.06)
	if _actor.juice:
		_actor.juice.play_sfx("LedgeGrab")
	ParkourLedgeTransferMode._play_ledge_catch_animation(_actor)
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeHang"))
	return true

static func _find_ledge(_actor: ParkourController, maximum_edge_y: float = INF) -> Dictionary:
	var space := _actor.get_world_3d().direct_space_state
	var exc: Array[RID] = [_actor.get_rid()]
	var center := _actor.get_capsule_center()
	var fwd := Vector3(-_actor.global_transform.basis.z.x, 0.0, -_actor.global_transform.basis.z.z).normalized()

	for offset_y in [0.16, -0.02, -0.20, -0.57]:
		var ray_start := center + Vector3(0.0, offset_y, 0.0)
		var hit_wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			ray_start, ray_start + fwd * _actor.config.ledge_detect_distance, ParkourController.WORLD_MASK, exc
		))
		if hit_wall.is_empty():
			continue
		if _actor._has_dedicated_traversal(hit_wall["collider"], int(hit_wall.get("shape", -1))):
			continue
		var wn: Vector3 = hit_wall["normal"]
		if absf(wn.y) >= 0.35:
			continue
		var wn_xz := Vector3(wn.x, 0.0, wn.z).normalized()
		if fwd.dot(wn_xz) >= -0.35:
			continue

		var wp: Vector3 = hit_wall["position"]
		var top_xz := wp - wn_xz * 0.10
		var top_hi := minf(center.y + 0.52, wp.y + 0.48)
		var hit_top := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(top_xz.x, top_hi, top_xz.z),
			Vector3(top_xz.x, wp.y - 0.04, top_xz.z),
			ParkourController.WORLD_MASK, exc
		))
		if hit_top.is_empty():
			continue
		var tn: Vector3 = hit_top["normal"]
		var tp: Vector3 = hit_top["position"]
		if tn.y <= 0.7:
			continue
		if tp.y > maximum_edge_y:
			continue
		var dy := tp.y - center.y
		var in_band := (dy >= -0.18 and dy <= 0.44) or (dy >= -0.575 and dy < -0.18 and _actor.velocity.y <= 1.5)
		if not in_band:
			continue

		var edge := Vector3(wp.x, tp.y, wp.z)
		if _actor.traversal_segment_clear(_actor.global_position, _ledge_feet(_actor, edge, wn_xz)):
			return {"edge": edge, "normal": wn_xz, "support": hit_wall["collider"] as Node3D}
	return {}

static func _ledge_feet(_actor: ParkourController, edge: Vector3, wn: Vector3) -> Vector3:
	return edge + wn * (_actor.config.capsule_radius + 0.015) + Vector3.UP * (0.06 - _actor._current_half_height())

static func _try_move_to_ledge(_actor: ParkourController, edge: Vector3, wn: Vector3, capsule_pad: float = 0.0) -> bool:
	var target_edge := edge + wn.normalized() * capsule_pad
	if not _actor.try_move_traversal(_ledge_feet(_actor, target_edge, wn)):
		return false
	var face := (-wn).normalized()
	_actor.rotation.y = atan2(-face.x, -face.z)
	return true

static func _capture_ledge_local_frame(_actor: ParkourController) -> void:
	if not is_instance_valid(_actor.ledge_support):
		_actor._ledge_local_frame_valid = false
		return
	_actor._ledge_local_edge = _actor.ledge_support.to_local(_actor.ledge_edge_point)
	_actor._ledge_local_normal = (_actor.ledge_support.global_basis.inverse() * _actor.ledge_wall_normal).normalized()
	_actor._ledge_local_frame_valid = true

static func _refresh_ledge_local_frame(_actor: ParkourController) -> bool:
	if not _actor._ledge_local_frame_valid:
		if is_instance_valid(_actor.ledge_support):
			_capture_ledge_local_frame(_actor)
		return true
	if not is_instance_valid(_actor.ledge_support):
		return false
	_actor.ledge_edge_point = _actor.ledge_support.to_global(_actor._ledge_local_edge)
	_actor.ledge_wall_normal = (_actor.ledge_support.global_basis * _actor._ledge_local_normal).slide(Vector3.UP).normalized()
	return not _actor.ledge_wall_normal.is_zero_approx()

static func _hold_current_ledge(_actor: ParkourController) -> void:
	if not _try_move_to_ledge(_actor, _actor.ledge_edge_point, _actor.ledge_wall_normal, _actor.ledge_capsule_pad):
		_drop_ledge_traversal(_actor)
		return
	_actor.shimmy_path_samples.clear()
	_actor.shimmy_phase = 0.0
	_actor._shimmy_direction_sign = 0.0
	_actor._shimmy_returning = false
	_actor._play_anim("LedgeHang")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeHang"))

static func _update_ledge_hang(_actor: ParkourController, delta: float) -> void:
	_actor.ledge_hang_time += delta
	_actor._ledge_travel_velocity = Vector3.ZERO
	if not _refresh_ledge_local_frame(_actor):
		_drop_ledge_traversal(_actor)
		return
	if _actor.adaptive_grounded_movement and not ParkourLedgeShimmyMode._ledge_supports_current_edge(_actor, true):
		_drop_ledge_traversal(_actor)
		return
	if not _try_move_to_ledge(_actor, _actor.ledge_edge_point, _actor.ledge_wall_normal, _actor.ledge_capsule_pad):
		_drop_ledge_traversal(_actor)
		return
	if _actor.ledge_hang_time >= _actor._adaptive_ledge_entry_duration:
		_actor._play_anim("LedgeHang")

	var move_in := _actor.chibi_input.move_vec if _actor.chibi_input else Vector2.ZERO
	if not is_zero_approx(_actor._ledge_one_hand_horizontal_release_sign):
		if absf(move_in.x) <= 0.35 or signf(move_in.x) != _actor._ledge_one_hand_horizontal_release_sign:
			_actor._ledge_one_hand_horizontal_release_sign = 0.0
		else:
			move_in.x = 0.0
	if _actor._ledge_catch_settle_time > 0.0:
		move_in.x = 0.0
	if absf(move_in.x) > 0.35 and _actor.ledge_shimmy_cooldown <= 0.0:
		var sign_x := 1.0 if move_in.x > 0.0 else -1.0
		if not ParkourLedgeShimmyMode._try_start_shimmy(_actor, sign_x):
			_actor._ledge_transfer.remember_blocked_shimmy_direction(sign_x)
			_actor._ledge_transfer.remember_direction(move_in)
			if _actor.corner_turn_cooldown <= 0.0 and ParkourLedgeCornerMode._try_start_ledge_corner(_actor, sign_x):
				return

static func _drop_ledge_traversal(_actor: ParkourController, exit_velocity: Vector3 = Vector3.DOWN) -> void:
	_actor.ledge_grab_cooldown = 0.42
	_actor.ledge_capsule_pad = 0.0
	_actor._ledge_transfer.clear_blocked_shimmy_direction()
	ParkourMantleMode._finish_traversal(_actor, exit_velocity)

static func _arm_auto_traversal_regrab_suppression(_actor: ParkourController) -> void:
	_actor._auto_traversal_regrab_suppressed = true

static func _tick_auto_traversal_regrab_suppression(_actor: ParkourController) -> bool:
	if _actor._auto_traversal_regrab_suppressed and _actor.is_on_floor():
		_actor._auto_traversal_regrab_suppressed = false
	return _actor._auto_traversal_regrab_suppressed
