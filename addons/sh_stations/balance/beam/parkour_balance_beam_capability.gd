@tool
class_name ParkourBalanceBeamCapability
extends ParkourStationBalanceSupport

## Balancing behavior for a straight, cylindrical route over ordinary collision.
## Local -Z is the default travel axis. The capability does not create collision.

@export var route_start_offset := Vector3.ZERO:
	set(value):
		route_start_offset = value
		_route_dirty = true
		if is_inside_tree():
			update_configuration_warnings()
@export var route_end_offset := Vector3(0.0, 0.0, -8.0):
	set(value):
		route_end_offset = value
		_route_dirty = true
		if is_inside_tree():
			update_configuration_warnings()
## Distance along the route from its start to the usable start and end.
@export var usable_span := Vector2(0.0, 8.0):
	set(value):
		usable_span = value
		if is_inside_tree():
			update_configuration_warnings()
@export_range(0.01, 1.0, 0.01, "or_less", "or_greater") var beam_radius := 0.14:
	set(value):
		beam_radius = value
		if is_inside_tree():
			update_configuration_warnings()
@export_range(0.01, 0.5, 0.01, "or_less", "or_greater") var landing_height_tolerance := 0.10
@export_range(0.0, 0.2, 0.005, "or_less", "or_greater") var landing_overhang := 0.025
@export_range(0.0, 5.0, 0.05, "or_less", "or_greater") var max_landing_impact_speed := 1.5

var _route_dirty := true
var _route_valid := false
var _route_length := 0.0
var _route_axis := Vector3.ZERO
var _route_up := Vector3.UP
var _route_lateral := Vector3.RIGHT
var _route_basis := Basis.IDENTITY


func _ready() -> void:
	_ensure_route()


func get_station_mode() -> ParkourStationOffer.Mode:
	return ParkourStationOffer.Mode.BALANCE_BEAM


func _station_configuration_is_valid() -> bool:
	return route_start_offset.is_finite() and route_end_offset.is_finite() \
		and _ensure_route() and _has_valid_usable_span() \
		and is_finite(beam_radius) and beam_radius > 0.0 \
		and is_finite(landing_height_tolerance) and landing_height_tolerance >= 0.0 \
		and is_finite(landing_overhang) and landing_overhang >= 0.0 \
		and is_finite(max_landing_impact_speed) and max_landing_impact_speed >= 0.0


func accepts_contact(contact: ParkourStationContact) -> bool:
	return contact != null and super.accepts_contact(contact)


func get_balance_length() -> float:
	if not _ensure_route() or beam_radius <= 0.0 or not _has_valid_usable_span():
		return 0.0
	var usable := _usable_range()
	return usable.y - usable.x


func get_balance_radius() -> float:
	return maxf(0.0, beam_radius)


func get_balance_progress(world_position: Vector3) -> float:
	if not _ensure_route() or get_balance_length() <= 0.0:
		return 0.0
	var local_position := to_local(world_position) - route_start_offset
	var distance := local_position.dot(_route_axis) - _usable_range().x
	return clampf(distance, 0.0, get_balance_length())


func get_balance_feet_at(progress: float) -> Vector3:
	if not _ensure_route() or get_balance_length() <= 0.0:
		return global_position
	var distance := _usable_range().x + clampf(progress, 0.0, get_balance_length())
	return to_global(route_start_offset + _route_axis * distance + _route_up * beam_radius)


func get_balance_axis_at(_progress: float) -> Vector3:
	if not _ensure_route():
		return -global_basis.z.normalized()
	return (global_basis * _route_axis).normalized()


func get_balance_foot_surface(at: Vector3) -> Transform3D:
	if not _ensure_route() or get_balance_length() <= 0.0:
		return global_transform
	var along := _usable_range().x + clampf(at.x, 0.0, get_balance_length())
	var lateral_offset := at.z * beam_radius
	var height := sqrt(maxf(0.0, beam_radius * beam_radius - lateral_offset * lateral_offset))
	var local_center := route_start_offset + _route_axis * along
	var local_position := local_center + _route_lateral * lateral_offset
	local_position += _route_up * (at.y + height)
	var rolled := Basis(_route_axis, atan2(lateral_offset, height)) * _route_basis
	return get_global_transform_interpolated() * Transform3D(rolled, local_position)


func get_balance_grip_normal(_wrist: Vector3, _progress: float) -> Vector3:
	if not _ensure_route():
		return global_basis.x.normalized()
	return (global_basis * _route_lateral).normalized()


func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	if not accepts_contact(contact) or contact.movement_mode != &"Locomotion" \
		or (not contact.was_on_floor and contact.impact_velocity > max_landing_impact_speed):
		return null
	var route_valid := _ensure_route()
	var usable := _usable_range()
	if not route_valid or beam_radius <= 0.0 or usable.y <= usable.x:
		return null
	var local_feet := to_local(contact.actor_position)
	var relative := local_feet - route_start_offset
	var physical_progress := relative.dot(_route_axis)
	var lateral := relative.dot(_route_lateral)
	var height := relative.dot(_route_up)
	var overhang := contact.capsule_radius + landing_overhang
	if absf(height - beam_radius) > landing_height_tolerance \
		or absf(lateral) > beam_radius + overhang \
		or physical_progress < usable.x - overhang \
		or physical_progress > usable.y + overhang:
		return null
	var progress := clampf(physical_progress - usable.x, 0.0, usable.y - usable.x)
	return make_offer(contact, get_balance_feet_at(progress), -absf(lateral))


func _ensure_route() -> bool:
	if not _route_dirty:
		return _route_valid
	_route_dirty = false
	if not route_start_offset.is_finite() or not route_end_offset.is_finite():
		_route_valid = false
		_route_length = 0.0
		return false
	var offset := route_end_offset - route_start_offset
	_route_length = offset.length()
	_route_valid = is_finite(_route_length) and _route_length > 0.0001
	if not _route_valid:
		return false
	_route_axis = offset / _route_length
	var projected_up := Vector3.UP - _route_axis * Vector3.UP.dot(_route_axis)
	if projected_up.length_squared() <= 0.0001:
		_route_valid = false
		return false
	_route_up = projected_up.normalized()
	_route_basis = Basis.looking_at(_route_axis, _route_up)
	_route_lateral = _route_basis.x.normalized()
	_route_valid = true
	return _route_valid


func _usable_range() -> Vector2:
	if not _ensure_route() or not _has_valid_usable_span():
		return Vector2.ZERO
	var start := usable_span.x
	var end := usable_span.y
	return Vector2(start, end)


func _has_valid_usable_span() -> bool:
	return is_finite(usable_span.x) and is_finite(usable_span.y) \
		and usable_span.x >= 0.0 and usable_span.y > usable_span.x \
		and usable_span.y <= _route_length


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()
	if not route_start_offset.is_finite() or not route_end_offset.is_finite() or not _ensure_route():
		warnings.append("Set nonzero, nonvertical route offsets to define the beam axis.")
	if not _has_valid_usable_span():
		warnings.append("Set Usable Span to an increasing range within the route length.")
	if not is_finite(beam_radius) or beam_radius <= 0.0:
		warnings.append("Beam Radius must be finite and greater than zero.")
	if not is_finite(landing_height_tolerance) or landing_height_tolerance < 0.0:
		warnings.append("Landing Height Tolerance must be finite and nonnegative.")
	if not is_finite(landing_overhang) or landing_overhang < 0.0:
		warnings.append("Landing Overhang must be finite and nonnegative.")
	if not is_finite(max_landing_impact_speed) or max_landing_impact_speed < 0.0:
		warnings.append("Maximum Landing Impact Speed must be finite and nonnegative.")
	return warnings
