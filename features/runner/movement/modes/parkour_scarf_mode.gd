class_name ParkourScarfMode
extends RefCounted

## Read-only eligibility check shared by Jump input and the touch HUD.
static func can_deploy_scarf(_actor: ParkourController) -> bool:
	if not _actor.is_inside_tree() or _actor.config == null or _actor.current_state != "Locomotion":
		return false
	if _actor.is_on_floor() or _actor.coyote_timer > 0.0 or _actor._jump_sequence == ParkourController.JumpSequence.FIRST_JUMP or _actor._scarf_glide_used_this_airtime:
		return false
	if _actor.scarf_glide_phase != &"stowed":
		return false
	if _actor.velocity.y >= 0.0 and _actor._jump_sequence != ParkourController.JumpSequence.SECOND_JUMP:
		return false
	if _actor._swim_recovery_time > 0.0:
		return false
	if _actor.pose_mod != null and is_instance_valid(_actor.pose_mod.dive_gear) and _actor.pose_mod.dive_gear.gesture_weight > 0.001:
		return false
	var space := _actor.get_world_3d().direct_space_state
	# After the double jump, a quick third tap can deploy during the second rise.
	# Always check directly below Chibi so a nearby deck also blocks an ascent.
	var floor_clearance := PhysicsRayQueryParameters3D.create(
		_actor.global_position + Vector3.UP * 0.04,
		_actor.global_position - Vector3.UP * _actor.config.scarf_glide_floor_buffer,
		ParkourController.WORLD_MASK,
		[_actor.get_rid()]
	)
	if not space.intersect_ray(floor_clearance).is_empty():
		return false
	var capsule_height := _actor._current_half_height() * 2.0
	# Allow the cloth to pass over both hands and inflate above the capsule.
	var clearance_size := Vector3(1.9, maxf(_actor.config.scarf_glide_headroom, 0.01), 1.30)
	if _actor._scarf_glide_clearance.size != clearance_size:
		_actor._scarf_glide_clearance.size = clearance_size
	var overhead_clearance := PhysicsShapeQueryParameters3D.new()
	overhead_clearance.shape = _actor._scarf_glide_clearance
	overhead_clearance.transform = Transform3D(
		_actor.global_basis.orthonormalized(), _actor.global_position + Vector3.UP * (capsule_height + clearance_size.y * 0.5)
	)
	overhead_clearance.collision_mask = ParkourController.WORLD_MASK
	overhead_clearance.exclude = [_actor.get_rid()]
	return space.intersect_shape(overhead_clearance, 1).is_empty()

static func _start_scarf_deploy(_actor: ParkourController) -> void:
	_actor._jump_sequence = ParkourController.JumpSequence.NONE
	_actor._wall_run_entry_armed = false
	_actor._scarf_glide_used_this_airtime = true
	_actor.scarf_glide_phase = &"deploy"
	_actor.scarf_glide_progress = 0.0
	_actor.scarf_glide_stow_open = 0.0

static func _consume_scarf_glide_cancel_action(_actor: ParkourController) -> bool:
	var physics_frame := Engine.get_physics_frames()
	if _actor._scarf_glide_cancel_action_frame == physics_frame:
		return true
	if _actor.current_state != "Locomotion" or _actor.is_on_floor():
		return false
	if _actor.scarf_glide_phase not in [&"deploy", &"glide"]:
		return false

	if _actor.scarf_glide_phase == &"deploy":
		_actor.scarf_glide_stow_open = clampf(_actor.scarf_glide_progress, 0.0, 1.0)
	else:
		_actor.scarf_glide_stow_open = 1.0
	_actor.scarf_glide_phase = &"cancel"
	_actor.scarf_glide_progress = 0.0
	_actor._scarf_glide_cancel_action_frame = physics_frame
	return true

static func _stow_scarf_glide(_actor: ParkourController) -> void:
	if _actor.scarf_glide_phase == &"deploy":
		_actor.scarf_glide_stow_open = clampf(_actor.scarf_glide_progress, 0.0, 1.0)
	elif _actor.scarf_glide_phase == &"glide":
		_actor.scarf_glide_stow_open = 1.0
	else:
		return
	_actor.scarf_glide_phase = &"stow"
	_actor.scarf_glide_progress = 0.0

static func _clear_scarf_glide_phase(_actor: ParkourController, preserve_stow_open: bool = false, reset_used: bool = false) -> void:
	if preserve_stow_open and _actor.scarf_glide_phase == &"deploy":
		_actor.scarf_glide_stow_open = clampf(_actor.scarf_glide_progress, 0.0, 1.0)
	elif preserve_stow_open and _actor.scarf_glide_phase == &"glide":
		_actor.scarf_glide_stow_open = 1.0
	elif preserve_stow_open and _actor.scarf_glide_phase == &"cancel":
		_actor.scarf_glide_stow_open = 0.0
	elif not preserve_stow_open:
		_actor.scarf_glide_stow_open = 0.0
	_actor.scarf_glide_phase = &"stowed"
	_actor.scarf_glide_progress = 0.0
	_actor.scarf_glide_bank = 0.0
	_actor.scarf_glide_touchdown = false
	if reset_used:
		_actor._scarf_glide_used_this_airtime = false

static func _advance_scarf_glide(_actor: ParkourController, delta: float) -> void:
	if _actor.current_state != "Locomotion" and _actor.scarf_glide_phase in [&"deploy", &"glide"]:
		_stow_scarf_glide(_actor)
	match _actor.scarf_glide_phase:
		&"deploy":
			_actor.scarf_glide_progress = minf(
				_actor.scarf_glide_progress + delta / maxf(_actor.config.scarf_glide_deploy_duration, 0.001), 1.0
			)
			if _actor.scarf_glide_progress >= 1.0:
				_actor.scarf_glide_phase = &"glide"
				_actor.scarf_glide_progress = 1.0
		&"glide":
			_actor.scarf_glide_progress = 1.0
		&"stow":
			_actor.scarf_glide_progress = minf(
				_actor.scarf_glide_progress + delta / maxf(_actor.config.scarf_glide_stow_duration, 0.001), 1.0
			)
			if _actor.scarf_glide_progress >= 1.0:
				_actor.scarf_glide_phase = &"stowed"
				_actor.scarf_glide_progress = 0.0
				_actor.scarf_glide_touchdown = false
		&"cancel":
			_actor.scarf_glide_progress = minf(
				_actor.scarf_glide_progress + delta / maxf(_actor.config.scarf_glide_cancel_duration, 0.001), 1.0
			)
			if _actor.scarf_glide_progress >= 1.0:
				_actor.scarf_glide_phase = &"stowed"
				_actor.scarf_glide_progress = 0.0
				_actor.scarf_glide_stow_open = 0.0
	if _actor.current_state != "Locomotion" or _actor.scarf_glide_phase in [&"stowed", &"stow", &"cancel"]:
		_update_scarf_bank(_actor, 0.0, delta, 0.0)

static func _scarf_glide_open_amount(_actor: ParkourController) -> float:
	if _actor.scarf_glide_phase == &"glide":
		return 1.0
	if _actor.scarf_glide_phase == &"deploy":
		return clampf(_actor.scarf_glide_progress, 0.0, 1.0)
	return 0.0

static func _update_scarf_bank(_actor: ParkourController, lateral_input: float, delta: float, glide_open: float) -> void:
	var target := clampf(lateral_input, -1.0, 1.0) * clampf(glide_open, 0.0, 1.0)
	var response := maxf(_actor.config.scarf_glide_bank_response, 0.0)
	_actor.scarf_glide_bank = clampf(
		lerpf(_actor.scarf_glide_bank, target, 1.0 - exp(-response * delta)), -1.0, 1.0
	)
