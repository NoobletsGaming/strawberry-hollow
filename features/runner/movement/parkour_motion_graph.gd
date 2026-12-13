class_name ParkourMotionGraph
extends RefCounted

## Shared flat SH FSM graph for the runner's accepted modes. The graph shape
## and cached IDs are immutable after construction; each controller owns its
## own machine and hooks.

const _STATE_KEYS: Array[StringName] = [
	&"Locomotion", &"SpeedVault", &"LedgeHang", &"LedgeTransfer", &"LedgeShimmy",
	&"LedgeCorner", &"MantleUp", &"WallRun", &"Slide", &"LandRoll", &"Climbing",
	&"PolePerch", &"PoleHop", &"BalanceBeam", &"BalanceRope", &"RopeLine", &"ZipLine",
	&"RopeSwing", &"PoolSwim",
]
const _REQUEST_MATCH_GUARD := &"motion_request_matches_edge"
const _INVALID_EVENT_KEY := &"motion_invalid_target"

static var _state_ids: Dictionary = {}
static var _event_ids: Dictionary = {}
static var _invalid_event_id: ShFsmEventId
static var _definition: ShFsmDefinition


static func initial_state_id() -> ShFsmStateId:
	return state_id(&"Locomotion")


static func state_id(key: StringName) -> ShFsmStateId:
	_ensure_ids()
	return _state_ids.get(key) as ShFsmStateId


static func request_event_id(target: ShFsmStateId) -> ShFsmEventId:
	_ensure_ids()
	if target == null:
		return _invalid_event_id
	var event_id := _event_ids.get(target.key) as ShFsmEventId
	return event_id if event_id != null else _invalid_event_id


static func definition() -> ShFsmDefinition:
	if _definition != null:
		return _definition
	_ensure_ids()
	var builder := ShFsmBuilder.new()
	for state_key: StringName in _STATE_KEYS:
		builder.add_state(_state_ids[state_key])
		builder.add_event(_event_ids[state_key])

	# The legacy transition facade accepted every known target from every mode;
	# individual movement callers owned their entry checks. Keep that complete
	# directed target set for B parity, while the typed guard checks source and
	# target IDs and the no-op path keeps self-transitions silent.
	for source_key: StringName in _STATE_KEYS:
		for target_key: StringName in _STATE_KEYS:
			if source_key == target_key:
				continue
			var guards: Array[StringName] = [_REQUEST_MATCH_GUARD]
			builder.add_transition(ShFsmTransition.new(
				StringName("from_%s_to_%s" % [source_key, target_key]),
				_state_ids[source_key],
				_event_ids[target_key],
				_state_ids[target_key],
				guards
			))

	var built := builder.build(initial_state_id())
	if built.definition == null:
		push_error("Could not build runner motion graph: %s" % "; ".join(built.errors))
		return null
	_definition = built.definition
	return _definition


static func _ensure_ids() -> void:
	if not _state_ids.is_empty():
		return
	_invalid_event_id = ShFsmEventId.new(_INVALID_EVENT_KEY)
	for key: StringName in _STATE_KEYS:
		_state_ids[key] = ShFsmStateId.new(key)
		var event_key := StringName("motion_to_%s" % String(key).to_snake_case())
		_event_ids[key] = ShFsmEventId.new(event_key)


class ParkourMotionRequest extends ShFsmEvent:
	var _expected_source: ShFsmStateId
	var expected_source: ShFsmStateId:
		get:
			return _expected_source
	var _target: ShFsmStateId
	var target: ShFsmStateId:
		get:
			return _target


	func _init(expected_source_id: ShFsmStateId, target_id: ShFsmStateId) -> void:
		super(ParkourMotionGraph.request_event_id(target_id))
		_expected_source = ParkourMotionGraph.state_id(expected_source_id.key) \
			if expected_source_id != null else null
		_target = ParkourMotionGraph.state_id(target_id.key) if target_id != null else null


class ParkourMotionHooks extends ShFsmHooks:
	var _cleanup: Callable


	func _init(cleanup: Callable) -> void:
		_cleanup = cleanup


	func check(
		guard: StringName,
		before: ShFsmSnapshot,
		event: ShFsmEvent
	) -> ShFsmDecision:
		if guard != ParkourMotionGraph._REQUEST_MATCH_GUARD:
			return null
		var request := event as ParkourMotionRequest
		if request == null or request.target == null:
			return ShFsmDecision.reject(&"invalid_motion_target")
		if request.expected_source == null or before == null or before.state == null:
			return ShFsmDecision.reject(&"invalid_motion_source")
		if before.state.key != request.expected_source.key:
			return ShFsmDecision.reject(&"source_mismatch")
		if ParkourMotionGraph.state_id(request.target.key) == null \
				or ParkourMotionGraph.request_event_id(request.target).key != event.id.key:
			return ShFsmDecision.reject(&"invalid_motion_target")
		return ShFsmDecision.allow()


	func exit_state(change: ShFsmResult, _event: ShFsmEvent) -> void:
		if change != null and change.target != null and _cleanup.is_valid():
			_cleanup.call(String(change.target.key))
