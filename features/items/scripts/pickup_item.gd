extends Node3D

## World item that a player can pick up when it is visible and within reach.
signal picked_up(picker: PhysicsBody3D, item_id: StringName, accepted_count: int)

const GROUP := &"parkour_pickups"
const BLOCKING_MASK := 1 | 4 # World and Climbable

@export var reach: float = 1.2
@export var item_definition: ItemDefinition
@export_range(1, 999, 1) var quantity: int = 1
## Stable authored ID within a destination. Empty IDs are disposable pickups
## such as those in practice. A persistent pickup requires an adventure binding.
@export var placement_id: String = ""
## Zero keeps a harvested source empty. Positive values use world minutes.
@export_range(0.0, 10080.0, 0.1) var regrow_minutes := 0.0
var _taken := false
var _persistent_bound := false
var _initial_count := 0
## The loaded world, to announce pickups on its event bus. Handed down by the
## level (`LivingWorld.open()` binds the level's own pickups).
var _world_session: WorldSession

var remaining_count: int:
	get:
		return quantity


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_initial_count = quantity


func initial_count() -> int:
	return _initial_count if _initial_count > 0 else quantity


func bind_world_session(world_session: WorldSession) -> void:
	_world_session = world_session


func bind_inventory_record(record: AdventureInventoryRecord, destination: String) -> void:
	if placement_id.is_empty() or record == null:
		return
	quantity = record.pickup_remaining(destination, placement_id, item_definition, initial_count(), regrow_minutes)
	_persistent_bound = true
	visible = quantity > 0


func set_remote_balance(count: int) -> void:
	_persistent_bound = true
	_taken = count <= 0
	quantity = maxi(count, 0)
	visible = quantity > 0


## The host checks a remote actor's admitted pose against the same reach and
## obstruction rules used for the local character.
func is_reachable_from(origin: Vector3) -> bool:
	if not origin.is_finite() or not is_visible_in_tree() or quantity <= 0 \
			or origin.distance_squared_to(global_position) > reach * reach:
		return false
	if origin.is_equal_approx(global_position):
		return true
	var ray := PhysicsRayQueryParameters3D.create(origin, global_position, BLOCKING_MASK)
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func is_reachable(picker: PhysicsBody3D, origin: Vector3) -> bool:
	if not placement_id.is_empty() and not _persistent_bound:
		return false
	if _taken or not is_visible_in_tree() or origin.distance_squared_to(global_position) > reach * reach:
		return false
	if origin.is_equal_approx(global_position):
		return true
	var ray := PhysicsRayQueryParameters3D.create(origin, global_position, BLOCKING_MASK, [picker.get_rid()])
	ray.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func take(picker: PhysicsBody3D, origin: Vector3) -> void:
	if not placement_id.is_empty() or picker == null or not picker.has_method("accept_pickup"):
		return
	take_with_receiver(picker, origin, Callable(picker, &"accept_pickup"))


## Offer this pickup to an explicit receiver callable `(definition: ItemDefinition, count: int) -> int`
## so an adapter can own inventory mutations without adding game methods to a generic body.
func take_with_receiver(picker: PhysicsBody3D, origin: Vector3, accept_callback: Callable) -> int:
	if _taken or picker == null or item_definition == null or quantity <= 0:
		return 0
	if not accept_callback.is_valid() or not is_reachable(picker, origin):
		return 0
	_taken = true
	var accepted_count := int(accept_callback.call(item_definition, quantity))
	if accepted_count <= 0:
		_taken = false
		return 0
	accepted_count = mini(accepted_count, quantity)
	quantity -= accepted_count
	if quantity <= 0:
		_taken = true
		hide()
		if placement_id.is_empty():
			queue_free()
	else:
		_taken = false
	_report_pickup(picker, accepted_count)
	return accepted_count


## After the actor's inventory accepted `accepted_count`: the local signal,
## then the world's announcement.
func _report_pickup(picker: PhysicsBody3D, accepted_count: int) -> void:
	picked_up.emit(picker, item_definition.id, accepted_count)
	if not is_instance_valid(_world_session):
		return
	var events := WorldEventsService.events_of(_world_session)
	if events != null:
		events.announce_item_picked_up(_world_session.interest.key_of(picker), item_definition.id,
				accepted_count, global_position)
