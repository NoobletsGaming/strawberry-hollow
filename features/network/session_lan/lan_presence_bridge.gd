extends RefCounted

## Region-owned presence adapter. It admits one authenticated peer at a safe
## spawn and rate-limits their replicated position without world commands.

const MAX_COORDINATE_M := 192.0
const MAX_GUEST_SPEED_MPS := 36.0
const MINIMUM_POSE_STEP_M := 0.55

var _spawn := Transform3D.IDENTITY
var _guests: Dictionary[int, Dictionary] = {}
var _actor_ids: Dictionary[StringName, int] = {}
var _state_provider: Callable = Callable()
var _revision: int = 0
var _inventory_adapter: Node
var _chibis_by_actor: Dictionary = {}
var _inventory_requests: Dictionary = {}
var _inventory_high_water: Dictionary = {}


func bind_inventory(adapter: Node) -> void:
	_inventory_adapter = adapter


## actor_id is derived by the host from the authenticated device token.
func admit_inventory_identity(actor_id: StringName, chibi_id: String) -> bool:
	if not is_instance_valid(_inventory_adapter):
		return true
	if not bool(_inventory_adapter.call("admit_remote_chibi", String(actor_id), chibi_id)):
		return false
	_chibis_by_actor[actor_id] = chibi_id
	return true


func handle_inventory_intent(peer_id: int, request_id: int, intent: Dictionary) -> Dictionary:
	var guest: Dictionary = _guests.get(peer_id, {})
	if guest.is_empty() or not is_instance_valid(_inventory_adapter):
		return {}
	var chibi_id := str(_chibis_by_actor.get(guest.actor_id, ""))
	if chibi_id.is_empty():
		return {}
	var requests: Dictionary = _inventory_requests.get(peer_id, {})
	if requests.has(request_id):
		var prior: Dictionary = requests[request_id]
		if prior.intent != intent:
			return {}
		return {"accepted": prior.accepted, "snapshot": _inventory_adapter.call("remote_inventory_snapshot", chibi_id)}
	if request_id <= int(_inventory_high_water.get(peer_id, 0)):
		return {"accepted": 0, "snapshot": _inventory_adapter.call("remote_inventory_snapshot", chibi_id)}
	_inventory_high_water[peer_id] = request_id
	var accepted := int(_inventory_adapter.call("handle_remote_inventory_intent", chibi_id, guest.pose, intent))
	if requests.size() >= 64:
		requests.erase(requests.keys()[0])
	requests[request_id] = {"intent": intent.duplicate(true), "accepted": accepted}
	_inventory_requests[peer_id] = requests
	return {"accepted": accepted, "snapshot": _inventory_adapter.call("remote_inventory_snapshot", chibi_id)}


func _init(spawn: Transform3D) -> void:
	_spawn = _normalize(spawn)


func set_extra_state_provider(provider: Callable) -> void:
	_state_provider = provider


func connect_guest(peer_id: int, actor_id: StringName) -> Dictionary:
	if peer_id <= 0 or actor_id.is_empty() or _guests.has(peer_id) or _actor_ids.has(actor_id):
		return {"ok": false, "reason": &"already_connected"}
	_actor_ids[actor_id] = peer_id
	_guests[peer_id] = {"actor_id": actor_id, "pose": _spawn, "updated_at": Time.get_ticks_usec()}
	_revision += 1
	var packet := _packet(actor_id, 1, _revision, &"snapshot", -1)
	return {"ok": true, "snapshot": packet}


func disconnect_guest(peer_id: int) -> void:
	var guest: Dictionary = _guests.get(peer_id, {})
	if guest.is_empty():
		return
	_actor_ids.erase(guest.actor_id)
	_guests.erase(peer_id)
	_inventory_requests.erase(peer_id)
	_inventory_high_water.erase(peer_id)


func update_guest_pose(peer_id: int, requested: Transform3D) -> Transform3D:
	var guest: Dictionary = _guests.get(peer_id, {})
	if guest.is_empty():
		return _spawn
	var previous: Transform3D = guest.pose
	if not requested.is_finite():
		return previous
	if absf(requested.origin.x) > MAX_COORDINATE_M or absf(requested.origin.y) > MAX_COORDINATE_M \
			or absf(requested.origin.z) > MAX_COORDINATE_M:
		return previous
	var now := Time.get_ticks_usec()
	var elapsed := clampf(float(now - int(guest.updated_at)) / 1000000.0, 0.0, 0.45)
	var step := maxf(elapsed * MAX_GUEST_SPEED_MPS, MINIMUM_POSE_STEP_M)
	var position := previous.origin.move_toward(requested.origin, step)
	var pose := _normalize(Transform3D(requested.basis, position))
	guest.pose = pose
	guest.updated_at = now
	return pose


func snapshot_for_guest(peer_id: int) -> Dictionary:
	var guest: Dictionary = _guests.get(peer_id, {})
	if guest.is_empty():
		return {}
	return _packet(guest.actor_id, 1, _revision, &"snapshot", -1)


func next_snapshot_for_guest(peer_id: int) -> Dictionary:
	var guest: Dictionary = _guests.get(peer_id, {})
	if guest.is_empty():
		return {}
	_revision += 1
	return _packet(guest.actor_id, 1, _revision, &"snapshot", -1)


func get_guest_poses() -> Array[Vector3]:
	var poses: Array[Vector3] = []
	for peer_id: int in _guests.keys():
		var guest: Dictionary = _guests[peer_id]
		var pose: Variant = guest.get("pose")
		if pose is Transform3D and (pose as Transform3D).is_finite():
			poses.append((pose as Transform3D).origin)
	return poses


func _packet(actor_id: StringName, epoch: int, revision: int, kind: StringName,
		base_revision: int) -> Dictionary:
	var state: Dictionary = {
		"player": {
			"actor_id": actor_id,
			"appearance": "chibi",
			"spawn_transform": _spawn,
		}
	}
	if _state_provider.is_valid():
		var extra: Variant = _state_provider.call()
		if extra is Dictionary and not (extra as Dictionary).is_empty():
			state["grove"] = (extra as Dictionary).duplicate(true)
	var chibi_id := str(_chibis_by_actor.get(actor_id, ""))
	if is_instance_valid(_inventory_adapter) and not chibi_id.is_empty():
		state["inventory"] = _inventory_adapter.call("remote_inventory_snapshot", chibi_id)
	return {"version": LanPacketProtocol.PROTOCOL_VERSION, "epoch": epoch,
		"revision": revision, "kind": kind, "base_revision": base_revision,
		"state": state}


func _normalize(transform: Transform3D) -> Transform3D:
	if not transform.is_finite():
		return Transform3D.IDENTITY
	var yaw := transform.basis.orthonormalized().get_euler().y
	return Transform3D(Basis(Vector3.UP, yaw), transform.origin)
