extends RefCounted

## Level-owned presence adapter. It admits one authenticated peer at the Valley
## safe spawn and rate-limits their replicated position without world commands.

const MAX_COORDINATE_M := 192.0
const MAX_GUEST_SPEED_MPS := 36.0
const MINIMUM_POSE_STEP_M := 0.55

var _spawn := Transform3D.IDENTITY
var _guests: Dictionary[int, Dictionary] = {}
var _actor_ids: Dictionary[StringName, int] = {}
var _state_provider: Callable = Callable()
var _revision: int = 0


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
	return {"version": LanPacketProtocol.PROTOCOL_VERSION, "epoch": epoch,
		"revision": revision, "kind": kind, "base_revision": base_revision,
		"state": state}


func _normalize(transform: Transform3D) -> Transform3D:
	if not transform.is_finite():
		return Transform3D.IDENTITY
	var yaw := transform.basis.orthonormalized().get_euler().y
	return Transform3D(Basis(Vector3.UP, yaw), transform.origin)
