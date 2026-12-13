class_name WorldAuthoringEdits
extends RefCounted

## Typed, in-memory authoring transactions over an immutable authored-world
## snapshot. MovePlacement remains the legacy placement API; trusted feature
## adapters use PatchPlan for complete changed-cell payloads. The durable
## revision writer consumes capture_snapshot().snapshot and dirty_cells; this
## class never opens files, loads scenes, or grants authority.

signal committed(receipt: Receipt)

enum Code {
	ACCEPTED,
	NO_OP,
	INVALID_INPUT,
	NOT_BOUND,
	CLOSED,
	BUSY,
	NOT_AUTHORIZED,
	STALE,
	NOT_FOUND,
	OUT_OF_SCOPE,
	INVALID_MOVE,
	FOOTPRINT_TOO_LARGE,
	READINESS_FAILED,
	STAGE_FAILED,
	HANDOFF_FAILED,
	ROLLBACK_FAILED,
	PREVIEW_NOT_FOUND,
	PREVIEW_NOT_PREPARED,
	PREVIEW_CANCELLED,
	INVERSE_CONFLICT,
	INVALID_RECEIPT,
	STALE_SAVE,
	BINDINGS_EXPIRED,
}

const DEFAULT_MAX_FOOTPRINT_CELLS := 4096
const REQUIRED_BINDINGS: Array[StringName] = [
	&"authorize",
	&"cell_for_position",
	&"local_for_position",
	&"world_for_position",
	&"cell_in_scope",
	&"footprint_local_bounds",
	&"validate_move",
	&"cells_ready",
	&"stage_handoff",
	&"commit_handoff",
	&"rollback_handoff",
]


class Stamp extends RefCounted:
	var _world_id: StringName
	var world_id: StringName:
		get: return _world_id
	var _workspace_epoch := 0
	var workspace_epoch: int:
		get: return _workspace_epoch
	var _base_revision_id: StringName
	var base_revision_id: StringName:
		get: return _base_revision_id
	var _sequence: int
	var sequence: int:
		get: return _sequence

	func _init(
		world: StringName = &"",
		epoch: int = 0,
		base_revision: StringName = &"",
		workspace_sequence: int = 0
	) -> void:
		_world_id = world
		_workspace_epoch = epoch
		_base_revision_id = base_revision
		_sequence = workspace_sequence


class MovePlacement extends RefCounted:
	var _placement_id: StringName
	var placement_id: StringName:
		get: return _placement_id
	var _world_position: Vector3
	var world_position: Vector3:
		get: return _world_position
	var _rotation := Quaternion.IDENTITY
	var rotation: Quaternion:
		get: return _rotation
	var _changes_rotation := false
	var changes_rotation: bool:
		get: return _changes_rotation
	var _scale := 1.0
	var scale: float:
		get: return _scale
	var _changes_scale := false
	var changes_scale: bool:
		get: return _changes_scale

	func _init(
		id: StringName = &"",
		position: Vector3 = Vector3.ZERO,
		rotation_value: Variant = null,
		scale_value: Variant = null
	) -> void:
		_placement_id = id
		_world_position = position
		if rotation_value is Quaternion:
			_rotation = rotation_value
			_changes_rotation = true
		if scale_value is float or scale_value is int:
			_scale = float(scale_value)
			_changes_scale = true


## A trusted feature adapter's proposed complete chunk replacements. `changed_chunks`
## contains only cells whose payload will be written. `read_cells` contains
## additional support or neighbour cells needed for validation and readiness.
## The workspace derives immutable before-payloads and the complete touched set.
class PatchPlan extends RefCounted:
	var _feature_kind: StringName
	var feature_kind: StringName:
		get: return _feature_kind
	var _changed_chunks: Dictionary = {}
	var changed_chunks: Dictionary:
		get: return _changed_chunks
	var _read_cells: Array[Vector2i] = []
	var read_cells: Array[Vector2i]:
		get: return _read_cells.duplicate()
	var _bounds: Array[AABB] = []
	var bounds: Array[AABB]:
		get: return _bounds.duplicate()
	var _diagnostics: Dictionary = {}
	var diagnostics: Dictionary:
		get: return _diagnostics.duplicate(true)
	var _adapter_instance_id := 0
	var adapter_instance_id: int:
		get: return _adapter_instance_id

	var changed_cells: Array[Vector2i]:
		get: return _sorted_cells(_changed_chunks.keys())
	var touched_cells: Array[Vector2i]:
		get: return _sorted_union([_changed_chunks.keys(), _read_cells])

	func _init(
		kind: StringName = &"",
		replacements: Dictionary = {},
		reads: Array[Vector2i] = [],
		operation_bounds: Array[AABB] = [],
		diagnostic_data: Dictionary = {}
	) -> void:
		_feature_kind = kind
		_changed_chunks = replacements.duplicate(true)
		_read_cells = _sorted_cells(reads)
		_bounds = operation_bounds.duplicate()
		_diagnostics = diagnostic_data.duplicate(true)
		_freeze_variant(_changed_chunks)
		_freeze_variant(_diagnostics)

	## Internal constructor for payload maps already frozen by the workspace.
	## It avoids copying a second copy of large complete chunks during inverse.
	static func _from_immutable(
		kind: StringName,
		replacements: Dictionary,
		reads: Array[Vector2i],
		operation_bounds: Array[AABB],
		diagnostic_data: Dictionary,
		adapter_id: int
	) -> PatchPlan:
		var plan := PatchPlan.new()
		plan._feature_kind = kind
		plan._changed_chunks = replacements
		plan._read_cells = plan._sorted_cells(reads)
		plan._bounds = operation_bounds.duplicate()
		plan._diagnostics = diagnostic_data.duplicate(true)
		plan._freeze_variant(plan._diagnostics)
		plan._adapter_instance_id = adapter_id
		return plan

	func _bind_adapter(adapter: RefCounted) -> bool:
		if adapter == null or not is_instance_valid(adapter):
			return false
		_adapter_instance_id = adapter.get_instance_id()
		return true

	func _sorted_cells(values: Array) -> Array[Vector2i]:
		var unique: Dictionary = {}
		for value: Variant in values:
			if value is Vector2i:
				unique[value] = true
		var result: Array[Vector2i] = []
		result.assign(unique.keys())
		result.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
			return left.x < right.x if left.x != right.x else left.y < right.y
		)
		return result

	func _sorted_union(groups: Array) -> Array[Vector2i]:
		var values: Array = []
		for group: Variant in groups:
			if group is Array:
				values.append_array(group)
			elif group is Dictionary:
				values.append_array(group.keys())
		return _sorted_cells(values)

	func _freeze_variant(value: Variant) -> void:
		if value is Dictionary:
			for key: Variant in value.keys():
				_freeze_variant(value[key])
			value.make_read_only()
		elif value is Array:
			for index in value.size():
				_freeze_variant(value[index])
			value.make_read_only()


class Preview extends RefCounted:
	var _token := 0
	var token: int:
		get: return _token
	var _placement_id: StringName
	var placement_id: StringName:
		get: return _placement_id
	var _source_cell := Vector2i.ZERO
	var source_cell: Vector2i:
		get: return _source_cell
	var _destination_cell := Vector2i.ZERO
	var destination_cell: Vector2i:
		get: return _destination_cell
	var _changed_cells: Array[Vector2i] = []
	var changed_cells: Array[Vector2i]:
		get: return _changed_cells.duplicate()
	var _touched_cells: Array[Vector2i] = []
	var touched_cells: Array[Vector2i]:
		get: return _touched_cells.duplicate()
	var _before: Dictionary = {}
	var before: Dictionary:
		get: return _before
	var _after: Dictionary = {}
	var after: Dictionary:
		get: return _after
	var _before_bounds := AABB()
	var before_bounds: AABB:
		get: return _before_bounds
	var _after_bounds := AABB()
	var after_bounds: AABB:
		get: return _after_bounds
	var _prepared := false
	var prepared: bool:
		get: return _prepared
	var _diagnostics: Dictionary = {}
	var diagnostics: Dictionary:
		get: return _diagnostics.duplicate(true)
	var _feature_kind: StringName = &"placement.move"
	var feature_kind: StringName:
		get: return _feature_kind
	var _patch_plan: PatchPlan
	var patch_plan: PatchPlan:
		get: return _patch_plan
	var _before_chunks: Dictionary = {}
	var before_chunks: Dictionary:
		get: return _before_chunks
	var _after_chunks: Dictionary = {}
	var after_chunks: Dictionary:
		get: return _after_chunks

	func _init(
		preview_token: int = 0,
		id: StringName = &"",
		from_cell: Vector2i = Vector2i.ZERO,
		to_cell: Vector2i = Vector2i.ZERO,
		changed: Array[Vector2i] = [],
		touched: Array[Vector2i] = [],
		old_record: Dictionary = {},
		new_record: Dictionary = {},
		old_bounds := AABB(),
		new_bounds := AABB(),
		diagnostic_data: Dictionary = {}
	) -> void:
		_token = preview_token
		_placement_id = id
		_source_cell = from_cell
		_destination_cell = to_cell
		_changed_cells = changed.duplicate()
		_touched_cells = touched.duplicate()
		_before = old_record
		_after = new_record
		_before_bounds = old_bounds
		_after_bounds = new_bounds
		_diagnostics = diagnostic_data.duplicate(true)


class Receipt extends RefCounted:
	var _id := 0
	var id: int:
		get: return _id
	var _inverse_of_id := 0
	var inverse_of_id: int:
		get: return _inverse_of_id
	var _placement_id: StringName
	var placement_id: StringName:
		get: return _placement_id
	var _source_cell := Vector2i.ZERO
	var source_cell: Vector2i:
		get: return _source_cell
	var _destination_cell := Vector2i.ZERO
	var destination_cell: Vector2i:
		get: return _destination_cell
	var _changed_cells: Array[Vector2i] = []
	var changed_cells: Array[Vector2i]:
		get: return _changed_cells.duplicate()
	var _touched_cells: Array[Vector2i] = []
	var touched_cells: Array[Vector2i]:
		get: return _touched_cells.duplicate()
	var _before: Dictionary = {}
	var before: Dictionary:
		get: return _before
	var _after: Dictionary = {}
	var after: Dictionary:
		get: return _after
	var _before_stamp: Stamp
	var before_stamp: Stamp:
		get: return _before_stamp
	var _after_stamp: Stamp
	var after_stamp: Stamp:
		get: return _after_stamp
	var _before_record_version := 0
	var before_record_version: int:
		get: return _before_record_version
	var _after_record_version := 0
	var after_record_version: int:
		get: return _after_record_version
	var _cell_versions_after: Dictionary = {}
	var cell_versions_after: Dictionary:
		get: return _cell_versions_after.duplicate()
	var _diagnostics: Dictionary = {}
	var diagnostics: Dictionary:
		get: return _diagnostics.duplicate(true)
	var _feature_kind: StringName = &"placement.move"
	var feature_kind: StringName:
		get: return _feature_kind
	var _patch_plan: PatchPlan
	var patch_plan: PatchPlan:
		get: return _patch_plan
	var _before_chunks: Dictionary = {}
	var before_chunks: Dictionary:
		get: return _before_chunks
	var _after_chunks: Dictionary = {}
	var after_chunks: Dictionary:
		get: return _after_chunks
	var _cell_lineage_before: Dictionary = {}
	var cell_lineage_before: Dictionary:
		get: return _cell_lineage_before.duplicate()
	var _cell_lineage_after: Dictionary = {}
	var cell_lineage_after: Dictionary:
		get: return _cell_lineage_after.duplicate()
	var _record_lineage_before := 0
	var record_lineage_before: int:
		get: return _record_lineage_before
	var _record_lineage_after := 0
	var record_lineage_after: int:
		get: return _record_lineage_after
	var _record_lineage_before_by_id: Dictionary = {}
	var record_lineage_before_by_id: Dictionary:
		get: return _record_lineage_before_by_id.duplicate()
	var _record_lineage_after_by_id: Dictionary = {}
	var record_lineage_after_by_id: Dictionary:
		get: return _record_lineage_after_by_id.duplicate()
	var _inverse_consumed := false

	func _init(
		receipt_id: int = 0,
		undoes_id: int = 0,
		placement: StringName = &"",
		from_cell: Vector2i = Vector2i.ZERO,
		to_cell: Vector2i = Vector2i.ZERO,
		changed: Array[Vector2i] = [],
		touched: Array[Vector2i] = [],
		old_record: Dictionary = {},
		new_record: Dictionary = {},
		old_stamp: Stamp = null,
		new_stamp: Stamp = null,
		old_version := 0,
		new_version := 0,
		cell_versions: Dictionary = {},
		diagnostic_data: Dictionary = {}
	) -> void:
		_id = receipt_id
		_inverse_of_id = undoes_id
		_placement_id = placement
		_source_cell = from_cell
		_destination_cell = to_cell
		_changed_cells = changed.duplicate()
		_touched_cells = touched.duplicate()
		_before = old_record
		_after = new_record
		_before_stamp = old_stamp
		_after_stamp = new_stamp
		_before_record_version = old_version
		_after_record_version = new_version
		_cell_versions_after = cell_versions.duplicate()
		_diagnostics = diagnostic_data.duplicate(true)


class SnapshotReceipt extends RefCounted:
	var _owner_id := 0
	var _workspace_epoch := 0
	var _sequence := 0
	var sequence: int:
		get: return _sequence
	var _stamp: Stamp
	var stamp: Stamp:
		get: return _stamp
	var _snapshot: Dictionary = {}
	var snapshot: Dictionary:
		get: return _snapshot
	var _dirty_cells: Array[Vector2i] = []
	var dirty_cells: Array[Vector2i]:
		get: return _dirty_cells.duplicate()
	var _cell_versions: Dictionary = {}
	var cell_versions: Dictionary:
		get: return _cell_versions.duplicate()
	var _base_revision_id: StringName
	var base_revision_id: StringName:
		get: return _base_revision_id

	func _init(
		owner_id: int = 0,
		workspace_epoch: int = 0,
		workspace_sequence: int = 0,
		captured_stamp: Stamp = null,
		captured_snapshot: Dictionary = {},
		captured_dirty_cells: Array[Vector2i] = [],
		captured_versions: Dictionary = {},
		base_revision: StringName = &""
	) -> void:
		_owner_id = owner_id
		_workspace_epoch = workspace_epoch
		_sequence = workspace_sequence
		_stamp = captured_stamp
		_snapshot = captured_snapshot
		_dirty_cells = captured_dirty_cells.duplicate()
		_cell_versions = captured_versions.duplicate()
		_base_revision_id = base_revision


class Result extends RefCounted:
	var _code := 0
	var code: int:
		get: return _code
	var _reason: StringName = &""
	var reason: StringName:
		get: return _reason
	var detail: StringName:
		get: return _reason
	var _succeeded := false
	var succeeded: bool:
		get: return _succeeded
	var ok: bool:
		get: return _succeeded
	var _stamp: Stamp
	var stamp: Stamp:
		get: return _stamp
	var _preview: Preview
	var preview: Preview:
		get: return _preview
	var _receipt: Receipt
	var receipt: Receipt:
		get: return _receipt
	var _snapshot_receipt: SnapshotReceipt
	var snapshot_receipt: SnapshotReceipt:
		get: return _snapshot_receipt
	var _diagnostics: Dictionary = {}
	var diagnostics: Dictionary:
		get: return _diagnostics.duplicate(true)

	func _init(
		result_code: int = 0,
		result_reason: StringName = &"",
		is_successful := false,
		workspace_stamp: Stamp = null,
		result_preview: Preview = null,
		result_receipt: Receipt = null,
		captured_snapshot: SnapshotReceipt = null,
		diagnostic_data: Dictionary = {}
	) -> void:
		_code = result_code
		_reason = result_reason
		_succeeded = is_successful
		_stamp = workspace_stamp
		_preview = result_preview
		_receipt = result_receipt
		_snapshot_receipt = captured_snapshot
		_diagnostics = diagnostic_data.duplicate(true)


var _snapshot: Dictionary = {}
var _saved_snapshot: Dictionary = {}
var _bindings: Dictionary = {}
var _world_id: StringName = &""
var _base_revision_id: StringName = &""
var _sequence := 0
var _cell_versions: Dictionary = {}
var _cell_lineages: Dictionary = {}
var _record_versions: Dictionary = {}
var _record_lineages: Dictionary = {}
var _record_cells: Dictionary = {}
var _dirty_cells: Dictionary = {}
var _previews: Dictionary = {}
var _receipts: Dictionary = {}
var _workspace_epoch := 0
var _max_footprint_cells := DEFAULT_MAX_FOOTPRINT_CELLS
var _bound := false
var _closed := false
var _busy := false
var _close_requested := false
var _lineage_serial := 1

static var _next_workspace_epoch := 1
static var _next_preview_token := 1
static var _next_receipt_id := 1


func _init(initial_snapshot: Dictionary = {}, bindings: Dictionary = {}) -> void:
	if not initial_snapshot.is_empty():
		bind(initial_snapshot, bindings)


## Bind one validated SHWorldFormat.data snapshot and trusted Chibi callbacks.
## The callbacks isolate this transaction core from grid, catalog, policy and scenes.
## Bindings are authorize(authority, operation, id) -> bool; grid
## cell_for_position(world) -> Vector2i, local_for_position(world) -> Vector3,
## world_for_position(cell, local) -> Vector3; cell_in_scope(cell, manifest) -> bool;
## footprint_local_bounds(record) -> AABB; validate_move(before, after,
## source, destination, touched_cells, snapshot) -> StringName (empty allows);
## async cells_ready(cells) -> bool; stage_handoff(before, after, changed_cells,
## touched_cells) -> lease (false fails); async commit_handoff(lease) -> bool;
## rollback_handoff(lease) -> bool. The authority object is only passed to policy
## checks and is never copied into a placement or snapshot record.
func bind(initial_snapshot: Dictionary, bindings: Dictionary) -> Result:
	if _closed:
		return _result(Code.CLOSED, &"closed")
	if _bound or _busy:
		return _result(Code.BUSY, &"already_bound")
	for binding_name: StringName in REQUIRED_BINDINGS:
		if not bindings.get(binding_name, Callable()).is_valid():
			return _result(Code.INVALID_INPUT, &"missing_binding", {
				"binding": String(binding_name),
			})
	if not initial_snapshot.get("manifest", null) is Dictionary \
			or not initial_snapshot.get("chunks", null) is Dictionary:
		return _result(Code.INVALID_INPUT, &"invalid_snapshot_shape")

	_busy = true
	_bindings = bindings.duplicate()
	_max_footprint_cells = maxi(1, int(_bindings.get("max_footprint_cells", DEFAULT_MAX_FOOTPRINT_CELLS)))
	_snapshot = initial_snapshot.duplicate(true)
	var manifest: Dictionary = _snapshot.manifest
	var chunks: Dictionary = _snapshot.chunks
	if not manifest.get("level_id", "") is String or not manifest.get("revision_id", "") is String:
		_busy = false
		return _result(Code.INVALID_INPUT, &"missing_world_identity")
	_world_id = StringName(manifest.get("level_id", ""))
	_base_revision_id = StringName(manifest.get("revision_id", ""))
	_cell_versions.clear()
	_cell_lineages.clear()
	_record_versions.clear()
	_record_lineages.clear()
	_record_cells.clear()
	_dirty_cells.clear()
	for cell_value: Variant in chunks.keys():
		if not cell_value is Vector2i:
			_busy = false
			return _result(Code.INVALID_INPUT, &"invalid_chunk_key")
		var cell: Vector2i = cell_value
		var chunk: Variant = chunks[cell]
		if not chunk is Dictionary or not chunk.get("placements", null) is Array:
			_busy = false
			return _result(Code.INVALID_INPUT, &"invalid_chunk_record", {"cell": cell})
		_cell_versions[cell] = 0
		_cell_lineages[cell] = 0
		var placements: Array = chunk.placements
		for placement_value: Variant in placements:
			if not placement_value is Dictionary:
				_busy = false
				return _result(Code.INVALID_INPUT, &"invalid_placement_record", {"cell": cell})
			var placement: Dictionary = placement_value
			var id_text: Variant = placement.get("placement_id", null)
			if not id_text is String or String(id_text).is_empty():
				_busy = false
				return _result(Code.INVALID_INPUT, &"invalid_placement_id", {"cell": cell})
			var placement_id := StringName(id_text)
			if _record_cells.has(placement_id):
				_busy = false
				return _result(Code.INVALID_INPUT, &"duplicate_placement_id", {"placement_id": placement_id})
			_record_cells[placement_id] = cell
			_record_versions[placement_id] = 0
			_record_lineages[placement_id] = 0
			if not _record_shape_is_valid(placement):
				_busy = false
				return _result(Code.INVALID_INPUT, &"invalid_placement_transform", {"placement_id": placement_id})

	_freeze_variant(_snapshot)
	_saved_snapshot = _snapshot
	_bound = true
	_workspace_epoch = _next_workspace_epoch
	_next_workspace_epoch += 1
	_busy = false
	return _result(Code.ACCEPTED, &"bound", {}, true)


## Current optimistic workspace stamp. Maps are defensive copies.
func workspace_stamp() -> Stamp:
	return Stamp.new(_world_id, _workspace_epoch, _base_revision_id, _sequence)


## Create a disposable preview token. This does not load scenes or mutate records.
func preview(intent: MovePlacement, expected: Stamp, authority: RefCounted) -> Result:
	if not _can_mutate():
		return _state_failure()
	if not _bound:
		return _result(Code.NOT_BOUND, &"not_bound")
	if not _bindings_are_valid():
		return _result(Code.BINDINGS_EXPIRED, &"bindings_expired")
	_busy = true
	if not _authorized(authority, &"move_preview", intent.placement_id if intent != null else &""):
		return _finish_callback_result(Code.NOT_AUTHORIZED, &"not_authorized")
	if intent == null or not _intent_is_valid(intent) or not _stamp_has_identity(expected):
		return _finish_callback_result(Code.INVALID_INPUT, &"invalid_move_intent")
	var id := intent.placement_id
	if not _record_cells.has(id):
		return _finish_callback_result(Code.NOT_FOUND, &"placement_not_found", {"placement_id": id})
	var source_cell: Vector2i = _record_cells[id]
	var before: Dictionary = _find_placement(id)
	if before.is_empty():
		return _finish_callback_result(Code.INVALID_INPUT, &"placement_index_mismatch", {"placement_id": id})
	var cell_callback: Callable = _bindings.get("cell_for_position", Callable())
	var local_callback: Callable = _bindings.get("local_for_position", Callable())
	if not cell_callback.is_valid() or not local_callback.is_valid():
		return _finish_callback_result(Code.BINDINGS_EXPIRED, &"grid_binding_expired")
	var destination_cell_result: Variant = cell_callback.call(intent.world_position)
	var local_position_result: Variant = local_callback.call(intent.world_position)
	if not destination_cell_result is Vector2i or not local_position_result is Vector3 \
			or not (local_position_result as Vector3).is_finite():
		return _finish_callback_result(Code.INVALID_INPUT, &"invalid_grid_result")
	var destination_cell: Vector2i = destination_cell_result
	var after: Dictionary = _moved_record(before, intent, local_position_result)
	if after.is_empty():
		return _finish_callback_result(Code.INVALID_INPUT, &"invalid_moved_record")
	var old_footprint: Dictionary = _record_footprint(before, source_cell)
	if not old_footprint.get("ok", false):
		return _finish_callback_result(old_footprint.get("code", Code.INVALID_INPUT),
			old_footprint.get("reason", &"invalid_old_footprint"), old_footprint.get("diagnostics", {}))
	var new_footprint: Dictionary = _record_footprint(after, destination_cell)
	if not new_footprint.get("ok", false):
		return _finish_callback_result(new_footprint.get("code", Code.INVALID_INPUT),
			new_footprint.get("reason", &"invalid_new_footprint"), new_footprint.get("diagnostics", {}))
	var touched: Array[Vector2i] = _sorted_union([
		source_cell,
		destination_cell,
		old_footprint.cells,
		new_footprint.cells,
	])
	var changed: Array[Vector2i] = _sorted_union([source_cell, destination_cell])
	var scope_result := _cells_are_in_scope(touched)
	if not scope_result.ok:
		if scope_result.get("expired", false):
			return _finish_callback_result(Code.BINDINGS_EXPIRED, &"scope_binding_expired")
		return _finish_callback_result(Code.OUT_OF_SCOPE, &"outside_world_scope", {
			"cell": scope_result.cell,
			"touched_cells": touched,
			"before_bounds": old_footprint.bounds,
			"after_bounds": new_footprint.bounds,
		})
	if not _stamp_matches(expected, touched, id):
		return _finish_callback_result(Code.STALE, &"stale_workspace", {
			"touched_cells": touched,
			"expected_stamp": expected,
			"current_stamp": workspace_stamp(),
		})
	if _same_placement(before, after):
		return _finish_callback_result(Code.NO_OP, &"no_change", {
			"placement_id": id,
			"changed_cells": [],
		}, true)
	var validation_reason: StringName = _validate_move(before, after, source_cell, destination_cell, touched)
	if validation_reason != &"":
		return _finish_callback_result(Code.INVALID_MOVE, validation_reason, {
			"placement_id": id,
			"before_bounds": old_footprint.bounds,
			"after_bounds": new_footprint.bounds,
			"touched_cells": touched,
		})
	var token := _next_preview_token
	_next_preview_token += 1
	var safe_before := _readonly_record(before)
	var safe_after := _readonly_record(after)
	var details := {
		"old_local_bounds": old_footprint.local_bounds,
		"new_local_bounds": new_footprint.local_bounds,
		"old_world_bounds": old_footprint.bounds,
		"new_world_bounds": new_footprint.bounds,
		"source_cell": source_cell,
		"destination_cell": destination_cell,
		"max_footprint_cells": _max_footprint_cells,
	}
	var item := Preview.new(token, id, source_cell, destination_cell, changed, touched,
		safe_before, safe_after, old_footprint.bounds, new_footprint.bounds, details)
	item._prepared = false
	var preview_state := {
		"preview": item,
		"authority_id": authority.get_instance_id(),
		"workspace_epoch": _workspace_epoch,
		"base_revision_id": _base_revision_id,
		"workspace_sequence": _sequence,
		"record_version": int(_record_versions.get(id, -1)),
		"cell_versions": _versions_for(touched),
		"cell_lineages": _lineages_for(touched),
		"lease": null,
		"has_lease": false,
	}
	_previews[token] = preview_state
	return _finish_callback_result(Code.ACCEPTED, &"preview_created", {"token": token}, true, item)


## Create a disposable preview from a trusted game feature adapter's plan.
## Plans contain full replacement payloads only for changed cells; read cells
## are retained for validation and readiness but are never marked dirty.
func preview_patch(plan: PatchPlan, expected: Stamp, authority: RefCounted) -> Result:
	if not _can_mutate():
		return _state_failure()
	if not _bound:
		return _result(Code.NOT_BOUND, &"not_bound")
	if not _bindings_are_valid():
		return _result(Code.BINDINGS_EXPIRED, &"bindings_expired")
	if not _bindings.get("validate_patch", Callable()).is_valid() \
			or not _bindings.get("stage_patch", Callable()).is_valid():
		return _result(Code.BINDINGS_EXPIRED, &"patch_bindings_unavailable")
	_busy = true
	if plan == null or plan.feature_kind.is_empty() or plan.adapter_instance_id == 0 \
			or plan.changed_chunks.is_empty() or not _stamp_has_identity(expected):
		return _finish_callback_result(Code.INVALID_INPUT, &"invalid_patch_plan")
	if not _authorized(authority, &"feature_preview", plan.feature_kind):
		return _finish_callback_result(Code.NOT_AUTHORIZED, &"not_authorized")
	var changed := plan.changed_cells
	var touched := plan.touched_cells
	if changed.is_empty() or touched.is_empty():
		return _finish_callback_result(Code.INVALID_INPUT, &"invalid_patch_cells")
	for cell: Vector2i in changed:
		if not touched.has(cell):
			return _finish_callback_result(Code.INVALID_INPUT, &"invalid_patch_cells")
	for cell: Vector2i in changed:
		var chunk: Variant = plan.changed_chunks.get(cell)
		if not _replacement_chunk_is_well_formed(cell, chunk):
			return _finish_callback_result(Code.INVALID_INPUT, &"invalid_patch_chunk", {"cell": cell})
	var scope_result := _cells_are_in_scope(touched)
	if not scope_result.ok:
		if scope_result.get("expired", false):
			return _finish_callback_result(Code.BINDINGS_EXPIRED, &"scope_binding_expired")
		return _finish_callback_result(Code.OUT_OF_SCOPE, &"patch_outside_world_scope", {
			"cell": scope_result.cell,
			"touched_cells": touched,
		})
	if not _stamp_matches(expected, touched, plan.feature_kind):
		return _finish_callback_result(Code.STALE, &"stale_workspace", {
			"touched_cells": touched,
			"expected_stamp": expected,
			"current_stamp": workspace_stamp(),
		})
	var before_chunks := _chunks_for_cells(_snapshot, changed)
	var after_chunks := plan.changed_chunks
	var after_snapshot := _snapshot_with_replacements(_snapshot, after_chunks)
	if after_snapshot.is_empty():
		return _finish_callback_result(Code.INVALID_INPUT, &"invalid_patch_snapshot")
	if _chunk_maps_equal(before_chunks, after_chunks):
		return _finish_callback_result(Code.NO_OP, &"no_change", {
			"feature_kind": plan.feature_kind,
			"changed_cells": [],
		}, true)
	var validation_reason := _validate_patch(plan.feature_kind, _snapshot, after_snapshot, plan)
	if validation_reason != &"":
		return _finish_callback_result(Code.INVALID_MOVE, validation_reason, {
			"feature_kind": plan.feature_kind,
			"changed_cells": changed,
			"touched_cells": touched,
		})
	var token := _next_preview_token
	_next_preview_token += 1
	var item := Preview.new(token, &"", Vector2i.ZERO, Vector2i.ZERO,
		changed, touched, {}, {}, _combined_bounds(plan.bounds), _combined_bounds(plan.bounds),
		plan.diagnostics)
	item._feature_kind = plan.feature_kind
	item._patch_plan = plan
	item._before_chunks = before_chunks
	item._after_chunks = after_chunks
	var preview_state := {
		"preview": item,
		"authority_id": authority.get_instance_id(),
		"workspace_epoch": _workspace_epoch,
		"base_revision_id": _base_revision_id,
		"workspace_sequence": _sequence,
		"cell_versions": _versions_for(touched),
		"cell_lineages": _lineages_for(touched),
		"lease": null,
		"has_lease": false,
	}
	_previews[token] = preview_state
	return _finish_callback_result(Code.ACCEPTED, &"preview_created", {
		"token": token,
		"feature_kind": plan.feature_kind,
	}, true, item)


## Await all affected views, then stage (but do not publish) their scene handoff.
func prepare_preview(token: int, authority: RefCounted) -> Result:
	if not _can_mutate():
		return _state_failure()
	if not _bound:
		return _result(Code.NOT_BOUND, &"not_bound")
	if not _bindings_are_valid():
		return _result(Code.BINDINGS_EXPIRED, &"bindings_expired")
	_busy = true
	var state: Dictionary = _previews.get(token, {})
	if state.is_empty():
		return _finish_callback_result(Code.PREVIEW_NOT_FOUND, &"preview_not_found")
	var item: Preview = state.preview
	var is_patch := item.patch_plan != null
	var authorize_operation := &"feature_prepare" if is_patch else &"move_prepare"
	var authorization_id := item.feature_kind if is_patch else item.placement_id
	if not _same_preview_authority(state, authority):
		return _finish_callback_result(Code.NOT_AUTHORIZED, &"preview_authority_mismatch")
	if not _authorized(authority, authorize_operation, authorization_id):
		var revoked_rollback_ok := _discard_preview(token)
		return _finish_callback_result(Code.NOT_AUTHORIZED if revoked_rollback_ok else Code.ROLLBACK_FAILED,
			&"not_authorized", {}, false, item)
	if not _preview_versions_match(state):
		var stale_rollback_ok := _discard_preview(token)
		return _finish_callback_result(Code.STALE if stale_rollback_ok else Code.ROLLBACK_FAILED, &"stale_preview", {
			"token": token,
			"touched_cells": item.touched_cells,
		})
	if item.prepared:
		return _finish_callback_result(Code.ACCEPTED, &"already_prepared", {}, true, item)
	var validation_reason := _validate_preview_item(item)
	if validation_reason != &"":
		_previews.erase(token)
		return _finish_callback_result(Code.INVALID_MOVE, validation_reason, {}, false, item)
	var is_ready: bool = await _bindings.cells_ready.call(item.touched_cells)
	if _close_requested or _closed:
		_previews.erase(token)
		_finalize_close_if_requested()
		return _finish_callback_result(Code.CLOSED, &"closed_during_prepare")
	if not _bindings_are_valid():
		_previews.erase(token)
		return _finish_callback_result(Code.BINDINGS_EXPIRED, &"bindings_expired_during_prepare")
	if _cancelled(token):
		_previews.erase(token)
		return _finish_callback_result(Code.PREVIEW_CANCELLED, &"cancelled_during_prepare")
	if not is_ready:
		return _finish_callback_result(Code.READINESS_FAILED, &"cells_not_ready", {
			"token": token,
			"touched_cells": item.touched_cells,
			"before_bounds": item.before_bounds,
			"after_bounds": item.after_bounds,
		}, false, item)
	if not _same_preview_authority(state, authority) \
			or not _authorized(authority, authorize_operation, authorization_id):
		_previews.erase(token)
		return _finish_callback_result(Code.NOT_AUTHORIZED, &"authority_expired_during_prepare")
	if not _preview_versions_match(state):
		_previews.erase(token)
		return _finish_callback_result(Code.STALE, &"stale_after_readiness", {"token": token})
	var lease: Variant
	if is_patch:
		var after_snapshot := _snapshot_with_replacements(_snapshot, item.after_chunks)
		lease = _bindings.stage_patch.call(_snapshot, after_snapshot, item.patch_plan)
	else:
		lease = _bindings.stage_handoff.call(item.before, item.after,
			item.changed_cells, item.touched_cells)
	if lease is bool and not lease:
		return _finish_callback_result(Code.STAGE_FAILED, &"scene_handoff_stage_failed", {
			"token": token,
			"before_bounds": item.before_bounds,
			"after_bounds": item.after_bounds,
		}, false, item)
	if _close_requested or _closed or _cancelled(token):
		var rollback_ok := _rollback_lease(lease)
		_previews.erase(token)
		_finalize_close_if_requested()
		return _finish_callback_result(Code.PREVIEW_CANCELLED if not _close_requested else Code.CLOSED,
			&"cancelled_after_stage", {"rollback_ok": rollback_ok})
	if not _preview_versions_match(state):
		var rollback_ok := _rollback_lease(lease)
		_previews.erase(token)
		return _finish_callback_result(Code.STALE if rollback_ok else Code.ROLLBACK_FAILED,
			&"stale_after_stage", {"rollback_ok": rollback_ok})
	state.lease = lease
	state.has_lease = true
	item._prepared = true
	_previews[token] = state
	return _finish_callback_result(Code.ACCEPTED, &"preview_prepared", {}, true, item)


## Publish a prepared handoff and atomically replace only the source/destination chunks.
func apply(token: int, expected: Stamp, authority: RefCounted) -> Result:
	if not _can_mutate():
		return _state_failure()
	if not _bound:
		return _result(Code.NOT_BOUND, &"not_bound")
	if not _bindings_are_valid():
		return _result(Code.BINDINGS_EXPIRED, &"bindings_expired")
	_busy = true
	var state: Dictionary = _previews.get(token, {})
	if state.is_empty():
		return _finish_callback_result(Code.PREVIEW_NOT_FOUND, &"preview_not_found")
	var item: Preview = state.preview
	var is_patch := item.patch_plan != null
	var authorize_operation := &"feature_apply" if is_patch else &"move_apply"
	var authorization_id := item.feature_kind if is_patch else item.placement_id
	if not _same_preview_authority(state, authority):
		return _finish_callback_result(Code.NOT_AUTHORIZED, &"preview_authority_mismatch")
	if not _authorized(authority, authorize_operation, authorization_id):
		var revoked_rollback_ok := _discard_preview(token)
		return _finish_callback_result(Code.NOT_AUTHORIZED if revoked_rollback_ok else Code.ROLLBACK_FAILED,
			&"not_authorized", {}, false, item)
	if not item.prepared or not bool(state.get("has_lease", false)):
		return _finish_callback_result(Code.PREVIEW_NOT_PREPARED, &"preview_not_prepared", {}, false, item)
	if not _stamp_matches(expected, item.touched_cells, item.placement_id) \
			or not _preview_versions_match(state):
		var rollback_ok := _discard_preview(token)
		return _finish_callback_result(Code.STALE if rollback_ok else Code.ROLLBACK_FAILED,
			&"stale_before_apply", {"token": token, "rollback_ok": rollback_ok})
	var lease: Variant = state.lease
	var handed_off: bool = await _bindings.commit_handoff.call(lease)
	if _close_requested or _closed:
		var close_rollback_ok := _discard_preview(token)
		_finalize_close_if_requested()
		return _finish_callback_result(Code.CLOSED if close_rollback_ok else Code.ROLLBACK_FAILED,
			&"closed_during_apply")
	if not _bindings_are_valid():
		var expired_rollback_ok := _discard_preview(token)
		return _finish_callback_result(Code.BINDINGS_EXPIRED if expired_rollback_ok else Code.ROLLBACK_FAILED,
			&"bindings_expired_during_apply")
	if _cancelled(token):
		var cancel_rollback_ok := _discard_preview(token)
		return _finish_callback_result(Code.PREVIEW_CANCELLED if cancel_rollback_ok else Code.ROLLBACK_FAILED,
			&"cancelled_during_apply")
	if not _same_preview_authority(state, authority) \
			or not _authorized(authority, authorize_operation, authorization_id):
		var auth_rollback_ok := _discard_preview(token)
		return _finish_callback_result(Code.NOT_AUTHORIZED if auth_rollback_ok else Code.ROLLBACK_FAILED,
			&"authority_expired_during_apply")
	if not handed_off:
		var handoff_rollback_ok := _discard_preview(token)
		return _finish_callback_result(Code.HANDOFF_FAILED if handoff_rollback_ok else Code.ROLLBACK_FAILED,
			&"scene_handoff_commit_failed")
	if not _preview_versions_match(state):
		var stale_rollback_ok := _discard_preview(token)
		return _finish_callback_result(Code.STALE if stale_rollback_ok else Code.ROLLBACK_FAILED,
			&"stale_after_handoff")
	var receipt: Receipt
	if is_patch:
		receipt = _apply_patch_change(item.patch_plan, item.before_chunks,
			item.after_chunks, item.changed_cells, item.touched_cells, 0,
			item.diagnostics, {}, {})
	else:
		receipt = _apply_record_change(item.placement_id, item.before, item.after,
			item.source_cell, item.destination_cell, item.changed_cells,
			item.touched_cells, 0, item.diagnostics)
	_previews.erase(token)
	_receipts[receipt.id] = receipt
	var result := _result(Code.ACCEPTED, &"committed", {"token": token}, true, null, receipt)
	_busy = false
	# Persistence listeners may synchronously capture and acknowledge this exact
	# committed snapshot. The core is fully finalized before publication.
	committed.emit(receipt)
	_finalize_close_if_requested()
	return result


## Cancel a preview and release any staged view lease. Safe to call more than once.
func cancel_preview(token: int, authority: RefCounted) -> void:
	if _closed:
		return
	var state: Dictionary = _previews.get(token, {})
	if state.is_empty() or not _same_preview_authority(state, authority):
		return
	if _busy:
		state.cancel_requested = true
		_previews[token] = state
		return
	_busy = true
	var rollback_ok := _discard_preview(token)
	_busy = false
	if not rollback_ok:
		push_error("WorldAuthoringEdits could not roll back cancelled preview %d" % token)
	_finalize_close_if_requested()


## Reverse a host receipt only while its placement and every touched cell still
## have the versions written by that receipt. Unrelated later edits remain in place.
func apply_inverse(receipt_id: int, expected: Stamp, authority: RefCounted) -> Result:
	if not _can_mutate():
		return _state_failure()
	if not _bound:
		return _result(Code.NOT_BOUND, &"not_bound")
	if not _bindings_are_valid():
		return _result(Code.BINDINGS_EXPIRED, &"bindings_expired")
	var existing_receipt := _receipts.get(receipt_id) as Receipt
	if existing_receipt != null and existing_receipt.patch_plan != null:
		return await _apply_patch_inverse(receipt_id, expected, authority)
	_busy = true
	var receipt: Receipt = _receipts.get(receipt_id)
	if receipt == null:
		return _finish_callback_result(Code.INVALID_RECEIPT, &"unknown_receipt")
	if receipt._inverse_consumed:
		return _finish_callback_result(Code.INVERSE_CONFLICT, &"receipt_already_inverted", {
			"receipt_id": receipt_id,
		})
	if not _authorized(authority, &"move_inverse", receipt.placement_id):
		return _finish_callback_result(Code.NOT_AUTHORIZED, &"not_authorized")
	if not _stamp_matches(expected, receipt.touched_cells, receipt.placement_id):
		return _finish_callback_result(Code.STALE, &"stale_inverse_request", {
			"receipt_id": receipt_id,
			"touched_cells": receipt.touched_cells,
		})
	if int(_record_lineages.get(receipt.placement_id, -1)) != receipt.record_lineage_after:
		return _finish_callback_result(Code.INVERSE_CONFLICT, &"placement_changed_since_receipt", {
			"receipt_id": receipt_id,
			"placement_id": receipt.placement_id,
		})
	var current_record: Dictionary = _find_placement(receipt.placement_id)
	if not _same_placement(current_record, receipt.after):
		return _finish_callback_result(Code.INVERSE_CONFLICT, &"placement_payload_changed_since_receipt", {
			"receipt_id": receipt_id,
			"placement_id": receipt.placement_id,
		})
	if _record_cells.get(receipt.placement_id, Vector2i.ZERO) != receipt.destination_cell:
		return _finish_callback_result(Code.INVERSE_CONFLICT, &"placement_moved_after_receipt", {
			"receipt_id": receipt_id,
			"placement_id": receipt.placement_id,
		})
	var before_cell: Vector2i = receipt.source_cell
	var after_cell: Vector2i = receipt.destination_cell
	var restored_record: Dictionary = receipt.before
	var footprint_old: Dictionary = _record_footprint(receipt.after, after_cell)
	var footprint_new: Dictionary = _record_footprint(restored_record, before_cell)
	if not footprint_old.get("ok", false) or not footprint_new.get("ok", false):
		return _finish_callback_result(Code.INVALID_INPUT, &"invalid_inverse_footprint", {
			"old": footprint_old.get("diagnostics", {}),
			"new": footprint_new.get("diagnostics", {}),
		})
	var touched := _sorted_union([receipt.touched_cells, footprint_old.cells, footprint_new.cells])
	var changed := _sorted_union([after_cell, before_cell])
	var scope_result := _cells_are_in_scope(touched)
	if not scope_result.ok:
		if scope_result.get("expired", false):
			return _finish_callback_result(Code.BINDINGS_EXPIRED, &"scope_binding_expired")
		return _finish_callback_result(Code.OUT_OF_SCOPE, &"inverse_outside_world_scope", {
			"cell": scope_result.cell,
		})
	var reason := _validate_move(receipt.after, restored_record, after_cell, before_cell, touched)
	if reason != &"":
		return _finish_callback_result(Code.INVALID_MOVE, reason)
	var is_ready: bool = await _bindings.cells_ready.call(touched)
	if _close_requested or _closed:
		_finalize_close_if_requested()
		return _finish_callback_result(Code.CLOSED, &"closed_during_inverse_prepare")
	if not _bindings_are_valid():
		return _finish_callback_result(Code.BINDINGS_EXPIRED, &"bindings_expired_during_inverse_prepare")
	if not is_ready:
		return _finish_callback_result(Code.READINESS_FAILED, &"inverse_cells_not_ready", {"touched_cells": touched})
	if not _authorized(authority, &"move_inverse", receipt.placement_id):
		return _finish_callback_result(Code.NOT_AUTHORIZED, &"authority_expired_during_inverse")
	if not _stamp_matches(expected, touched, receipt.placement_id) \
			or int(_record_lineages.get(receipt.placement_id, -1)) != receipt.record_lineage_after:
		return _finish_callback_result(Code.INVERSE_CONFLICT, &"inverse_became_stale")
	var lease: Variant = _bindings.stage_handoff.call(receipt.after, restored_record, changed, touched)
	if lease is bool and not lease:
		return _finish_callback_result(Code.STAGE_FAILED, &"inverse_handoff_stage_failed")
	var handed_off: bool = await _bindings.commit_handoff.call(lease)
	if _close_requested or _closed:
		var close_rollback_ok := _rollback_lease(lease)
		_finalize_close_if_requested()
		return _finish_callback_result(Code.CLOSED if close_rollback_ok else Code.ROLLBACK_FAILED,
			&"closed_during_inverse_commit")
	if not _bindings_are_valid():
		var expired_rollback_ok := _rollback_lease(lease)
		return _finish_callback_result(Code.BINDINGS_EXPIRED if expired_rollback_ok else Code.ROLLBACK_FAILED,
			&"bindings_expired_during_inverse_commit")
	if not handed_off:
		var handoff_rollback_ok := _rollback_lease(lease)
		return _finish_callback_result(Code.HANDOFF_FAILED if handoff_rollback_ok else Code.ROLLBACK_FAILED,
			&"inverse_handoff_commit_failed")
	if not _authorized(authority, &"move_inverse", receipt.placement_id):
		var auth_rollback_ok := _rollback_lease(lease)
		return _finish_callback_result(Code.NOT_AUTHORIZED if auth_rollback_ok else Code.ROLLBACK_FAILED,
			&"authority_expired_during_inverse_commit")
	if not _stamp_matches(expected, touched, receipt.placement_id) \
			or int(_record_lineages.get(receipt.placement_id, -1)) != receipt.record_lineage_after:
		var stale_rollback_ok := _rollback_lease(lease)
		return _finish_callback_result(Code.INVERSE_CONFLICT if stale_rollback_ok else Code.ROLLBACK_FAILED,
			&"inverse_stale_after_handoff")
	var inverse := _apply_record_change(receipt.placement_id, receipt.after, restored_record,
		after_cell, before_cell, changed, touched, receipt.id, {
			"inverse_of": receipt.id,
			"original": receipt.diagnostics,
			"old_world_bounds": footprint_old.bounds,
			"new_world_bounds": footprint_new.bounds,
		}, _restorable_lineages(receipt), receipt.record_lineage_before)
	receipt._inverse_consumed = true
	_receipts[inverse.id] = inverse
	var result := _result(Code.ACCEPTED, &"inverse_committed", {"receipt_id": receipt_id}, true, null, inverse)
	_busy = false
	committed.emit(inverse)
	_finalize_close_if_requested()
	return result


func _apply_patch_inverse(
	receipt_id: int,
	expected: Stamp,
	authority: RefCounted
) -> Result:
	if not _can_mutate():
		return _state_failure()
	if not _bound or not _bindings_are_valid():
		return _result(Code.BINDINGS_EXPIRED, &"bindings_expired")
	var receipt := _receipts.get(receipt_id) as Receipt
	if receipt == null or receipt.patch_plan == null:
		return _result(Code.INVALID_RECEIPT, &"unknown_patch_receipt")
	if receipt._inverse_consumed:
		return _result(Code.INVERSE_CONFLICT, &"receipt_already_inverted", {
			"receipt_id": receipt_id,
		})
	if not _bindings.get("validate_patch", Callable()).is_valid() \
			or not _bindings.get("stage_patch", Callable()).is_valid():
		return _result(Code.BINDINGS_EXPIRED, &"patch_bindings_unavailable")
	_busy = true
	if not _authorized(authority, &"feature_inverse", receipt.feature_kind):
		return _finish_callback_result(Code.NOT_AUTHORIZED, &"not_authorized")
	if not _stamp_matches(expected, receipt.touched_cells, receipt.feature_kind):
		return _finish_callback_result(Code.STALE, &"stale_inverse_request", {
			"receipt_id": receipt_id,
			"touched_cells": receipt.touched_cells,
		})
	if not _lineages_match(receipt.changed_cells, receipt._cell_lineage_after) \
			or not _record_lineages_match(receipt.record_lineage_after_by_id) \
			or not _patch_payloads_match_current(receipt):
		return _finish_callback_result(Code.INVERSE_CONFLICT, &"patch_data_changed_since_receipt", {
			"receipt_id": receipt_id,
		})

	var inverse_plan := PatchPlan._from_immutable(receipt.feature_kind,
		receipt.before_chunks, _cells_not_in(receipt.touched_cells, receipt.changed_cells),
		receipt.patch_plan.bounds,
		{"inverse_of": receipt.id, "original": receipt.diagnostics},
		receipt.patch_plan.adapter_instance_id)
	var changed := receipt.changed_cells
	var touched := receipt.touched_cells
	var before_chunks := _chunks_for_cells(_snapshot, changed)
	var after_snapshot := _snapshot_with_replacements(_snapshot, inverse_plan.changed_chunks)
	var validation_reason := _validate_patch(receipt.feature_kind, _snapshot, after_snapshot, inverse_plan)
	if validation_reason != &"":
		return _finish_callback_result(Code.INVALID_MOVE, validation_reason, {
			"receipt_id": receipt_id,
			"feature_kind": receipt.feature_kind,
		})
	var is_ready: bool = await _bindings.cells_ready.call(touched)
	if _close_requested or _closed:
		_finalize_close_if_requested()
		return _finish_callback_result(Code.CLOSED, &"closed_during_inverse_prepare")
	if not _bindings_are_valid():
		return _finish_callback_result(Code.BINDINGS_EXPIRED, &"bindings_expired_during_inverse_prepare")
	if not is_ready:
		return _finish_callback_result(Code.READINESS_FAILED, &"inverse_cells_not_ready", {
			"touched_cells": touched,
		})
	if not _authorized(authority, &"feature_inverse", receipt.feature_kind):
		return _finish_callback_result(Code.NOT_AUTHORIZED, &"authority_expired_during_inverse")
	if not _stamp_matches(expected, touched, receipt.feature_kind) \
			or not _lineages_match(changed, receipt._cell_lineage_after) \
			or not _record_lineages_match(receipt.record_lineage_after_by_id) \
			or not _patch_payloads_match_current(receipt):
		return _finish_callback_result(Code.INVERSE_CONFLICT, &"inverse_became_stale")
	var lease: Variant = _bindings.stage_patch.call(_snapshot, after_snapshot, inverse_plan)
	if lease is bool and not lease:
		return _finish_callback_result(Code.STAGE_FAILED, &"inverse_patch_stage_failed")
	var handed_off: bool = await _bindings.commit_handoff.call(lease)
	if _close_requested or _closed:
		var close_rollback_ok := _rollback_lease(lease)
		_finalize_close_if_requested()
		return _finish_callback_result(Code.CLOSED if close_rollback_ok else Code.ROLLBACK_FAILED,
			&"closed_during_inverse_commit")
	if not _bindings_are_valid():
		var expired_rollback_ok := _rollback_lease(lease)
		return _finish_callback_result(Code.BINDINGS_EXPIRED if expired_rollback_ok else Code.ROLLBACK_FAILED,
			&"bindings_expired_during_inverse_commit")
	if not handed_off:
		var handoff_rollback_ok := _rollback_lease(lease)
		return _finish_callback_result(Code.HANDOFF_FAILED if handoff_rollback_ok else Code.ROLLBACK_FAILED,
			&"inverse_patch_commit_failed")
	if not _authorized(authority, &"feature_inverse", receipt.feature_kind) \
			or not _stamp_matches(expected, touched, receipt.feature_kind) \
			or not _lineages_match(changed, receipt._cell_lineage_after) \
			or not _record_lineages_match(receipt.record_lineage_after_by_id) \
			or not _patch_payloads_match_current(receipt):
		var stale_rollback_ok := _rollback_lease(lease)
		return _finish_callback_result(Code.INVERSE_CONFLICT if stale_rollback_ok else Code.ROLLBACK_FAILED,
			&"inverse_stale_after_handoff")
	var inverse := _apply_patch_change(inverse_plan, before_chunks,
		inverse_plan.changed_chunks, changed, touched, receipt.id,
		inverse_plan.diagnostics, receipt._cell_lineage_before,
		receipt.record_lineage_before_by_id)
	receipt._inverse_consumed = true
	_receipts[inverse.id] = inverse
	var result := _result(Code.ACCEPTED, &"inverse_committed", {
		"receipt_id": receipt_id,
	}, true, null, inverse)
	_busy = false
	committed.emit(inverse)
	_finalize_close_if_requested()
	return result


## Read the current working data. The returned containers are deeply frozen, so
## callers can share large untouched arrays without copying or changing them.
func snapshot() -> Dictionary:
	return _snapshot


## Cells whose complete payload differs from the last acknowledged save.
func dirty_cells() -> Array[Vector2i]:
	return _sorted_cells(_dirty_cells.keys())


## Atomically pair the current snapshot, dirty cells, versions and base revision
## for an asynchronous durable write.
func capture_snapshot() -> SnapshotReceipt:
	return SnapshotReceipt.new(get_instance_id(), _workspace_epoch, _sequence, workspace_stamp(), _snapshot,
		dirty_cells(), _versions_for(dirty_cells()), _base_revision_id)


## Acknowledge only the captured snapshot. Newer edits remain dirty; an old or
## foreign save receipt can never advance the workspace base.
func mark_saved(receipt: SnapshotReceipt, new_revision_id: StringName) -> Result:
	if not _can_mutate():
		return _state_failure()
	if not _bound:
		return _result(Code.NOT_BOUND, &"not_bound")
	if receipt == null or receipt._owner_id != get_instance_id() \
			or receipt._workspace_epoch != _workspace_epoch:
		return _result(Code.INVALID_RECEIPT, &"foreign_snapshot_receipt")
	if receipt.base_revision_id != _base_revision_id or receipt.sequence > _sequence \
			or new_revision_id == &"":
		return _result(Code.STALE_SAVE, &"save_receipt_no_longer_matches_base", {
			"captured_base": receipt.base_revision_id,
			"current_base": _base_revision_id,
			"captured_sequence": receipt.sequence,
			"current_sequence": _sequence,
		})
	_busy = true
	_saved_snapshot = _snapshot_with_revision_id(receipt.snapshot, new_revision_id)
	_snapshot = _snapshot_with_revision_id(_snapshot, new_revision_id)
	_base_revision_id = new_revision_id
	_dirty_cells.clear()
	var all_cells := _sorted_union([_snapshot.chunks.keys(), _saved_snapshot.chunks.keys()])
	for cell: Vector2i in all_cells:
		if not _cell_payloads_equal(_snapshot.chunks.get(cell, {}), _saved_snapshot.chunks.get(cell, {})):
			_dirty_cells[cell] = true
	_busy = false
	return _result(Code.ACCEPTED, &"save_acknowledged", {"dirty_cells": dirty_cells()}, true)


## Close the workspace and release every staged scene lease. Dirty data remains
## readable; saving is the caller's responsibility.
func close() -> void:
	if _closed:
		return
	if _busy:
		_close_requested = true
		return
	_busy = true
	var failed_tokens: Array[int] = []
	for token_value: Variant in _previews.keys():
		var token := int(token_value)
		if not _discard_preview(token):
			failed_tokens.append(token)
	_previews.clear()
	_busy = false
	_closed = true
	_bindings.clear()
	if not failed_tokens.is_empty():
		push_error("WorldAuthoringEdits failed to release preview leases: %s" % str(failed_tokens))


func _can_mutate() -> bool:
	return not _closed and not _close_requested and not _busy


func _state_failure() -> Result:
	if _closed or _close_requested:
		return _result(Code.CLOSED, &"closed")
	return _result(Code.BUSY, &"busy")


func _finish_callback_result(
	code: Code,
	reason: StringName,
	diagnostics: Dictionary = {},
	succeeded := false,
	item: Preview = null
) -> Result:
	_busy = false
	_finalize_close_if_requested()
	return _result(code, reason, diagnostics, succeeded, item)


func _result(
	code: Code,
	reason: StringName,
	diagnostics: Dictionary = {},
	succeeded := false,
	item: Preview = null,
	receipt: Receipt = null,
	snapshot_receipt: SnapshotReceipt = null
) -> Result:
	return Result.new(code, reason, succeeded, workspace_stamp(), item, receipt,
		snapshot_receipt, diagnostics)


func _authorized(authority: RefCounted, operation: StringName, placement_id: StringName) -> bool:
	if authority == null or not is_instance_valid(authority):
		return false
	var policy: Callable = _bindings.get("authorize", Callable())
	return policy.is_valid() and bool(policy.call(authority, operation, placement_id))


func _bindings_are_valid() -> bool:
	for binding_name: StringName in REQUIRED_BINDINGS:
		var callback: Callable = _bindings.get(binding_name, Callable())
		if not callback.is_valid():
			return false
	return true


func _stamp_has_identity(stamp: Stamp) -> bool:
	return stamp != null and stamp.world_id == _world_id \
		and stamp.workspace_epoch == _workspace_epoch \
		and stamp.base_revision_id == _base_revision_id


func _stamp_matches(stamp: Stamp, cells: Array[Vector2i], placement_id: StringName) -> bool:
	# Optimistic stamps are compact and strict. Per-record/cell versions are held
	# privately in prepared previews and receipts, so public stamps do not copy
	# an entire world's version maps.
	return _stamp_has_identity(stamp) and stamp.sequence == _sequence


func _preview_versions_match(state: Dictionary) -> bool:
	var item: Preview = state.preview
	if int(state.get("workspace_epoch", -1)) != _workspace_epoch \
			or StringName(state.get("base_revision_id", &"")) != _base_revision_id \
			or int(state.get("workspace_sequence", -1)) != _sequence:
		return false
	if item.patch_plan == null and int(_record_versions.get(item.placement_id, -1)) != int(state.record_version):
		return false
	var expected_cells: Dictionary = state.cell_versions
	for cell: Vector2i in item.touched_cells:
		if int(expected_cells.get(cell, -1)) != int(_cell_versions.get(cell, -1)):
			return false
	var expected_lineages: Dictionary = state.cell_lineages
	for cell: Vector2i in item.touched_cells:
		if int(expected_lineages.get(cell, -1)) != int(_cell_lineages.get(cell, -1)):
			return false
	return true


func _same_preview_authority(state: Dictionary, authority: RefCounted) -> bool:
	return authority != null and is_instance_valid(authority) \
		and int(state.get("authority_id", 0)) == authority.get_instance_id()


func _cancelled(token: int) -> bool:
	return bool(_previews.get(token, {}).get("cancel_requested", false))


func _intent_is_valid(intent: MovePlacement) -> bool:
	return not intent.placement_id.is_empty() and intent.world_position.is_finite() \
		and (not intent.changes_scale or (is_finite(intent.scale) and intent.scale > 0.0)) \
		and (not intent.changes_rotation or _quaternion_is_valid(intent.rotation))


func _record_shape_is_valid(record: Dictionary) -> bool:
	if not record.get("position_m", null) is Array or not record.get("rotation_xyzw", null) is Array:
		return false
	var position_values: Array = record.position_m
	var rotation_values: Array = record.rotation_xyzw
	if position_values.size() != 3 or rotation_values.size() != 4:
		return false
	for value: Variant in position_values + rotation_values:
		if not (value is float or value is int) or not is_finite(float(value)):
			return false
	var scale := float(record.get("scale", 1.0))
	if not is_finite(scale) or scale <= 0.0:
		return false
	var quaternion := Quaternion(float(rotation_values[0]), float(rotation_values[1]),
		float(rotation_values[2]), float(rotation_values[3]))
	return _quaternion_is_valid(quaternion)


func _quaternion_is_valid(value: Quaternion) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z) \
		and is_finite(value.w) and value.length_squared() > 0.000001


func _moved_record(before: Dictionary, intent: MovePlacement, local_position_value: Vector3) -> Dictionary:
	var after := before.duplicate(true)
	var local_position: Vector3 = local_position_value
	after["position_m"] = [local_position.x, local_position.y, local_position.z]
	if intent.changes_rotation:
		var rotation := intent.rotation.normalized()
		after["rotation_xyzw"] = [rotation.x, rotation.y, rotation.z, rotation.w]
	if intent.changes_scale:
		after["scale"] = intent.scale
	return after if _record_shape_is_valid(after) else {}


func _find_placement(placement_id: StringName) -> Dictionary:
	var cell: Vector2i = _record_cells.get(placement_id, Vector2i.ZERO)
	var chunk: Dictionary = _snapshot.chunks.get(cell, {})
	for placement_value: Variant in chunk.get("placements", []):
		if placement_value is Dictionary and StringName(placement_value.get("placement_id", "")) == placement_id:
			return placement_value
	return {}


func _record_footprint(record: Dictionary, cell: Vector2i) -> Dictionary:
	var footprint_callback: Callable = _bindings.get("footprint_local_bounds", Callable())
	if not footprint_callback.is_valid():
		return {"ok": false, "code": Code.BINDINGS_EXPIRED, "reason": &"footprint_binding_expired"}
	var local_bounds_value: Variant = footprint_callback.call(record)
	if not local_bounds_value is AABB:
		return {"ok": false, "code": Code.INVALID_INPUT, "reason": &"invalid_local_footprint",
			"diagnostics": {"placement_id": record.get("placement_id", ""), "local_bounds": local_bounds_value}}
	var local_bounds: AABB = local_bounds_value
	if not local_bounds.position.is_finite() or not local_bounds.size.is_finite() \
			or local_bounds.size.x < 0.0 or local_bounds.size.y < 0.0 or local_bounds.size.z < 0.0:
		return {"ok": false, "code": Code.INVALID_INPUT, "reason": &"invalid_local_footprint",
			"diagnostics": {"placement_id": record.get("placement_id", ""), "local_bounds": local_bounds}}
	var world_callback: Callable = _bindings.get("world_for_position", Callable())
	if not world_callback.is_valid():
		return {"ok": false, "code": Code.BINDINGS_EXPIRED, "reason": &"grid_binding_expired"}
	var world_position_result: Variant = world_callback.call(cell, _record_local_position(record))
	if not world_position_result is Vector3 or not (world_position_result as Vector3).is_finite():
		return {"ok": false, "code": Code.INVALID_INPUT, "reason": &"invalid_grid_world_position",
			"diagnostics": {"placement_id": record.get("placement_id", ""), "cell": cell}}
	var position: Vector3 = world_position_result
	var rotation_values: Array = record.rotation_xyzw
	var rotation := Quaternion(float(rotation_values[0]), float(rotation_values[1]),
		float(rotation_values[2]), float(rotation_values[3])).normalized()
	var scale := float(record.get("scale", 1.0))
	var transform := Transform3D(Basis(rotation).scaled(Vector3.ONE * scale), position)
	var local_min := local_bounds.position
	var local_max := local_bounds.position + local_bounds.size
	var world_min := Vector3(INF, INF, INF)
	var world_max := Vector3(-INF, -INF, -INF)
	for x_index in 2:
		for y_index in 2:
			for z_index in 2:
				var corner := Vector3(
					local_min.x if x_index == 0 else local_max.x,
					local_min.y if y_index == 0 else local_max.y,
					local_min.z if z_index == 0 else local_max.z
				)
				var world_corner := transform * corner
				world_min.x = minf(world_min.x, world_corner.x)
				world_min.y = minf(world_min.y, world_corner.y)
				world_min.z = minf(world_min.z, world_corner.z)
				world_max.x = maxf(world_max.x, world_corner.x)
				world_max.y = maxf(world_max.y, world_corner.y)
				world_max.z = maxf(world_max.z, world_corner.z)
	if not world_min.is_finite() or not world_max.is_finite():
		return {"ok": false, "code": Code.INVALID_INPUT, "reason": &"non_finite_world_footprint",
			"diagnostics": {"placement_id": record.get("placement_id", ""), "local_bounds": local_bounds}}
	var cell_callback: Callable = _bindings.get("cell_for_position", Callable())
	if not cell_callback.is_valid():
		return {"ok": false, "code": Code.BINDINGS_EXPIRED, "reason": &"grid_binding_expired"}
	var minimum_cell_value: Variant = cell_callback.call(world_min)
	var maximum_cell_value: Variant = cell_callback.call(world_max)
	if not minimum_cell_value is Vector2i or not maximum_cell_value is Vector2i:
		return {"ok": false, "code": Code.INVALID_INPUT, "reason": &"invalid_grid_footprint_result",
			"diagnostics": {"placement_id": record.get("placement_id", ""), "world_bounds": AABB(world_min, world_max - world_min)}}
	var minimum_cell: Vector2i = minimum_cell_value
	var maximum_cell: Vector2i = maximum_cell_value
	var width := int(maximum_cell.x) - int(minimum_cell.x) + 1
	var depth := int(maximum_cell.y) - int(minimum_cell.y) + 1
	var exceeds_limit := width <= 0 or depth <= 0 or width > _max_footprint_cells \
		or depth > _max_footprint_cells
	if not exceeds_limit:
		exceeds_limit = width > int(_max_footprint_cells / depth)
	var requested_cell_count := float(width) * float(depth)
	var bounds := AABB(world_min, world_max - world_min)
	if exceeds_limit:
		return {"ok": false, "code": Code.FOOTPRINT_TOO_LARGE, "reason": &"footprint_cell_limit",
			"diagnostics": {
				"placement_id": record.get("placement_id", ""),
				"local_bounds": local_bounds,
				"world_bounds": bounds,
				"minimum_cell": minimum_cell,
				"maximum_cell": maximum_cell,
				"requested_cell_count": requested_cell_count,
				"cell_width": width,
				"cell_depth": depth,
				"max_footprint_cells": _max_footprint_cells,
			}}
	# Max-edge cells are inclusive, so exact boundary contact reserves both sides.
	var footprint_cells: Array[Vector2i] = []
	for x in range(minimum_cell.x, maximum_cell.x + 1):
		for z in range(minimum_cell.y, maximum_cell.y + 1):
			footprint_cells.append(Vector2i(x, z))
	return {
		"ok": true,
		"cells": footprint_cells,
		"bounds": bounds,
		"local_bounds": local_bounds,
		"minimum_cell": minimum_cell,
		"maximum_cell": maximum_cell,
	}


func _record_local_position(record: Dictionary) -> Vector3:
	var values: Array = record.position_m
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _cells_are_in_scope(cells: Array[Vector2i]) -> Dictionary:
	var scope_callback: Callable = _bindings.get("cell_in_scope", Callable())
	if not scope_callback.is_valid():
		return {"ok": false, "cell": Vector2i.ZERO, "expired": true}
	for cell: Vector2i in cells:
		if not _snapshot.chunks.has(cell) or not bool(scope_callback.call(cell, _snapshot.manifest)):
			return {"ok": false, "cell": cell}
	return {"ok": true, "cell": Vector2i.ZERO}


func _validate_move(
	before: Dictionary,
	after: Dictionary,
	source_cell: Vector2i,
	destination_cell: Vector2i,
	touched_cells: Array[Vector2i]
) -> StringName:
	if not _bindings.get("validate_move", Callable()).is_valid():
		return &"validation_unavailable"
	var reason: Variant = _bindings.validate_move.call(before, after, source_cell,
		destination_cell, touched_cells, _snapshot)
	if reason == null:
		return &""
	if reason is StringName:
		return reason
	if reason is String:
		return StringName(reason)
	if reason is bool:
		return &"" if not reason else &"validation_rejected"
	return &"invalid_validation_result"


func _validate_preview_item(item: Preview) -> StringName:
	if item == null:
		return &"invalid_preview"
	if item.patch_plan != null:
		var after_snapshot := _snapshot_with_replacements(_snapshot, item.after_chunks)
		if after_snapshot.is_empty():
			return &"invalid_patch_snapshot"
		return _validate_patch(item.feature_kind, _snapshot, after_snapshot, item.patch_plan)
	return _validate_move(item.before, item.after, item.source_cell,
		item.destination_cell, item.touched_cells)


func _validate_patch(
	feature_kind: StringName,
	before_snapshot: Dictionary,
	after_snapshot: Dictionary,
	plan: PatchPlan
) -> StringName:
	if plan == null or feature_kind.is_empty() or plan.feature_kind != feature_kind \
		or plan.adapter_instance_id == 0:
		return &"invalid_patch_adapter"
	var changed := plan.changed_cells
	var changed_set: Dictionary = {}
	for cell: Vector2i in changed:
		changed_set[cell] = true
	var after_ids: Dictionary = {}
	for cell: Vector2i in changed:
		var chunk: Dictionary = plan.changed_chunks.get(cell, {})
		for placement_value: Variant in chunk.get("placements", []):
			if not placement_value is Dictionary:
				return &"invalid_patch_placement"
			var placement_id := StringName(str(placement_value.get("placement_id", "")))
			if placement_id.is_empty() or after_ids.has(placement_id):
				return &"duplicate_patch_placement_id"
			after_ids[placement_id] = cell
			if _record_cells.has(placement_id) and not changed_set.has(_record_cells[placement_id]):
				return &"placement_id_already_owned"
	var validator: Callable = _bindings.get("validate_patch", Callable())
	if not validator.is_valid():
		return &"patch_validation_unavailable"
	var outcome: Variant = validator.call(feature_kind, before_snapshot,
		after_snapshot, plan)
	if outcome == null:
		return &""
	if outcome is StringName:
		return outcome
	if outcome is String:
		return StringName(outcome)
	if outcome is bool:
		return &"" if outcome else &"patch_validation_rejected"
	return &"invalid_patch_validation_result"


func _replacement_chunk_is_well_formed(cell: Vector2i, chunk_value: Variant) -> bool:
	if not chunk_value is Dictionary:
		return false
	var chunk: Dictionary = chunk_value
	var encoded_cell: Variant = chunk.get("cell", null)
	if not encoded_cell is Array or encoded_cell.size() != 2 \
			or typeof(encoded_cell[0]) != TYPE_INT or typeof(encoded_cell[1]) != TYPE_INT \
			or Vector2i(int(encoded_cell[0]), int(encoded_cell[1])) != cell:
		return false
	if not chunk.get("height_samples_m", null) is Array \
			or not chunk.get("placements", null) is Array:
		return false
	return true


func _snapshot_with_replacements(snapshot: Dictionary, replacements: Dictionary) -> Dictionary:
	if not snapshot.get("chunks", null) is Dictionary or replacements.is_empty():
		return {}
	var chunks: Dictionary = snapshot.chunks.duplicate(false)
	for cell_value: Variant in replacements.keys():
		if not cell_value is Vector2i or not chunks.has(cell_value) \
				or not _replacement_chunk_is_well_formed(cell_value, replacements[cell_value]):
			return {}
		chunks[cell_value] = replacements[cell_value]
	var result := snapshot.duplicate(false)
	result["chunks"] = chunks
	_freeze_variant(result)
	return result


func _chunks_for_cells(snapshot: Dictionary, cells: Array[Vector2i]) -> Dictionary:
	var chunks: Dictionary = {}
	var source: Dictionary = snapshot.get("chunks", {})
	for cell: Vector2i in cells:
		if source.has(cell):
			chunks[cell] = source[cell]
	_freeze_variant(chunks)
	return chunks


func _chunk_maps_equal(left: Dictionary, right: Dictionary) -> bool:
	if left.size() != right.size():
		return false
	for cell_value: Variant in left.keys():
		if not right.has(cell_value) or left[cell_value] != right[cell_value]:
			return false
	return true


func _combined_bounds(values: Array[AABB]) -> AABB:
	if values.is_empty():
		return AABB()
	var combined := values[0]
	for index in range(1, values.size()):
		combined = combined.merge(values[index])
	return combined


func _cells_not_in(values: Array[Vector2i], excluded: Array[Vector2i]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for cell: Vector2i in values:
		if not excluded.has(cell):
			result.append(cell)
	return result


func _placements_for_chunks(chunks: Dictionary) -> Dictionary:
	var placements: Dictionary = {}
	for cell_value: Variant in chunks.keys():
		if not cell_value is Vector2i:
			continue
		var cell: Vector2i = cell_value
		for placement_value: Variant in chunks[cell].get("placements", []):
			if not placement_value is Dictionary:
				continue
			var placement_id := StringName(str(placement_value.get("placement_id", "")))
			if placement_id.is_empty():
				continue
			placements[placement_id] = {"cell": cell, "record": placement_value}
	return placements


func _changed_record_ids(before: Dictionary, after: Dictionary) -> Array[StringName]:
	var ids: Dictionary = {}
	for id: StringName in before.keys():
		ids[id] = true
	for id: StringName in after.keys():
		ids[id] = true
	var changed: Array[StringName] = []
	for id: StringName in ids.keys():
		if before.get(id) != after.get(id):
			changed.append(id)
	changed.sort_custom(func(left: StringName, right: StringName) -> bool:
		return String(left) < String(right)
	)
	return changed


func _patch_payloads_match_current(receipt: Receipt) -> bool:
	for cell: Vector2i in receipt.changed_cells:
		if _snapshot.chunks.get(cell, {}) != receipt.after_chunks.get(cell, {}):
			return false
	return true


func _lineages_for(cells: Array[Vector2i]) -> Dictionary:
	var lineages: Dictionary = {}
	for cell: Vector2i in cells:
		lineages[cell] = int(_cell_lineages.get(cell, -1))
	return lineages


func _lineages_match(cells: Array[Vector2i], expected: Dictionary) -> bool:
	for cell: Vector2i in cells:
		if int(_cell_lineages.get(cell, -1)) != int(expected.get(cell, -2)):
			return false
	return true


func _restorable_lineages(receipt: Receipt) -> Dictionary:
	var restorable: Dictionary = {}
	for cell: Vector2i in receipt.touched_cells:
		if int(_cell_lineages.get(cell, -1)) == int(receipt._cell_lineage_after.get(cell, -2)):
			restorable[cell] = int(receipt._cell_lineage_before.get(cell, -1))
	return restorable


func _record_lineages_match(expected: Dictionary) -> bool:
	for id_value: Variant in expected.keys():
		var placement_id := StringName(str(id_value))
		if int(_record_lineages.get(placement_id, -1)) != int(expected[id_value]):
			return false
	return true


func _next_lineage_token() -> int:
	var result := _lineage_serial
	_lineage_serial += 1
	return result


func _versions_for(cells: Array[Vector2i]) -> Dictionary:
	var versions: Dictionary = {}
	for cell: Vector2i in cells:
		versions[cell] = int(_cell_versions.get(cell, -1))
	return versions


func _apply_record_change(
	placement_id: StringName,
	before: Dictionary,
	after: Dictionary,
	before_cell: Vector2i,
	after_cell: Vector2i,
	changed: Array[Vector2i],
	touched: Array[Vector2i],
	inverse_of_id: int,
	diagnostics: Dictionary,
	restore_lineages: Dictionary = {},
	restore_record_lineage := -1
) -> Receipt:
	var old_stamp := workspace_stamp()
	var lineage_before := _lineages_for(touched)
	var record_lineage_before := int(_record_lineages.get(placement_id, 0))
	var chunks: Dictionary = _snapshot.chunks.duplicate()
	for cell: Vector2i in changed:
		var chunk: Dictionary = _snapshot.chunks[cell]
		var placements: Array = chunk.placements.duplicate()
		var next_placements: Array = []
		for record_value: Variant in placements:
			if record_value is Dictionary \
					and StringName(record_value.get("placement_id", "")) == placement_id:
				continue
			next_placements.append(record_value)
		if cell == after_cell:
			next_placements.append(_readonly_record(after))
		# #161 canonicalizes placement arrays by stable ID. Keeping this order
		# makes an inverse byte-for-byte equivalent at the placement payload level.
		next_placements.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
			return String(left.get("placement_id", "")) < String(right.get("placement_id", ""))
		)
		var changed_chunk := chunk.duplicate()
		changed_chunk["placements"] = next_placements
		_freeze_variant(changed_chunk)
		chunks[cell] = changed_chunk
	var next_snapshot := _snapshot.duplicate()
	next_snapshot["chunks"] = chunks
	_freeze_variant(chunks)
	_freeze_variant(next_snapshot)
	_snapshot = next_snapshot
	if before_cell != after_cell:
		_record_cells[placement_id] = after_cell
	_sequence += 1
	_record_versions[placement_id] = int(_record_versions.get(placement_id, 0)) + 1
	if restore_record_lineage >= 0:
		_record_lineages[placement_id] = restore_record_lineage
	else:
		_record_lineages[placement_id] = _next_lineage_token()
	for cell: Vector2i in touched:
		if restore_lineages.has(cell):
			_cell_lineages[cell] = int(restore_lineages[cell])
		else:
			_cell_lineages[cell] = _next_lineage_token()
	for cell: Vector2i in changed:
		_cell_versions[cell] = int(_cell_versions.get(cell, 0)) + 1
		_refresh_dirty_cell(cell)
	var new_stamp := workspace_stamp()
	var receipt := Receipt.new(
		_next_receipt_id,
		inverse_of_id,
		placement_id,
		before_cell,
		after_cell,
		changed,
		touched,
		_readonly_record(before),
		_readonly_record(after),
		old_stamp,
		new_stamp,
		int(_record_versions[placement_id]) - 1,
		int(_record_versions[placement_id]),
		_versions_for(touched),
		diagnostics
	)
	receipt._cell_lineage_before = lineage_before
	receipt._cell_lineage_after = _lineages_for(touched)
	receipt._record_lineage_before = record_lineage_before
	receipt._record_lineage_after = int(_record_lineages.get(placement_id, 0))
	receipt._record_lineage_before_by_id[placement_id] = record_lineage_before
	receipt._record_lineage_after_by_id[placement_id] = int(_record_lineages.get(placement_id, 0))
	_next_receipt_id += 1
	return receipt


func _apply_patch_change(
	plan: PatchPlan,
	before_chunks: Dictionary,
	after_chunks: Dictionary,
	changed: Array[Vector2i],
	touched: Array[Vector2i],
	inverse_of_id: int,
	diagnostics: Dictionary,
	restore_cell_lineages: Dictionary,
	restore_record_lineages: Dictionary
) -> Receipt:
	var old_stamp := workspace_stamp()
	var lineage_before := _lineages_for(touched)
	var before_records := _placements_for_chunks(before_chunks)
	var after_records := _placements_for_chunks(after_chunks)
	var changed_record_ids := _changed_record_ids(before_records, after_records)
	var record_lineage_before: Dictionary = {}
	for placement_id: StringName in changed_record_ids:
		record_lineage_before[placement_id] = int(_record_lineages.get(placement_id, 0))

	var chunks: Dictionary = _snapshot.chunks.duplicate(false)
	for cell: Vector2i in changed:
		chunks[cell] = after_chunks[cell]
	var next_snapshot := _snapshot.duplicate(false)
	next_snapshot["chunks"] = chunks
	_freeze_variant(next_snapshot)
	_snapshot = next_snapshot
	for placement_id: StringName in changed_record_ids:
		if after_records.has(placement_id):
			_record_cells[placement_id] = after_records[placement_id].cell
		else:
			_record_cells.erase(placement_id)
		_record_versions[placement_id] = int(_record_versions.get(placement_id, 0)) + 1
		if restore_record_lineages.has(placement_id):
			_record_lineages[placement_id] = int(restore_record_lineages[placement_id])
		else:
			_record_lineages[placement_id] = _next_lineage_token()
	_sequence += 1
	for cell: Vector2i in changed:
		if restore_cell_lineages.has(cell):
			_cell_lineages[cell] = int(restore_cell_lineages[cell])
		else:
			_cell_lineages[cell] = _next_lineage_token()
		_cell_versions[cell] = int(_cell_versions.get(cell, 0)) + 1
		_refresh_dirty_cell(cell)

	var receipt := Receipt.new(
		_next_receipt_id,
		inverse_of_id,
		&"",
		Vector2i.ZERO,
		Vector2i.ZERO,
		changed,
		touched,
		{},
		{},
		old_stamp,
		workspace_stamp(),
		0,
		0,
		_versions_for(touched),
		diagnostics
	)
	receipt._feature_kind = plan.feature_kind
	receipt._patch_plan = plan
	receipt._before_chunks = before_chunks
	receipt._after_chunks = after_chunks
	receipt._cell_lineage_before = lineage_before
	receipt._cell_lineage_after = _lineages_for(touched)
	receipt._record_lineage_before_by_id = record_lineage_before
	for placement_id: StringName in changed_record_ids:
		receipt._record_lineage_after_by_id[placement_id] = int(_record_lineages.get(placement_id, 0))
	_next_receipt_id += 1
	return receipt


func _refresh_dirty_cell(cell: Vector2i) -> void:
	if _cell_payloads_equal(_snapshot.chunks.get(cell, {}), _saved_snapshot.chunks.get(cell, {})):
		_dirty_cells.erase(cell)
	else:
		_dirty_cells[cell] = true


func _cell_payloads_equal(left: Dictionary, right: Dictionary) -> bool:
	return left == right


func _snapshot_with_revision_id(source: Dictionary, revision_id: StringName) -> Dictionary:
	var next_manifest: Dictionary = source.manifest.duplicate()
	next_manifest["revision_id"] = String(revision_id)
	_freeze_variant(next_manifest)
	var next_snapshot := source.duplicate()
	next_snapshot["manifest"] = next_manifest
	_freeze_variant(next_snapshot)
	return next_snapshot


func _same_placement(left: Dictionary, right: Dictionary) -> bool:
	return left == right


func _sorted_union(groups: Array) -> Array[Vector2i]:
	var unique: Dictionary = {}
	for group: Variant in groups:
		if group is Vector2i:
			unique[group] = true
		elif group is Array:
			for value: Variant in group:
				if value is Vector2i:
					unique[value] = true
	return _sorted_cells(unique.keys())


func _sorted_cells(values: Array) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for value: Variant in values:
		if value is Vector2i and not cells.has(value):
			cells.append(value)
	cells.sort_custom(func(left: Vector2i, right: Vector2i) -> bool:
		if left.x == right.x:
			return left.y < right.y
		return left.x < right.x
	)
	return cells


func _readonly_record(record: Dictionary) -> Dictionary:
	var copied := record.duplicate(true)
	_freeze_variant(copied)
	return copied


func _freeze_variant(value: Variant) -> void:
	if value is Dictionary:
		if value.is_read_only():
			return
		for key: Variant in value.keys():
			_freeze_variant(value[key])
		value.make_read_only()
	elif value is Array:
		if value.is_read_only():
			return
		for index in value.size():
			_freeze_variant(value[index])
		value.make_read_only()


func _rollback_lease(lease: Variant) -> bool:
	var rollback: Callable = _bindings.get("rollback_handoff", Callable())
	if not rollback.is_valid():
		return false
	var result: Variant = rollback.call(lease)
	return result == null or result == true


func _discard_preview(token: int) -> bool:
	var state: Dictionary = _previews.get(token, {})
	if state.is_empty():
		return true
	var rollback_ok := true
	if bool(state.get("has_lease", false)):
		rollback_ok = _rollback_lease(state.get("lease"))
	_previews.erase(token)
	return rollback_ok


func _finalize_close_if_requested() -> void:
	if not _close_requested or _busy or _closed:
		return
	_busy = true
	for token_value: Variant in _previews.keys():
		_discard_preview(int(token_value))
	_previews.clear()
	_busy = false
	_closed = true
	_bindings.clear()
