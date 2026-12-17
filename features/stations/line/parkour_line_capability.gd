@tool
class_name ParkourLineCapability
extends ParkourStationLineSupport

## Shared capture, route sampling, and rider behaviour for sloth and zip lines.

const CONNECTOR_REACH := 0.65

@export_group("Line")
@export var end_offset: Vector3 = Vector3(0.0, 0.0, -9.0)
@export var is_zip_line: bool = false
@export var rest_sag: float = 0.10
@export var loaded_sag: float = 0.42
@export var zip_speed_min: float = 3.80
@export var zip_speed_max: float = 7.40

var _has_rider: bool = false
var _rider_t: float = 0.5
var _current_sag: float = 0.10
var _sag_vel: float = 0.0
var _tracked_actors: Array[Node3D] = []
var _tracked_player: Node = null:
	set(value):
		_tracked_player = value
		if value == null:
			_tracked_actors.clear()


func _station_configuration_is_valid() -> bool:
	return _configuration_is_valid()


func _ready() -> void:
	super._ready()
	process_physics_priority = -1
	_current_sag = 0.0 if is_zip_line else (rest_sag if is_finite(rest_sag) else 0.0)
	if _configuration_is_valid():
		_build_capture_area()
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	if not is_available():
		return
	if not is_zip_line:
		# Preserve the original spring-damped sag response on the shared capability.
		var dt := minf(delta, 0.033)
		var target_sag := loaded_sag if _has_rider else rest_sag
		var spring_strength := 120.0 if _has_rider else 230.0
		var damping := 11.0 if _has_rider else 4.0
		if not _has_rider:
			_rider_t = lerpf(_rider_t, 0.5, 1.0 - exp(-damping * dt))
		_sag_vel += ((target_sag - _current_sag) * spring_strength - damping * _sag_vel) * dt
		_current_sag = clampf(_current_sag + _sag_vel * dt, -0.55, 0.75)
	_update_capability_visuals()
	if not _has_rider and not _tracked_actors.is_empty():
		var index := _tracked_actors.size() - 1
		while index >= 0:
			var actor := _tracked_actors[index]
			if not is_instance_valid(actor) or actor.is_queued_for_deletion():
				_tracked_actors.remove_at(index)
			else:
				_try_attach(actor)
			index -= 1


func get_station_mode() -> ParkourStationOffer.Mode:
	return ParkourStationOffer.Mode.ZIP_LINE if is_zip_line \
		else ParkourStationOffer.Mode.SLOTH_LINE


func get_line_length() -> float:
	return end_offset.length()


func get_line_is_zip() -> bool:
	return is_zip_line


func get_line_speed_limits() -> Vector2:
	return Vector2(zip_speed_min, zip_speed_max)


func get_line_grab_progress(contact: ParkourStationContact) -> float:
	if contact == null or not _configuration_is_valid():
		return 0.5
	var line_len := get_line_length()
	var direction := end_offset / line_len
	var raw_distance := to_local(contact.capsule_center).dot(direction)
	var distance: float
	if is_zip_line:
		distance = clampf(raw_distance, 0.15, maxf(0.15, line_len - 0.95))
	else:
		distance = clampf(raw_distance, 0.28, maxf(0.28, line_len - 0.28))
	return clampf(distance / line_len, 0.0, 1.0)


func get_line_grab_connector_world(progress: float) -> Vector3:
	var connector := get_rope_world_pos_at_t(progress)
	if is_zip_line:
		var line_direction := get_line_direction()
		var line_xz := Vector3(line_direction.x, 0.0, line_direction.z).normalized()
		connector -= line_xz * 0.29 + Vector3.UP * 0.76
	return connector


func make_grab_offer(
	contact: ParkourStationContact, score_value: float = 0.0
) -> ParkourStationOffer:
	if contact == null or not can_offer_line_grab(contact):
		return null
	var progress := get_line_grab_progress(contact)
	var connector := get_line_grab_connector_world(progress)
	var target := get_line_feet_at(progress, is_zip_line)
	return make_offer(
		contact, target, score_value - contact.capsule_center.distance_to(connector)
	)


func can_offer_line_grab(contact: ParkourStationContact) -> bool:
	if contact == null or not is_available() or is_line_occupied() \
		or contact.opportunity != ParkourStationContact.Opportunity.AIRBORNE_GRAB \
		or contact.movement_mode != &"Locomotion" or contact.was_on_floor:
		return false
	var line_len := get_line_length()
	var local_center := to_local(contact.capsule_center)
	var raw_distance := local_center.dot(end_offset / line_len)
	if is_zip_line:
		# Keep the authored zipline capture bounds from the original station.
		if raw_distance <= -0.40 or raw_distance >= line_len - 0.95:
			return false
	var connector := get_line_grab_connector_world(get_line_grab_progress(contact))
	return contact.capsule_center.distance_to(connector) <= CONNECTOR_REACH


func get_line_direction() -> Vector3:
	return (to_global(end_offset) - global_position).normalized()


func get_rope_world_pos_at_t(t: float) -> Vector3:
	return to_global(get_rope_local_pos_at_u(t))


func get_rope_local_pos_at_u(u_raw: float) -> Vector3:
	var u := clampf(u_raw, 0.0, 1.0)
	var base := end_offset * u
	if is_zip_line:
		return base
	# Preserve the original 68% tent at rider_t plus 32% parabolic sag.
	var sag_t := clampf(_rider_t, 0.08, 0.92)
	var amp := _current_sag * (4.0 * sag_t * (1.0 - sag_t))
	var tent := (u / sag_t) if u <= sag_t else ((1.0 - u) / (1.0 - sag_t))
	var parabola := 4.0 * u * (1.0 - u)
	base.y -= amp * (0.68 * tent + 0.32 * parabola)
	return base


func is_line_occupied() -> bool:
	return _has_rider


func notify_rider_attach(t: float) -> void:
	_has_rider = true
	_rider_t = clampf(t, 0.0, 1.0)
	_update_pulley_visual()


func set_rider_progress(t: float) -> void:
	_rider_t = clampf(t, 0.0, 1.0)
	_update_pulley_visual()


func notify_rider_release() -> void:
	_has_rider = false
	if is_zip_line:
		_rider_t = 0.0
	_update_pulley_visual()


func _build_capture_area() -> void:
	var area := Area3D.new()
	area.name = "LineTrigger"
	area.collision_layer = 8
	area.collision_mask = 3
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.85, 2.20 if is_zip_line else 1.90, get_line_length() + 0.90)
	collision.shape = shape
	var middle := end_offset * 0.5
	var direction := end_offset.normalized()
	collision.position = middle - Vector3(0.0, 0.55 if is_zip_line else 0.45, 0.0)
	collision.basis = Basis.looking_at(direction, Vector3.UP)
	area.add_child(collision)
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)
	add_child(area)


func _on_body_entered(body: Node3D) -> void:
	if body == null or body is StaticBody3D:
		return
	if not _tracked_actors.has(body):
		_tracked_actors.append(body)


func _on_body_exited(body: Node3D) -> void:
	_tracked_actors.erase(body)
	if body == _tracked_player:
		_tracked_player = null


func _try_attach(actor: Node3D) -> void:
	if not is_instance_valid(actor):
		return
	var interactor: Node = _station_registry.get_actor_interactor(actor) \
		if is_instance_valid(_station_registry) else null
	var contact: ParkourStationContact = null
	if is_instance_valid(interactor) and interactor.has_method("capture_station_contact"):
		var was_grounded := (actor as CharacterBody3D).is_on_floor() if actor is CharacterBody3D else false
		contact = interactor.call(
			"capture_station_contact",
			ParkourStationContact.Opportunity.AIRBORNE_GRAB,
			0.0,
			was_grounded
		) as ParkourStationContact
	elif actor.has_method("capture_station_contact"):
		var was_grounded := false
		if actor.has_method("get_read_view"):
			var read_view: Variant = actor.call("get_read_view")
			if read_view != null and read_view.has_method("is_grounded"):
				was_grounded = bool(read_view.call("is_grounded"))
		elif actor is CharacterBody3D:
			was_grounded = (actor as CharacterBody3D).is_on_floor()
		contact = actor.call(
			"capture_station_contact",
			ParkourStationContact.Opportunity.AIRBORNE_GRAB,
			0.0,
			was_grounded
		) as ParkourStationContact
	if contact == null:
		return
	var offer := make_grab_offer(contact)
	if offer != null:
		register_offer_for_actor(actor, offer)


func _update_capability_visuals() -> void:
	pass


func _update_pulley_visual() -> void:
	pass


func _configuration_is_valid() -> bool:
	var line_len := end_offset.length()
	var minimum_length := 1.20 if is_zip_line else 0.80
	return is_finite(end_offset.x) and is_finite(end_offset.y) \
		and is_finite(end_offset.z) and is_finite(line_len) \
		and Vector2(end_offset.x, end_offset.z).length_squared() > 0.0001 \
		and line_len >= minimum_length \
		and is_finite(zip_speed_min) and zip_speed_min >= 0.0 \
		and is_finite(zip_speed_max) and zip_speed_max >= zip_speed_min \
		and is_finite(rest_sag) and rest_sag >= 0.0 \
		and is_finite(loaded_sag) and loaded_sag >= 0.0


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()
	var line_len := end_offset.length()
	if not is_finite(line_len) or line_len < (1.20 if is_zip_line else 0.80):
		warnings.append("Line length is too short for the selected line mode.")
	if not is_finite(end_offset.x) or not is_finite(end_offset.y) \
		or not is_finite(end_offset.z) \
		or Vector2(end_offset.x, end_offset.z).length_squared() <= 0.0001:
		warnings.append("Line End Offset must have finite coordinates and horizontal travel.")
	if not is_finite(zip_speed_min) or zip_speed_min < 0.0 \
		or not is_finite(zip_speed_max) or zip_speed_max < zip_speed_min:
		warnings.append("Set a valid minimum and maximum line speed.")
	if not is_finite(rest_sag) or rest_sag < 0.0 \
		or not is_finite(loaded_sag) or loaded_sag < 0.0:
		warnings.append("Rest and loaded sag must be finite and nonnegative.")
	return warnings
