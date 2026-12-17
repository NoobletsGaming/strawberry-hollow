class_name ParkourTrampolineBehavior
extends ParkourStationBehavior

## Actor-local trampoline state. The motor remains responsible for movement.

enum Phase { NONE, COMPRESSING, REBOUND_CANCEL, AIRBORNE }

const COOLDOWN_SECONDS := 0.25
const MIN_IMPACT_VELOCITY := -0.1
const MAX_PUMP_TIER := 3
const PASSIVE_VELOCITY_RATIO := 0.62
const TIER1_VELOCITY_RATIO := 0.78
const TIER2_VELOCITY_RATIO := 1.00
const CANCEL_REBOUND_SECONDS := 0.08
const MIDAIR_CANCEL_SCALE := 0.35
const EVENT_COMPRESS := &"compress"
const EVENT_CANCEL := &"cancel"
const EVENT_AIRBORNE := &"airborne"
const EVENT_FINISH := &"finish"
const STATE_IDLE := &"idle"
const STATE_COMPRESS := &"compressing"
const STATE_CANCEL := &"rebound_cancel"
const STATE_AIRBORNE := &"airborne"

class PhaseEvent extends ShFsmEvent:
	var motor_active: bool
	var jump_held: bool
	var powered: bool
	var absorb_only: bool
	var elapsed: float
	var duration: float
	var release_reason: StringName

	func _init(
		key: StringName, motor: bool, jump: bool, power: bool, absorb: bool,
		time: float, length: float, reason: StringName
	) -> void:
		super(ShFsmEventId.new(key))
		motor_active = motor
		jump_held = jump
		powered = power
		absorb_only = absorb
		elapsed = time
		duration = length
		release_reason = reason


class PhaseHooks extends ShFsmHooks:
	func check(guard: StringName, _before: ShFsmSnapshot, event: ShFsmEvent) -> ShFsmDecision:
		var facts := event as PhaseEvent
		if facts == null:
			return ShFsmDecision.reject(&"invalid_phase_event")
		var permitted := false
		match guard:
			&"motor_started":
				permitted = facts.motor_active
			&"jump_released":
				permitted = facts.motor_active and facts.powered and not facts.jump_held
			&"compression_done":
				permitted = facts.motor_active and not facts.absorb_only and facts.elapsed >= facts.duration
			&"release_requested":
				permitted = facts.release_reason != &""
			_:
				return null
		return ShFsmDecision.allow() if permitted else ShFsmDecision.reject(&"phase_not_permitted")


static var _definition: ShFsmDefinition
var _machine: ShFsmMachine
var cooldown: float = 0.0
var super_bounce_active: bool = false
var super_bounce_grace_timer: float = 0.0
var last_velocity: float = 0.0
var last_super_mult: float = 1.22
var pump_tier: int = 0
var compression_duration: float = 0.0
var compression_depth: float = 0.0
var compression_progress: float = 0.0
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


func _init() -> void:
	if _definition == null:
		var builder := ShFsmBuilder.new()
		for key: StringName in [STATE_IDLE, STATE_COMPRESS, STATE_CANCEL, STATE_AIRBORNE]:
			builder.add_state(ShFsmStateId.new(key))
		for key: StringName in [EVENT_COMPRESS, EVENT_CANCEL, EVENT_AIRBORNE, EVENT_FINISH]:
			builder.add_event(ShFsmEventId.new(key))
		for edge: Array in [
			[STATE_IDLE, EVENT_COMPRESS, STATE_COMPRESS, &"motor_started"],
			[STATE_COMPRESS, EVENT_CANCEL, STATE_CANCEL, &"jump_released"],
			[STATE_COMPRESS, EVENT_AIRBORNE, STATE_AIRBORNE, &"compression_done"],
			[STATE_COMPRESS, EVENT_FINISH, STATE_IDLE, &"release_requested"],
			[STATE_CANCEL, EVENT_FINISH, STATE_IDLE, &"release_requested"],
			[STATE_AIRBORNE, EVENT_FINISH, STATE_IDLE, &"release_requested"],
		]:
			builder.add_transition(ShFsmTransition.new(
				StringName("%s_%s" % [edge[0], edge[1]]), ShFsmStateId.new(edge[0]),
				ShFsmEventId.new(edge[1]), ShFsmStateId.new(edge[2]), [edge[3]]
			))
		var built := builder.build(ShFsmStateId.new(STATE_IDLE))
		assert(built.definition != null, str(built.errors))
		_definition = built.definition
	_machine = ShFsmMachine.new(_definition, PhaseHooks.new())
	_machine.start()


func _transition(event: StringName, reason: StringName = &"") -> bool:
	var motor_active := is_instance_valid(character) and character.is_external_control_active()
	var jump_held := is_instance_valid(character) and character.is_jump_held()
	return _machine.send(PhaseEvent.new(
		event, motor_active, jump_held, _trampoline_powered, _trampoline_absorb_only,
		_trampoline_elapsed, compression_duration, reason
	)).accepted


func _finish_phase(reason: StringName) -> void:
	if phase() == Phase.NONE:
		return
	if not _transition(EVENT_FINISH, reason if reason != &"" else &"cancelled"):
		_machine = ShFsmMachine.new(_definition, PhaseHooks.new())
		_machine.start()


func phase() -> Phase:
	match _machine.current_state().key:
		STATE_COMPRESS: return Phase.COMPRESSING
		STATE_CANCEL: return Phase.REBOUND_CANCEL
		STATE_AIRBORNE: return Phase.AIRBORNE
	return Phase.NONE


func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	if offer == null or offer.contact == null:
		return ParkourStationEntryResult.reject(&"invalid_offer")
	var support := offer.support as ParkourStationTrampolineSupport
	if support == null:
		return ParkourStationEntryResult.reject(&"invalid_support")
	if cooldown > 0.0:
		return ParkourStationEntryResult.reject(&"cooldown")
	if offer.contact.was_on_floor or offer.contact.impact_velocity >= MIN_IMPACT_VELOCITY:
		return ParkourStationEntryResult.reject(&"wrong_contact")
	var capability := offer.source as ParkourTrampolineCapability
	if capability != null and capability.make_landing_offer(offer.contact) == null:
		return ParkourStationEntryResult.reject(&"invalid_contact")
	return ParkourStationEntryResult.accept()


func movement_mode() -> StringName:
	if phase() == Phase.COMPRESSING or phase() == Phase.REBOUND_CANCEL:
		return &"TrampolineCompress"
	return &"Locomotion"


func tick_cooldown(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)


func before_idle_motion(jump_pressed: bool) -> void:
	if jump_pressed and character.was_grounded_before_last_move():
		_trampoline_cancelled_midway = false
		_trampoline_unpowered_bounced = false


func after_idle_motion(registry: ParkourStationRegistry) -> void:
	if not _is_standing_on_trampoline(registry):
		clear_pump()


func clear_pump() -> void:
	pump_tier = 0
	_trampoline_cancelled_midway = false
	_trampoline_unpowered_bounced = false


func update(delta: float, raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationTrampolineSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled):
		pump_tier = 0
		request_release(&"support_lost")
		return
	match phase():
		Phase.COMPRESSING:
			_update_trampoline_compressing(delta, support)
		Phase.REBOUND_CANCEL:
			_update_trampoline_rebound_cancel(delta, support)
		Phase.AIRBORNE:
			_update_trampoline_airborne()


func exit(reason: StringName, raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationTrampolineSupport
	var rest := _pad_rest_position()
	_finish_phase(reason)
	_trampoline_lift_pending = false
	_trampoline_elapsed = 0.0
	compression_progress = 0.0
	_current_compression_depth = 0.0
	_current_prep_load = 0.0
	_trampoline_powered = false
	_trampoline_absorb_only = false
	super_bounce_grace_timer = 0.0
	super_bounce_active = false
	if support != null:
		support.set_compression_depth(0.0)
	if is_instance_valid(character) and character.is_external_control_active() and reason != &"reset":
		character.end_external_control(Vector3.ZERO, rest)


func reset() -> void:
	cooldown = 0.0
	clear_pump()
	compression_duration = 0.0
	compression_depth = 0.0
	compression_progress = 0.0
	_trampoline_powered = false
	_trampoline_absorb_only = false
	super_bounce_grace_timer = 0.0
	super_bounce_active = false
	last_velocity = 0.0
	_trampoline_lift_pending = false
	_finish_phase(&"reset")


func _update_trampoline_compressing(delta: float, support: ParkourStationTrampolineSupport) -> void:
	if not _trampoline_powered and character.is_jump_held():
		pump_tier = 1
		_trampoline_cancelled_midway = false
		_trampoline_unpowered_bounced = false
		_configure_trampoline_profile(
			last_velocity,
			last_super_mult,
			_trampoline_impact_velocity,
			true,
			false,
			pump_tier
		)
	elif _trampoline_powered and not character.is_jump_held():
		if not _transition(EVENT_CANCEL):
			request_release(&"transition_failed")
			return
		_cancel_start_depth = _current_compression_depth
		_cancel_start_prep = _current_prep_load
		_trampoline_elapsed = 0.0
		pump_tier = 0
		_trampoline_cancelled_midway = true
		_trampoline_powered = false
		super_bounce_active = false
		return

	_trampoline_elapsed += delta
	var u := clampf(_trampoline_elapsed / maxf(compression_duration, 0.001), 0.0, 1.0)
	compression_progress = u

	var depth := 0.0
	var prep := 0.10
	if u < 0.42:
		var s := smoothstep(0.0, 0.42, u)
		depth = compression_depth * s
		prep = maxf(0.10, _trampoline_peak_prep * s)
	elif u < 0.72:
		depth = compression_depth
		prep = _trampoline_peak_prep
	else:
		var r := smoothstep(0.72, 1.0, u)
		depth = compression_depth * (1.0 - r)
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
		cooldown = COOLDOWN_SECONDS
		request_release(&"absorbed")
		return

	if not _transition(EVENT_AIRBORNE):
		cooldown = COOLDOWN_SECONDS
		request_release(&"transition_failed")
		return
	var planar := (_trampoline_entry_planar_vel + intent * character.jog_speed * 0.55) \
		.limit_length(maxf(0.0, character.jog_speed))
	character.launch(Vector3(planar.x, _trampoline_launch_y, planar.z), pad_rest)
	support.on_bounce_accepted()
	cooldown = COOLDOWN_SECONDS
	_trampoline_lift_pending = true
	_trampoline_cancelled_midway = false
	compression_progress = 0.0
	_current_compression_depth = 0.0
	_current_prep_load = 0.0


func _update_trampoline_rebound_cancel(delta: float, support: ParkourStationTrampolineSupport) -> void:
	_trampoline_elapsed += delta
	var r := clampf(_trampoline_elapsed / CANCEL_REBOUND_SECONDS, 0.0, 1.0)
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
	cooldown = COOLDOWN_SECONDS
	request_release(&"cancelled")


func _update_trampoline_airborne() -> void:
	if _trampoline_lift_pending:
		_trampoline_lift_pending = false
		if character.is_on_floor():
			request_release(&"landed")
			return
	if _trampoline_powered and not character.is_jump_held() and character.velocity.y > 0.0:
		character.dampen_upward_velocity(MIDAIR_CANCEL_SCALE)
		pump_tier = 0
		_trampoline_cancelled_midway = true
		super_bounce_active = false
		request_release(&"cancelled")
		return
	if character.is_on_floor():
		request_release(&"landed")
	elif character.velocity.y <= 0.0:
		request_release(&"completed")


func can_enter(offer: ParkourStationOffer) -> bool:
	var support := offer.support as ParkourStationTrampolineSupport if offer != null else null
	if offer == null or offer.contact == null or support == null or not is_instance_valid(character):
		return false
	var base_velocity := support.get_base_bounce_velocity()
	var super_mult := support.get_super_bounce_multiplier()
	return is_finite(base_velocity) and base_velocity > 0.0 and is_finite(super_mult) and super_mult > 0.0


func enter(offer: ParkourStationOffer) -> bool:
	var support := offer.support as ParkourStationTrampolineSupport if offer != null else null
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
	var next_tier := pump_tier
	var next_unpowered_bounced := _trampoline_unpowered_bounced
	if character.is_jump_held():
		powered = true
		absorb_only = false
		next_tier = clampi(pump_tier + 1, 1, MAX_PUMP_TIER)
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

	if phase() != Phase.NONE or not character.begin_external_control(true):
		return false
	if not _transition(EVENT_COMPRESS):
		character.end_external_control()
		return false

	pump_tier = next_tier
	_trampoline_unpowered_bounced = next_unpowered_bounced
	if powered:
		_trampoline_cancelled_midway = false
	_trampoline_impact_velocity = impact_velocity
	_trampoline_attachment_world = attachment
	_trampoline_pad_top_y = pad_top_y
	_trampoline_usable_radius = usable_radius
	_trampoline_anchor_xz = anchor_xz
	_trampoline_entry_planar_vel = entry_planar_vel
	last_velocity = base_velocity
	last_super_mult = super_mult
	_configure_trampoline_profile(
		base_velocity,
		super_mult,
		impact_velocity,
		powered,
		absorb_only,
		pump_tier
	)

	_trampoline_elapsed = 0.0
	compression_progress = 0.0
	_current_compression_depth = 0.0
	_current_prep_load = 0.12
	super_bounce_grace_timer = 0.0
	_trampoline_lift_pending = false

	return true


func committed(support: ParkourStationSupport) -> void:
	var trampoline := support as ParkourStationTrampolineSupport
	if trampoline != null:
		trampoline.set_compression_depth(0.0)
	character.step_external_motion(
		Vector3(_trampoline_anchor_xz.x, _trampoline_pad_top_y, _trampoline_anchor_xz.y),
		Vector3.ZERO,
		character.get_intent_direction(),
		0.12,
		true
	)


func _clamp_anchor_xz(point: Vector2, center: Vector2, max_radius: float) -> Vector2:
	var offset := point - center
	if offset.length() > max_radius:
		offset = offset.normalized() * max_radius
	return center + offset


func _pad_rest_position() -> Vector3:
	return Vector3(_trampoline_anchor_xz.x, _trampoline_pad_top_y, _trampoline_anchor_xz.y)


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
			compression_duration = 0.11
			compression_depth = 0.06
			_trampoline_peak_prep = 0.40
			_trampoline_launch_y = 0.0
		else:
			compression_duration = 0.12
			compression_depth = 0.07
			_trampoline_peak_prep = 0.45
			_trampoline_launch_y = base_velocity * PASSIVE_VELOCITY_RATIO
		return
	match pump_tier:
		1:
			compression_duration = 0.16 + 0.03 * impact_factor
			compression_depth = 0.09
			_trampoline_peak_prep = 0.62
			_trampoline_launch_y = base_velocity * TIER1_VELOCITY_RATIO
		2:
			compression_duration = 0.26 + 0.04 * impact_factor
			compression_depth = 0.15
			_trampoline_peak_prep = 0.82
			_trampoline_launch_y = base_velocity * TIER2_VELOCITY_RATIO
		_:
			compression_duration = 0.38 + 0.05 * impact_factor
			compression_depth = 0.21 + 0.02 * impact_factor
			_trampoline_peak_prep = 1.00
			_trampoline_launch_y = base_velocity * super_mult


func _is_standing_on_trampoline(registry: ParkourStationRegistry) -> bool:
	if not is_instance_valid(character) or not character.is_on_floor():
		return false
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
