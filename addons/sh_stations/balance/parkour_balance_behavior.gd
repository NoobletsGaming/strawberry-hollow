class_name ParkourBalanceBehavior
extends ParkourStationBehavior

## Beam and rope share actor-local footing, entry blending and movement rules.
const Footing := preload("res://addons/sh_stations/balance/balance_footing.gd")
const BALANCE_COOLDOWN_SECONDS := 0.35
const BALANCE_WALK_SPEED := 1.70
const BALANCE_INPUT_THRESHOLD := 0.12
const BALANCE_TURN_THRESHOLD := 0.65
const BALANCE_MAX_UPWARD_SPEED := 1.5
const BALANCE_JUMP_OFF_SPEED := 3.8
const BALANCE_ROPE_APPROACH_MIN_INTENT_SQ := 0.0001
const BALANCE_EXIT_CLEARANCE := 0.85
const BALANCE_EXIT_HEIGHT_CLEARANCE := 0.55
const BALANCE_ROPE_GRIP_LOCK_WEIGHT := 0.95
const BALANCE_ROPE_GUIDE_LEAD_ANGLE := 0.55
const BALANCE_ROPE_GUIDE_APPROACH_ANGLE := -0.80
const BALANCE_ROPE_GUIDE_CLEARANCE_RADIUS_SCALE := 2.5
const BALANCE_ENTRY_BLEND_SPEED := 2.8
const BALANCE_ENTRY_MIN_DURATION := 0.10
const BALANCE_ENTRY_MAX_DURATION := 0.18
const BALANCE_ENTRY_SETTLE_LOAD := 0.14
const BALANCE_ENTRY_MAX_CARRY_SPEED := 2.60

var cooldown := 0.0
var progress := 0.0
var direction := 1.0
var _is_rope := false
var _moving_on_entry := false
var _footing := Footing.new()
var _rope_guide_bend: ParkourStationBalanceBend
var _rope_guide_bend_identity := -1
var _rope_guide_axis := Vector3.ZERO
var _entry_offset := Vector3.ZERO
var _entry_elapsed := 0.0
var _entry_duration := 0.0
var _entry_carry_speed := 0.0
var _exit_support_ref: WeakRef


func movement_mode() -> StringName:
	return &"BalanceRope" if _is_rope else &"BalanceBeam"


func tick_cooldown(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	if _exit_support_ref == null:
		return
	var support := _exit_support_ref.get_ref() as ParkourStationBalanceSupport
	if not is_instance_valid(support) or not is_instance_valid(character):
		_exit_support_ref = null
		return
	var nearest := support.get_balance_feet_at(support.get_balance_progress(character.global_position))
	var offset := character.global_position - nearest
	if Vector2(offset.x, offset.z).length() > BALANCE_EXIT_CLEARANCE \
		or absf(offset.y) > BALANCE_EXIT_HEIGHT_CLEARANCE:
		_exit_support_ref = null


func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	if offer == null or offer.contact == null or not is_instance_valid(character):
		return ParkourStationEntryResult.reject(&"invalid_offer")
	var support := offer.support as ParkourStationBalanceSupport
	if support == null or support.get_balance_length() <= 0.0:
		return ParkourStationEntryResult.reject(&"invalid_support")
	if cooldown > 0.0 or (_exit_support_ref != null and _exit_support_ref.get_ref() == support):
		return ParkourStationEntryResult.reject(&"cooldown")
	if (not offer.contact.was_on_floor and offer.contact.impact_velocity > BALANCE_MAX_UPWARD_SPEED) \
		or character.velocity.y > BALANCE_MAX_UPWARD_SPEED:
		return ParkourStationEntryResult.reject(&"wrong_contact")
	var is_rope := offer.mode == ParkourStationOffer.Mode.BALANCE_ROPE
	if offer.contact.opportunity == ParkourStationContact.Opportunity.LANDING:
		if is_rope:
			var rope_cap := offer.source as ParkourBalanceRopeCapability
			if rope_cap != null and rope_cap.make_landing_offer(offer.contact) == null:
				return ParkourStationEntryResult.reject(&"invalid_contact")
		else:
			var beam_cap := offer.source as ParkourBalanceBeamCapability
			if beam_cap != null and beam_cap.make_landing_offer(offer.contact) == null:
				return ParkourStationEntryResult.reject(&"invalid_contact")
	elif not (is_rope and offer.contact.opportunity == ParkourStationContact.Opportunity.ENDPOINT):
		return ParkourStationEntryResult.reject(&"wrong_contact")
	var entry_progress := _entry_progress(offer.mode, support, offer.contact.actor_position)
	var target := support.get_balance_feet_at(entry_progress)
	if not target.is_finite():
		return ParkourStationEntryResult.reject(&"invalid_support")
	if not interactor.traversal_segment_clear(character.global_position, target, _clearance_excludes(support)):
		return ParkourStationEntryResult.reject(&"blocked")
	return ParkourStationEntryResult.accept()


func can_enter(offer: ParkourStationOffer) -> bool:
	if offer == null or offer.contact == null or not is_instance_valid(character):
		return false
	var support := offer.support as ParkourStationBalanceSupport
	if support == null or support.get_balance_length() <= 0.0:
		return false
	var entry_progress := _entry_progress(offer.mode, support, offer.contact.actor_position)
	var target := support.get_balance_feet_at(entry_progress)
	return target.is_finite() and interactor.traversal_segment_clear(
		character.global_position, target, _clearance_excludes(support)
	)


func enter(offer: ParkourStationOffer) -> bool:
	if not can_enter(offer):
		return false
	var support := offer.support as ParkourStationBalanceSupport
	var length := support.get_balance_length()
	var entry_progress := _entry_progress(offer.mode, support, offer.contact.actor_position)
	var target := support.get_balance_feet_at(entry_progress)
	var start_pos := character.global_position
	var entry_planar_vel := Vector3(character.velocity.x, 0.0, character.velocity.z)
	if not character.begin_external_control(true):
		return false
	_is_rope = offer.mode == ParkourStationOffer.Mode.BALANCE_ROPE
	progress = entry_progress
	var axis := support.get_balance_axis_at(progress)
	var wish := _wish_direction()
	var wish_along := wish.dot(axis)
	var vel_along := entry_planar_vel.dot(axis)
	if absf(wish_along) > BALANCE_INPUT_THRESHOLD:
		direction = signf(wish_along)
	elif absf(vel_along) > 0.25:
		direction = signf(vel_along)
	else:
		direction = 1.0 if interactor.actor_planar_forward().dot(axis) >= 0.0 else -1.0
	_footing.reset(progress, direction, length)
	_rope_guide_bend = null
	_rope_guide_bend_identity = -1
	_rope_guide_axis = Vector3.ZERO
	_entry_offset = start_pos - target
	_entry_elapsed = 0.0
	_entry_duration = clampf(_entry_offset.length() / BALANCE_ENTRY_BLEND_SPEED,
		BALANCE_ENTRY_MIN_DURATION, BALANCE_ENTRY_MAX_DURATION)
	_entry_carry_speed = clampf(vel_along, -BALANCE_ENTRY_MAX_CARRY_SPEED, BALANCE_ENTRY_MAX_CARRY_SPEED)
	_moving_on_entry = absf(wish_along) > BALANCE_INPUT_THRESHOLD or absf(vel_along) > 0.25
	var initial_vel_hint := axis * _entry_carry_speed if _moving_on_entry else Vector3.ZERO
	character.step_external_motion(start_pos, initial_vel_hint, axis * direction, 0.0, true)
	return true


func committed(raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationBalanceSupport
	interactor.set_balance_presentation(true, _footing.walk_phase() if _moving_on_entry else -1.0)
	_update_pose_targets(support)


func exit(reason: StringName, support: ParkourStationSupport) -> void:
	interactor.set_balance_presentation(false)
	if reason in [&"jumped", &"dropped", &"completed"] and is_instance_valid(support):
		_exit_support_ref = weakref(support)
	if is_instance_valid(character) and character.is_external_control_active() and reason != &"reset":
		var velocity := Vector3.DOWN * 1.5 if reason == &"support_lost" else (
			Vector3.DOWN if reason == &"blocked" or reason == &"dropped" else Vector3.ZERO)
		character.end_external_control(velocity)
	_clear_runtime()


func reset() -> void:
	if interactor != null:
		interactor.set_balance_presentation(false)
	cooldown = 0.0
	_exit_support_ref = null
	_clear_runtime()


func _clear_runtime() -> void:
	progress = 0.0
	direction = 1.0
	_is_rope = false
	_moving_on_entry = false
	_rope_guide_bend = null
	_rope_guide_bend_identity = -1
	_rope_guide_axis = Vector3.ZERO
	_entry_offset = Vector3.ZERO
	_entry_elapsed = 0.0
	_entry_duration = 0.0
	_entry_carry_speed = 0.0


func _entry_progress(
	mode: ParkourStationOffer.Mode,
	support: ParkourStationBalanceSupport,
	position: Vector3
) -> float:
	var length := support.get_balance_length()
	if mode == ParkourStationOffer.Mode.BALANCE_BEAM:
		var margin := minf(0.15, length * 0.25)
		return clampf(support.get_balance_progress(position), margin, length - margin)
	return clampf(support.get_balance_progress(position), 0.08, length - 0.08)


func update(delta: float, raw_support: ParkourStationSupport) -> void:
	var is_rope := _is_rope
	var support := raw_support as ParkourStationBalanceSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled) \
		or support.get_balance_length() <= 0.0:
		cooldown = BALANCE_COOLDOWN_SECONDS
		request_release(&"support_lost")
		return
	if character.was_jump_pressed_last_tick():
		cooldown = BALANCE_COOLDOWN_SECONDS
		var launch_pos := support.get_balance_feet_at(progress)
		var launch_vel := interactor.actor_planar_forward() * BALANCE_JUMP_OFF_SPEED \
			+ Vector3.UP * character.jump_velocity
		character.launch(launch_vel, launch_pos)
		request_release(&"jumped")
		return
	if character.was_slide_pressed_last_tick():
		cooldown = BALANCE_COOLDOWN_SECONDS
		request_release(&"dropped")
		return

	var previous_progress := progress
	var wish := _wish_direction()
	var axis := support.get_balance_axis_at(progress)
	var along := wish.dot(axis)
	if is_rope:
		var bend := support.get_balance_bend_at(
			progress, support.get_balance_bend_exit_distance()
		)
		var bend_identity := bend.identity if bend != null else -1
		if bend_identity != _rope_guide_bend_identity:
			_rope_guide_bend = bend
			_rope_guide_bend_identity = bend_identity
			if bend != null:
				var entry := bend.start - 0.14 if direction > 0.0 else bend.end + 0.14
				_rope_guide_axis = support.get_balance_axis_at(entry)
		if bend != null:
			var guide := wish.dot(_rope_guide_axis)
			if absf(guide) >= absf(along):
				along = guide
	else:
		along = clampf(along, -1.0, 1.0)

	var speed := 0.0
	if absf(along) > BALANCE_INPUT_THRESHOLD:
		direction = signf(along)
		speed = clampf(along, -1.0, 1.0) * BALANCE_WALK_SPEED
	var face := axis * direction
	var yaw := atan2(-face.x, -face.z)
	var turn_angle := absf(angle_difference(character.global_rotation.y, yaw))
	var facing_dir := face
	if turn_angle > BALANCE_TURN_THRESHOLD:
		facing_dir = face if _footing.prepare_turn(progress) else Vector3.ZERO
		speed = 0.0
	if _footing.is_settling():
		speed = 0.0

	if _entry_elapsed < _entry_duration:
		_entry_elapsed = minf(_entry_elapsed + delta, _entry_duration)
	var entry_t := 1.0
	if _entry_duration > 0.0:
		entry_t = smoothstep(0.0, 1.0, _entry_elapsed / _entry_duration)
	if entry_t < 1.0 and not is_zero_approx(speed) and signf(_entry_carry_speed) == signf(speed) \
		and absf(_entry_carry_speed) > absf(speed):
		speed = lerpf(_entry_carry_speed, speed, entry_t)

	var balance_length := support.get_balance_length()
	var next_progress := clampf(progress + speed * delta, 0.0, balance_length)
	var next_feet := support.get_balance_feet_at(next_progress)
	if not is_zero_approx(speed) and interactor.traversal_segment_clear(character.global_position, next_feet, _clearance_excludes(support)):
		progress = next_progress
	else:
		next_feet = support.get_balance_feet_at(progress)
		if not is_zero_approx(speed):
			speed = 0.0
	_footing.advance(previous_progress, progress, delta)

	var moved := not is_equal_approx(progress, previous_progress)
	var at_end := (moved and (progress <= 0.001 or progress >= balance_length - 0.001)) \
		if is_rope else (not is_zero_approx(speed) and (progress <= 0.05 or progress >= balance_length - 0.05))
	if at_end:
		cooldown = BALANCE_COOLDOWN_SECONDS
		var exit_axis := support.get_balance_axis_at(progress)
		character.end_external_control(exit_axis * speed, next_feet)
		request_release(&"completed")
		return

	var blended_feet := next_feet + _entry_offset * (1.0 - entry_t)
	var settle_load := sin(PI * entry_t) * BALANCE_ENTRY_SETTLE_LOAD if entry_t < 1.0 else 0.0
	var vel_hint := (blended_feet - character.global_position) / maxf(delta, 0.001) \
		if (moved or entry_t < 1.0) else Vector3.ZERO
	character.step_external_motion(blended_feet, vel_hint, facing_dir, settle_load, true)
	interactor.set_balance_presentation(true, _footing.walk_phase() if moved else -1.0)
	_update_pose_targets(support)


func _wish_direction() -> Vector3:
	if not is_instance_valid(character):
		return Vector3.ZERO
	return character.get_intent_direction()


func try_grounded_entry(registry: ParkourStationRegistry) -> bool:
	if cooldown > 0.0 or registry == null:
		return false
	if not is_instance_valid(character):
		return false
	var wish := _wish_direction()
	if wish.length_squared() < BALANCE_ROPE_APPROACH_MIN_INTENT_SQ:
		return false
	var impact_velocity := character.last_pre_move_vertical_speed()
	var was_on_floor := character.was_grounded_before_last_move()
	if not was_on_floor and impact_velocity > BALANCE_MAX_UPWARD_SPEED:
		return false
	var contact: ParkourStationContact = interactor.capture_station_contact(
		ParkourStationContact.Opportunity.ENDPOINT, impact_velocity, was_on_floor,
		Vector3(wish.x, 0.0, wish.z).normalized())
	var offers: Array[ParkourStationOffer] = []
	for candidate in registry.get_balance_endpoint_capabilities():
		var support := candidate as ParkourStationBalanceSupport
		if not is_instance_valid(support) or not support.enabled or not support.is_available() \
			or support.get_station_mode() != ParkourStationOffer.Mode.BALANCE_ROPE:
			continue
		for offer in support.make_endpoint_offers(contact):
			if offer != null:
				offers.append(offer)
	var winner: ParkourStationOffer = interactor.choose_station_offer(offers)
	return interactor.request_station_entry(winner).accepted if winner != null else false


func _clearance_excludes(support: ParkourStationBalanceSupport) -> Array[RID]:
	var excludes: Array[RID] = []
	if not is_instance_valid(support):
		return excludes
	var body := support.resolved_support_body()
	if is_instance_valid(body):
		excludes.append(body.get_rid())
	var rope_cap := support as ParkourBalanceRopeCapability
	if rope_cap != null:
		for post_path in rope_cap.ordered_post_paths:
			var post_node := rope_cap.get_node_or_null(post_path) as CollisionObject3D
			if is_instance_valid(post_node):
				excludes.append(post_node.get_rid())
	return excludes


func _update_pose_targets(support: ParkourStationBalanceSupport) -> void:
	if support == null or interactor.get_pose_receiver() == null:
		return
	var support_node: Node3D = support.resolved_support_body()
	if not is_instance_valid(support_node) or not support_node.is_inside_tree():
		support_node = support
	if not support_node.is_inside_tree():
		return
	var support_inv := support_node.global_transform.affine_inverse()
	var actor_forward: Vector3 = interactor.actor_planar_forward()
	var entry_t := 1.0
	if _entry_duration > 0.0:
		entry_t = smoothstep(0.0, 1.0, _entry_elapsed / _entry_duration)
	var foot_entry_offset := _entry_offset * (1.0 - entry_t)
	for side in 2:
		var slot := ShSupportTarget.SLOT_LEFT_FOOT if side == 0 else ShSupportTarget.SLOT_RIGHT_FOOT
		var foot_local := _footing.foot_at(side, 1.0)
		var surface := support.get_balance_foot_surface(foot_local)
		var normal := surface.basis.y.normalized()
		if normal.length_squared() < 1e-6:
			normal = Vector3.UP
		var contact_fwd := actor_forward.slide(normal)
		contact_fwd = contact_fwd.normalized() if contact_fwd.length_squared() > 1e-6 else actor_forward
		var world_contact := Transform3D(
			ShTwoBoneIK.basis_from_forward_up(contact_fwd, normal), surface.origin + foot_entry_offset)
		interactor.contacts.set_target(slot, support_node, support_inv * world_contact)
	_update_hand_targets(support, support_node, support_inv)


func _update_hand_targets(support: ParkourStationBalanceSupport, support_node: Node3D, support_inv: Transform3D) -> void:
	if not _is_rope:
		interactor.contacts.release(ShSupportTarget.SLOT_LEFT_HAND)
		interactor.contacts.release(ShSupportTarget.SLOT_RIGHT_HAND)
		return
	var grip_radius := support.get_balance_grip_radius()
	var bend := support.get_balance_bend_at(progress, support.get_balance_grip_reach_distance() + 0.04)
	for side in 2:
		var slot := ShSupportTarget.SLOT_LEFT_HAND if side == 0 else ShSupportTarget.SLOT_RIGHT_HAND
		var grip := support.get_balance_grip(side, progress, progress, direction)
		if grip.w <= 0.001:
			interactor.contacts.release(slot)
			continue
		var wrist_world := Vector3(grip.x, grip.y, grip.z)
		var normal := support.get_balance_grip_normal(wrist_world, progress).normalized()
		if normal.length_squared() < 1e-6:
			normal = Vector3.RIGHT
		var approach_radial := normal
		var travel := support.get_balance_axis_at(progress) * direction
		var tangent := Vector3.UP.cross(normal).normalized()
		var turn_sign := 1.0 if tangent.dot(travel) >= 0.0 else -1.0
		# On approach, enter from the incoming side of the collar rather than
		# crossing the post as the free arm blends into its guide.
		var approach := bend != null and (progress < bend.start if direction > 0.0 else progress > bend.end)
		var lead_angle := BALANCE_ROPE_GUIDE_LEAD_ANGLE
		if approach:
			lead_angle = lerpf(BALANCE_ROPE_GUIDE_APPROACH_ANGLE, lead_angle, smoothstep(0.15, 0.85, grip.w))
		normal = normal.rotated(Vector3.UP, turn_sign * lead_angle)
		tangent = Vector3.UP.cross(normal).normalized() * turn_sign
		var palm_world := (bend.center + normal * grip_radius) \
			if (bend != null and grip_radius > 0.0) else (wrist_world - normal * 0.032)
		if approach:
			var clearance := minf(grip_radius * BALANCE_ROPE_GUIDE_CLEARANCE_RADIUS_SCALE,
					support.get_balance_grip_reach_distance() * 0.95)
			palm_world += approach_radial * clearance * (1.0 - smoothstep(0.55, 0.92, grip.w))
		# Keep the guide fingers upright and slightly inclined along travel.
		# The palm follows the collar normal as the hand passes the post.
		var fingers := (Vector3.UP + tangent * 0.25).slide(normal).normalized()
		if fingers.length_squared() < 1e-6:
			fingers = tangent.slide(normal).normalized()
		var world_basis := ShTwoBoneIK.basis_from_forward_up(fingers, normal)
		var local_contact := support_inv * Transform3D(world_basis, palm_world)
		# Let the elbow fall below and behind the hand, clear of the post.
		var elbow := (-travel * 0.35 + Vector3.DOWN * 0.94 + normal * 0.25).normalized()
		var local_elbow := support_inv.basis * elbow
		var intent := ShSupportTarget.Intent.LOCKED \
			if grip.w >= BALANCE_ROPE_GRIP_LOCK_WEIGHT else ShSupportTarget.Intent.SOFT_BRACE
		interactor.contacts.set_target(slot, support_node, local_contact, grip.w, intent, local_elbow)


## A side collision can also be a step onto a low beam.
func make_step_offer(capability: ParkourStationCapability, contact: ParkourStationContact) -> ParkourStationOffer:
	var beam := capability as ParkourBalanceBeamCapability
	if beam == null or contact == null:
		return null
	var step_progress := beam.get_balance_progress(contact.actor_position)
	var beam_top_y := beam.get_balance_feet_at(step_progress).y
	var step_rise := beam_top_y - contact.actor_position.y
	if step_rise < -beam.landing_height_tolerance or step_rise > beam.beam_radius + beam.landing_height_tolerance:
		return null
	var step_contact: ParkourStationContact = interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, contact.impact_velocity, contact.was_on_floor,
		contact.approach_direction, contact.position, Vector3.UP)
	step_contact.actor_position.y = beam_top_y
	step_contact.support_body = contact.support_body
	step_contact.support_shape_index = contact.support_shape_index
	return beam.make_landing_offer(step_contact)


func make_side_offer(capability: ParkourStationCapability, contact: ParkourStationContact) -> ParkourStationOffer:
	var beam := capability as ParkourBalanceBeamCapability
	if beam == null or contact == null:
		return null
	var length := beam.get_balance_length()
	var approach := _wish_direction().normalized()
	var axis := beam.get_balance_axis_at(0.0)
	if length <= 0.0:
		return null
	var near_start := contact.actor_position.distance_to(beam.get_balance_feet_at(0.0))
	var near_end := contact.actor_position.distance_to(beam.get_balance_feet_at(length))
	var reach := contact.capsule_radius + beam.beam_radius + 0.20
	var inward := (near_start <= reach and approach.dot(axis) >= 0.5) \
		or (near_end <= reach and approach.dot(axis) <= -0.5)
	if not inward:
		return null
	return make_step_offer(capability, contact)
