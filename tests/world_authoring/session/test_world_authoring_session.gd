extends "res://tests/sandboxed_test.gd"
## The WorldSession authoring bridge owns only save moments, scoped authority
## and its injected workspace. Revision storage and playtest reset are tested
## without the #161 loader or gameplay SaveScope composition.


class Authority extends RefCounted:
	pass


class FakeRevisionStore extends WorldRevisionStore:
	var current: WorldRevisionStore.Head
	var authorized := true
	var fail_next := false
	var attempts: Array[Dictionary] = []
	var commits: Array[Dictionary] = []
	var recovery_ack_count := 0
	var recovery_granted := false

	func _init(initial_head: WorldRevisionStore.Head) -> void:
		super({}, {}, Callable(), Callable(), "user://world_authoring_session_test")
		current = initial_head.copy()

	func save_local(level_id: String, expected: WorldRevisionStore.Head,
			snapshot: Dictionary, dirty_cells: Array[Vector2i], kind: WorldRevisionStore.SaveKind,
			label: String = "", acknowledge_recovery := false) -> WorldRevisionStore.Result:
		attempts.append({"level_id": level_id, "expected": expected.copy(),
			"snapshot": snapshot.duplicate(true), "dirty_cells": dirty_cells.duplicate(),
			"kind": kind, "label": label, "acknowledge_recovery": acknowledge_recovery})
		if not authorized:
			return WorldRevisionStore.Result.new(false, &"unauthorized", "authority changed")
		if expected == null or not current.same_stamp(expected):
			return WorldRevisionStore.Result.new(false, &"stale_head", "head changed", current)
		if current.recovered and not recovery_granted and not acknowledge_recovery:
			return WorldRevisionStore.Result.new(false, &"recovery_ack_required", "acknowledgement needed", current)
		if fail_next:
			fail_next = false
			return WorldRevisionStore.Result.new(false, &"io_error", "injected save failure", current)
		var values := current.to_dictionary()
		values["parent_revision_id"] = current.revision_id
		values["revision_id"] = "revision-%d" % (current.generation + 1)
		values["generation"] = current.generation + 1
		values["observed_generation"] = current.generation + 1
		values["kind"] = &"autosave" if kind == WorldRevisionStore.SaveKind.AUTOSAVE else &"named"
		values["label"] = label
		values["recovered"] = false
		values["recovery_generation"] = -1
		values["recovery_revision_id"] = ""
		values["recovery_code"] = &""
		current = WorldRevisionStore.Head.new(values)
		recovery_granted = false
		var entry: Dictionary = attempts.back().duplicate(true)
		entry["head"] = current.copy()
		commits.append(entry)
		return WorldRevisionStore.Result.new(true, &"saved", "committed", current,
			null, {"written_cells": dirty_cells.duplicate()})

	func acknowledge_recovery(level_id: String,
			expected: WorldRevisionStore.Head) -> WorldRevisionStore.Result:
		recovery_ack_count += 1
		if not authorized:
			return WorldRevisionStore.Result.new(false, &"unauthorized", "authority changed")
		if expected == null or not current.same_stamp(expected):
			return WorldRevisionStore.Result.new(false, &"stale_head", "head changed", current)
		if not current.recovered:
			return WorldRevisionStore.Result.new(false, &"not_recovered", "head is not recovered", current)
		recovery_granted = true
		return WorldRevisionStore.Result.new(true, &"acknowledged", "recovery acknowledged", current,
			null, {"level_id": level_id, "content_changed": false})


class WorkspaceFactory extends RefCounted:
	var bindings: Dictionary
	var latest: WorldAuthoringEdits
	var created: Array[WorldAuthoringEdits] = []
	var return_latest := false

	func _init(callbacks: Dictionary) -> void:
		bindings = callbacks

	func create(snapshot: Dictionary) -> WorldAuthoringEdits:
		if return_latest:
			return latest
		var workspace := WorldAuthoringEdits.new()
		var bind_result := workspace.bind(snapshot, bindings)
		if not bind_result.succeeded:
			return null
		latest = workspace
		created.append(workspace)
		return workspace


var _failed := false
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)


func _run() -> void:
	await _case_session_saves_and_authority()
	await _case_reentrant_named_save_after_commit()
	await _case_stale_head_keeps_working_edits()
	await _case_level_exit_failure_keeps_dirty_data()
	await _case_recovery_acknowledgement()
	await _case_disposable_playtest_reset()
	if _failed:
		printerr("test_world_authoring_session: FAIL")
		quit(1)
		return
	print("PASS test_world_authoring_session (%d checks)" % _checks)
	quit(0)


func _case_session_saves_and_authority() -> void:
	var authority := Authority.new()
	var initial := _make_snapshot()
	var workspace := _make_workspace(initial, authority)
	var initial_head := _make_head(false)
	var store := FakeRevisionStore.new(initial_head)
	var service := WorldAuthoringService.new("fixture-level", workspace, store, initial_head)
	var pair := _make_session(service)
	var holder: Node = pair.holder
	var session: WorldSession = pair.session
	session.start()

	var initial_move_ok := await _move(workspace, authority)
	_check(initial_move_ok, "a fixture edit commits before save")
	if not initial_move_ok:
		holder.free()
		return
	var saving_reasons: Array[StringName] = []
	session.saving.connect(func(reason: StringName) -> void: saving_reasons.append(reason))
	_check(session.save(&"interval"), "session interval moment reaches its services")
	_check(store.attempts.size() == 1 and store.commits.size() == 1,
			"interval moment publishes one autosave")
	_check(store.commits[0].kind == WorldRevisionStore.SaveKind.AUTOSAVE,
			"session save uses the autosave revision kind")
	_check(store.commits[0].dirty_cells.size() == 2,
			"autosave uses the captured source and destination cells")
	_check(workspace.dirty_cells().is_empty(), "successful autosave acknowledges its exact snapshot")
	_check(not session.save(&"background"), "same-frame save request is rejected by WorldSession")
	_check(store.attempts.size() == 1 and saving_reasons == [&"interval"],
			"same-frame request performs no extra authoring write")

	var named := service.save_named("Boundary checkpoint")
	_check(named.ok and store.commits.size() == 2, "named save writes a separate revision")
	_check(store.commits[1].kind == WorldRevisionStore.SaveKind.NAMED
			and store.commits[1].dirty_cells.is_empty(),
			"clean named checkpoint carries no changed payload cells")
	_check(store.commits[1].label == "Boundary checkpoint", "named label reaches the store")

	var later_move_ok := await _move(workspace, authority, Vector3(130.0, 0.0, -1.0))
	_check(later_move_ok, "a later edit becomes dirty independently")
	if not later_move_ok:
		holder.free()
		return
	store.authorized = false
	var revoked := service.save_named("Denied")
	_check(not revoked.ok and revoked.code == &"unauthorized",
			"store policy change is rechecked at the save boundary")
	_check(workspace.dirty_cells().size() == 2,
			"unauthorized store result keeps the working edits dirty")
	store.authorized = true
	store.fail_next = true
	var failed := service.save_named("Retry me")
	_check(not failed.ok and failed.code == &"io_error", "injected store failure is reported")
	_check(workspace.dirty_cells().size() == 2,
			"failed named save keeps the exact working cells dirty")

	session.role = WorldSession.Role.GUEST
	_check(not service.session_write_eligible()
			and service.session_write_block_reason() == &"guest",
			"guest role change disables the service immediately")
	var before_guest := store.attempts.size()
	var guest := service.save_named("Guest attempt")
	_check(not guest.ok and guest.code == &"guest" and store.attempts.size() == before_guest,
			"guest named save is denied before entering the store")
	session.role = WorldSession.Role.LOCAL
	_check(service.session_write_eligible(), "returning local authority restores session eligibility")
	var retried := service.save_named("Retry me")
	_check(retried.ok and workspace.dirty_cells().is_empty(),
			"a later authorized named save acknowledges the unchanged dirty snapshot")

	await process_frame
	await process_frame
	var exit_move_ok := await _move(workspace, authority, Vector3(-70.0, 0.0, 1.0))
	_check(exit_move_ok, "level-exit test edit is ready")
	if not exit_move_ok:
		holder.free()
		return
	var before_exit := store.attempts.size()
	var exit_reasons: Array[StringName] = []
	session.saving.connect(func(reason: StringName) -> void: exit_reasons.append(reason))
	holder.free()
	_check(exit_reasons == [&"level_exit"], "WorldSession supplies its level-exit save point")
	_check(store.attempts.size() == before_exit + 1
			and store.commits.back().kind == WorldRevisionStore.SaveKind.AUTOSAVE,
			"level exit uses the same autosave path")
	_check(_workspace_is_closed(workspace, authority),
			"session close cancels and closes its owned workspace")
	print("case ok: session saves and authority")


func _case_reentrant_named_save_after_commit() -> void:
	var authority := Authority.new()
	var workspace := _make_workspace(_make_snapshot(), authority)
	var head := _make_head(false)
	var store := FakeRevisionStore.new(head)
	var service := WorldAuthoringService.new("fixture-level", workspace, store, head)
	var pair := _make_session(service)
	var holder: Node = pair.holder
	var session: WorldSession = pair.session
	session.start()
	var outcomes: Array[WorldAuthoringService.SaveOutcome] = []
	var save_from_committed := func(_receipt: WorldAuthoringEdits.Receipt) -> void:
		outcomes.append(service.save_named("Committed callback"))
	workspace.committed.connect(save_from_committed)
	var move_ok := await _move(workspace, authority)
	_check(move_ok, "transaction completes with a save listener attached")
	if not move_ok:
		workspace.committed.disconnect(save_from_committed)
		holder.free()
		return
	_check(outcomes.size() == 1 and outcomes[0].ok and outcomes[0].workspace_acknowledged,
			"a committed listener can save and acknowledge the current snapshot reentrantly")
	_check(store.commits.size() == 1 and workspace.dirty_cells().is_empty(),
			"reentrant named save publishes once without leaving unacknowledged dirty data")
	_check(String(workspace.snapshot().manifest.revision_id) == store.current.revision_id,
			"workspace snapshot base manifest follows the acknowledged revision")
	workspace.committed.disconnect(save_from_committed)
	holder.free()
	print("case ok: reentrant named save")


func _case_stale_head_keeps_working_edits() -> void:
	var authority := Authority.new()
	var workspace := _make_workspace(_make_snapshot(), authority)
	var original_head := _make_head(false)
	var store := FakeRevisionStore.new(original_head)
	var service := WorldAuthoringService.new("fixture-level", workspace, store, original_head)
	var pair := _make_session(service)
	var holder: Node = pair.holder
	var session: WorldSession = pair.session
	session.start()
	var move_ok := await _move(workspace, authority)
	_check(move_ok, "stale-head fixture edit commits")
	if not move_ok:
		holder.free()
		return
	var external_values := store.current.to_dictionary()
	external_values["revision_id"] = "external-writer-revision"
	external_values["generation"] = 1
	external_values["observed_generation"] = 1
	external_values["manifest_sha256"] = "external-writer-hash"
	store.current = WorldRevisionStore.Head.new(external_values)
	var stale := service.save_named("Stale attempt")
	_check(not stale.ok and stale.code == &"stale_head",
			"store rejects a save based on an older observed head")
	_check(service.current_head().same_stamp(original_head)
			and workspace.dirty_cells().size() == 2,
			"stale result does not advance the service head or clear the workspace")
	holder.free()
	print("case ok: stale head keeps working edits")


func _case_level_exit_failure_keeps_dirty_data() -> void:
	var authority := Authority.new()
	var workspace := _make_workspace(_make_snapshot(), authority)
	var head := _make_head(false)
	var store := FakeRevisionStore.new(head)
	var service := WorldAuthoringService.new("fixture-level", workspace, store, head)
	var pair := _make_session(service)
	var holder: Node = pair.holder
	var session: WorldSession = pair.session
	session.start()
	var move_ok := await _move(workspace, authority)
	_check(move_ok, "exit-failure fixture edit commits")
	if not move_ok:
		holder.free()
		return
	store.fail_next = true
	await process_frame
	await process_frame
	var outcomes: Array[WorldAuthoringService.SaveOutcome] = []
	service.save_finished.connect(func(outcome: WorldAuthoringService.SaveOutcome) -> void:
		outcomes.append(outcome))
	holder.free()
	_check(not outcomes.is_empty() and not outcomes.back().ok
			and outcomes.back().code == &"io_error",
			"failed level-exit save emits its failure result")
	_check(_workspace_is_closed(workspace, authority), "failed exit still releases workspace previews")
	_check(workspace.dirty_cells().size() == 2 and not workspace.snapshot().is_empty(),
			"failed level-exit save keeps its closed workspace data readable")
	print("case ok: level exit failure")


func _case_recovery_acknowledgement() -> void:
	var authority := Authority.new()
	var workspace := _make_workspace(_make_snapshot(), authority)
	var recovered_head := _make_head(true)
	var store := FakeRevisionStore.new(recovered_head)
	var service := WorldAuthoringService.new("fixture-level", workspace, store, recovered_head)
	var pair := _make_session(service)
	var holder: Node = pair.holder
	var session: WorldSession = pair.session
	session.start()
	var move_ok := await _move(workspace, authority)
	_check(move_ok, "recovery fixture has pending edits")
	if not move_ok:
		holder.free()
		return
	_check(not service.session_write_eligible()
			and service.session_write_block_reason() == &"recovery_ack_required",
			"recovered head blocks later writes pending acknowledgement")
	var blocked := service.save_named("Before acknowledgement")
	_check(not blocked.ok and blocked.code == &"recovery_ack_required"
			and store.attempts.is_empty(), "recovery gate rejects content writes before store entry")
	var ack := service.acknowledge_recovery()
	_check(ack.ok and ack.code == &"acknowledged" and store.recovery_ack_count == 1,
			"explicit recovery acknowledgement is recorded")
	_check(service.current_head().same_stamp(recovered_head)
			and service.current_head().recovered,
			"acknowledgement does not invent a new head identity")
	_check(service.session_write_eligible(), "acknowledgement re-enables local write eligibility")
	var saved := service.save_named("Recovered work")
	_check(saved.ok and store.commits.size() == 1 and not service.current_head().recovered,
			"the acknowledged recovered head can save a parent-linked revision")
	holder.free()
	print("case ok: recovery acknowledgement")


func _case_disposable_playtest_reset() -> void:
	var authority := Authority.new()
	var initial := _make_snapshot()
	var factory := WorkspaceFactory.new(_bindings(authority))
	var playtest := WorldAuthoringPlaytest.from_validated_snapshot(initial, factory.create)
	_check(playtest != null, "playtest creates an in-memory edit workspace from the validated snapshot")
	if playtest == null:
		return
	var frozen := playtest.starting_snapshot()
	frozen.manifest.display_name = "changed caller copy"
	_check(playtest.starting_snapshot().manifest.get("display_name", "") == "",
			"playtest start snapshot is isolated from caller mutation")
	var first := playtest.workspace
	var move_ok := await _move(first, authority)
	_check(move_ok, "playtest edits its independent workspace")
	if not move_ok:
		playtest.close()
		return
	_check(not first.dirty_cells().is_empty(), "playtest edit is dirty only in the disposable workspace")
	_check(not playtest.has_method("save_named"), "playtest overlay has no persistent save API")
	factory.return_latest = true
	_check(not playtest.reset() and playtest.workspace == first,
			"reset rejects a factory that returns the active workspace")
	_check(not _workspace_is_closed(first, authority), "failed reset leaves the prior playtest workspace active")
	factory.return_latest = false
	_check(playtest.reset(), "reset rebuilds a fresh playtest workspace")
	_check(_workspace_is_closed(first, authority) and playtest.workspace != first,
			"successful reset closes the previous workspace")
	_check(playtest.workspace.snapshot() == playtest.starting_snapshot()
			and playtest.workspace.dirty_cells().is_empty(),
			"reset returns exactly to the frozen starting revision")
	playtest.close()
	_check(playtest.workspace == null, "closing playtest discards its active in-memory workspace")
	print("case ok: disposable playtest reset")


func _make_session(service: WorldAuthoringService) -> Dictionary:
	var holder := Node.new()
	var session := WorldSession.new()
	session.role = WorldSession.Role.LOCAL
	_check(session.add_service(service), "authoring service attaches before session start")
	holder.add_child(session)
	root.add_child(holder)
	return {"holder": holder, "session": session}


func _make_head(recovered: bool) -> WorldRevisionStore.Head:
	return WorldRevisionStore.Head.new({
		"level_id": "fixture-level",
		"revision_id": "seed-revision",
		"parent_revision_id": "",
		"generation": 0,
		"observed_generation": 0,
		"kind": &"seed",
		"label": "",
		"display_name": "Fixture world",
		"manifest_sha256": "seed-hash",
		"recovered": recovered,
		"recovery_generation": 1 if recovered else -1,
		"recovery_revision_id": "damaged-revision" if recovered else "",
		"recovery_code": &"unreadable" if recovered else &"",
	})


func _make_snapshot() -> Dictionary:
	return {
		"manifest": {
			"level_id": "fixture-level",
			"revision_id": "seed-revision",
			"display_name": "",
		},
		"chunks": {
			Vector2i(0, 0): {
				"placements": [{
					"placement_id": "fixture-placement",
					"asset_id": "fixture-beam",
					"position_m": [1.0, 0.0, 1.0],
					"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
					"scale": 1.0,
					"overrides": {},
				}],
			},
			Vector2i(1, 0): {"placements": []},
			Vector2i(2, -1): {"placements": []},
			Vector2i(-2, 0): {"placements": []},
		},
	}


func _make_workspace(snapshot: Dictionary, authority: RefCounted) -> WorldAuthoringEdits:
	var workspace := WorldAuthoringEdits.new()
	var result := workspace.bind(snapshot, _bindings(authority))
	_check(result.succeeded, "minimal authoring snapshot binds: %s" % result.reason)
	return workspace


func _bindings(authority: RefCounted) -> Dictionary:
	return {
		"authorize": func(actor: RefCounted, _operation: StringName, _placement_id: StringName) -> bool:
			return actor == authority,
		"cell_for_position": func(position: Vector3) -> Vector2i:
			return Vector2i(floori(position.x / 64.0), floori(position.z / 64.0)),
		"local_for_position": func(position: Vector3) -> Vector3:
			var cell := Vector2i(floori(position.x / 64.0), floori(position.z / 64.0))
			return Vector3(position.x - cell.x * 64.0, position.y, position.z - cell.y * 64.0),
		"world_for_position": func(cell: Vector2i, local: Vector3) -> Vector3:
			return Vector3(local.x + cell.x * 64.0, local.y, local.z + cell.y * 64.0),
		"cell_in_scope": func(_cell: Vector2i, _manifest: Dictionary) -> bool:
			return true,
		"footprint_local_bounds": func(_record: Dictionary) -> AABB:
			return AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 1.0, 1.0)),
		"validate_move": func(_before: Dictionary, _after: Dictionary, _source: Vector2i,
				_destination: Vector2i, _touched: Array[Vector2i], _snapshot: Dictionary) -> StringName:
			return &"",
		"cells_ready": func(_cells: Array[Vector2i]) -> bool:
			return true,
		"stage_handoff": func(_before: Dictionary, _after: Dictionary, _changed: Array[Vector2i],
				_touched: Array[Vector2i]) -> Variant:
			return true,
		"commit_handoff": func(_lease: Variant) -> bool:
			return true,
		"rollback_handoff": func(_lease: Variant) -> bool:
			return true,
	}


func _move(workspace: WorldAuthoringEdits, authority: RefCounted,
		position := Vector3(70.0, 0.0, 1.0)) -> bool:
	var stamp := workspace.workspace_stamp()
	var preview_result := workspace.preview(
		WorldAuthoringEdits.MovePlacement.new(&"fixture-placement", position), stamp, authority)
	if not preview_result.succeeded or preview_result.preview == null:
		printerr("move preview failed: %s" % preview_result.reason)
		return false
	var preview := preview_result.preview
	var prepared := await workspace.prepare_preview(preview.token, authority)
	if not prepared.succeeded:
		printerr("move prepare failed: %s" % prepared.reason)
		return false
	var applied := await workspace.apply(preview.token, stamp, authority)
	if not applied.succeeded:
		printerr("move apply failed: %s" % applied.reason)
	return applied.succeeded


func _workspace_is_closed(workspace: WorldAuthoringEdits, authority: RefCounted) -> bool:
	var result := workspace.preview(
		WorldAuthoringEdits.MovePlacement.new(&"fixture-placement", Vector3(70.0, 0.0, 1.0)),
		workspace.workspace_stamp(), authority)
	return result.reason == &"closed"
