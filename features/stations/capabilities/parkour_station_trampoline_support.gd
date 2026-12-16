@tool
class_name ParkourStationTrampolineSupport
extends ParkourStationCapability

## Typed support interface for a trampoline contact and committed bounce.


func requires_support_collision() -> bool:
	return true


func requires_upright_transform() -> bool:
	return true


func get_base_bounce_velocity() -> float:
	return 9.0


func get_super_bounce_multiplier() -> float:
	return 1.45


func on_bounce_accepted() -> void:
	pass


func get_bounce_attachment_world() -> Vector3:
	return global_position


func get_usable_radius() -> float:
	return 0.98


func set_compression_depth(_depth: float) -> void:
	pass


func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	return make_offer(contact)
