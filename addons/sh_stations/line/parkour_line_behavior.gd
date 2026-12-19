class_name ParkourLineBehavior
extends ParkourStationBehavior

## Shared zip and sloth line rules. Each actor owns its ride and phase machine.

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

const IDLE := &"idle"
const SETTLING := &"settling"
const TRAVEL := &"travel"
const ATTACH := &"attach"
const SETTLE := &"settle"
const RELEASE := &"release"

class RideEvent extends ShFsmEvent:
	var motor_active: bool
	var elapsed: float
	var duration: float
	var reason: StringName

	func _init(key: StringName, active: bool, time: float, length: float, why: StringName) -> void:
		super(ShFsmEventId.new(key))
		motor_active = active
		elapsed = time
		duration = length
		reason = why

class RideHooks extends ShFsmHooks:
	func check(guard: StringName, _before: ShFsmSnapshot, event: ShFsmEvent) -> ShFsmDecision:
		var ride := event as RideEvent
		if ride == null:
			return ShFsmDecision.reject(&"invalid_ride_event")
		var allowed := false
		match guard:
			&"motor_active": allowed = ride.motor_active
			&"settled": allowed = ride.motor_active and ride.elapsed >= ride.duration
			&"has_reason": allowed = ride.reason != &""
			_: return null
		return ShFsmDecision.allow() if allowed else ShFsmDecision.reject(&"ride_guard_failed")

static var _definition: ShFsmDefinition
var _machine: ShFsmMachine
var cooldown := 0.0
var progress := 0.0
var distance := 0.0
var length := 0.0
var zip_speed := 0.0
var zip_swing_amount := 0.0
var _is_zip := false
var _facing_sign := 1.0
var _time := 0.0
var _zip_min := 3.8
var _zip_max := 7.4
var _crawl_phase := 0.0
var _entry_offset := Vector3.ZERO
var _attached := false


func _init() -> void:
	if _definition == null:
		var builder := ShFsmBuilder.new()
		for key: StringName in [IDLE, SETTLING, TRAVEL]:
			builder.add_state(ShFsmStateId.new(key))
		for key: StringName in [ATTACH, SETTLE, RELEASE]:
			builder.add_event(ShFsmEventId.new(key))
		for edge: Array in [
			[IDLE, ATTACH, SETTLING, &"motor_active"],
			[SETTLING, SETTLE, TRAVEL, &"settled"],
			[SETTLING, RELEASE, IDLE, &"has_reason"],
			[TRAVEL, RELEASE, IDLE, &"has_reason"],
		]:
			builder.add_transition(ShFsmTransition.new(
				StringName("%s_%s" % [edge[0], edge[1]]), ShFsmStateId.new(edge[0]),
				ShFsmEventId.new(edge[1]), ShFsmStateId.new(edge[2]), [edge[3]]
			))
		var built := builder.build(ShFsmStateId.new(IDLE))
		assert(built.definition != null, str(built.errors))
		_definition = built.definition
	_machine = ShFsmMachine.new(_definition, RideHooks.new())
	_machine.start()


func _send(key: StringName, reason: StringName = &"") -> bool:
	var active := is_instance_valid(character) and character.is_external_control_active()
	var duration := ZIP_ENTRY_SETTLE_DURATION if _is_zip else SLOTH_ENTRY_SETTLE_DURATION
	return _machine.send(RideEvent.new(key, active, _time, duration, reason)).accepted


func movement_mode() -> StringName:
	return &"ZipLine" if _is_zip else &"RopeLine"


func tick_cooldown(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)


func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	if offer == null or offer.contact == null or not is_instance_valid(character):
		return ParkourStationEntryResult.reject(&"invalid_offer")
	var support := offer.support as ParkourStationLineSupport
	if support == null:
		return ParkourStationEntryResult.reject(&"invalid_support")
	if cooldown > 0.0 or support.is_line_occupied():
		return ParkourStationEntryResult.reject(&"cooldown_or_occupied")
	var plan := support.make_line_entry_plan(offer.contact)
	if not plan.valid:
		return ParkourStationEntryResult.reject(&"invalid_contact")
	if character.global_position.distance_to(plan.target_feet) > LINE_MAX_ENTRY_DISTANCE \
		or not interactor.traversal_segment_clear(character.global_position, plan.target_feet, [], LINE_HANG_CAPSULE_HEIGHT):
		return ParkourStationEntryResult.reject(&"blocked")
	return ParkourStationEntryResult.accept()


func can_enter(offer: ParkourStationOffer) -> bool:
	if offer == null or offer.contact == null or not is_instance_valid(character):
		return false
	var support := offer.support as ParkourStationLineSupport
	if support == null:
		return false
	var plan := support.make_line_entry_plan(offer.contact)
	return plan.valid and character.global_position.distance_to(plan.target_feet) <= LINE_MAX_ENTRY_DISTANCE \
		and interactor.traversal_segment_clear(character.global_position, plan.target_feet, [], LINE_HANG_CAPSULE_HEIGHT)


func enter(offer: ParkourStationOffer) -> bool:
	if offer == null or offer.contact == null:
		return false
	var support := offer.support as ParkourStationLineSupport
	if support == null:
		return false
	var plan := support.make_line_entry_plan(offer.contact)
	if not plan.valid:
		return false
	var entry_speed := Vector2(character.velocity.x, character.velocity.z).length()
	var start_pos := character.global_position
	if not character.begin_external_control(false, Vector3.INF, LINE_HANG_CAPSULE_HEIGHT):
		return false
	_is_zip = offer.mode == ParkourStationOffer.Mode.ZIP_LINE
	length = plan.length
	distance = clampf(plan.progress * length, 0.15, maxf(0.15, length - 0.95)) if _is_zip \
		else clampf(plan.progress * length, 0.28, maxf(0.28, length - 0.28))
	progress = clampf(distance / maxf(length, 0.001), 0.0, 1.0)
	_time = 0.0
	_crawl_phase = 0.0
	_zip_min = plan.speed_limits.x
	_zip_max = plan.speed_limits.y
	zip_speed = clampf(entry_speed, _zip_min, _zip_max)
	zip_swing_amount = 0.0
	var axis: Vector3 = interactor.planar_direction(plan.direction)
	if axis.is_zero_approx():
		axis = interactor.actor_planar_forward()
	_facing_sign = 1.0 if (_is_zip or interactor.actor_planar_forward().dot(axis) >= 0.0) else -1.0
	_entry_offset = start_pos - support.get_line_feet_at(progress, _is_zip)
	if not _send(ATTACH):
		character.end_external_control(Vector3.ZERO)
		_clear_runtime()
		return false
	character.step_external_motion(start_pos, axis * (zip_speed if _is_zip else 0.0), axis * _facing_sign, 0.0, false)
	return true


func committed(raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationLineSupport
	support.notify_rider_attach(progress)
	_attached = true
	interactor.set_hang_presentation(&"zip" if _is_zip else &"sloth", zip_swing_amount)
	_update_line_pose_targets(support, _is_zip)


func update(delta: float, raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationLineSupport
	var capability := support as ParkourStationCapability
	if support == null or not support.is_available() or (capability != null and not capability.enabled):
		cooldown = LINE_COOLDOWN_DROP
		request_release(&"support_lost")
		return
	if character.was_jump_pressed_last_tick():
		if _is_zip:
			_finish_zip_line(support, true)
		else:
			var launch_vel: Vector3 = interactor.actor_planar_forward() * SLOTH_JUMP_FORWARD_SPEED + Vector3.UP * SLOTH_JUMP_UP_SPEED
			cooldown = LINE_COOLDOWN_SLOTH_JUMP
			character.launch(launch_vel)
			request_release(&"jumped")
		return
	if character.was_slide_pressed_last_tick():
		cooldown = LINE_COOLDOWN_DROP
		request_release(&"dropped")
		return
	_time += delta
	_machine.advance(delta)
	var settle_duration := ZIP_ENTRY_SETTLE_DURATION if _is_zip else SLOTH_ENTRY_SETTLE_DURATION
	if _machine.current_state().key == SETTLING and _time >= settle_duration:
		if not _send(SETTLE):
			request_release(&"cancelled")
			return
	if _is_zip:
		_update_zip_line(delta, support)
	else:
		_update_sloth_line(delta, support)


func exit(reason: StringName, raw_support: ParkourStationSupport) -> void:
	var support := raw_support as ParkourStationLineSupport
	var velocity := Vector3.ZERO
	if reason == &"support_lost":
		velocity = Vector3.DOWN * 1.5
	elif reason == &"blocked":
		velocity = Vector3.DOWN
	elif reason == &"dropped" and _is_zip and support != null:
		velocity = interactor.planar_direction(support.get_line_direction()) * zip_speed
	if _attached and is_instance_valid(support):
		support.notify_rider_release()
	if is_instance_valid(character) and character.is_external_control_active() and reason != &"reset":
		character.end_external_control(velocity, Vector3.INF)
	interactor.set_hang_presentation(&"")
	if _machine.current_state().key != IDLE and not _send(RELEASE, reason if reason != &"" else &"cancelled"):
		_machine = ShFsmMachine.new(_definition, RideHooks.new())
		_machine.start()
	_clear_runtime()


func reset() -> void:
	cooldown = 0.0
	_machine = ShFsmMachine.new(_definition, RideHooks.new())
	_machine.start()
	_clear_runtime()


func _clear_runtime() -> void:
	progress = 0.0
	distance = 0.0
	length = 0.0
	zip_speed = 0.0
	zip_swing_amount = 0.0
	_is_zip = false
	_facing_sign = 1.0
	_time = 0.0
	_zip_min = 3.8
	_zip_max = 7.4
	_crawl_phase = 0.0
	_entry_offset = Vector3.ZERO
	_attached = false


func _update_zip_line(delta: float, support: ParkourStationLineSupport) -> void:

	var line_dir := support.get_line_direction()
	var line_xz := interactor.planar_direction(line_dir)
	if line_xz.is_zero_approx():
		line_xz = interactor.actor_planar_forward()
	var slope_accel := maxf(ZIP_MIN_SLOPE_ACCEL, -line_dir.y * character.gravity)
	zip_speed = clampf(zip_speed + slope_accel * delta, _zip_min, _zip_max)
	distance += zip_speed * delta
	progress = clampf(distance / maxf(length, 0.001), 0.0, 1.0)
	if distance >= length - ZIP_END_MARGIN:
		_finish_zip_line(support, false)
		return

	var target_feet := support.get_line_feet_at(progress, true)
	var next_feet := target_feet
	if _machine.current_state().key == SETTLING:
		var entry_t := smoothstep(0.0, 1.0, _time / ZIP_ENTRY_SETTLE_DURATION)
		var catch_dip := Vector3.DOWN * (sin(PI * entry_t) * ZIP_ENTRY_CATCH_DIP)
		next_feet = target_feet + _entry_offset * (1.0 - entry_t) + catch_dip
	if not interactor.traversal_segment_clear(character.global_position, next_feet, [], LINE_HANG_CAPSULE_HEIGHT):
		cooldown = LINE_COOLDOWN_DROP
		request_release(&"blocked")
		return

	support.set_rider_progress(progress)
	zip_swing_amount = _compute_zip_swing_amount(progress)
	character.step_external_motion(next_feet, line_xz * zip_speed, line_xz, 0.0, false)
	interactor.set_hang_presentation(&"zip", zip_swing_amount)
	_update_line_pose_targets(support, true)


func _finish_zip_line(support: ParkourStationLineSupport, jumped_off: bool) -> void:
	var dir := interactor.actor_planar_forward()
	if is_instance_valid(support):
		var line_xz := interactor.planar_direction(support.get_line_direction())
		if not line_xz.is_zero_approx():
			dir = line_xz
	var fwd_mult := ZIP_JUMP_FORWARD_RATIO if jumped_off else ZIP_END_FORWARD_RATIO
	var up_vel := ZIP_JUMP_UP_SPEED if jumped_off else ZIP_END_UP_SPEED
	var launch_vel := Vector3(dir.x * zip_speed * fwd_mult, up_vel, dir.z * zip_speed * fwd_mult)
	cooldown = LINE_COOLDOWN_ZIP_JUMP if jumped_off else LINE_COOLDOWN_ZIP_END
	character.launch(launch_vel, Vector3.INF, 0.0 if jumped_off else 0.22)
	request_release(&"jumped" if jumped_off else &"completed")


func _update_sloth_line(delta: float, support: ParkourStationLineSupport) -> void:
	var line_dir := support.get_line_direction()
	var line_xz := interactor.planar_direction(line_dir)
	if line_xz.is_zero_approx():
		line_xz = interactor.actor_planar_forward()
	var wish := character.get_intent_direction()
	var along := clampf(wish.dot(line_xz), -1.0, 1.0)
	var step_dir := 1.0 if along > SLOTH_INPUT_THRESHOLD else (-1.0 if along < -SLOTH_INPUT_THRESHOLD else 0.0)

	if step_dir != 0.0:
		_facing_sign = step_dir
	distance = clampf(distance + step_dir * SLOTH_CRAWL_SPEED * delta, 0.0, length)
	progress = clampf(distance / maxf(length, 0.001), 0.0, 1.0)

	if distance <= SLOTH_END_MARGIN or distance >= length - SLOTH_END_MARGIN:
		var exit_sign := 1.0 if distance >= length - SLOTH_END_MARGIN else -1.0
		var launch_vel := line_xz * (exit_sign * SLOTH_END_FORWARD_SPEED) + Vector3.UP * SLOTH_END_UP_SPEED
		cooldown = LINE_COOLDOWN_DROP
		character.launch(launch_vel)
		request_release(&"completed")
		return

	var target_feet := support.get_line_feet_at(progress, false)
	var next_feet := target_feet
	if _machine.current_state().key == SETTLING:
		var entry_t := smoothstep(0.0, 1.0, _time / SLOTH_ENTRY_SETTLE_DURATION)
		next_feet = target_feet + _entry_offset * (1.0 - entry_t)
	if not interactor.traversal_segment_clear(character.global_position, next_feet, [], LINE_HANG_CAPSULE_HEIGHT):
		cooldown = LINE_COOLDOWN_DROP
		request_release(&"blocked")
		return

	support.set_rider_progress(progress)
	var face := line_xz * _facing_sign
	var crawling := absf(step_dir) > 0.5
	if crawling:
		_crawl_phase = fposmod(_crawl_phase + (SLOTH_CRAWL_SPEED * delta) / SLOTH_CRAWL_CYCLE_METRES, 1.0)
		interactor.set_hang_presentation(&"crawl", _crawl_phase)
	else:
		interactor.set_hang_presentation(&"sloth")
	character.step_external_motion(next_feet, line_xz * (step_dir * SLOTH_CRAWL_SPEED), face, 0.0, false)
	_update_line_pose_targets(support, false)


func _compute_zip_swing_amount(at_progress: float) -> float:
	var ramp_progress := smoothstep(0.0, ZIP_FULL_SWING_PROGRESS, clampf(at_progress, 0.0, 1.0))
	var ramp_time := smoothstep(0.0, ZIP_ENTRY_SETTLE_DURATION, _time)
	return clampf(ramp_progress * ramp_time, 0.0, 1.0)


func _update_line_pose_targets(support: ParkourStationLineSupport, is_zip: bool) -> void:
	var receiver := interactor.get_pose_receiver()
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
	var station_contacts := interactor.contacts
	var line_xz := interactor.planar_direction(support.get_line_direction())
	if line_xz.is_zero_approx():
		line_xz = interactor.actor_planar_forward()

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
			var local_grip := support.get_pulley_hand_grip_local(side)
			if local_grip.is_finite() and support_node == support.get_pulley_node():
				palm_world = support_node.to_global(local_grip)
			else:
				palm_world = handle_world + right * (side_sign * half_span) + Vector3.UP * 0.03
			# The palms wrap over the handle.
			world_basis = ShTwoBoneIK.basis_from_forward_up(line_xz, Vector3.UP)
			pole_world = (Vector3.DOWN * 0.70 - line_xz * 0.50 + right * (side_sign * 0.35)).normalized()
		else:
			var face := line_xz * _facing_sign
			var right := face.cross(Vector3.UP).normalized()
			var rope_r := support.get_line_rope_radius()
			var crawl_reach := sin(_crawl_phase * TAU) * 0.055 * side_sign if _crawl_phase > 0.0 else 0.0
			var grip_progress := clampf(progress + _facing_sign * (SLOTH_HAND_FORWARD_OFFSET + crawl_reach) \
				/ maxf(length, 0.001), 0.0, 1.0)
			var rope_world := support.get_rope_world_pos_at_t(grip_progress)
			var tangent := (support.get_rope_world_pos_at_t(minf(1.0, grip_progress + 0.001)) \
				- support.get_rope_world_pos_at_t(maxf(0.0, grip_progress - 0.001))).normalized()
			var normal := right * side_sign - Vector3.UP * 0.25
			if not tangent.is_zero_approx():
				normal = normal.slide(tangent)
			normal = normal.normalized()
			palm_world = rope_world + normal * rope_r
			# Keep loaded contacts on the rope during the actor's entry blend.
			world_basis = ShTwoBoneIK.basis_from_forward_up(face, normal)
			pole_world = (Vector3.DOWN * 0.65 - face * 0.45 + right * (side_sign * 0.40)).normalized()

		var local_contact := support_inv * Transform3D(world_basis, palm_world)
		var pole_local := (support_inv.basis * pole_world).normalized()
		station_contacts.set_target(slot, support_node, local_contact, 1.0,
			ShSupportTarget.Intent.LOCKED, pole_local)
