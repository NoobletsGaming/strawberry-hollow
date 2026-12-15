class_name ShPoseSlotFsm
extends RefCounted

## Discrete acquire, hold, release and reset intent for one limb slot.
## Keeps all continuous blend weights, anchors and bone math outside sh_fsm.

const STATE_FREE: StringName = &"free"
const STATE_ACQUIRING: StringName = &"acquiring"
const STATE_HELD: StringName = &"held"
const STATE_RELEASING: StringName = &"releasing"

const EVENT_ACQUIRE: StringName = &"acquire"
const EVENT_SETTLED: StringName = &"settled"
const EVENT_RELEASE: StringName = &"release"
const EVENT_RELEASE_FINISHED: StringName = &"release_finished"
const EVENT_CANCEL: StringName = &"cancel"
const EVENT_RESET: StringName = &"reset"

static var _state_free := ShFsmStateId.new(STATE_FREE)
static var _state_acquiring := ShFsmStateId.new(STATE_ACQUIRING)
static var _state_held := ShFsmStateId.new(STATE_HELD)
static var _state_releasing := ShFsmStateId.new(STATE_RELEASING)

static var _event_acquire := ShFsmEventId.new(EVENT_ACQUIRE)
static var _event_settled := ShFsmEventId.new(EVENT_SETTLED)
static var _event_release := ShFsmEventId.new(EVENT_RELEASE)
static var _event_release_finished := ShFsmEventId.new(EVENT_RELEASE_FINISHED)
static var _event_cancel := ShFsmEventId.new(EVENT_CANCEL)
static var _event_reset := ShFsmEventId.new(EVENT_RESET)

static var _shared_definition: ShFsmDefinition

var _machine: ShFsmMachine


func _init() -> void:
	_machine = ShFsmMachine.new(_definition(), ShFsmHooks.new())
	_machine.start()


static func _definition() -> ShFsmDefinition:
	if _shared_definition != null:
		return _shared_definition
	var builder := ShFsmBuilder.new()
	for state: ShFsmStateId in [_state_free, _state_acquiring, _state_held, _state_releasing]:
		builder.add_state(state)
	for event_id: ShFsmEventId in [
		_event_acquire,
		_event_settled,
		_event_release,
		_event_release_finished,
		_event_cancel,
		_event_reset,
	]:
		builder.add_event(event_id)

	builder.add_transition(ShFsmTransition.new(&"acquire_from_free", _state_free, _event_acquire, _state_acquiring))
	builder.add_transition(ShFsmTransition.new(&"settle_hold", _state_acquiring, _event_settled, _state_held))
	builder.add_transition(ShFsmTransition.new(&"release_while_acquiring", _state_acquiring, _event_release, _state_releasing))
	builder.add_transition(ShFsmTransition.new(&"transfer_while_held", _state_held, _event_acquire, _state_acquiring))
	builder.add_transition(ShFsmTransition.new(&"release_while_held", _state_held, _event_release, _state_releasing))
	builder.add_transition(ShFsmTransition.new(&"reacquire_while_releasing", _state_releasing, _event_acquire, _state_acquiring))
	builder.add_transition(ShFsmTransition.new(&"finish_release", _state_releasing, _event_release_finished, _state_free))

	builder.add_transition(ShFsmTransition.new(&"cancel_acquiring", _state_acquiring, _event_cancel, _state_free))
	builder.add_transition(ShFsmTransition.new(&"cancel_held", _state_held, _event_cancel, _state_free))
	builder.add_transition(ShFsmTransition.new(&"cancel_releasing", _state_releasing, _event_cancel, _state_free))

	builder.add_transition(ShFsmTransition.new(&"reset_acquiring", _state_acquiring, _event_reset, _state_free))
	builder.add_transition(ShFsmTransition.new(&"reset_held", _state_held, _event_reset, _state_free))
	builder.add_transition(ShFsmTransition.new(&"reset_releasing", _state_releasing, _event_reset, _state_free))

	var built := builder.build(_state_free)
	if built.definition == null:
		push_error("ShPoseSlotFsm graph is invalid: %s" % ", ".join(built.errors))
		return null
	_shared_definition = built.definition
	return _shared_definition


func state_key() -> StringName:
	return _machine.current_state().key


func is_free() -> bool:
	return state_key() == STATE_FREE


func is_holding() -> bool:
	var key := state_key()
	return key == STATE_ACQUIRING or key == STATE_HELD


func is_releasing() -> bool:
	return state_key() == STATE_RELEASING


func advance(delta: float) -> void:
	if delta > 0.0 and is_finite(delta):
		_machine.advance(delta)


func send_acquire() -> bool:
	if state_key() == STATE_ACQUIRING:
		return true
	return _machine.send(ShFsmEvent.new(_event_acquire)).accepted


func send_settled() -> bool:
	return _machine.send(ShFsmEvent.new(_event_settled)).accepted


func send_release() -> bool:
	return _machine.send(ShFsmEvent.new(_event_release)).accepted


func send_release_finished() -> bool:
	return _machine.send(ShFsmEvent.new(_event_release_finished)).accepted


func send_cancel() -> bool:
	return _machine.send(ShFsmEvent.new(_event_cancel)).accepted


func send_reset() -> bool:
	if state_key() == STATE_FREE:
		return true
	return _machine.send(ShFsmEvent.new(_event_reset)).accepted
