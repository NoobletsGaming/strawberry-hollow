class_name ParkourStationInteractor
extends Node

## Reusable game-side station offer/lifecycle interactor for any ShCharacter3D.
## Works identically with or without an optional ShPoseReceiver.

signal station_entered(mode: ParkourStationOffer.Mode, support: ParkourStationSupport)
signal station_released(mode: ParkourStationOffer.Mode, reason: StringName)
signal station_offer_rejected(offer: ParkourStationOffer, reason: StringName)

enum TrampolinePhase {
	NONE,
	COMPRESSING,
	REBOUND_CANCEL,
	AIRBORNE,
}

const NO_ACTIVE_MODE := -1
const TRAMPOLINE_COOLDOWN_SECONDS := 0.25
const TRAMPOLINE_MIN_IMPACT_VELOCITY := -0.1
const TRAMPOLINE_MAX_PUMP_TIER := 3
const TRAMPOLINE_PASSIVE_VELOCITY_RATIO := 0.62
const TRAMPOLINE_TIER1_VELOCITY_RATIO := 0.78
const TRAMPOLINE_TIER2_VELOCITY_RATIO := 1.00
const TRAMPOLINE_CANCEL_REBOUND_SECONDS := 0.08
const TRAMPOLINE_MIDAIR_CANCEL_SCALE := 0.35
const MOVEMENT_MODE_LOCOMOTION := &"Locomotion"
const MOVEMENT_MODE_TRAMPOLINE_COMPRESS := &"TrampolineCompress"

@export var character_path: NodePath
@export var pose_receiver_owner_path: NodePath
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			release_active_station(&"disabled")

var character: ShCharacter3D
var trampoline_cooldown: float = 0.0
var super_bounce_active: bool = false
var super_bounce_grace_timer: float = 0.0
var last_trampoline_velocity: float = 0.0
var last_trampoline_super_mult: float = 1.22
var trampoline_phase: TrampolinePhase = TrampolinePhase.NONE
var trampoline_pump_tier: int = 0
var trampoline_compression_duration: float = 0.0
var trampoline_compression_depth: float = 0.0
var trampoline_compression_progress: float = 0.0

var _station_registry: ParkourStationRegistry
var _offer_resolver: ParkourStationOfferResolver
var _active_mode: int = NO_ACTIVE_MODE
var _active_support_ref: WeakRef
var _trampoline_lift_pending: bool = false
var _trampoline_elapsed: float = 0.0
var _trampoline_powered: bool = false
var _trampoline_absorb_only: bool = false
var _trampoline_cancelled_midway: bool = false
var _trampoline_unpowered_bounced: bool = false
var _trampoline_impact_velocity: float = 0.0
var _trampoline_peak_prep: float = 0.0
var _trampoline_launch_y: float = 0.0
var _trampoline_pad_top_y: float = 0.0
var _trampoline_attachment_world: Vector3 = Vector3.ZERO
var _trampoline_usable_radius: float = 0.98
var _trampoline_anchor_xz: Vector2 = Vector2.ZERO
var _trampoline_entry_planar_vel: Vector3 = Vector3.ZERO
var _current_compression_depth: float = 0.0
var _current_prep_load: float = 0.0
var _cancel_start_depth: float = 0.0
var _cancel_start_prep: float = 0.0
var _last_station_entry_physics_frame: int = -1
var _pose_receiver_override: ShPoseReceiver
var _has_pose_receiver_override: bool = false
var _held_pose_tokens: Dictionary = {}


func _ready() -> void:
	process_physics_priority = 1
	_resolve_character()
	if is_instance_valid(character) and not character.motion_updated.is_connected(_on_character_motion_updated):
		character.motion_updated.connect(_on_character_motion_updated)
	_station_registry = ParkourStationRegistry.get_for_scene(_find_station_scene_root())
	_offer_resolver = ParkourStationOfferResolver.new()
	_offer_resolver.name = "StationOfferResolver"
	_offer_resolver.process_physics_priority = 2
	_offer_resolver.offer_consumer = Callable(self, "_consume_registered_station_offers")
	add_child(_offer_resolver, false, Node.INTERNAL_MODE_BACK)


func _exit_tree() -> void:
	release_active_station(&"exited_tree")
	if is_instance_valid(character) and character.motion_updated.is_connected(_on_character_motion_updated):
		character.motion_updated.disconnect(_on_character_motion_updated)
	_station_registry = null


func has_active_station() -> bool:
	return _active_mode != NO_ACTIVE_MODE


func get_active_mode() -> int:
	return _active_mode


func get_active_support() -> ParkourStationSupport:
	if _active_support_ref == null:
		return null
	var support := _active_support_ref.get_ref() as ParkourStationSupport
	if not is_instance_valid(support) or support.is_queued_for_deletion():
		return null
	return support


func get_movement_mode() -> StringName:
	if trampoline_phase == TrampolinePhase.COMPRESSING \
		or trampoline_phase == TrampolinePhase.REBOUND_CANCEL:
		return MOVEMENT_MODE_TRAMPOLINE_COMPRESS
	return MOVEMENT_MODE_LOCOMOTION


func get_pose_receiver() -> ShPoseReceiver:
	if _has_pose_receiver_override:
		return _pose_receiver_override
	var owner_node: Node = null
	if not pose_receiver_owner_path.is_empty():
		owner_node = get_node_or_null(pose_receiver_owner_path)
	elif is_instance_valid(character):
		owner_node = character.get_node_or_null("AnimationPresenter")
	if is_instance_valid(owner_node):
		return owner_node.get("pose_receiver") as ShPoseReceiver
	return null


func set_pose_receiver(receiver: ShPoseReceiver) -> void:
	_release_tracked_pose_tokens()
	_has_pose_receiver_override = true
	_pose_receiver_override = receiver


func clear_pose_receiver_override() -> void:
	_release_tracked_pose_tokens()
	_has_pose_receiver_override = false
	_pose_receiver_override = null


func release_active_station(reason: StringName = &"cancelled") -> bool:
	if _active_mode == NO_ACTIVE_MODE:
		return false
	var released_mode := _active_mode as ParkourStationOffer.Mode
	var active_trampoline := get_active_support() as ParkourStationTrampolineSupport
	_active_mode = NO_ACTIVE_MODE
	_active_support_ref = null
	trampoline_phase = TrampolinePhase.NONE
	_trampoline_lift_pending = false
	_trampoline_elapsed = 0.0
	trampoline_compression_progress = 0.0
	_current_compression_depth = 0.0
	_current_prep_load = 0.0
	_trampoline_powered = false
	_trampoline_absorb_only = false
	super_bounce_grace_timer = 0.0
	super_bounce_active = false
	if active_trampoline != null:
		active_trampoline.set_compression_depth(0.0)
	if is_instance_valid(character) and character.is_external_control_active() and reason != &"reset":
		character.end_external_control(Vector3.ZERO, _pad_rest_position())
	_release_tracked_pose_tokens()
	station_released.emit(released_mode, reason)
	return true


func capture_station_contact(
	opportunity: ParkourStationContact.Opportunity = ParkourStationContact.Opportunity.APPROACH,
	impact_velocity: float = 0.0,
	was_on_floor: bool = false,
	approach_direction: Vector3 = Vector3.ZERO,
	position: Vector3 = Vector3.INF,
	normal: Vector3 = Vector3.UP
) -> ParkourStationContact:
	var actor_pos := character.global_position if is_instance_valid(character) else Vector3.ZERO
	var actor_vel := character.velocity if is_instance_valid(character) else Vector3.ZERO
	var contact := ParkourStationContact.new(
		opportunity,
		actor_pos if position == Vector3.INF else position,
		normal,
		actor_vel,
		approach_direction,
		impact_velocity,
		was_on_floor
	)
	contact.actor_position = actor_pos
	contact.capsule_center = character.get_capsule_center_world() if is_instance_valid(character) else actor_pos
	contact.actor_velocity = actor_vel
	contact.actor_forward = (-character.global_basis.z).normalized() if is_instance_valid(character) else Vector3.FORWARD
	contact.capsule_radius = character.get_standing_capsule_radius() if is_instance_valid(character) else 0.34
	contact.movement_mode = get_movement_mode()
	contact.physics_frame = Engine.get_physics_frames()
	return contact


func choose_station_offer(offers: Array[ParkourStationOffer]) -> ParkourStationOffer:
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
		if evaluate_station_offer(offer).accepted:
			seen_source_modes[source_id] = seen_modes | mode_bit
			eligible.append(offer)
	return ParkourStationArbitrator.select_winner(eligible)


func evaluate_station_offer(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	if offer == null or not is_instance_valid(offer.source) or offer.contact == null \
		or offer.source.is_queued_for_deletion() or not is_instance_valid(offer.support) \
		or offer.support.is_queued_for_deletion() or not offer.target.is_finite():
		return ParkourStationEntryResult.reject(&"invalid_offer")
	if not offer.source.enabled or not offer.source.is_available() \
		or not offer.support.is_available():
		return ParkourStationEntryResult.reject(&"invalid_support")
	if offer.contact.physics_frame != Engine.get_physics_frames():
		return ParkourStationEntryResult.reject(&"stale_offer")
	if _last_station_entry_physics_frame == Engine.get_physics_frames():
		return ParkourStationEntryResult.reject(&"already_accepted")
	if offer.contact.movement_mode != get_movement_mode():
		return ParkourStationEntryResult.reject(&"stale_offer")
	if not enabled or not is_instance_valid(character) or get_movement_mode() != MOVEMENT_MODE_LOCOMOTION:
		return ParkourStationEntryResult.reject(&"wrong_state")
	if not offer.source.accepts_contact(offer.contact):
		return ParkourStationEntryResult.reject(&"invalid_contact")

	match offer.mode:
		ParkourStationOffer.Mode.TRAMPOLINE:
			var support := offer.support as ParkourStationTrampolineSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if trampoline_cooldown > 0.0:
				return ParkourStationEntryResult.reject(&"cooldown")
			if offer.contact.was_on_floor or offer.contact.impact_velocity >= TRAMPOLINE_MIN_IMPACT_VELOCITY:
				return ParkourStationEntryResult.reject(&"wrong_contact")
			var trampoline_cap := offer.source as ParkourTrampolineCapability
			if trampoline_cap != null and trampoline_cap.make_landing_offer(offer.contact) == null:
				return ParkourStationEntryResult.reject(&"invalid_contact")
			return ParkourStationEntryResult.accept()
		_:
			return ParkourStationEntryResult.reject(&"unsupported_mode")


func request_station_entry(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	var decision := evaluate_station_offer(offer)
	if not decision.accepted:
		station_offer_rejected.emit(offer, decision.reason)
		return decision
	var previous_accepted_frame := _last_station_entry_physics_frame
	_last_station_entry_physics_frame = Engine.get_physics_frames()
	if not _commit_station_offer(offer):
		_last_station_entry_physics_frame = previous_accepted_frame
		var failed := ParkourStationEntryResult.reject(&"blocked")
		station_offer_rejected.emit(offer, failed.reason)
		return failed
	return ParkourStationEntryResult.accept()


func _physics_process(delta: float) -> void:
	if not enabled or not is_instance_valid(character):
		return
	trampoline_cooldown = maxf(0.0, trampoline_cooldown - delta)
	var was_in_compression := trampoline_phase == TrampolinePhase.COMPRESSING \
		or trampoline_phase == TrampolinePhase.REBOUND_CANCEL
	var jump_pressed_now := character.was_jump_pressed_last_tick()
	_update_active_station(delta)
	if was_in_compression \
		or trampoline_phase == TrampolinePhase.COMPRESSING \
		or trampoline_phase == TrampolinePhase.REBOUND_CANCEL:
		return
	if jump_pressed_now and character.was_grounded_before_last_move():
		_trampoline_cancelled_midway = false
		_trampoline_unpowered_bounced = false
	if not character.is_on_floor():
		return
	if not _try_land_top_station():
		if _active_mode == NO_ACTIVE_MODE and not _is_standing_on_trampoline():
			trampoline_pump_tier = 0
			_trampoline_cancelled_midway = false
			_trampoline_unpowered_bounced = false


func _update_active_station(delta: float) -> void:
	if _active_mode != int(ParkourStationOffer.Mode.TRAMPOLINE):
		return
	var support := get_active_support() as ParkourStationTrampolineSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled):
		trampoline_pump_tier = 0
		release_active_station(&"support_lost")
		return
	match trampoline_phase:
		TrampolinePhase.COMPRESSING:
			_update_trampoline_compressing(delta, support)
		TrampolinePhase.REBOUND_CANCEL:
			_update_trampoline_rebound_cancel(delta, support)
		TrampolinePhase.AIRBORNE:
			_update_trampoline_airborne()


func _update_trampoline_compressing(delta: float, support: ParkourStationTrampolineSupport) -> void:
	if not _trampoline_powered and character.is_jump_held():
		trampoline_pump_tier = 1
		_trampoline_cancelled_midway = false
		_trampoline_unpowered_bounced = false
		_configure_trampoline_profile(
			last_trampoline_velocity,
			last_trampoline_super_mult,
			_trampoline_impact_velocity,
			true,
			false,
			trampoline_pump_tier
		)
	elif _trampoline_powered and not character.is_jump_held():
		trampoline_phase = TrampolinePhase.REBOUND_CANCEL
		_cancel_start_depth = _current_compression_depth
		_cancel_start_prep = _current_prep_load
		_trampoline_elapsed = 0.0
		trampoline_pump_tier = 0
		_trampoline_cancelled_midway = true
		_trampoline_powered = false
		super_bounce_active = false
		return

	_trampoline_elapsed += delta
	var u := clampf(_trampoline_elapsed / maxf(trampoline_compression_duration, 0.001), 0.0, 1.0)
	trampoline_compression_progress = u

	var depth := 0.0
	var prep := 0.10
	if u < 0.42:
		var s := smoothstep(0.0, 0.42, u)
		depth = trampoline_compression_depth * s
		prep = maxf(0.10, _trampoline_peak_prep * s)
	elif u < 0.72:
		depth = trampoline_compression_depth
		prep = _trampoline_peak_prep
	else:
		var r := smoothstep(0.72, 1.0, u)
		depth = trampoline_compression_depth * (1.0 - r)
		prep = maxf(0.10, _trampoline_peak_prep * (1.0 - 0.15 * r))

	_trampoline_entry_planar_vel = _trampoline_entry_planar_vel.move_toward(Vector3.ZERO, 8.0 * delta)
	var intent := character.get_intent_direction()
	var step_planar := Vector2(
		_trampoline_entry_planar_vel.x * 0.35 + intent.x * character.jog_speed * 0.35,
		_trampoline_entry_planar_vel.z * 0.35 + intent.z * character.jog_speed * 0.35
	) * delta
	_trampoline_anchor_xz = _clamp_anchor_xz(
		_trampoline_anchor_xz + step_planar,
		Vector2(_trampoline_attachment_world.x, _trampoline_attachment_world.z),
		_trampoline_usable_radius * 0.88
	)

	if u < 1.0:
		_current_compression_depth = depth
		_current_prep_load = prep
		support.set_compression_depth(depth)
		character.step_external_motion(
			Vector3(_trampoline_anchor_xz.x, _trampoline_pad_top_y - depth, _trampoline_anchor_xz.y),
			Vector3.ZERO,
			intent,
			prep,
			true
		)
		return

	support.set_compression_depth(0.0)
	var pad_rest := _pad_rest_position()
	if _trampoline_absorb_only:
		character.end_external_control(Vector3.ZERO, pad_rest)
		trampoline_cooldown = TRAMPOLINE_COOLDOWN_SECONDS
		release_active_station(&"absorbed")
		return

	var planar := (_trampoline_entry_planar_vel + intent * character.jog_speed * 0.55) \
		.limit_length(maxf(0.0, character.jog_speed))
	character.launch(Vector3(planar.x, _trampoline_launch_y, planar.z), pad_rest)
	support.on_bounce_accepted()
	trampoline_phase = TrampolinePhase.AIRBORNE
	trampoline_cooldown = TRAMPOLINE_COOLDOWN_SECONDS
	_trampoline_lift_pending = true
	_trampoline_cancelled_midway = false
	trampoline_compression_progress = 0.0
	_current_compression_depth = 0.0
	_current_prep_load = 0.0


func _update_trampoline_rebound_cancel(delta: float, support: ParkourStationTrampolineSupport) -> void:
	_trampoline_elapsed += delta
	var r := clampf(_trampoline_elapsed / TRAMPOLINE_CANCEL_REBOUND_SECONDS, 0.0, 1.0)
	var depth := lerpf(_cancel_start_depth, 0.0, r)
	var prep := lerpf(_cancel_start_prep, 0.0, r)
	if r < 1.0:
		_current_compression_depth = depth
		_current_prep_load = prep
		support.set_compression_depth(depth)
		character.step_external_motion(
			Vector3(_trampoline_anchor_xz.x, _trampoline_pad_top_y - depth, _trampoline_anchor_xz.y),
			Vector3.ZERO,
			character.get_intent_direction(),
			prep,
			true
		)
		return
	support.set_compression_depth(0.0)
	character.end_external_control(Vector3.ZERO, _pad_rest_position())
	trampoline_cooldown = TRAMPOLINE_COOLDOWN_SECONDS
	release_active_station(&"cancelled")


func _update_trampoline_airborne() -> void:
	if _trampoline_lift_pending:
		_trampoline_lift_pending = false
		if character.is_on_floor():
			release_active_station(&"landed")
			return
	if _trampoline_powered and not character.is_jump_held() and character.velocity.y > 0.0:
		character.dampen_upward_velocity(TRAMPOLINE_MIDAIR_CANCEL_SCALE)
		trampoline_pump_tier = 0
		_trampoline_cancelled_midway = true
		super_bounce_active = false
		release_active_station(&"cancelled")
		return
	if character.is_on_floor():
		release_active_station(&"landed")
	elif character.velocity.y <= 0.0:
		release_active_station(&"completed")


func _commit_station_offer(offer: ParkourStationOffer) -> bool:
	match offer.mode:
		ParkourStationOffer.Mode.TRAMPOLINE:
			return _commit_trampoline_offer(offer, offer.support as ParkourStationTrampolineSupport)
	return false


func _commit_trampoline_offer(
	offer: ParkourStationOffer,
	support: ParkourStationTrampolineSupport
) -> bool:
	if offer == null or offer.contact == null or support == null or not is_instance_valid(character):
		return false
	var base_velocity := support.get_base_bounce_velocity()
	var super_mult := support.get_super_bounce_multiplier()
	if not is_finite(base_velocity) or base_velocity <= 0.0 \
		or not is_finite(super_mult) or super_mult <= 0.0:
		return false
	var impact_velocity := offer.contact.impact_velocity \
		if is_finite(offer.contact.impact_velocity) else 0.0

	var powered := false
	var absorb_only := false
	var next_tier := trampoline_pump_tier
	var next_unpowered_bounced := _trampoline_unpowered_bounced
	if character.is_jump_held():
		powered = true
		absorb_only = false
		next_tier = clampi(trampoline_pump_tier + 1, 1, TRAMPOLINE_MAX_PUMP_TIER)
		next_unpowered_bounced = false
	elif _trampoline_cancelled_midway or _trampoline_unpowered_bounced or absf(impact_velocity) < 2.2:
		powered = false
		absorb_only = true
		next_tier = 0
	else:
		powered = false
		absorb_only = false
		next_tier = 0
		next_unpowered_bounced = true

	var attachment := support.get_bounce_attachment_world()
	if not attachment.is_finite():
		attachment = character.global_position
	var pad_top_y := attachment.y if absf(attachment.y - character.global_position.y) <= 0.5 \
		else character.global_position.y
	var usable_radius := maxf(0.1, support.get_usable_radius())
	var anchor_xz := _clamp_anchor_xz(
		Vector2(character.global_position.x, character.global_position.z),
		Vector2(attachment.x, attachment.z),
		usable_radius * 0.88
	)
	var entry_planar_vel := Vector3(character.velocity.x, 0.0, character.velocity.z)

	if has_active_station():
		release_active_station(&"interrupted")
	if not character.begin_external_control(true):
		return false

	trampoline_pump_tier = next_tier
	_trampoline_unpowered_bounced = next_unpowered_bounced
	if powered:
		_trampoline_cancelled_midway = false
	_trampoline_impact_velocity = impact_velocity
	_trampoline_attachment_world = attachment
	_trampoline_pad_top_y = pad_top_y
	_trampoline_usable_radius = usable_radius
	_trampoline_anchor_xz = anchor_xz
	_trampoline_entry_planar_vel = entry_planar_vel
	last_trampoline_velocity = base_velocity
	last_trampoline_super_mult = super_mult
	_configure_trampoline_profile(
		base_velocity,
		super_mult,
		impact_velocity,
		powered,
		absorb_only,
		trampoline_pump_tier
	)

	trampoline_phase = TrampolinePhase.COMPRESSING
	_trampoline_elapsed = 0.0
	trampoline_compression_progress = 0.0
	_current_compression_depth = 0.0
	_current_prep_load = 0.12
	super_bounce_grace_timer = 0.0
	_trampoline_lift_pending = false
	_active_mode = int(ParkourStationOffer.Mode.TRAMPOLINE)
	_active_support_ref = weakref(support)

	support.set_compression_depth(0.0)
	character.step_external_motion(
		Vector3(_trampoline_anchor_xz.x, _trampoline_pad_top_y, _trampoline_anchor_xz.y),
		Vector3.ZERO,
		character.get_intent_direction(),
		0.12,
		true
	)
	station_entered.emit(ParkourStationOffer.Mode.TRAMPOLINE, support)
	return true


func _configure_trampoline_profile(
	base_velocity: float,
	super_mult: float,
	impact_velocity: float,
	powered: bool,
	absorb_only: bool,
	pump_tier: int
) -> void:
	var impact_factor := clampf((absf(impact_velocity) - 4.0) / 8.5, 0.0, 1.0)
	_trampoline_powered = powered
	_trampoline_absorb_only = absorb_only
	super_bounce_active = powered
	if not powered:
		if absorb_only:
			trampoline_compression_duration = 0.11
			trampoline_compression_depth = 0.06
			_trampoline_peak_prep = 0.40
			_trampoline_launch_y = 0.0
		else:
			trampoline_compression_duration = 0.12
			trampoline_compression_depth = 0.07
			_trampoline_peak_prep = 0.45
			_trampoline_launch_y = base_velocity * TRAMPOLINE_PASSIVE_VELOCITY_RATIO
		return
	match pump_tier:
		1:
			trampoline_compression_duration = 0.16 + 0.03 * impact_factor
			trampoline_compression_depth = 0.09
			_trampoline_peak_prep = 0.62
			_trampoline_launch_y = base_velocity * TRAMPOLINE_TIER1_VELOCITY_RATIO
		2:
			trampoline_compression_duration = 0.26 + 0.04 * impact_factor
			trampoline_compression_depth = 0.15
			_trampoline_peak_prep = 0.82
			_trampoline_launch_y = base_velocity * TRAMPOLINE_TIER2_VELOCITY_RATIO
		_:
			trampoline_compression_duration = 0.38 + 0.05 * impact_factor
			trampoline_compression_depth = 0.21 + 0.02 * impact_factor
			_trampoline_peak_prep = 1.00
			_trampoline_launch_y = base_velocity * super_mult


func _clamp_anchor_xz(point: Vector2, center: Vector2, max_radius: float) -> Vector2:
	var offset := point - center
	if offset.length() > max_radius:
		offset = offset.normalized() * max_radius
	return center + offset


func _pad_rest_position() -> Vector3:
	return Vector3(_trampoline_anchor_xz.x, _trampoline_pad_top_y, _trampoline_anchor_xz.y)


func _is_standing_on_trampoline() -> bool:
	if not is_instance_valid(character) or not character.is_on_floor():
		return false
	var registry := _get_station_registry()
	if registry == null:
		return false
	var floor_normal_dot_min := cos(character.floor_max_angle)
	for index in character.get_slide_collision_count():
		var collision := character.get_slide_collision(index)
		if collision == null:
			continue
		for contact_index in collision.get_collision_count():
			if collision.get_normal(contact_index).dot(Vector3.UP) < floor_normal_dot_min:
				continue
			var body := collision.get_collider(contact_index) as PhysicsBody3D
			if not is_instance_valid(body):
				continue
			var shape_index := collision.get_collider_shape_index(contact_index)
			for candidate in registry.get_capabilities_for_body(body):
				var support := candidate as ParkourStationTrampolineSupport
				if is_instance_valid(support) and support.enabled and support.is_available() \
					and support.owns_support_contact(body, shape_index):
					return true
	return false


func _try_land_top_station() -> bool:
	if not is_instance_valid(character):
		return false
	var registry := _get_station_registry()
	if registry == null:
		return false
	var impact_velocity := character.last_pre_move_vertical_speed()
	var was_on_floor := character.was_grounded_before_last_move()
	var floor_normal_dot_min := cos(character.floor_max_angle)
	var planar_vel := Vector3(character.velocity.x, 0.0, character.velocity.z)
	var approach_dir := planar_vel.normalized() if planar_vel.length_squared() > 0.0001 else Vector3.ZERO
	var offers: Array[ParkourStationOffer] = []
	for index in character.get_slide_collision_count():
		var collision := character.get_slide_collision(index)
		if collision == null:
			continue
		for contact_index in collision.get_collision_count():
			var normal := collision.get_normal(contact_index)
			if normal.dot(Vector3.UP) < floor_normal_dot_min:
				continue
			var collider := collision.get_collider(contact_index)
			var body := collider as PhysicsBody3D
			if not is_instance_valid(body):
				continue
			var capabilities := registry.get_capabilities_for_body(body)
			if capabilities.is_empty():
				continue
			var station_contact := capture_station_contact(
				ParkourStationContact.Opportunity.LANDING,
				impact_velocity,
				was_on_floor,
				approach_dir,
				collision.get_position(contact_index),
				normal
			)
			station_contact.support_body = body
			station_contact.support_shape_index = collision.get_collider_shape_index(contact_index)
			for candidate in capabilities:
				var capability := candidate as ParkourStationCapability
				if not is_instance_valid(capability) or not capability.enabled \
					or not capability.is_available() \
					or not capability.owns_support_contact(body, station_contact.support_shape_index):
					continue
				var offer := capability.make_landing_offer(station_contact)
				if offer != null:
					offers.append(offer)
	var winner := choose_station_offer(offers)
	return request_station_entry(winner).accepted if winner != null else false


func _consume_registered_station_offers() -> bool:
	if not enabled or not is_instance_valid(character):
		return false
	var registry := _get_station_registry()
	if registry == null:
		return false
	var frame := Engine.get_physics_frames()
	var offers: Array[ParkourStationOffer] = []
	offers.append_array(registry.take_offers_for_actor(character, frame))
	offers.append_array(registry.take_offers_for_actor(self, frame))
	if offers.is_empty():
		return false
	var winner := choose_station_offer(offers)
	return request_station_entry(winner).accepted if winner != null else false


func _on_character_motion_updated(state: ShCharacterSnapshot) -> void:
	if state == null or not state.was_reset:
		return
	release_active_station(&"reset")
	trampoline_cooldown = 0.0
	trampoline_pump_tier = 0
	trampoline_compression_duration = 0.0
	trampoline_compression_depth = 0.0
	trampoline_compression_progress = 0.0
	_trampoline_cancelled_midway = false
	_trampoline_unpowered_bounced = false
	_trampoline_powered = false
	_trampoline_absorb_only = false
	super_bounce_grace_timer = 0.0
	super_bounce_active = false
	last_trampoline_velocity = 0.0
	_last_station_entry_physics_frame = -1
	_trampoline_lift_pending = false


func _release_tracked_pose_tokens() -> void:
	if _held_pose_tokens.is_empty():
		return
	var receiver := get_pose_receiver()
	if receiver != null:
		for slot_key in _held_pose_tokens.keys():
			var token := int(_held_pose_tokens[slot_key])
			if token > 0:
				receiver.release(slot_key as StringName, token)
	_held_pose_tokens.clear()


func _resolve_character() -> void:
	if is_instance_valid(character):
		return
	if not character_path.is_empty():
		character = get_node_or_null(character_path) as ShCharacter3D
		if is_instance_valid(character):
			return
	var parent := get_parent()
	if not is_instance_valid(parent):
		return
	var parent_character := parent as ShCharacter3D
	if parent_character != null:
		character = parent_character
		return
	character = parent.get_node_or_null("Chibi") as ShCharacter3D


func _get_station_registry() -> ParkourStationRegistry:
	if _station_registry == null and is_inside_tree():
		_station_registry = ParkourStationRegistry.get_for_scene(_find_station_scene_root())
	return _station_registry


func _find_station_scene_root() -> Node:
	var cursor: Node = self
	if not is_inside_tree():
		return cursor
	while cursor.get_parent() != null and cursor.get_parent() != get_tree().root:
		cursor = cursor.get_parent()
	return cursor
