@tool
class_name ParkourStationCapability
extends ParkourStationSupport

## Base for Inspector-authored reusable station behaviors.

enum RegistryRole { NONE = 0, BALANCE_ENDPOINT = 1, PERCH_HOP_TARGET = 2 }

@export var priority: int = 0
@export var enabled: bool = true
@export var support_body: PhysicsBody3D
@export var support_shape: CollisionShape3D

var _station_registry: ParkourStationRegistry
var _bound_support_body: PhysicsBody3D
var _support_collision_available := false


func _enter_tree() -> void:
	_support_collision_available = false
	if not Engine.is_editor_hint():
		_station_registry = ParkourStationRegistry.get_for_scene(_find_scene_root())
		if _station_registry != null:
			_station_registry.register_capability(self, get_registry_roles())
	var body := support_body if is_instance_valid(support_body) else _find_parent_physics_body()
	if body != null:
		bind_support_body(body)


func _ready() -> void:
	refresh_support_collision()


func _exit_tree() -> void:
	_unbind_support_body()
	if is_instance_valid(_station_registry):
		_station_registry.unregister_capability(self)
	_station_registry = null


func get_station_mode() -> ParkourStationOffer.Mode:
	return ParkourStationOffer.Mode.PERCH


func get_registry_roles() -> int:
	return RegistryRole.NONE


func get_station_support() -> ParkourStationSupport:
	return self


func register_offer_for_actor(actor: Node, offer: ParkourStationOffer) -> bool:
	if offer == null or offer.source != self or not is_instance_valid(_station_registry):
		return false
	return _station_registry.register_offer(actor, offer)


func accepts_contact(_contact: ParkourStationContact) -> bool:
	return enabled and is_inside_tree()


func make_landing_offer(_contact: ParkourStationContact) -> ParkourStationOffer:
	return null


func make_offer(contact: ParkourStationContact, target_value: Vector3 = Vector3.ZERO, score_value: float = 0.0) -> ParkourStationOffer:
	if not enabled or not is_inside_tree():
		return null
	var support := get_station_support()
	if support == null or not support.is_available():
		return null
	return ParkourStationOffer.new(
		get_station_mode(), self, support, contact, target_value, priority, score_value, stable_key()
	)


func stable_key() -> String:
	var scene := _find_scene_root() if is_inside_tree() else null
	if scene != null and scene.is_ancestor_of(self):
		return str(scene.get_path_to(self))
	return str(name)


func bind_support_body(body: PhysicsBody3D) -> void:
	if _bound_support_body != body:
		_unbind_support_body()
		_bound_support_body = body
	if is_instance_valid(body) and not Engine.is_editor_hint() \
		and is_instance_valid(_station_registry):
		_station_registry.register_support_body(self, body)
	refresh_support_collision()


func resolved_support_body() -> PhysicsBody3D:
	if is_instance_valid(support_body):
		return support_body
	if is_instance_valid(_bound_support_body):
		return _bound_support_body
	return _find_parent_physics_body()


func has_valid_support_collision() -> bool:
	var body := resolved_support_body()
	return _support_collision_available and is_instance_valid(body) and body.is_inside_tree()


func refresh_support_collision() -> bool:
	_support_collision_available = false
	var body := resolved_support_body()
	if not is_instance_valid(body):
		return false
	for owner_id in body.get_shape_owners():
		if is_instance_valid(support_shape) and body.shape_owner_get_owner(owner_id) != support_shape:
			continue
		if body.is_shape_owner_disabled(owner_id):
			continue
		for shape_index in body.shape_owner_get_shape_count(owner_id):
			if body.shape_owner_get_shape(owner_id, shape_index) != null:
				_support_collision_available = true
				return true
	return false


func owns_support_contact(collider: Object, shape_index: int = -1) -> bool:
	var body := collider as PhysicsBody3D
	if not is_instance_valid(body) or body != resolved_support_body():
		return false
	if not is_instance_valid(support_shape):
		return true
	if shape_index < 0:
		return false
	var owner_id := body.shape_find_owner(shape_index)
	return body.shape_owner_get_owner(owner_id) == support_shape


func _unbind_support_body() -> void:
	var previous := _bound_support_body
	_bound_support_body = null
	_support_collision_available = false
	if is_instance_valid(previous) and is_instance_valid(_station_registry):
		_station_registry.unregister_support_body(self, previous)
	if not is_instance_valid(previous):
		return


func _find_scene_root() -> Node:
	var cursor: Node = self
	if not is_inside_tree():
		return cursor
	while cursor.get_parent() != null and cursor.get_parent() != get_tree().root:
		cursor = cursor.get_parent()
	return cursor


func _find_parent_physics_body() -> PhysicsBody3D:
	var cursor := get_parent()
	while cursor != null:
		var body := cursor as PhysicsBody3D
		if body != null:
			return body
		cursor = cursor.get_parent()
	return null


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if support_body == null and _find_parent_physics_body() == null:
		warnings.append("Assign Support Body or parent this capability under a PhysicsBody3D.")
	elif Engine.is_editor_hint() and not refresh_support_collision():
		warnings.append("The Support Body needs an enabled CollisionShape3D.")
	return warnings
