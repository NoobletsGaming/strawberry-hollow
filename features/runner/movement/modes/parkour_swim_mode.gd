class_name ParkourSwimMode
extends RefCounted

static func get_active_water(_actor: ParkourController) -> WaterBody3D:
	return _actor._active_water_body if is_instance_valid(_actor._active_water_body) else null

static func set_active_water_body(_actor: ParkourController, water_body: WaterBody3D) -> void:
	_actor._active_water_body = water_body if is_instance_valid(water_body) else null
	_actor._pool_surface_y = _actor._active_water_body.get_surface_height_at(_actor.global_position) if _actor._active_water_body != null else 0.0

static func enter_pool_swim(_actor: ParkourController, water_body: WaterBody3D, surface_y: float) -> void:
	set_active_water_body(_actor, water_body)
	_actor._pool_surface_y = surface_y
	_actor._swim_recovery_time = 0.0
	# Preserve the last grounded stride. Swim acceleration takes over from this velocity.
	_actor.was_falling = false
	_actor.peak_fall_speed = 0.0
	_actor.air_time = 0.0
	_actor.coyote_timer = 0.0
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"PoolSwim"))

static func update_pool_swim_visuals(
	_actor: ParkourController,
	surface_y: float, surface_weight: float, tread_weight: float, swim_pitch_deg: float,
	speed_ratio: float, turn: float, dive: float, rise: float, glide: float
) -> void:
	_actor._pool_surface_y = surface_y
	_actor._pool_underwater_weight = 1.0 - surface_weight
	if _actor.anim_ctrl:
		var cadence := 0.46 + 0.70 * clampf(speed_ratio, 0.0, 1.0)
		_actor.anim_ctrl.set_swim_blend(surface_weight, tread_weight, cadence, glide)
		_actor.current_anim_label = "Swim"
	if _actor.pose_mod != null:
		_actor.pose_mod.set_swim_pose(turn, dive, rise, glide)
	if _actor.visual_pivot != null:
		var pivot := Vector3(0.0, 0.52, 0.0)
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(swim_pitch_deg))
		tilt *= Basis(Vector3.BACK, deg_to_rad(8.0 * turn))
		var origin := pivot + tilt * (_actor._visual_rest_transform.origin - pivot)
		_actor.visual_pivot.transform = Transform3D(tilt * _actor._visual_rest_transform.basis, origin)

static func exit_pool_swim(_actor: ParkourController, clear_active_water: bool = true) -> void:
	if clear_active_water:
		set_active_water_body(_actor, null)
	_actor._pool_underwater_weight = 0.0
	if _actor.visual_pivot != null:
		_actor._swim_exit_pose = _actor.visual_pivot.transform
		_actor._swim_recovery_time = ChibiAnimController.SWIM_GAIT_BLEND_TIME
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))

static func _update_swim_recovery(_actor: ParkourController, delta: float) -> void:
	if _actor._swim_recovery_time <= 0.0:
		return
	_actor._swim_recovery_time = maxf(0.0, _actor._swim_recovery_time - delta)
	if _actor.current_state != "Locomotion":
		_actor._swim_recovery_time = 0.0
		return
	var weight := 1.0 - _actor._swim_recovery_time / ChibiAnimController.SWIM_GAIT_BLEND_TIME
	_actor.visual_pivot.transform = _actor._swim_exit_pose.interpolate_with(_actor._visual_rest_transform, smoothstep(0.0, 1.0, weight))

static func try_climb_out_of_pool(_actor: ParkourController) -> bool:
	if _actor.ledge_grab_cooldown > 0.0:
		return false
	var ledge := ParkourLedgeHangMode._find_ledge(_actor)
	if ledge.is_empty() or not ParkourMantleMode._try_ledge_mantle(_actor, ledge["edge"], ledge["normal"], ledge.get("support") as Node3D):
		return false
	_actor.add_flow_boost(0.06)
	set_active_water_body(_actor, null)
	_actor._pool_underwater_weight = 0.0
	if _actor.visual_pivot != null:
		_actor.visual_pivot.transform = _actor._visual_rest_transform
	return true
