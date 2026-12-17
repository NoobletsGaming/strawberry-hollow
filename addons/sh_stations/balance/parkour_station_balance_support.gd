@tool
class_name ParkourStationBalanceSupport
extends ParkourStationCapability

## Typed support interface shared by beams and balance ropes.


func requires_support_collision() -> bool:
	return true


func requires_upright_transform() -> bool:
	return true


func get_balance_length() -> float:
	return 0.0


func get_registry_roles() -> int:
	if get_station_mode() == ParkourStationOffer.Mode.BALANCE_ROPE:
		return ParkourStationCapability.RegistryRole.BALANCE_ENDPOINT
	return ParkourStationCapability.RegistryRole.NONE


func get_balance_radius() -> float:
	return 0.0


func get_balance_progress(world_position: Vector3) -> float:
	return 0.0


func get_balance_feet_at(progress: float) -> Vector3:
	return global_position + Vector3.FORWARD * progress


func get_balance_axis_at(_progress: float) -> Vector3:
	return -global_basis.z.normalized()


func get_balance_foot_surface(_at: Vector3) -> Transform3D:
	return global_transform


func get_balance_bend_at(_progress: float, _reach: float) -> ParkourStationBalanceBend:
	return null


func get_balance_bend_exit_distance() -> float:
	return 0.34


func get_balance_grip_reach_distance() -> float:
	return 0.23


func get_balance_grip_radius() -> float:
	return 0.0


func get_balance_grip(
	_side: int, _previous_progress: float, _progress: float, _direction: float
) -> Vector4:
	return Vector4.ZERO


func get_balance_grip_normal(_wrist: Vector3, _progress: float) -> Vector3:
	return global_basis.x.normalized()


func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	if contact == null or get_balance_length() <= 0.0:
		return null
	var progress := get_balance_progress(contact.actor_position)
	return make_offer(contact, get_balance_feet_at(progress))


func make_endpoint_offers(contact: ParkourStationContact) -> Array[ParkourStationOffer]:
	var offers: Array[ParkourStationOffer] = []
	return offers
