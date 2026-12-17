@tool
class_name ParkourStationSwingSupport
extends ParkourStationCapability

## Typed support interface for same-tick swing samples and rider actions.

const ParkourSwingSolver := preload("res://features/stations/movement/parkour_swing_solver.gd")


func get_swing_anchor_world() -> Vector3:
	return global_position


func get_swing_rope_length() -> float:
	return 2.4


func get_swing_max_angle() -> float:
	return deg_to_rad(56.0)


func get_swing_pump_accel() -> float:
	return 3.4


func get_swing_launch_boost() -> float:
	return 2.6


func get_swing_connector_world() -> Vector3:
	return global_position


func get_swing_connector_velocity() -> Vector3:
	return Vector3.ZERO


func is_swing_occupied() -> bool:
	return false


func set_swing_ridden(_ridden: bool) -> void:
	pass


func set_swing_ridden_pose(_knot: Vector3, _plane_forward: Vector3) -> void:
	pass


func get_swing_hand_grip_world(_side: int) -> Vector3:
	return Vector3.INF


func get_swing_handle_node() -> Node3D:
	return null


func get_swing_hand_grip_local(_side: int) -> Vector3:
	return Vector3.ZERO


func make_swing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	if contact == null:
		return null
	var connector := get_swing_connector_world()
	var distance_score := -contact.capsule_center.distance_to(connector)
	return make_offer(contact, connector, distance_score)


func make_swing_entry_plan(
	contact: ParkourStationContact,
	max_entry_distance: float = 0.70
) -> ParkourStationSwingEntryPlan:
	var plan := ParkourStationSwingEntryPlan.new()
	if contact == null or not is_available() or is_swing_occupied():
		return plan
	plan.anchor = get_swing_anchor_world()
	plan.length = maxf(0.8, get_swing_rope_length())
	plan.max_angle = get_swing_max_angle()
	plan.connector = get_swing_connector_world()
	plan.connector_velocity = get_swing_connector_velocity()
	plan.pump_accel = get_swing_pump_accel()
	plan.launch_boost_up = get_swing_launch_boost()
	var radial := plan.connector - plan.anchor
	var radial_xz := radial.slide(Vector3.UP)
	plan.moving = radial_xz.length_squared() > 0.0016 \
		or plan.connector_velocity.length_squared() > 0.04
	var approach_xz := contact.actor_velocity.slide(Vector3.UP)
	var facing := approach_xz if approach_xz.length_squared() > 0.05 else contact.actor_forward
	plan.plane_forward = facing.slide(Vector3.UP).normalized()
	if plan.moving:
		var swing_axis := radial_xz if radial_xz.length_squared() > 0.0001 \
			else plan.connector_velocity.slide(Vector3.UP)
		if swing_axis.length_squared() > 0.0001:
			plan.plane_forward = swing_axis.normalized()
			if plan.plane_forward.dot(facing) < 0.0:
				plan.plane_forward = -plan.plane_forward
	var offset := radial if plan.moving else contact.capsule_center - plan.anchor
	plan.angle = atan2(offset.dot(plan.plane_forward), maxf(0.1, -offset.y))
	if not plan.moving:
		plan.angle = clampf(plan.angle, -plan.max_angle, plan.max_angle)
	var rope_direction := plan.plane_forward * sin(plan.angle) - Vector3.UP * cos(plan.angle)
	var pendulum_knot := plan.anchor + rope_direction * plan.length
	plan.target_feet = ParkourSwingSolver.feet_at(plan.plane_forward,
		plan.connector if plan.moving else pendulum_knot, plan.angle + 0.42)
	if contact.actor_position.distance_to(plan.target_feet) > maxf(0.1, max_entry_distance):
		return plan
	plan.entry_offset = plan.connector - pendulum_knot
	var tangent := plan.plane_forward * cos(plan.angle) + Vector3.UP * sin(plan.angle)
	var catch_velocity := contact.actor_velocity.lerp(plan.connector_velocity, 0.35) \
		if plan.moving else contact.actor_velocity
	plan.angular_velocity = catch_velocity.dot(tangent) / plan.length
	plan.valid = true
	return plan
