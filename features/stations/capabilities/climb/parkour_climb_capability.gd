@tool
class_name ParkourClimbCapability
extends ParkourStationCapability

## Reusable climbable-tower station capability.
## Attach as a child of a climbable assembly (such as ClimbTower) so
## ParkourStationInteractor can discover and mount it on any level.

@export var approach_radius: float = 3.8
@export var max_climb_height: float = 8.4


func get_station_mode() -> ParkourStationOffer.Mode:
	return ParkourStationOffer.Mode.CLIMB_TOWER


func get_registry_roles() -> int:
	return RegistryRole.CLIMB_TOWER


func get_climb_root() -> Node3D:
	var parent := get_parent() as Node3D
	if is_instance_valid(parent) and parent.is_in_group("climbable_wall"):
		return parent
	return parent


func is_climb_ready() -> bool:
	if not enabled or not is_inside_tree():
		return false
	var climb_root := get_climb_root()
	return is_instance_valid(climb_root) and climb_root.is_inside_tree() \
		and climb_root.is_in_group("climbable_wall")


func is_actor_within_approach_bounds(actor_world: Vector3) -> bool:
	if not is_climb_ready():
		return false
	var climb_root := get_climb_root()
	var local := climb_root.to_local(actor_world)
	if local.y < -0.6 or local.y > max_climb_height:
		return false
	return Vector2(local.x, local.z).length() <= approach_radius


func try_create_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	if contact == null or not is_climb_ready():
		return null
	if not is_actor_within_approach_bounds(contact.actor_position):
		return null
	var climb_root := get_climb_root()
	var offer := ParkourStationOffer.new(
		ParkourStationOffer.Mode.CLIMB_TOWER,
		self,
		self,
		contact,
		climb_root.global_position,
		priority,
		-contact.actor_position.distance_to(climb_root.global_position),
		str(get_path())
	)
	return offer
