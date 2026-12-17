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

const BalanceFootingScript := preload("res://features/runner/movement/balance_footing.gd")
const ParkourSwingSolverScript := preload("res://features/runner/movement/parkour_swing_solver.gd")
const WallClimbMotionScript := preload("res://features/runner/climbing/wall_climb_motion.gd")
const WallClimbGeometryScript := preload("res://features/runner/climbing/wall_climb_geometry.gd")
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
const BALANCE_COOLDOWN_SECONDS := 0.35
const BALANCE_WALK_SPEED := 1.70
const BALANCE_INPUT_THRESHOLD := 0.12
const BALANCE_TURN_THRESHOLD := 0.65
const BALANCE_MAX_UPWARD_SPEED := 1.5
const BALANCE_JUMP_OFF_SPEED := 3.8
const BALANCE_ROPE_APPROACH_MIN_INTENT_SQ := 0.09
const BALANCE_ROPE_GRIP_LOCK_WEIGHT := 0.95
const BALANCE_ENTRY_BLEND_SPEED := 2.8
const BALANCE_ENTRY_MIN_DURATION := 0.10
const BALANCE_ENTRY_MAX_DURATION := 0.18
const BALANCE_ENTRY_SETTLE_LOAD := 0.14
const BALANCE_ENTRY_MAX_CARRY_SPEED := 2.60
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
const MOVEMENT_MODE_CLIMB_TOWER := &"ClimbTower"
const CLIMB_TOWER_COOLDOWN_SECONDS := 0.35
const CLIMB_TOWER_PROBE_INTERVAL := 0.05
const CLIMB_TOWER_BODY_INSET := 0.16
const CLIMB_TOWER_MANTLE_DURATION := 0.28
const CLIMB_TOWER_CATCH_BLEND_DURATION := 0.14
const CLIMB_DISPLAY_SMOOTH_RATE := 18.0
const CLIMB_MIN_HAND_FOOT_GAP := 0.52
const CLIMB_SKIP_FOOT_SEARCH_DEPTH := 1.05
const CLIMB_FALLBACK_HAND_FOOT_GAP := 0.64
const CLIMB_DEFAULT_LIMB_OFFSETS: Array[Vector3] = [
	Vector3(-0.14, 0.72, 0.0),
	Vector3(0.14, 0.72, 0.0),
	Vector3(-0.08, 0.38, 0.0),
	Vector3(0.08, 0.38, 0.0),
]
const CLIMB_DEFAULT_LIMB_LENGTHS: Array[float] = [0.42, 0.42, 0.44, 0.44]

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
var beam_cooldown: float = 0.0
var line_cooldown: float = 0.0
var swing_cooldown: float = 0.0
var climb_cooldown: float = 0.0
var balance_progress: float = 0.0
var balance_direction: float = 1.0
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
var _balance_footing := BalanceFootingScript.new()
var _balance_previous_progress: float = 0.0
var _rope_guide_bend: ParkourStationBalanceBend
var _rope_guide_bend_identity: int = -1
var _rope_guide_axis: Vector3 = Vector3.ZERO
var _balance_pose_support_id: int = 0
var _balance_entry_offset: Vector3 = Vector3.ZERO
var _balance_entry_elapsed: float = 0.0
var _balance_entry_duration: float = 0.0
var _balance_entry_carry_speed: float = 0.0
var _line_is_zip: bool = false
var _line_facing_sign: float = 1.0
var _line_time: float = 0.0
var _line_zip_min: float = 3.80
var _line_zip_max: float = 7.40
var _line_crawl_phase: float = 0.0
var _line_pose_support_id: int = 0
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
var _swing_pose_support_id: int = 0
var _backflip_elapsed: float = 0.0
var _backflip_release_pitch: float = 0.0
var _backflip_target_pitch: float = 0.0
var _backflip_initial_turn_slope: float = 0.0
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
var _wall_climb := WallClimbMotionScript.new()
var _wall_climb_configured: bool = false
var _climb_probe_timer: float = 0.0
var _climb_mantling: bool = false
var _climb_mantle_elapsed: float = 0.0
var _climb_mantle_start: Vector3 = Vector3.ZERO
var _climb_mantle_end: Vector3 = Vector3.ZERO
var _climb_mantle_facing: Vector3 = Vector3.FORWARD
var _climb_release_velocity: Vector3 = Vector3.ZERO
var _climb_release_position: Vector3 = Vector3.INF
var _climb_pose_support_id: int = 0
var _climb_entry_blend_elapsed: float = 0.0
var _climb_entry_start_pos: Vector3 = Vector3.ZERO
var _climb_logical_pos: Vector3 = Vector3.ZERO
var _climb_display_pos: Vector3 = Vector3.ZERO
var _climb_has_logical_pos: bool = false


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
	if is_instance_valid(character) and _station_registry != null:
		_station_registry.unregister_actor_interactor(character, self)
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


func is_grip_hold_pressed() -> bool:
	return is_perch_hold_pressed()


func has_balance_footing() -> bool:
	return (_active_mode == int(ParkourStationOffer.Mode.BALANCE_BEAM)
		or _active_mode == int(ParkourStationOffer.Mode.BALANCE_ROPE)) \
		and get_active_support() != null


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
	if _active_mode == int(ParkourStationOffer.Mode.BALANCE_BEAM):
		return MOVEMENT_MODE_BALANCE_BEAM
	if _active_mode == int(ParkourStationOffer.Mode.BALANCE_ROPE):
		return MOVEMENT_MODE_BALANCE_ROPE
	if _active_mode == int(ParkourStationOffer.Mode.ZIP_LINE):
		return MOVEMENT_MODE_ZIP_LINE
	if _active_mode == int(ParkourStationOffer.Mode.SLOTH_LINE):
		return MOVEMENT_MODE_SLOTH_LINE
	if _active_mode == int(ParkourStationOffer.Mode.ROPE_SWING):
		return MOVEMENT_MODE_ROPE_SWING
	if _active_mode == int(ParkourStationOffer.Mode.CLIMB_TOWER):
		return MOVEMENT_MODE_CLIMB_TOWER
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
	var active_line := get_active_support() as ParkourStationLineSupport
	var active_swing := get_active_support() as ParkourStationSwingSupport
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
	elif released_mode == ParkourStationOffer.Mode.BALANCE_BEAM \
		or released_mode == ParkourStationOffer.Mode.BALANCE_ROPE:
		perch_release_pos = Vector3.INF
		if reason == &"support_lost":
			perch_release_vel = Vector3.DOWN * 1.5
		elif reason == &"blocked":
			perch_release_vel = Vector3.DOWN
		else:
			perch_release_vel = Vector3.ZERO
	elif released_mode == ParkourStationOffer.Mode.ZIP_LINE \
		or released_mode == ParkourStationOffer.Mode.SLOTH_LINE:
		perch_release_pos = Vector3.INF
		if reason == &"support_lost":
			perch_release_vel = Vector3.DOWN * 1.5
		elif reason == &"blocked":
			perch_release_vel = Vector3.DOWN
		elif reason == &"dropped" and released_mode == ParkourStationOffer.Mode.ZIP_LINE \
			and active_line != null:
			perch_release_vel = _perch_planar_dir(active_line.get_line_direction()) * zip_speed
		else:
			perch_release_vel = Vector3.ZERO
	elif released_mode == ParkourStationOffer.Mode.ROPE_SWING:
		perch_release_pos = Vector3.INF
		if reason == &"support_lost":
			perch_release_vel = Vector3.DOWN * 1.5
		elif reason == &"blocked":
			perch_release_vel = Vector3.DOWN
		elif reason == &"dropped":
			var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
			var lin_vel := tangent * (swing_angular_velocity * _swing_length)
			perch_release_vel = Vector3(lin_vel.x, minf(lin_vel.y, 0.0), lin_vel.z)
		else:
			perch_release_vel = Vector3.ZERO
	elif released_mode == ParkourStationOffer.Mode.CLIMB_TOWER:
		perch_release_vel = _climb_release_velocity
		perch_release_pos = _climb_release_position
		if reason == &"support_lost":
			perch_release_vel = Vector3.DOWN * 1.5
			perch_release_pos = Vector3.INF
		elif reason == &"blocked":
			perch_release_vel = Vector3.DOWN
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
	_reset_balance_runtime_state()
	_reset_line_runtime_state()
	_reset_swing_runtime_state()
	_reset_climb_runtime_state()
	_set_balance_presentation(false)
	_set_hang_presentation(&"")
	_set_swing_presentation(&"")
	_set_climb_presentation(false)
	if reason != &"jumped" and reason != &"dropped":
		_clear_swing_backflip()
	if active_trampoline != null:
		active_trampoline.set_compression_depth(0.0)
	if active_line != null:
		active_line.notify_rider_release()
	if active_swing != null:
		active_swing.set_swing_ridden(false)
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
		ParkourStationOffer.Mode.BALANCE_BEAM, ParkourStationOffer.Mode.BALANCE_ROPE:
			var support := offer.support as ParkourStationBalanceSupport
			if support == null or support.get_balance_length() <= 0.0:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if not is_perch_hold_pressed():
				return ParkourStationEntryResult.reject(&"hold_not_pressed")
			if beam_cooldown > 0.0:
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
			var progress := _balance_entry_progress(offer.mode, support, offer.contact.actor_position)
			var target := support.get_balance_feet_at(progress)
			if not target.is_finite():
				return ParkourStationEntryResult.reject(&"invalid_support")
			if not _traversal_segment_clear(character.global_position, target, _balance_clearance_excludes(support)):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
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
				or not _traversal_segment_clear(character.global_position, plan.target_feet, [], LINE_HANG_CAPSULE_HEIGHT):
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
			if not _traversal_segment_clear(character.global_position, plan.target_feet, [], SWING_HANG_CAPSULE_HEIGHT):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.CLIMB_TOWER:
			var support := offer.support as ParkourClimbCapability
			if support == null or not support.is_climb_ready():
				return ParkourStationEntryResult.reject(&"invalid_support")
			if climb_cooldown > 0.0:
				return ParkourStationEntryResult.reject(&"cooldown")
			if not support.is_actor_within_approach_bounds(offer.contact.actor_position):
				return ParkourStationEntryResult.reject(&"out_of_range")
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
	pole_cooldown = maxf(0.0, pole_cooldown - delta)
	beam_cooldown = maxf(0.0, beam_cooldown - delta)
	line_cooldown = maxf(0.0, line_cooldown - delta)
	swing_cooldown = maxf(0.0, swing_cooldown - delta)
	climb_cooldown = maxf(0.0, climb_cooldown - delta)
	_climb_probe_timer = maxf(0.0, _climb_probe_timer - delta)
	var was_in_exclusive_mode := get_movement_mode() != MOVEMENT_MODE_LOCOMOTION
	var jump_pressed_now := character.was_jump_pressed_last_tick()
	_update_active_station(delta)
	_update_swing_backflip(delta)
	if was_in_exclusive_mode or get_movement_mode() != MOVEMENT_MODE_LOCOMOTION:
		return
	if jump_pressed_now and character.was_grounded_before_last_move():
		_trampoline_cancelled_midway = false
		_trampoline_unpowered_bounced = false
	if not character.is_on_floor():
		if is_perch_hold_pressed() and pole_cooldown <= 0.0:
			_try_attract_midair_perch()
			if has_active_station():
				return
		if climb_cooldown <= 0.0 and _try_mount_climb_tower(false, jump_pressed_now):
			return
		return
	if _try_land_top_station():
		return
	if climb_cooldown <= 0.0 and _try_mount_climb_tower(true, jump_pressed_now):
		return
	if is_perch_hold_pressed() and beam_cooldown <= 0.0 and _try_mount_balance_rope_from_approach():
		return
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
	elif _active_mode == int(ParkourStationOffer.Mode.BALANCE_BEAM):
		_update_balance_station(delta, false)
	elif _active_mode == int(ParkourStationOffer.Mode.BALANCE_ROPE):
		_update_balance_station(delta, true)
	elif _active_mode == int(ParkourStationOffer.Mode.ZIP_LINE):
		_update_zip_line(delta)
	elif _active_mode == int(ParkourStationOffer.Mode.SLOTH_LINE):
		_update_sloth_line(delta)
	elif _active_mode == int(ParkourStationOffer.Mode.ROPE_SWING):
		_update_rope_swing(delta)
	elif _active_mode == int(ParkourStationOffer.Mode.CLIMB_TOWER):
		_update_climb_tower(delta)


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
		ParkourStationOffer.Mode.BALANCE_BEAM, ParkourStationOffer.Mode.BALANCE_ROPE:
			return _commit_balance_offer(offer, offer.support as ParkourStationBalanceSupport)
		ParkourStationOffer.Mode.SLOTH_LINE, ParkourStationOffer.Mode.ZIP_LINE:
			return _commit_line_offer(offer, offer.support as ParkourStationLineSupport)
		ParkourStationOffer.Mode.ROPE_SWING:
			return _commit_swing_offer(offer, offer.support as ParkourStationSwingSupport)
		ParkourStationOffer.Mode.CLIMB_TOWER:
			return _commit_climb_offer(offer, offer.support as ParkourClimbCapability)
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


func _reset_balance_runtime_state() -> void:
	balance_progress = 0.0
	_balance_previous_progress = 0.0
	balance_direction = 1.0
	_rope_guide_bend = null
	_rope_guide_bend_identity = -1
	_rope_guide_axis = Vector3.ZERO
	_balance_pose_support_id = 0
	_balance_entry_offset = Vector3.ZERO
	_balance_entry_elapsed = 0.0
	_balance_entry_duration = 0.0
	_balance_entry_carry_speed = 0.0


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
	_line_pose_support_id = 0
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
	_swing_pose_support_id = 0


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


func _balance_entry_progress(
	mode: ParkourStationOffer.Mode,
	support: ParkourStationBalanceSupport,
	position: Vector3
) -> float:
	var length := support.get_balance_length()
	if mode == ParkourStationOffer.Mode.BALANCE_BEAM:
		var margin := minf(0.15, length * 0.25)
		return clampf(support.get_balance_progress(position), margin, length - margin)
	return clampf(support.get_balance_progress(position), 0.08, length - 0.08)


func _commit_balance_offer(
	offer: ParkourStationOffer,
	support: ParkourStationBalanceSupport
) -> bool:
	if offer == null or offer.contact == null or support == null or not is_instance_valid(character):
		return false
	var length := support.get_balance_length()
	if length <= 0.0:
		return false
	var progress := _balance_entry_progress(offer.mode, support, offer.contact.actor_position)
	var target := support.get_balance_feet_at(progress)
	if not target.is_finite() or not _traversal_segment_clear(character.global_position, target, _balance_clearance_excludes(support)):
		return false
	if has_active_station():
		release_active_station(&"interrupted")
	var start_pos := character.global_position
	var entry_planar_vel := Vector3(character.velocity.x, 0.0, character.velocity.z)
	if not character.begin_external_control(true):
		return false
	_active_mode = int(offer.mode)
	_active_support_ref = weakref(support)
	balance_progress = progress
	_balance_previous_progress = progress
	var axis := support.get_balance_axis_at(progress)
	var wish := _balance_wish_direction()
	var wish_along := wish.dot(axis)
	var vel_along := entry_planar_vel.dot(axis)
	if absf(wish_along) > BALANCE_INPUT_THRESHOLD:
		balance_direction = signf(wish_along)
	elif absf(vel_along) > 0.25:
		balance_direction = signf(vel_along)
	else:
		balance_direction = 1.0 if _actor_planar_forward().dot(axis) >= 0.0 else -1.0
	_balance_footing.reset(progress, balance_direction, length)
	_rope_guide_bend = null
	_rope_guide_bend_identity = -1
	_rope_guide_axis = Vector3.ZERO
	_balance_pose_support_id = 0
	_balance_entry_offset = start_pos - target
	_balance_entry_elapsed = 0.0
	_balance_entry_duration = clampf(
		_balance_entry_offset.length() / BALANCE_ENTRY_BLEND_SPEED,
		BALANCE_ENTRY_MIN_DURATION,
		BALANCE_ENTRY_MAX_DURATION
	)
	_balance_entry_carry_speed = clampf(vel_along, -BALANCE_ENTRY_MAX_CARRY_SPEED, BALANCE_ENTRY_MAX_CARRY_SPEED)
	var is_rope := offer.mode == ParkourStationOffer.Mode.BALANCE_ROPE
	var moving_on_entry := absf(wish_along) > BALANCE_INPUT_THRESHOLD or absf(vel_along) > 0.25
	var initial_vel_hint := axis * _balance_entry_carry_speed if moving_on_entry else Vector3.ZERO
	character.step_external_motion(start_pos, initial_vel_hint, axis * balance_direction, 0.0, true)
	_set_balance_presentation(true, _balance_footing.walk_phase() if moving_on_entry else -1.0)
	_update_balance_pose_targets(support, is_rope)
	station_entered.emit(offer.mode, support)
	return true


func _try_mount_balance_rope_from_approach() -> bool:
	if not is_instance_valid(character):
		return false
	var wish := _balance_wish_direction()
	if wish.length_squared() < BALANCE_ROPE_APPROACH_MIN_INTENT_SQ:
		return false
	var impact_velocity := character.last_pre_move_vertical_speed()
	var was_on_floor := character.was_grounded_before_last_move()
	if not was_on_floor and impact_velocity > BALANCE_MAX_UPWARD_SPEED:
		return false
	var registry := _get_station_registry()
	if registry == null:
		return false
	var contact := capture_station_contact(
		ParkourStationContact.Opportunity.ENDPOINT,
		impact_velocity,
		was_on_floor,
		Vector3(wish.x, 0.0, wish.z).normalized()
	)
	var offers: Array[ParkourStationOffer] = []
	for candidate in registry.get_balance_endpoint_capabilities():
		var support := candidate as ParkourStationBalanceSupport
		if not is_instance_valid(support) or not support.enabled or not support.is_available() \
			or support.get_station_mode() != ParkourStationOffer.Mode.BALANCE_ROPE:
			continue
		for offer in support.make_endpoint_offers(contact):
			if offer != null:
				offers.append(offer)
	var winner := choose_station_offer(offers)
	return request_station_entry(winner).accepted if winner != null else false


func _update_balance_station(delta: float, is_rope: bool) -> void:
	var support := get_active_support() as ParkourStationBalanceSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled) \
		or support.get_balance_length() <= 0.0:
		beam_cooldown = BALANCE_COOLDOWN_SECONDS
		release_active_station(&"support_lost")
		return
	if not is_perch_hold_pressed():
		beam_cooldown = 0.0
		release_active_station(&"released")
		return
	if character.was_jump_pressed_last_tick():
		beam_cooldown = BALANCE_COOLDOWN_SECONDS
		var launch_pos := support.get_balance_feet_at(balance_progress)
		var launch_vel := _actor_planar_forward() * BALANCE_JUMP_OFF_SPEED \
			+ Vector3.UP * character.jump_velocity
		character.launch(launch_vel, launch_pos)
		release_active_station(&"jumped")
		return

	var previous_progress := balance_progress
	_balance_previous_progress = previous_progress
	var wish := _balance_wish_direction()
	var axis := support.get_balance_axis_at(balance_progress)
	var along := wish.dot(axis)
	if is_rope:
		var bend := support.get_balance_bend_at(
			balance_progress, support.get_balance_bend_exit_distance()
		)
		var bend_identity := bend.identity if bend != null else -1
		if bend_identity != _rope_guide_bend_identity:
			_rope_guide_bend = bend
			_rope_guide_bend_identity = bend_identity
			if bend != null:
				var entry := bend.start - 0.14 if balance_direction > 0.0 else bend.end + 0.14
				_rope_guide_axis = support.get_balance_axis_at(entry)
		if bend != null:
			var guide := wish.dot(_rope_guide_axis)
			if absf(guide) >= absf(along):
				along = guide
	else:
		along = clampf(along, -1.0, 1.0)

	var speed := 0.0
	if absf(along) > BALANCE_INPUT_THRESHOLD:
		balance_direction = signf(along)
		speed = clampf(along, -1.0, 1.0) * BALANCE_WALK_SPEED
	var face := axis * balance_direction
	var yaw := atan2(-face.x, -face.z)
	var turn_angle := absf(angle_difference(character.global_rotation.y, yaw))
	var facing_dir := face
	if turn_angle > BALANCE_TURN_THRESHOLD:
		facing_dir = face if _balance_footing.prepare_turn(balance_progress) else Vector3.ZERO
		speed = 0.0
	if _balance_footing.is_settling():
		speed = 0.0

	if _balance_entry_elapsed < _balance_entry_duration:
		_balance_entry_elapsed = minf(_balance_entry_elapsed + delta, _balance_entry_duration)
	var entry_t := 1.0
	if _balance_entry_duration > 0.0:
		entry_t = smoothstep(0.0, 1.0, _balance_entry_elapsed / _balance_entry_duration)
	if entry_t < 1.0 and not is_zero_approx(speed) and signf(_balance_entry_carry_speed) == signf(speed) \
		and absf(_balance_entry_carry_speed) > absf(speed):
		speed = lerpf(_balance_entry_carry_speed, speed, entry_t)

	var balance_length := support.get_balance_length()
	var next_progress := clampf(balance_progress + speed * delta, 0.0, balance_length)
	var next_feet := support.get_balance_feet_at(next_progress)
	if not is_zero_approx(speed) and _traversal_segment_clear(character.global_position, next_feet, _balance_clearance_excludes(support)):
		balance_progress = next_progress
	else:
		next_feet = support.get_balance_feet_at(balance_progress)
		if not is_zero_approx(speed):
			speed = 0.0
	_balance_footing.advance(previous_progress, balance_progress, delta)

	var moved := not is_equal_approx(balance_progress, previous_progress)
	var at_end := (moved and (balance_progress <= 0.001 or balance_progress >= balance_length - 0.001)) \
		if is_rope else (not is_zero_approx(speed) and (balance_progress <= 0.05 or balance_progress >= balance_length - 0.05))
	if at_end:
		beam_cooldown = BALANCE_COOLDOWN_SECONDS
		var exit_axis := support.get_balance_axis_at(balance_progress)
		character.end_external_control(exit_axis * speed, next_feet)
		release_active_station(&"completed")
		return

	var blended_feet := next_feet + _balance_entry_offset * (1.0 - entry_t)
	var settle_load := sin(PI * entry_t) * BALANCE_ENTRY_SETTLE_LOAD if entry_t < 1.0 else 0.0
	var vel_hint := (blended_feet - character.global_position) / maxf(delta, 0.001) \
		if (moved or entry_t < 1.0) else Vector3.ZERO
	character.step_external_motion(blended_feet, vel_hint, facing_dir, settle_load, true)
	_set_balance_presentation(true, _balance_footing.walk_phase() if moved else -1.0)
	_update_balance_pose_targets(support, is_rope)


func _balance_wish_direction() -> Vector3:
	if not is_instance_valid(character):
		return Vector3.ZERO
	var wish := character.get_intent_direction()
	if _left_shift_key_down and Input.is_key_pressed(KEY_SHIFT) and character.walk_input_magnitude > 0.01:
		wish = (wish / character.walk_input_magnitude).limit_length(1.0)
	return wish


func _resolve_balance_pose_support_node(support: ParkourStationBalanceSupport) -> Node3D:
	var body := support.resolved_support_body()
	if is_instance_valid(body) and body.is_inside_tree():
		return body
	return support if is_instance_valid(support) and support.is_inside_tree() else null


func _update_balance_pose_targets(support: ParkourStationBalanceSupport, is_rope: bool) -> void:
	var receiver := get_pose_receiver()
	if receiver == null or support == null:
		return
	var support_node := _resolve_balance_pose_support_node(support)
	if support_node == null:
		return
	var support_id := support_node.get_instance_id()
	var support_changed := support_id != _balance_pose_support_id
	var support_inv := support_node.global_transform.affine_inverse()
	var frame := Engine.get_physics_frames()
	var actor_forward := _actor_planar_forward()

	var entry_t := 1.0
	if _balance_entry_duration > 0.0:
		entry_t = smoothstep(0.0, 1.0, _balance_entry_elapsed / _balance_entry_duration)
	var foot_entry_offset := _balance_entry_offset * (1.0 - entry_t)
	for side in 2:
		var slot := ShSupportTarget.SLOT_LEFT_FOOT if side == 0 else ShSupportTarget.SLOT_RIGHT_FOOT
		var foot_local: Vector3 = _balance_footing.foot_at(side, 1.0)
		var surface: Transform3D = support.get_balance_foot_surface(foot_local)
		var normal := surface.basis.y.normalized()
		if normal.length_squared() < 1e-6:
			normal = Vector3.UP
		var contact_fwd := actor_forward.slide(normal)
		contact_fwd = contact_fwd.normalized() if contact_fwd.length_squared() > 1e-6 else actor_forward
		var world_contact := Transform3D(
			ShTwoBoneIK.basis_from_forward_up(contact_fwd, normal),
			surface.origin + foot_entry_offset
		)
		var local_contact := support_inv * world_contact
		var token := int(_held_pose_tokens.get(slot, 0))
		if not support_changed and token > 0 and receiver.slot_token(slot) == token:
			receiver.update_local_transform(slot, token, local_contact)
		else:
			_release_pose_slot(receiver, slot)
			var target := ShSupportTarget.new(
				slot,
				support_node,
				local_contact,
				ShSupportTarget.Intent.LOCKED,
				ShSupportTarget.Source.STATION,
				0,
				-1
			)
			var new_token := receiver.acquire(target, frame)
			if new_token > 0:
				_held_pose_tokens[slot] = new_token

	_update_balance_rope_hand_targets(receiver, support, support_node, support_inv, support_changed, is_rope, frame)
	_balance_pose_support_id = support_id


func _update_balance_rope_hand_targets(
	receiver: ShPoseReceiver,
	support: ParkourStationBalanceSupport,
	support_node: Node3D,
	support_inv: Transform3D,
	support_changed: bool,
	is_rope: bool,
	frame: int
) -> void:
	if not is_rope:
		_release_pose_slot(receiver, ShSupportTarget.SLOT_LEFT_HAND)
		_release_pose_slot(receiver, ShSupportTarget.SLOT_RIGHT_HAND)
		return
	var grip_radius := support.get_balance_grip_radius()
	var bend := support.get_balance_bend_at(
		balance_progress, support.get_balance_grip_reach_distance() + 0.04
	)
	for side in 2:
		var slot := ShSupportTarget.SLOT_LEFT_HAND if side == 0 else ShSupportTarget.SLOT_RIGHT_HAND
		var grip := support.get_balance_grip(side, balance_progress, balance_progress, balance_direction)
		if grip.w <= 0.001:
			_release_pose_slot(receiver, slot)
			continue
		var wrist_world := Vector3(grip.x, grip.y, grip.z)
		var normal := support.get_balance_grip_normal(wrist_world, balance_progress).normalized()
		if normal.length_squared() < 1e-6:
			normal = Vector3.RIGHT
		var palm_world := (bend.center + normal * grip_radius) \
			if (bend != null and grip_radius > 0.0) else (wrist_world - normal * 0.032)
		var fingers := Vector3.DOWN.rotated(normal, 0.30 if side == 0 else -0.30)
		var world_basis := ShTwoBoneIK.basis_from_forward_up(fingers, normal)
		var local_contact := support_inv * Transform3D(world_basis, palm_world)
		var intent := ShSupportTarget.Intent.LOCKED \
			if grip.w >= BALANCE_ROPE_GRIP_LOCK_WEIGHT else ShSupportTarget.Intent.SOFT_BRACE
		var target := ShSupportTarget.new(
			slot,
			support_node,
			local_contact,
			intent,
			ShSupportTarget.Source.STATION,
			0,
			-1,
			Vector3.ZERO,
			grip.w
		)
		var token := int(_held_pose_tokens.get(slot, 0))
		if not support_changed and token > 0 and receiver.slot_token(slot) == token:
			receiver.update_target(slot, token, target)
		else:
			_release_pose_slot(receiver, slot)
			var new_token := receiver.acquire(target, frame)
			if new_token > 0:
				_held_pose_tokens[slot] = new_token


func _release_pose_slot(receiver: ShPoseReceiver, slot: StringName) -> void:
	var token := int(_held_pose_tokens.get(slot, 0))
	if token > 0 and receiver != null:
		receiver.release(slot, token)
	_held_pose_tokens.erase(slot)


func _set_balance_presentation(active: bool, walk_phase: float = -1.0) -> void:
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


func _set_climb_presentation(active: bool, move_input: Vector2 = Vector2.ZERO, reaching: bool = false) -> void:
	var presenter: Node = null
	if not pose_receiver_owner_path.is_empty():
		presenter = get_node_or_null(pose_receiver_owner_path)
	elif is_instance_valid(character):
		presenter = character.get_node_or_null("AnimationPresenter")
	if is_instance_valid(presenter) and presenter.has_method("set_climb_presentation"):
		presenter.call("set_climb_presentation", active, move_input, reaching)


func _commit_line_offer(
	offer: ParkourStationOffer,
	support: ParkourStationLineSupport
) -> bool:
	if offer == null or offer.contact == null or support == null or not is_instance_valid(character):
		return false
	var plan := support.make_line_entry_plan(offer.contact)
	if not plan.valid \
		or character.global_position.distance_to(plan.target_feet) > LINE_MAX_ENTRY_DISTANCE \
		or not _traversal_segment_clear(character.global_position, plan.target_feet, [], LINE_HANG_CAPSULE_HEIGHT):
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
	_line_pose_support_id = 0
	_line_zip_min = plan.speed_limits.x
	_line_zip_max = plan.speed_limits.y
	zip_speed = clampf(entry_planar_speed, _line_zip_min, _line_zip_max)
	zip_swing_amount = 0.0

	var line_xz := _perch_planar_dir(plan.direction)
	if line_xz.is_zero_approx():
		line_xz = _actor_planar_forward()
	_line_facing_sign = 1.0 if (_line_is_zip or _actor_planar_forward().dot(line_xz) >= 0.0) else -1.0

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
	var line_xz := _perch_planar_dir(line_dir)
	if line_xz.is_zero_approx():
		line_xz = _actor_planar_forward()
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
	if not _traversal_segment_clear(character.global_position, next_feet, [], LINE_HANG_CAPSULE_HEIGHT):
		line_cooldown = LINE_COOLDOWN_DROP
		release_active_station(&"blocked")
		return

	support.set_rider_progress(line_progress)
	zip_swing_amount = _compute_zip_swing_amount(line_progress)
	character.step_external_motion(next_feet, line_xz * zip_speed, line_xz, 0.0, false)
	_set_hang_presentation(&"zip_glide", zip_swing_amount)
	_update_line_pose_targets(support, true)


func _finish_zip_line(support: ParkourStationLineSupport, jumped_off: bool) -> void:
	var dir := _actor_planar_forward()
	if is_instance_valid(support):
		var line_xz := _perch_planar_dir(support.get_line_direction())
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
	var line_xz := _perch_planar_dir(line_dir)
	if line_xz.is_zero_approx():
		line_xz = _actor_planar_forward()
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
	if not _traversal_segment_clear(character.global_position, next_feet, [], LINE_HANG_CAPSULE_HEIGHT):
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
	var fwd := _actor_planar_forward()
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

	var support_id := support_node.get_instance_id()
	var support_changed := support_id != _line_pose_support_id
	var support_inv := support_node.global_transform.affine_inverse()
	var frame := Engine.get_physics_frames()
	var line_xz := _perch_planar_dir(support.get_line_direction())
	if line_xz.is_zero_approx():
		line_xz = _actor_planar_forward()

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
		var target := ShSupportTarget.new(
			slot,
			support_node,
			local_contact,
			ShSupportTarget.Intent.LOCKED,
			ShSupportTarget.Source.STATION,
			0,
			-1,
			pole_local,
			1.0
		)
		var token := int(_held_pose_tokens.get(slot, 0))
		if not support_changed and token > 0 and receiver.slot_token(slot) == token:
			receiver.update_target(slot, token, target)
		else:
			_release_pose_slot(receiver, slot)
			var new_token := receiver.acquire(target, frame)
			if new_token > 0:
				_held_pose_tokens[slot] = new_token

	_line_pose_support_id = support_id


func _commit_swing_offer(
	offer: ParkourStationOffer,
	support: ParkourStationSwingSupport
) -> bool:
	if offer == null or offer.contact == null or support == null or not is_instance_valid(character):
		return false
	var plan := support.make_swing_entry_plan(offer.contact, SWING_MAX_ENTRY_DISTANCE)
	if not plan.valid or not _traversal_segment_clear(character.global_position, plan.target_feet, [], SWING_HANG_CAPSULE_HEIGHT):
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
	_swing_pose_support_id = 0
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
	if not _traversal_segment_clear(character.global_position, target_feet, [], SWING_HANG_CAPSULE_HEIGHT):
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

	var support_id := support_node.get_instance_id()
	if support_id == _swing_pose_support_id and not _held_pose_tokens.is_empty():
		var left_ok := int(_held_pose_tokens.get(ShSupportTarget.SLOT_LEFT_HAND, 0)) > 0 \
			and receiver.slot_token(ShSupportTarget.SLOT_LEFT_HAND) == int(_held_pose_tokens.get(ShSupportTarget.SLOT_LEFT_HAND, 0))
		var right_ok := int(_held_pose_tokens.get(ShSupportTarget.SLOT_RIGHT_HAND, 0)) > 0 \
			and receiver.slot_token(ShSupportTarget.SLOT_RIGHT_HAND) == int(_held_pose_tokens.get(ShSupportTarget.SLOT_RIGHT_HAND, 0))
		if left_ok and right_ok:
			return

	var frame := Engine.get_physics_frames()
	for side in 2:
		var slot := ShSupportTarget.SLOT_LEFT_HAND if side == 0 else ShSupportTarget.SLOT_RIGHT_HAND
		var side_sign := -1.0 if side == 0 else 1.0
		var local_pos := support.get_swing_hand_grip_local(side)
		var local_contact := Transform3D(Basis.IDENTITY, local_pos)
		var pole_local := Vector3(side_sign * 0.35, -0.65, 0.35).normalized()
		var target := ShSupportTarget.new(
			slot,
			support_node,
			local_contact,
			ShSupportTarget.Intent.LOCKED,
			ShSupportTarget.Source.STATION,
			0,
			-1,
			pole_local,
			1.0
		)
		_release_pose_slot(receiver, slot)
		var new_token := receiver.acquire(target, frame)
		if new_token > 0:
			_held_pose_tokens[slot] = new_token

	_swing_pose_support_id = support_id


func _balance_clearance_excludes(support: ParkourStationBalanceSupport) -> Array[RID]:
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


func _traversal_segment_clear(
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
					var beam_cap := capability as ParkourBalanceBeamCapability
					if beam_cap == null:
						continue
					var step_progress := beam_cap.get_balance_progress(station_contact.actor_position)
					var beam_top_y := beam_cap.get_balance_feet_at(step_progress).y
					var step_rise := beam_top_y - station_contact.actor_position.y
					if step_rise < -beam_cap.landing_height_tolerance \
						or step_rise > beam_cap.beam_radius + beam_cap.landing_height_tolerance:
						continue
					var step_contact := capture_station_contact(
						ParkourStationContact.Opportunity.LANDING,
						impact_velocity,
						was_on_floor,
						approach_dir,
						collision.get_position(contact_index),
						Vector3.UP
					)
					step_contact.actor_position.y = beam_top_y
					step_contact.support_body = body
					step_contact.support_shape_index = station_contact.support_shape_index
					var step_offer := beam_cap.make_landing_offer(step_contact)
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
	trampoline_cooldown = 0.0
	pole_cooldown = 0.0
	beam_cooldown = 0.0
	line_cooldown = 0.0
	swing_cooldown = 0.0
	climb_cooldown = 0.0
	_climb_probe_timer = 0.0
	last_swing_release_kind = &""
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
	_reset_balance_runtime_state()
	_reset_line_runtime_state()
	_reset_swing_runtime_state()
	_reset_climb_runtime_state()
	_set_balance_presentation(false)
	_set_hang_presentation(&"")
	_set_swing_presentation(&"")
	_set_climb_presentation(false)
	_clear_swing_backflip()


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


func get_wall_climb_motion() -> WallClimbMotionScript:
	return _wall_climb


func _ensure_wall_climb_setup() -> bool:
	if _wall_climb_configured:
		return true
	if not is_instance_valid(character):
		return false
	var collider := character.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collider == null:
		return false
	_wall_climb.setup(
		character,
		collider,
		CLIMB_DEFAULT_LIMB_OFFSETS.duplicate(),
		CLIMB_DEFAULT_LIMB_LENGTHS.duplicate(),
		CLIMB_TOWER_BODY_INSET
	)
	_wall_climb_configured = true
	return true


func _reset_climb_runtime_state() -> void:
	_wall_climb.reset()
	_climb_mantling = false
	_climb_mantle_elapsed = 0.0
	_climb_mantle_start = Vector3.ZERO
	_climb_mantle_end = Vector3.ZERO
	_climb_mantle_facing = Vector3.FORWARD
	_climb_release_velocity = Vector3.ZERO
	_climb_release_position = Vector3.INF
	_climb_pose_support_id = 0
	_climb_entry_blend_elapsed = 0.0
	_climb_entry_start_pos = Vector3.ZERO
	_climb_logical_pos = Vector3.ZERO
	_climb_display_pos = Vector3.ZERO
	_climb_has_logical_pos = false


func _try_mount_climb_tower(grounded: bool, manual_jump: bool) -> bool:
	if not is_instance_valid(character) or _climb_probe_timer > 0.0:
		return false
	var registry := _get_station_registry()
	if registry == null:
		return false
	var climb_caps := registry.get_climb_tower_capabilities()
	if climb_caps.is_empty():
		return false

	var intent := character.get_intent_direction()
	var approach := Vector3(intent.x, 0.0, intent.z)
	if approach.length_squared() < 0.04:
		if grounded and not manual_jump:
			return false
		approach = _actor_planar_forward()
	else:
		approach = approach.normalized()

	var actor_pos := character.global_position
	var best_cap: ParkourClimbCapability = null
	var best_dist := INF
	for node in climb_caps:
		var cap := node as ParkourClimbCapability
		if cap == null or not cap.is_actor_within_approach_bounds(actor_pos):
			continue
		var climb_root := cap.get_climb_root()
		if climb_root == null:
			continue
		var to_tower := climb_root.global_position - actor_pos
		to_tower.y = 0.0
		if to_tower.length_squared() > 0.01 and approach.dot(to_tower.normalized()) < 0.25:
			continue
		var dist := to_tower.length()
		if dist < best_dist:
			best_dist = dist
			best_cap = cap
	if best_cap == null:
		return false

	_climb_probe_timer = CLIMB_TOWER_PROBE_INTERVAL
	var opportunity := ParkourStationContact.Opportunity.APPROACH if grounded \
		else ParkourStationContact.Opportunity.AIRBORNE_GRAB
	var contact := capture_station_contact(
		opportunity,
		character.velocity.y,
		grounded,
		approach
	)
	var offer := best_cap.try_create_offer(contact)
	if offer == null:
		return false
	var decision := request_station_entry(offer)
	return decision.accepted


func _commit_climb_offer(
	offer: ParkourStationOffer,
	support: ParkourClimbCapability
) -> bool:
	if offer == null or offer.contact == null or support == null or not support.is_climb_ready():
		return false
	if not is_instance_valid(character) or not _ensure_wall_climb_setup():
		return false
	var approach := offer.contact.approach_direction
	approach.y = 0.0
	if approach.length_squared() < 0.01:
		approach = _actor_planar_forward()
	else:
		approach = approach.normalized()
	var grounded := offer.contact.was_on_floor
	var manual := character.was_jump_pressed_last_tick()
	var saved_pos := character.global_position
	if not _wall_climb.try_attach(approach, manual, grounded, INF, false):
		return false
	var attach_pos := character.global_position
	character.global_position = saved_pos
	if not character.begin_external_control(true, saved_pos):
		_wall_climb.reset()
		return false
	var wall_normal: Vector3 = _wall_climb.frame.z
	character.step_external_motion(saved_pos, Vector3.ZERO, -wall_normal, 0.0, true)
	_active_mode = int(ParkourStationOffer.Mode.CLIMB_TOWER)
	_active_support_ref = weakref(support)
	_climb_mantling = false
	_climb_mantle_elapsed = 0.0
	_climb_release_velocity = Vector3.ZERO
	_climb_release_position = Vector3.INF
	_climb_pose_support_id = 0
	_climb_entry_blend_elapsed = 0.0
	_climb_entry_start_pos = saved_pos
	_climb_logical_pos = attach_pos
	_climb_display_pos = saved_pos
	_climb_has_logical_pos = true
	_set_climb_presentation(true, Vector2.ZERO, false)
	_update_climb_pose_targets(support.get_climb_root())
	station_entered.emit(ParkourStationOffer.Mode.CLIMB_TOWER, support)
	return true


func _climb_move_input_from_intent() -> Vector2:
	if not is_instance_valid(character):
		return Vector2.ZERO
	var intent := character.get_intent_direction()
	var planar := Vector3(intent.x, 0.0, intent.z)
	if planar.length_squared() < 0.0004:
		return Vector2.ZERO
	var right := _wall_climb.frame.x
	var outward := _wall_climb.frame.z
	var move := Vector2(planar.dot(right), planar.dot(outward))
	if move.length() > 1.0:
		move = move.normalized()
	return move


func _try_begin_climb_summit_mantle() -> bool:
	var lip := _wall_climb.find_mantle_edge(true)
	if lip.is_empty():
		return false
	var landing: Vector3 = lip.get("landing", Vector3.INF)
	if landing == Vector3.INF or not landing.is_finite():
		return false
	_climb_mantling = true
	_climb_mantle_elapsed = 0.0
	_climb_mantle_start = character.global_position
	_climb_mantle_end = landing
	var wall_normal: Vector3 = _wall_climb.frame.z
	_climb_mantle_facing = -wall_normal if wall_normal.length_squared() > 0.01 else _actor_planar_forward()
	_release_tracked_pose_tokens()
	_wall_climb.reset()
	return true


func _update_climb_tower(delta: float) -> void:
	var support := get_active_support() as ParkourClimbCapability
	if support == null or not support.is_climb_ready():
		release_active_station(&"support_lost")
		return
	if not character.is_external_control_active():
		release_active_station(&"external_control_lost")
		return

	if _climb_mantling:
		_climb_mantle_elapsed += delta
		var t := clampf(_climb_mantle_elapsed / CLIMB_TOWER_MANTLE_DURATION, 0.0, 1.0)
		var smooth := smoothstep(0.0, 1.0, t)
		var arc := Vector3.UP * (sin(t * PI) * 0.22)
		var pos := _climb_mantle_start.lerp(_climb_mantle_end, smooth) + arc
		character.step_external_motion(pos, Vector3.ZERO, _climb_mantle_facing, 0.0, true)
		_set_climb_presentation(true, Vector2(0.0, -1.0), true)
		if t >= 1.0:
			climb_cooldown = CLIMB_TOWER_COOLDOWN_SECONDS
			_climb_release_velocity = Vector3.ZERO
			_climb_release_position = _climb_mantle_end
			release_active_station(&"topped_out")
		return

	if _climb_has_logical_pos:
		character.global_position = _climb_logical_pos

	var move := _climb_move_input_from_intent()
	var jump_pressed := character.was_jump_pressed_last_tick()
	var slide_pressed := character.was_slide_pressed_last_tick()

	if slide_pressed:
		climb_cooldown = CLIMB_TOWER_COOLDOWN_SECONDS
		_climb_release_velocity = _wall_climb.frame.z * 1.10 + Vector3.DOWN * 0.50
		_climb_release_position = Vector3.INF
		release_active_station(&"dropped")
		return

	# Vertical movement requires explicit Space (Jump) with W (up) or S (down).
	# Side-to-side A/D shuffles cleanly to the real ledge edge at full strength
	# (even with an angled camera) and stops at the edge until Space is pressed.
	var lateral_input := signf(move.x) if absf(move.x) >= 0.20 else 0.0
	var tick_move := Vector2(lateral_input, 0.0)
	var up_pressed := jump_pressed and move.y < -0.25
	var down_pressed := jump_pressed and move.y > 0.25

	if _wall_climb.is_lateral_gap_flight():
		if jump_pressed or _wall_climb.is_lateral_gap_catch_ready():
			var launch_sign := _wall_climb.get_lateral_gap_launch_sign()
			var catch_x := lateral_input if absf(lateral_input) > 0.1 else launch_sign
			_wall_climb.request_lateral_gap_two_hand_catch(Vector2(catch_x, 0.0))
	elif up_pressed:
		if not _wall_climb.try_jump(Vector2(0.0, -1.0)):
			if _try_begin_climb_summit_mantle():
				return
			# Allow short 0.33 m upward ledge steps on W + Space.
			tick_move = Vector2(0.0, -1.0)
	elif down_pressed:
		if not _wall_climb.try_jump(Vector2(0.0, 1.0)):
			# Allow short downward ledge steps on S + Space.
			tick_move = Vector2(0.0, 1.0)
	elif jump_pressed:
		if _wall_climb.has_pending_lateral_gap():
			_wall_climb.try_start_pending_lateral_gap()
		elif absf(lateral_input) > 0.25:
			_wall_climb.try_jump(Vector2(lateral_input, 0.0))

	var result := _wall_climb.tick(tick_move, delta, not jump_pressed)
	if result == WallClimbMotionScript.Result.FALL:
		climb_cooldown = CLIMB_TOWER_COOLDOWN_SECONDS
		_climb_release_velocity = _wall_climb.outward_velocity
		_climb_release_position = Vector3.INF
		release_active_station(&"dropped")
		return

	if result == WallClimbMotionScript.Result.CAUGHT and up_pressed:
		if _try_begin_climb_summit_mantle():
			return

	_climb_logical_pos = character.global_position
	var display_pos := _climb_logical_pos
	if _climb_entry_blend_elapsed < CLIMB_TOWER_CATCH_BLEND_DURATION:
		_climb_entry_blend_elapsed = minf(_climb_entry_blend_elapsed + delta, CLIMB_TOWER_CATCH_BLEND_DURATION)
		var blend_t := smoothstep(0.0, 1.0, _climb_entry_blend_elapsed / CLIMB_TOWER_CATCH_BLEND_DURATION)
		display_pos = _climb_entry_start_pos.lerp(_climb_logical_pos, blend_t)
	else:
		var smooth_w := 1.0 - exp(-CLIMB_DISPLAY_SMOOTH_RATE * delta)
		display_pos = _climb_display_pos.lerp(_climb_logical_pos, smooth_w)
	_climb_display_pos = display_pos
	character.global_position = display_pos

	var normal := _wall_climb.get_presentation_normal()
	var facing := -normal if normal.length_squared() > 0.01 else _actor_planar_forward()
	character.step_external_motion(display_pos, _wall_climb.outward_velocity, facing, 0.0, true)
	var reaching := _wall_climb.phase == WallClimbMotionScript.Phase.REACH \
		or _wall_climb.phase == WallClimbMotionScript.Phase.JUMP \
		or _wall_climb.phase == WallClimbMotionScript.Phase.CORNER
	_set_climb_presentation(true, tick_move, reaching)
	_update_climb_pose_targets(support.get_climb_root())


func _find_lower_foot_ledge(
	climb_root: Node3D,
	foot_world: Vector3,
	wall_normal: Vector3,
	hand_y: float
) -> Vector3:
	if not is_instance_valid(character) or not character.is_inside_tree():
		return Vector3.INF
	var world := character.get_world_3d()
	if world == null:
		return Vector3.INF
	var space := world.direct_space_state
	if space == null:
		return Vector3.INF
	# Skip the overly-close ledge and raycast straight down along the ledge face
	# to find the next comfortable lower foothold (0.52..1.05 m below hands).
	var probe_xz := foot_world - wall_normal * 0.025
	var top_y := minf(foot_world.y - 0.14, hand_y - CLIMB_MIN_HAND_FOOT_GAP)
	var bottom_y := maxf(0.05, hand_y - CLIMB_SKIP_FOOT_SEARCH_DEPTH)
	if top_y <= bottom_y:
		return Vector3.INF
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(probe_xz.x, top_y, probe_xz.z),
		Vector3(probe_xz.x, bottom_y, probe_xz.z),
		1,
		[character.get_rid()]
	)
	query.collide_with_areas = false
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return Vector3.INF
	var hit_normal: Vector3 = hit.get("normal", Vector3.ZERO)
	if hit_normal.dot(Vector3.UP) < 0.75:
		return Vector3.INF
	var hit_pos: Vector3 = hit.get("position", Vector3.INF)
	if hit_pos == Vector3.INF or not hit_pos.is_finite():
		return Vector3.INF
	var collider := hit.get("collider") as Node
	if collider == null or (collider != climb_root and not climb_root.is_ancestor_of(collider)):
		return Vector3.INF
	return hit_pos


func _update_climb_pose_targets(climb_root: Node3D) -> void:
	var receiver := get_pose_receiver()
	if receiver == null or not is_instance_valid(climb_root) or not climb_root.is_inside_tree():
		return
	var support_id := climb_root.get_instance_id()
	var support_changed := support_id != _climb_pose_support_id
	var support_inv := climb_root.global_transform.affine_inverse()
	var frame := Engine.get_physics_frames()
	var wall_normal := _wall_climb.get_presentation_normal()
	var facing := -wall_normal if wall_normal.length_squared() > 0.01 else _actor_planar_forward()
	var wall_right := _wall_climb.frame.x
	var slots: Array[StringName] = [
		ShSupportTarget.SLOT_LEFT_HAND,
		ShSupportTarget.SLOT_RIGHT_HAND,
		ShSupportTarget.SLOT_LEFT_FOOT,
		ShSupportTarget.SLOT_RIGHT_FOOT,
	]
	var hand_y_sum := 0.0
	var hand_count := 0
	for h in 2:
		var hc: Dictionary = _wall_climb.contacts[h] if h < _wall_climb.contacts.size() else {}
		if not hc.is_empty() and hc.has("point"):
			var hp: Vector3 = hc["point"]
			if hp.is_finite():
				hand_y_sum += hp.y
				hand_count += 1
	var avg_hand_y := hand_y_sum / float(hand_count) if hand_count > 0 else (character.global_position.y + 0.78)
	var hand_forward := (facing * 0.90 - Vector3.UP * 0.44).normalized()
	var hand_up := (Vector3.UP * 0.90 + wall_normal * 0.44).normalized()
	var hand_basis := ShTwoBoneIK.basis_from_forward_up(hand_forward, hand_up)
	var foot_basis := ShTwoBoneIK.basis_from_forward_up(facing, Vector3.UP)

	for limb in 4:
		var slot := slots[limb]
		var contact: Dictionary = _wall_climb.contacts[limb] if limb < _wall_climb.contacts.size() else {}
		if contact.is_empty() or not contact.has("point"):
			_release_pose_slot(receiver, slot)
			continue
		var point_world: Vector3 = contact["point"]
		if not point_world.is_finite():
			_release_pose_slot(receiver, slot)
			continue
		var side_sign := -1.0 if limb % 2 == 0 else 1.0
		var pole_world: Vector3
		var world_basis: Basis
		if limb < 2:
			# Seat palm cleanly onto the front-top lip so fingers drape over the ledge.
			point_world = point_world + wall_normal * 0.016 + Vector3.UP * 0.008
			world_basis = hand_basis
			pole_world = (Vector3.DOWN * 0.62 + wall_normal * 0.48 + wall_right * (side_sign * 0.62)).normalized()
		else:
			# If the lower ledge is too close to the hands, skip it for the next
			# comfortable lower ledge so Chibi stays upright / semi-crunched.
			if avg_hand_y - point_world.y < CLIMB_MIN_HAND_FOOT_GAP:
				var lower_ledge := _find_lower_foot_ledge(climb_root, point_world, wall_normal, avg_hand_y)
				if lower_ledge != Vector3.INF:
					point_world = lower_ledge
				else:
					point_world.y = maxf(character.global_position.y + 0.06, avg_hand_y - CLIMB_FALLBACK_HAND_FOOT_GAP)
			point_world = point_world + wall_normal * 0.015
			world_basis = foot_basis
			pole_world = (wall_normal * 0.82 + wall_right * (side_sign * 0.35) + Vector3.UP * 0.22).normalized()
		var local_contact := support_inv * Transform3D(world_basis, point_world)
		var pole_local := (support_inv.basis * pole_world).normalized()
		var target := ShSupportTarget.new(
			slot,
			climb_root,
			local_contact,
			ShSupportTarget.Intent.LOCKED,
			ShSupportTarget.Source.STATION,
			0,
			-1,
			pole_local,
			1.0
		)
		var token := int(_held_pose_tokens.get(slot, 0))
		if not support_changed and token > 0 and receiver.slot_token(slot) == token:
			receiver.update_target(slot, token, target)
		else:
			_release_pose_slot(receiver, slot)
			var new_token := receiver.acquire(target, frame)
			if new_token > 0:
				_held_pose_tokens[slot] = new_token
	_climb_pose_support_id = support_id
