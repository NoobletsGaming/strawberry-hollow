class_name ParkourSwingBehavior
extends ParkourStationBehavior

## Per-actor swing grip and airborne release presentation.

const SWING_HANG_CAPSULE_HEIGHT := 0.92
const SWING_MAX_ENTRY_DISTANCE := 1.15
const SWING_COOLDOWN_SECONDS := 0.45
const SWING_ENTRY_BLEND_DURATION := 0.08
const SWING_STEER_DEG_PER_SEC := 55.0
const SWING_PUMP_ANIM_THRESHOLD := 0.25
const SWING_BACKFLIP_DURATION := 0.78
const SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE := 0.22
const Solver := preload("res://features/stations/movement/parkour_swing_solver.gd")

const IDLE := &"idle"
const GRIP := &"gripping"
const FLIP := &"flipping"
const ENTER := &"enter"
const RELEASE := &"release"
const START_FLIP := &"start_flip"
const FINISH_FLIP := &"finish_flip"

class PhaseEvent extends ShFsmEvent:
	var control_active: bool
	var support_valid: bool
	var reason: StringName

	func _init(key: StringName, control: bool, support: bool, why: StringName) -> void:
		super(ShFsmEventId.new(key))
		control_active = control
		support_valid = support
		reason = why


class PhaseHooks extends ShFsmHooks:
	func check(guard: StringName, _before: ShFsmSnapshot, event: ShFsmEvent) -> ShFsmDecision:
		var facts := event as PhaseEvent
		if facts == null:
			return ShFsmDecision.reject(&"invalid_phase_event")
		var allowed := false
		match guard:
			&"grip_acquired":
				allowed = facts.control_active and facts.support_valid
			&"grip_released":
				allowed = facts.reason != &""
			&"flip_launched":
				allowed = facts.reason == &"backflip" and not facts.control_active
			&"flip_ended":
				allowed = facts.reason != &""
			_:
				return null
		return ShFsmDecision.allow() if allowed else ShFsmDecision.reject(&"phase_not_permitted")


static var _definition: ShFsmDefinition
var _machine: ShFsmMachine
var swing_cooldown := 0.0
var swing_angle := 0.0
var swing_angular_velocity := 0.0
var last_swing_release_kind: StringName = &""
var swing_backflip_progress := -1.0
var swing_backflip_active: bool:
	get:
		return _machine.current_state().key == FLIP
var _swing_anchor := Vector3.ZERO
var _swing_length := 2.4
var _swing_max_angle := deg_to_rad(56.0)
var _swing_pump_accel := 3.4
var _swing_launch_boost_up := 2.6
var _swing_plane_fwd := Vector3.FORWARD
var _swing_time := 0.0
var _swing_entry_offset := Vector3.ZERO
var _entry_connector := Vector3.ZERO
var _swing_lean := 0.0
var _flip_source: WeakRef
var _backflip_elapsed := 0.0
var _backflip_release_pitch := 0.0
var _backflip_target_pitch := 0.0
var _backflip_initial_turn_slope := 0.0


func _init() -> void:
	if _definition == null:
		var builder := ShFsmBuilder.new()
		for key: StringName in [IDLE, GRIP, FLIP]:
			builder.add_state(ShFsmStateId.new(key))
		for key: StringName in [ENTER, RELEASE, START_FLIP, FINISH_FLIP]:
			builder.add_event(ShFsmEventId.new(key))
		for edge: Array in [
			[IDLE, ENTER, GRIP, &"grip_acquired"], [GRIP, RELEASE, IDLE, &"grip_released"],
			[IDLE, START_FLIP, FLIP, &"flip_launched"], [FLIP, FINISH_FLIP, IDLE, &"flip_ended"],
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


func _transition(event: StringName, support_valid := false, reason: StringName = &"") -> bool:
	var control := is_instance_valid(character) and character.is_external_control_active()
	return _machine.send(PhaseEvent.new(event, control, support_valid, reason)).accepted


func bind_lifecycle(owner: Node) -> bool:
	if not super.bind_lifecycle(owner):
		return false
	if owner.has_signal(&"station_entered") and not owner.is_connected(&"station_entered", _on_station_entered):
		owner.connect(&"station_entered", _on_station_entered)
	return true


func _on_station_entered(mode: ParkourStationOffer.Mode, _support: ParkourStationSupport) -> void:
	if swing_backflip_active and mode != ParkourStationOffer.Mode.ROPE_SWING:
		_clear_swing_backflip()


func movement_mode() -> StringName:
	return &"RopeSwing" if _machine.current_state().key == GRIP else &"Locomotion"


func tick_cooldown(delta: float) -> void:
	swing_cooldown = maxf(0.0, swing_cooldown - delta)


func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	if offer == null or offer.contact == null:
		return ParkourStationEntryResult.reject(&"invalid_offer")
	var support := offer.support as ParkourStationSwingSupport
	if support == null:
		return ParkourStationEntryResult.reject(&"invalid_support")
	if swing_backflip_active and _flip_source != null and _flip_source.get_ref() == support:
		return ParkourStationEntryResult.reject(&"flip_in_progress")
	if not interactor.is_grip_hold_pressed():
		return ParkourStationEntryResult.reject(&"hold_not_pressed")
	if swing_cooldown > 0.0 or support.is_swing_occupied():
		return ParkourStationEntryResult.reject(&"cooldown_or_occupied")
	if offer.contact.opportunity != ParkourStationContact.Opportunity.AIRBORNE_GRAB:
		return ParkourStationEntryResult.reject(&"wrong_contact")
	var plan := support.make_swing_entry_plan(offer.contact, SWING_MAX_ENTRY_DISTANCE)
	if not plan.valid:
		return ParkourStationEntryResult.reject(&"invalid_contact")
	if not interactor.traversal_segment_clear(character.global_position, plan.target_feet, [], SWING_HANG_CAPSULE_HEIGHT):
		return ParkourStationEntryResult.reject(&"blocked")
	return ParkourStationEntryResult.accept()


func can_enter(offer: ParkourStationOffer) -> bool:
	return offer != null and offer.contact != null and offer.support is ParkourStationSwingSupport \
		and is_instance_valid(character)


func enter(offer: ParkourStationOffer) -> bool:
	if offer == null or offer.contact == null or not is_instance_valid(character):
		return false
	var support := offer.support as ParkourStationSwingSupport
	if support == null:
		return false
	var plan := support.make_swing_entry_plan(offer.contact, SWING_MAX_ENTRY_DISTANCE)
	if not plan.valid or not interactor.traversal_segment_clear(character.global_position, plan.target_feet, [], SWING_HANG_CAPSULE_HEIGHT):
		return false
	if not character.begin_external_control(false, Vector3.INF, SWING_HANG_CAPSULE_HEIGHT):
		return false
	if swing_backflip_active:
		_clear_swing_backflip()
	if not _transition(ENTER, plan.valid):
		character.end_external_control()
		return false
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
	_entry_connector = plan.connector
	_swing_lean = swing_angle + 0.42
	last_swing_release_kind = &""
	return true


func committed(raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationSwingSupport
	support.set_swing_ridden(true)
	support.set_swing_ridden_pose(_entry_connector, _swing_plane_fwd)
	var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
	character.step_external_motion(character.global_position, tangent * (swing_angular_velocity * _swing_length), _swing_plane_fwd, 0.0, false)
	interactor.set_swing_presentation(&"rope_swing", _swing_lean, _swing_pump_sample())
	_update_swing_pose_targets(support)


func update(delta: float, raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationSwingSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() \
		or (capability != null and not capability.enabled):
		swing_cooldown = SWING_COOLDOWN_SECONDS
		last_swing_release_kind = &"support_lost"
		request_release(&"support_lost")
		return
	if character.was_jump_pressed_last_tick():
		_jump_off_rope_swing()
		return
	if character.was_slide_pressed_last_tick():
		_drop_from_rope_swing()
		return

	var wish := character.get_intent_direction()
	var pump_in := clampf(wish.dot(_swing_plane_fwd), -1.0, 1.0)
	var plane_right := _swing_plane_fwd.cross(Vector3.UP).normalized()
	var steer_in := clampf(wish.dot(plane_right), -1.0, 1.0)
	_swing_plane_fwd = _swing_plane_fwd.rotated(
		Vector3.UP, deg_to_rad(-steer_in * SWING_STEER_DEG_PER_SEC * delta)
	).normalized()

	var res := Solver.advance(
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
	var target_feet := Solver.feet_at(_swing_plane_fwd, knot, _swing_lean)
	if entering:
		target_feet = character.global_position.lerp(target_feet, 1.0 - exp(-32.0 * delta))
	if not interactor.traversal_segment_clear(character.global_position, target_feet, [], SWING_HANG_CAPSULE_HEIGHT):
		swing_cooldown = SWING_COOLDOWN_SECONDS
		last_swing_release_kind = &"blocked"
		request_release(&"blocked")
		return

	var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
	var lin_vel := tangent * (swing_angular_velocity * _swing_length)
	support.set_swing_ridden_pose(knot, _swing_plane_fwd)
	character.step_external_motion(target_feet, lin_vel, _swing_plane_fwd, 0.0, false)

	var swing_anim := &"rope_swing_fwd" if pump_in > SWING_PUMP_ANIM_THRESHOLD \
		else (&"rope_swing_back" if pump_in < -SWING_PUMP_ANIM_THRESHOLD else &"rope_swing")
	interactor.set_swing_presentation(swing_anim, _swing_lean, _swing_pump_sample())
	_update_swing_pose_targets(support)


func _jump_off_rope_swing() -> void:
	# Jump launches a tangent backflip.
	var source := interactor.get_active_support()
	var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
	var lin_vel := tangent * (swing_angular_velocity * _swing_length)
	lin_vel.y = maxf(lin_vel.y, _swing_launch_boost_up)
	var release_lean := _swing_lean
	var release_ang_vel := swing_angular_velocity
	swing_cooldown = SWING_COOLDOWN_SECONDS
	last_swing_release_kind = &"backflip"
	character.launch(lin_vel)
	request_release(&"jumped")
	if is_instance_valid(character) and interactor != null and not interactor.has_active_station() \
		and last_swing_release_kind == &"backflip":
		_start_swing_backflip(release_lean, release_ang_vel)
		if swing_backflip_active and is_instance_valid(source):
			_flip_source = weakref(source)



func _drop_from_rope_swing() -> void:
	swing_cooldown = SWING_COOLDOWN_SECONDS
	last_swing_release_kind = &"dropped"
	request_release(&"dropped")



func _swing_pump_sample() -> Vector2:
	var angle_unit := clampf(swing_angle / maxf(_swing_max_angle, 0.1), -1.0, 1.0)
	var natural_frequency := sqrt(9.8 / maxf(_swing_length, 0.8))
	var peak_speed := maxf(0.35, natural_frequency * maxf(_swing_max_angle, 0.25))
	var speed_unit := clampf(swing_angular_velocity / peak_speed, -1.0, 1.0)
	return Vector2(angle_unit, speed_unit)


func _start_swing_backflip(release_pitch: float, release_ang_vel: float) -> void:
	if not _transition(START_FLIP, false, &"backflip"):
		return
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
	interactor.set_aerial_flip_presentation(true, _backflip_release_pitch, 0.0, pivot_h)


func after_motion(delta: float) -> void:
	if not swing_backflip_active:
		return
	if interactor.get_movement_mode() != &"Locomotion" or not is_instance_valid(character) \
		or character.is_on_floor():
		_clear_swing_backflip()
		return
	_backflip_elapsed += delta
	swing_backflip_progress = clampf(_backflip_elapsed / SWING_BACKFLIP_DURATION, 0.0, 1.0)
	var turn_t := _swing_backflip_turn_progress(swing_backflip_progress, _backflip_initial_turn_slope)
	var pitch := lerpf(_backflip_release_pitch, _backflip_target_pitch, turn_t)
	var pivot_h := character.get_standing_capsule_height() * 0.5
	interactor.set_aerial_flip_presentation(true, pitch, swing_backflip_progress, pivot_h)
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
	_flip_source = null
	if swing_backflip_active and not _transition(FINISH_FLIP, false, &"cancelled_or_finished"):
		_machine = ShFsmMachine.new(_definition, PhaseHooks.new())
		_machine.start()
	swing_backflip_progress = -1.0
	_backflip_elapsed = 0.0
	_backflip_release_pitch = 0.0
	_backflip_target_pitch = 0.0
	_backflip_initial_turn_slope = 0.0
	if interactor != null:
		interactor.set_aerial_flip_presentation(false)


func _update_swing_pose_targets(support: ParkourStationSwingSupport) -> void:
	if support == null:
		return
	var support_node := support.get_swing_handle_node()
	if not is_instance_valid(support_node) or not support_node.is_inside_tree():
		support_node = support
	if not is_instance_valid(support_node) or not support_node.is_inside_tree():
		return

	var station_contacts := interactor.contacts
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


func exit(reason: StringName, raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationSwingSupport
	var velocity := Vector3.ZERO
	if reason == &"support_lost":
		velocity = Vector3.DOWN * 1.5
	elif reason == &"blocked":
		velocity = Vector3.DOWN
	elif reason == &"dropped":
		var tangent := _swing_plane_fwd * cos(swing_angle) + Vector3.UP * sin(swing_angle)
		var linear_velocity := tangent * (swing_angular_velocity * _swing_length)
		velocity = Vector3(linear_velocity.x, minf(linear_velocity.y, 0.0), linear_velocity.z)
	if _machine.current_state().key == GRIP:
		if not _transition(RELEASE, false, reason):
			_machine = ShFsmMachine.new(_definition, PhaseHooks.new())
			_machine.start()
	_reset_swing_runtime_state()
	interactor.set_swing_presentation(&"")
	if reason != &"jumped" and reason != &"dropped":
		_clear_swing_backflip()
	if support != null and is_instance_valid(support):
		support.set_swing_ridden(false)
	if is_instance_valid(character) and character.is_external_control_active() and reason != &"reset":
		character.end_external_control(velocity, Vector3.INF)


func reset() -> void:
	swing_cooldown = 0.0
	last_swing_release_kind = &""
	_reset_swing_runtime_state()
	_clear_swing_backflip()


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
	_entry_connector = Vector3.ZERO
	_swing_lean = 0.0
