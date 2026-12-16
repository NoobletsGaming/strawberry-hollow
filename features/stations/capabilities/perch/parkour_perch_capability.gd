@tool
class_name ParkourPerchCapability
extends ParkourStationPerchSupport

## Inspector-authored perch behavior for ordinary collision-ready geometry.

enum ApproachDirection {
	FRONT = 1,
	BACK = 2,
	LEFT = 4,
	RIGHT = 8,
}

@export_group("Perch")
@export var attachment_offset: Vector3 = Vector3.ZERO
@export var usable_radius: float = 0.32
@export var height_tolerance: float = 0.08
@export_flags("Front", "Back", "Left", "Right") var allowed_approach_directions: int = 15
@export var allow_hop_to: bool = true
@export var allow_hop_from: bool = true


func can_hop_to() -> bool:
	return allow_hop_to


func can_hop_from() -> bool:
	return allow_hop_from


func get_perch_attachment_world() -> Vector3:
	return to_global(attachment_offset)


func get_perch_surface_radius() -> float:
	return usable_radius


func allows_approach_contact(contact: ParkourStationContact, target: Vector3) -> bool:
	return _approach_is_allowed(contact, target)


func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	if not _contact_can_perch(contact):
		return null
	var anchor := get_perch_attachment_world()
	var distance := contact.actor_position.distance_to(anchor)
	return make_offer(contact, anchor, -distance)


func make_hop_offer(contact: ParkourStationContact, score_value: float) -> ParkourStationOffer:
	if not allow_hop_to or contact == null \
		or contact.opportunity != ParkourStationContact.Opportunity.HOP_TARGET \
		or not is_available():
		return null
	var anchor := get_perch_attachment_world()
	var delta := anchor - contact.actor_position
	var distance := delta.length()
	var limits := hop_distance_limits()
	if distance < limits.x or distance > limits.y:
		return null
	var horizontal_target := Vector3(delta.x, 0.0, delta.z)
	var approach := Vector3(contact.approach_direction.x, 0.0, contact.approach_direction.z)
	if horizontal_target.length_squared() > 0.0001 and approach.length_squared() > 0.0001 \
		and approach.normalized().dot(horizontal_target.normalized()) < hop_alignment_threshold():
		return null
	if not _approach_is_allowed(contact, anchor):
		return null
	return make_offer(contact, anchor, score_value)


func _station_configuration_is_valid() -> bool:
	return _dimensions_are_valid()


func _contact_can_perch(contact: ParkourStationContact) -> bool:
	if contact == null or contact.opportunity != ParkourStationContact.Opportunity.LANDING \
		or not is_available():
		return false
	if contact.support_body != null \
		and not owns_support_contact(contact.support_body, contact.support_shape_index):
		return false
	if usable_radius <= 0.0 or height_tolerance < 0.0:
		return false
	var attachment := get_perch_attachment_world()
	var offset := contact.actor_position - attachment
	if Vector2(offset.x, offset.z).length() > usable_radius + maxf(0.0, contact.capsule_radius):
		return false
	if absf(offset.y) > height_tolerance:
		return false
	if contact.normal.length_squared() > 0.0001 \
		and contact.normal.normalized().dot(Vector3.UP) < cos(deg_to_rad(45.0)):
		return false
	return _approach_is_allowed(contact, attachment)


func _approach_is_allowed(contact: ParkourStationContact, target: Vector3) -> bool:
	if allowed_approach_directions == 15:
		return true
	var side_world := contact.actor_position - target
	var side_local := global_basis.inverse() * Vector3(side_world.x, 0.0, side_world.z)
	if side_local.length_squared() <= 0.0001:
		var travel := contact.approach_direction
		side_local = global_basis.inverse() * Vector3(-travel.x, 0.0, -travel.z)
	if side_local.length_squared() <= 0.0001:
		return false
	var direction_flag: int
	if absf(side_local.x) > absf(side_local.z):
		direction_flag = ApproachDirection.LEFT if side_local.x < 0.0 else ApproachDirection.RIGHT
	else:
		direction_flag = ApproachDirection.FRONT if side_local.z < 0.0 else ApproachDirection.BACK
	return (allowed_approach_directions & direction_flag) != 0


func _dimensions_are_valid() -> bool:
	return attachment_offset.is_finite() \
		and is_finite(usable_radius) and usable_radius > 0.0 \
		and is_finite(height_tolerance) and height_tolerance >= 0.0 \
		and allowed_approach_directions > 0 and allowed_approach_directions <= 15


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()
	if not attachment_offset.is_finite():
		warnings.append("Attachment Offset must contain finite coordinates.")
	if not is_finite(usable_radius) or usable_radius <= 0.0:
		warnings.append("Usable Radius must be greater than zero.")
	if not is_finite(height_tolerance) or height_tolerance < 0.0:
		warnings.append("Height Tolerance cannot be negative.")
	if allowed_approach_directions <= 0:
		warnings.append("Enable at least one Allowed Approach Direction.")
	return warnings
