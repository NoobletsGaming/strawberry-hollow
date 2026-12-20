@tool
class_name ParkourClimbWallCapability
extends ParkourStationCapability

## A wall of separate holds climbed as one station. Add each hold's lip with
## `add_hold`, or `add_box_hold` for a box-shaped body. A climber catches a hold
## from the air, shimmies along it and stops at its ends, hops up, down or
## sideways to a hold in reach, and climbs out onto a `top_out` hold.
##
## Bodies passed to `claim_body` (and every hold body) belong to this station,
## so a character's general ledge or wall-run traversal leaves them alone.

@export_group("Hang")
## Feet sit this far out from the lip while hanging. Close enough that the
## chest rests near the wall and the feet can brace on the holds below.
@export_range(0.05, 0.6, 0.01, "suffix:m") var hang_wall_distance: float = 0.12
## Feet sit this far below the lip while hanging.
@export_range(0.4, 2.0, 0.01, "suffix:m") var hang_feet_drop: float = 1.18
@export_range(0.3, 3.0, 0.05, "suffix:m/s") var shimmy_speed: float = 1.2
## Hip height above the feet and hip-to-sole leg reach of the climber, used
## to find surfaces her feet can brace on. The defaults suit New Chibi.
@export_range(0.1, 1.2, 0.01, "suffix:m") var brace_hip_height: float = 0.31
@export_range(0.1, 1.2, 0.01, "suffix:m") var brace_leg_reach: float = 0.22

@export_group("Catch")
## A falling or rising climber catches a lip between these heights above her feet.
@export var catch_lip_height: Vector2 = Vector2(0.85, 1.85)
## The furthest the feet may be out from the lip to catch it.
@export_range(0.1, 1.5, 0.01, "suffix:m") var catch_reach: float = 0.75

@export_group("Hops")
## The furthest lip, measured from hand to hand, reachable by a hop.
@export_range(0.3, 2.0, 0.01, "suffix:m") var hop_reach_up: float = 1.10
@export_range(0.3, 2.0, 0.01, "suffix:m") var hop_reach_down: float = 1.10
@export_range(0.2, 2.0, 0.01, "suffix:m") var hop_reach_side: float = 1.05

var _holds: Array[ParkourClimbHold] = []
var _claimed_ids: Dictionary[int, bool] = {}


func get_station_mode() -> ParkourStationOffer.Mode:
	return ParkourStationOffer.Mode.CLIMB_WALL


func get_registry_roles() -> int:
	return ParkourStationCapability.RegistryRole.CLIMB_WALL


func is_available() -> bool:
	return enabled and is_inside_tree() and not is_queued_for_deletion() and not _holds.is_empty()


## Register a lip from `a_world` to `b_world` along the top front edge of `body`.
func add_hold(
	body: Node3D,
	a_world: Vector3,
	b_world: Vector3,
	normal_world: Vector3,
	top_out: bool = false,
	label: String = ""
) -> ParkourClimbHold:
	if not is_instance_valid(body) or not a_world.is_finite() or not b_world.is_finite() \
		or Vector3(normal_world.x, 0.0, normal_world.z).length_squared() < 0.0001:
		return null
	var hold := ParkourClimbHold.new(body, a_world, b_world, normal_world, top_out, label)
	_holds.append(hold)
	claim_body(body)
	return hold


## Register the lip of an axis-aligned box hold facing `normal_world`. Its
## length runs left to right as seen by a climber facing the wall.
func add_box_hold(
	body: Node3D,
	center_world: Vector3,
	size: Vector3,
	normal_world: Vector3,
	top_out: bool = false
) -> ParkourClimbHold:
	var normal := Vector3(normal_world.x, 0.0, normal_world.z).normalized()
	var along := normal.cross(Vector3.DOWN).normalized() # climber's right
	var half_depth := absf(size.dot(Vector3(absf(normal.x), 0.0, absf(normal.z)))) * 0.5
	var half_length := absf(size.dot(Vector3(absf(along.x), 0.0, absf(along.z)))) * 0.5
	var lip := center_world + normal * half_depth + Vector3.UP * size.y * 0.5
	return add_hold(body, lip - along * half_length, lip + along * half_length, normal, top_out, String(body.name))


func clear_holds() -> void:
	_holds.clear()
	_claimed_ids.clear()


func claim_body(body: Node) -> void:
	if is_instance_valid(body):
		_claimed_ids[body.get_instance_id()] = true


func claims_body(body: Object) -> bool:
	return body != null and is_instance_valid(body) and _claimed_ids.has(body.get_instance_id())


func get_holds() -> Array[ParkourClimbHold]:
	return _holds


func hold_named(label: String) -> ParkourClimbHold:
	for hold in _holds:
		if hold.label == label:
			return hold
	return null


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()
	if catch_lip_height.x >= catch_lip_height.y:
		warnings.append("Catch Lip Height needs a lower minimum than maximum.")
	return warnings
