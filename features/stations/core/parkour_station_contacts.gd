class_name ParkourStationContacts
extends RefCounted

## Actor-local ownership of optional station pose targets. Tokens prevent an
## interrupted station from releasing a target acquired by another source.

var _receiver: ShPoseReceiver
var _targets: Dictionary[StringName, ShSupportTarget] = {}


func set_receiver(receiver: ShPoseReceiver) -> void:
	if receiver == _receiver:
		return
	release_all()
	_receiver = receiver


func set_target(
	slot: StringName,
	support: Node3D,
	local_transform: Transform3D,
	weight: float = 1.0,
	intent: ShSupportTarget.Intent = ShSupportTarget.Intent.LOCKED,
	pole: Vector3 = Vector3.ZERO
) -> void:
	if _receiver == null:
		return
	if not is_instance_valid(support) or not support.is_inside_tree() or support.is_queued_for_deletion():
		release(slot)
		return
	var held := _targets.get(slot) as ShSupportTarget
	if held != null and held.support_id == support.get_instance_id() \
		and _receiver.slot_token(slot) == held.token:
		if held.weight == weight and held.intent == intent and held.pole_hint_local == pole:
			if _receiver.update_local_transform(slot, held.token, local_transform):
				held.local_transform = local_transform
				return
		var updated := ShSupportTarget.new(
			slot, support, local_transform, intent, ShSupportTarget.Source.STATION,
			0, -1, pole, weight
		)
		if _receiver.update_target(slot, held.token, updated):
			updated.token = held.token
			_targets[slot] = updated
			return
	release(slot)
	var target := ShSupportTarget.new(
		slot, support, local_transform, intent, ShSupportTarget.Source.STATION,
		0, -1, pole, weight
	)
	target.token = _receiver.acquire(target, Engine.get_physics_frames())
	if target.token > 0:
		_targets[slot] = target


func release(slot: StringName) -> void:
	var target := _targets.get(slot) as ShSupportTarget
	if target != null and _receiver != null:
		_receiver.release(slot, target.token)
	_targets.erase(slot)


func owns(slot: StringName, support: Node3D) -> bool:
	var target := _targets.get(slot) as ShSupportTarget
	return _receiver != null and is_instance_valid(support) and target != null \
		and target.support_id == support.get_instance_id() and _receiver.slot_token(slot) == target.token


func release_all() -> void:
	for slot: StringName in _targets.keys():
		release(slot)
