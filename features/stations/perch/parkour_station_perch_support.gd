@tool
class_name ParkourStationPerchSupport
extends ParkourStationCapability

## Typed support interface for perch entry and hops.


func requires_support_collision() -> bool:
	return true


func requires_upright_transform() -> bool:
	return true


func get_station_mode() -> ParkourStationOffer.Mode:
	return ParkourStationOffer.Mode.PERCH


func get_registry_roles() -> int:
	return ParkourStationCapability.RegistryRole.PERCH_HOP_TARGET


func get_perch_attachment_world() -> Vector3:
	return global_position


func get_perch_surface_radius() -> float:
	return 0.18


func can_hop_to() -> bool:
	return true


func can_hop_from() -> bool:
	return true


func hop_distance_limits() -> Vector2:
	return Vector2(0.8, 6.5)


func hop_alignment_threshold() -> float:
	return 0.45


func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	return make_offer(contact, get_perch_attachment_world())


func make_hop_offer(contact: ParkourStationContact, score_value: float) -> ParkourStationOffer:
	return make_offer(contact, get_perch_attachment_world(), score_value)
