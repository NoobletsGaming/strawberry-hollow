@tool
class_name ParkourBalanceRopeCapability
extends ParkourStationBalanceSupport

## Ordered balance route over ordinary posts or anchor markers.
## Anchor Node3D origins and per-post offsets define the rope attachment points.

const DEFAULT_GRIP_HEIGHT := 0.53
const DEFAULT_GRIP_RADIUS := 0.132
const DEFAULT_ROPE_RADIUS := 0.048
const DEFAULT_LANDING_EXTRA_REACH := 0.055
const DEFAULT_ENDPOINT_HEIGHT_TOLERANCE := 0.10
const DEFAULT_MIN_APPROACH_DOT := 0.45
const DEFAULT_MAX_LANDING_IMPACT_SPEED := 1.5
const GUIDE_APPROACH_REACH_SCALE := 1.9
const ROUTE_GEOMETRY := preload("res://addons/sh_stations/balance/rope/balance_rope_path.gd")

@export var ordered_post_paths: Array[NodePath] = []
@export var attachment_offsets: PackedVector3Array = PackedVector3Array()
@export var grip_heights: PackedFloat32Array = PackedFloat32Array()
## Meter offsets along the generated route; a zero end uses the route end.
@export var usable_span := Vector2.ZERO
@export_range(0.01, 0.3, 0.005, "or_less", "or_greater") var rope_radius := DEFAULT_ROPE_RADIUS
@export_range(0.01, 0.5, 0.01, "or_less", "or_greater") var grip_reach := 0.23
@export_range(0.01, 0.4, 0.005, "or_less", "or_greater") var grip_radius := DEFAULT_GRIP_RADIUS
@export_range(0.0, 1.0, 0.005, "or_less", "or_greater") var landing_extra_reach := DEFAULT_LANDING_EXTRA_REACH
@export_range(0.01, 1.0, 0.01, "or_less", "or_greater") var landing_height_tolerance := 0.10
@export_range(0.0, 1.0, 0.005, "or_less", "or_greater") var endpoint_extra_reach := DEFAULT_LANDING_EXTRA_REACH
@export_range(0.01, 0.5, 0.01, "or_less", "or_greater") var endpoint_height_tolerance := DEFAULT_ENDPOINT_HEIGHT_TOLERANCE
@export_range(0.0, 1.0, 0.01, "or_less", "or_greater") var minimum_approach_dot := DEFAULT_MIN_APPROACH_DOT
@export_range(0.0, 5.0, 0.05, "or_less", "or_greater") var max_landing_impact_speed := DEFAULT_MAX_LANDING_IMPACT_SPEED

var _geometry: BalanceRopePath = ROUTE_GEOMETRY.new()
var _cached_anchors := PackedVector3Array()
var _cached_grip_heights := PackedFloat32Array()


func _ready() -> void:
	set_process(Engine.is_editor_hint())
	_refresh_geometry()


func _process(_delta: float) -> void:
	_refresh_geometry()


func get_station_mode() -> ParkourStationOffer.Mode:
	return ParkourStationOffer.Mode.BALANCE_ROPE


func _station_configuration_is_valid() -> bool:
	if not _dimensions_are_valid() or not _ensure_geometry():
		return false
	var usable := _usable_range()
	return usable.y > usable.x


func accepts_contact(contact: ParkourStationContact) -> bool:
	return contact != null and super.accepts_contact(contact)


func get_balance_length() -> float:
	if not _ensure_geometry() or rope_radius <= 0.0 or grip_reach <= 0.0 or grip_radius <= 0.0:
		return 0.0
	var usable := _usable_range()
	return usable.y - usable.x


func get_balance_radius() -> float:
	return maxf(0.0, rope_radius)


func get_balance_grip_radius() -> float:
	return maxf(0.0, grip_radius)


func get_balance_grip_reach_distance() -> float:
	return grip_reach * GUIDE_APPROACH_REACH_SCALE


func get_balance_progress(world_position: Vector3) -> float:
	if not _ensure_geometry() or get_balance_length() <= 0.0:
		return 0.0
	var usable := _usable_range()
	var route_distance: float = _geometry.nearest_distance(to_local(world_position))
	return clampf(route_distance - usable.x, 0.0, usable.y - usable.x)


func get_balance_feet_at(progress: float) -> Vector3:
	if not _ensure_geometry() or get_balance_length() <= 0.0:
		return global_position
	var usable := _usable_range()
	var route_distance := usable.x + clampf(progress, 0.0, usable.y - usable.x)
	return to_global(_geometry.at(route_distance))


func get_balance_axis_at(progress: float) -> Vector3:
	if not _ensure_geometry() or get_balance_length() <= 0.0:
		return -global_basis.z.normalized()
	var usable := _usable_range()
	var route_distance := usable.x + clampf(progress, 0.0, usable.y - usable.x)
	var axis := global_basis * _geometry.tangent_at(route_distance)
	axis.y = 0.0
	return axis.normalized()


func get_balance_foot_surface(at: Vector3) -> Transform3D:
	if not _ensure_geometry() or get_balance_length() <= 0.0:
		return global_transform
	var usable := _usable_range()
	var progress := clampf(at.x, 0.0, usable.y - usable.x)
	var route_distance := usable.x + progress
	var axis: Vector3 = _geometry.tangent_at(route_distance)
	var lateral_axis := axis.cross(Vector3.UP).normalized()
	var lateral_offset := at.z * rope_radius
	var height := sqrt(maxf(0.0, rope_radius * rope_radius - lateral_offset * lateral_offset))
	var basis_at := Basis.looking_at(axis)
	basis_at = Basis(axis, atan2(lateral_offset, height)) * basis_at
	var center: Vector3 = _geometry.at(route_distance) + lateral_axis * lateral_offset
	center.y += at.y + height - rope_radius
	return get_global_transform_interpolated() * Transform3D(basis_at, center)


func get_balance_bend_at(progress: float, reach: float) -> ParkourStationBalanceBend:
	if not _ensure_geometry() or get_balance_length() <= 0.0:
		return null
	var usable := _usable_range()
	var route_distance := usable.x + clampf(progress, 0.0, usable.y - usable.x)
	var bend = _geometry.bend_at(route_distance, maxf(0.0, reach))
	if bend == null or bend.end < usable.x - reach or bend.start > usable.y + reach:
		return null
	var identity := _geometry.bends.find(bend)
	var bend_center: Vector3 = bend.center
	var bend_grip_height: float = bend.grip_height
	var world_center: Vector3 = to_global(bend_center) + Vector3.UP * bend_grip_height
	return ParkourStationBalanceBend.new(
		identity,
		clampf(bend.start - usable.x, 0.0, usable.y - usable.x),
		clampf(bend.end - usable.x, 0.0, usable.y - usable.x),
		world_center,
		int(signf(bend.turn)),
		bend_grip_height
	)


func get_balance_grip(
	side: int, previous_progress: float, progress: float, direction: float
) -> Vector4:
	var sample_progress := lerpf(previous_progress, progress, Engine.get_physics_interpolation_fraction())
	var bend := get_balance_bend_at(sample_progress, get_balance_grip_reach_distance())
	if bend == null or side != (0 if bend.turn * direction > 0.0 else 1):
		return Vector4.ZERO
	var lead_reach := get_balance_grip_reach_distance()
	var start_reach := lead_reach if direction > 0.0 else grip_reach
	var end_reach := grip_reach if direction > 0.0 else lead_reach
	var weight := smoothstep(bend.start - start_reach, bend.start, sample_progress) \
		* (1.0 - smoothstep(bend.end, bend.end + end_reach, sample_progress))
	var contact := get_balance_feet_at(clampf(sample_progress, bend.start, bend.end))
	var radial := contact - bend.center
	radial.y = 0.0
	if radial.length_squared() <= 0.000001:
		return Vector4.ZERO
	var wrist := bend.center + radial.normalized() * (grip_radius + 0.032)
	return Vector4(wrist.x, wrist.y, wrist.z, weight)


func get_balance_grip_normal(wrist: Vector3, progress: float) -> Vector3:
	var bend := get_balance_bend_at(progress, get_balance_grip_reach_distance() + 0.04)
	if bend == null:
		return global_basis.x.normalized()
	var radial := wrist - bend.center
	radial.y = 0.0
	return radial.normalized() if radial.length_squared() > 0.000001 else global_basis.x.normalized()


func make_landing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	if not accepts_contact(contact) or contact.movement_mode != &"Locomotion" \
		or (not contact.was_on_floor and contact.impact_velocity > max_landing_impact_speed):
		return null
	if not _ensure_geometry() or get_balance_length() <= 0.0:
		return null
	var local_feet := to_local(contact.actor_position)
	var route_distance: float = _geometry.nearest_distance(local_feet)
	var offset: Vector3 = local_feet - _geometry.at(route_distance)
	if absf(offset.y) > landing_height_tolerance \
		or Vector2(offset.x, offset.z).length() > contact.capsule_radius + landing_extra_reach:
		return null
	var progress := clampf(route_distance - _usable_range().x, 0.0, get_balance_length())
	return make_offer(contact, get_balance_feet_at(progress), -offset.length())


func make_endpoint_offers(contact: ParkourStationContact) -> Array[ParkourStationOffer]:
	var offers: Array[ParkourStationOffer] = []
	if not accepts_contact(contact) or contact.movement_mode != &"Locomotion" \
		or (not contact.was_on_floor and contact.impact_velocity > max_landing_impact_speed) \
		or not _ensure_geometry():
		return offers
	var length := get_balance_length()
	if length <= 0.0 or contact.approach_direction.length_squared() < 0.16:
		return offers
	for endpoint in 2:
		var at_start := endpoint == 0
		var progress := 0.0 if at_start else length
		var target := get_balance_feet_at(progress)
		var offset := contact.actor_position - target
		var horizontal_distance := Vector2(offset.x, offset.z).length()
		if absf(offset.y) > endpoint_height_tolerance \
			or horizontal_distance > contact.capsule_radius + endpoint_extra_reach:
			continue
		var inward := get_balance_axis_at(progress) * (1.0 if at_start else -1.0)
		if contact.approach_direction.normalized().dot(inward) < minimum_approach_dot:
			continue
		var endpoint_contact := _copy_contact(contact, target)
		endpoint_contact.opportunity = ParkourStationContact.Opportunity.ENDPOINT
		offers.append(make_offer(endpoint_contact, target, -horizontal_distance))
	return offers


func _ensure_geometry() -> bool:
	if not is_inside_tree() or ordered_post_paths.size() < 2 \
		or attachment_offsets.size() > ordered_post_paths.size() \
		or grip_heights.size() > ordered_post_paths.size():
		_clear_geometry()
		return false
	var anchors := PackedVector3Array()
	var heights := PackedFloat32Array()
	for index in ordered_post_paths.size():
		var post := get_node_or_null(ordered_post_paths[index]) as Node3D
		if post == null or post.is_queued_for_deletion() \
			or not ParkourStationCapability.is_transform_supported(post.global_transform):
			_clear_geometry()
			return false
		var offset := attachment_offsets[index] if index < attachment_offsets.size() else Vector3.ZERO
		var height := grip_heights[index] if index < grip_heights.size() else DEFAULT_GRIP_HEIGHT
		if not offset.is_finite() or not is_finite(height) or height < 0.0:
			_clear_geometry()
			return false
		var world_anchor := post.to_global(offset)
		anchors.append(to_local(world_anchor))
		heights.append(height)
	if anchors != _cached_anchors or heights != _cached_grip_heights:
		_cached_anchors = anchors
		_cached_grip_heights = heights
		_geometry.build(anchors, heights)
	return _geometry.points.size() >= 2 and _geometry.length > 0.0


func _refresh_geometry() -> void:
	_ensure_geometry()
	update_configuration_warnings()


func _clear_geometry() -> void:
	_cached_anchors = PackedVector3Array()
	_cached_grip_heights = PackedFloat32Array()
	if not _geometry.points.is_empty() or not is_zero_approx(_geometry.length):
		_geometry.build(PackedVector3Array(), PackedFloat32Array())


func _usable_range() -> Vector2:
	var route_length: float = _geometry.length
	if not is_finite(route_length) or not is_finite(usable_span.x) \
		or not is_finite(usable_span.y) or route_length <= 0.0 \
		or usable_span.x < 0.0 or usable_span.y < 0.0 \
		or usable_span.x >= route_length:
		return Vector2.ZERO
	if usable_span.y > 0.0 and (usable_span.y <= usable_span.x or usable_span.y > route_length):
		return Vector2.ZERO
	var start := usable_span.x
	var end := route_length if is_zero_approx(usable_span.y) else usable_span.y
	return Vector2(start, end)


func _dimensions_are_valid() -> bool:
	return is_finite(rope_radius) and rope_radius > 0.0 \
		and is_finite(grip_reach) and grip_reach > 0.0 \
		and is_finite(grip_radius) and grip_radius > 0.0 \
		and is_finite(landing_extra_reach) and landing_extra_reach >= 0.0 \
		and is_finite(landing_height_tolerance) and landing_height_tolerance >= 0.0 \
		and is_finite(endpoint_extra_reach) and endpoint_extra_reach >= 0.0 \
		and is_finite(endpoint_height_tolerance) and endpoint_height_tolerance >= 0.0 \
		and is_finite(minimum_approach_dot) and minimum_approach_dot >= 0.0 \
		and minimum_approach_dot <= 1.0 \
		and is_finite(max_landing_impact_speed) and max_landing_impact_speed >= 0.0


func _copy_contact(source: ParkourStationContact, target: Vector3) -> ParkourStationContact:
	var copy := ParkourStationContact.new(
		source.opportunity,
		source.position,
		source.normal,
		source.incoming_velocity,
		source.approach_direction,
		source.impact_velocity,
		source.was_on_floor,
		target
	)
	copy.actor_position = source.actor_position
	copy.capsule_center = source.capsule_center
	copy.actor_velocity = source.actor_velocity
	copy.actor_forward = source.actor_forward
	copy.capsule_radius = source.capsule_radius
	copy.movement_mode = source.movement_mode
	copy.physics_frame = source.physics_frame
	return copy


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()
	if ordered_post_paths.size() < 2:
		warnings.append("Assign at least two ordered route anchor paths.")
		return warnings
	var anchors := PackedVector3Array()
	for index in ordered_post_paths.size():
		var post := get_node_or_null(ordered_post_paths[index]) as Node3D
		if post == null:
			warnings.append("Every ordered route anchor path must resolve to a Node3D.")
			return warnings
		if not ParkourStationCapability.is_transform_supported(post.global_transform):
			warnings.append("Route anchors must use unit scale without reflection or shear.")
			return warnings
		var offset := attachment_offsets[index] if index < attachment_offsets.size() else Vector3.ZERO
		anchors.append(to_local(post.to_global(offset)))
	if attachment_offsets.size() > ordered_post_paths.size():
		warnings.append("Remove unused attachment offsets beyond the ordered anchor list.")
	if grip_heights.size() > ordered_post_paths.size():
		warnings.append("Remove unused grip heights beyond the ordered anchor list.")
	var route_error: String = BalanceRopePath.validation_error(anchors)
	if not _ensure_geometry():
		warnings.append(route_error if not route_error.is_empty() else "The ordered anchors do not form a usable route.")
	var usable := _usable_range()
	if usable.y <= usable.x or usable_span.x < 0.0 or usable_span.y < 0.0 \
		or (usable_span.y > 0.0 and usable_span.y <= usable_span.x) \
		or usable_span.x >= _geometry.length or usable_span.y > _geometry.length:
		warnings.append("Usable Span must include a positive section of the route.")
	if not is_finite(rope_radius) or rope_radius <= 0.0 \
		or not is_finite(grip_reach) or grip_reach <= 0.0 \
		or not is_finite(grip_radius) or grip_radius <= 0.0:
		warnings.append("Rope radius, grip reach, and grip radius must be finite and greater than zero.")
	if not is_finite(landing_extra_reach) or landing_extra_reach < 0.0 \
		or not is_finite(endpoint_extra_reach) or endpoint_extra_reach < 0.0:
		warnings.append("Landing and endpoint extra reach must be finite and nonnegative.")
	if not is_finite(landing_height_tolerance) or landing_height_tolerance < 0.0 \
		or not is_finite(endpoint_height_tolerance) or endpoint_height_tolerance < 0.0:
		warnings.append("Landing and endpoint height tolerances must be finite and nonnegative.")
	if not is_finite(minimum_approach_dot) or minimum_approach_dot < 0.0 \
		or minimum_approach_dot > 1.0:
		warnings.append("Minimum Approach Dot must be between zero and one.")
	if not is_finite(max_landing_impact_speed) or max_landing_impact_speed < 0.0:
		warnings.append("Maximum Landing Impact Speed must be finite and nonnegative.")
	if attachment_offsets.size() > ordered_post_paths.size() \
		or grip_heights.size() > ordered_post_paths.size():
		warnings.append("Remove attachment offsets and grip heights beyond the route anchor list.")
	for offset in attachment_offsets:
		if not offset.is_finite():
			warnings.append("Attachment offsets must contain finite coordinates.")
			break
	for height in grip_heights:
		if not is_finite(height) or height < 0.0:
			warnings.append("Grip heights must be finite and nonnegative.")
			break
	return warnings
