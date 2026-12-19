@tool
class_name ParkourStationLineSupport
extends ParkourStationCapability

## Typed support interface for crawl and zip line samples and rider lifecycle.


func requires_upright_transform() -> bool:
	return true


func get_line_length() -> float:
	return 0.0


func get_line_is_zip() -> bool:
	return get_station_mode() == ParkourStationOffer.Mode.ZIP_LINE


func get_line_speed_limits() -> Vector2:
	return Vector2(3.8, 7.4)


func get_line_grab_progress(contact: ParkourStationContact) -> float:
	return 0.5


func can_offer_line_grab(_contact: ParkourStationContact) -> bool:
	return true


func get_line_direction() -> Vector3:
	return -global_basis.z.normalized()


func get_rope_world_pos_at_t(_progress: float) -> Vector3:
	return global_position


func get_line_grab_connector_world(progress: float) -> Vector3:
	return get_rope_world_pos_at_t(progress)


func get_pulley_handle_world_pos() -> Vector3:
	return get_rope_world_pos_at_t(0.0) - Vector3.UP * 0.76


func get_pulley_node() -> Node3D:
	return null


## Optional authored grip in the pulley node's local space. Return INF to use
## the legacy width-based target for supports without authored grip anchors.
func get_pulley_hand_grip_local(_side: int) -> Vector3:
	return Vector3.INF


func get_pulley_handle_half_width() -> float:
	return 0.22


func get_line_rope_radius() -> float:
	return 0.032


func get_line_feet_at(progress: float, is_zip: bool) -> Vector3:
	var rope_position := get_rope_world_pos_at_t(progress)
	if not is_zip:
		return rope_position - Vector3.UP * 0.616
	var direction := get_line_direction()
	var forward := Vector3(direction.x, 0.0, direction.z).normalized()
	return rope_position - forward * 0.29 - Vector3.UP * 1.325


func is_line_occupied() -> bool:
	return false


func notify_rider_attach(_progress: float) -> void:
	pass


func set_rider_progress(_progress: float) -> void:
	pass


func notify_rider_release() -> void:
	pass


func make_grab_offer(contact: ParkourStationContact, score_value: float = 0.0) -> ParkourStationOffer:
	if contact == null or not can_offer_line_grab(contact):
		return null
	var progress := get_line_grab_progress(contact)
	var distance_score := -contact.capsule_center.distance_to(get_line_grab_connector_world(progress))
	return make_offer(contact, get_line_feet_at(progress, get_line_is_zip()), score_value + distance_score)


func make_line_entry_plan(contact: ParkourStationContact) -> ParkourStationLineEntryPlan:
	var plan := ParkourStationLineEntryPlan.new()
	if contact == null or not is_available() or is_line_occupied() \
		or not can_offer_line_grab(contact):
		return plan
	plan.is_zip = get_line_is_zip()
	plan.length = maxf(0.5, get_line_length())
	if plan.length < (1.20 if plan.is_zip else 0.80):
		return plan
	plan.progress = clampf(get_line_grab_progress(contact), 0.0, 1.0)
	plan.speed_limits = get_line_speed_limits()
	plan.direction = get_line_direction()
	plan.target_feet = get_line_feet_at(plan.progress, plan.is_zip)
	plan.valid = true
	return plan
