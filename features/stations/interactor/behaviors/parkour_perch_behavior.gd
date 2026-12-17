class_name ParkourPerchBehavior
extends ParkourStationBehavior

## Per-actor pole attraction, perch and hop lifecycle.

enum Phase { NONE, ATTRACTING, PERCHING, HOPPING }

const COOLDOWN_SECONDS := 0.35
const RELEASE_COOLDOWN_SECONDS := 0.16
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

const IDLE := &"idle"
const ATTRACT := &"attracting"
const PERCH := &"perching"
const HOP := &"hopping"
const START_ATTRACT := &"start_attract"
const START_PERCH := &"start_perch"
const START_HOP := &"start_hop"
const ARRIVE := &"arrive"
const FINISH := &"finish"


class PhaseEvent extends ShFsmEvent:
	var control_active: bool
	var target_valid: bool
	var arrived: bool
	var reason: StringName

	func _init(key: StringName, control: bool, target: bool, arrival: bool, why: StringName) -> void:
		super(ShFsmEventId.new(key))
		control_active = control
		target_valid = target
		arrived = arrival
		reason = why


class PhaseHooks extends ShFsmHooks:
	func check(guard: StringName, _before: ShFsmSnapshot, event: ShFsmEvent) -> ShFsmDecision:
		var facts := event as PhaseEvent
		if facts == null:
			return ShFsmDecision.reject(&"invalid_phase_event")
		var allowed := false
		match guard:
			&"control_started":
				allowed = facts.control_active
			&"hop_target_valid":
				allowed = facts.control_active and facts.target_valid
			&"arrived":
				allowed = facts.control_active and facts.arrived
			&"finish_requested":
				allowed = facts.reason != &""
			_:
				return null
		return ShFsmDecision.allow() if allowed else ShFsmDecision.reject(&"phase_not_permitted")


static var _definition: ShFsmDefinition
var _machine: ShFsmMachine
var cooldown := 0.0
var hold_time := 0.0
var crunch_load := 0.0
var _perch_top_pos := Vector3.ZERO
var _perch_attract_start := Vector3.ZERO
var _perch_attract_end := Vector3.ZERO
var _perch_attract_alpha := 0.0
var _perch_attract_duration := 0.14
var _perch_attract_lift := 0.12
var _perch_attract_arriving := false
var _pole_hop_start := Vector3.ZERO
var _pole_hop_end := Vector3.ZERO
var _pole_hop_source_ref: WeakRef
var _pole_hop_target_ref: WeakRef
var _pole_hop_alpha := 0.0
var _pole_hop_duration := 0.40
var _pole_hop_arc := 0.65
var _pole_hop_arriving := false
var _perch_last_vel_hint := Vector3.ZERO
var _perch_pose_facing := Vector3.FORWARD
var _perch_pose_support_id := 0

var phase: Phase:
	get:
		match _machine.current_state().key:
			ATTRACT: return Phase.ATTRACTING
			PERCH: return Phase.PERCHING
			HOP: return Phase.HOPPING
		return Phase.NONE


func _init() -> void:
	if _definition == null:
		var builder := ShFsmBuilder.new()
		for key: StringName in [IDLE, ATTRACT, PERCH, HOP]:
			builder.add_state(ShFsmStateId.new(key))
		for key: StringName in [START_ATTRACT, START_PERCH, START_HOP, ARRIVE, FINISH]:
			builder.add_event(ShFsmEventId.new(key))
		for edge: Array in [
			[IDLE, START_ATTRACT, ATTRACT, &"control_started"],
			[IDLE, START_PERCH, PERCH, &"control_started"],
			[PERCH, START_HOP, HOP, &"hop_target_valid"],
			[ATTRACT, ARRIVE, PERCH, &"arrived"],
			[HOP, ARRIVE, PERCH, &"arrived"],
			[ATTRACT, FINISH, IDLE, &"finish_requested"],
			[PERCH, FINISH, IDLE, &"finish_requested"],
			[HOP, FINISH, IDLE, &"finish_requested"],
		]:
			builder.add_transition(ShFsmTransition.new(
				StringName("%s_%s" % [edge[0], edge[1]]), ShFsmStateId.new(edge[0]),
				ShFsmEventId.new(edge[1]), ShFsmStateId.new(edge[2]), [edge[3]]
			))
		var built := builder.build(ShFsmStateId.new(IDLE))
		assert(built.definition != null, str(built.errors))
		_definition = built.definition
	_machine = ShFsmMachine.new(_definition, PhaseHooks.new())
	_machine.start()


func _transition(event: StringName, target_valid := false, arrived := false, reason: StringName = &"") -> bool:
	var control := is_instance_valid(character) and character.is_external_control_active()
	return _machine.send(PhaseEvent.new(event, control, target_valid, arrived, reason)).accepted


func movement_mode() -> StringName:
	match phase:
		Phase.ATTRACTING: return &"PoleAttract"
		Phase.PERCHING: return &"PolePerch"
		Phase.HOPPING: return &"PoleHop"
	return &"Locomotion"


func tick_cooldown(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)


func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	if offer == null or offer.contact == null:
		return ParkourStationEntryResult.reject(&"invalid_offer")
	var support := offer.support as ParkourStationPerchSupport
	if support == null:
		return ParkourStationEntryResult.reject(&"invalid_support")
	if not is_hold_pressed():
		return ParkourStationEntryResult.reject(&"hold_not_pressed")
	if cooldown > 0.0:
		return ParkourStationEntryResult.reject(&"cooldown")
	var target := support.get_perch_attachment_world()
	if not target.is_finite():
		return ParkourStationEntryResult.reject(&"invalid_support")
	if offer.contact.opportunity == ParkourStationContact.Opportunity.LANDING:
		if not offer.contact.was_on_floor and offer.contact.impact_velocity > PERCH_MAX_IMPACT_VELOCITY:
			return ParkourStationEntryResult.reject(&"impact_too_fast")
		if character.velocity.y > PERCH_MAX_IMPACT_VELOCITY:
			return ParkourStationEntryResult.reject(&"moving_up")
		var cap := offer.source as ParkourPerchCapability
		if cap != null and cap.make_landing_offer(offer.contact) == null:
			return ParkourStationEntryResult.reject(&"invalid_contact")
		if not interactor.traversal_segment_clear(character.global_position, target):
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
		if not interactor.traversal_path_clear(_perch_attract_position.bind(character.global_position, target, lift)):
			return ParkourStationEntryResult.reject(&"blocked")
		return ParkourStationEntryResult.accept()
	return ParkourStationEntryResult.reject(&"wrong_contact")


func can_enter(offer: ParkourStationOffer) -> bool:
	return offer != null and offer.contact != null and offer.support is ParkourStationPerchSupport \
		and is_instance_valid(character) and offer.support.get_perch_attachment_world().is_finite()


func enter(offer: ParkourStationOffer) -> bool:
	if not can_enter(offer) or phase != Phase.NONE:
		return false
	var support := offer.support as ParkourStationPerchSupport
	var target := support.get_perch_attachment_world()
	var attracting := offer.contact.opportunity == ParkourStationContact.Opportunity.AIRBORNE_GRAB
	var start := character.global_position
	var lift := _perch_attract_arc_lift(start, target)
	if attracting:
		if not interactor.traversal_path_clear(_perch_attract_position.bind(start, target, lift)):
			return false
	elif not interactor.traversal_segment_clear(start, target):
		return false
	if not character.begin_external_control(not attracting, target if not attracting else Vector3.INF):
		return false
	if not _transition(START_ATTRACT if attracting else START_PERCH):
		character.end_external_control()
		return false
	_perch_top_pos = target
	hold_time = 0.0
	crunch_load = 0.0 if attracting else _perch_crouch_load_at(0.0)
	_perch_last_vel_hint = Vector3.ZERO
	if attracting:
		_perch_attract_start = start
		_perch_attract_end = target
		_perch_attract_alpha = 0.0
		_perch_attract_lift = lift
		_perch_attract_duration = clampf(start.distance_to(target) / PERCH_ATTRACT_SPEED,
			PERCH_ATTRACT_MIN_DURATION, PERCH_ATTRACT_MAX_DURATION)
		_perch_attract_arriving = false
	return true


func committed(support: ParkourStationSupport) -> void:
	if phase == Phase.ATTRACTING:
		var step_dt: float = interactor.get_physics_process_delta_time()
		_step_perch_attract_curve(step_dt if step_dt > 0.0 else 1.0 / 60.0)
	else:
		_acquire_perch_pose_targets(support as ParkourStationPerchSupport)
		character.step_external_motion(_perch_top_pos, Vector3.ZERO, Vector3.ZERO, crunch_load, true)


func try_airborne_entry(registry: ParkourStationRegistry) -> bool:
	if is_instance_valid(character) and not character.is_on_floor() and cooldown <= 0.0 \
		and is_hold_pressed():
		return _try_attract_midair_perch(registry)
	return false


func update(delta: float, raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationPerchSupport
	if phase == Phase.HOPPING:
		_update_pole_hop(delta)
		return
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() or (capability != null and not capability.enabled):
		cooldown = COOLDOWN_SECONDS
		request_release(&"support_lost")
		return
	if not is_hold_pressed():
		cooldown = RELEASE_COOLDOWN_SECONDS
		request_release(&"released")
		return
	if phase == Phase.ATTRACTING:
		_update_perch_attracting(delta, support)
	elif phase == Phase.PERCHING:
		_update_pole_perch(delta, support)


func exit(reason: StringName, _support: ParkourStationSupport) -> void:
	var position := _perch_top_pos if phase == Phase.PERCHING else Vector3.INF
	var velocity := Vector3.ZERO
	if reason == &"support_lost":
		velocity = Vector3.DOWN * 1.5
		position = Vector3.INF
	elif reason == &"blocked":
		velocity = Vector3.DOWN
		position = Vector3.INF
	elif reason == &"released" and (phase == Phase.HOPPING or phase == Phase.ATTRACTING):
		velocity = _perch_last_vel_hint
		position = Vector3.INF
	_clear_runtime(reason)
	if is_instance_valid(character) and character.is_external_control_active() and reason != &"reset":
		character.end_external_control(velocity, position)


func reset() -> void:
	cooldown = 0.0
	_clear_runtime(&"reset")


func _clear_runtime(reason: StringName) -> void:
	if phase != Phase.NONE and not _transition(FINISH, false, false, reason):
		_machine = ShFsmMachine.new(_definition, PhaseHooks.new())
		_machine.start()
	hold_time = 0.0
	crunch_load = 0.0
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


func _try_attract_midair_perch(registry: ParkourStationRegistry) -> bool:
	if not is_instance_valid(character) or character.is_on_floor():
		return false
	if character.velocity.y > PERCH_ATTRACT_MAX_UPWARD_SPEED:
		return false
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
		travel_dir = interactor.actor_planar_forward()
	var contact := interactor.capture_station_contact(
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
		if not interactor.traversal_path_clear(_perch_attract_position.bind(character.global_position, target, lift)):
			continue
		var to_target := target - character.global_position
		var horiz := Vector3(to_target.x, 0.0, to_target.z)
		var horiz_dist := horiz.length()
		var align := travel_dir.dot(horiz.normalized()) if horiz_dist > 0.05 else 1.0
		var score := align * 1.5 - horiz_dist * 1.8 - absf(to_target.y) * 0.5
		var offer := support.make_offer(contact, target, score)
		if offer != null:
			offers.append(offer)
	var winner := interactor.choose_station_offer(offers)
	return interactor.request_station_entry(winner).accepted if winner != null else false


func _update_perch_attracting(delta: float, support: ParkourStationPerchSupport) -> void:
	_perch_attract_end = support.get_perch_attachment_world()
	_perch_top_pos = _perch_attract_end
	if _perch_attract_arriving:
		if not _transition(ARRIVE, false, _perch_attract_arriving):
			request_release(&"transition_failed")
			return
		_perch_attract_arriving = false
		hold_time = 0.0
		crunch_load = _perch_crouch_load_at(0.0)
		_perch_last_vel_hint = Vector3.ZERO
		_acquire_perch_pose_targets(support)
		character.step_external_motion(_perch_top_pos, Vector3.ZERO, Vector3.ZERO, crunch_load, true)
		return
	_step_perch_attract_curve(delta)


func _update_pole_perch(delta: float, support: ParkourStationPerchSupport) -> void:
	_perch_top_pos = support.get_perch_attachment_world()
	hold_time += delta
	crunch_load = _perch_crouch_load_at(hold_time)
	if character.was_jump_pressed_last_tick():
		_jump_or_hop_off_pole(support, delta)
		return
	var intent := character.get_intent_direction()
	var facing_dir := intent.normalized() if intent.length() > PERCH_AIM_INPUT_THRESHOLD else Vector3.ZERO
	character.step_external_motion(_perch_top_pos, Vector3.ZERO, facing_dir, crunch_load, true)
	_update_perch_pose_targets(support)


func _jump_or_hop_off_pole(support: ParkourStationPerchSupport, delta: float) -> void:
	var aim_dir := _resolve_perch_aim_direction()
	var best_perch: ParkourStationPerchSupport
	if is_instance_valid(support) and support.is_available() and support.can_hop_from():
		best_perch = _find_best_pole_target(support, aim_dir)
	if best_perch != null:
		interactor.contacts.release_all()
		if not _transition(START_HOP, is_instance_valid(best_perch) and best_perch.is_available()):
			request_release(&"transition_failed")
			return
		crunch_load = 0.0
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
	cooldown = COOLDOWN_SECONDS
	character.launch(launch_vel, _perch_top_pos)
	request_release(&"jumped")


func _step_perch_attract_curve(delta: float) -> void:
	_perch_attract_alpha = minf(1.0, _perch_attract_alpha + delta / maxf(0.04, _perch_attract_duration))
	var next_pos := _perch_attract_position(
		_perch_attract_alpha, _perch_attract_start, _perch_attract_end, _perch_attract_lift
	)
	if not interactor.traversal_segment_clear(character.global_position, next_pos):
		cooldown = COOLDOWN_SECONDS
		request_release(&"blocked")
		return
	var vel_hint := (next_pos - character.global_position) / maxf(delta, 0.001)
	_perch_last_vel_hint = vel_hint
	var facing_dir := interactor.planar_direction(_perch_attract_end - _perch_attract_start)
	character.step_external_motion(next_pos, vel_hint, facing_dir, 0.0, false)
	if _perch_attract_alpha >= 1.0:
		_perch_attract_arriving = true


func _step_pole_hop_arc(delta: float) -> void:
	_pole_hop_alpha = minf(1.0, _pole_hop_alpha + delta / maxf(0.12, _pole_hop_duration))
	var next_pos := _pole_hop_position(_pole_hop_alpha, _pole_hop_start, _pole_hop_end, _pole_hop_arc)
	if not interactor.traversal_segment_clear(character.global_position, next_pos):
		cooldown = COOLDOWN_SECONDS
		request_release(&"blocked")
		return
	var vel_hint := (next_pos - character.global_position) / maxf(delta, 0.001)
	_perch_last_vel_hint = vel_hint
	var facing_dir := interactor.planar_direction(_pole_hop_end - _pole_hop_start)
	character.step_external_motion(next_pos, vel_hint, facing_dir, 0.0, false)
	if _pole_hop_alpha >= 1.0:
		_pole_hop_arriving = true


func _find_best_pole_target(
	active_perch: ParkourStationPerchSupport,
	aim_dir: Vector3
) -> ParkourStationPerchSupport:
	var registry := interactor.get_station_registry()
	if registry == null:
		return null
	var contact := interactor.capture_station_contact(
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
		if not interactor.traversal_path_clear(_pole_hop_position.bind(character.global_position, top, arc)):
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
	return interactor.actor_planar_forward()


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



var _left_shift_key_down := false
var _gamepad_perch_hold_down := false
var _touch_perch_hold_down := false
var _perch_hold_override := false
var _has_perch_hold_override := false


func handle_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if (key_event.physical_keycode == KEY_SHIFT or key_event.keycode == KEY_SHIFT) \
			and key_event.location == KEY_LOCATION_LEFT:
			_left_shift_key_down = key_event.pressed
	elif event is InputEventJoypadButton:
		var button_event := event as InputEventJoypadButton
		if button_event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			_gamepad_perch_hold_down = button_event.pressed


func is_hold_pressed() -> bool:
	if _has_perch_hold_override:
		return _perch_hold_override
	return _left_shift_key_down or _gamepad_perch_hold_down or _touch_perch_hold_down


func is_left_shift_pressed() -> bool:
	return _left_shift_key_down


func set_touch_hold(held: bool) -> void:
	_touch_perch_hold_down = held


func set_hold_override(held: bool) -> void:
	_has_perch_hold_override = true
	_perch_hold_override = held


func clear_hold_override() -> void:
	_has_perch_hold_override = false
	_perch_hold_override = false


func clear_hold_inputs() -> void:
	_left_shift_key_down = false
	_gamepad_perch_hold_down = false
	_touch_perch_hold_down = false


func _update_pole_hop(delta: float) -> void:
	if not is_hold_pressed():
		cooldown = RELEASE_COOLDOWN_SECONDS
		request_release(&"released")
		return
	var source := _resolve_perch_ref(_pole_hop_source_ref)
	var target := _resolve_perch_ref(_pole_hop_target_ref)
	var source_cap := source as ParkourStationCapability
	var target_cap := target as ParkourStationCapability
	if source == null or not source.is_available() or not source.can_hop_from() \
		or (source_cap != null and not source_cap.enabled) \
		or target == null or not target.is_available() or not target.can_hop_to() \
		or (target_cap != null and not target_cap.enabled):
		cooldown = COOLDOWN_SECONDS
		request_release(&"support_lost")
		return
	_pole_hop_end = target.get_perch_attachment_world()
	if _pole_hop_arriving:
		if not interactor.swap_active_support(target):
			return
		if not _transition(ARRIVE, false, true):
			request_release(&"transition_failed")
			return
		_perch_top_pos = _pole_hop_end
		hold_time = 0.0
		crunch_load = _perch_crouch_load_at(0.0)
		_pole_hop_source_ref = null
		_pole_hop_target_ref = null
		_pole_hop_arriving = false
		_perch_last_vel_hint = Vector3.ZERO
		_acquire_perch_pose_targets(target)
		character.step_external_motion(_perch_top_pos, Vector3.ZERO, Vector3.ZERO, crunch_load, true)
		interactor.notify_support_entered(target)
		return
	_step_pole_hop_arc(delta)


func _acquire_perch_pose_targets(support: ParkourStationPerchSupport) -> void:
	interactor.contacts.release_all()
	if support == null or interactor.get_pose_receiver() == null:
		return
	var support_node := _resolve_perch_pose_support_node(support)
	if support_node == null:
		return
	var forward: Vector3 = interactor.actor_planar_forward()
	var locals := _build_perch_foot_locals(support, support_node, forward)
	for slot: StringName in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
		interactor.contacts.set_target(slot, support_node, locals[slot] as Transform3D)
	_perch_pose_facing = forward
	_perch_pose_support_id = support_node.get_instance_id()


func _update_perch_pose_targets(support: ParkourStationPerchSupport) -> void:
	if interactor.get_pose_receiver() == null or support == null:
		return
	var support_node := _resolve_perch_pose_support_node(support)
	if support_node == null:
		return
	if support_node.get_instance_id() != _perch_pose_support_id \
		or not interactor.contacts.owns(ShSupportTarget.SLOT_LEFT_FOOT, support_node) \
		or not interactor.contacts.owns(ShSupportTarget.SLOT_RIGHT_FOOT, support_node):
		_acquire_perch_pose_targets(support)
		return
	var forward: Vector3 = interactor.actor_planar_forward()
	if forward.dot(_perch_pose_facing) >= 0.9999:
		return
	var locals := _build_perch_foot_locals(support, support_node, forward)
	for slot: StringName in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
		interactor.contacts.set_target(slot, support_node, locals[slot] as Transform3D)
	_perch_pose_facing = forward
