class_name ShTraversalController
extends Node

## Generic adaptive traversal controller (Kong vault, 1-hand speed vault,
## two-hand pull-up mantle, ledge catch/hang/climb-up, and wall run / wall kick)
## for a ShCharacter3D. Uses ShFsmMachine for discrete state transitions, drives
## motion solely through ShCharacter3D external control, yields to higher-priority
## station interactors, and optionally submits Source.TRAVERSAL hand targets to
## ShPoseReceiver.

signal traversal_started(kind: ShTraversalOffer.Kind, offer: ShTraversalOffer)
signal traversal_finished(kind: ShTraversalOffer.Kind, reason: StringName)
signal traversal_rejected(reason: StringName)

const IDLE_KEY: StringName = &"idle"
const VAULTING_KEY: StringName = &"vaulting"
const MANTLING_KEY: StringName = &"mantling"
const LEDGE_HANGING_KEY: StringName = &"ledge_hanging"
const WALL_RUNNING_KEY: StringName = &"wall_running"

const KIND_KEY_VAULT_KONG: StringName = &"vault_kong"
const KIND_KEY_VAULT_SPEED: StringName = &"vault_speed"
const KIND_KEY_MANTLE: StringName = &"mantle"
const KIND_KEY_LEDGE_HANG: StringName = &"ledge_hang"
const KIND_KEY_WALL_RUN: StringName = &"wall_run"

const _EVENT_START_VAULT := &"start_vault"
const _EVENT_START_MANTLE := &"start_mantle"
const _EVENT_START_LEDGE_HANG := &"start_ledge_hang"
const _EVENT_START_WALL_RUN := &"start_wall_run"
const _EVENT_CLIMB_UP := &"climb_up"
const _EVENT_COMPLETE := &"complete"
const _EVENT_CANCEL := &"cancel"

const _VAULT_COMPACT_CAPSULE_HEIGHT := 0.72
const _VAULT_KONG_APEX_T := 0.44
const _VAULT_SPEED_APEX_T := 0.46
const _MANTLE_APEX_T := 0.54
const _VAULT_KONG_HAND_RELEASE_T := 0.66
const _VAULT_SPEED_HAND_RELEASE_T := 0.68
const _MANTLE_HAND_RELEASE_T := 0.80
const _LEDGE_HANG_SETTLE_SECONDS := 0.12
const _LEDGE_HANG_ENTRY_BLEND_SECONDS := 0.08
const _LEDGE_DROP_COOLDOWN := 0.35
const _MIN_INTENT_LENGTH_SQ := 0.04
const _WallRunProbe := preload("sh_wall_run_probe.gd")

static var _state_idle := ShFsmStateId.new(IDLE_KEY)
static var _state_vaulting := ShFsmStateId.new(VAULTING_KEY)
static var _state_mantling := ShFsmStateId.new(MANTLING_KEY)
static var _state_ledge_hanging := ShFsmStateId.new(LEDGE_HANGING_KEY)
static var _state_wall_running := ShFsmStateId.new(WALL_RUNNING_KEY)
static var _event_start_vault := ShFsmEventId.new(_EVENT_START_VAULT)
static var _event_start_mantle := ShFsmEventId.new(_EVENT_START_MANTLE)
static var _event_start_ledge_hang := ShFsmEventId.new(_EVENT_START_LEDGE_HANG)
static var _event_start_wall_run := ShFsmEventId.new(_EVENT_START_WALL_RUN)
static var _event_climb_up := ShFsmEventId.new(_EVENT_CLIMB_UP)
static var _event_complete := ShFsmEventId.new(_EVENT_COMPLETE)
static var _event_cancel := ShFsmEventId.new(_EVENT_CANCEL)
static var _shared_definition: ShFsmDefinition

@export var character_path: NodePath
@export var pose_receiver_owner_path: NodePath
@export var external_priority_owner_path: NodePath
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			cancel_traversal(&"disabled")

@export_group("Vault, Mantle and Ledge Hang")
@export var auto_trigger_on_jump: bool = true
@export_range(0.20, 1.0, 0.01, "suffix:s") var kong_vault_duration: float = 0.44
@export_range(0.20, 1.0, 0.01, "suffix:s") var speed_vault_duration: float = 0.40
@export_range(0.25, 1.2, 0.01, "suffix:s") var mantle_duration: float = 0.48
@export_range(0.0, 8.0, 0.1, "suffix:m/s") var vault_exit_speed: float = 4.6
@export_range(0.0, 4.0, 0.1, "suffix:m/s") var mantle_exit_speed: float = 0.0
@export_range(0.05, 1.0, 0.01, "suffix:s") var cooldown_seconds: float = 0.22
@export_range(0.0, 0.4, 0.01, "suffix:m") var vault_apex_lift: float = 0.16
@export_range(0.0, 0.3, 0.01, "suffix:m") var mantle_lip_clearance: float = 0.06
@export_range(0.3, 3.0, 0.05, "suffix:m/s") var ledge_shimmy_speed: float = 1.35
## Feet below the lip while hanging, and the character's distance out from the
## lip face. Tune per rig so the arms reach the grip nearly straight overhead.
@export_range(0.4, 2.0, 0.01, "suffix:m") var ledge_hang_feet_drop: float = 1.18
@export_range(0.05, 0.5, 0.01, "suffix:m") var ledge_hang_wall_distance: float = 0.21
## Hand-over-hand shimmy: hands stay planted on the lip while the body moves
## beneath them. A hand that lags `ledge_hand_step_trigger` behind its place
## lifts and re-grips `ledge_hand_stride` ahead over `ledge_hand_step_seconds`.
## The body waits while either planted hand lags more than `ledge_hand_max_lag`.
@export_range(0.08, 0.6, 0.01, "suffix:s") var ledge_hand_step_seconds: float = 0.2
@export_range(0.0, 0.2, 0.005, "suffix:m") var ledge_hand_stride: float = 0.06
@export_range(0.02, 0.2, 0.005, "suffix:m") var ledge_hand_step_trigger: float = 0.05
@export_range(0.05, 0.3, 0.005, "suffix:m") var ledge_hand_max_lag: float = 0.12
@export_range(0.0, 0.15, 0.005, "suffix:m") var ledge_hand_step_lift: float = 0.045
## On a ledge catch the lower hand (or, at equal height, the nearer one) grips
## first and the other follows after this delay. Zero catches with both at once.
@export_range(0.0, 0.3, 0.01, "suffix:s") var ledge_hand_catch_stagger_seconds: float = 0.08
## Hands whose grips differ by less than this in height and in distance from
## the character catch together.
@export_range(0.0, 0.2, 0.005, "suffix:m") var ledge_hand_stagger_min_offset: float = 0.02
@export var collision_mask: int = 0
## Release hand targets at these fractions of the motion. Ledge hangs retain
## their targets until they climb or cancel.
@export_range(0.05, 1.0, 0.01) var kong_hand_release_progress: float = _VAULT_KONG_HAND_RELEASE_T
@export_range(0.05, 1.0, 0.01) var speed_hand_release_progress: float = _VAULT_SPEED_HAND_RELEASE_T
@export_range(0.05, 1.0, 0.01) var mantle_hand_release_progress: float = _MANTLE_HAND_RELEASE_T
## Delay the initial plant on a direct mantle. Climbing from a hang keeps its
## existing grip. The default acquires hands immediately.
@export_range(0.0, 0.95, 0.01) var mantle_hand_plant_progress: float = 0.0

@export_group("Wall Run and Wall Kick")
@export var wall_run_enabled: bool = true
@export_range(2.0, 9.0, 0.1, "suffix:m/s") var wall_run_speed: float = 4.9
@export_range(0.4, 4.0, 0.05, "suffix:s") var wall_run_max_duration: float = 2.0
@export_range(-2.0, 3.0, 0.05, "suffix:m/s") var wall_run_start_vertical_speed: float = 1.05
@export_range(-4.0, 1.0, 0.05, "suffix:m/s") var wall_run_end_vertical_speed: float = -1.15
@export_range(2.0, 9.0, 0.1, "suffix:m/s") var wall_kick_up_speed: float = 5.6
@export_range(1.5, 8.0, 0.1, "suffix:m/s") var wall_kick_away_speed: float = 4.6
@export_range(1.5, 8.0, 0.1, "suffix:m/s") var wall_kick_forward_speed: float = 4.4
@export_range(0.05, 0.6, 0.01, "suffix:s") var wall_run_cooldown_seconds: float = 0.14
@export_range(0.0, 0.3, 0.01, "suffix:s") var wall_run_min_kick_time: float = 0.08

var character: ShCharacter3D
var probe: ShVaultMantleProbe = ShVaultMantleProbe.new()
var wall_probe: _WallRunProbe = _WallRunProbe.new()

var _machine: ShFsmMachine
var _cooldown_timer: float = 0.0
var _elapsed: float = 0.0
var _duration: float = 0.44
var _progress: float = 0.0
var _active_offer: ShTraversalOffer
var _active_kind: ShTraversalOffer.Kind = ShTraversalOffer.Kind.NONE
var _active_hand_side: float = 1.0
var _active_wall_side: float = 0.0
var _last_wall_support_id: int = 0
var _wall_pos_local: Vector3 = Vector3.ZERO
var _wall_normal_local: Vector3 = Vector3.RIGHT
var _wall_run_dir_local: Vector3 = Vector3.FORWARD
var _active_wall_run_speed: float = 4.9
var _start_local: Vector3 = Vector3.ZERO
var _apex_local: Vector3 = Vector3.ZERO
var _landing_local: Vector3 = Vector3.ZERO
var _hang_local: Vector3 = Vector3.ZERO
var _hang_entry_local: Vector3 = Vector3.ZERO
var _hang_elapsed: float = 0.0
var _shimmy_velocity: float = 0.0
var _shimmy_phase: float = 0.0
var _last_world_pos: Vector3 = Vector3.ZERO
var _last_rejection_reason: StringName = &""
var _hands_released: bool = true
var _left_hand_token: int = 0
var _right_hand_token: int = 0
var _pending_hand_slot: StringName = &""
var _step_slot: StringName = &""
var _step_from: Transform3D = Transform3D.IDENTITY
var _step_to: Transform3D = Transform3D.IDENTITY
var _step_t: float = 0.0
var _shimmy_dir_sign: float = 0.0
var _shimmy_idle: float = 0.0
var _hang_y: float = 0.0
var _pending_reset: bool = false
var _pose_receiver_override: ShPoseReceiver
var _has_pose_receiver_override: bool = false


func _ready() -> void:
	# Run after ShCharacter3D (0) and higher-priority station interactors (1..2).
	process_physics_priority = 3
	_machine = ShFsmMachine.new(_get_fsm_definition(), ShFsmHooks.new())
	_machine.start()
	_resolve_character()
	if is_instance_valid(character) and not character.motion_updated.is_connected(_on_character_motion_updated):
		character.motion_updated.connect(_on_character_motion_updated)


func _exit_tree() -> void:
	cancel_traversal(&"exited_tree")
	if is_instance_valid(character) and character.motion_updated.is_connected(_on_character_motion_updated):
		character.motion_updated.disconnect(_on_character_motion_updated)


func is_traversal_active() -> bool:
	return _state_key() != IDLE_KEY


func get_state_key() -> StringName:
	return _state_key()


func get_active_kind() -> ShTraversalOffer.Kind:
	return _active_kind


func get_active_kind_key() -> StringName:
	match _active_kind:
		ShTraversalOffer.Kind.VAULT_KONG:
			return KIND_KEY_VAULT_KONG
		ShTraversalOffer.Kind.VAULT_SPEED:
			return KIND_KEY_VAULT_SPEED
		ShTraversalOffer.Kind.MANTLE:
			return KIND_KEY_MANTLE
		ShTraversalOffer.Kind.LEDGE_HANG:
			return KIND_KEY_LEDGE_HANG
		ShTraversalOffer.Kind.WALL_RUN:
			return KIND_KEY_WALL_RUN
		_:
			return &""


func get_traversal_progress() -> float:
	return _progress


func get_hand_side() -> float:
	return _active_hand_side


func get_wall_side() -> float:
	return _active_wall_side


func get_shimmy_velocity() -> float:
	return _shimmy_velocity


func get_shimmy_phase() -> float:
	return _shimmy_phase


func get_active_offer() -> ShTraversalOffer:
	return _active_offer


func get_last_rejection_reason() -> StringName:
	return _last_rejection_reason


func set_pose_receiver_override(receiver: ShPoseReceiver) -> void:
	_release_hand_targets()
	_has_pose_receiver_override = true
	_pose_receiver_override = receiver


func clear_pose_receiver_override() -> void:
	_release_hand_targets()
	_has_pose_receiver_override = false
	_pose_receiver_override = null


func probe_vault_or_mantle(
	approach_direction: Vector3 = Vector3.ZERO,
	allow_ledge_hang: bool = false,
	mantle_only: bool = false
) -> ShTraversalOffer:
	_resolve_character()
	if not enabled:
		return ShTraversalOffer.rejected(&"disabled")
	if not is_instance_valid(character):
		return ShTraversalOffer.rejected(&"no_character")
	if _has_higher_priority_owner():
		return ShTraversalOffer.rejected(&"station_active")
	if is_traversal_active():
		return ShTraversalOffer.rejected(&"already_active")
	if character.is_external_control_active():
		return ShTraversalOffer.rejected(&"external_active")
	if _cooldown_timer > 0.0:
		return ShTraversalOffer.rejected(&"cooldown")

	var dir := approach_direction
	if Vector3(dir.x, 0.0, dir.z).length_squared() < 0.0001:
		dir = character.get_intent_direction()
	if Vector3(dir.x, 0.0, dir.z).length_squared() < 0.0001:
		dir = character.snapshot().facing
	return probe.probe(character, dir, collision_mask, allow_ledge_hang, mantle_only)


func try_vault_or_mantle(
	approach_direction: Vector3 = Vector3.ZERO,
	allow_ledge_hang: bool = false,
	mantle_only: bool = false
) -> bool:
	var offer := probe_vault_or_mantle(approach_direction, allow_ledge_hang, mantle_only)
	if not offer.is_valid():
		_last_rejection_reason = offer.rejection_reason
		traversal_rejected.emit(offer.rejection_reason)
		return false
	return _begin_traversal(offer)


func probe_wall_run(approach_direction: Vector3 = Vector3.ZERO) -> ShTraversalOffer:
	_resolve_character()
	if not enabled or not wall_run_enabled:
		return ShTraversalOffer.rejected(&"disabled")
	if not is_instance_valid(character):
		return ShTraversalOffer.rejected(&"no_character")
	if _has_higher_priority_owner():
		return ShTraversalOffer.rejected(&"station_active")
	if is_traversal_active():
		return ShTraversalOffer.rejected(&"already_active")
	if character.is_external_control_active():
		return ShTraversalOffer.rejected(&"external_active")
	if _cooldown_timer > 0.0:
		return ShTraversalOffer.rejected(&"cooldown")

	var dir := approach_direction
	if Vector3(dir.x, 0.0, dir.z).length_squared() < 0.0001:
		dir = character.get_intent_direction()
	if Vector3(dir.x, 0.0, dir.z).length_squared() < 0.0001:
		dir = character.snapshot().facing
	return wall_probe.probe(character, dir, collision_mask, _last_wall_support_id)


func try_wall_run(approach_direction: Vector3 = Vector3.ZERO) -> bool:
	var offer := probe_wall_run(approach_direction)
	if not offer.is_valid():
		_last_rejection_reason = offer.rejection_reason
		traversal_rejected.emit(offer.rejection_reason)
		return false
	return _begin_wall_run(offer)


func try_wall_kick() -> bool:
	if _state_key() != WALL_RUNNING_KEY or _active_offer == null or not is_instance_valid(character):
		return false
	var support := _active_offer.get_support_node()
	var wall_normal := _active_offer.front_normal_world
	var run_dir := _active_offer.travel_direction
	if support != null:
		var basis := support.global_transform.basis
		var n := basis * _wall_normal_local
		n.y = 0.0
		if n.length_squared() > 0.0001:
			wall_normal = n.normalized()
		var d := basis * _wall_run_dir_local
		d.y = 0.0
		if d.length_squared() > 0.0001:
			run_dir = d.normalized()

	var kick_velocity := wall_normal * wall_kick_away_speed \
		+ run_dir * wall_kick_forward_speed \
		+ Vector3.UP * wall_kick_up_speed
	_finish_wall_run(&"wall_kicked", kick_velocity, wall_run_cooldown_seconds, true)
	return true


func try_climb_from_ledge() -> bool:
	if _state_key() != LEDGE_HANGING_KEY or _active_offer == null:
		return false
	var support := _active_offer.get_support_node()
	if support == null or not is_instance_valid(character):
		cancel_traversal(&"support_lost", true)
		return false
	var result := _machine.send(ShFsmEvent.new(_event_climb_up))
	if not result.accepted:
		return false
	_acquire_pending_hand(support)
	if _step_slot != &"":
		var step_receiver := _resolve_pose_receiver()
		if step_receiver != null:
			_set_hand_local(step_receiver, _step_slot, _step_to)
		_step_slot = &""
	_active_kind = ShTraversalOffer.Kind.MANTLE
	_elapsed = 0.0
	_progress = 0.0
	_duration = maxf(0.20, mantle_duration)
	var inv_support := support.global_transform.affine_inverse()
	_start_local = inv_support * character.global_position
	var lip_xz := Vector3(_active_offer.front_hit_world.x, 0.0, _active_offer.front_hit_world.z) \
		- _active_offer.travel_direction * (character.get_standing_capsule_radius() * 0.35)
	var apex_world := Vector3(lip_xz.x, _active_offer.top_point_world.y + mantle_lip_clearance, lip_xz.z)
	_apex_local = inv_support * apex_world
	_last_world_pos = character.global_position
	traversal_started.emit(ShTraversalOffer.Kind.MANTLE, _active_offer)
	return true


func cancel_traversal(reason: StringName = &"cancelled", release_motor: bool = true) -> void:
	if not is_traversal_active():
		_release_hand_targets()
		return
	var prev_kind := _active_kind
	var prev_support_id := _active_offer.support_id if _active_offer != null else 0
	_release_hand_targets()
	if release_motor and is_instance_valid(character) and character.is_external_control_active():
		var exit_vel := Vector3.DOWN * 0.5 if prev_kind == ShTraversalOffer.Kind.LEDGE_HANG else Vector3.ZERO
		if prev_kind == ShTraversalOffer.Kind.WALL_RUN and _active_offer != null:
			exit_vel = _active_offer.travel_direction * (_active_wall_run_speed * 0.65) + Vector3.DOWN * 0.6
		elif prev_kind != ShTraversalOffer.Kind.LEDGE_HANG and _active_offer != null:
			exit_vel = _active_offer.travel_direction * 1.2
		character.end_external_control(exit_vel)
	if prev_kind == ShTraversalOffer.Kind.WALL_RUN and reason != &"reset":
		_last_wall_support_id = prev_support_id
	if reason == &"reset":
		_last_wall_support_id = 0
	_active_offer = null
	_active_kind = ShTraversalOffer.Kind.NONE
	_active_wall_side = 0.0
	_elapsed = 0.0
	_progress = 0.0
	_hang_elapsed = 0.0
	_shimmy_velocity = 0.0
	_shimmy_phase = 0.0
	if prev_kind == ShTraversalOffer.Kind.LEDGE_HANG:
		_cooldown_timer = _LEDGE_DROP_COOLDOWN
	elif prev_kind == ShTraversalOffer.Kind.WALL_RUN:
		_cooldown_timer = wall_run_cooldown_seconds
	else:
		_cooldown_timer = cooldown_seconds
	if _machine != null:
		_machine.send(ShFsmEvent.new(_event_cancel))
	traversal_finished.emit(prev_kind, reason)


func _physics_process(delta: float) -> void:
	_resolve_character()
	if not is_instance_valid(character):
		return
	if _pending_reset:
		_pending_reset = false
		if is_traversal_active():
			cancel_traversal(&"reset", false)
		_last_wall_support_id = 0
		_cooldown_timer = 0.0
		return

	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(0.0, _cooldown_timer - delta)

	if not enabled:
		return

	var key := _state_key()
	if key == IDLE_KEY and character.get_locomotion_state_key() == ShCharacter3D.GROUNDED_KEY:
		_last_wall_support_id = 0
	if key == WALL_RUNNING_KEY:
		_step_wall_run(delta)
		return
	if key == LEDGE_HANGING_KEY:
		_step_ledge_hang(delta)
		return
	if key != IDLE_KEY:
		_step_active_traversal(delta)
		return

	if auto_trigger_on_jump:
		_try_auto_trigger()


func _try_auto_trigger() -> void:
	if _cooldown_timer > 0.0 or _has_higher_priority_owner() or character.is_external_control_active():
		return
	var state_key := character.get_locomotion_state_key()
	if state_key != ShCharacter3D.GROUNDED_KEY and state_key != ShCharacter3D.AIRBORNE_KEY:
		return
	var intent := character.get_intent_direction()
	if Vector3(intent.x, 0.0, intent.z).length_squared() < _MIN_INTENT_LENGTH_SQ:
		return

	var is_airborne := state_key == ShCharacter3D.AIRBORNE_KEY
	if is_airborne and wall_run_enabled:
		var wall_offer := probe_wall_run(intent)
		if wall_offer.is_valid() and not _is_claimed_by_priority_owner(wall_offer.get_support_node()):
			_begin_wall_run(wall_offer)
			return

	var jump_triggered := character.was_jump_pressed_last_tick()
	var airborne_reach := is_airborne and character.velocity.y <= 4.2 and character.velocity.y > -6.0
	if not jump_triggered and not airborne_reach:
		return

	# Grounded Jump triggers Vault/Mantle; Airborne forward approach can catch high ledges (LEDGE_HANG)
	# or vault low/med bars when Jump is held.
	var offer := probe_vault_or_mantle(intent, is_airborne)
	if offer.is_valid() and _is_claimed_by_priority_owner(offer.get_support_node()):
		return
	if offer.is_valid():
		if is_airborne and offer.is_vault() and not character.is_jump_held() and not jump_triggered:
			return
		_begin_traversal(offer)
	elif jump_triggered and offer.rejection_reason != &"no_obstacle":
		_last_rejection_reason = offer.rejection_reason
		traversal_rejected.emit(offer.rejection_reason)


func _begin_traversal(offer: ShTraversalOffer) -> bool:
	var support := offer.get_support_node()
	if support == null or not is_instance_valid(character):
		_last_rejection_reason = &"invalid_support"
		return false

	var event_id: ShFsmEventId
	var capsule_h := _VAULT_COMPACT_CAPSULE_HEIGHT
	match offer.kind:
		ShTraversalOffer.Kind.VAULT_KONG, ShTraversalOffer.Kind.VAULT_SPEED:
			event_id = _event_start_vault
		ShTraversalOffer.Kind.MANTLE:
			event_id = _event_start_mantle
		ShTraversalOffer.Kind.LEDGE_HANG:
			event_id = _event_start_ledge_hang
			capsule_h = -1.0
		_:
			return false

	if not character.begin_external_control(false, character.global_position, capsule_h):
		_last_rejection_reason = &"motor_rejected"
		return false

	var result := _machine.send(ShFsmEvent.new(event_id))
	if not result.accepted:
		character.end_external_control(Vector3.ZERO)
		_last_rejection_reason = &"fsm_rejected"
		return false

	_active_offer = offer
	_active_kind = offer.kind
	_active_hand_side = offer.hand_side
	_last_rejection_reason = &""
	_elapsed = 0.0
	_progress = 0.0
	_hang_elapsed = 0.0
	_shimmy_velocity = 0.0
	_shimmy_phase = 0.0

	var inv_support := support.global_transform.affine_inverse()
	var start_world := character.global_position
	_landing_local = inv_support * offer.landing_point_world

	if offer.kind == ShTraversalOffer.Kind.LEDGE_HANG:
		var hang_xz := Vector3(offer.front_hit_world.x, 0.0, offer.front_hit_world.z) \
			+ offer.front_normal_world * ledge_hang_wall_distance
		var hang_world := Vector3(hang_xz.x, offer.top_point_world.y - ledge_hang_feet_drop, hang_xz.z)
		_hang_local = inv_support * hang_world
		_hang_entry_local = inv_support * start_world
		_last_world_pos = start_world
		_acquire_hand_targets(offer, support)
		character.step_external_motion(start_world, Vector3.ZERO, offer.travel_direction, 0.0, false)
		traversal_started.emit(offer.kind, offer)
		return true

	if offer.kind == ShTraversalOffer.Kind.VAULT_KONG:
		_duration = maxf(0.16, kong_vault_duration)
	elif offer.kind == ShTraversalOffer.Kind.VAULT_SPEED:
		_duration = maxf(0.16, speed_vault_duration)
	else:
		_duration = maxf(0.20, mantle_duration)

	var apex_world: Vector3
	if offer.is_vault():
		var mid_xz := Vector3(offer.front_hit_world.x, 0.0, offer.front_hit_world.z) \
			+ offer.travel_direction * (offer.obstacle_depth * 0.5)
		apex_world = Vector3(mid_xz.x, offer.top_point_world.y + vault_apex_lift, mid_xz.z)
	else:
		var lip_xz := Vector3(offer.front_hit_world.x, 0.0, offer.front_hit_world.z) \
			- offer.travel_direction * (character.get_standing_capsule_radius() * 0.35)
		apex_world = Vector3(lip_xz.x, offer.top_point_world.y + mantle_lip_clearance, lip_xz.z)

	_start_local = inv_support * start_world
	_apex_local = inv_support * apex_world
	_last_world_pos = start_world

	if offer.kind != ShTraversalOffer.Kind.MANTLE or mantle_hand_plant_progress <= 0.0:
		_acquire_hand_targets(offer, support)
	character.step_external_motion(start_world, offer.travel_direction * 2.0, offer.travel_direction, 0.25, false)
	traversal_started.emit(offer.kind, offer)
	return true


func _begin_wall_run(offer: ShTraversalOffer) -> bool:
	var support := offer.get_support_node()
	if support == null or not is_instance_valid(character):
		_last_rejection_reason = &"invalid_support"
		return false
	if not character.begin_external_control(true, character.global_position, -1.0):
		_last_rejection_reason = &"motor_rejected"
		return false
	var result := _machine.send(ShFsmEvent.new(_event_start_wall_run))
	if not result.accepted:
		character.end_external_control(Vector3.ZERO)
		_last_rejection_reason = &"fsm_rejected"
		return false

	_active_offer = offer
	_active_kind = ShTraversalOffer.Kind.WALL_RUN
	_active_wall_side = offer.wall_side
	_last_rejection_reason = &""
	_elapsed = 0.0
	_progress = 0.0
	_duration = maxf(0.4, wall_run_max_duration)

	var horiz_along := Vector3(character.velocity.x, 0.0, character.velocity.z).dot(offer.travel_direction)
	_active_wall_run_speed = clampf(maxf(wall_run_speed, horiz_along), wall_run_speed, wall_run_speed * 1.18)

	var inv_support := support.global_transform.affine_inverse()
	var start_world := character.global_position
	_wall_pos_local = inv_support * start_world
	_wall_normal_local = (inv_support.basis * offer.front_normal_world).normalized()
	_wall_run_dir_local = (inv_support.basis * offer.travel_direction).normalized()
	_last_world_pos = start_world

	var initial_vel := offer.travel_direction * _active_wall_run_speed + Vector3.UP * wall_run_start_vertical_speed
	character.step_external_motion(start_world, initial_vel, offer.travel_direction, 0.0, true)
	traversal_started.emit(offer.kind, offer)
	return true


func _step_wall_run(delta: float) -> void:
	if _has_higher_priority_owner():
		cancel_traversal(&"station_preempted", false)
		return
	if not character.is_external_control_active():
		cancel_traversal(&"external_lost", false)
		return
	if _active_offer == null:
		cancel_traversal(&"missing_offer", true)
		return
	var support := _active_offer.get_support_node()
	if support == null:
		cancel_traversal(&"support_lost", true)
		return

	if character.was_slide_pressed_last_tick():
		cancel_traversal(&"slide_cancelled", true)
		return

	_elapsed += delta
	_progress = clampf(_elapsed / maxf(0.1, _duration), 0.0, 1.0)

	if _elapsed >= wall_run_min_kick_time and character.was_jump_pressed_last_tick():
		try_wall_kick()
		return

	var support_xform := support.global_transform
	var cur_world := support_xform * _wall_pos_local
	var wall_normal := support_xform.basis * _wall_normal_local
	wall_normal.y = 0.0
	if wall_normal.length_squared() < 0.0001:
		wall_normal = _active_offer.front_normal_world
	else:
		wall_normal = wall_normal.normalized()

	var run_dir := support_xform.basis * _wall_run_dir_local
	run_dir.y = 0.0
	if run_dir.length_squared() < 0.0001:
		run_dir = _active_offer.travel_direction
	else:
		run_dir = run_dir.normalized()

	var arc_y := lerpf(wall_run_start_vertical_speed, wall_run_end_vertical_speed, _progress)
	var world := character.get_world_3d()
	if world == null or world.direct_space_state == null:
		cancel_traversal(&"no_space", true)
		return
	var space := world.direct_space_state
	var mask := collision_mask if collision_mask != 0 else character.collision_mask
	var exclude: Array[RID] = [character.get_rid()]
	var height := character.get_standing_capsule_height()
	var radius := character.get_standing_capsule_radius()
	var center := cur_world + Vector3.UP * (height * 0.5)

	# Confirm the wall still exists beside Chibi.
	var wall_query := PhysicsRayQueryParameters3D.create(
		center,
		center - wall_normal * wall_probe.continue_detect_distance,
		mask,
		exclude
	)
	wall_query.collide_with_areas = false
	var wall_hit := space.intersect_ray(wall_query)
	if wall_hit.is_empty():
		_finish_wall_run(&"wall_ended", run_dir * _active_wall_run_speed + Vector3.UP * arc_y)
		return

	var hit_n: Vector3 = wall_hit["normal"]
	if absf(hit_n.y) >= wall_probe.max_wall_slope_y:
		_finish_wall_run(&"wall_ended", run_dir * _active_wall_run_speed + Vector3.UP * arc_y)
		return

	var wn := Vector3(hit_n.x, 0.0, hit_n.z).normalized()
	var tangent := Vector3.UP.cross(wn).normalized()
	run_dir = tangent * (1.0 if tangent.dot(run_dir) >= 0.0 else -1.0)
	wall_normal = wn
	_active_offer.front_normal_world = wall_normal
	_active_offer.travel_direction = run_dir
	var run_right := run_dir.cross(Vector3.UP).normalized()
	_active_wall_side = 1.0 if run_right.dot(-wall_normal) > 0.0 else -1.0
	_active_offer.wall_side = _active_wall_side

	# Check steer-away intent.
	var intent := character.get_intent_direction()
	var flat_intent := Vector3(intent.x, 0.0, intent.z)
	if flat_intent.length_squared() >= _MIN_INTENT_LENGTH_SQ:
		var intent_dir := flat_intent.normalized()
		if intent_dir.dot(wall_normal) > 0.72 and intent_dir.dot(run_dir) < 0.15:
			_finish_wall_run(
				&"steered_away",
				run_dir * (_active_wall_run_speed * 0.7) + wall_normal * 1.8 + Vector3.UP * minf(arc_y, 0.0)
			)
			return

	# Check forward obstruction ahead along the wall.
	var step_forward := _active_wall_run_speed * delta
	var ahead_query := PhysicsRayQueryParameters3D.create(
		center,
		center + run_dir * (radius + step_forward + 0.06),
		mask,
		exclude
	)
	ahead_query.collide_with_areas = false
	if not space.intersect_ray(ahead_query).is_empty():
		_finish_wall_run(&"blocked_ahead", Vector3(0.0, minf(arc_y, 0.0), 0.0))
		return

	var next_world := cur_world + run_dir * step_forward + Vector3.UP * (arc_y * delta)
	var hit_pt: Vector3 = wall_hit["position"]
	var clearance := radius + 0.015
	var wall_dist := (next_world - hit_pt).dot(wall_normal)
	var correction := (clearance - wall_dist) * (1.0 - exp(-22.0 * delta))
	next_world += wall_normal * correction

	# Exit cleanly onto the floor if descending into ground contact.
	if arc_y <= 0.0:
		var floor_query := PhysicsRayQueryParameters3D.create(
			next_world + Vector3.UP * 0.10,
			next_world - Vector3.UP * 0.06,
			mask,
			exclude
		)
		floor_query.collide_with_areas = false
		var floor_hit := space.intersect_ray(floor_query)
		if not floor_hit.is_empty():
			var land_pos := Vector3(next_world.x, float(floor_hit["position"].y), next_world.z)
			_finish_wall_run(&"floor_reached", run_dir * (_active_wall_run_speed * 0.85), wall_run_cooldown_seconds, false, land_pos)
			return

	if _elapsed >= _duration:
		_finish_wall_run(&"duration_elapsed", run_dir * _active_wall_run_speed + Vector3.UP * arc_y)
		return

	var inv_support := support_xform.affine_inverse()
	_wall_pos_local = inv_support * next_world
	_wall_normal_local = (inv_support.basis * wall_normal).normalized()
	_wall_run_dir_local = (inv_support.basis * run_dir).normalized()

	var vel_hint := (next_world - _last_world_pos) / maxf(delta, 0.0001)
	_last_world_pos = next_world
	character.step_external_motion(next_world, vel_hint, run_dir, 0.0, true)


func _finish_wall_run(
	reason: StringName,
	exit_velocity: Vector3,
	cooldown_override: float = -1.0,
	record_wall_lock: bool = true,
	release_position: Vector3 = Vector3.INF
) -> void:
	var support_id := _active_offer.support_id if _active_offer != null else 0
	if is_instance_valid(character) and character.is_external_control_active():
		character.end_external_control(exit_velocity, release_position)
	if record_wall_lock and support_id != 0:
		_last_wall_support_id = support_id
	_active_offer = null
	_active_kind = ShTraversalOffer.Kind.NONE
	_active_wall_side = 0.0
	_elapsed = 0.0
	_progress = 0.0
	_cooldown_timer = cooldown_override if cooldown_override >= 0.0 else wall_run_cooldown_seconds
	if _machine != null:
		_machine.send(ShFsmEvent.new(_event_complete))
	traversal_finished.emit(ShTraversalOffer.Kind.WALL_RUN, reason)


func _step_ledge_hang(delta: float) -> void:
	if _has_higher_priority_owner():
		cancel_traversal(&"station_preempted", false)
		return
	if not character.is_external_control_active():
		cancel_traversal(&"external_lost", false)
		return
	if _active_offer == null:
		cancel_traversal(&"missing_offer", true)
		return
	var support := _active_offer.get_support_node()
	if support == null:
		cancel_traversal(&"support_lost", true)
		return

	_hang_elapsed += delta
	if _pending_hand_slot != &"" and _hang_elapsed >= ledge_hand_catch_stagger_seconds:
		_acquire_pending_hand(support)
	var support_xform := support.global_transform
	var entry_t := clampf(_hang_elapsed / _LEDGE_HANG_ENTRY_BLEND_SECONDS, 0.0, 1.0)
	var ease_t := 1.0 - (1.0 - entry_t) * (1.0 - entry_t)

	var intent := character.get_intent_direction()
	var flat_intent := Vector3(intent.x, 0.0, intent.z)
	var right_dir := _active_offer.travel_direction.cross(Vector3.UP).normalized()
	var lateral := flat_intent.dot(right_dir) if entry_t >= 1.0 else 0.0
	var moved_laterally := false
	if absf(lateral) >= 0.25 and right_dir.length_squared() > 0.5:
		var shimmy_dir := right_dir * signf(lateral)
		var step_dist := ledge_shimmy_speed * clampf(absf(lateral), 0.35, 1.0) * delta
		if _try_shimmy_step(support, support_xform, shimmy_dir, step_dist):
			moved_laterally = true
			_shimmy_velocity = clampf(lateral, -1.0, 1.0)
			_shimmy_phase = fposmod(_shimmy_phase + delta * 2.6, 1.0)
	if not moved_laterally:
		_shimmy_velocity = lerpf(_shimmy_velocity, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	var want_dir := signf(lateral) if absf(lateral) >= 0.25 else 0.0
	_update_hand_steps(delta, support, want_dir)

	var hang_world := support_xform * _hang_entry_local.lerp(_hang_local, ease_t)
	if entry_t >= 1.0:
		# Rise and settle with the planted grips rather than snapping per step.
		_hang_y = lerpf(_hang_y, hang_world.y, 1.0 - exp(-delta * 10.0))
		hang_world.y = _hang_y
	else:
		_hang_y = hang_world.y
	var vel_hint := (hang_world - _last_world_pos) / maxf(delta, 0.0001)
	_last_world_pos = hang_world
	character.step_external_motion(hang_world, vel_hint, _active_offer.travel_direction, 0.0, false)

	if character.was_slide_pressed_last_tick():
		cancel_traversal(&"ledge_drop", true)
		return

	if _hang_elapsed < _LEDGE_HANG_SETTLE_SECONDS:
		return

	var forward_dot := flat_intent.dot(_active_offer.travel_direction)
	var jump_pressed := character.was_jump_pressed_last_tick()
	if jump_pressed and forward_dot < -0.45:
		cancel_traversal(&"ledge_drop", true)
		return
	if jump_pressed and (forward_dot >= 0.20 or flat_intent.length_squared() < _MIN_INTENT_LENGTH_SQ):
		try_climb_from_ledge()


func _try_shimmy_step(
	support: Node3D,
	support_xform: Transform3D,
	shimmy_dir: Vector3,
	step_dist: float
) -> bool:
	var world := character.get_world_3d()
	if world == null or world.direct_space_state == null:
		return false
	var space := world.direct_space_state
	var mask := collision_mask if collision_mask != 0 else character.collision_mask
	var exclude: Array[RID] = [character.get_rid()]
	var shift := shimmy_dir * step_dist
	var radius := character.get_standing_capsule_radius()

	# Check that the ledge lip continues slightly ahead in shimmy_dir so hands never hang over air.
	var check_front := _active_offer.front_hit_world + shift + shimmy_dir * 0.22
	var top_y := _active_offer.top_point_world.y
	var top_xz := Vector3(check_front.x, 0.0, check_front.z) + _active_offer.travel_direction * 0.12
	var top_query := PhysicsRayQueryParameters3D.create(
		Vector3(top_xz.x, top_y + 0.28, top_xz.z),
		Vector3(top_xz.x, top_y - 0.18, top_xz.z),
		mask,
		exclude
	)
	top_query.collide_with_areas = false
	var top_hit := space.intersect_ray(top_query)
	if top_hit.is_empty():
		return false
	var new_top_y: float = top_hit["position"].y
	if absf(new_top_y - top_y) > 0.14:
		return false

	# Check side clearance so Chibi does not shimmy into a side wall.
	var cur_hang := support_xform * _hang_local
	var side_query := PhysicsRayQueryParameters3D.create(
		cur_hang + Vector3.UP * 0.65,
		cur_hang + Vector3.UP * 0.65 + shimmy_dir * (radius + step_dist + 0.08),
		mask,
		exclude
	)
	side_query.collide_with_areas = false
	if not space.intersect_ray(side_query).is_empty():
		return false

	# Planted hands hold the body back: it waits for a lagging hand to re-grip.
	var dir_sign := signf(shimmy_dir.dot(_active_offer.travel_direction.cross(Vector3.UP)))
	for slot: StringName in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
		if slot != _step_slot and _hand_lag(slot, support_xform, shift) * dir_sign < -_shimmy_max_lag():
			return false

	var inv_support := support_xform.affine_inverse()
	_active_offer.front_hit_world += shift
	var grip_y := _planted_grip_height(support_xform, new_top_y)
	_active_offer.top_point_world = Vector3(
		_active_offer.top_point_world.x + shift.x,
		grip_y,
		_active_offer.top_point_world.z + shift.z
	)
	_active_offer.landing_point_world = Vector3(
		_active_offer.landing_point_world.x + shift.x,
		grip_y,
		_active_offer.landing_point_world.z + shift.z
	)
	var next_hang_world := Vector3(
		cur_hang.x + shift.x,
		grip_y - ledge_hang_feet_drop,
		cur_hang.z + shift.z
	)
	_hang_local = inv_support * next_hang_world
	_hang_entry_local = _hang_local
	_landing_local = inv_support * _active_offer.landing_point_world
	return true


## A faster shimmy lets the body run further past its hands between grips.
func _shimmy_max_lag() -> float:
	return maxf(ledge_hand_max_lag, ledge_shimmy_speed * ledge_hand_step_seconds)


## How far a hand sits from its rest place beside the body, along the lip
## (+ toward the hang's right). `body_shift` previews a pending body move.
func _hand_lag(slot: StringName, support_xform: Transform3D, body_shift: Vector3 = Vector3.ZERO) -> float:
	var local := _active_offer.hand_left_local if slot == ShSupportTarget.SLOT_LEFT_HAND else _active_offer.hand_right_local
	var right_dir := _active_offer.travel_direction.cross(Vector3.UP).normalized()
	var body := character.global_position + body_shift
	var rest := ShVaultMantleProbe.LEDGE_HAND_HALF_SPAN * (-1.0 if slot == ShSupportTarget.SLOT_LEFT_HAND else 1.0)
	return ((support_xform * local.origin) - body).dot(right_dir) - rest


## Mean lip height of both hands' grips, counting a stepping hand at the grip
## it is moving to.
func _planted_grip_height(support_xform: Transform3D, _fallback: float) -> float:
	var total := 0.0
	for slot: StringName in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
		var local := _active_offer.hand_left_local if slot == ShSupportTarget.SLOT_LEFT_HAND else _active_offer.hand_right_local
		if slot == _step_slot:
			local = _step_to
		total += (support_xform * local.origin).y
	return total * 0.5


## Advance the stepping hand, or start the next step: while shimmying the hand
## that lags behind (leading hand first); once still, re-centre a hand that sits
## off its rest place.
func _update_hand_steps(delta: float, support: Node3D, want_dir: float) -> void:
	var receiver := _resolve_pose_receiver()
	if receiver == null or _pending_hand_slot != &"":
		return
	var support_xform := support.global_transform
	if _step_slot != &"":
		_step_t = minf(1.0, _step_t + delta / maxf(0.05, ledge_hand_step_seconds))
		var ease := _step_t * _step_t * (3.0 - 2.0 * _step_t)
		var xform := _step_from.interpolate_with(_step_to, ease)
		# Travel across in world space, but clear the higher grip: rise early
		# onto a higher lip, stay up and drop late onto a lower one.
		var from_world := support_xform * _step_from.origin
		var to_world := support_xform * _step_to.origin
		var rise := 1.0 - (1.0 - ease) * (1.0 - ease) if to_world.y > from_world.y \
			else smoothstep(0.65, 1.0, ease)
		var arc := sin(_step_t * PI)
		var world_pos := support_xform * xform.origin
		world_pos.y = lerpf(from_world.y, to_world.y, rise) + ledge_hand_step_lift * arc
		world_pos -= _active_offer.travel_direction * ledge_hand_step_lift * 0.6 * arc
		xform.origin = support_xform.affine_inverse() * world_pos
		_set_hand_local(receiver, _step_slot, xform)
		if _step_t >= 1.0:
			_set_hand_local(receiver, _step_slot, _step_to)
			_step_slot = &""
		return
	if want_dir != 0.0:
		_shimmy_idle = 0.0
		_shimmy_dir_sign = want_dir
		var lead := ShSupportTarget.SLOT_RIGHT_HAND if want_dir > 0.0 else ShSupportTarget.SLOT_LEFT_HAND
		var trail := ShSupportTarget.SLOT_LEFT_HAND if want_dir > 0.0 else ShSupportTarget.SLOT_RIGHT_HAND
		for slot: StringName in [lead, trail]:
			if _hand_lag(slot, support_xform) * want_dir < -ledge_hand_step_trigger:
				_begin_hand_step(slot, support, want_dir * (ledge_hand_stride + ledge_shimmy_speed * ledge_hand_step_seconds * 0.5))
				return
		return
	_shimmy_idle += delta
	if _shimmy_idle < 0.25:
		return
	for slot: StringName in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
		if absf(_hand_lag(slot, support_xform)) > ledge_hand_step_trigger * 0.7:
			_begin_hand_step(slot, support, 0.0)
			return


## Lift `slot` toward the lip `offset` beyond its rest place beside the body.
func _begin_hand_step(slot: StringName, support: Node3D, offset: float) -> void:
	var world := character.get_world_3d()
	if world == null:
		return
	var support_xform := support.global_transform
	var right_dir := _active_offer.travel_direction.cross(Vector3.UP).normalized()
	var rest := ShVaultMantleProbe.LEDGE_HAND_HALF_SPAN * (-1.0 if slot == ShSupportTarget.SLOT_LEFT_HAND else 1.0)
	var body_on_lip := _active_offer.front_hit_world \
		+ right_dir * (character.global_position - _active_offer.front_hit_world).dot(right_dir)
	var mask := collision_mask if collision_mask != 0 else character.collision_mask
	var exclude: Array[RID] = [character.get_rid()]
	# Reach for the preferred spot, else the nearest grippable one around it.
	var grip := {}
	for nudge: float in [0.0, 0.04, -0.04, 0.08, -0.08]:
		grip = probe.fit_ledge_hand(
			world.direct_space_state, mask, exclude, support,
			body_on_lip + right_dir * (rest + offset + nudge),
			_active_offer.travel_direction, _active_offer.top_point_world.y
		)
		if not grip.is_empty():
			break
	if grip.is_empty():
		return
	_step_slot = slot
	_step_t = 0.0
	_step_from = _active_offer.hand_left_local if slot == ShSupportTarget.SLOT_LEFT_HAND else _active_offer.hand_right_local
	_step_to = support_xform.affine_inverse() * (grip["transform"] as Transform3D)


func _set_hand_local(receiver: ShPoseReceiver, slot: StringName, local: Transform3D) -> void:
	var token := _left_hand_token if slot == ShSupportTarget.SLOT_LEFT_HAND else _right_hand_token
	if slot == ShSupportTarget.SLOT_LEFT_HAND:
		_active_offer.hand_left_local = local
	else:
		_active_offer.hand_right_local = local
	if token > 0:
		receiver.update_local_transform(slot, token, local)


## The hand currently lifted between grips while shimmying, or empty.
func get_stepping_hand() -> StringName:
	return _step_slot


func _step_active_traversal(delta: float) -> void:
	if _has_higher_priority_owner():
		cancel_traversal(&"station_preempted", false)
		return
	if not character.is_external_control_active():
		cancel_traversal(&"external_lost", false)
		return
	if character.was_slide_pressed_last_tick():
		cancel_traversal(&"slide_cancelled", true)
		return
	if _active_offer == null:
		cancel_traversal(&"missing_offer", true)
		return

	var support := _active_offer.get_support_node()
	if support == null:
		cancel_traversal(&"support_lost", true)
		return

	_elapsed += delta
	var t := clampf(_elapsed / _duration, 0.0, 1.0)
	_progress = t
	var support_xform := support.global_transform
	var start_world := support_xform * _start_local
	var apex_world := support_xform * _apex_local
	var landing_world := support_xform * _landing_local

	var release_t := mantle_hand_release_progress
	if _active_kind == ShTraversalOffer.Kind.VAULT_KONG:
		release_t = kong_hand_release_progress
	elif _active_kind == ShTraversalOffer.Kind.VAULT_SPEED:
		release_t = speed_hand_release_progress
	if _active_kind == ShTraversalOffer.Kind.MANTLE and _active_offer.kind == ShTraversalOffer.Kind.MANTLE \
			and _hands_released and t >= mantle_hand_plant_progress and t < release_t:
		_acquire_hand_targets(_active_offer, support)
	if not _hands_released and t >= release_t:
		_release_hand_targets()

	var target_pos := _evaluate_arc(start_world, apex_world, landing_world, t)
	var vel_hint := (target_pos - _last_world_pos) / maxf(delta, 0.0001)
	_last_world_pos = target_pos

	var prep_load := sin(t * PI) * 0.45
	var supported := t >= 0.95
	character.step_external_motion(
		target_pos,
		vel_hint,
		_active_offer.travel_direction,
		prep_load,
		supported
	)

	if t >= 1.0:
		_complete_traversal(landing_world)


func _complete_traversal(landing_world: Vector3) -> void:
	var finished_kind := _active_kind
	var travel_dir := _active_offer.travel_direction if _active_offer != null else Vector3.FORWARD
	var exit_speed := vault_exit_speed if (
		finished_kind == ShTraversalOffer.Kind.VAULT_KONG
		or finished_kind == ShTraversalOffer.Kind.VAULT_SPEED
	) else mantle_exit_speed
	_release_hand_targets()
	var exit_velocity := travel_dir * exit_speed + Vector3.DOWN * 0.6
	character.end_external_control(exit_velocity, landing_world)
	_active_offer = null
	_active_kind = ShTraversalOffer.Kind.NONE
	_elapsed = 0.0
	_progress = 0.0
	_hang_elapsed = 0.0
	_shimmy_velocity = 0.0
	_shimmy_phase = 0.0
	_cooldown_timer = cooldown_seconds
	_machine.send(ShFsmEvent.new(_event_complete))
	traversal_finished.emit(finished_kind, &"completed")


func _evaluate_arc(start_pos: Vector3, apex_pos: Vector3, end_pos: Vector3, t: float) -> Vector3:
	var apex_t := _MANTLE_APEX_T
	if _active_kind == ShTraversalOffer.Kind.VAULT_KONG:
		apex_t = _VAULT_KONG_APEX_T
	elif _active_kind == ShTraversalOffer.Kind.VAULT_SPEED:
		apex_t = _VAULT_SPEED_APEX_T
	if t <= apex_t:
		var u := clampf(t / apex_t, 0.0, 1.0)
		var ease_u := 1.0 - (1.0 - u) * (1.0 - u)
		return start_pos.lerp(apex_pos, ease_u)
	var v := clampf((t - apex_t) / maxf(0.001, 1.0 - apex_t), 0.0, 1.0)
	var smooth_v := v * v * (3.0 - 2.0 * v)
	return apex_pos.lerp(end_pos, smooth_v)


func _acquire_hand_targets(offer: ShTraversalOffer, support: Node3D) -> void:
	_release_hand_targets()
	var receiver := _resolve_pose_receiver()
	if receiver == null:
		return
	var plant_left := offer.kind != ShTraversalOffer.Kind.VAULT_SPEED or offer.hand_side < 0.0
	var plant_right := offer.kind != ShTraversalOffer.Kind.VAULT_SPEED or offer.hand_side >= 0.0
	var trailing := _ledge_trailing_hand(offer, support)
	if plant_left and trailing != ShSupportTarget.SLOT_LEFT_HAND:
		_left_hand_token = _acquire_hand_slot(receiver, ShSupportTarget.SLOT_LEFT_HAND, support, offer.hand_left_local)
	if plant_right and trailing != ShSupportTarget.SLOT_RIGHT_HAND:
		_right_hand_token = _acquire_hand_slot(receiver, ShSupportTarget.SLOT_RIGHT_HAND, support, offer.hand_right_local)
	_pending_hand_slot = trailing
	_hands_released = false


func _acquire_hand_slot(
	receiver: ShPoseReceiver,
	slot: StringName,
	support: Node3D,
	local: Transform3D
) -> int:
	var target := ShSupportTarget.new(
		slot,
		support,
		local,
		ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.TRAVERSAL
	)
	return receiver.acquire(target)


## The ledge-hang hand that catches second: the higher grip, or at equal height
## the one further from the character. Empty when both catch together.
func _ledge_trailing_hand(offer: ShTraversalOffer, support: Node3D) -> StringName:
	if offer.kind != ShTraversalOffer.Kind.LEDGE_HANG or ledge_hand_catch_stagger_seconds <= 0.0:
		return &""
	var left := support.global_transform * offer.hand_left_local.origin
	var right := support.global_transform * offer.hand_right_local.origin
	var dy := right.y - left.y
	if absf(dy) >= ledge_hand_stagger_min_offset:
		return ShSupportTarget.SLOT_RIGHT_HAND if dy > 0.0 else ShSupportTarget.SLOT_LEFT_HAND
	if not is_instance_valid(character):
		return &""
	var body := Vector3(character.global_position.x, 0.0, character.global_position.z)
	var dl := body.distance_to(Vector3(left.x, 0.0, left.z))
	var dr := body.distance_to(Vector3(right.x, 0.0, right.z))
	if absf(dr - dl) >= ledge_hand_stagger_min_offset:
		return ShSupportTarget.SLOT_RIGHT_HAND if dr > dl else ShSupportTarget.SLOT_LEFT_HAND
	return &""


func _acquire_pending_hand(support: Node3D) -> void:
	var slot := _pending_hand_slot
	_pending_hand_slot = &""
	if slot == &"" or _active_offer == null or support == null:
		return
	var receiver := _resolve_pose_receiver()
	if receiver == null:
		return
	if slot == ShSupportTarget.SLOT_LEFT_HAND:
		_left_hand_token = _acquire_hand_slot(receiver, slot, support, _active_offer.hand_left_local)
	else:
		_right_hand_token = _acquire_hand_slot(receiver, slot, support, _active_offer.hand_right_local)


func _release_hand_targets() -> void:
	var receiver := _resolve_pose_receiver()
	if receiver != null:
		if _left_hand_token > 0:
			receiver.release(ShSupportTarget.SLOT_LEFT_HAND, _left_hand_token)
		if _right_hand_token > 0:
			receiver.release(ShSupportTarget.SLOT_RIGHT_HAND, _right_hand_token)
	_left_hand_token = 0
	_right_hand_token = 0
	_pending_hand_slot = &""
	_step_slot = &""
	_step_t = 0.0
	_shimmy_idle = 0.0
	_hands_released = true


func _on_character_motion_updated(state: ShCharacterSnapshot) -> void:
	if state != null and state.was_reset:
		_release_hand_targets()
		_pending_reset = true


func _resolve_character() -> void:
	if is_instance_valid(character):
		return
	if not character_path.is_empty():
		character = get_node_or_null(character_path) as ShCharacter3D
	elif get_parent() is ShCharacter3D:
		character = get_parent() as ShCharacter3D


func _resolve_pose_receiver() -> ShPoseReceiver:
	if _has_pose_receiver_override:
		return _pose_receiver_override
	var owner_node: Node = null
	if not pose_receiver_owner_path.is_empty():
		owner_node = get_node_or_null(pose_receiver_owner_path)
	elif is_instance_valid(character):
		owner_node = character.get_node_or_null("AnimationPresenter")
	if owner_node == null:
		return null
	if owner_node.has_method("get_pose_receiver"):
		return owner_node.call("get_pose_receiver") as ShPoseReceiver
	var value: Variant = owner_node.get("pose_receiver")
	return value as ShPoseReceiver


func _has_higher_priority_owner() -> bool:
	if external_priority_owner_path.is_empty():
		return false
	var owner_node := get_node_or_null(external_priority_owner_path)
	if owner_node == null or not is_instance_valid(owner_node):
		return false
	if owner_node.has_method("has_active_station"):
		return bool(owner_node.call("has_active_station"))
	if owner_node.has_method("is_active"):
		return bool(owner_node.call("is_active"))
	return false


## A priority owner such as a station interactor may claim a support for its
## own traversal; general traversal then leaves that support alone.
func _is_claimed_by_priority_owner(support: Node) -> bool:
	if support == null or external_priority_owner_path.is_empty():
		return false
	var owner_node := get_node_or_null(external_priority_owner_path)
	return owner_node != null and owner_node.has_method("claims_traversal_support") \
		and bool(owner_node.call("claims_traversal_support", support))


func _state_key() -> StringName:
	if _machine == null:
		return IDLE_KEY
	return _machine.current_state().key


static func _get_fsm_definition() -> ShFsmDefinition:
	if _shared_definition != null:
		return _shared_definition
	var builder := ShFsmBuilder.new()
	for state_id: ShFsmStateId in [
		_state_idle, _state_vaulting, _state_mantling, _state_ledge_hanging, _state_wall_running,
	]:
		builder.add_state(state_id)
	for event_id: ShFsmEventId in [
		_event_start_vault, _event_start_mantle, _event_start_ledge_hang, _event_start_wall_run,
		_event_climb_up, _event_complete, _event_cancel,
	]:
		builder.add_event(event_id)
	builder.add_transition(ShFsmTransition.new(&"start_vault", _state_idle, _event_start_vault, _state_vaulting))
	builder.add_transition(ShFsmTransition.new(&"start_mantle", _state_idle, _event_start_mantle, _state_mantling))
	builder.add_transition(ShFsmTransition.new(&"start_ledge_hang", _state_idle, _event_start_ledge_hang, _state_ledge_hanging))
	builder.add_transition(ShFsmTransition.new(&"start_wall_run", _state_idle, _event_start_wall_run, _state_wall_running))
	builder.add_transition(ShFsmTransition.new(&"climb_from_ledge", _state_ledge_hanging, _event_climb_up, _state_mantling))
	builder.add_transition(ShFsmTransition.new(&"cancel_ledge_hang", _state_ledge_hanging, _event_cancel, _state_idle))
	builder.add_transition(ShFsmTransition.new(&"complete_wall_run", _state_wall_running, _event_complete, _state_idle))
	builder.add_transition(ShFsmTransition.new(&"cancel_wall_run", _state_wall_running, _event_cancel, _state_idle))
	builder.add_transition(ShFsmTransition.new(&"complete_vault", _state_vaulting, _event_complete, _state_idle))
	builder.add_transition(ShFsmTransition.new(&"cancel_vault", _state_vaulting, _event_cancel, _state_idle))
	builder.add_transition(ShFsmTransition.new(&"complete_mantle", _state_mantling, _event_complete, _state_idle))
	builder.add_transition(ShFsmTransition.new(&"cancel_mantle", _state_mantling, _event_cancel, _state_idle))
	var built := builder.build(_state_idle)
	if built.definition == null:
		push_error("ShTraversalController FSM graph is invalid: %s" % ", ".join(built.errors))
		return null
	_shared_definition = built.definition
	return _shared_definition
