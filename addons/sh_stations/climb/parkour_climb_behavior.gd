class_name ParkourClimbBehavior
extends ParkourStationBehavior

## Per-actor climb-wall lifecycle: catch a hold from the air, hang and shimmy
## along it (its ends stop the shimmy), hop up, down or sideways to another hold
## in reach, and climb out onto a top-out hold.
##
## Controls while hanging: Left/Right shimmies. Jump with Up (or no direction)
## hops up or climbs out; Jump with Down hops down or lets go; Jump with
## Left/Right leaps sideways. Slide lets go.
##
## Pose targets: both hands grip the lip in front of the hold, the lead hand
## reaching first on every catch and hop. Feet brace on a hold top or the wall
## below. All targets are kept in the wall's space so they follow it.

enum Phase { NONE, CATCHING, HANGING, HOPPING, TOPPING, DROPPING }

const COOLDOWN_SECONDS := 0.35
const CATCH_MAX_UPWARD_SPEED := 4.2
const CATCH_MIN_INTENT := 0.35
const CATCH_MIN_SECONDS := 0.10
const CATCH_MAX_SECONDS := 0.22
const CATCH_SPEED := 3.6
const CATCH_HAND_STAGGER := 0.07
const CATCH_SWING_DEPTH := 0.07
const CATCH_SWING_RATE := 10.0
const CATCH_SWING_DAMPING := 4.5
const SETTLE_SECONDS := 0.12
const INPUT_THRESHOLD := 0.25
const HOP_INPUT_THRESHOLD := 0.45

const HAND_HALF_SPAN := 0.17
const HAND_EDGE_INSET := 0.035
const HAND_END_MARGIN := 0.03
const HAND_HOOK_DEGREES := -16.0
const HAND_STEP_SECONDS := 0.2
const HAND_STRIDE := 0.06
const HAND_STEP_TRIGGER := 0.05
const HAND_MAX_LAG := 0.12
const HAND_STEP_LIFT := 0.045
const HAND_RECENTRE_DELAY := 0.25

const FOOT_SPREAD := 0.08
## Angles below horizontal, from the hip toward the wall, tried in order. The
## foot on the lead-hand side tries high first so her knees sit at two heights.
const FOOT_HIGH_ANGLES := [15.0, 30.0, 45.0, 60.0]
const FOOT_LOW_ANGLES := [45.0, 60.0, 30.0, 75.0]
const FOOT_WEIGHT := 0.8

const HOP_MIN_RISE := 0.12
## Hanging feet need this much air above any floor beneath them.
const HANG_FLOOR_CLEARANCE := 0.05
const HOP_MAX_LATERAL := 0.50
const HOP_SIDE_MAX_DROP := 0.60
const HOP_MIN_SIDE_GAP := 0.10
const HOP_UP_ARC := 0.10
const HOP_DOWN_ARC := 0.04
const HOP_SIDE_ARC := 0.12
const HOP_PRELOAD := 0.16
const HOP_PRELOAD_DIP := 0.05
const HOP_LEAD_WINDOW := Vector2(0.10, 0.80)
const HOP_TRAIL_WINDOW := Vector2(0.30, 0.96)
const HOP_HAND_LIFT := 0.08
const HOP_HAND_PULL := 0.05

const TOP_OUT_SECONDS := 0.72
const TOP_OUT_RISE_SHARE := 0.55
const TOP_OUT_LIP_CLEARANCE := 0.06
const TOP_OUT_STEP_IN := 0.42
const TOP_OUT_HAND_RELEASE := 0.78

## Letting go pushes off the wall until her body clears it, then falls.
const DROP_SECONDS := 0.12
const DROP_CLEARANCE := 0.03
const DROP_SINK := 0.06

const IDLE := &"idle"
const CATCH := &"catching"
const HANG := &"hanging"
const HOP := &"hopping"
const TOP := &"topping"
const DROP := &"dropping"
const START_CATCH := &"start_catch"
const SETTLE := &"settle"
const START_HOP := &"start_hop"
const ARRIVE := &"arrive"
const START_TOP_OUT := &"start_top_out"
const START_DROP := &"start_drop"
const FINISH := &"finish"

const HANDS: Array[StringName] = [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]
const FEET: Array[StringName] = [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]


class PhaseEvent extends ShFsmEvent:
	var control_active: bool
	var reason: StringName

	func _init(key: StringName, control: bool, why: StringName) -> void:
		super(ShFsmEventId.new(key))
		control_active = control
		reason = why


class PhaseHooks extends ShFsmHooks:
	func check(guard: StringName, _before: ShFsmSnapshot, event: ShFsmEvent) -> ShFsmDecision:
		var facts := event as PhaseEvent
		if facts == null:
			return ShFsmDecision.reject(&"invalid_phase_event")
		var allowed := false
		match guard:
			&"control_active":
				allowed = facts.control_active
			&"finish_requested":
				allowed = facts.reason != &""
			_:
				return null
		return ShFsmDecision.allow() if allowed else ShFsmDecision.reject(&"phase_not_permitted")


## A hand's grip: which hold and how far along it, or in flight between grips.
class Grip:
	var hold: ParkourClimbHold
	var distance := 0.0

	func _init(hold_value: ParkourClimbHold = null, distance_value: float = 0.0) -> void:
		hold = hold_value
		distance = distance_value


static var _definition: ShFsmDefinition
var _machine: ShFsmMachine
var cooldown := 0.0
var _wall: ParkourClimbWallCapability
var _hold: ParkourClimbHold
var _distance := 0.0
var _phase_time := 0.0
var _hang_time := 0.0
var _feet_y := 0.0
var _shimmy_velocity := 0.0
var _shimmy_phase := 0.0
var _lead_side := 1.0
var _last_hop_lead := 1.0
var _pending: Dictionary[int, Array] = {}

# Hands: planted grips plus the current step or reach.
var _grips: Dictionary[StringName, Grip] = {}
var _pending_hand: StringName = &""
var _step_slot: StringName = &""
var _step_from := Transform3D.IDENTITY
var _step_to_grip: Grip
var _step_t := 0.0
var _shimmy_idle := 0.0
var _feet_placed_at := Vector3.INF

# Catch, hop and top-out motion.
var _move_from := Vector3.ZERO
var _move_to := Vector3.ZERO
var _move_apex := Vector3.ZERO
var _move_seconds := 0.2
var _move_arc := 0.0
var _hop_target: ParkourClimbHold
var _hop_distance := 0.0
var _hop_hand_from: Dictionary[StringName, Transform3D] = {}
var _hop_hand_to: Dictionary[StringName, Grip] = {}
var _hop_lead: StringName = ShSupportTarget.SLOT_RIGHT_HAND
var _hop_kind: StringName = &""
var _drop_reason: StringName = &""

var phase: Phase:
	get:
		match _machine.current_state().key:
			CATCH: return Phase.CATCHING
			HANG: return Phase.HANGING
			HOP: return Phase.HOPPING
			TOP: return Phase.TOPPING
			DROP: return Phase.DROPPING
		return Phase.NONE


func _init() -> void:
	if _definition == null:
		var builder := ShFsmBuilder.new()
		for key: StringName in [IDLE, CATCH, HANG, HOP, TOP, DROP]:
			builder.add_state(ShFsmStateId.new(key))
		for key: StringName in [START_CATCH, SETTLE, START_HOP, ARRIVE, START_TOP_OUT, START_DROP, FINISH]:
			builder.add_event(ShFsmEventId.new(key))
		for edge: Array in [
			[IDLE, START_CATCH, CATCH, &"control_active"],
			[CATCH, SETTLE, HANG, &"control_active"],
			[HANG, START_HOP, HOP, &"control_active"],
			[HOP, ARRIVE, HANG, &"control_active"],
			[HANG, START_TOP_OUT, TOP, &"control_active"],
			[CATCH, START_DROP, DROP, &"control_active"],
			[HANG, START_DROP, DROP, &"control_active"],
			[HOP, START_DROP, DROP, &"control_active"],
			[CATCH, FINISH, IDLE, &"finish_requested"],
			[HANG, FINISH, IDLE, &"finish_requested"],
			[HOP, FINISH, IDLE, &"finish_requested"],
			[TOP, FINISH, IDLE, &"finish_requested"],
			[DROP, FINISH, IDLE, &"finish_requested"],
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


func _transition(event: StringName, reason: StringName = &"") -> bool:
	var control := is_instance_valid(character) and character.is_external_control_active()
	return _machine.send(PhaseEvent.new(event, control, reason)).accepted


func movement_mode() -> StringName:
	return ParkourStationInteractor.MOVEMENT_MODE_LOCOMOTION if phase == Phase.NONE \
		else ParkourStationInteractor.MOVEMENT_MODE_CLIMB_WALL


func tick_cooldown(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)


## The hold being hung from or hopped to, for tests and presentation.
func get_hold() -> ParkourClimbHold:
	return _hop_target if phase == Phase.HOPPING else _hold


func get_hand_grip_label(slot: StringName) -> String:
	var grip := _grips.get(slot) as Grip
	return grip.hold.label if grip != null and grip.hold != null else ""


# --- Entry -------------------------------------------------------------------

func try_airborne_entry(registry: ParkourStationRegistry) -> bool:
	if registry == null or cooldown > 0.0 or not is_instance_valid(character) or character.is_on_floor():
		return false
	if character.velocity.y > CATCH_MAX_UPWARD_SPEED:
		return false
	var intent := character.get_intent_direction()
	var flat_intent := Vector3(intent.x, 0.0, intent.z)
	if flat_intent.length_squared() < CATCH_MIN_INTENT * CATCH_MIN_INTENT:
		return false
	var feet := character.global_position
	var contact := interactor.capture_station_contact(
		ParkourStationContact.Opportunity.AIRBORNE_GRAB, character.velocity.y, false, flat_intent.normalized()
	)
	_pending.clear()
	var offers: Array[ParkourStationOffer] = []
	for node in registry.get_climb_wall_capabilities():
		var wall := node as ParkourClimbWallCapability
		if not is_instance_valid(wall) or not wall.is_available():
			continue
		var best: ParkourClimbHold
		var best_distance := 0.0
		var best_score := -INF
		for hold in wall.get_holds():
			if not hold.is_valid():
				continue
			var normal := hold.world_normal()
			if flat_intent.normalized().dot(-normal) < CATCH_MIN_INTENT:
				continue
			var lip_height := hold.top_y() - feet.y
			if lip_height < wall.catch_lip_height.x or lip_height > wall.catch_lip_height.y:
				continue
			var standoff := hold.standoff_of(feet)
			if standoff < -0.02 or standoff > wall.catch_reach:
				continue
			var along := hold.distance_of(feet)
			if along < -0.15 or along > hold.length() + 0.15:
				continue
			if not _hang_clear_of_floor(_hang_feet(wall, hold, _clamp_body_distance(hold, along))):
				continue
			var ideal := (wall.catch_lip_height.x + wall.catch_lip_height.y) * 0.5
			var score := -absf(lip_height - ideal) - standoff * 0.6 \
				- maxf(0.0, -along) - maxf(0.0, along - hold.length())
			if score > best_score:
				best_score = score
				best = hold
				best_distance = _clamp_body_distance(hold, along)
		if best == null:
			continue
		var offer := wall.make_offer(contact, _hang_feet(wall, best, best_distance), best_score)
		if offer != null:
			_pending[offer.get_instance_id()] = [best, best_distance]
			offers.append(offer)
	var winner := interactor.choose_station_offer(offers)
	var accepted := winner != null and interactor.request_station_entry(winner).accepted
	_pending.clear()
	return accepted


func evaluate(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	if offer == null or offer.contact == null or not offer.source is ParkourClimbWallCapability:
		return ParkourStationEntryResult.reject(&"invalid_offer")
	if cooldown > 0.0:
		return ParkourStationEntryResult.reject(&"cooldown")
	if offer.contact.opportunity != ParkourStationContact.Opportunity.AIRBORNE_GRAB:
		return ParkourStationEntryResult.reject(&"wrong_contact")
	if not _pending.has(offer.get_instance_id()):
		return ParkourStationEntryResult.reject(&"invalid_contact")
	if character.is_on_floor():
		return ParkourStationEntryResult.reject(&"wrong_contact")
	return ParkourStationEntryResult.accept()


func can_enter(offer: ParkourStationOffer) -> bool:
	return offer != null and is_instance_valid(character) and _pending.has(offer.get_instance_id())


func enter(offer: ParkourStationOffer) -> bool:
	if not can_enter(offer) or phase != Phase.NONE:
		return false
	var selection: Array = _pending[offer.get_instance_id()]
	if not character.begin_external_control(false):
		return false
	if not _transition(START_CATCH):
		character.end_external_control()
		return false
	_wall = offer.source as ParkourClimbWallCapability
	_hold = selection[0] as ParkourClimbHold
	_distance = float(selection[1])
	_phase_time = 0.0
	_hang_time = 0.0
	_move_from = character.global_position
	_move_to = _hang_feet(_wall, _hold, _distance)
	_feet_y = _move_to.y
	_move_seconds = clampf(_move_from.distance_to(_move_to) / CATCH_SPEED, CATCH_MIN_SECONDS, CATCH_MAX_SECONDS)
	# The hand on the side she drifts toward, or the lower one, catches first.
	var drift := Vector3(character.velocity.x, 0.0, character.velocity.z).dot(_climber_right(_hold))
	_lead_side = signf(drift) if absf(drift) > 0.2 else _last_hop_lead
	return true


func committed(_support: ParkourStationSupport) -> void:
	interactor.contacts.release_all()
	var lead := ShSupportTarget.SLOT_RIGHT_HAND if _lead_side >= 0.0 else ShSupportTarget.SLOT_LEFT_HAND
	var trail := _other_hand(lead)
	_grips.clear()
	for slot in HANDS:
		_grips[slot] = Grip.new(_hold, _rest_grip_distance(_hold, _distance, slot))
	_place_hand(lead)
	_pending_hand = trail
	_step_catch(0.0)


# --- Lifecycle ----------------------------------------------------------------

func update(delta: float, _support: ParkourStationSupport) -> void:
	if not is_instance_valid(_wall) or not _wall.is_available() or _hold == null or not _hold.is_valid():
		cooldown = COOLDOWN_SECONDS
		request_release(&"support_lost")
		return
	if character.was_slide_pressed_last_tick() and phase in [Phase.CATCHING, Phase.HANGING, Phase.HOPPING]:
		_begin_drop(&"dropped")
		return
	_phase_time += delta
	match phase:
		Phase.CATCHING:
			_step_catch(delta)
		Phase.HANGING:
			_step_hang(delta)
		Phase.HOPPING:
			_step_hop(delta)
		Phase.TOPPING:
			_step_top_out(delta)
		Phase.DROPPING:
			_step_drop(delta)


func exit(reason: StringName, _support: ParkourStationSupport) -> void:
	var velocity := Vector3.ZERO
	var position := Vector3.INF
	if reason in [&"dropped", &"support_lost", &"let_go"]:
		velocity = Vector3.DOWN * 1.2
		if _hold != null and _hold.is_valid():
			velocity += _hold.world_normal() * 0.5
	elif reason == &"climbed":
		position = _move_to
	if is_instance_valid(interactor):
		interactor.set_climb_presentation()
	_clear_runtime(reason)
	if is_instance_valid(character) and character.is_external_control_active() and reason != &"reset":
		character.end_external_control(velocity, position)


func reset() -> void:
	cooldown = 0.0
	if is_instance_valid(interactor):
		interactor.set_climb_presentation()
	_clear_runtime(&"reset")


func _clear_runtime(reason: StringName) -> void:
	if phase != Phase.NONE and not _transition(FINISH, reason):
		_machine = ShFsmMachine.new(_definition, PhaseHooks.new())
		_machine.start()
	if is_instance_valid(interactor):
		interactor.contacts.release_all()
	_wall = null
	_hold = null
	_hop_target = null
	_grips.clear()
	_hop_hand_from.clear()
	_hop_hand_to.clear()
	_pending_hand = &""
	_step_slot = &""
	_step_to_grip = null
	_step_t = 0.0
	_shimmy_velocity = 0.0
	_shimmy_phase = 0.0
	_shimmy_idle = 0.0
	_phase_time = 0.0
	_hang_time = 0.0
	_feet_placed_at = Vector3.INF
	_hop_kind = &""
	_drop_reason = &""


# --- Catch -----------------------------------------------------------------------

func _step_catch(delta: float) -> void:
	if _pending_hand != &"" and _phase_time >= CATCH_HAND_STAGGER:
		_place_hand(_pending_hand)
		_pending_hand = &""
	var t := clampf(_phase_time / _move_seconds, 0.0, 1.0)
	var eased := 1.0 - (1.0 - t) * (1.0 - t)
	var feet := _move_from.lerp(_move_to, eased)
	_drive(feet, delta, _hold.world_normal())
	interactor.set_climb_presentation(&"ledge_hang", t, _lead_side, 0.0, 0.0, 0.5 if _pending_hand != &"" else 0.0)
	if t >= 1.0 and _phase_time >= CATCH_HAND_STAGGER:
		if not _transition(SETTLE):
			request_release(&"transition_failed")
			return
		_phase_time = 0.0
		_hang_time = 0.0
		_feet_placed_at = Vector3.INF
		_place_feet()


# --- Hang and shimmy --------------------------------------------------------------

func _step_hang(delta: float) -> void:
	_hang_time += delta
	var normal := _hold.world_normal()
	var right := _climber_right(_hold)
	var intent := character.get_intent_direction()
	var flat := Vector3(intent.x, 0.0, intent.z)
	var lateral := flat.dot(right)
	var vertical := flat.dot(-normal)

	if _hang_time >= SETTLE_SECONDS and character.was_jump_pressed_last_tick():
		if _try_jump_from_hang(lateral, vertical):
			return

	var want := 0.0
	if absf(lateral) >= INPUT_THRESHOLD and _hang_time >= SETTLE_SECONDS:
		want = signf(lateral)
		var step := _wall.shimmy_speed * clampf(absf(lateral), 0.35, 1.0) * delta * want
		var moved := _try_shimmy(step)
		if moved:
			_shimmy_velocity = clampf(lateral, -1.0, 1.0)
			_shimmy_phase = fposmod(_shimmy_phase + delta * 2.6, 1.0)
		else:
			_shimmy_velocity = lerpf(_shimmy_velocity, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	else:
		_shimmy_velocity = lerpf(_shimmy_velocity, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	_update_hand_steps(delta, want)

	var feet := _hang_feet(_wall, _hold, _distance)
	_feet_y = lerpf(_feet_y, _planted_grip_height() - _wall.hang_feet_drop, 1.0 - exp(-delta * 10.0))
	feet.y = _feet_y
	if feet.distance_to(_feet_placed_at) > 0.06:
		_place_feet()
	# A caught swing settles in a few damped sways toward and away from the wall.
	var swing := CATCH_SWING_DEPTH * exp(-_hang_time * CATCH_SWING_DAMPING) * sin(_hang_time * CATCH_SWING_RATE)
	_drive(feet + normal * swing, delta, normal)
	var reach := 0.0
	var reach_side := _lead_side
	if _step_slot != &"":
		reach = sin(_step_t * PI) * 0.6
		reach_side = 1.0 if _step_slot == ShSupportTarget.SLOT_RIGHT_HAND else -1.0
	interactor.set_climb_presentation(&"ledge_hang", 1.0, reach_side, _shimmy_velocity, _shimmy_phase, reach)


func _try_shimmy(step: float) -> bool:
	var sign_on_hold := _right_sign(_hold)
	var next := _clamp_body_distance(_hold, _distance + step * sign_on_hold)
	if absf(next - _distance) < 0.0001:
		return false
	# Planted hands hold the body back until a lagging hand re-grips.
	var dir := signf(step)
	for slot in HANDS:
		if slot != _step_slot and _hand_lag(slot, next) * dir < -_max_lag():
			return false
	_distance = next
	return true


func _max_lag() -> float:
	return maxf(HAND_MAX_LAG, _wall.shimmy_speed * HAND_STEP_SECONDS)


## How far `slot` sits from its rest beside a body at `body_distance`, toward the climber's right.
func _hand_lag(slot: StringName, body_distance: float) -> float:
	var grip := _grips.get(slot) as Grip
	if grip == null or grip.hold != _hold:
		return 0.0
	var rest := _rest_grip_distance(_hold, body_distance, slot)
	return (grip.distance - rest) * _right_sign(_hold)


func _update_hand_steps(delta: float, want: float) -> void:
	if _step_slot != &"":
		_step_t = minf(1.0, _step_t + delta / HAND_STEP_SECONDS)
		var eased := _step_t * _step_t * (3.0 - 2.0 * _step_t)
		var to := _grip_world(_step_to_grip)
		var xform := _step_from.interpolate_with(to, eased)
		var arc := sin(_step_t * PI)
		xform.origin += Vector3.UP * HAND_STEP_LIFT * arc + _hold.world_normal() * HAND_STEP_LIFT * 0.6 * arc
		_set_hand_world(_step_slot, xform)
		if _step_t >= 1.0:
			_grips[_step_slot] = _step_to_grip
			_place_hand(_step_slot)
			_step_slot = &""
		return
	if want != 0.0:
		_shimmy_idle = 0.0
		var lead := ShSupportTarget.SLOT_RIGHT_HAND if want > 0.0 else ShSupportTarget.SLOT_LEFT_HAND
		_lead_side = want
		for slot: StringName in [lead, _other_hand(lead)]:
			if _hand_lag(slot, _distance) * want < -HAND_STEP_TRIGGER:
				var reach := want * (HAND_STRIDE + _wall.shimmy_speed * HAND_STEP_SECONDS * 0.5)
				_begin_hand_step(slot, _rest_grip_distance(_hold, _distance, slot) + reach * _right_sign(_hold))
				return
		return
	_shimmy_idle += delta
	if _shimmy_idle < HAND_RECENTRE_DELAY:
		return
	for slot in HANDS:
		if absf(_hand_lag(slot, _distance)) > HAND_STEP_TRIGGER * 0.7:
			_begin_hand_step(slot, _rest_grip_distance(_hold, _distance, slot))
			return


func _begin_hand_step(slot: StringName, distance: float) -> void:
	var grip := _grips.get(slot) as Grip
	if grip == null:
		return
	var target := Grip.new(_hold, clampf(distance, HAND_END_MARGIN, _hold.length() - HAND_END_MARGIN))
	if absf(target.distance - grip.distance) < 0.01 and target.hold == grip.hold:
		return
	_step_slot = slot
	_step_t = 0.0
	_step_from = _grip_world(grip)
	_step_to_grip = target


func _planted_grip_height() -> float:
	var total := 0.0
	var count := 0
	for slot in HANDS:
		var grip := (_step_to_grip if slot == _step_slot else _grips.get(slot)) as Grip
		if grip != null and grip.hold != null:
			total += grip.hold.top_y()
			count += 1
	return total / count if count > 0 else _hold.top_y()


# --- Jumps: hop, top-out or let go ---------------------------------------------

func _try_jump_from_hang(lateral: float, vertical: float) -> bool:
	var going_down := vertical <= -HOP_INPUT_THRESHOLD
	var going_side := absf(lateral) >= HOP_INPUT_THRESHOLD and absf(lateral) > absf(vertical)
	if going_side:
		var side := _find_side_hop(signf(lateral))
		if side.size() == 2:
			_begin_hop(side[0], side[1], &"side", signf(lateral))
			return true
		return false
	if going_down:
		var below := _find_vertical_hop(-1.0)
		if below.size() == 2:
			_begin_hop(below[0], below[1], &"down", 0.0)
			return true
		_begin_drop(&"let_go")
		return true
	if _hold.top_out and _top_out_clear():
		_begin_top_out()
		return true
	var above := _find_vertical_hop(1.0)
	if above.size() == 2:
		_begin_hop(above[0], above[1], &"up", 0.0)
		return true
	return false


## The nearest hold above (+1) or below (-1) on the same face, within reach.
func _find_vertical_hop(direction: float) -> Array:
	var normal := _hold.world_normal()
	var right := _climber_right(_hold)
	var body_lip := _hold.point_at(_distance)
	var reach := _wall.hop_reach_up if direction > 0.0 else _wall.hop_reach_down
	var best: Array = []
	var best_score := INF
	for hold in _wall.get_holds():
		if hold == _hold or not hold.is_valid() or hold.world_normal().dot(normal) < 0.85:
			continue
		var rise := (hold.top_y() - _hold.top_y()) * direction
		if rise < HOP_MIN_RISE or rise > reach:
			continue
		if absf(hold.standoff_of(body_lip)) > 0.12:
			continue
		var along := _clamp_body_distance(hold, hold.distance_of(body_lip))
		var lateral := (hold.point_at(along) - body_lip).dot(right)
		if absf(lateral) > HOP_MAX_LATERAL:
			continue
		if not _hang_clear_of_floor(_hang_feet(_wall, hold, along)):
			continue
		var score := rise + absf(lateral) * 0.8
		if score < best_score:
			best_score = score
			best = [hold, along]
	return best


## The nearest hold beyond the lead hand toward `side` (+1 right, -1 left), on
## this face or round a corner, within reach.
func _find_side_hop(side: float) -> Array:
	var normal := _hold.world_normal()
	var right := _climber_right(_hold)
	var lead_slot := ShSupportTarget.SLOT_RIGHT_HAND if side > 0.0 else ShSupportTarget.SLOT_LEFT_HAND
	var lead_world := _grip_world(_grips.get(lead_slot) as Grip).origin
	var best: Array = []
	var best_score := INF
	for hold in _wall.get_holds():
		if hold == _hold or not hold.is_valid() or hold.world_normal().dot(normal) < -0.1:
			continue
		var dy := hold.top_y() - _hold.top_y()
		if dy < -HOP_SIDE_MAX_DROP or dy > _wall.hop_reach_up * 0.6:
			continue
		var near := hold.point_at(hold.distance_of(lead_world))
		var gap := (near - lead_world).dot(right) * side
		var same_face := hold.world_normal().dot(normal) > 0.85
		if gap < (HOP_MIN_SIDE_GAP if same_face else 0.0):
			continue
		var reach := Vector3(near.x - lead_world.x, 0.0, near.z - lead_world.z).length()
		if reach > _wall.hop_reach_side or Vector2(reach, dy).length() > _wall.hop_reach_side + 0.2:
			continue
		# Land with the trailing hand just inside the near end.
		var hand_distance := hold.distance_of(lead_world)
		var body := _clamp_body_distance(hold, hand_distance + _right_sign(hold) * side * _hand_half_span(hold))
		if not _hang_clear_of_floor(_hang_feet(_wall, hold, body)):
			continue
		var score := reach + absf(dy) * 0.6
		if score < best_score:
			best_score = score
			best = [hold, body]
	return best


func _begin_hop(target: ParkourClimbHold, distance: float, kind: StringName, side: float) -> void:
	if not _transition(START_HOP):
		return
	_hop_target = target
	_hop_distance = distance
	_hop_kind = kind
	_phase_time = 0.0
	_step_slot = &""
	_step_to_grip = null
	_move_from = character.global_position
	_move_to = _hang_feet(_wall, target, distance)
	var rise := _move_to.y - _move_from.y
	var span := _move_from.distance_to(_move_to)
	match kind:
		&"up":
			_move_seconds = clampf(0.30 + absf(rise) * 0.16, 0.34, 0.50)
			_move_arc = HOP_UP_ARC
		&"down":
			_move_seconds = clampf(0.26 + absf(rise) * 0.12, 0.30, 0.42)
			_move_arc = HOP_DOWN_ARC
		_:
			_move_seconds = clampf(0.28 + span * 0.20, 0.32, 0.50)
			_move_arc = HOP_SIDE_ARC
	# Leaps sideways lead with that hand; vertical hops lead with the hand
	# nearer the target, else they alternate.
	var lead_side := side
	if kind != &"side":
		var lateral := (_move_to - _move_from).dot(_climber_right(_hold))
		lead_side = signf(lateral) if absf(lateral) > 0.06 else -_last_hop_lead
	_last_hop_lead = lead_side
	_lead_side = lead_side
	_hop_lead = ShSupportTarget.SLOT_RIGHT_HAND if lead_side >= 0.0 else ShSupportTarget.SLOT_LEFT_HAND
	_hop_hand_from.clear()
	_hop_hand_to.clear()
	for slot in HANDS:
		_hop_hand_from[slot] = _grip_world(_grips.get(slot) as Grip)
		_hop_hand_to[slot] = Grip.new(target, _rest_grip_distance(target, distance, slot))
	for slot in FEET:
		interactor.contacts.release(slot)
	_feet_placed_at = Vector3.INF


func _step_hop(delta: float) -> void:
	if _hop_target == null or not _hop_target.is_valid():
		cooldown = COOLDOWN_SECONDS
		request_release(&"support_lost")
		return
	_move_to = _hang_feet(_wall, _hop_target, _hop_distance)
	var t := clampf(_phase_time / _move_seconds, 0.0, 1.0)
	var feet: Vector3
	if t < HOP_PRELOAD:
		# Coil: sink a little on bent arms before springing.
		var coil := sin(t / HOP_PRELOAD * PI * 0.5)
		feet = _move_from + Vector3.DOWN * HOP_PRELOAD_DIP * coil
	else:
		var u := (t - HOP_PRELOAD) / (1.0 - HOP_PRELOAD)
		var eased := u * u * (3.0 - 2.0 * u)
		var start := _move_from + Vector3.DOWN * HOP_PRELOAD_DIP
		feet = start.lerp(_move_to, eased) + Vector3.UP * _move_arc * sin(PI * u)
	var normal := _hold.world_normal().slerp(_hop_target.world_normal(), smoothstep(0.2, 0.9, t)).normalized()
	_drive(feet, delta, normal)
	for slot in HANDS:
		var window := HOP_LEAD_WINDOW if slot == _hop_lead else HOP_TRAIL_WINDOW
		var u := clampf((t - window.x) / (window.y - window.x), 0.0, 1.0)
		if u <= 0.0:
			continue
		var eased := u * u * (3.0 - 2.0 * u)
		var from := _hop_hand_from[slot]
		var to := _grip_world(_hop_hand_to[slot])
		var xform := from.interpolate_with(to, eased)
		var arc := sin(PI * u)
		xform.origin += Vector3.UP * HOP_HAND_LIFT * arc + normal * HOP_HAND_PULL * arc
		_set_hand_world(slot, xform)
		if u >= 1.0:
			_grips[slot] = _hop_hand_to[slot]
	var lead_u := clampf((t - HOP_LEAD_WINDOW.x) / (HOP_LEAD_WINDOW.y - HOP_LEAD_WINDOW.x), 0.0, 1.0)
	interactor.set_climb_presentation(&"ledge_hang", t, _lead_side, 0.0, 0.0, sin(PI * lead_u))
	if t < 1.0:
		return
	if not _transition(ARRIVE):
		request_release(&"transition_failed")
		return
	_hold = _hop_target
	_distance = _hop_distance
	_hop_target = null
	_feet_y = _move_to.y
	_phase_time = 0.0
	_hang_time = 0.0
	for slot in HANDS:
		_grips[slot] = _hop_hand_to[slot]
		_place_hand(slot)
	_place_feet()


# --- Top-out ---------------------------------------------------------------------

func _top_out_clear() -> bool:
	return interactor.traversal_segment_clear(_top_out_end(), _top_out_end())


func _top_out_end() -> Vector3:
	var lip := _hold.point_at(_distance)
	return lip - _hold.world_normal() * TOP_OUT_STEP_IN + Vector3.UP * 0.01


func _begin_top_out() -> void:
	if not _transition(START_TOP_OUT):
		return
	_phase_time = 0.0
	_step_slot = &""
	_move_from = character.global_position
	_move_to = _top_out_end()
	var lip := _hold.point_at(_distance)
	_move_apex = Vector3(_move_from.x, lip.y + TOP_OUT_LIP_CLEARANCE, _move_from.z) - _hold.world_normal() * 0.05
	_move_seconds = TOP_OUT_SECONDS
	for slot in FEET:
		interactor.contacts.release(slot)


func _step_top_out(delta: float) -> void:
	var t := clampf(_phase_time / _move_seconds, 0.0, 1.0)
	var feet: Vector3
	if t < TOP_OUT_RISE_SHARE:
		var u := t / TOP_OUT_RISE_SHARE
		feet = _move_from.lerp(_move_apex, u * u * (3.0 - 2.0 * u))
	else:
		var u := (t - TOP_OUT_RISE_SHARE) / (1.0 - TOP_OUT_RISE_SHARE)
		var eased := u * u * (3.0 - 2.0 * u)
		feet = _move_apex.lerp(_move_to, eased)
		feet.y = lerpf(_move_apex.y, _move_to.y, eased)
	_drive(feet, delta, _hold.world_normal(), t >= 0.9)
	if t >= TOP_OUT_HAND_RELEASE:
		for slot in HANDS:
			interactor.contacts.release(slot)
	interactor.set_climb_presentation(&"mantle", t, _lead_side)
	if t >= 1.0:
		request_release(&"climbed")


# --- Let go -----------------------------------------------------------------------

func _begin_drop(reason: StringName) -> void:
	if not _transition(START_DROP):
		cooldown = COOLDOWN_SECONDS
		request_release(reason)
		return
	_drop_reason = reason
	_phase_time = 0.0
	_step_slot = &""
	_move_from = character.global_position
	var normal := _hold.world_normal()
	var clear := maxf(0.0, character.get_standing_capsule_radius() + DROP_CLEARANCE - _wall.hang_wall_distance)
	_move_to = _move_from + normal * clear + Vector3.DOWN * DROP_SINK
	interactor.contacts.release_all()
	interactor.set_climb_presentation()


func _step_drop(delta: float) -> void:
	var t := clampf(_phase_time / DROP_SECONDS, 0.0, 1.0)
	var feet := _move_from.lerp(_move_to, t * (2.0 - t))
	feet.y = lerpf(_move_from.y, _move_to.y, t * t)
	_drive(feet, delta, _hold.world_normal())
	if t >= 1.0:
		cooldown = COOLDOWN_SECONDS
		request_release(_drop_reason)


# --- Pose targets ---------------------------------------------------------------

func _place_hand(slot: StringName) -> void:
	var grip := _grips.get(slot) as Grip
	if grip != null:
		_set_hand_world(slot, _grip_world(grip))


func _set_hand_world(slot: StringName, world: Transform3D) -> void:
	if interactor.get_pose_receiver() == null or not is_instance_valid(_wall):
		return
	interactor.contacts.set_target(slot, _wall, _wall.global_transform.affine_inverse() * world)


## Grip frame on the lip: palm on the top just inside the edge, fingers over
## it into the wall, hooked down a little (+Y out of the surface, -Z fingers).
func _grip_world(grip: Grip) -> Transform3D:
	if grip == null or grip.hold == null:
		return Transform3D(Basis.IDENTITY, character.global_position)
	var normal := grip.hold.world_normal()
	var lip := grip.hold.point_at(grip.distance)
	var basis := ShTwoBoneIK.basis_from_forward_up(-normal, Vector3.UP)
	basis = basis.rotated(basis.x, deg_to_rad(HAND_HOOK_DEGREES)).orthonormalized()
	return Transform3D(basis, lip - normal * HAND_EDGE_INSET)


## Feet brace on the nearest surface toward the wall within leg reach: a hold
## top to stand on, a hold face or the wall to press against. Out of reach,
## the foot is released to dangle.
func _place_feet() -> void:
	var feet := _hang_feet(_wall, _hold, _distance)
	feet.y = _feet_y
	_feet_placed_at = feet
	if interactor.get_pose_receiver() == null or character.get_world_3d() == null:
		return
	var space := character.get_world_3d().direct_space_state
	var normal := _hold.world_normal()
	var right := _climber_right(_hold)
	var exclude: Array[RID] = [character.get_rid()]
	for slot in FEET:
		var side := -1.0 if slot == ShSupportTarget.SLOT_LEFT_FOOT else 1.0
		var hip := feet + Vector3.UP * _wall.brace_hip_height + right * side * FOOT_SPREAD
		var angles: Array = FOOT_HIGH_ANGLES if side == _lead_side else FOOT_LOW_ANGLES
		var placed := false
		for angle: float in angles:
			var direction := (-normal * cos(deg_to_rad(angle)) + Vector3.DOWN * sin(deg_to_rad(angle))).normalized()
			var query := PhysicsRayQueryParameters3D.create(
				hip, hip + direction * _wall.brace_leg_reach, character.collision_mask, exclude
			)
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				continue
			var surface := (hit["normal"] as Vector3).normalized()
			var basis: Basis
			if surface.dot(Vector3.UP) > 0.7:
				basis = ShTwoBoneIK.basis_from_forward_up(-normal, Vector3.UP) # stand on a hold top
			else:
				basis = ShTwoBoneIK.basis_from_forward_up(Vector3.UP, surface) # sole on the wall
			var world := Transform3D(basis, hit["position"])
			interactor.contacts.set_target(
				slot, _wall, _wall.global_transform.affine_inverse() * world,
				FOOT_WEIGHT, ShSupportTarget.Intent.LOCKED
			)
			placed = true
			break
		if not placed:
			interactor.contacts.release(slot)


# --- Geometry ---------------------------------------------------------------------

func _drive(feet: Vector3, delta: float, normal: Vector3, supported: bool = false) -> void:
	var velocity := (feet - character.global_position) / maxf(delta, 0.0001) if delta > 0.0 else Vector3.ZERO
	character.step_external_motion(feet, velocity, -normal, 0.0, supported)


func _hang_feet(wall: ParkourClimbWallCapability, hold: ParkourClimbHold, distance: float) -> Vector3:
	return hold.point_at(distance) + hold.world_normal() * wall.hang_wall_distance \
		+ Vector3.DOWN * wall.hang_feet_drop


## A hold too close above a floor cannot be hung from: her feet would sink into it.
func _hang_clear_of_floor(feet: Vector3) -> bool:
	if not is_instance_valid(character) or character.get_world_3d() == null:
		return true
	var query := PhysicsRayQueryParameters3D.create(
		feet + Vector3.UP * 0.6, feet + Vector3.DOWN * HANG_FLOOR_CLEARANCE,
		character.collision_mask, [character.get_rid()]
	)
	var hit := character.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or (hit["normal"] as Vector3).y < 0.7


func _climber_right(hold: ParkourClimbHold) -> Vector3:
	return (-hold.world_normal()).cross(Vector3.UP).normalized()


## +1 when the hold's A→B runs toward the climber's right.
func _right_sign(hold: ParkourClimbHold) -> float:
	return 1.0 if hold.world_tangent().dot(_climber_right(hold)) >= 0.0 else -1.0


func _hand_half_span(hold: ParkourClimbHold) -> float:
	return clampf(hold.length() * 0.5 - HAND_END_MARGIN - 0.02, 0.04, HAND_HALF_SPAN)


## Keep the body where both hands still fit on the hold.
func _clamp_body_distance(hold: ParkourClimbHold, distance: float) -> float:
	var margin := _hand_half_span(hold) + HAND_END_MARGIN
	if hold.length() <= margin * 2.0:
		return hold.length() * 0.5
	return clampf(distance, margin, hold.length() - margin)


func _rest_grip_distance(hold: ParkourClimbHold, body_distance: float, slot: StringName) -> float:
	var side := -1.0 if slot == ShSupportTarget.SLOT_LEFT_HAND else 1.0
	return clampf(body_distance + side * _right_sign(hold) * _hand_half_span(hold),
		HAND_END_MARGIN, hold.length() - HAND_END_MARGIN)


func _other_hand(slot: StringName) -> StringName:
	return ShSupportTarget.SLOT_LEFT_HAND if slot == ShSupportTarget.SLOT_RIGHT_HAND else ShSupportTarget.SLOT_RIGHT_HAND
