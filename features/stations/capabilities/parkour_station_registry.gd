class_name ParkourStationRegistry
extends RefCounted

## Per-loaded-scene registry for capabilities that offer traversal targets.

# PackedScene serializes node metadata. Keep live registrations out of authored scenes.
static var _scenes: Dictionary[int, ParkourStationRegistry] = {}

const ROLE_BALANCE_ENDPOINT := 1
const ROLE_PERCH_HOP_TARGET := 2
const ROLE_CLIMB_TOWER := 4

var _capabilities: Array[Node] = []
var _balance_endpoints: Array[Node] = []
var _perch_hop_targets: Array[Node] = []
var _climb_towers: Array[Node] = []
var _capabilities_by_support_body: Dictionary = {}
var _pending_offers_by_actor: Dictionary = {}
var _actor_interactors: Dictionary = {}


static func get_for_scene(scene: Node) -> ParkourStationRegistry:
	if not is_instance_valid(scene) or not scene.is_inside_tree():
		return null
	var scene_id := scene.get_instance_id()
	if _scenes.has(scene_id):
		return _scenes[scene_id]
	var registry := ParkourStationRegistry.new()
	_scenes[scene_id] = registry
	scene.tree_exiting.connect(registry._clear.bind(scene_id), CONNECT_ONE_SHOT)
	return registry


func register_capability(capability: Node, roles: int = 0) -> void:
	if is_instance_valid(capability) and not _capabilities.has(capability):
		_capabilities.append(capability)
	if is_instance_valid(capability) and (roles & ROLE_BALANCE_ENDPOINT) != 0 \
		and not _balance_endpoints.has(capability):
		_balance_endpoints.append(capability)
	if is_instance_valid(capability) and (roles & ROLE_PERCH_HOP_TARGET) != 0 \
		and not _perch_hop_targets.has(capability):
		_perch_hop_targets.append(capability)
	if is_instance_valid(capability) and (roles & ROLE_CLIMB_TOWER) != 0 \
		and not _climb_towers.has(capability):
		_climb_towers.append(capability)


func unregister_capability(capability: Node) -> void:
	_capabilities.erase(capability)
	_balance_endpoints.erase(capability)
	_perch_hop_targets.erase(capability)
	_climb_towers.erase(capability)


func register_support_body(capability: ParkourStationCapability, body: PhysicsBody3D) -> void:
	if not is_instance_valid(capability) or not is_instance_valid(body):
		return
	var body_id := body.get_instance_id()
	var capabilities: Array[Node] = []
	if _capabilities_by_support_body.has(body_id):
		capabilities = _capabilities_by_support_body[body_id]
	if not capabilities.has(capability):
		capabilities.append(capability)
	_capabilities_by_support_body[body_id] = capabilities


func unregister_support_body(capability: ParkourStationCapability, body: PhysicsBody3D) -> void:
	if not is_instance_valid(capability) or not is_instance_valid(body):
		return
	var body_id := body.get_instance_id()
	if not _capabilities_by_support_body.has(body_id):
		return
	var capabilities: Array[Node] = _capabilities_by_support_body[body_id]
	capabilities.erase(capability)
	if capabilities.is_empty():
		_capabilities_by_support_body.erase(body_id)
	else:
		_capabilities_by_support_body[body_id] = capabilities


func get_capabilities_for_body(body: PhysicsBody3D) -> Array[Node]:
	if not is_instance_valid(body):
		return []
	var body_id := body.get_instance_id()
	if not _capabilities_by_support_body.has(body_id):
		return []
	return _capabilities_by_support_body[body_id]


func register_actor_interactor(actor_body: Node, interactor: Node) -> void:
	if not is_instance_valid(actor_body) or not is_instance_valid(interactor):
		return
	_actor_interactors[actor_body.get_instance_id()] = weakref(interactor)


func unregister_actor_interactor(actor_body: Node, interactor: Node = null) -> void:
	if not is_instance_valid(actor_body):
		return
	var body_id := actor_body.get_instance_id()
	if not _actor_interactors.has(body_id):
		return
	if interactor != null:
		var existing_ref := _actor_interactors[body_id] as WeakRef
		if existing_ref != null and existing_ref.get_ref() != interactor:
			return
	_actor_interactors.erase(body_id)


func get_actor_interactor(actor_body: Node) -> Node:
	if not is_instance_valid(actor_body):
		return null
	var body_id := actor_body.get_instance_id()
	if not _actor_interactors.has(body_id):
		return null
	var ref := _actor_interactors[body_id] as WeakRef
	if ref == null:
		_actor_interactors.erase(body_id)
		return null
	var interactor := ref.get_ref() as Node
	if not is_instance_valid(interactor) or interactor.is_queued_for_deletion():
		_actor_interactors.erase(body_id)
		return null
	return interactor


func register_offer(actor: Node, offer: ParkourStationOffer) -> bool:
	if not is_instance_valid(actor) or actor.is_queued_for_deletion() \
		or offer == null or offer.contact == null \
		or not is_instance_valid(offer.source) or offer.source.is_queued_for_deletion() \
		or not offer.source.enabled or not offer.source.is_available() \
		or not is_instance_valid(offer.support) or offer.support.is_queued_for_deletion() \
		or not offer.support.is_available():
		return false
	var physics_frame := Engine.get_physics_frames()
	if offer.contact.physics_frame != physics_frame:
		return false
	var actor_id := actor.get_instance_id()
	var batch: Dictionary = _pending_offers_by_actor.get(actor_id, {})
	if not batch.is_empty() and int(batch.get("physics_frame", -1)) != physics_frame:
		batch.clear()
	if batch.is_empty():
		batch = {"actor": weakref(actor), "physics_frame": physics_frame, "offers": []}
	var offers: Array = batch["offers"]
	for existing in offers:
		var queued := existing as ParkourStationOffer
		if queued != null and is_instance_valid(queued.source) \
			and not queued.source.is_queued_for_deletion() \
			and queued.source == offer.source and queued.mode == offer.mode:
			return true
	offers.append(offer)
	batch["offers"] = offers
	_pending_offers_by_actor[actor_id] = batch
	return true


func take_offers_for_actor(actor: Node, physics_frame: int) -> Array[ParkourStationOffer]:
	var offers: Array[ParkourStationOffer] = []
	if not is_instance_valid(actor):
		return offers
	var actor_id := actor.get_instance_id()
	if not _pending_offers_by_actor.has(actor_id):
		return offers
	var batch: Dictionary = _pending_offers_by_actor[actor_id]
	_pending_offers_by_actor.erase(actor_id)
	var actor_ref := batch.get("actor") as WeakRef
	if actor_ref == null or actor_ref.get_ref() != actor \
		or int(batch.get("physics_frame", -1)) != physics_frame:
		return offers
	for candidate in batch.get("offers", []):
		var offer := candidate as ParkourStationOffer
		if offer != null and offer.contact != null \
			and is_instance_valid(offer.source) and not offer.source.is_queued_for_deletion() \
			and is_instance_valid(offer.support) and not offer.support.is_queued_for_deletion():
			offers.append(offer)
	return offers


func get_capabilities() -> Array[Node]:
	# This is a borrowed read-only view. Registration methods own mutations.
	return _capabilities


func get_balance_endpoint_capabilities() -> Array[Node]:
	return _balance_endpoints


func get_perch_hop_capabilities() -> Array[Node]:
	return _perch_hop_targets


func get_climb_tower_capabilities() -> Array[Node]:
	return _climb_towers


func _clear(scene_id: int) -> void:
	_scenes.erase(scene_id)
	_capabilities.clear()
	_balance_endpoints.clear()
	_perch_hop_targets.clear()
	_climb_towers.clear()
	_capabilities_by_support_body.clear()
	_pending_offers_by_actor.clear()
	_actor_interactors.clear()
