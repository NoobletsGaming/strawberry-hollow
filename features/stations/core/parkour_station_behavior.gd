class_name ParkourStationBehavior
extends RefCounted

## One instance per actor. Evaluation must be repeatable and side-effect free.
## The interactor owns arbitration and emits lifecycle signals after commitment.

var character: ShCharacter3D
var _release_callback: Callable
var _owner_ref: WeakRef
var interactor: ParkourStationInteractor:
	get:
		return _owner_ref.get_ref() as ParkourStationInteractor if _owner_ref != null else null


func bind_lifecycle(owner: Node) -> bool:
	var previous_owner: Node = _owner_ref.get_ref() as Node if _owner_ref != null else null
	if is_instance_valid(previous_owner) and previous_owner != owner:
		return false
	_owner_ref = weakref(owner)
	return true


func begin_session(release: Callable) -> void:
	_release_callback = release


func end_session() -> void:
	_release_callback = Callable()


func evaluate(_offer: ParkourStationOffer) -> ParkourStationEntryResult:
	return ParkourStationEntryResult.reject(&"unsupported_mode")


## Validate mutable entry data before the coordinator interrupts a session.
func can_enter(_offer: ParkourStationOffer) -> bool:
	return true


## Return false without taking ownership if entry cannot be committed.
func enter(_offer: ParkourStationOffer) -> bool:
	return false


## Called once after the interactor commits the active mode and support.
func committed(_support: ParkourStationSupport) -> void:
	pass


func update(_delta: float, _support: ParkourStationSupport) -> void:
	pass


## Called once after the interactor clears the active session.
func exit(_reason: StringName, _support: ParkourStationSupport) -> void:
	pass


func movement_mode() -> StringName:
	return &"Locomotion"


func tick_cooldown(_delta: float) -> void:
	pass


## Called after the active station update and before ordinary idle probes.
func before_idle_motion(_jump_pressed: bool) -> void:
	pass


func try_airborne_entry(_registry: ParkourStationRegistry) -> bool:
	return false


func try_grounded_entry(_registry: ParkourStationRegistry) -> bool:
	return false


## Called after the ordinary idle probes when no station was entered.
func after_idle_motion(_registry: ParkourStationRegistry) -> void:
	pass


func reset() -> void:
	pass


func request_release(reason: StringName) -> void:
	if _release_callback.is_valid():
		_release_callback.call(reason)


## Input and focus changes are routed once per actor, even outside a session.
func handle_input(_event: InputEvent) -> void:
	pass


func clear_input() -> void:
	pass


## Presentation can continue after release without retaining an active station.
func after_motion(_delta: float) -> void:
	pass


## Offer an interaction for a non-floor contact, when supported by this behavior.
func make_side_offer(_capability: ParkourStationCapability, _contact: ParkourStationContact) -> ParkourStationOffer:
	return null
