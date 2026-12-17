@tool
class_name ParkourRopeSwingCapability
extends ParkourStationSwingSupport

## The gantry anchor is at this node's origin. The runner drives the loaded handle.

const Cable := preload("res://addons/sh_stations/swing/rope_swing_cable.gd")
const CONNECTOR_REACH := 0.70
const INTERACTOR_CONNECTOR_REACH := 1.15
const GRIP_SPACING := 0.36
const GRIP_DROP := 0.17
const GRIP_BACKSET := 0.075

@export_range(0.8, 8.0, 0.05, "or_less", "or_greater") var rope_length: float = 2.40:
	set(value):
		rope_length = value
		if is_inside_tree():
			update_configuration_warnings()
@export_range(10.0, 80.0, 1.0, "or_less", "or_greater") var max_swing_angle_deg: float = 56.0:
	set(value):
		max_swing_angle_deg = value
		if is_inside_tree():
			update_configuration_warnings()
@export_range(0.0, 10.0, 0.05, "or_less", "or_greater") var swing_pump_accel: float = 3.40:
	set(value):
		swing_pump_accel = value
		if is_inside_tree():
			update_configuration_warnings()
@export_range(0.0, 8.0, 0.05, "or_less", "or_greater") var launch_boost_up: float = 2.60:
	set(value):
		launch_boost_up = value
		if is_inside_tree():
			update_configuration_warnings()

var is_ridden: bool = false
var _cable: Cable
var _handle: Node3D
var _grab_area: Area3D
var _last_tick_points := PackedVector3Array()
var _ridden_end := Vector3.ZERO
var _plane_forward := Vector3.FORWARD
var _connector_velocity := Vector3.ZERO


func _ready() -> void:
	super._ready()
	if Engine.is_editor_hint():
		set_process(false)
		set_physics_process(false)
		return
	# Keep cable and connector sampling after runner motion for this physics tick.
	# Registered offers are resolved by the same-frame post-motion phase.
	process_physics_priority = 1
	_build_handle_and_trigger()
	reset_fixture()


## Restore the authored rest pose when a level restarts a practice run.
func reset_fixture() -> void:
	is_ridden = false
	var down := (global_basis.inverse() * Vector3.DOWN).normalized()
	var safe_length := rope_length if is_finite(rope_length) and rope_length >= 0.8 else 2.4
	_cable = Cable.new(down * safe_length)
	_last_tick_points = _cable.points.duplicate()
	_ridden_end = _cable.points[Cable.LAST_POINT]
	_plane_forward = -global_basis.z
	_connector_velocity = Vector3.ZERO
	_update_handle()
	_handle.reset_physics_interpolation()


func get_station_mode() -> ParkourStationOffer.Mode:
	return ParkourStationOffer.Mode.ROPE_SWING


func _build_handle_and_trigger() -> void:
	# The handle is also the optional contact target for a consuming presenter.
	_handle = Node3D.new()
	_handle.name = "Handle"
	add_child(_handle)
	_grab_area = Area3D.new()
	_grab_area.name = "GrabTrigger"
	_grab_area.collision_layer = 8 # Layer 4 InteractiveTrigger
	_grab_area.collision_mask = 3 # Layers 1 (World/ShCharacter3D) | 2 (Legacy Player)
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = INTERACTOR_CONNECTOR_REACH
	col.shape = shape
	_grab_area.add_child(col)
	_handle.add_child(_grab_area)


func set_ridden(ridden: bool) -> void:
	is_ridden = ridden


func set_ridden_pose(knot: Vector3, plane_forward: Vector3) -> void:
	_ridden_end = to_local(knot)
	_plane_forward = plane_forward


func get_connector_world() -> Vector3:
	return _handle.global_position


func get_connector_velocity() -> Vector3:
	return _connector_velocity


func get_hand_grip_world(side: int) -> Vector3:
	return _handle.get_global_transform_interpolated() * get_swing_hand_grip_local(side)


func get_swing_handle_node() -> Node3D:
	return _handle


func get_swing_hand_grip_local(side: int) -> Vector3:
	var lateral := (-0.5 if side == 0 else 0.5) * GRIP_SPACING
	return Vector3(lateral, -GRIP_DROP + 0.02, GRIP_BACKSET)


func get_swing_anchor_world() -> Vector3:
	return global_position


func get_swing_rope_length() -> float:
	return rope_length


func get_swing_max_angle() -> float:
	return deg_to_rad(max_swing_angle_deg)


func get_swing_pump_accel() -> float:
	return swing_pump_accel


func get_swing_launch_boost() -> float:
	return launch_boost_up


func get_swing_connector_world() -> Vector3:
	return get_connector_world()


func get_swing_connector_velocity() -> Vector3:
	return get_connector_velocity()


func is_swing_occupied() -> bool:
	return is_ridden


func set_swing_ridden(ridden: bool) -> void:
	set_ridden(ridden)


func set_swing_ridden_pose(knot: Vector3, plane_forward: Vector3) -> void:
	set_ridden_pose(knot, plane_forward)


func get_swing_hand_grip_world(side: int) -> Vector3:
	return get_hand_grip_world(side)


func make_swing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
	if contact == null or not is_available():
		return null
	var connector := get_swing_connector_world()
	var distance := contact.capsule_center.distance_to(connector)
	return make_offer(contact, connector, -distance)


func get_rope_centerline_world(interpolated: bool = false) -> PackedVector3Array:
	var points := PackedVector3Array()
	var fraction := Engine.get_physics_interpolation_fraction() if interpolated else 1.0
	var transform_at_sample := get_global_transform_interpolated() if interpolated else global_transform
	for i in Cable.POINT_COUNT:
		points.append(transform_at_sample * _sample_point(i, fraction))
	return points


func _update_handle() -> void:
	_handle.position = _cable.points[Cable.LAST_POINT]
	var up := global_position - _handle.global_position
	if up.length_squared() < 0.000001:
		return
	up = up.normalized()
	var right := _plane_forward.cross(up).normalized()
	if right.is_zero_approx():
		right = _handle.global_basis.x.slide(up).normalized()
	var fwd := up.cross(right).normalized()
	_handle.global_basis = Basis(right, up, -fwd)


func _physics_process(delta: float) -> void:
	if not is_available():
		return
	_last_tick_points = _cable.points.duplicate()
	var gravity := global_basis.inverse() * (Vector3.DOWN * 9.8)
	_cable.advance(delta, gravity, is_ridden, _ridden_end)
	_connector_velocity = global_basis * (_cable.points[Cable.LAST_POINT] - _last_tick_points[Cable.LAST_POINT]) / delta
	_update_handle()
	if is_ridden:
		return
	var connector := get_swing_connector_world()
	for body in _grab_area.get_overlapping_bodies():
		if body == null or body is StaticBody3D or not is_instance_valid(body):
			continue
		var interactor: Node = _station_registry.get_actor_interactor(body) \
			if is_instance_valid(_station_registry) else null
		var contact: ParkourStationContact = null
		var reach := CONNECTOR_REACH
		if is_instance_valid(interactor) and interactor.has_method("capture_station_contact"):
			var was_grounded := (body as CharacterBody3D).is_on_floor() if body is CharacterBody3D else false
			contact = interactor.call(
				"capture_station_contact",
				ParkourStationContact.Opportunity.AIRBORNE_GRAB,
				0.0,
				was_grounded
			) as ParkourStationContact
			reach = INTERACTOR_CONNECTOR_REACH
		elif body.has_method("capture_station_contact"):
			contact = body.call(
				"capture_station_contact",
				ParkourStationContact.Opportunity.AIRBORNE_GRAB
			) as ParkourStationContact
		if contact == null:
			continue
		if contact.capsule_center.distance_to(connector) > reach:
			continue
		if register_offer_for_actor(body, make_swing_offer(contact)):
			break


func _sample_point(i: int, fraction: float) -> Vector3:
	return _last_tick_points[i].lerp(_cable.points[i], fraction)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()
	if not is_finite(rope_length) or rope_length < 0.8 or rope_length > 8.0:
		warnings.append("Rope Length must be finite and between 0.8 m and 8.0 m.")
	if not is_finite(max_swing_angle_deg) or max_swing_angle_deg <= 0.0 \
		or max_swing_angle_deg >= 90.0:
		warnings.append("Maximum Swing Angle must be between 0 and 90 degrees.")
	if not is_finite(swing_pump_accel) or swing_pump_accel < 0.0 \
		or not is_finite(launch_boost_up) or launch_boost_up < 0.0:
		warnings.append("Pump Acceleration and Launch Boost must be finite and nonnegative.")
	return warnings


func _station_configuration_is_valid() -> bool:
	return is_finite(rope_length) and rope_length >= 0.8 and rope_length <= 8.0 \
		and is_finite(max_swing_angle_deg) and max_swing_angle_deg > 0.0 \
		and max_swing_angle_deg < 90.0 \
		and is_finite(swing_pump_accel) and swing_pump_accel >= 0.0 \
		and is_finite(launch_boost_up) and launch_boost_up >= 0.0
