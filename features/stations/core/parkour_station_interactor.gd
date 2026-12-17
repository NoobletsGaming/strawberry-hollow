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
const TRAVERSAL_CONTACT_SLOP := 0.02
const TRAVERSAL_PATH_SECTIONS := 6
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
var _trampoline := ParkourTrampolineBehavior.new()
var _perch := ParkourPerchBehavior.new()
var _balance := ParkourBalanceBehavior.new()
var _line := ParkourLineBehavior.new()
var _swing := ParkourSwingBehavior.new()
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
var balance_progress: float:
	get: return _balance.progress
	set(value): _balance.progress = value
var balance_direction: float:
	get: return _balance.direction
	set(value): _balance.direction = value
var line_cooldown: float:
	get: return _line.cooldown
	set(value): _line.cooldown = value
var line_progress: float:
	get: return _line.progress
	set(value): _line.progress = value
var line_distance: float:
	get: return _line.distance
	set(value): _line.distance = value
var line_length: float:
	get: return _line.length
	set(value): _line.length = value
var zip_speed: float:
	get: return _line.zip_speed
	set(value): _line.zip_speed = value
var zip_swing_amount: float:
	get: return _line.zip_swing_amount
	set(value): _line.zip_swing_amount = value
var swing_cooldown: float:
	get: return _swing.swing_cooldown
	set(value): _swing.swing_cooldown = value
var swing_angle: float:
	get: return _swing.swing_angle
	set(value): _swing.swing_angle = value
var swing_angular_velocity: float:
	get: return _swing.swing_angular_velocity
	set(value): _swing.swing_angular_velocity = value
var swing_backflip_active: bool:
	get: return _swing.swing_backflip_active
var swing_backflip_progress: float:
	get: return _swing.swing_backflip_progress
	set(value): _swing.swing_backflip_progress = value
var last_swing_release_kind: StringName:
	get: return _swing.last_swing_release_kind
	set(value): _swing.last_swing_release_kind = value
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

var _contacts := ParkourStationContacts.new()
var contacts: ParkourStationContacts:
	get:
		_contacts.set_receiver(get_pose_receiver())
		return _contacts

var _behaviors: Dictionary[int, ParkourStationBehavior] = {}
var _owned_behaviors: Array[ParkourStationBehavior] = []
var _station_registry: ParkourStationRegistry
var _offer_resolver: ParkourStationOfferResolver
var _active_mode: int = NO_ACTIVE_MODE
var _next_behavior_session: int = 0
var _active_behavior_session: int = 0
var _pending_swap_session: int = 0
var _active_support_ref: WeakRef
var _traversal_capsule: CapsuleShape3D = CapsuleShape3D.new()
var _last_station_entry_physics_frame: int = -1
var _pose_receiver_override: ShPoseReceiver
var _has_pose_receiver_override: bool = false


func _init() -> void:
	register_behavior(ParkourStationOffer.Mode.TRAMPOLINE, _trampoline)
	register_behavior(ParkourStationOffer.Mode.PERCH, _perch)
	register_behavior(ParkourStationOffer.Mode.BALANCE_BEAM, _balance)
	register_behavior(ParkourStationOffer.Mode.BALANCE_ROPE, _balance)
	register_behavior(ParkourStationOffer.Mode.SLOTH_LINE, _line)
	register_behavior(ParkourStationOffer.Mode.ZIP_LINE, _line)
	register_behavior(ParkourStationOffer.Mode.ROPE_SWING, _swing)


## Register an actor-local behavior. Replacement is explicit and only allowed
## before the interactor enters the scene tree.
func register_behavior(mode: ParkourStationOffer.Mode, behavior: ParkourStationBehavior, replace_existing := false) -> bool:
	if behavior == null or is_inside_tree() or has_active_station() \
		or (_behaviors.has(int(mode)) and not replace_existing):
		return false
	if not behavior.bind_lifecycle(self):
		return false
	var previous: ParkourStationBehavior = _behaviors.get(int(mode))
	_behaviors[int(mode)] = behavior
	if previous != null and not _behaviors.values().has(previous):
		_owned_behaviors.erase(previous)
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
	for behavior: ParkourStationBehavior in _input_recipients():
		behavior.clear_input()
	release_active_station(&"exited_tree")
	_contacts.release_all()
	if is_instance_valid(character) and _station_registry != null:
		_station_registry.unregister_actor_interactor(character, self)
	if is_instance_valid(character) and character.motion_updated.is_connected(_on_character_motion_updated):
		character.motion_updated.disconnect(_on_character_motion_updated)
	_station_registry = null


## Grip remains shared by balance and swing if the perch behavior is replaced.
func _input_recipients() -> Array[ParkourStationBehavior]:
	var recipients := _owned_behaviors.duplicate()
	if not recipients.has(_perch):
		recipients.append(_perch)
	return recipients


func _input(event: InputEvent) -> void:
	for behavior: ParkourStationBehavior in _input_recipients():
		behavior.handle_input(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		for behavior: ParkourStationBehavior in _input_recipients():
			behavior.clear_input()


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
	return behavior.movement_mode() if behavior != null else MOVEMENT_MODE_LOCOMOTION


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
	var behavior := _behavior_for_mode(_active_mode)
	var support := get_active_support()
	_pending_swap_session = 0
	_active_mode = NO_ACTIVE_MODE
	_active_support_ref = null
	_active_behavior_session = 0
	if behavior != null:
		behavior.end_session()
		behavior.exit(reason, support)
	_release_tracked_pose_tokens()
	station_released.emit(released_mode, reason)
	return true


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
	return behavior.evaluate(offer) if behavior != null else ParkourStationEntryResult.reject(&"unsupported_mode")


func request_station_entry(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	var decision := evaluate_station_offer(offer)
	if not decision.accepted:
		station_offer_rejected.emit(offer, decision.reason)
		return decision
	var previous_accepted_frame := _last_station_entry_physics_frame
	_last_station_entry_physics_frame = Engine.get_physics_frames()
	var behavior := _behavior_for_mode(int(offer.mode))
	var committed := false
	if behavior != null and behavior.can_enter(offer):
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
	var was_exclusive := get_movement_mode() != MOVEMENT_MODE_LOCOMOTION
	var jump_pressed_now := character.was_jump_pressed_last_tick()
	_update_active_station(delta)
	for behavior: ParkourStationBehavior in _owned_behaviors:
		behavior.after_motion(delta)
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


func set_hang_presentation(mode: StringName = &"", phase_or_swing: float = 0.0) -> void:
	var presenter: Node = null
	if not pose_receiver_owner_path.is_empty():
		presenter = get_node_or_null(pose_receiver_owner_path)
	elif is_instance_valid(character):
		presenter = character.get_node_or_null("AnimationPresenter")
	if is_instance_valid(presenter) and presenter.has_method("set_hang_presentation"):
		presenter.call("set_hang_presentation", mode, phase_or_swing)


func set_swing_presentation(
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


func set_aerial_flip_presentation(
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
					for behavior: ParkourStationBehavior in _owned_behaviors:
						var side_offer := behavior.make_side_offer(capability, station_contact)
						if side_offer != null:
							offers.append(side_offer)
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
	_last_station_entry_physics_frame = -1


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
