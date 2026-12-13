class_name ParkourRollMode
extends RefCounted

static func _start_land_roll(_actor: ParkourController) -> void:
	var horiz := Vector3(_actor.velocity.x, 0.0, _actor.velocity.z)
	_actor._roll_dir = horiz.normalized() if horiz.length_squared() > 0.05 else (-_actor.global_transform.basis.z).normalized()
	_actor._roll_timer = _actor.config.roll_duration
	_actor.roll_buffer_timer = 0.0
	_actor.add_flow_boost(_actor.config.roll_flow_boost)
	if _actor.juice:
		_actor.juice.trigger_squash(1.20, 0.78)
		_actor.juice.play_sfx("Roll")
		_actor.juice.spawn_dust(_actor.global_position)
	_actor._play_action("LandRoll", _actor.config.roll_duration, 0.05)
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LandRoll"))

static func _update_land_roll(_actor: ParkourController, delta: float) -> void:
	_actor._roll_timer -= delta
	_actor.velocity.x = _actor._roll_dir.x * _actor.config.roll_speed
	_actor.velocity.z = _actor._roll_dir.z * _actor.config.roll_speed
	_actor.velocity.y -= _actor.config.gravity * delta
	_actor.move_and_slide()
	if _actor._roll_timer <= 0.0:
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"Locomotion"))
