class_name WorldAuthoringService
extends WorldService

## Bridges one already-open writable authoring workspace to the owning
## WorldSession's save moments. The revision store remains the only writer;
## this service captures a stable edit snapshot, asks the store to publish it,
## then acknowledges that exact snapshot back to the workspace. The service
## takes exclusive ownership of the injected workspace and closes it with
## the session; the workspace keeps its last snapshot readable after close.
##
## SaveHub moments already reach WorldSession through WorldSaveService. This
## service deliberately does not subscribe to SaveHub itself.
## Disposable playtests use WorldAuthoringPlaytest instead; they do not attach
## this persistent revision writer.

signal save_finished(outcome: SaveOutcome)
signal local_write_eligibility_changed(allowed: bool, reason: StringName)


## A Chibi-facing result that preserves the revision-store result while also
## reporting workspace acknowledgement. `ok` describes durable publication;
## a successful disk commit can therefore remain `ok` if a newer workspace
## edit prevents clearing all dirty cells.
class SaveOutcome extends RefCounted:
	var ok := false
	var code: StringName = &""
	var detail := ""
	var head: WorldRevisionStore.Head
	var store_result: WorldRevisionStore.Result
	var workspace_acknowledged := false

	func _init(result_ok := false, result_code: StringName = &"",
			result_detail := "", saved_head: WorldRevisionStore.Head = null,
			underlying: WorldRevisionStore.Result = null,
			workspace_was_acknowledged := false) -> void:
		ok = result_ok
		code = result_code
		detail = result_detail
		head = saved_head.copy() if saved_head != null else null
		store_result = underlying
		workspace_acknowledged = workspace_was_acknowledged


var _level_id := ""
var edits: WorldAuthoringEdits
var _revision_store: WorldRevisionStore
var _head: WorldRevisionStore.Head

var _recovery_acknowledged := false
var _closed := false


func _init(authored_level_id: String, workspace: WorldAuthoringEdits,
		store: WorldRevisionStore, opened_head: WorldRevisionStore.Head) -> void:
	_level_id = authored_level_id
	edits = workspace
	_revision_store = store
	_head = opened_head.copy() if opened_head != null else null
	_recovery_acknowledged = _head == null or not _head.recovered


static func of(world_session: WorldSession) -> WorldAuthoringService:
	return world_session.get_service(WorldAuthoringService) as WorldAuthoringService if world_session != null else null


## A detached copy of the expected revision head used by the next save.
func current_head() -> WorldRevisionStore.Head:
	return _head.copy() if _head != null else null


func _attach(world_session: WorldSession) -> void:
	if not world_session.role_changed.is_connected(_on_role_changed):
		world_session.role_changed.connect(_on_role_changed)


func _save(_reason: StringName) -> void:
	# WorldSession already de-duplicates same-frame save moments and issues
	# level_exit before services close. Keep all autosaves on that path.
	var outcome := _save_snapshot(WorldRevisionStore.SaveKind.AUTOSAVE, "")
	if outcome.code != &"clean":
		save_finished.emit(outcome)


## Publish a named recovery point from the current workspace snapshot.
## The label is display metadata; it does not affect identity or authorization.
func save_named(label: String) -> SaveOutcome:
	var outcome := _save_snapshot(WorldRevisionStore.SaveKind.NAMED, label)
	save_finished.emit(outcome)
	return outcome


## Acknowledge a recovered head before any later content commit. This records
## the store's grant for the exact observed head; it does not create a revision
## or manufacture a different head stamp.
func acknowledge_recovery() -> SaveOutcome:
	var blocked := _session_block_reason()
	if blocked != &"":
		return _local_outcome(blocked, "The authoring workspace cannot acknowledge recovery now.")
	if not _head.recovered:
		_recovery_acknowledged = true
		return _local_outcome(&"already_acknowledged", "This head does not need recovery acknowledgement.", true)
	if _recovery_acknowledged:
		return _local_outcome(&"already_acknowledged", "Recovery was acknowledged for this head.", true)
	var result := _revision_store.acknowledge_recovery(_level_id, _head.copy())
	if not result.ok:
		return _store_outcome(result, false)
	_recovery_acknowledged = true
	local_write_eligibility_changed.emit(session_write_eligible(), _session_write_block_reason())
	return _store_outcome(result, true)


## Current session-local gates. The injected store policy remains authoritative
## and is checked at each write entry and immediately before publication.
## `WorldSession.role` is read each time, so a guest transition takes effect
## without reopening the level.
func session_write_block_reason() -> StringName:
	return _session_write_block_reason()


func session_write_eligible() -> bool:
	return _session_write_block_reason() == &""


func _close() -> void:
	if session != null and session.role_changed.is_connected(_on_role_changed):
		session.role_changed.disconnect(_on_role_changed)
	_closed = true
	if edits != null:
		# Closing releases prepared leases and prevents late mutations. Its last
		# captured snapshot remains readable if a save failed during level exit.
		edits.close()


func _save_snapshot(kind: WorldRevisionStore.SaveKind, label: String) -> SaveOutcome:
	var blocked := _session_block_reason()
	if blocked != &"":
		return _local_outcome(blocked, "World authoring writes are currently unavailable.")
	if _head.recovered and not _recovery_acknowledged:
		return _local_outcome(&"recovery_ack_required",
				"Acknowledge the recovered head before saving a new revision.")
	var captured := edits.capture_snapshot()
	if kind == WorldRevisionStore.SaveKind.AUTOSAVE and captured.dirty_cells.is_empty():
		return _local_outcome(&"clean", "The working snapshot has no unsaved cells.", true)
	var result := _revision_store.save_local(_level_id, _head.copy(), captured.snapshot,
			captured.dirty_cells, kind, label, false)
	if not result.ok:
		return _store_outcome(result, false)
	if result.head == null:
		return _local_outcome(&"invalid_store_result",
				"The revision store committed without returning its new head.", false, result)

	# The head is durable even if later workspace edits keep some cells dirty.
	_head = result.head.copy()
	_recovery_acknowledged = not _head.recovered
	local_write_eligibility_changed.emit(session_write_eligible(), _session_write_block_reason())
	var acknowledged := edits.mark_saved(captured, _head.revision_id)
	var outcome := SaveOutcome.new(true, result.code, result.detail, _head, result,
			acknowledged.ok)
	if not acknowledged.ok:
		outcome.detail = "Revision committed; workspace acknowledgement failed: %s" % acknowledged.detail
	return outcome


func _session_write_block_reason() -> StringName:
	var session_reason := _session_block_reason()
	if session_reason != &"":
		return session_reason
	if _head.recovered and not _recovery_acknowledged:
		return &"recovery_ack_required"
	return &""


func _session_block_reason() -> StringName:
	if _closed:
		return &"closed"
	if session == null or not session.is_running():
		return &"session_not_running"
	if session.role == WorldSession.Role.GUEST:
		return &"guest"
	if _level_id.is_empty() or edits == null or _revision_store == null or _head == null:
		return &"workspace_unavailable"
	if _head.level_id != _level_id:
		return &"workspace_head_mismatch"
	var stamp := edits.workspace_stamp()
	if String(stamp.world_id) != _level_id or String(stamp.base_revision_id) != _head.revision_id:
		return &"workspace_head_mismatch"
	return &""


func _local_outcome(code: StringName, detail: String, result_ok := false,
			underlying: WorldRevisionStore.Result = null) -> SaveOutcome:
	return SaveOutcome.new(result_ok, code, detail, _head, underlying, false)


func _store_outcome(result: WorldRevisionStore.Result,
			workspace_was_acknowledged: bool) -> SaveOutcome:
	return SaveOutcome.new(result.ok, result.code, result.detail,
			result.head if result.head != null else _head,
			result, workspace_was_acknowledged)


func _on_role_changed(_role: WorldSession.Role) -> void:
	local_write_eligibility_changed.emit(session_write_eligible(), _session_write_block_reason())
