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

const ParkourSwingSolverScript := preload("res://features/runner/movement/parkour_swing_solver.gd")
const NO_ACTIVE_MODE := -1
const TRAVERSAL_CONTACT_SLOP := 0.02
const TRAVERSAL_PATH_SECTIONS := 6
const LINE_HANG_CAPSULE_HEIGHT := 0.92
const LINE_MAX_ENTRY_DISTANCE := 0.65
const LINE_COOLDOWN_DROP := 0.50
const LINE_COOLDOWN_SLOTH_JUMP := 0.45
const LINE_COOLDOWN_ZIP_JUMP := 0.50
const LINE_COOLDOWN_ZIP_END := 0.55
const SLOTH_CRAWL_SPEED := 0.92
const SLOTH_INPUT_THRESHOLD := 0.22
const SLOTH_END_MARGIN := 0.24
const SLOTH_CRAWL_CYCLE_METRES := 0.58
const SLOTH_END_FORWARD_SPEED := 2.10
const SLOTH_END_UP_SPEED := 2.30
const SLOTH_JUMP_FORWARD_SPEED := 3.20
const SLOTH_JUMP_UP_SPEED := 2.80
const ZIP_MIN_SLOPE_ACCEL := 2.40
const ZIP_ENTRY_SETTLE_DURATION := 0.22
const ZIP_ENTRY_CATCH_DIP := 0.035
const SLOTH_ENTRY_SETTLE_DURATION := 0.18
const ZIP_END_MARGIN := 0.36
const ZIP_JUMP_FORWARD_RATIO := 0.85
const ZIP_JUMP_UP_SPEED := 4.40
const ZIP_END_FORWARD_RATIO := 0.72
const ZIP_END_UP_SPEED := 1.90
const ZIP_FULL_SWING_PROGRESS := 0.50
const ZIP_HAND_HALF_SPAN := 0.14
const SLOTH_HAND_FORWARD_OFFSET := 0.08
const SWING_HANG_CAPSULE_HEIGHT := 0.92
const SWING_MAX_ENTRY_DISTANCE := 1.15
const SWING_COOLDOWN_SECONDS := 0.45
const SWING_ENTRY_BLEND_DURATION := 0.08
const SWING_STEER_DEG_PER_SEC := 55.0
const SWING_PUMP_ANIM_THRESHOLD := 0.25
const SWING_SHALLOW_LEAP_BOOST_SCALE := 0.75
const SWING_FULL_RELEASE_ARC_RATIO := 0.90
const SWING_BACKFLIP_DURATION := 0.78
const SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE := 0.22
const MOVEMENT_MODE_LOCOMOTION := &"Locomotion"
const MOVEMENT_MODE_TRAMPOLINE_COMPRESS := &"TrampolineCompress"
const MOVEMENT_MODE_POLE_ATTRACT := &"PoleAttract"
const MOVEMENT_MODE_POLE_PERCH := &"PolePerch"
const MOVEMENT_MODE_POLE_HOP := &"PoleHop"
const MOVEMENT_MODE_BALANCE_BEAM := &"BalanceBeam"
const MOVEMENT_MODE_BALANCE_ROPE := &"BalanceRope"
const MOVEMENT_MODE_ZIP_LINE := &"ZipLine"
const MOVEMENT_MODE_SLOTH_LINE := &"RopeLine"
const MOVEMENT_MODE_ROPE_SWING := &"RopeSwing"

@export var character_path: NodePath
@export var pose_receiver_owner_path: NodePath
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			release_active_station(&"disabled")

var character: ShCharacter3D
var trampoline_cooldown: float:
	get:
		return _trampoline.cooldown
	set(value):
		_trampoline.cooldown = value
var pole_cooldown: float:
	get: return _perch.cooldown
	set(value): _perch.cooldown = value
var beam_cooldown: float:
	get: return _balance.cooldown
	set(value): _balance.cooldown = value
var line_cooldown: float = 0.0
var swing_cooldown: float = 0.0
var balance_progress: float:
	get: return _balance.progress
	set(value): _balance.progress = value
var balance_direction: float:
	get: return _balance.direction
	set(value): _balance.direction = value
var line_progress: float = 0.0
var line_distance: float = 0.0
var line_length: float = 0.0
var zip_speed: float = 0.0
var zip_swing_amount: float = 0.0
var swing_angle: float = 0.0
var swing_angular_velocity: float = 0.0
var swing_backflip_active: bool = false
var swing_backflip_progress: float = -1.0
var last_swing_release_kind: StringName = &""
var super_bounce_active: bool:
	get:
		return _trampoline.super_bounce_active
	set(value):
		_trampoline.super_bounce_active = value
var super_bounce_grace_timer: float:
	get:
		return _trampoline.super_bounce_grace_timer
	set(value):
		_trampoline.super_bounce_grace_timer = value
var last_trampoline_velocity: float:
	get:
		return _trampoline.last_velocity
	set(value):
		_trampoline.last_velocity = value
var last_trampoline_super_mult: float:
	get:
		return _trampoline.last_super_mult
	set(value):
		_trampoline.last_super_mult = value
var trampoline_phase: TrampolinePhase:
	get:
		return _trampoline.phase() as TrampolinePhase
var trampoline_pump_tier: int:
	get:
		return _trampoline.pump_tier
	set(value):
		_trampoline.pump_tier = value
var trampoline_compression_duration: float:
	get:
		return _trampoline.compression_duration
	set(value):
		_trampoline.compression_duration = value
var trampoline_compression_depth: float:
	get:
		return _trampoline.compression_depth
	set(value):
		_trampoline.compression_depth = value
var trampoline_compression_progress: float:
	get:
		return _trampoline.compression_progress
	set(value):
		_trampoline.compression_progress = value
var perch_phase: PerchPhase:
	get: return _perch.phase as PerchPhase
var perch_hold_time: float:
	get: return _perch.hold_time
var perch_crunch_load: float:
	get: return _perch.crunch_load

var _perch := ParkourPerchBehavior.new()
var _balance := ParkourBalanceBehavior.new()
var _contacts := ParkourStationContacts.new()
var contacts: ParkourStationContacts:
	get:
		_contacts.set_receiver(get_pose_receiver())
		return _contacts

var _trampoline := ParkourTrampolineBehavior.new()
var _behaviors: Dictionary[int, ParkourStationBehavior] = {}
var _owned_behaviors: Array[ParkourStationBehavior] = []
var _station_registry: ParkourStationRegistry
var _offer_resolver: ParkourStationOfferResolver
var _active_mode: int = NO_ACTIVE_MODE
var _next_behavior_session: int = 0
var _active_behavior_session: int = 0
var _pending_swap_session: int = 0
var _active_support_ref: WeakRef
var _line_is_zip: bool = false
var _line_facing_sign: float = 1.0
var _line_time: float = 0.0
var _line_zip_min: float = 3.80
var _line_zip_max: float = 7.40
var _line_crawl_phase: float = 0.0
var _line_entry_offset: Vector3 = Vector3.ZERO
var _swing_anchor: Vector3 = Vector3.ZERO
var _swing_length: float = 2.4
var _swing_max_angle: float = deg_to_rad(56.0)
var _swing_pump_accel: float = 3.4
var _swing_launch_boost_up: float = 2.6
var _swing_plane_fwd: Vector3 = Vector3.FORWARD
var _swing_time: float = 0.0
var _swing_entry_offset: Vector3 = Vector3.ZERO
var _swing_lean: float = 0.0
var _backflip_elapsed: float = 0.0
var _backflip_release_pitch: float = 0.0
var _backflip_target_pitch: float = 0.0
var _backflip_initial_turn_slope: float = 0.0
var _traversal_capsule: CapsuleShape3D = CapsuleShape3D.new()
var _last_station_entry_physics_frame: int = -1
var _pose_receiver_override: ShPoseReceiver
var _has_pose_receiver_override: bool = false


func _init() -> void:
	register_behavior(ParkourStationOffer.Mode.TRAMPOLINE, _trampoline)
	register_behavior(ParkourStationOffer.Mode.PERCH, _perch)
	register_behavior(ParkourStationOffer.Mode.BALANCE_BEAM, _balance)
	# Both balance modes share one actor-local behaviour.
	register_behavior(ParkourStationOffer.Mode.BALANCE_ROPE, _balance)


## Register an actor-local behavior before use. An explicit registration takes
## precedence over the temporary bridge for the remaining station families.
func register_behavior(mode: ParkourStationOffer.Mode, behavior: ParkourStationBehavior) -> bool:
	if behavior == null or has_active_station() or _behaviors.has(int(mode)):
		return false
	if not behavior.bind_lifecycle(self):
		return false
	_behaviors[int(mode)] = behavior
	if not _owned_behaviors.has(behavior):
		_owned_behaviors.append(behavior)
	return true


func _behavior_for_mode(mode: int) -> ParkourStationBehavior:
	var behavior: ParkourStationBehavior = _behaviors.get(mode)
	if behavior != null:
		behavior.character = character
	return behavior


func _release_from_behavior(reason: StringName, behavior_id: int, session: int) -> void:
	var behavior: ParkourStationBehavior = _behaviors.get(_active_mode)
	if behavior == null or behavior.get_instance_id() != behavior_id \
		or session != _active_behavior_session:
		return
	release_active_station(reason)


func _ready() -> void:
	process_physics_priority = 1
	_resolve_character()
	if is_instance_valid(character) and not character.motion_updated.is_connected(_on_character_motion_updated):
		character.motion_updated.connect(_on_character_motion_updated)
	_station_registry = ParkourStationRegistry.get_for_scene(_find_station_scene_root())
	if is_instance_valid(character) and _station_registry != null:
		_station_registry.register_actor_interactor(character, self)
	_offer_resolver = ParkourStationOfferResolver.new()
	_offer_resolver.name = "StationOfferResolver"
	_offer_resolver.process_physics_priority = 2
	_offer_resolver.offer_consumer = Callable(self, "_consume_registered_station_offers")
	add_child(_offer_resolver, false, Node.INTERNAL_MODE_BACK)


func _exit_tree() -> void:
	_clear_perch_hold_inputs()
	release_active_station(&"exited_tree")
	_contacts.release_all()
	if is_instance_valid(character) and _station_registry != null:
		_station_registry.unregister_actor_interactor(character, self)
	if is_instance_valid(character) and character.motion_updated.is_connected(_on_character_motion_updated):
		character.motion_updated.disconnect(_on_character_motion_updated)
	_station_registry = null


func _input(event: InputEvent) -> void:
	_perch.handle_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_perch_hold_inputs()


func is_perch_hold_pressed() -> bool:
	return _perch.is_hold_pressed()


func is_left_shift_pressed() -> bool:
	return _perch.is_left_shift_pressed()


func is_grip_hold_pressed() -> bool:
	return is_perch_hold_pressed()


func has_balance_footing() -> bool:
	return (_active_mode == int(ParkourStationOffer.Mode.BALANCE_BEAM)
		or _active_mode == int(ParkourStationOffer.Mode.BALANCE_ROPE)) \
		and get_active_support() != null


func set_touch_perch_hold(held: bool) -> void:
	_perch.set_touch_hold(held)


func set_perch_hold_override(held: bool) -> void:
	_perch.set_hold_override(held)


func clear_perch_hold_override() -> void:
	_perch.clear_hold_override()


func _clear_perch_hold_inputs() -> void:
	_perch.clear_hold_inputs()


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
	var behavior := _behavior_for_mode(_active_mode)
	if behavior != null:
		return behavior.movement_mode()
	match _active_mode:
		ParkourStationOffer.Mode.ZIP_LINE: return MOVEMENT_MODE_ZIP_LINE
		ParkourStationOffer.Mode.SLOTH_LINE: return MOVEMENT_MODE_SLOTH_LINE
		ParkourStationOffer.Mode.ROPE_SWING: return MOVEMENT_MODE_ROPE_SWING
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
	_pending_swap_session = 0
	var behavior := _behavior_for_mode(_active_mode)
	if behavior != null:
		var support := get_active_support()
		_active_mode = NO_ACTIVE_MODE
		_active_support_ref = null
		_active_behavior_session = 0
		behavior.end_session()
		behavior.exit(reason, support)
		_clear_legacy_presentation_on_release(reason)
		_release_tracked_pose_tokens()
		station_released.emit(released_mode, reason)
		return true
	var active_line := get_active_support() as ParkourStationLineSupport
	var active_swing := get_active_support() as ParkourStationSwingSupport
	var release_velocity := Vector3.ZERO
	if reason == &"support_lost":
		release_velocity = Vector3.DOWN * 1.5
	elif reason == &"blocked":
		release_velocity = Vector3.DOWN
	elif reason == &"dropped" and released_mode == ParkourStationOffer.Mode.ZIP_LINE and active_line != null:
		release_velocity = planar_direction(active_line.get_line_direction()) * zip_speed
	elif reason == &"dropped" and released_mode == ParkourStationOffer.Mode.ROPE_SWING:
		var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
		var linear_velocity := tangent * (swing_angular_velocity * _swing_length)
		release_velocity = Vector3(linear_velocity.x, minf(linear_velocity.y, 0.0), linear_velocity.z)
	_active_mode = NO_ACTIVE_MODE
	_active_support_ref = null
	_reset_line_runtime_state()
	_reset_swing_runtime_state()
	_set_hang_presentation(&"")
	_set_swing_presentation(&"")
	if reason != &"jumped" and reason != &"dropped":
		_clear_swing_backflip()
	if active_line != null:
		active_line.notify_rider_release()
	if active_swing != null:
		active_swing.set_swing_ridden(false)
	if is_instance_valid(character) and character.is_external_control_active() and reason != &"reset":
		character.end_external_control(release_velocity, Vector3.INF)
	_release_tracked_pose_tokens()
	station_released.emit(released_mode, reason)
	return true


func _clear_legacy_presentation_on_release(reason: StringName) -> void:
	set_balance_presentation(false)
	_set_hang_presentation(&"")
	_set_swing_presentation(&"")
	if reason != &"jumped" and reason != &"dropped":
		_clear_swing_backflip()


## Retarget an existing perch session after a successful hop.
func swap_active_support(support: ParkourStationSupport) -> bool:
	if not has_active_station() or not is_instance_valid(support):
		return false
	var session := _active_behavior_session
	station_released.emit(_active_mode as ParkourStationOffer.Mode, &"hopped")
	if session != _active_behavior_session or not has_active_station():
		return false
	_release_tracked_pose_tokens()
	_active_support_ref = weakref(support)
	_pending_swap_session = session
	return true


## Complete a retarget after the behaviour has moved onto the new support.
func notify_support_entered(support: ParkourStationSupport) -> void:
	if _pending_swap_session == 0 or _pending_swap_session != _active_behavior_session \
		or get_active_support() != support:
		return
	_pending_swap_session = 0
	station_entered.emit(_active_mode as ParkourStationOffer.Mode, support)


func get_station_registry() -> ParkourStationRegistry:
	return _get_station_registry()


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

	var behavior := _behavior_for_mode(int(offer.mode))
	if behavior != null:
		return behavior.evaluate(offer)

	match offer.mode:
		ParkourStationOffer.Mode.SLOTH_LINE, ParkourStationOffer.Mode.ZIP_LINE:
			var support := offer.support as ParkourStationLineSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if line_cooldown > 0.0 or support.is_line_occupied():
				return ParkourStationEntryResult.reject(&"cooldown_or_occupied")
			var plan := support.make_line_entry_plan(offer.contact)
			if not plan.valid:
				return ParkourStationEntryResult.reject(&"invalid_contact")
			if character.global_position.distance_to(plan.target_feet) > LINE_MAX_ENTRY_DISTANCE \
				or not traversal_segment_clear(character.global_position, plan.target_feet, [], LINE_HANG_CAPSULE_HEIGHT):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.ROPE_SWING:
			var support := offer.support as ParkourStationSwingSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if not is_grip_hold_pressed():
				return ParkourStationEntryResult.reject(&"hold_not_pressed")
			if swing_cooldown > 0.0 or support.is_swing_occupied():
				return ParkourStationEntryResult.reject(&"cooldown_or_occupied")
			if offer.contact.opportunity != ParkourStationContact.Opportunity.AIRBORNE_GRAB:
				return ParkourStationEntryResult.reject(&"wrong_contact")
			var plan := support.make_swing_entry_plan(offer.contact, SWING_MAX_ENTRY_DISTANCE)
			if not plan.valid:
				return ParkourStationEntryResult.reject(&"invalid_contact")
			if not traversal_segment_clear(character.global_position, plan.target_feet, [], SWING_HANG_CAPSULE_HEIGHT):
				return ParkourStationEntryResult.reject(&"blocked")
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
	var behavior := _behavior_for_mode(int(offer.mode))
	var committed := false
	if behavior != null:
		if behavior.can_enter(offer):
			if has_active_station():
				release_active_station(&"interrupted")
			committed = behavior.enter(offer)
		if committed:
			_active_mode = int(offer.mode)
			_active_support_ref = weakref(offer.support)
			_next_behavior_session += 1
			_active_behavior_session = _next_behavior_session
			behavior.begin_session(Callable(self, "_release_from_behavior").bind(
				behavior.get_instance_id(), _active_behavior_session
			))
			behavior.committed(offer.support)
			station_entered.emit(offer.mode, offer.support)
	else:
		committed = _commit_legacy_station_offer(offer)
	if not committed:
		_last_station_entry_physics_frame = previous_accepted_frame
		var failed := ParkourStationEntryResult.reject(&"blocked")
		station_offer_rejected.emit(offer, failed.reason)
		return failed
	return ParkourStationEntryResult.accept()


func _physics_process(delta: float) -> void:
	if not enabled or not is_instance_valid(character):
		return
	for behavior: ParkourStationBehavior in _owned_behaviors:
		behavior.character = character
		behavior.tick_cooldown(delta)
	line_cooldown = maxf(0.0, line_cooldown - delta)
	swing_cooldown = maxf(0.0, swing_cooldown - delta)
	var was_exclusive := get_movement_mode() != MOVEMENT_MODE_LOCOMOTION
	var jump_pressed_now := character.was_jump_pressed_last_tick()
	_update_active_station(delta)
	_update_swing_backflip(delta)
	if was_exclusive or get_movement_mode() != MOVEMENT_MODE_LOCOMOTION:
		return
	for behavior: ParkourStationBehavior in _owned_behaviors:
		behavior.before_idle_motion(jump_pressed_now)
	var registry := _get_station_registry()
	if not character.is_on_floor():
		for behavior: ParkourStationBehavior in _owned_behaviors:
			if behavior.try_airborne_entry(registry):
				return
		return
	if _try_land_top_station():
		return
	for behavior: ParkourStationBehavior in _owned_behaviors:
		if behavior.try_grounded_entry(registry):
			return
	if _active_mode == NO_ACTIVE_MODE:
		for behavior: ParkourStationBehavior in _owned_behaviors:
			behavior.after_idle_motion(registry)


func _update_active_station(delta: float) -> void:
	var behavior := _behavior_for_mode(_active_mode)
	if behavior != null:
		behavior.update(delta, get_active_support())
		return
	match _active_mode:
		ParkourStationOffer.Mode.ZIP_LINE: _update_zip_line(delta)
		ParkourStationOffer.Mode.SLOTH_LINE: _update_sloth_line(delta)
		ParkourStationOffer.Mode.ROPE_SWING: _update_rope_swing(delta)


func _commit_legacy_station_offer(offer: ParkourStationOffer) -> bool:
	match offer.mode:
		ParkourStationOffer.Mode.SLOTH_LINE, ParkourStationOffer.Mode.ZIP_LINE:
			return _commit_line_offer(offer, offer.support as ParkourStationLineSupport)
		ParkourStationOffer.Mode.ROPE_SWING:
			return _commit_swing_offer(offer, offer.support as ParkourStationSwingSupport)
	return false


func _reset_line_runtime_state() -> void:
	line_progress = 0.0
	line_distance = 0.0
	line_length = 0.0
	zip_speed = 0.0
	zip_swing_amount = 0.0
	_line_is_zip = false
	_line_facing_sign = 1.0
	_line_time = 0.0
	_line_zip_min = 3.80
	_line_zip_max = 7.40
	_line_crawl_phase = 0.0
	_line_entry_offset = Vector3.ZERO


func _reset_swing_runtime_state() -> void:
	swing_angle = 0.0
	swing_angular_velocity = 0.0
	_swing_anchor = Vector3.ZERO
	_swing_length = 2.4
	_swing_max_angle = deg_to_rad(56.0)
	_swing_pump_accel = 3.4
	_swing_launch_boost_up = 2.6
	_swing_plane_fwd = Vector3.FORWARD
	_swing_time = 0.0
	_swing_entry_offset = Vector3.ZERO
	_swing_lean = 0.0


func actor_planar_forward() -> Vector3:
	if not is_instance_valid(character):
		return Vector3.FORWARD
	var fwd := -character.global_basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD


func planar_direction(delta_vec: Vector3) -> Vector3:
	var planar := Vector3(delta_vec.x, 0.0, delta_vec.z)
	return planar.normalized() if planar.length_squared() > 0.0001 else Vector3.ZERO


func set_balance_presentation(active: bool, walk_phase: float = -1.0) -> void:
	var presenter: Node = null
	if not pose_receiver_owner_path.is_empty():
		presenter = get_node_or_null(pose_receiver_owner_path)
	elif is_instance_valid(character):
		presenter = character.get_node_or_null("AnimationPresenter")
	if is_instance_valid(presenter) and presenter.has_method("set_balance_presentation"):
		presenter.call("set_balance_presentation", active, walk_phase)


func _set_hang_presentation(mode: StringName = &"", phase_or_swing: float = 0.0) -> void:
	var presenter: Node = null
	if not pose_receiver_owner_path.is_empty():
		presenter = get_node_or_null(pose_receiver_owner_path)
	elif is_instance_valid(character):
		presenter = character.get_node_or_null("AnimationPresenter")
	if is_instance_valid(presenter) and presenter.has_method("set_hang_presentation"):
		presenter.call("set_hang_presentation", mode, phase_or_swing)


func _set_swing_presentation(
	mode: StringName = &"",
	lean_radians: float = 0.0,
	pump_sample: Vector2 = Vector2.ZERO
) -> void:
	var presenter: Node = null
	if not pose_receiver_owner_path.is_empty():
		presenter = get_node_or_null(pose_receiver_owner_path)
	elif is_instance_valid(character):
		presenter = character.get_node_or_null("AnimationPresenter")
	if is_instance_valid(presenter) and presenter.has_method("set_swing_presentation"):
		presenter.call("set_swing_presentation", mode, lean_radians, pump_sample)


func _set_aerial_flip_presentation(
	active: bool,
	pitch_radians: float = 0.0,
	progress: float = 0.0,
	pivot_height: float = 0.68
) -> void:
	var presenter: Node = null
	if not pose_receiver_owner_path.is_empty():
		presenter = get_node_or_null(pose_receiver_owner_path)
	elif is_instance_valid(character):
		presenter = character.get_node_or_null("AnimationPresenter")
	if is_instance_valid(presenter) and presenter.has_method("set_aerial_flip_presentation"):
		presenter.call("set_aerial_flip_presentation", active, pitch_radians, progress, pivot_height)


func _commit_line_offer(
	offer: ParkourStationOffer,
	support: ParkourStationLineSupport
) -> bool:
	if offer == null or offer.contact == null or support == null or not is_instance_valid(character):
		return false
	var plan := support.make_line_entry_plan(offer.contact)
	if not plan.valid \
		or character.global_position.distance_to(plan.target_feet) > LINE_MAX_ENTRY_DISTANCE \
		or not traversal_segment_clear(character.global_position, plan.target_feet, [], LINE_HANG_CAPSULE_HEIGHT):
		return false
	var entry_planar_speed := Vector2(character.velocity.x, character.velocity.z).length()
	var start_pos := character.global_position
	if has_active_station():
		release_active_station(&"interrupted")
	if not character.begin_external_control(false, Vector3.INF, LINE_HANG_CAPSULE_HEIGHT):
		return false

	_active_mode = int(offer.mode)
	_active_support_ref = weakref(support)
	_line_is_zip = offer.mode == ParkourStationOffer.Mode.ZIP_LINE
	line_length = plan.length
	if _line_is_zip:
		line_distance = clampf(plan.progress * line_length, 0.15, maxf(0.15, line_length - 0.95))
	else:
		line_distance = clampf(plan.progress * line_length, 0.28, maxf(0.28, line_length - 0.28))
	line_progress = clampf(line_distance / maxf(line_length, 0.001), 0.0, 1.0)
	_line_time = 0.0
	_line_crawl_phase = 0.0
	_line_zip_min = plan.speed_limits.x
	_line_zip_max = plan.speed_limits.y
	zip_speed = clampf(entry_planar_speed, _line_zip_min, _line_zip_max)
	zip_swing_amount = 0.0

	var line_xz := planar_direction(plan.direction)
	if line_xz.is_zero_approx():
		line_xz = actor_planar_forward()
	_line_facing_sign = 1.0 if (_line_is_zip or actor_planar_forward().dot(line_xz) >= 0.0) else -1.0

	support.notify_rider_attach(line_progress)
	var target_feet := support.get_line_feet_at(line_progress, _line_is_zip)
	_line_entry_offset = start_pos - target_feet
	var initial_vel := line_xz * (zip_speed if _line_is_zip else 0.0)
	character.step_external_motion(start_pos, initial_vel, line_xz * _line_facing_sign, 0.0, false)
	if _line_is_zip:
		_set_hang_presentation(&"zip_glide", zip_swing_amount)
	else:
		_set_hang_presentation(&"sloth_hang")
	_update_line_pose_targets(support, _line_is_zip)
	station_entered.emit(offer.mode, support)
	return true


func _update_zip_line(delta: float) -> void:
	var support := get_active_support() as ParkourStationLineSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled):
		line_cooldown = LINE_COOLDOWN_DROP
		release_active_station(&"support_lost")
		return
	if character.was_jump_pressed_last_tick():
		_finish_zip_line(support, true)
		return
	if character.was_slide_pressed_last_tick():
		_drop_from_line(support, true)
		return

	var line_dir := support.get_line_direction()
	var line_xz := planar_direction(line_dir)
	if line_xz.is_zero_approx():
		line_xz = actor_planar_forward()
	_line_time += delta
	var slope_accel := maxf(ZIP_MIN_SLOPE_ACCEL, -line_dir.y * character.gravity)
	zip_speed = clampf(zip_speed + slope_accel * delta, _line_zip_min, _line_zip_max)
	line_distance += zip_speed * delta
	line_progress = clampf(line_distance / maxf(line_length, 0.001), 0.0, 1.0)
	if line_distance >= line_length - ZIP_END_MARGIN:
		_finish_zip_line(support, false)
		return

	var target_feet := support.get_line_feet_at(line_progress, true)
	var next_feet := target_feet
	if _line_time < ZIP_ENTRY_SETTLE_DURATION:
		var entry_t := smoothstep(0.0, 1.0, _line_time / ZIP_ENTRY_SETTLE_DURATION)
		var catch_dip := Vector3.DOWN * (sin(PI * entry_t) * ZIP_ENTRY_CATCH_DIP)
		next_feet = target_feet + _line_entry_offset * (1.0 - entry_t) + catch_dip
	if not traversal_segment_clear(character.global_position, next_feet, [], LINE_HANG_CAPSULE_HEIGHT):
		line_cooldown = LINE_COOLDOWN_DROP
		release_active_station(&"blocked")
		return

	support.set_rider_progress(line_progress)
	zip_swing_amount = _compute_zip_swing_amount(line_progress)
	character.step_external_motion(next_feet, line_xz * zip_speed, line_xz, 0.0, false)
	_set_hang_presentation(&"zip_glide", zip_swing_amount)
	_update_line_pose_targets(support, true)


func _finish_zip_line(support: ParkourStationLineSupport, jumped_off: bool) -> void:
	var dir := actor_planar_forward()
	if is_instance_valid(support):
		var line_xz := planar_direction(support.get_line_direction())
		if not line_xz.is_zero_approx():
			dir = line_xz
	var fwd_mult := ZIP_JUMP_FORWARD_RATIO if jumped_off else ZIP_END_FORWARD_RATIO
	var up_vel := ZIP_JUMP_UP_SPEED if jumped_off else ZIP_END_UP_SPEED
	var launch_vel := Vector3(dir.x * zip_speed * fwd_mult, up_vel, dir.z * zip_speed * fwd_mult)
	line_cooldown = LINE_COOLDOWN_ZIP_JUMP if jumped_off else LINE_COOLDOWN_ZIP_END
	character.launch(launch_vel, Vector3.INF, 0.0 if jumped_off else 0.22)
	release_active_station(&"jumped" if jumped_off else &"completed")


func _update_sloth_line(delta: float) -> void:
	var support := get_active_support() as ParkourStationLineSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled):
		line_cooldown = LINE_COOLDOWN_DROP
		release_active_station(&"support_lost")
		return
	if character.was_jump_pressed_last_tick():
		_jump_off_sloth_line()
		return
	if character.was_slide_pressed_last_tick():
		_drop_from_line(support, false)
		return

	var line_dir := support.get_line_direction()
	var line_xz := planar_direction(line_dir)
	if line_xz.is_zero_approx():
		line_xz = actor_planar_forward()
	var wish := character.get_intent_direction()
	var along := clampf(wish.dot(line_xz), -1.0, 1.0)
	var step_dir := 1.0 if along > SLOTH_INPUT_THRESHOLD else (-1.0 if along < -SLOTH_INPUT_THRESHOLD else 0.0)

	_line_time += delta
	if step_dir != 0.0:
		_line_facing_sign = step_dir
	line_distance = clampf(line_distance + step_dir * SLOTH_CRAWL_SPEED * delta, 0.0, line_length)
	line_progress = clampf(line_distance / maxf(line_length, 0.001), 0.0, 1.0)

	if line_distance <= SLOTH_END_MARGIN or line_distance >= line_length - SLOTH_END_MARGIN:
		var exit_sign := 1.0 if line_distance >= line_length - SLOTH_END_MARGIN else -1.0
		var launch_vel := line_xz * (exit_sign * SLOTH_END_FORWARD_SPEED) + Vector3.UP * SLOTH_END_UP_SPEED
		line_cooldown = LINE_COOLDOWN_DROP
		character.launch(launch_vel)
		release_active_station(&"completed")
		return

	var target_feet := support.get_line_feet_at(line_progress, false)
	var next_feet := target_feet
	if _line_time < SLOTH_ENTRY_SETTLE_DURATION:
		var entry_t := smoothstep(0.0, 1.0, _line_time / SLOTH_ENTRY_SETTLE_DURATION)
		next_feet = target_feet + _line_entry_offset * (1.0 - entry_t)
	if not traversal_segment_clear(character.global_position, next_feet, [], LINE_HANG_CAPSULE_HEIGHT):
		line_cooldown = LINE_COOLDOWN_DROP
		release_active_station(&"blocked")
		return

	support.set_rider_progress(line_progress)
	var face := line_xz * _line_facing_sign
	var crawling := absf(step_dir) > 0.5
	if crawling:
		_line_crawl_phase = fposmod(_line_crawl_phase + (SLOTH_CRAWL_SPEED * delta) / SLOTH_CRAWL_CYCLE_METRES, 1.0)
		_set_hang_presentation(&"sloth_crawl", _line_crawl_phase)
	else:
		_set_hang_presentation(&"sloth_hang")
	character.step_external_motion(next_feet, line_xz * (step_dir * SLOTH_CRAWL_SPEED), face, 0.0, false)
	_update_line_pose_targets(support, false)


func _jump_off_sloth_line() -> void:
	var fwd := actor_planar_forward()
	var launch_vel := fwd * SLOTH_JUMP_FORWARD_SPEED + Vector3.UP * SLOTH_JUMP_UP_SPEED
	line_cooldown = LINE_COOLDOWN_SLOTH_JUMP
	character.launch(launch_vel)
	release_active_station(&"jumped")


func _drop_from_line(_support: ParkourStationLineSupport, _is_zip: bool) -> void:
	line_cooldown = LINE_COOLDOWN_DROP
	release_active_station(&"dropped")


func _compute_zip_swing_amount(progress: float) -> float:
	var ramp_progress := smoothstep(0.0, ZIP_FULL_SWING_PROGRESS, clampf(progress, 0.0, 1.0))
	var ramp_time := smoothstep(0.0, ZIP_ENTRY_SETTLE_DURATION, _line_time)
	return clampf(ramp_progress * ramp_time, 0.0, 1.0)


func _update_line_pose_targets(support: ParkourStationLineSupport, is_zip: bool) -> void:
	var receiver := get_pose_receiver()
	if receiver == null or support == null:
		return
	var support_node: Node3D = support
	if is_zip:
		var pulley := support.get_pulley_node()
		if is_instance_valid(pulley) and pulley.is_inside_tree():
			support_node = pulley
	if not is_instance_valid(support_node) or not support_node.is_inside_tree():
		return

	var support_inv := support_node.global_transform.affine_inverse()
	var station_contacts := contacts
	var line_xz := planar_direction(support.get_line_direction())
	if line_xz.is_zero_approx():
		line_xz = actor_planar_forward()

	for side in 2:
		var slot := ShSupportTarget.SLOT_LEFT_HAND if side == 0 else ShSupportTarget.SLOT_RIGHT_HAND
		var side_sign := -1.0 if side == 0 else 1.0
		var palm_world := Vector3.ZERO
		var world_basis := Basis.IDENTITY
		var pole_world := Vector3.DOWN

		if is_zip:
			var right := line_xz.cross(Vector3.UP).normalized()
			var half_span := minf(ZIP_HAND_HALF_SPAN, maxf(0.06, support.get_pulley_handle_half_width() - 0.04))
			var handle_world := support.get_pulley_handle_world_pos()
			palm_world = handle_world + right * (side_sign * half_span) + Vector3.DOWN * 0.025
			world_basis = ShTwoBoneIK.basis_from_forward_up(line_xz, Vector3.UP)
			pole_world = (Vector3.DOWN * 0.70 - line_xz * 0.50 + right * (side_sign * 0.35)).normalized()
		else:
			var face := line_xz * _line_facing_sign
			var right := face.cross(Vector3.UP).normalized()
			var rope_world := support.get_rope_world_pos_at_t(line_progress)
			var sloth_entry_offset := Vector3.ZERO
			if _line_time < SLOTH_ENTRY_SETTLE_DURATION:
				var entry_t := smoothstep(0.0, 1.0, _line_time / SLOTH_ENTRY_SETTLE_DURATION)
				sloth_entry_offset = _line_entry_offset * (1.0 - entry_t)
			var rope_r := support.get_line_rope_radius()
			var crawl_reach := sin(_line_crawl_phase * TAU) * 0.055 * side_sign if _line_crawl_phase > 0.0 else 0.0
			palm_world = rope_world + sloth_entry_offset \
				+ face * (SLOTH_HAND_FORWARD_OFFSET + crawl_reach) \
				+ right * (side_sign * (rope_r + 0.012)) \
				- Vector3.UP * 0.012
			world_basis = ShTwoBoneIK.basis_from_forward_up(face, Vector3.UP)
			pole_world = (Vector3.DOWN * 0.65 - face * 0.45 + right * (side_sign * 0.40)).normalized()

		var local_contact := support_inv * Transform3D(world_basis, palm_world)
		var pole_local := (support_inv.basis * pole_world).normalized()
		station_contacts.set_target(slot, support_node, local_contact, 1.0,
			ShSupportTarget.Intent.LOCKED, pole_local)


func _commit_swing_offer(
	offer: ParkourStationOffer,
	support: ParkourStationSwingSupport
) -> bool:
	if offer == null or offer.contact == null or support == null or not is_instance_valid(character):
		return false
	var plan := support.make_swing_entry_plan(offer.contact, SWING_MAX_ENTRY_DISTANCE)
	if not plan.valid or not traversal_segment_clear(character.global_position, plan.target_feet, [], SWING_HANG_CAPSULE_HEIGHT):
		return false
	var start_pos := character.global_position
	if has_active_station():
		release_active_station(&"interrupted")
	_clear_swing_backflip()
	if not character.begin_external_control(false, Vector3.INF, SWING_HANG_CAPSULE_HEIGHT):
		return false

	_active_mode = int(ParkourStationOffer.Mode.ROPE_SWING)
	_active_support_ref = weakref(support)
	_swing_anchor = plan.anchor
	_swing_length = plan.length
	_swing_max_angle = plan.max_angle
	_swing_pump_accel = plan.pump_accel
	_swing_launch_boost_up = plan.launch_boost_up
	_swing_plane_fwd = plan.plane_forward
	swing_angle = plan.angle
	swing_angular_velocity = plan.angular_velocity
	_swing_time = 0.0
	_swing_entry_offset = plan.entry_offset
	_swing_lean = swing_angle + 0.42
	last_swing_release_kind = &""

	support.set_swing_ridden(true)
	support.set_swing_ridden_pose(plan.connector, _swing_plane_fwd)
	var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
	var lin_vel := tangent * (swing_angular_velocity * _swing_length)
	character.step_external_motion(start_pos, lin_vel, _swing_plane_fwd, 0.0, false)
	_set_swing_presentation(&"rope_swing", _swing_lean, _swing_pump_sample())
	_update_swing_pose_targets(support)
	station_entered.emit(ParkourStationOffer.Mode.ROPE_SWING, support)
	return true


func _update_rope_swing(delta: float) -> void:
	var support := get_active_support() as ParkourStationSwingSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled):
		swing_cooldown = SWING_COOLDOWN_SECONDS
		last_swing_release_kind = &"support_lost"
		release_active_station(&"support_lost")
		return
	if character.was_jump_pressed_last_tick():
		_jump_off_rope_swing()
		return
	if character.was_slide_pressed_last_tick():
		_drop_from_rope_swing()
		return
	if not is_grip_hold_pressed():
		_release_rope_swing_grip()
		return

	var wish := character.get_intent_direction()
	var pump_in := clampf(wish.dot(_swing_plane_fwd), -1.0, 1.0)
	var plane_right := _swing_plane_fwd.cross(Vector3.UP).normalized()
	var steer_in := clampf(wish.dot(plane_right), -1.0, 1.0)
	_swing_plane_fwd = _swing_plane_fwd.rotated(
		Vector3.UP, deg_to_rad(-steer_in * SWING_STEER_DEG_PER_SEC * delta)
	).normalized()

	var res := ParkourSwingSolverScript.advance(
		delta,
		swing_angle,
		swing_angular_velocity,
		_swing_length,
		pump_in,
		_swing_pump_accel,
		_swing_max_angle
	)
	swing_angle = res.x
	swing_angular_velocity = res.y
	_swing_time += delta

	var rope_dir := _swing_plane_fwd * sin(swing_angle) - Vector3.UP * cos(swing_angle)
	_swing_lean = swing_angle + 0.42 + (pump_in * (0.14 if pump_in >= 0.0 else 0.07))
	var knot := _swing_anchor + rope_dir * _swing_length
	var entering := _swing_time < SWING_ENTRY_BLEND_DURATION
	if entering:
		knot += _swing_entry_offset * (1.0 - smoothstep(0.0, SWING_ENTRY_BLEND_DURATION, _swing_time))
	var target_feet := ParkourSwingSolverScript.feet_at(_swing_plane_fwd, knot, _swing_lean)
	if entering:
		target_feet = character.global_position.lerp(target_feet, 1.0 - exp(-32.0 * delta))
	if not traversal_segment_clear(character.global_position, target_feet, [], SWING_HANG_CAPSULE_HEIGHT):
		swing_cooldown = SWING_COOLDOWN_SECONDS
		last_swing_release_kind = &"blocked"
		release_active_station(&"blocked")
		return

	var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
	var lin_vel := tangent * (swing_angular_velocity * _swing_length)
	support.set_swing_ridden_pose(knot, _swing_plane_fwd)
	character.step_external_motion(target_feet, lin_vel, _swing_plane_fwd, 0.0, false)

	var swing_anim := &"rope_swing_fwd" if pump_in > SWING_PUMP_ANIM_THRESHOLD \
		else (&"rope_swing_back" if pump_in < -SWING_PUMP_ANIM_THRESHOLD else &"rope_swing")
	_set_swing_presentation(swing_anim, _swing_lean, _swing_pump_sample())
	_update_swing_pose_targets(support)


func _jump_off_rope_swing() -> void:
	# Shift + Jump together launches a tangent backflip.
	var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
	var lin_vel := tangent * (swing_angular_velocity * _swing_length)
	lin_vel.y = maxf(lin_vel.y, _swing_launch_boost_up)
	var release_lean := _swing_lean
	var release_ang_vel := swing_angular_velocity
	swing_cooldown = SWING_COOLDOWN_SECONDS
	last_swing_release_kind = &"backflip"
	character.launch(lin_vel)
	release_active_station(&"jumped")
	_start_swing_backflip(release_lean, release_ang_vel)


func _release_rope_swing_grip() -> void:
	# Releasing Shift without Jump: shallow leap before full swing, clean fall at full swing / descending.
	var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
	var lin_vel := tangent * (swing_angular_velocity * _swing_length)
	swing_cooldown = SWING_COOLDOWN_SECONDS
	if _is_swing_shallow_leap_release():
		last_swing_release_kind = &"early_leap"
		lin_vel.y = maxf(lin_vel.y, 0.0) + _swing_launch_boost_up * SWING_SHALLOW_LEAP_BOOST_SCALE
		character.launch(lin_vel)
		release_active_station(&"jumped")
		return
	last_swing_release_kind = &"full_release_fall"
	lin_vel.y = minf(lin_vel.y, 0.0)
	character.launch(lin_vel)
	release_active_station(&"dropped")


func _drop_from_rope_swing() -> void:
	swing_cooldown = SWING_COOLDOWN_SECONDS
	last_swing_release_kind = &"dropped"
	release_active_station(&"dropped")


func _is_swing_shallow_leap_release() -> bool:
	var full_arc := ParkourSwingSolverScript.maximum_arc(_swing_max_angle)
	var arc_ratio := absf(swing_angle) / maxf(full_arc, 0.1)
	if arc_ratio >= SWING_FULL_RELEASE_ARC_RATIO:
		return false
	var rising_away_from_bottom := swing_angle * swing_angular_velocity > 0.0
	var near_bottom_release := absf(swing_angle) < deg_to_rad(10.0)
	return rising_away_from_bottom or near_bottom_release


func _swing_pump_sample() -> Vector2:
	var angle_unit := clampf(swing_angle / maxf(_swing_max_angle, 0.1), -1.0, 1.0)
	var natural_frequency := sqrt(9.8 / maxf(_swing_length, 0.8))
	var peak_speed := maxf(0.35, natural_frequency * maxf(_swing_max_angle, 0.25))
	var speed_unit := clampf(swing_angular_velocity / peak_speed, -1.0, 1.0)
	return Vector2(angle_unit, speed_unit)


func _start_swing_backflip(release_pitch: float, release_ang_vel: float) -> void:
	swing_backflip_active = true
	_backflip_elapsed = 0.0
	swing_backflip_progress = 0.0
	_backflip_release_pitch = release_pitch
	var turn_direction := -1.0 if release_ang_vel < 0.0 else 1.0
	_backflip_target_pitch = turn_direction * TAU
	var remaining_turn := absf(_backflip_target_pitch - _backflip_release_pitch)
	_backflip_initial_turn_slope = clampf(
		0.60 * absf(release_ang_vel) * SWING_BACKFLIP_DURATION / maxf(remaining_turn, 0.1),
		0.0,
		SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE
	)
	var pivot_h := character.get_standing_capsule_height() * 0.5 if is_instance_valid(character) else 0.68
	_set_aerial_flip_presentation(true, _backflip_release_pitch, 0.0, pivot_h)


func _update_swing_backflip(delta: float) -> void:
	if not swing_backflip_active:
		return
	if get_movement_mode() != MOVEMENT_MODE_LOCOMOTION or not is_instance_valid(character) \
		or character.is_on_floor():
		_clear_swing_backflip()
		return
	_backflip_elapsed += delta
	swing_backflip_progress = clampf(_backflip_elapsed / SWING_BACKFLIP_DURATION, 0.0, 1.0)
	var turn_t := _swing_backflip_turn_progress(swing_backflip_progress, _backflip_initial_turn_slope)
	var pitch := lerpf(_backflip_release_pitch, _backflip_target_pitch, turn_t)
	var pivot_h := character.get_standing_capsule_height() * 0.5
	_set_aerial_flip_presentation(true, pitch, swing_backflip_progress, pivot_h)
	if swing_backflip_progress >= 1.0:
		_clear_swing_backflip()


static func _swing_backflip_turn_progress(progress: float, initial_slope: float = 0.0) -> float:
	var t := clampf(progress, 0.0, 1.0)
	var front_loaded := 1.0 - pow(1.0 - t, 5.0) * (1.0 + 5.0 * t)
	return clampf(
		front_loaded + clampf(initial_slope, 0.0, SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE) \
		* t * pow(1.0 - t, 5.0),
		0.0,
		1.0
	)


func _clear_swing_backflip() -> void:
	swing_backflip_active = false
	swing_backflip_progress = -1.0
	_backflip_elapsed = 0.0
	_backflip_release_pitch = 0.0
	_backflip_target_pitch = 0.0
	_backflip_initial_turn_slope = 0.0
	_set_aerial_flip_presentation(false)


func _update_swing_pose_targets(support: ParkourStationSwingSupport) -> void:
	var receiver := get_pose_receiver()
	if receiver == null or support == null:
		return
	var support_node := support.get_swing_handle_node()
	if not is_instance_valid(support_node) or not support_node.is_inside_tree():
		support_node = support
	if not is_instance_valid(support_node) or not support_node.is_inside_tree():
		return

	var station_contacts := contacts
	if station_contacts.owns(ShSupportTarget.SLOT_LEFT_HAND, support_node) \
		and station_contacts.owns(ShSupportTarget.SLOT_RIGHT_HAND, support_node):
		return
	for side in 2:
		var slot := ShSupportTarget.SLOT_LEFT_HAND if side == 0 else ShSupportTarget.SLOT_RIGHT_HAND
		var side_sign := -1.0 if side == 0 else 1.0
		var local_contact := Transform3D(Basis.IDENTITY, support.get_swing_hand_grip_local(side))
		var pole_local := Vector3(side_sign * 0.35, -0.65, 0.35).normalized()
		station_contacts.set_target(slot, support_node, local_contact, 1.0,
			ShSupportTarget.Intent.LOCKED, pole_local)


func traversal_segment_clear(
	from_feet: Vector3,
	to_feet: Vector3,
	extra_exclude: Array[RID] = [],
	capsule_height_override: float = -1.0
) -> bool:
	if not is_instance_valid(character) or character.get_world_3d() == null:
		return false
	var standing_radius := character.get_standing_capsule_radius()
	var standing_height := character.get_standing_capsule_height()
	var effective_height := standing_height
	if is_finite(capsule_height_override) and capsule_height_override > 0.0:
		effective_height = clampf(capsule_height_override, standing_radius * 2.0, standing_height)
	var radius := maxf(0.05, standing_radius - TRAVERSAL_CONTACT_SLOP)
	var height := maxf(radius * 2.0, effective_height - TRAVERSAL_CONTACT_SLOP * 2.0)
	_traversal_capsule.radius = radius
	_traversal_capsule.height = height
	var offset := Vector3.UP * (effective_height * 0.5)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _traversal_capsule
	query.transform = Transform3D(Basis.IDENTITY, from_feet + offset)
	query.collision_mask = character.collision_mask
	var excluded_rids: Array[RID] = [character.get_rid()]
	excluded_rids.append_array(extra_exclude)
	query.exclude = excluded_rids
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


func traversal_path_clear(path: Callable) -> bool:
	var previous := character.global_position
	for step in range(1, TRAVERSAL_PATH_SECTIONS + 1):
		var target: Vector3 = path.call(float(step) / float(TRAVERSAL_PATH_SECTIONS))
		if not traversal_segment_clear(previous, target):
			return false
		previous = target
	return true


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
			var is_floor_contact := normal.dot(Vector3.UP) >= floor_normal_dot_min
			if not is_floor_contact and not is_perch_hold_pressed():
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
				if not is_floor_contact:
					var step_offer := _balance.make_step_offer(capability, station_contact)
					if step_offer != null:
						offers.append(step_offer)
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
	_contacts.release_all()
	for behavior: ParkourStationBehavior in _owned_behaviors:
		behavior.reset()
	line_cooldown = 0.0
	swing_cooldown = 0.0
	last_swing_release_kind = &""
	_last_station_entry_physics_frame = -1
	_reset_line_runtime_state()
	_reset_swing_runtime_state()
	set_balance_presentation(false)
	_set_hang_presentation(&"")
	_set_swing_presentation(&"")
	_clear_swing_backflip()


func _release_tracked_pose_tokens() -> void:
	_contacts.release_all()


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
		if is_instance_valid(character) and _station_registry != null:
			_station_registry.register_actor_interactor(character, self)
	return _station_registry


func _find_station_scene_root() -> Node:
	var cursor: Node = self
	if not is_inside_tree():
		return cursor
	while cursor.get_parent() != null and cursor.get_parent() != get_tree().root:
		cursor = cursor.get_parent()
	return cursor
