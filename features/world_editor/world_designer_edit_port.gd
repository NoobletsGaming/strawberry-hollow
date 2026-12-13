class_name WorldDesignerEditPort
extends RefCounted

## Adapts the editor shell to one #162 move workspace. The workspace owns
## validation, readiness, chunk handoff, receipts, and save integration.

var _workspace: WorldAuthoringEdits
var _generation := 1
var _plan_generation := 0
var _planning_in_flight := false
var _closed := false
var _preview_authorities: Dictionary = {}
var _preview_history_labels: Dictionary = {}
var _feature_adapters: Dictionary = {}


func _init(workspace: WorldAuthoringEdits = null, feature_adapters: Array = []) -> void:
	_workspace = workspace
	set_feature_adapters(feature_adapters)


func set_feature_adapters(feature_adapters: Array) -> void:
	_feature_adapters.clear()
	for adapter_value: Variant in feature_adapters:
		if not adapter_value is WorldAuthoringFeatureAdapter:
			continue
		var adapter := adapter_value as WorldAuthoringFeatureAdapter
		if not adapter.feature_kind.is_empty():
			_feature_adapters[adapter.feature_kind] = adapter


func workspace_stamp() -> WorldAuthoringEdits.Stamp:
	if _closed or _workspace == null:
		return null
	return _workspace.workspace_stamp()


## Immutable authored data for bounded developer queries. Callers can inspect
## the snapshot but edits still go through typed intents and preview tokens.
func snapshot() -> Dictionary:
	if _closed or _workspace == null:
		return {}
	return _workspace.snapshot()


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
	_preview_history_labels[token] = "Move placement"
	var translated := _translate_result(result, "Move preview created.")
	translated.token = token
	translated.affected_cells = result.preview.changed_cells
	return translated


## Dispatch an already-typed tool intent through the registered game adapters.
## Plain dictionaries and unregistered feature intents are never accepted.
func preview_intent(
	intent: Variant,
	expected: WorldAuthoringEdits.Stamp,
	authority: RefCounted
) -> WorldDesignerEditResult:
	if intent is WorldAuthoringEdits.MovePlacement:
		return preview(intent as WorldAuthoringEdits.MovePlacement, expected, authority)
	if not _is_available() or authority == null:
		return _unavailable_result()
	var adapter := _adapter_for_intent(intent)
	if adapter == null:
		return WorldDesignerEditResult.failure(&"invalid", "That world tool request is not supported.")
	var plan := adapter.build_patch_plan(intent, _workspace.snapshot())
	return _register_patch_preview(adapter, plan, expected, authority)


## Async counterpart used by interactive tools. Heavy portable plan builders may
## yield while their bounded data-only solver runs outside the input thread.
func preview_intent_async(
	intent: Variant,
	expected: WorldAuthoringEdits.Stamp,
	authority: RefCounted
) -> WorldDesignerEditResult:
	if intent is WorldAuthoringEdits.MovePlacement:
		return preview(intent as WorldAuthoringEdits.MovePlacement, expected, authority)
	if not _is_available() or authority == null:
		return _unavailable_result()
	if _planning_in_flight:
		_plan_generation += 1
		return WorldDesignerEditResult.failure(&"unavailable",
			"A world edit is still being prepared. Try again when it finishes.")
	var adapter := _adapter_for_intent(intent)
	if adapter == null:
		return WorldDesignerEditResult.failure(&"invalid", "That world tool request is not supported.")
	_plan_generation += 1
	var plan_generation := _plan_generation
	var generation := _generation
	_planning_in_flight = true
	var snapshot := _workspace.snapshot()
	var plan: WorldAuthoringEdits.PatchPlan
	if adapter.has_method("build_patch_plan_async"):
		plan = await adapter.call("build_patch_plan_async", intent, snapshot)
	else:
		plan = adapter.build_patch_plan(intent, snapshot)
	_planning_in_flight = false
	if plan_generation != _plan_generation or generation != _generation \
			or _closed or not _is_available():
		return WorldDesignerEditResult.failure(&"cancelled", "The edit plan was cancelled.")
	if _feature_adapters.get(adapter.feature_kind) != adapter:
		return WorldDesignerEditResult.failure(&"cancelled", "The world tool changed while preparing the edit.")
	return _register_patch_preview(adapter, plan, expected, authority)


## Invalidate a solver currently yielding before it has a workspace preview token.
func cancel_pending_plans() -> void:
	_plan_generation += 1


func _register_patch_preview(
	adapter: WorldAuthoringFeatureAdapter,
	plan: WorldAuthoringEdits.PatchPlan,
	expected: WorldAuthoringEdits.Stamp,
	authority: RefCounted
) -> WorldDesignerEditResult:
	if plan == null or plan.feature_kind != adapter.feature_kind:
		return WorldDesignerEditResult.failure(&"invalid", "That world tool request could not be prepared.")
	plan._bind_adapter(adapter)
	var result: WorldAuthoringEdits.Result = _workspace.preview_patch(plan, expected, authority)
	if not result.succeeded:
		return _translate_result(result, "")
	if result.code == WorldAuthoringEdits.Code.NO_OP or result.preview == null:
		return WorldDesignerEditResult.failure(&"unavailable", "That edit makes no change.")
	var token := result.preview.token
	_preview_authorities[token] = authority
	_preview_history_labels[token] = _history_label_for(result.preview.feature_kind)
	var translated := _translate_result(result, "Edit preview created.")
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
	var translated := _translate_result(result, "World edit applied.")
	if result != null and result.succeeded and result.receipt != null:
		var history_label := str(_preview_history_labels.get(token, "Move placement"))
		_preview_authorities.erase(token)
		_preview_history_labels.erase(token)
		translated.receipt_id = result.receipt.id
		translated.affected_cells = result.receipt.changed_cells
		translated.history_label = history_label
	return translated


func cancel_preview(token: int, authority: RefCounted) -> void:
	if _closed or _workspace == null or authority == null \
			or _preview_authorities.get(token) != authority:
		return
	# Remove the locally owned token first so a late prepare result cannot be reused.
	_preview_authorities.erase(token)
	_preview_history_labels.erase(token)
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
		translated.history_label = _history_label_for(result.receipt.feature_kind)
	return translated


## The root owns the workspace lifetime. Closing this port only cancels tokens
## it created and discards its local capability map.
func close() -> void:
	if _closed:
		return
	_closed = true
	_generation += 1
	_plan_generation += 1
	var workspace := _workspace
	if workspace != null:
		for token_value: Variant in _preview_authorities.keys():
			var token := int(token_value)
			var authority: RefCounted = _preview_authorities[token]
			workspace.cancel_preview(token, authority)
	_preview_authorities.clear()
	_preview_history_labels.clear()
	_feature_adapters.clear()
	_workspace = null


func _is_available() -> bool:
	return not _closed and _workspace != null


func _adapter_for_intent(intent: Variant) -> WorldAuthoringFeatureAdapter:
	for adapter_value: Variant in _feature_adapters.values():
		var adapter := adapter_value as WorldAuthoringFeatureAdapter
		if adapter != null and adapter.accepts_intent(intent):
			return adapter
	return null


func _history_label_for(feature_kind: StringName) -> String:
	if feature_kind == &"placement":
		return "Edit placement"
	if feature_kind == &"terrain":
		return "Edit terrain"
	return "Edit %s" % String(feature_kind).replace("_", " ")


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
