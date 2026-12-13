class_name ParkourStationEntryMode
extends RefCounted

static func _consume_registered_station_offers(_actor: ParkourController) -> bool:
	if not is_instance_valid(_actor._station_registry):
		return false
	var offers := _actor._station_registry.take_offers_for_actor(_actor, Engine.get_physics_frames())
	if offers.is_empty():
		return false
	var winner := choose_station_offer(_actor, offers)
	return request_station_entry(_actor, winner).accepted if winner != null else false

static func capture_station_contact(
	_actor: ParkourController,
	opportunity: ParkourStationContact.Opportunity = ParkourStationContact.Opportunity.APPROACH,
	impact_velocity: float = 0.0,
	was_on_floor: bool = false,
	approach_direction: Vector3 = Vector3.ZERO,
	position: Vector3 = Vector3.INF,
	normal: Vector3 = Vector3.UP
) -> ParkourStationContact:
	var contact := ParkourStationContact.new(
		opportunity, _actor.global_position if position == Vector3.INF else position,
		normal, _actor.velocity, approach_direction, impact_velocity, was_on_floor
	)
	contact.actor_position = _actor.global_position
	contact.capsule_center = _actor.get_capsule_center()
	contact.actor_velocity = _actor.velocity
	contact.actor_forward = -_actor.global_basis.z.normalized()
	contact.capsule_radius = _actor.config.capsule_radius if _actor.config != null else 0.32
	contact.movement_mode = StringName(_actor.current_state)
	contact.physics_frame = Engine.get_physics_frames()
	return contact

static func choose_station_offer(_actor: ParkourController, offers: Array[ParkourStationOffer]) -> ParkourStationOffer:
	var eligible: Array[ParkourStationOffer] = []
	var seen_source_modes: Dictionary[int, int] = {}
	for offer in offers:
		if offer == null or offer.contact == null or not is_instance_valid(offer.source) \
			or offer.source.is_queued_for_deletion() or not offer.target.is_finite():
			continue
		var source_id := offer.source.get_instance_id()
		var mode_bit := 1 << int(offer.mode)
		var seen_modes: int = int(seen_source_modes.get(source_id, 0))
		if (seen_modes & mode_bit) != 0:
			continue
		if evaluate_station_offer(_actor, offer).accepted:
			seen_source_modes[source_id] = seen_modes | mode_bit
			eligible.append(offer)
	return ParkourController.ParkourStationArbitrator.select_winner(eligible)

static func evaluate_station_offer(_actor: ParkourController, offer: ParkourStationOffer) -> ParkourStationEntryResult:
	if offer == null or not is_instance_valid(offer.source) or offer.contact == null \
		or offer.source.is_queued_for_deletion() or not is_instance_valid(offer.support) \
		or offer.support.is_queued_for_deletion():
		return ParkourStationEntryResult.reject(&"invalid_offer")
	if not offer.source.enabled or not offer.source.is_available() \
		or not offer.support.is_available():
		return ParkourStationEntryResult.reject(&"invalid_support")
	if offer.contact.physics_frame != Engine.get_physics_frames() \
		or offer.contact.movement_mode != StringName(_actor.current_state):
		return ParkourStationEntryResult.reject(&"stale_offer")
	if _actor._last_station_entry_physics_frame == Engine.get_physics_frames():
		return ParkourStationEntryResult.reject(&"already_accepted")
	if _actor.current_state != "Locomotion":
		return ParkourStationEntryResult.reject(&"wrong_state")
	if not offer.source.accepts_contact(offer.contact):
		return ParkourStationEntryResult.reject(&"invalid_contact")

	match offer.mode:
		ParkourStationOffer.Mode.TRAMPOLINE:
			var support := offer.support as ParkourStationTrampolineSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if _actor.trampoline_cooldown > 0.0:
				return ParkourStationEntryResult.reject(&"cooldown")
			if offer.contact.was_on_floor or offer.contact.impact_velocity >= -0.1:
				return ParkourStationEntryResult.reject(&"wrong_contact")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.PERCH:
			var support := offer.support as ParkourStationPerchSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if _actor.pole_cooldown > 0.0:
				return ParkourStationEntryResult.reject(&"cooldown")
			if not offer.contact.was_on_floor and offer.contact.impact_velocity > 1.8:
				return ParkourStationEntryResult.reject(&"impact_too_fast")
			if _actor.velocity.y > 1.8:
				return ParkourStationEntryResult.reject(&"moving_up")
			var target := support.get_perch_attachment_world()
			if not _actor.traversal_segment_clear(_actor.global_position, target):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.BALANCE_BEAM, ParkourStationOffer.Mode.BALANCE_ROPE:
			var support := offer.support as ParkourStationBalanceSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if _actor.beam_cooldown > 0.0:
				return ParkourStationEntryResult.reject(&"cooldown")
			if _actor.velocity.y > 1.5 or support.get_balance_length() <= 0.0:
				return ParkourStationEntryResult.reject(&"wrong_contact")
			var progress := _balance_entry_progress(_actor, offer.mode, support, offer.contact.actor_position)
			var target := support.get_balance_feet_at(progress)
			if not _actor.traversal_segment_clear(_actor.global_position, target):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.SLOTH_LINE, ParkourStationOffer.Mode.ZIP_LINE:
			var support := offer.support as ParkourStationLineSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if _actor.line_cooldown > 0.0 or support.is_line_occupied():
				return ParkourStationEntryResult.reject(&"cooldown_or_occupied")
			var plan := support.make_line_entry_plan(offer.contact)
			if not plan.valid:
				return ParkourStationEntryResult.reject(&"invalid_contact")
			if _actor.global_position.distance_to(plan.target_feet) > 0.65 \
				or not _actor.traversal_segment_clear(_actor.global_position, plan.target_feet):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.ROPE_SWING:
			var support := offer.support as ParkourStationSwingSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if _actor.swing_cooldown > 0.0 or support.is_swing_occupied():
				return ParkourStationEntryResult.reject(&"cooldown_or_occupied")
			var plan := support.make_swing_entry_plan(offer.contact)
			if not plan.valid or not _actor.traversal_segment_clear(_actor.global_position, plan.target_feet):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
	return ParkourStationEntryResult.reject(&"invalid_mode")

static func request_station_entry(_actor: ParkourController, offer: ParkourStationOffer) -> ParkourStationEntryResult:
	var decision := evaluate_station_offer(_actor, offer)
	if not decision.accepted:
		return decision
	var previous_accepted_frame := _actor._last_station_entry_physics_frame
	_actor._last_station_entry_physics_frame = Engine.get_physics_frames()
	if not _commit_station_offer(_actor, offer):
		_actor._last_station_entry_physics_frame = previous_accepted_frame
		return ParkourStationEntryResult.reject(&"blocked")
	return ParkourStationEntryResult.accept()

static func _commit_station_offer(_actor: ParkourController, offer: ParkourStationOffer) -> bool:
	match offer.mode:
		ParkourStationOffer.Mode.TRAMPOLINE:
			var support := offer.support as ParkourStationTrampolineSupport
			if not _commit_trampoline_bounce(_actor, support.get_base_bounce_velocity(), support.get_super_bounce_multiplier()):
				return false
			support.on_bounce_accepted()
			return true
		ParkourStationOffer.Mode.PERCH:
			return ParkourPerchHopMode._commit_perch_entry(_actor, offer, offer.support as ParkourStationPerchSupport)
		ParkourStationOffer.Mode.BALANCE_BEAM, ParkourStationOffer.Mode.BALANCE_ROPE:
			return ParkourBalanceMode._commit_balance_entry(_actor, offer, offer.support as ParkourStationBalanceSupport)
		ParkourStationOffer.Mode.SLOTH_LINE, ParkourStationOffer.Mode.ZIP_LINE:
			return ParkourLineMode._commit_line_entry(_actor, offer, offer.support as ParkourStationLineSupport)
		ParkourStationOffer.Mode.ROPE_SWING:
			return ParkourSwingMode._commit_swing_entry(_actor, offer, offer.support as ParkourStationSwingSupport)
	return false

static func _balance_entry_progress(
	_actor: ParkourController,
	mode: ParkourStationOffer.Mode,
	support: ParkourStationBalanceSupport,
	position: Vector3
) -> float:
	var length := support.get_balance_length()
	if mode == ParkourStationOffer.Mode.BALANCE_BEAM:
		var margin := minf(0.15, length * 0.25)
		return clampf(support.get_balance_progress(position), margin, length - margin)
	return clampf(support.get_balance_progress(position), 0.08, length - 0.08)

static func _commit_trampoline_bounce(_actor: ParkourController, base_velocity: float, super_multiplier: float) -> bool:
	_actor._wall_run_entry_armed = false
	ParkourScarfMode._clear_scarf_glide_phase(_actor, true, true)
	_actor.trampoline_cooldown = 0.25
	_actor._jump_sequence = ParkourController.JumpSequence.NONE
	_actor.coyote_timer = 0.0
	_actor.last_trampoline_velocity = base_velocity
	_actor.last_trampoline_super_mult = super_multiplier
	var is_super := _actor.jump_buffer_timer > 0.0 or (_actor.chibi_input != null and _actor.chibi_input.jump_held)
	_actor.jump_buffer_timer = 0.0
	_actor.super_bounce_active = is_super
	_actor.super_bounce_grace_timer = 0.0 if is_super else 0.18
	_actor.velocity.y = base_velocity * (super_multiplier if is_super else 1.0)
	_actor.bounce_anim_timer = 0.72
	_actor.suppress_auto_roll = true
	_actor.add_flow_boost(0.18 if is_super else 0.10)
	if _actor.juice:
		_actor.juice.trigger_squash(0.84, 1.22)
		_actor.juice.play_sfx("Whee" if is_super else "Jump")
		if is_super:
			_actor.juice.spawn_super_bounce_wind(_actor.global_position)
		else:
			_actor.juice.spawn_dust(_actor.global_position)
	_actor._play_anim("BounceAir")
	return true

static func _try_land_top_station(_actor: ParkourController, impact_velocity: float, was_on_floor: bool) -> bool:
	var offers: Array[ParkourStationOffer] = []
	for index in _actor.get_slide_collision_count():
		var collision := _actor.get_slide_collision(index)
		for contact_index in collision.get_collision_count():
			var normal := collision.get_normal(contact_index)
			if normal.dot(Vector3.UP) < cos(_actor.floor_max_angle):
				continue
			var collider := collision.get_collider(contact_index)
			var body := collider as PhysicsBody3D
			if not is_instance_valid(body) or not is_instance_valid(_actor._station_registry):
				continue
			var capabilities := _actor._station_registry.get_capabilities_for_body(body)
			if capabilities.is_empty():
				continue
			var station_contact := capture_station_contact(_actor,
				ParkourStationContact.Opportunity.LANDING,
				impact_velocity,
				was_on_floor,
				_actor.velocity.slide(Vector3.UP).normalized(),
				collision.get_position(contact_index),
				normal
			)
			station_contact.support_body = body
			station_contact.support_shape_index = collision.get_collider_shape_index(contact_index)
			for candidate in capabilities:
				var capability := candidate as ParkourStationCapability
				if not is_instance_valid(capability) or not capability.enabled \
					or not capability.is_available() or not capability.owns_support_contact(
						body, station_contact.support_shape_index
					):
					continue
				var offer := capability.make_landing_offer(station_contact)
				if offer != null:
					offers.append(offer)
	var winner := choose_station_offer(_actor, offers)
	return request_station_entry(_actor, winner).accepted if winner != null else false
