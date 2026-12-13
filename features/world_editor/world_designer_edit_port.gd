class_name WorldDesignerEditPort
extends RefCounted

## Adapts the editor shell to one #162 move workspace. The workspace owns
## validation, readiness, chunk handoff, receipts, and save integration.

var _workspace: WorldAuthoringEdits
var _generation := 1
var _closed := false
var _preview_authorities: Dictionary = {}


func _init(workspace: WorldAuthoringEdits = null) -> void:
	_workspace = workspace


func workspace_stamp() -> WorldAuthoringEdits.Stamp:
	if _closed or _workspace == null:
		return null
	return _workspace.workspace_stamp()


func preview(
	intent: WorldAuthoringEdits.MovePlacement,
	expected: WorldAuthoringEdits.Stamp,
	authority: RefCounted
) -> WorldDesignerEditResult:
	if not _is_available() or authority == null:
		return _unavailable_result()
	var result: WorldAuthoringEdits.Result = _workspace.preview(intent, expected, authority)
	if not result.succeeded:
		return _translate_result(result, "")
	if result.code == WorldAuthoringEdits.Code.NO_OP or result.preview == null:
		return WorldDesignerEditResult.failure(&"unavailable", "That move makes no change.")
	var token := result.preview.token
	_preview_authorities[token] = authority
	var translated := _translate_result(result, "Move preview created.")
	translated.token = token
	translated.affected_cells = result.preview.changed_cells
	return translated


func prepare_preview(token: int, authority: RefCounted) -> WorldDesignerEditResult:
	if not _is_available() or authority == null:
		return _unavailable_result()
	var generation := _generation
	var workspace := _workspace
	var result: WorldAuthoringEdits.Result = await workspace.prepare_preview(token, authority)
	if generation != _generation or _closed:
		return WorldDesignerEditResult.failure(&"cancelled", "The move preview was cancelled.")
	var translated := _translate_result(result, "Move preview is ready.")
	translated.token = token
	if result != null and result.preview != null:
		translated.affected_cells = result.preview.changed_cells
	return translated


func apply(
	token: int, expected: WorldAuthoringEdits.Stamp, authority: RefCounted
) -> WorldDesignerEditResult:
	if not _is_available() or authority == null:
		return _unavailable_result()
	var generation := _generation
	var workspace := _workspace
	var result: WorldAuthoringEdits.Result = await workspace.apply(token, expected, authority)
	if generation != _generation or _closed:
		return WorldDesignerEditResult.failure(&"cancelled", "The edit workspace changed.")
	var translated := _translate_result(result, "Placement moved.")
	if result != null and result.succeeded and result.receipt != null:
		_preview_authorities.erase(token)
		translated.receipt_id = result.receipt.id
		translated.affected_cells = result.receipt.changed_cells
		translated.history_label = "Move placement"
	return translated


func cancel_preview(token: int, authority: RefCounted) -> void:
	if _closed or _workspace == null or authority == null \
			or _preview_authorities.get(token) != authority:
		return
	# Remove the locally owned token first so a late prepare result cannot be reused.
	_preview_authorities.erase(token)
	_workspace.cancel_preview(token, authority)


func apply_inverse(
	receipt_id: int, expected: WorldAuthoringEdits.Stamp, authority: RefCounted
) -> WorldDesignerEditResult:
	if not _is_available() or authority == null:
		return _unavailable_result()
	var generation := _generation
	var workspace := _workspace
	var result: WorldAuthoringEdits.Result = await workspace.apply_inverse(
		receipt_id, expected, authority
	)
	if generation != _generation or _closed:
		return WorldDesignerEditResult.failure(&"cancelled", "The edit history was cancelled.")
	var translated := _translate_result(result, "Edit history applied.")
	if result != null and result.succeeded and result.receipt != null:
		translated.receipt_id = result.receipt.id
		translated.affected_cells = result.receipt.changed_cells
		translated.history_label = "Move placement"
	return translated


## The root owns the workspace lifetime. Closing this port only cancels tokens
## it created and discards its local capability map.
func close() -> void:
	if _closed:
		return
	_closed = true
	_generation += 1
	var workspace := _workspace
	if workspace != null:
		for token_value: Variant in _preview_authorities.keys():
			var token := int(token_value)
			var authority: RefCounted = _preview_authorities[token]
			workspace.cancel_preview(token, authority)
	_preview_authorities.clear()
	_workspace = null


func _is_available() -> bool:
	return not _closed and _workspace != null


func _unavailable_result() -> WorldDesignerEditResult:
	return WorldDesignerEditResult.failure(&"unavailable", "World editing is unavailable.")


func _translate_result(
	result: WorldAuthoringEdits.Result, success_message: String
) -> WorldDesignerEditResult:
	if result == null:
		return _unavailable_result()
	if not result.succeeded:
		var failure_code := &"unavailable"
		var message := "World editing could not complete that request."
		match result.code:
			WorldAuthoringEdits.Code.NOT_AUTHORIZED:
				failure_code = &"denied"
				message = "World edit permission changed."
			WorldAuthoringEdits.Code.STALE, \
			WorldAuthoringEdits.Code.STALE_SAVE, \
			WorldAuthoringEdits.Code.INVERSE_CONFLICT:
				failure_code = &"stale"
				message = "The world changed. Review the move and try again."
			WorldAuthoringEdits.Code.PREVIEW_CANCELLED, \
			WorldAuthoringEdits.Code.CLOSED:
				failure_code = &"cancelled"
				message = "The move preview was cancelled."
			WorldAuthoringEdits.Code.OUT_OF_SCOPE:
				failure_code = &"denied"
				message = "That move is outside this world."
			WorldAuthoringEdits.Code.INVALID_MOVE, \
			WorldAuthoringEdits.Code.FOOTPRINT_TOO_LARGE:
				failure_code = &"denied"
				message = "That move is not valid in this world."
			WorldAuthoringEdits.Code.READINESS_FAILED:
				message = "The affected world cells are not ready yet."
		return WorldDesignerEditResult.failure(failure_code, message)
	if result.code == WorldAuthoringEdits.Code.NO_OP:
		return WorldDesignerEditResult.failure(&"unavailable", "That move makes no change.")
	return WorldDesignerEditResult.success(success_message)
