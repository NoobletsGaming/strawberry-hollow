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

enum PerchPhase {
	NONE,
	ATTRACTING,
	PERCHING,
	HOPPING,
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
const POLE_COOLDOWN_SECONDS := 0.35
const POLE_RELEASE_COOLDOWN_SECONDS := 0.16
const PERCH_MAX_IMPACT_VELOCITY := 1.8
const PERCH_ATTRACT_HORIZONTAL_RADIUS := 1.45
const PERCH_ATTRACT_MIN_HEIGHT_BELOW := -0.40
const PERCH_ATTRACT_MAX_HEIGHT_ABOVE := 1.25
const PERCH_ATTRACT_MAX_UPWARD_SPEED := 3.8
const PERCH_ATTRACT_SPEED := 9.5
const PERCH_ATTRACT_MIN_DURATION := 0.08
const PERCH_ATTRACT_MAX_DURATION := 0.22
const PERCH_CRUNCH_DURATION := 0.16
const PERCH_CRUNCH_PEAK_LOAD := 0.62
const PERCH_CROUCH_STEADY_LOAD := 0.34
const PERCH_AIM_INPUT_THRESHOLD := 0.15
const PERCH_DISMOUNT_MIN_HORIZONTAL_SPEED := 5.2
const PERCH_DISMOUNT_JUMP_MULTIPLIER := 1.05
const POLE_HOP_SPEED := 7.8
const POLE_HOP_MIN_DURATION := 0.26
const POLE_HOP_MAX_DURATION := 0.58
const POLE_HOP_ARC_RATIO := 0.22
const POLE_HOP_MIN_ARC := 0.45
const POLE_HOP_MAX_ARC := 1.05
const TRAVERSAL_CONTACT_SLOP := 0.02
const TRAVERSAL_PATH_SECTIONS := 6
const MOVEMENT_MODE_LOCOMOTION := &"Locomotion"
const MOVEMENT_MODE_TRAMPOLINE_COMPRESS := &"TrampolineCompress"
const MOVEMENT_MODE_POLE_ATTRACT := &"PoleAttract"
const MOVEMENT_MODE_POLE_PERCH := &"PolePerch"
const MOVEMENT_MODE_POLE_HOP := &"PoleHop"

@export var character_path: NodePath
@export var pose_receiver_owner_path: NodePath
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			release_active_station(&"disabled")

var character: ShCharacter3D
var trampoline_cooldown: float = 0.0
var pole_cooldown: float = 0.0
var super_bounce_active: bool = false
var super_bounce_grace_timer: float = 0.0
var last_trampoline_velocity: float = 0.0
var last_trampoline_super_mult: float = 1.22
var trampoline_phase: TrampolinePhase = TrampolinePhase.NONE
var trampoline_pump_tier: int = 0
var trampoline_compression_duration: float = 0.0
var trampoline_compression_depth: float = 0.0
var trampoline_compression_progress: float = 0.0
var perch_phase: PerchPhase = PerchPhase.NONE
var perch_hold_time: float = 0.0
var perch_crunch_load: float = 0.0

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
var _perch_top_pos: Vector3 = Vector3.ZERO
var _perch_attract_start: Vector3 = Vector3.ZERO
var _perch_attract_end: Vector3 = Vector3.ZERO
var _perch_attract_alpha: float = 0.0
var _perch_attract_duration: float = 0.14
var _perch_attract_lift: float = 0.12
var _perch_attract_arriving: bool = false
var _pole_hop_start: Vector3 = Vector3.ZERO
var _pole_hop_end: Vector3 = Vector3.ZERO
var _pole_hop_source_ref: WeakRef
var _pole_hop_target_ref: WeakRef
var _pole_hop_alpha: float = 0.0
var _pole_hop_duration: float = 0.40
var _pole_hop_arc: float = 0.65
var _pole_hop_arriving: bool = false
var _perch_last_vel_hint: Vector3 = Vector3.ZERO
var _perch_pose_facing: Vector3 = Vector3.FORWARD
var _perch_pose_support_id: int = 0
var _left_shift_key_down: bool = false
var _gamepad_perch_hold_down: bool = false
var _touch_perch_hold_down: bool = false
var _perch_hold_override: bool = false
var _has_perch_hold_override: bool = false
var _traversal_capsule: CapsuleShape3D = CapsuleShape3D.new()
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
	_clear_perch_hold_inputs()
	release_active_station(&"exited_tree")
	if is_instance_valid(character) and character.motion_updated.is_connected(_on_character_motion_updated):
		character.motion_updated.disconnect(_on_character_motion_updated)
	_station_registry = null


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if (key_event.physical_keycode == KEY_SHIFT or key_event.keycode == KEY_SHIFT) \
			and key_event.location == KEY_LOCATION_LEFT:
			_left_shift_key_down = key_event.pressed
	elif event is InputEventJoypadButton:
		var button_event := event as InputEventJoypadButton
		if button_event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_gamepad_perch_hold_down = button_event.pressed


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_perch_hold_inputs()


func is_perch_hold_pressed() -> bool:
	if _has_perch_hold_override:
		return _perch_hold_override
	return _left_shift_key_down or _gamepad_perch_hold_down or _touch_perch_hold_down


func set_touch_perch_hold(held: bool) -> void:
	_touch_perch_hold_down = held


func set_perch_hold_override(held: bool) -> void:
	_has_perch_hold_override = true
	_perch_hold_override = held


func clear_perch_hold_override() -> void:
	_has_perch_hold_override = false
	_perch_hold_override = false


func _clear_perch_hold_inputs() -> void:
	_left_shift_key_down = false
	_gamepad_perch_hold_down = false
	_touch_perch_hold_down = false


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
	match perch_phase:
		PerchPhase.ATTRACTING:
			return MOVEMENT_MODE_POLE_ATTRACT
		PerchPhase.PERCHING:
			return MOVEMENT_MODE_POLE_PERCH
		PerchPhase.HOPPING:
			return MOVEMENT_MODE_POLE_HOP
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
	var previous_perch_phase := perch_phase
	var perch_release_pos := _perch_top_pos if previous_perch_phase == PerchPhase.PERCHING else Vector3.INF
	var perch_release_vel := Vector3.ZERO
	if released_mode == ParkourStationOffer.Mode.PERCH:
		if reason == &"support_lost":
			perch_release_vel = Vector3.DOWN * 1.5
			perch_release_pos = Vector3.INF
		elif reason == &"blocked":
			perch_release_vel = Vector3.DOWN
			perch_release_pos = Vector3.INF
		elif reason == &"released" and (
			previous_perch_phase == PerchPhase.HOPPING or previous_perch_phase == PerchPhase.ATTRACTING
		):
			perch_release_vel = _perch_last_vel_hint
			perch_release_pos = Vector3.INF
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
	_reset_perch_runtime_state()
	if active_trampoline != null:
		active_trampoline.set_compression_depth(0.0)
	if is_instance_valid(character) and character.is_external_control_active() and reason != &"reset":
		if released_mode == ParkourStationOffer.Mode.TRAMPOLINE:
			character.end_external_control(Vector3.ZERO, _pad_rest_position())
		else:
			character.end_external_control(perch_release_vel, perch_release_pos)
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
		ParkourStationOffer.Mode.PERCH:
			var support := offer.support as ParkourStationPerchSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if not is_perch_hold_pressed():
				return ParkourStationEntryResult.reject(&"hold_not_pressed")
			if pole_cooldown > 0.0:
				return ParkourStationEntryResult.reject(&"cooldown")
			var target := support.get_perch_attachment_world()
			if not target.is_finite():
				return ParkourStationEntryResult.reject(&"invalid_support")
			if offer.contact.opportunity == ParkourStationContact.Opportunity.LANDING:
				if not offer.contact.was_on_floor and offer.contact.impact_velocity > PERCH_MAX_IMPACT_VELOCITY:
					return ParkourStationEntryResult.reject(&"impact_too_fast")
				if character.velocity.y > PERCH_MAX_IMPACT_VELOCITY:
					return ParkourStationEntryResult.reject(&"moving_up")
				var perch_cap := offer.source as ParkourPerchCapability
				if perch_cap != null and perch_cap.make_landing_offer(offer.contact) == null:
					return ParkourStationEntryResult.reject(&"invalid_contact")
				if not _traversal_segment_clear(character.global_position, target):
					return ParkourStationEntryResult.reject(&"blocked")
				return ParkourStationEntryResult.accept()
			if offer.contact.opportunity == ParkourStationContact.Opportunity.AIRBORNE_GRAB:
				if character.is_on_floor():
					return ParkourStationEntryResult.reject(&"wrong_contact")
				if character.velocity.y > PERCH_ATTRACT_MAX_UPWARD_SPEED:
					return ParkourStationEntryResult.reject(&"moving_up")
				if not _is_within_perch_attract_envelope(support, offer.contact, target):
					return ParkourStationEntryResult.reject(&"invalid_contact")
				var lift := _perch_attract_arc_lift(character.global_position, target)
				if not _traversal_path_clear(_perch_attract_position.bind(character.global_position, target, lift)):
					return ParkourStationEntryResult.reject(&"blocked")
				return ParkourStationEntryResult.accept()
			return ParkourStationEntryResult.reject(&"wrong_contact")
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
	pole_cooldown = maxf(0.0, pole_cooldown - delta)
	var was_in_exclusive_mode := get_movement_mode() != MOVEMENT_MODE_LOCOMOTION
	var jump_pressed_now := character.was_jump_pressed_last_tick()
	_update_active_station(delta)
	if was_in_exclusive_mode or get_movement_mode() != MOVEMENT_MODE_LOCOMOTION:
		return
	if jump_pressed_now and character.was_grounded_before_last_move():
		_trampoline_cancelled_midway = false
		_trampoline_unpowered_bounced = false
	if not character.is_on_floor():
		if is_perch_hold_pressed() and pole_cooldown <= 0.0:
			_try_attract_midair_perch()
		return
	if not _try_land_top_station():
		if _active_mode == NO_ACTIVE_MODE and not _is_standing_on_trampoline():
			trampoline_pump_tier = 0
			_trampoline_cancelled_midway = false
			_trampoline_unpowered_bounced = false


func _update_active_station(delta: float) -> void:
	if _active_mode == int(ParkourStationOffer.Mode.TRAMPOLINE):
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
	elif _active_mode == int(ParkourStationOffer.Mode.PERCH):
		match perch_phase:
			PerchPhase.ATTRACTING:
				_update_perch_attracting(delta)
			PerchPhase.PERCHING:
				_update_pole_perch(delta)
			PerchPhase.HOPPING:
				_update_pole_hop(delta)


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
		ParkourStationOffer.Mode.PERCH:
			return _commit_perch_offer(offer, offer.support as ParkourStationPerchSupport)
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


func _reset_perch_runtime_state() -> void:
	perch_phase = PerchPhase.NONE
	perch_hold_time = 0.0
	perch_crunch_load = 0.0
	_perch_top_pos = Vector3.ZERO
	_perch_attract_start = Vector3.ZERO
	_perch_attract_end = Vector3.ZERO
	_perch_attract_alpha = 0.0
	_perch_attract_duration = 0.14
	_perch_attract_lift = 0.12
	_perch_attract_arriving = false
	_pole_hop_start = Vector3.ZERO
	_pole_hop_end = Vector3.ZERO
	_pole_hop_source_ref = null
	_pole_hop_target_ref = null
	_pole_hop_alpha = 0.0
	_pole_hop_duration = 0.40
	_pole_hop_arc = 0.65
	_pole_hop_arriving = false
	_perch_last_vel_hint = Vector3.ZERO
	_perch_pose_facing = Vector3.FORWARD
	_perch_pose_support_id = 0


func _commit_perch_offer(
	offer: ParkourStationOffer,
	support: ParkourStationPerchSupport
) -> bool:
	if offer == null or offer.contact == null or support == null or not is_instance_valid(character):
		return false
	var target := support.get_perch_attachment_world()
	if not target.is_finite():
		return false

	if offer.contact.opportunity == ParkourStationContact.Opportunity.AIRBORNE_GRAB:
		var start := character.global_position
		var lift := _perch_attract_arc_lift(start, target)
		if not _traversal_path_clear(_perch_attract_position.bind(start, target, lift)):
			return false
		if has_active_station():
			release_active_station(&"interrupted")
		if not character.begin_external_control(false):
			return false
		_active_mode = int(ParkourStationOffer.Mode.PERCH)
		_active_support_ref = weakref(support)
		perch_phase = PerchPhase.ATTRACTING
		perch_hold_time = 0.0
		perch_crunch_load = 0.0
		_perch_top_pos = target
		_perch_attract_start = start
		_perch_attract_end = target
		_perch_attract_alpha = 0.0
		_perch_attract_lift = lift
		_perch_attract_duration = clampf(
			start.distance_to(target) / PERCH_ATTRACT_SPEED,
			PERCH_ATTRACT_MIN_DURATION,
			PERCH_ATTRACT_MAX_DURATION
		)
		_perch_attract_arriving = false
		_perch_last_vel_hint = Vector3.ZERO
		var step_dt := get_physics_process_delta_time()
		if step_dt <= 0.0:
			step_dt = 1.0 / 60.0
		_step_perch_attract_curve(step_dt)
		station_entered.emit(ParkourStationOffer.Mode.PERCH, support)
		return true

	if not _traversal_segment_clear(character.global_position, target):
		return false
	if has_active_station():
		release_active_station(&"interrupted")
	if not character.begin_external_control(true, target):
		return false
	_active_mode = int(ParkourStationOffer.Mode.PERCH)
	_active_support_ref = weakref(support)
	perch_phase = PerchPhase.PERCHING
	perch_hold_time = 0.0
	perch_crunch_load = _perch_crouch_load_at(0.0)
	_perch_top_pos = target
	_perch_last_vel_hint = Vector3.ZERO
	_acquire_perch_pose_targets(support)
	character.step_external_motion(_perch_top_pos, Vector3.ZERO, Vector3.ZERO, perch_crunch_load, true)
	station_entered.emit(ParkourStationOffer.Mode.PERCH, support)
	return true


func _try_attract_midair_perch() -> bool:
	if not is_instance_valid(character) or character.is_on_floor():
		return false
	if character.velocity.y > PERCH_ATTRACT_MAX_UPWARD_SPEED:
		return false
	var registry := _get_station_registry()
	if registry == null:
		return false
	var planar_vel := Vector3(character.velocity.x, 0.0, character.velocity.z)
	var intent := character.get_intent_direction()
	var travel_dir := Vector3.ZERO
	if intent.length_squared() > 0.01:
		travel_dir = intent.normalized()
	elif planar_vel.length_squared() > 0.04:
		travel_dir = planar_vel.normalized()
	else:
		travel_dir = _actor_planar_forward()
	var contact := capture_station_contact(
		ParkourStationContact.Opportunity.AIRBORNE_GRAB,
		character.velocity.y,
		false,
		travel_dir
	)
	var offers: Array[ParkourStationOffer] = []
	for node in registry.get_perch_hop_capabilities():
		var support := node as ParkourStationPerchSupport
		if not is_instance_valid(support) or not support.enabled or not support.is_available():
			continue
		var target := support.get_perch_attachment_world()
		if not target.is_finite():
			continue
		if not _is_within_perch_attract_envelope(support, contact, target):
			continue
		var lift := _perch_attract_arc_lift(character.global_position, target)
		if not _traversal_path_clear(_perch_attract_position.bind(character.global_position, target, lift)):
			continue
		var to_target := target - character.global_position
		var horiz := Vector3(to_target.x, 0.0, to_target.z)
		var horiz_dist := horiz.length()
		var align := travel_dir.dot(horiz.normalized()) if horiz_dist > 0.05 else 1.0
		var score := align * 1.5 - horiz_dist * 1.8 - absf(to_target.y) * 0.5
		var offer := support.make_offer(contact, target, score)
		if offer != null:
			offers.append(offer)
	var winner := choose_station_offer(offers)
	return request_station_entry(winner).accepted if winner != null else false


func _update_perch_attracting(delta: float) -> void:
	var support := get_active_support() as ParkourStationPerchSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled):
		pole_cooldown = POLE_COOLDOWN_SECONDS
		release_active_station(&"support_lost")
		return
	if not is_perch_hold_pressed():
		pole_cooldown = POLE_RELEASE_COOLDOWN_SECONDS
		release_active_station(&"released")
		return
	_perch_attract_end = support.get_perch_attachment_world()
	_perch_top_pos = _perch_attract_end
	if _perch_attract_arriving:
		perch_phase = PerchPhase.PERCHING
		_perch_attract_arriving = false
		perch_hold_time = 0.0
		perch_crunch_load = _perch_crouch_load_at(0.0)
		_perch_last_vel_hint = Vector3.ZERO
		_acquire_perch_pose_targets(support)
		character.step_external_motion(_perch_top_pos, Vector3.ZERO, Vector3.ZERO, perch_crunch_load, true)
		return
	_step_perch_attract_curve(delta)


func _step_perch_attract_curve(delta: float) -> void:
	_perch_attract_alpha = minf(1.0, _perch_attract_alpha + delta / maxf(0.04, _perch_attract_duration))
	var next_pos := _perch_attract_position(
		_perch_attract_alpha, _perch_attract_start, _perch_attract_end, _perch_attract_lift
	)
	if not _traversal_segment_clear(character.global_position, next_pos):
		pole_cooldown = POLE_COOLDOWN_SECONDS
		release_active_station(&"blocked")
		return
	var vel_hint := (next_pos - character.global_position) / maxf(delta, 0.001)
	_perch_last_vel_hint = vel_hint
	var facing_dir := _perch_planar_dir(_perch_attract_end - _perch_attract_start)
	character.step_external_motion(next_pos, vel_hint, facing_dir, 0.0, false)
	if _perch_attract_alpha >= 1.0:
		_perch_attract_arriving = true


func _update_pole_perch(delta: float) -> void:
	var support := get_active_support() as ParkourStationPerchSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled):
		pole_cooldown = POLE_COOLDOWN_SECONDS
		release_active_station(&"support_lost")
		return
	if not is_perch_hold_pressed():
		pole_cooldown = POLE_RELEASE_COOLDOWN_SECONDS
		release_active_station(&"released")
		return
	_perch_top_pos = support.get_perch_attachment_world()
	perch_hold_time += delta
	perch_crunch_load = _perch_crouch_load_at(perch_hold_time)
	if character.was_jump_pressed_last_tick():
		_jump_or_hop_off_pole(support, delta)
		return
	var intent := character.get_intent_direction()
	var facing_dir := intent.normalized() if intent.length() > PERCH_AIM_INPUT_THRESHOLD else Vector3.ZERO
	character.step_external_motion(_perch_top_pos, Vector3.ZERO, facing_dir, perch_crunch_load, true)
	_update_perch_pose_targets(support)


func _jump_or_hop_off_pole(support: ParkourStationPerchSupport, delta: float) -> void:
	var aim_dir := _resolve_perch_aim_direction()
	var best_perch: ParkourStationPerchSupport
	if is_instance_valid(support) and support.is_available() and support.can_hop_from():
		best_perch = _find_best_pole_target(support, aim_dir)
	if best_perch != null:
		_release_tracked_pose_tokens()
		perch_phase = PerchPhase.HOPPING
		perch_crunch_load = 0.0
		_pole_hop_start = _perch_top_pos
		_pole_hop_end = best_perch.get_perch_attachment_world()
		_pole_hop_source_ref = weakref(support)
		_pole_hop_target_ref = weakref(best_perch)
		_pole_hop_alpha = 0.0
		_pole_hop_arriving = false
		var dist := _pole_hop_start.distance_to(_pole_hop_end)
		_pole_hop_duration = clampf(dist / POLE_HOP_SPEED, POLE_HOP_MIN_DURATION, POLE_HOP_MAX_DURATION)
		_pole_hop_arc = clampf(dist * POLE_HOP_ARC_RATIO, POLE_HOP_MIN_ARC, POLE_HOP_MAX_ARC)
		_perch_last_vel_hint = Vector3.ZERO
		_step_pole_hop_arc(delta)
		return

	var horiz_speed := maxf(character.jog_speed, PERCH_DISMOUNT_MIN_HORIZONTAL_SPEED)
	var launch_vel := aim_dir * horiz_speed + Vector3.UP * (character.jump_velocity * PERCH_DISMOUNT_JUMP_MULTIPLIER)
	pole_cooldown = POLE_COOLDOWN_SECONDS
	character.launch(launch_vel, _perch_top_pos)
	release_active_station(&"jumped")


func _update_pole_hop(delta: float) -> void:
	if not is_perch_hold_pressed():
		pole_cooldown = POLE_RELEASE_COOLDOWN_SECONDS
		release_active_station(&"released")
		return
	var source := _resolve_perch_ref(_pole_hop_source_ref)
	var target := _resolve_perch_ref(_pole_hop_target_ref)
	var source_cap := source as ParkourStationCapability
	var target_cap := target as ParkourStationCapability
	if source == null or not source.is_available() or not source.can_hop_from() \
		or (source_cap != null and not source_cap.enabled) \
		or target == null or not target.is_available() or not target.can_hop_to() \
		or (target_cap != null and not target_cap.enabled):
		pole_cooldown = POLE_COOLDOWN_SECONDS
		release_active_station(&"support_lost")
		return
	_pole_hop_end = target.get_perch_attachment_world()
	if _pole_hop_arriving:
		station_released.emit(ParkourStationOffer.Mode.PERCH, &"hopped")
		_active_support_ref = weakref(target)
		_perch_top_pos = _pole_hop_end
		perch_phase = PerchPhase.PERCHING
		perch_hold_time = 0.0
		perch_crunch_load = _perch_crouch_load_at(0.0)
		_pole_hop_source_ref = null
		_pole_hop_target_ref = null
		_pole_hop_arriving = false
		_perch_last_vel_hint = Vector3.ZERO
		_acquire_perch_pose_targets(target)
		character.step_external_motion(_perch_top_pos, Vector3.ZERO, Vector3.ZERO, perch_crunch_load, true)
		station_entered.emit(ParkourStationOffer.Mode.PERCH, target)
		return
	_step_pole_hop_arc(delta)


func _step_pole_hop_arc(delta: float) -> void:
	_pole_hop_alpha = minf(1.0, _pole_hop_alpha + delta / maxf(0.12, _pole_hop_duration))
	var next_pos := _pole_hop_position(_pole_hop_alpha, _pole_hop_start, _pole_hop_end, _pole_hop_arc)
	if not _traversal_segment_clear(character.global_position, next_pos):
		pole_cooldown = POLE_COOLDOWN_SECONDS
		release_active_station(&"blocked")
		return
	var vel_hint := (next_pos - character.global_position) / maxf(delta, 0.001)
	_perch_last_vel_hint = vel_hint
	var facing_dir := _perch_planar_dir(_pole_hop_end - _pole_hop_start)
	character.step_external_motion(next_pos, vel_hint, facing_dir, 0.0, false)
	if _pole_hop_alpha >= 1.0:
		_pole_hop_arriving = true


func _find_best_pole_target(
	active_perch: ParkourStationPerchSupport,
	aim_dir: Vector3
) -> ParkourStationPerchSupport:
	var registry := _get_station_registry()
	if registry == null:
		return null
	var contact := capture_station_contact(
		ParkourStationContact.Opportunity.HOP_TARGET, 0.0, false, aim_dir
	)
	var offers: Array[ParkourStationOffer] = []
	for node in registry.get_perch_hop_capabilities():
		var support := node as ParkourStationPerchSupport
		if support == null or support == active_perch \
			or not support.enabled or not support.can_hop_to() or not support.is_available():
			continue
		var top := support.get_perch_attachment_world()
		var diff := top - _perch_top_pos
		var distance := diff.length()
		var limits := support.hop_distance_limits()
		if distance < limits.x or distance > limits.y:
			continue
		var horizontal := Vector3(diff.x, 0.0, diff.z)
		if horizontal.length_squared() <= 0.0001:
			continue
		var alignment := aim_dir.dot(horizontal.normalized())
		if alignment < support.hop_alignment_threshold():
			continue
		var score := alignment * 3.0 - distance * 0.25
		var offer := support.make_hop_offer(contact, score)
		if offer == null:
			continue
		var arc := clampf(character.global_position.distance_to(top) * POLE_HOP_ARC_RATIO, POLE_HOP_MIN_ARC, POLE_HOP_MAX_ARC)
		if not _traversal_path_clear(_pole_hop_position.bind(character.global_position, top, arc)):
			continue
		offers.append(offer)
	var winner := ParkourStationArbitrator.select_winner(offers)
	return winner.support as ParkourStationPerchSupport if winner != null else null


func _is_within_perch_attract_envelope(
	support: ParkourStationPerchSupport,
	contact: ParkourStationContact,
	target: Vector3
) -> bool:
	var offset := contact.actor_position - target
	var horiz_dist := Vector2(offset.x, offset.z).length()
	if horiz_dist > PERCH_ATTRACT_HORIZONTAL_RADIUS:
		return false
	if offset.y < PERCH_ATTRACT_MIN_HEIGHT_BELOW or offset.y > PERCH_ATTRACT_MAX_HEIGHT_ABOVE:
		return false
	var perch_cap := support as ParkourPerchCapability
	if perch_cap != null and not perch_cap.allows_approach_contact(contact, target):
		return false
	return true


func _perch_attract_arc_lift(start: Vector3, finish: Vector3) -> float:
	var rise := maxf(0.0, finish.y - start.y)
	return clampf(rise * 0.65 + 0.08, 0.08, 0.42)


func _perch_attract_position(phase: float, start: Vector3, finish: Vector3, lift: float) -> Vector3:
	var eased := smoothstep(0.0, 1.0, clampf(phase, 0.0, 1.0))
	return start.lerp(finish, eased) + Vector3.UP * (sin(PI * eased) * lift)


func _pole_hop_position(phase: float, start: Vector3, finish: Vector3, arc: float) -> Vector3:
	var t := clampf(phase, 0.0, 1.0)
	var slick_t := lerpf(t, smoothstep(0.0, 1.0, t), 0.25)
	return start.lerp(finish, slick_t) + Vector3.UP * (sin(PI * t) * arc)


func _perch_crouch_load_at(elapsed: float) -> float:
	var u := clampf(elapsed / maxf(PERCH_CRUNCH_DURATION, 0.001), 0.0, 1.0)
	if u < 0.30:
		return lerpf(0.50, PERCH_CRUNCH_PEAK_LOAD, smoothstep(0.0, 0.30, u))
	return lerpf(PERCH_CRUNCH_PEAK_LOAD, PERCH_CROUCH_STEADY_LOAD, smoothstep(0.30, 1.0, u))


func _resolve_perch_aim_direction() -> Vector3:
	if is_instance_valid(character):
		var intent := character.get_intent_direction()
		if intent.length() > PERCH_AIM_INPUT_THRESHOLD:
			return intent.normalized()
	return _actor_planar_forward()


func _actor_planar_forward() -> Vector3:
	if not is_instance_valid(character):
		return Vector3.FORWARD
	var fwd := -character.global_basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD


func _perch_planar_dir(delta_vec: Vector3) -> Vector3:
	var planar := Vector3(delta_vec.x, 0.0, delta_vec.z)
	return planar.normalized() if planar.length_squared() > 0.0001 else Vector3.ZERO


func _resolve_perch_ref(ref: WeakRef) -> ParkourStationPerchSupport:
	if ref == null:
		return null
	var node := ref.get_ref() as ParkourStationPerchSupport
	if not is_instance_valid(node) or node.is_queued_for_deletion():
		return null
	return node


func _resolve_perch_pose_support_node(support: ParkourStationPerchSupport) -> Node3D:
	var body := support.resolved_support_body()
	if is_instance_valid(body) and body.is_inside_tree():
		return body
	return support if is_instance_valid(support) and support.is_inside_tree() else null


func _build_perch_foot_locals(
	support: ParkourStationPerchSupport,
	support_node: Node3D,
	forward: Vector3
) -> Dictionary:
	var pole_top := support.get_perch_attachment_world()
	var surface_radius := maxf(0.08, support.get_perch_surface_radius())
	var lateral_half := clampf(surface_radius * 0.45, 0.055, 0.088)
	var right := forward.cross(Vector3.UP).normalized()
	var world_basis := ShTwoBoneIK.basis_from_forward_up(forward, Vector3.UP)
	var left_world := Transform3D(world_basis, pole_top - right * lateral_half)
	var right_world := Transform3D(world_basis, pole_top + right * lateral_half)
	var support_inv := support_node.global_transform.affine_inverse()
	return {
		ShSupportTarget.SLOT_LEFT_FOOT: support_inv * left_world,
		ShSupportTarget.SLOT_RIGHT_FOOT: support_inv * right_world,
	}


func _acquire_perch_pose_targets(support: ParkourStationPerchSupport) -> void:
	_release_tracked_pose_tokens()
	var receiver := get_pose_receiver()
	if receiver == null or support == null:
		return
	var support_node := _resolve_perch_pose_support_node(support)
	if support_node == null:
		return
	var forward := _actor_planar_forward()
	var locals := _build_perch_foot_locals(support, support_node, forward)
	var frame := Engine.get_physics_frames()
	for slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
		var target := ShSupportTarget.new(
			slot,
			support_node,
			locals[slot] as Transform3D,
			ShSupportTarget.Intent.LOCKED,
			ShSupportTarget.Source.STATION,
			0,
			-1
		)
		var token := receiver.acquire(target, frame)
		if token > 0:
			_held_pose_tokens[slot] = token
	_perch_pose_facing = forward
	_perch_pose_support_id = support_node.get_instance_id()


func _update_perch_pose_targets(support: ParkourStationPerchSupport) -> void:
	var receiver := get_pose_receiver()
	if receiver == null or support == null or _held_pose_tokens.is_empty():
		return
	var support_node := _resolve_perch_pose_support_node(support)
	if support_node == null:
		return
	if support_node.get_instance_id() != _perch_pose_support_id:
		_acquire_perch_pose_targets(support)
		return
	var forward := _actor_planar_forward()
	if forward.dot(_perch_pose_facing) >= 0.9999:
		return
	var locals := _build_perch_foot_locals(support, support_node, forward)
	for slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
		var token := int(_held_pose_tokens.get(slot, 0))
		if token > 0 and receiver.slot_token(slot) == token:
			receiver.update_local_transform(slot, token, locals[slot] as Transform3D)
	_perch_pose_facing = forward


func _traversal_segment_clear(from_feet: Vector3, to_feet: Vector3) -> bool:
	if not is_instance_valid(character) or character.get_world_3d() == null:
		return false
	var standing_radius := character.get_standing_capsule_radius()
	var standing_height := character.get_standing_capsule_height()
	var radius := maxf(0.05, standing_radius - TRAVERSAL_CONTACT_SLOP)
	var height := maxf(radius * 2.0, standing_height - TRAVERSAL_CONTACT_SLOP * 2.0)
	_traversal_capsule.radius = radius
	_traversal_capsule.height = height
	var offset := Vector3.UP * (standing_height * 0.5)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _traversal_capsule
	query.transform = Transform3D(Basis.IDENTITY, from_feet + offset)
	query.collision_mask = character.collision_mask
	query.exclude = [character.get_rid()]
	var space := character.get_world_3d().direct_space_state
	if space == null:
		return false
	var motion := to_feet - from_feet
	if motion.length_squared() > 0.00000001:
		if not space.intersect_shape(query, 1).is_empty():
			return false
		query.motion = motion
		var travel := space.cast_motion(query)
		if travel.size() != 2 or travel[0] < 0.999:
			return false
		query.motion = Vector3.ZERO
	query.transform = Transform3D(Basis.IDENTITY, to_feet + offset)
	return space.intersect_shape(query, 1).is_empty()


func _traversal_path_clear(path: Callable) -> bool:
	var previous := character.global_position
	for step in range(1, TRAVERSAL_PATH_SECTIONS + 1):
		var target: Vector3 = path.call(float(step) / float(TRAVERSAL_PATH_SECTIONS))
		if not _traversal_segment_clear(previous, target):
			return false
		previous = target
	return true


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
	pole_cooldown = 0.0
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
	_reset_perch_runtime_state()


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
