extends SceneTree

## Runnable Signal Up / Call Down demo. The in-memory owner models a commit;
## production ColonyWorld saves before durable callbacks.
## Adapted from the pinned upstream pattern; attribution is in ../UPSTREAM.md.
class DemoPlacementResult extends RefCounted:
	var ok: bool
	var object_id: StringName
	var reason: StringName
	var replayed: bool
	var record: Dictionary

	func _init(p_ok: bool, p_id: StringName = &"", p_reason: StringName = &"",
			p_record: Dictionary = {}, p_replayed: bool = false) -> void:
		ok = p_ok
		object_id = p_id
		reason = p_reason
		record = p_record.duplicate(true)
		replayed = p_replayed

	func to_dictionary() -> Dictionary:
		return {"ok": ok, "object_id": object_id, "reason": reason,
			"record": record.duplicate(true), "replayed": replayed}


class DemoPlantingAuthority extends RefCounted:
	signal placement_committed(record: Dictionary)
	var _tick := 42
	var _seeds := 1
	var _inventory_revision := 0
	var _placements: Dictionary[StringName, Dictionary] = {}
	var _receipts: Dictionary[StringName, Dictionary] = {}

	func request_placement(actor: StringName, request: StringName, item: StringName,
			target: Vector3, expected_revision: int) -> DemoPlacementResult:
		if actor.is_empty() or request.is_empty() or item.is_empty():
			return DemoPlacementResult.new(false, &"", &"request_identity_missing")
		var key := StringName("%s:%s" % [actor, request])
		var payload := {"item": item, "target": target, "expected_revision": expected_revision}
		if _receipts.has(key):
			var receipt: Dictionary = _receipts[key]
			if receipt.payload != payload:
				return DemoPlacementResult.new(false, &"", &"request_id_reused")
			var saved: Dictionary = receipt.result
			return DemoPlacementResult.new(true, saved.object_id, &"", saved.record, true)
		if expected_revision != _inventory_revision:
			return DemoPlacementResult.new(false, &"", &"stale_inventory_revision")
		if _seeds <= 0:
			return DemoPlacementResult.new(false, &"", &"missing_seed")

		var id := StringName("plant:%s:%s" % [actor, request])
		var record := {"object_id": id, "actor_id": actor, "definition_id": item,
			"target": target, "planted_tick": _tick}
		# Install owner state and receipt before notifying local observers.
		_placements[id] = record.duplicate(true)
		_seeds -= 1
		_inventory_revision += 1
		var result := DemoPlacementResult.new(true, id, &"", record)
		_receipts[key] = {"payload": payload, "result": result.to_dictionary()}
		placement_committed.emit(record.duplicate(true))
		return result

	func snapshot() -> Dictionary:
		return {"world_tick": _tick, "seed_count": _seeds,
			"inventory_revision": _inventory_revision, "placements": _placements.duplicate(true)}


class DemoPlantingInput extends RefCounted:
	signal confirmed(actor: StringName, request: StringName, item: StringName,
		target: Vector3, inventory_revision: int)

	func confirm_plant(actor: StringName, request: StringName, item: StringName,
			target: Vector3, inventory_revision: int) -> void:
		confirmed.emit(actor, request, item, target, inventory_revision)


var _input: DemoPlantingInput
var _authority: DemoPlantingAuthority
var _result: DemoPlacementResult
var _signal_count := 0
var _early_observer_saw_commit := false


func _initialize() -> void:
	_bind_dependencies(DemoPlantingInput.new(), DemoPlantingAuthority.new())
	_authority.placement_committed.connect(_on_placement_committed) # Early observer.
	_input.confirm_plant(&"chibi", &"request-001", &"forked-birch", Vector3(2, 0, 3), 0)
	if _result == null or not _result.ok or not _early_observer_saw_commit:
		push_error("Expected a typed result and committed state before the local signal.")
		quit(1)
		return

	var state := _authority.snapshot()
	if not state.placements.has(_result.object_id) or state.seed_count != 0:
		push_error("Expected one committed plant and one spent seed.")
		quit(1)
		return
	print("STATE plant=%s seed_count=%d" % [_result.object_id, state.seed_count])

	# This view missed the earlier signal; it recovers from current owner state.
	var late_state := _authority.snapshot()
	if not late_state.placements.has(_result.object_id):
		push_error("Late reader could not recover the plant from a snapshot.")
		quit(1)
		return
	print("LATE READ sees plant=%s from current snapshot" % _result.object_id)

	var replay := _authority.request_placement(
		&"chibi", &"request-001", &"forked-birch", Vector3(2, 0, 3), 0)
	if not replay.ok or not replay.replayed or _signal_count != 1 \
			or _authority.snapshot().seed_count != 0:
		push_error("Replay must not debit a seed or emit another commit signal.")
		quit(1)
		return
	print("REPLAY accepted=%s replayed=%s signals=%d" % [
		replay.ok, replay.replayed, _signal_count])
	quit(0)


func _bind_dependencies(plant_input: DemoPlantingInput,
		planting_authority: DemoPlantingAuthority) -> void:
	_input = plant_input # The coordinator receives dependencies from its owner.
	_authority = planting_authority
	_input.confirmed.connect(_on_plant_confirmed)


func _on_plant_confirmed(actor: StringName, request: StringName, item: StringName,
		target: Vector3, inventory_revision: int) -> void:
	_result = _authority.request_placement(actor, request, item, target, inventory_revision)
	print("RESULT accepted=%s object=%s reason=%s" % [
		_result.ok, _result.object_id, _result.reason])


func _on_placement_committed(record: Dictionary) -> void:
	_signal_count += 1
	var state := _authority.snapshot()
	_early_observer_saw_commit = state.placements.has(record.object_id) and state.seed_count == 0
	if not _early_observer_saw_commit:
		push_error("The owner signaled before its placement and seed debit were visible.")
	print("SIGNAL local placement_committed object=%s planted_tick=%d" % [
		record.object_id, record.planted_tick])


# Source pattern: Divergent AI Game Dev Agentic Skills, revision
# db004d74c40686ca2f7a35fe067b119a9cda593e; see ../UPSTREAM.md and LICENSE.
