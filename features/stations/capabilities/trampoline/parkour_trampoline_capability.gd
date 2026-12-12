@tool
class_name ParkourTrampolineCapability
extends ParkourStationTrampolineSupport

## Inspector-authored trampoline behavior for ordinary collision-ready geometry.

signal bounce_accepted

enum ApproachDirection {
	FRONT = 1,
	BACK = 2,
	LEFT = 4,
	RIGHT = 8,
}

@export_group("Trampoline")
@export var base_bounce_velocity: float = 10.40
@export var super_bounce_multiplier: float = 1.22
@export var attachment_offset: Vector3 = Vector3.ZERO
@export var usable_radius: float = 0.98
@export var height_tolerance: float = 0.08
@export_flags("Front", "Back", "Left", "Right") var allowed_approach_directions: int = 15


func get_station_mode() -> ParkourStationOffer.Mode:
	return ParkourStationOffer.Mode.TRAMPOLINE


func get_base_bounce_velocity() -> float:
	return base_bounce_velocity


func get_super_bounce_multiplier() -> float:
	return super_bounce_multiplier


func get_bounce_attachment_world() -> Vector3:
	return to_global(attachment_offset)


func on_bounce_accepted() -> void:
	bounce_accepted.emit()


func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	if not _contact_can_bounce(contact):
		return null
	var attachment := get_bounce_attachment_world()
	return make_offer(contact, attachment, -contact.actor_position.distance_to(attachment))


func is_available() -> bool:
	return enabled and is_inside_tree() and _dimensions_are_valid() \
		and has_valid_support_collision()


func _contact_can_bounce(contact: ParkourStationContact) -> bool:
	if contact == null or contact.opportunity != ParkourStationContact.Opportunity.LANDING \
		or not is_available():
		return false
	if contact.support_body != null \
		and not owns_support_contact(contact.support_body, contact.support_shape_index):
		return false
	var attachment := get_bounce_attachment_world()
	var offset := contact.actor_position - attachment
	if Vector2(offset.x, offset.z).length() > usable_radius + maxf(0.0, contact.capsule_radius):
		return false
	if absf(offset.y) > height_tolerance:
		return false
	if contact.normal.length_squared() > 0.0001 \
		and contact.normal.normalized().dot(Vector3.UP) < cos(deg_to_rad(45.0)):
		return false
	return _approach_is_allowed(contact, global_position)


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
	return _vector_is_finite(attachment_offset) \
		and is_finite(base_bounce_velocity) and base_bounce_velocity > 0.0 \
		and is_finite(super_bounce_multiplier) and super_bounce_multiplier > 0.0 \
		and is_finite(usable_radius) and usable_radius > 0.0 \
		and is_finite(height_tolerance) and height_tolerance >= 0.0 \
		and allowed_approach_directions > 0


func _vector_is_finite(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()
	if not _vector_is_finite(attachment_offset):
		warnings.append("Attachment Offset must contain finite coordinates.")
	if not is_finite(base_bounce_velocity) or base_bounce_velocity <= 0.0:
		warnings.append("Base Bounce Velocity must be greater than zero.")
	if not is_finite(super_bounce_multiplier) or super_bounce_multiplier <= 0.0:
		warnings.append("Super Bounce Multiplier must be greater than zero.")
	if not is_finite(usable_radius) or usable_radius <= 0.0:
		warnings.append("Usable Radius must be greater than zero.")
	if not is_finite(height_tolerance) or height_tolerance < 0.0:
		warnings.append("Height Tolerance cannot be negative.")
	if allowed_approach_directions <= 0:
		warnings.append("Enable at least one Allowed Approach Direction.")
	return warnings
