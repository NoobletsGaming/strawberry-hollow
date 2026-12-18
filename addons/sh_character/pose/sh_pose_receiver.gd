class_name ShPoseReceiver
extends RefCounted

## Per-actor optional receiver for support-local limb targets.
## Keyed by (slot, token) so transfers never lose a new hold to a late release.


class _SlotRecord extends RefCounted:
	var slot: StringName = &""
	var fsm: ShPoseSlotFsm
	var active_target: ShSupportTarget
	var active_world_transform: Transform3D = Transform3D.IDENTITY
	var has_active_world_transform: bool = false
	var transfer_from_world: Transform3D = Transform3D.IDENTITY
	var transfer_progress: float = 1.0
	var transfer_arc_height: float = 0.0
	var transfer_active: bool = false
	var cached_release_world_transform: Transform3D = Transform3D.IDENTITY
	var cached_release_target: ShSupportTarget
	var has_cached_release_pose: bool = false
	var blend_weight: float = 0.0
	var acquire_blend_seconds: float = -1.0
	var release_blend_seconds: float = -1.0
	var last_error_metres: float = 0.0
	var last_measured_world_point: Vector3 = Vector3.ZERO
	var last_target_world_point: Vector3 = Vector3.ZERO
	var has_measurement: bool = false

	func _init(slot_name: StringName) -> void:
		slot = slot_name
		fsm = ShPoseSlotFsm.new()

	func clear_immediately(send_reset_event: bool) -> void:
		active_target = null
		active_world_transform = Transform3D.IDENTITY
		has_active_world_transform = false
		transfer_from_world = Transform3D.IDENTITY
		transfer_progress = 1.0
		transfer_arc_height = 0.0
		transfer_active = false
		cached_release_world_transform = Transform3D.IDENTITY
		cached_release_target = null
		has_cached_release_pose = false
		blend_weight = 0.0
		acquire_blend_seconds = -1.0
		release_blend_seconds = -1.0
		last_error_metres = 0.0
		last_measured_world_point = Vector3.ZERO
		last_target_world_point = Vector3.ZERO
		has_measurement = false
		if send_reset_event:
			fsm.send_reset()
		else:
			fsm.send_cancel()


var _slots: Dictionary = {}
var _next_token: int = 0
var _current_physics_frame: int = -1


func _init() -> void:
	for slot_name in ShSupportTarget.VALID_SLOTS:
		_slots[slot_name] = _SlotRecord.new(slot_name)


func acquire(target: ShSupportTarget, current_physics_frame: int = -1) -> int:
	if target == null:
		return 0
	var check_frame := current_physics_frame if current_physics_frame >= 0 else _current_physics_frame
	if not target.is_valid(check_frame):
		return 0
	var record := _slots.get(target.slot) as _SlotRecord
	if record == null:
		return 0
	if not _can_preempt(record, target, check_frame):
		return 0

	var prev_world := record.active_world_transform
	var had_prev_hold := record.has_active_world_transform and record.active_target != null and record.blend_weight > 0.05
	var prev_support_id := record.active_target.support_id if record.active_target != null else 0

	_next_token += 1
	var copy := target.duplicate_target()
	copy.token = _next_token
	record.active_target = copy
	record.cached_release_target = null
	record.acquire_blend_seconds = copy.acquire_blend_seconds
	record.release_blend_seconds = copy.release_blend_seconds
	var new_world := copy.resolve_world_transform(false)
	if had_prev_hold:
		record.transfer_from_world = prev_world
		record.transfer_progress = 0.0
		record.transfer_active = true
		var dist := prev_world.origin.distance_to(new_world.origin)
		var normal_dot := prev_world.basis.y.normalized().dot(new_world.basis.y.normalized())
		if prev_support_id != copy.support_id or normal_dot < 0.92 or dist > 0.08:
			record.transfer_arc_height = clampf(dist * 0.25, 0.02, 0.06)
		else:
			record.transfer_arc_height = 0.0
		record.active_world_transform = prev_world
	else:
		record.transfer_active = false
		record.transfer_progress = 1.0
		record.transfer_arc_height = 0.0
		record.active_world_transform = new_world
	record.has_active_world_transform = true
	record.cached_release_world_transform = record.active_world_transform
	record.has_cached_release_pose = true
	record.has_measurement = false
	record.fsm.send_acquire()
	return copy.token


func update_local_transform(
	slot: StringName,
	token: int,
	local_transform: Transform3D,
	valid_until_physics_frame: int = -2
) -> bool:
	if token <= 0 or not local_transform.is_finite():
		return false
	var record := _slots.get(slot) as _SlotRecord
	if record == null or record.active_target == null:
		return false
	if record.active_target.token != token:
		return false
	if not record.active_target.is_valid(_current_physics_frame):
		record.clear_immediately(false)
		return false
	record.active_target.local_transform = local_transform
	if valid_until_physics_frame >= -1:
		record.active_target.valid_until_physics_frame = valid_until_physics_frame
	record.active_world_transform = record.active_target.resolve_world_transform(false)
	record.has_active_world_transform = true
	record.cached_release_world_transform = record.active_world_transform
	record.has_cached_release_pose = true
	return true


func update_target(slot: StringName, token: int, updated: ShSupportTarget) -> bool:
	if token <= 0 or updated == null or updated.slot != slot:
		return false
	var record := _slots.get(slot) as _SlotRecord
	if record == null or record.active_target == null:
		return false
	if record.active_target.token != token:
		return false
	if not updated.is_valid(_current_physics_frame):
		return false
	var copy := updated.duplicate_target()
	copy.token = token
	record.active_target = copy
	record.acquire_blend_seconds = copy.acquire_blend_seconds
	record.release_blend_seconds = copy.release_blend_seconds
	record.active_world_transform = copy.resolve_world_transform(false)
	record.has_active_world_transform = true
	record.cached_release_world_transform = record.active_world_transform
	record.has_cached_release_pose = true
	return true


func release(slot: StringName, token: int) -> bool:
	if token <= 0:
		return false
	var record := _slots.get(slot) as _SlotRecord
	if record == null or record.active_target == null:
		return false
	if record.active_target.token != token:
		return false
	record.cached_release_target = record.active_target.duplicate_target()
	if record.active_target.is_valid(_current_physics_frame):
		record.cached_release_world_transform = record.active_world_transform if record.has_active_world_transform else record.active_target.resolve_world_transform(false)
		record.has_cached_release_pose = true
	record.active_target = null
	record.has_active_world_transform = false
	record.transfer_active = false
	record.transfer_progress = 1.0
	record.transfer_arc_height = 0.0
	record.has_measurement = false
	if record.blend_weight <= 0.0001 or not record.has_cached_release_pose:
		record.clear_immediately(false)
	else:
		record.fsm.send_release()
	return true


func release_source(slot: StringName, source: ShSupportTarget.Source) -> bool:
	var record := _slots.get(slot) as _SlotRecord
	if record == null or record.active_target == null:
		return false
	if record.active_target.source != source:
		return false
	return release(slot, record.active_target.token)


func cancel_slot(slot: StringName) -> void:
	var record := _slots.get(slot) as _SlotRecord
	if record != null:
		record.clear_immediately(false)


func clear_all() -> void:
	for record: _SlotRecord in _slots.values():
		record.clear_immediately(false)


func on_reset() -> void:
	for record: _SlotRecord in _slots.values():
		record.clear_immediately(true)


func validate_and_advance(
	delta: float,
	physics_frame: int,
	acquire_blend_seconds: float,
	release_blend_seconds: float,
	allow_interpolation: bool = true
) -> void:
	_current_physics_frame = physics_frame
	var safe_delta := maxf(delta, 0.0) if is_finite(delta) else 0.0
	for record: _SlotRecord in _slots.values():
		record.fsm.advance(safe_delta)
		var acquire_seconds := record.acquire_blend_seconds if record.acquire_blend_seconds >= 0.0 else acquire_blend_seconds
		var release_seconds := record.release_blend_seconds if record.release_blend_seconds >= 0.0 else release_blend_seconds
		if record.active_target != null:
			if not record.active_target.is_valid(physics_frame):
				record.clear_immediately(false)
				continue
			var live_world := record.active_target.resolve_world_transform(allow_interpolation)
			if record.transfer_active:
				if acquire_seconds <= 0.0:
					record.transfer_progress = 1.0
				else:
					record.transfer_progress = move_toward(
						record.transfer_progress, 1.0, safe_delta / acquire_seconds
					)
				var s := smoothstep(0.0, 1.0, record.transfer_progress)
				var blended_origin := record.transfer_from_world.origin.lerp(live_world.origin, s)
				if record.transfer_arc_height > 0.0:
					var avg_normal := record.transfer_from_world.basis.y + live_world.basis.y
					avg_normal = avg_normal.normalized() if avg_normal.length_squared() > 1e-6 else Vector3.UP
					blended_origin += avg_normal * (sin(s * PI) * record.transfer_arc_height)
				var blended_basis := record.transfer_from_world.basis.slerp(live_world.basis, s).orthonormalized()
				record.active_world_transform = Transform3D(blended_basis, blended_origin)
				if record.transfer_progress >= 0.9999:
					record.transfer_active = false
					record.transfer_progress = 1.0
					record.active_world_transform = live_world
			else:
				record.active_world_transform = live_world
			record.has_active_world_transform = true
			record.cached_release_world_transform = record.active_world_transform
			record.has_cached_release_pose = true

			var target_weight := record.active_target.weight
			if acquire_seconds <= 0.0:
				record.blend_weight = target_weight
			else:
				record.blend_weight = move_toward(
					record.blend_weight, target_weight, safe_delta / acquire_seconds
				)
			if record.fsm.state_key() == ShPoseSlotFsm.STATE_ACQUIRING and not record.transfer_active and is_equal_approx(
				record.blend_weight, target_weight
			):
				record.fsm.send_settled()
		elif record.fsm.is_releasing():
			if release_seconds <= 0.0:
				record.blend_weight = 0.0
			else:
				record.blend_weight = move_toward(record.blend_weight, 0.0, safe_delta / release_seconds)
			if record.blend_weight <= 0.0001:
				record.blend_weight = 0.0
				record.has_cached_release_pose = false
				record.cached_release_target = null
				record.fsm.send_release_finished()


func slot_state(slot: StringName) -> StringName:
	var record := _slots.get(slot) as _SlotRecord
	return record.fsm.state_key() if record != null else ShPoseSlotFsm.STATE_FREE


func slot_token(slot: StringName) -> int:
	var record := _slots.get(slot) as _SlotRecord
	if record == null or record.active_target == null:
		return 0
	return record.active_target.token


func slot_weight(slot: StringName) -> float:
	var record := _slots.get(slot) as _SlotRecord
	return record.blend_weight if record != null else 0.0


func is_slot_transferring(slot: StringName) -> bool:
	var record := _slots.get(slot) as _SlotRecord
	return record != null and record.transfer_active


func is_slot_loaded(slot: StringName) -> bool:
	return slot_state(slot) == ShPoseSlotFsm.STATE_HELD


func slot_target(slot: StringName) -> ShSupportTarget:
	var record := _slots.get(slot) as _SlotRecord
	return record.active_target if record != null else null


## Metadata for the pose being blended, including a released target.
func slot_effective_target(slot: StringName) -> ShSupportTarget:
	var record := _slots.get(slot) as _SlotRecord
	if record == null:
		return null
	if record.active_target != null:
		return record.active_target
	return record.cached_release_target if record.has_cached_release_pose and record.fsm.is_releasing() else null


func slot_world_transform(slot: StringName) -> Transform3D:
	var record := _slots.get(slot) as _SlotRecord
	if record == null:
		return Transform3D.IDENTITY
	if record.has_active_world_transform:
		return record.active_world_transform
	if record.has_cached_release_pose:
		return record.cached_release_world_transform
	return Transform3D.IDENTITY


func has_active_or_releasing_pose(slot: StringName) -> bool:
	var record := _slots.get(slot) as _SlotRecord
	if record == null:
		return false
	return (record.active_target != null and record.has_active_world_transform) or (
		record.fsm.is_releasing() and record.has_cached_release_pose
	)


func record_measurement(slot: StringName, measured_world: Vector3, target_world: Vector3) -> void:
	var record := _slots.get(slot) as _SlotRecord
	if record == null:
		return
	record.last_measured_world_point = measured_world
	record.last_target_world_point = target_world
	record.last_error_metres = measured_world.distance_to(target_world)
	record.has_measurement = true


func slot_error_metres(slot: StringName) -> float:
	var record := _slots.get(slot) as _SlotRecord
	return record.last_error_metres if record != null and record.has_measurement else -1.0


func status_summary() -> Dictionary:
	var result := {}
	for slot_name in ShSupportTarget.VALID_SLOTS:
		var record := _slots[slot_name] as _SlotRecord
		result[slot_name] = {
			"state": record.fsm.state_key(),
			"token": record.active_target.token if record.active_target != null else 0,
			"weight": record.blend_weight,
			"error_cm": record.last_error_metres * 100.0 if record.has_measurement else -1.0,
		}
	return result


func _can_preempt(record: _SlotRecord, incoming: ShSupportTarget, check_frame: int) -> bool:
	if record.active_target == null:
		return true
	if not record.active_target.is_valid(check_frame):
		return true
	var existing := record.active_target
	var existing_station_lock := existing.source == ShSupportTarget.Source.STATION and (
		existing.intent == ShSupportTarget.Intent.LOCKED
	)
	if existing_station_lock and incoming.source == ShSupportTarget.Source.GROUND:
		return false
	if incoming.priority < existing.priority and incoming.source != existing.source:
		return false
	return true
