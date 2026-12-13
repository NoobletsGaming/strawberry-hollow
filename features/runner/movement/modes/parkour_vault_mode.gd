class_name ParkourVaultMode
extends RefCounted

static func _try_start_speed_vault(_actor: ParkourController) -> bool:
	var space := _actor.get_world_3d().direct_space_state
	var exc: Array[RID] = [_actor.get_rid()]
	var center := _actor.get_capsule_center()
	var feet_y := _actor.global_position.y
	var fwd := Vector3(-_actor.global_transform.basis.z.x, 0.0, -_actor.global_transform.basis.z.z).normalized()

	var low_origin := center - Vector3(0.0, 0.36, 0.0)
	var hit_front := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		low_origin, low_origin + fwd * _actor.config.vault_detect_distance, ParkourController.WORLD_MASK, exc
	))
	if hit_front.is_empty():
		return false
	if _actor._has_dedicated_traversal(hit_front["collider"], int(hit_front.get("shape", -1))):
		return false
	var n: Vector3 = hit_front["normal"]
	if fwd.dot(n) >= -0.45:
		return false

	var vault_dir := Vector3(-n.x, 0.0, -n.z).normalized()
	var pt_front: Vector3 = hit_front["position"]

	# Top surface ray 30 cm into obstacle
	var top_xz := pt_front + vault_dir * 0.30
	var hit_top := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(top_xz.x, feet_y + 1.35, top_xz.z),
		Vector3(top_xz.x, feet_y + 0.05, top_xz.z),
		ParkourController.WORLD_MASK, exc
	))
	if hit_top.is_empty():
		return false
	if hit_top["collider"] != hit_front["collider"] or (hit_top["normal"] as Vector3).y < 0.7:
		return false
	var top_pt: Vector3 = hit_top["position"]
	var obs_h := top_pt.y - feet_y
	if obs_h < _actor.config.vault_min_height or obs_h > _actor.config.vault_max_height:
		return false

	# Far-side clearance ray
	var far_xz := pt_front + vault_dir * _actor.config.vault_clearance_depth
	var hit_far := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(far_xz.x, top_pt.y + 0.70, far_xz.z),
		Vector3(far_xz.x, top_pt.y - 1.60, far_xz.z),
		ParkourController.WORLD_MASK, exc
	))
	if hit_far.is_empty() or (hit_far["normal"] as Vector3).y < 0.7:
		return false
	var far_pt: Vector3 = hit_far["position"]
	if far_pt.y >= top_pt.y - 0.25:
		return false

	var front := Vector3(pt_front.x, top_pt.y, pt_front.z)
	var back_probe := front - Vector3.UP * 0.08
	var hit_back := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		back_probe + vault_dir * _actor.config.vault_clearance_depth, back_probe, ParkourController.WORLD_MASK, exc
	))
	if hit_back.is_empty() or hit_back["collider"] != hit_front["collider"]:
		return false
	var back: Vector3 = hit_back["position"]
	var plant := front - vault_dir * (_actor.config.capsule_radius - 0.045)
	plant.y = maxf(_actor.global_position.y, top_pt.y - 0.12)
	var lift := Vector3(plant.x, maxf(plant.y, top_pt.y + 0.025), plant.z)
	var clear := back + vault_dir * (_actor.config.capsule_radius + 0.03)
	clear.y = lift.y
	var finish := far_pt + Vector3.UP * 0.02
	if (finish - clear).dot(vault_dir) <= 0.0:
		return false
	_actor._vault_points = PackedVector3Array([_actor.global_position, plant, lift, clear, finish])
	if not _actor._traversal_path_clear(func(t: float) -> Vector3: return _vault_position(_actor, t)):
		return false

	_actor._vault_alpha = 0.0
	_actor._vault_duration = clampf(lerpf(_actor.config.vault_base_duration, _actor.config.vault_base_duration * 0.88, _actor.flow_level), 0.25, 2.0)
	var entry_speed := Vector2(_actor.velocity.x, _actor.velocity.z).length()
	var exit_speed := clampf(entry_speed, _actor.config.base_run_speed, _actor.config.max_flow_speed)
	_actor._vault_exit_velocity = vault_dir * exit_speed
	_actor.ledge_edge_point = front
	_actor.ledge_wall_normal = -vault_dir

	_actor.coyote_timer = 0.0
	_actor.jump_buffer_timer = 0.0
	_actor.rotation.y = atan2(-vault_dir.x, -vault_dir.z)
	_actor.velocity = Vector3.ZERO
	_actor.add_flow_boost(_actor.config.vault_flow_boost)
	if _actor.juice:
		_actor.juice.play_sfx("Vault")
	_actor._play_action("SpeedVault", _actor._vault_duration)
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"SpeedVault"))
	return true

static func _vault_position(_actor: ParkourController, phase: float) -> Vector3:
	for segment in range(ParkourController.VAULT_PHASES.size() - 1):
		if phase <= ParkourController.VAULT_PHASES[segment + 1]:
			var progress := smoothstep(ParkourController.VAULT_PHASES[segment], ParkourController.VAULT_PHASES[segment + 1], phase)
			return _actor._vault_points[segment].lerp(_actor._vault_points[segment + 1], progress)
	return _actor._vault_points[-1]

static func _update_speed_vault(_actor: ParkourController, delta: float) -> void:
	var phase := minf(1.0, _actor._vault_alpha + delta / _actor._vault_duration)
	if not _actor.try_move_traversal(_vault_position(_actor, phase)):
		ParkourMantleMode._finish_traversal(_actor, Vector3.DOWN)
		return
	_actor._vault_alpha = phase
	if _actor.anim_ctrl != null:
		_actor.anim_ctrl.set_traversal_phase("SpeedVault", _actor._vault_alpha)
	if _actor._vault_alpha >= 1.0:
		ParkourMantleMode._finish_traversal(_actor, _actor._vault_exit_velocity)
		if _actor.adaptive_grounded_movement and _actor.anim_ctrl != null:
			_begin_adaptive_vault_landing(_actor)

static func _begin_adaptive_vault_landing(_actor: ParkourController) -> void:
	var floor := _actor.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(
			_actor.global_position + Vector3.UP * 0.06, _actor.global_position - Vector3.UP * 0.14,
			ParkourController.WORLD_MASK, [_actor.get_rid()]
		)
	)
	var normal: Vector3 = floor.get("normal", Vector3.ZERO)
	if normal.y < cos(_actor.floor_max_angle):
		return
	var drop := maxf(0.0, _actor._vault_points[-2].y - (floor["position"] as Vector3).y)
	var descent_time := (1.0 - ParkourController.VAULT_PHASES[-2]) * _actor._vault_duration
	var arrival := _actor._vault_exit_velocity - Vector3.UP * (drop / maxf(descent_time, 0.01))
	var impact := maxf(0.0, -arrival.dot(normal))
	if impact > 0.2 and _actor.jump_buffer_timer <= 0.0:
		_actor.anim_ctrl.begin_running_landing(impact)
