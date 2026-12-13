class_name WorldDesignerHost
extends Node

## Chibi's scene-scoped adapter around the portable sh_world_editor shell.
## This node owns game policy, streaming interest, authored edit requests and
## local lighting preview. The addon has no Chibi dependencies.

signal opened
signal closed(reason: StringName)
signal edit_result(result: WorldDesignerEditResult)
signal edit_preview_ready(result: WorldDesignerEditResult)

const CONSOLE_RESULT := preload("res://addons/sh_console/types/sh_console_result.gd")
const CONSOLE_PERMISSION := preload("res://addons/sh_console/types/sh_console_permission_result.gd")
const AUTHORING_CONSOLE_HANDLER := preload("res://features/world_editor/world_authoring_console_handler.gd")
const PLACEMENT_OPERATION := preload("res://addons/sh_placement/types/sh_placement_operation.gd")
const TERRAIN_STROKE_INTENT := preload("res://features/terrain/authoring/terrain_stroke_intent.gd")
const WorldClockScript := preload("res://features/world_time/world_clock.gd")
const EDITOR_SCENE := preload("res://addons/sh_world_editor/sh_world_editor_session.tscn")
const EDITOR_THEME := preload("res://ui/menu/berry_journal_theme.tres")
const SAFE_AREA_SCRIPT := preload("res://ui/layout/safe_area.gd")
const HOURS_PER_DAY := 24.0
const DESIGNER_LABEL_COLOR := Color("#f7e8d5")
const DESIGNER_BUTTON_HOVER_COLOR := Color("#fff4e5")
const DESIGNER_BUTTON_PRESSED_COLOR := Color("#ffe0a8")
const DESIGNER_BUTTON_DISABLED_COLOR := Color("#b9a99a")

var _context: WorldDesignerContext
var _editor: ShWorldEditorSession
var _authoring_console_handler: RefCounted
var _support_lease: Variant
var _has_support_lease := false
var _is_closing := false
var _preclose_complete := false

var _edit_generation := 0
var _edit_stage: StringName = &""
var _active_preview_token := -1
var _active_preview_stamp: WorldAuthoringEdits.Stamp
var _console_preview_token := -1
var _console_preview_stamp: WorldAuthoringEdits.Stamp
var _console_preview_port: WorldDesignerEditPort
var _console_preview_authority: RefCounted
var _pending_apply_requested := false
var _pending_apply_token := -1
var _pending_apply_generation := -1

var _preview_hour := 0.0
var _preview_phase := 0.5
var _preview_playing := false
var _undo_receipts: Array[int] = []
var _redo_receipts: Array[int] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_open():
		_editor.cancel_active_tool(&"application_focus_lost")


func _process(delta: float) -> void:
	if not is_open():
		if _console_preview_token >= 0 or _edit_stage == &"preparing":
			var denial := _active_session_denial_reason()
			if denial.is_empty():
				denial = _console_write_denial_reason()
			if not denial.is_empty():
				_cancel_console_preview()
			_sync_process_state()
		else:
			set_process(false)
		return
	var active_denial := _active_session_denial_reason()
	if not active_denial.is_empty():
		close(&"access_revoked")
		return
	_refresh_write_access()
	if _preview_playing:
		_advance_lighting_preview(delta)


func _exit_tree() -> void:
	_cancel_console_preview()
	if is_open():
		close(&"scene_teardown")


## Bind the active authored-world composition before exposing `/designer`.
func bind(context: WorldDesignerContext) -> void:
	if is_open():
		close(&"context_rebound")
	_context = context


## The HUD retains this callback whether its console exists yet or not.
func bind_hud(hud: Node) -> bool:
	if not is_instance_valid(hud) or not hud.has_method("bind_world_designer_entry"):
		return false
	hud.call("bind_world_designer_entry", entry_callable())
	if hud.has_method("bind_world_authoring_commands"):
		_authoring_console_handler = AUTHORING_CONSOLE_HANDLER.new()
		_authoring_console_handler.call("bind", self)
		hud.call("bind_world_authoring_commands",
			Callable(self, "authoring_console_permission"),
			Callable(_authoring_console_handler, "execute"))
	return true


func entry_callable() -> Callable:
	return Callable(self, "request_open")


func is_open() -> bool:
	return is_instance_valid(_editor) and not _is_closing


func get_editor_session() -> ShWorldEditorSession:
	return _editor if is_open() else null


func is_read_only() -> bool:
	return not is_open() or not _write_denial_reason(&"preview").is_empty()


func get_edit_port() -> WorldDesignerEditPort:
	return _context.edit_port if _context != null else null


func get_authority_context() -> RefCounted:
	return _context.authority_context if _context != null else null


## Gate developer authoring queries and writes before the console handler runs.
## The handler performs a strict argument parse, then mutating operations repeat
## the local-world and permission checks in the methods below.
func authoring_console_permission(arguments: PackedStringArray) -> ShConsolePermissionResult:
	var active_reason := _active_session_denial_reason()
	if not active_reason.is_empty():
		_cancel_console_preview()
		return CONSOLE_PERMISSION.deny(active_reason)
	if arguments.is_empty():
		return CONSOLE_PERMISSION.deny("Usage: /author catalog | cell | position | dry-run | apply | cancel")
	var command := StringName(arguments[0])
	if command not in [&"catalog", &"cell", &"position", &"dry-run", &"apply", &"cancel"]:
		return CONSOLE_PERMISSION.deny("Unknown /author subcommand. Use catalog, cell, position, dry-run, apply, or cancel.")
	if command not in [&"dry-run", &"apply", &"cancel"]:
		return CONSOLE_PERMISSION.allow()
	if is_open():
		return CONSOLE_PERMISSION.deny("Close Designer Mode before using /author write commands.")
	if _edit_stage != &"":
		return CONSOLE_PERMISSION.deny("Another authored-world edit is in progress.")
	if command == &"cancel":
		if arguments.size() != 2 or not arguments[1].is_valid_int():
			return CONSOLE_PERMISSION.deny("Usage: /author cancel <preview_token>")
		if _console_preview_token < 0 or int(arguments[1]) != _console_preview_token:
			return CONSOLE_PERMISSION.deny("That /author preview token is not active.")
		return CONSOLE_PERMISSION.allow()
	var write_reason := _console_write_denial_reason()
	if not write_reason.is_empty():
		_cancel_console_preview()
		return CONSOLE_PERMISSION.deny(write_reason)
	if command == &"dry-run":
		if _console_preview_token >= 0 or _active_preview_token >= 0:
			return CONSOLE_PERMISSION.deny("Apply or cancel the active preview before starting another dry run.")
		return CONSOLE_PERMISSION.allow()
	if arguments.size() != 2 or not arguments[1].is_valid_int():
		return CONSOLE_PERMISSION.deny("Usage: /author apply <preview_token>")
	if _console_preview_token < 0 or int(arguments[1]) != _console_preview_token:
		return CONSOLE_PERMISSION.deny("That /author preview token is stale or unavailable.")
	return CONSOLE_PERMISSION.allow()


## Read-only immutable snapshot used by the bounded catalog-coordinate handler.
func authoring_console_snapshot() -> Dictionary:
	if _context == null or not is_instance_valid(_context.world_root):
		return {}
	if _context.world_root.has_method("authoring_snapshot"):
		var snapshot_value: Variant = _context.world_root.call("authoring_snapshot")
		return snapshot_value if snapshot_value is Dictionary else {}
	var port := get_edit_port()
	return port.snapshot() if port != null else {}


func prepare_authoring_command(intent: Variant) -> WorldDesignerEditResult:
	if not intent is PLACEMENT_OPERATION and not intent is TERRAIN_STROKE_INTENT:
		return WorldDesignerEditResult.failure(&"invalid", "Only typed placement and terrain intents are supported.")
	var denial := _console_write_denial_reason()
	if not denial.is_empty():
		return WorldDesignerEditResult.failure(&"denied", denial)
	if is_open() or _edit_stage != &"" or _console_preview_token >= 0 \
			or _active_preview_token >= 0:
		return WorldDesignerEditResult.failure(&"unavailable", "Finish or cancel the active world edit before another dry run.")
	var port := _context.edit_port
	var authority := _context.authority_context
	if port == null or authority == null:
		return WorldDesignerEditResult.failure(&"denied", "This world is read-only.")
	var expected := port.workspace_stamp()
	if expected == null:
		return WorldDesignerEditResult.failure(&"unavailable", "The world editing workspace is unavailable.")
	_edit_generation += 1
	var generation := _edit_generation
	_edit_stage = &"preparing"
	_sync_process_state()
	_console_preview_stamp = expected
	_console_preview_port = port
	_console_preview_authority = authority
	var preview: WorldDesignerEditResult = await port.preview_intent_async(intent, expected, authority)
	if generation != _edit_generation or _context.edit_port != port \
			or _context.authority_context != authority:
		if preview != null and preview.token >= 0:
			port.cancel_preview(preview.token, authority)
		return WorldDesignerEditResult.failure(&"cancelled", "The authored world changed during dry run.")
	if preview == null or not preview.succeeded:
		_edit_stage = &""
		_clear_console_preview_fields()
		_sync_process_state()
		return preview if preview != null else WorldDesignerEditResult.failure(
			&"unavailable", "The authored-world edit service is unavailable.")
	if preview.token < 0:
		_edit_stage = &""
		_clear_console_preview_fields()
		_sync_process_state()
		return WorldDesignerEditResult.failure(&"unavailable", "The edit authority returned no preview token.")
	_console_preview_token = preview.token
	var prepared: WorldDesignerEditResult = await port.prepare_preview(preview.token, authority)
	if generation != _edit_generation or _context.edit_port != port \
			or _context.authority_context != authority:
		port.cancel_preview(preview.token, authority)
		return WorldDesignerEditResult.failure(&"cancelled", "The authored world changed during dry run.")
	if prepared == null or not prepared.succeeded:
		port.cancel_preview(preview.token, authority)
		_edit_stage = &""
		_clear_console_preview_fields()
		_sync_process_state()
		return prepared if prepared != null else WorldDesignerEditResult.failure(
			&"unavailable", "The authored-world preview could not be prepared.")
	denial = _console_write_denial_reason()
	if not denial.is_empty():
		port.cancel_preview(preview.token, authority)
		_edit_stage = &""
		_clear_console_preview_fields()
		_sync_process_state()
		return WorldDesignerEditResult.failure(&"denied", denial)
	_edit_stage = &""
	_sync_process_state()
	return WorldDesignerEditResult.success("Dry-run prepared.", _console_preview_token,
		-1, "", prepared.affected_cells)


func apply_authoring_command(token: int) -> WorldDesignerEditResult:
	var permission := authoring_console_permission(PackedStringArray(["apply", str(token)]))
	if not permission.allowed:
		return WorldDesignerEditResult.failure(&"denied", permission.reason)
	var port := _console_preview_port
	var authority := _console_preview_authority
	var expected := _console_preview_stamp
	if port == null or authority == null or expected == null \
			or port != _context.edit_port or authority != _context.authority_context:
		_cancel_console_preview()
		return WorldDesignerEditResult.failure(&"stale", "The authored-world edit binding changed after dry run.")
	_edit_stage = &"applying"
	_sync_process_state()
	var generation := _edit_generation
	var applied: WorldDesignerEditResult = await port.apply(token, expected, authority)
	if generation != _edit_generation:
		return WorldDesignerEditResult.failure(&"cancelled", "The authored-world edit was cancelled.")
	port.cancel_preview(token, authority)
	_clear_console_preview_fields()
	_edit_stage = &""
	_sync_process_state()
	if applied != null and applied.succeeded:
		if applied.receipt_id < 0:
			applied = WorldDesignerEditResult.failure(&"unavailable",
				"The edit authority returned no history receipt.")
		else:
			_undo_receipts.append(applied.receipt_id)
			_redo_receipts.clear()
			_update_history_state()
			_report_success(applied)
	if applied == null:
		return WorldDesignerEditResult.failure(&"unavailable", "The authored-world edit service is unavailable.")
	if not applied.succeeded:
		_report_failure(applied.code, applied.message)
	return applied


func cancel_authoring_command(token: int) -> WorldDesignerEditResult:
	var permission := authoring_console_permission(PackedStringArray(["cancel", str(token)]))
	if not permission.allowed:
		return WorldDesignerEditResult.failure(&"denied", permission.reason)
	_cancel_console_preview()
	return WorldDesignerEditResult.success("Authoring preview cancelled.")


func execute_authoring_console_command(arguments: PackedStringArray) -> ShConsoleResult:
	if _authoring_console_handler == null or not is_instance_valid(_authoring_console_handler):
		return CONSOLE_RESULT.failure("The authored-world command handler is unavailable.")
	return await _authoring_console_handler.call("execute", arguments)


func _console_write_denial_reason() -> String:
	if _context == null or not is_instance_valid(_context.world_root) \
			or not _context.world_root.has_method("authoring_context"):
		return "An editable local authored world is unavailable."
	var state_value: Variant = _context.world_root.call("authoring_context")
	if not state_value is Dictionary:
		return "The authored-world state is unavailable."
	var state: Dictionary = state_value
	if state.get("source_kind") != &"working" or state.get("authoring_service") == null \
			or state.get("playtest") != null:
		return "/author writes require a local working revision outside playtest."
	return _write_denial_reason(&"preview")


func _cancel_console_preview() -> void:
	if _edit_stage == &"applying":
		return
	var port := _console_preview_port
	var authority := _console_preview_authority
	var token := _console_preview_token
	var preparing := _edit_stage == &"preparing"
	if port != null and preparing:
		port.cancel_pending_plans()
	if port != null and authority != null and token >= 0:
		port.cancel_preview(token, authority)
	if token >= 0 or preparing:
		_edit_generation += 1
	if preparing:
		_edit_stage = &""
	_clear_console_preview_fields()
	_sync_process_state()


func _clear_console_preview_fields() -> void:
	_console_preview_token = -1
	_console_preview_stamp = null
	_console_preview_port = null
	_console_preview_authority = null


func _sync_process_state() -> void:
	set_process(is_open() or _console_preview_token >= 0 or _edit_stage != &"")


## Replace a workspace capability when the authored root publishes a different
## workspace or authority. Same-identity commit notifications retain history.
func update_edit_binding(port: WorldDesignerEditPort, authority: RefCounted) -> void:
	if _context == null:
		return
	if _context.edit_port == port and _context.authority_context == authority:
		_refresh_write_access()
		return
	if is_open():
		_editor.cancel_active_tool(&"workspace_replaced")
	_cancel_console_preview()
	_cancel_active_preview(&"workspace_replaced")
	_edit_generation += 1
	_edit_stage = &""
	_active_preview_token = -1
	_active_preview_stamp = null
	_pending_apply_requested = false
	_pending_apply_token = -1
	_pending_apply_generation = -1
	_undo_receipts.clear()
	_redo_receipts.clear()
	var previous_port := _context.edit_port
	if previous_port != null:
		previous_port.close()
	_context.edit_port = port
	_context.authority_context = authority
	_update_history_state()
	_refresh_write_access()
	_sync_process_state()


func refresh_edit_permissions() -> void:
	_refresh_write_access()


## The console checks developer opt-in and solo policy before dispatch. Repeat
## the live world check here because the binding can change after submission.
func request_open() -> ShConsoleResult:
	if is_open():
		return CONSOLE_RESULT.success("Designer Mode is already open.")
	if _edit_stage != &"":
		return CONSOLE_RESULT.failure("Wait for the current authored-world edit to finish.")
	if _console_preview_token >= 0:
		return CONSOLE_RESULT.failure("Apply or cancel the pending /author preview before opening Designer Mode.")
	var reason := _entry_denial_reason()
	if not reason.is_empty():
		return CONSOLE_RESULT.failure(reason)
	var active_reason := _active_session_denial_reason()
	if not active_reason.is_empty():
		return CONSOLE_RESULT.failure(active_reason)
	if not _context.has_required_scene_bindings():
		return CONSOLE_RESULT.failure("Designer Mode is unavailable because this world is changing.")

	var editor := EDITOR_SCENE.instantiate() as ShWorldEditorSession
	if editor == null:
		return CONSOLE_RESULT.failure("Designer Mode could not load its editor session.")
	var options := ShWorldEditorSessionOptions.new()
	_capture_sky_preview()
	_configure_options(options)
	if not editor.configure(options):
		_restore_sky_preview()
		editor.free()
		return CONSOLE_RESULT.failure("Designer Mode could not configure its editor session.")
	_connect_editor_signals(editor)

	_editor = editor
	_is_closing = false
	_preclose_complete = false
	_preview_playing = false
	_set_streaming_focus(_runner_position())
	_acquire_runner_support_lease()
	_context.world_root.add_child(editor)
	if not editor.begin():
		_cleanup_before_restore(&"begin_failed")
		_finish_close(&"begin_failed")
		return CONSOLE_RESULT.failure("Designer Mode could not start its camera session.")
	_update_history_state()
	# begin() establishes the editor camera before the modal HUD hides gameplay UI.
	_claim_hud_and_runner_input()
	_refresh_write_access()
	set_process(true)
	opened.emit()
	return CONSOLE_RESULT.success("Designer Mode opened.")


func close(reason: StringName = &"requested") -> void:
	if _is_closing or not is_open():
		return
	_is_closing = true
	var closing_editor := _editor
	closing_editor.close(reason)
	if not _preclose_complete:
		_cleanup_before_restore(reason)
	if _editor == closing_editor:
		_finish_close(reason)


func set_lighting_preview_hour(hour: float) -> void:
	if not is_open() or not is_finite(hour):
		return
	_preview_hour = fposmod(hour, HOURS_PER_DAY)
	_apply_lighting_preview()


func set_lighting_preview_playing(playing: bool) -> void:
	if not is_open():
		return
	_preview_playing = playing
	_apply_lighting_preview()


func submit_tool_operation(operation: ShWorldEditorOperation) -> void:
	if not is_open() or operation == null:
		return
	match operation.kind:
		ShWorldEditorOperation.Kind.PREVIEW:
			_begin_edit_preview(operation.payload)
		ShWorldEditorOperation.Kind.APPLY:
			_apply_edit_preview()
		ShWorldEditorOperation.Kind.CANCEL:
			_cancel_active_preview(operation.cancellation_reason)


func _begin_edit_preview(intent: Variant) -> void:
	if _edit_stage != &"" and _edit_stage != &"preparing":
		_report_failure(&"unavailable", "Another authored-world edit is being applied.")
		return
	if not _can_write(&"preview"):
		_cancel_active_preview(&"access_revoked")
		return
	if _context.edit_port == null or _context.authority_context == null:
		_report_failure(&"denied", "This world is read-only.")
		return

	_cancel_active_preview(&"preview_replaced")
	_edit_generation += 1
	var generation := _edit_generation
	_edit_stage = &"preparing"
	var port := _context.edit_port
	var authority := _context.authority_context
	var expected: WorldAuthoringEdits.Stamp = port.workspace_stamp()
	if expected == null:
		_edit_stage = &""
		_report_failure(&"unavailable", "The world editing workspace is unavailable.")
		return
	var preview: WorldDesignerEditResult = await port.preview_intent_async(
		intent, expected, authority)
	if generation != _edit_generation or not is_open():
		if preview != null and preview.token >= 0 and authority != null:
			port.cancel_preview(preview.token, authority)
		return
	if not _consume_edit_result(preview):
		_edit_stage = &""
		return
	if preview.token < 0:
		_report_failure(&"unavailable", "The edit authority returned no preview token.")
		_edit_stage = &""
		return
	_active_preview_token = preview.token
	_active_preview_stamp = expected

	var prepared: WorldDesignerEditResult = await port.prepare_preview(preview.token, authority)
	if generation != _edit_generation or not is_open():
		return
	if not _consume_edit_result(prepared):
		_cancel_active_preview(&"prepare_failed")
		return
	if not _can_write(&"preview"):
		_cancel_active_preview(&"permission_lost")
		return
	if _context.edit_port != port or _context.authority_context != authority:
		_cancel_active_preview(&"context_changed")
		_report_failure(&"denied", "The authored world changed before the preview was ready.")
		return

	edit_preview_ready.emit(prepared)
	_edit_stage = &""
	_report_command_result(ShWorldEditorCommandResult.success("Preview ready."))
	if _pending_apply_requested:
		var pending_token := _pending_apply_token
		_pending_apply_requested = false
		_pending_apply_token = -1
		var pending_generation := _pending_apply_generation
		_pending_apply_generation = -1
		if pending_generation == generation \
				and (pending_token < 0 or pending_token == _active_preview_token):
			_apply_edit_preview()


func _apply_edit_preview() -> void:
	if _edit_stage == &"preparing":
		_pending_apply_requested = true
		_pending_apply_token = _active_preview_token
		_pending_apply_generation = _edit_generation
		return
	if _edit_stage != &"":
		_report_failure(&"unavailable", "Another authored-world edit is in progress.")
		return
	if not _can_write(&"apply"):
		_cancel_active_preview(&"access_revoked")
		return
	if _context.edit_port == null or _context.authority_context == null:
		_report_failure(&"denied", "This world is read-only.")
		return
	var token := _active_preview_token
	if token < 0:
		_report_failure(&"stale", "That edit preview is no longer active.")
		return

	_edit_stage = &"applying"
	var generation := _edit_generation
	var port := _context.edit_port
	var authority := _context.authority_context
	var expected: WorldAuthoringEdits.Stamp = _active_preview_stamp
	var applied: WorldDesignerEditResult = await port.apply(token, expected, authority)
	if generation != _edit_generation or not is_open():
		return
	if _context.edit_port != port or _context.authority_context != authority:
		return
	port.cancel_preview(token, authority)
	_active_preview_token = -1
	_active_preview_stamp = null
	_edit_stage = &""
	if _consume_edit_result(applied):
		if applied.receipt_id < 0:
			_report_failure(&"unavailable", "The edit authority returned no history receipt.")
		else:
			_undo_receipts.append(applied.receipt_id)
			_redo_receipts.clear()
			_report_success(applied)
	_update_history_state()


func _cancel_active_preview(_reason: StringName) -> void:
	var has_preview_work := _active_preview_token >= 0 \
		or _edit_stage == &"preparing" \
		or _pending_apply_requested
	if not has_preview_work:
		return
	_edit_generation += 1
	var port: WorldDesignerEditPort = _context.edit_port if _context != null else null
	var authority: RefCounted = _context.authority_context if _context != null else null
	if _edit_stage == &"preparing" and port != null:
		port.cancel_pending_plans()
	if _active_preview_token >= 0 and port != null and authority != null:
		port.cancel_preview(_active_preview_token, authority)
	_active_preview_token = -1
	_active_preview_stamp = null
	_pending_apply_requested = false
	_pending_apply_token = -1
	_pending_apply_generation = -1
	_edit_stage = &""


func _on_undo_requested() -> void:
	if not is_open() or _undo_receipts.is_empty():
		return
	if not _can_write(&"undo"):
		_cancel_active_preview(&"access_revoked")
		return
	if _edit_stage == &"preparing":
		_cancel_active_preview(&"history_requested")
	if _edit_stage != &"":
		return
	_apply_inverse(false)


func _on_redo_requested() -> void:
	if not is_open() or _redo_receipts.is_empty():
		return
	if not _can_write(&"redo"):
		_cancel_active_preview(&"access_revoked")
		return
	if _edit_stage == &"preparing":
		_cancel_active_preview(&"history_requested")
	if _edit_stage != &"":
		return
	_apply_inverse(true)


func _apply_inverse(is_redo: bool) -> void:
	if _edit_stage != &"" or _context.edit_port == null or _context.authority_context == null:
		return
	var source := _redo_receipts if is_redo else _undo_receipts
	if source.is_empty():
		return
	var receipt_id: int = int(source.pop_back())
	_edit_stage = &"history"
	var generation := _edit_generation
	var port := _context.edit_port
	var authority := _context.authority_context
	var expected: WorldAuthoringEdits.Stamp = port.workspace_stamp()
	if expected == null:
		_edit_stage = &""
		source.append(receipt_id)
		_report_failure(&"unavailable", "The world editing workspace is unavailable.")
		return
	var result: WorldDesignerEditResult = await port.apply_inverse(receipt_id, expected, authority)
	if generation != _edit_generation or not is_open():
		return
	if _context.edit_port != port or _context.authority_context != authority:
		return
	_edit_stage = &""
	if _consume_edit_result(result):
		if result.receipt_id < 0:
			_report_failure(&"unavailable", "The edit authority returned no inverse receipt.")
			source.append(receipt_id)
		else:
			var destination := _undo_receipts if is_redo else _redo_receipts
			destination.append(result.receipt_id)
			_report_success(result)
	else:
		source.append(receipt_id)
	_update_history_state()


func _on_editor_exit_requested() -> void:
	close(&"toolbar_exit")


func _on_editor_session_closing(reason: StringName) -> void:
	_cleanup_before_restore(reason)


func _on_editor_session_closed(reason: StringName) -> void:
	if not _preclose_complete:
		_cleanup_before_restore(reason)
	_finish_close(reason)


func _on_editor_ground_focus_changed(world_position: Vector3) -> void:
	_set_streaming_focus(world_position)


func _on_editor_tool_operation_requested(operation: ShWorldEditorOperation) -> void:
	submit_tool_operation(operation)


func _on_lighting_hour_changed(hour: float) -> void:
	set_lighting_preview_hour(hour)


func _on_lighting_playback_changed(playing: bool) -> void:
	set_lighting_preview_playing(playing)


func _connect_editor_signals(editor: ShWorldEditorSession) -> void:
	editor.exit_requested.connect(_on_editor_exit_requested)
	editor.session_closing.connect(_on_editor_session_closing)
	editor.session_closed.connect(_on_editor_session_closed)
	editor.ground_focus_changed.connect(_on_editor_ground_focus_changed)
	editor.tool_operation_requested.connect(_on_editor_tool_operation_requested)
	editor.undo_requested.connect(_on_undo_requested)
	editor.redo_requested.connect(_on_redo_requested)
	editor.lighting_hour_changed.connect(_on_lighting_hour_changed)
	editor.lighting_playback_changed.connect(_on_lighting_playback_changed)


func _configure_options(options: ShWorldEditorSessionOptions) -> void:
	options.theme = _make_designer_theme()
	options.focus_query = _context.focus_query
	options.runner_position_query = _context.runner_position_query
	options.default_zoom_distance = 24.0
	options.return_button_label = "Return to Chibi"
	options.show_lighting_controls = true
	options.show_history_controls = true
	options.initial_lighting_hour = _preview_hour
	options.initial_lighting_playing = false
	options.start_in_touch_pan_mode = true
	var viewport := get_viewport()
	if viewport != null:
		var visible := viewport.get_visible_rect()
		var safe := SAFE_AREA_SCRIPT.view_bounds(viewport)
		options.safe_area_insets = Vector4(
			maxf(0.0, safe.position.x - visible.position.x),
			maxf(0.0, safe.position.y - visible.position.y),
			maxf(0.0, visible.end.x - safe.end.x),
			maxf(0.0, visible.end.y - safe.end.y)
		)


func _make_designer_theme() -> Theme:
	var theme := EDITOR_THEME.duplicate(true) as Theme
	if theme == null:
		return EDITOR_THEME
	theme.set_color("font_color", "Label", DESIGNER_LABEL_COLOR)
	theme.set_color("font_color", "Button", DESIGNER_LABEL_COLOR)
	theme.set_color("font_hover_color", "Button", DESIGNER_BUTTON_HOVER_COLOR)
	theme.set_color("font_pressed_color", "Button", DESIGNER_BUTTON_PRESSED_COLOR)
	theme.set_color("font_hover_pressed_color", "Button", DESIGNER_BUTTON_HOVER_COLOR)
	theme.set_color("font_disabled_color", "Button", DESIGNER_BUTTON_DISABLED_COLOR)
	theme.set_color("font_focus_color", "Button", DESIGNER_BUTTON_HOVER_COLOR)
	return theme


func _entry_denial_reason() -> String:
	if _context == null:
		return "Designer Mode is unavailable in this world."
	if not _context.entry_denial_reason.is_valid():
		return "Designer Mode is unavailable because world permissions are missing."
	return str(_context.entry_denial_reason.call())


func _active_session_denial_reason() -> String:
	if _context == null or not _context.has_required_scene_bindings():
		return "The authored world is changing."
	if not _context.active_denial_reason.is_valid():
		return "The active world permission check is unavailable."
	return str(_context.active_denial_reason.call())


func _can_write(action: StringName) -> bool:
	var reason := _write_denial_reason(action)
	_refresh_write_access(reason)
	if reason.is_empty():
		return true
	_report_failure(&"denied", reason)
	return false


func _write_denial_reason(action: StringName) -> String:
	var active_reason := _active_session_denial_reason()
	if not active_reason.is_empty():
		return active_reason
	if _context == null or _context.edit_port == null or _context.authority_context == null:
		return "This world is read-only."
	if not _context.write_denial_reason.is_valid():
		return "The world edit permission check is unavailable."
	return str(_context.write_denial_reason.call(action))


func _refresh_write_access(reason_override: String = "") -> void:
	if not is_instance_valid(_editor):
		return
	var reason := reason_override if not reason_override.is_empty() else _write_denial_reason(&"preview")
	_editor.set_write_access(reason.is_empty(), reason)


func _capture_sky_preview() -> void:
	_preview_hour = _context.sky.displayed_hour()
	_preview_phase = _displayed_moon_phase(_context.sky)
	_preview_playing = false
	_context.sky.begin_preview(_preview_hour, _preview_phase)


func _restore_sky_preview() -> void:
	if _context != null and is_instance_valid(_context.sky):
		_context.sky.end_preview()


func _displayed_moon_phase(sky: WorldSky) -> float:
	if not sky.follow_world_clock:
		return fposmod(sky.moon_phase, 1.0)
	var clock := get_node_or_null(^"/root/WorldClock") as WorldClockScript
	return fposmod(clock.presentation_moon_phase, 1.0) if clock != null else fposmod(sky.moon_phase, 1.0)


func _apply_lighting_preview() -> void:
	if is_instance_valid(_context.sky):
		_context.sky.begin_preview(_preview_hour, _preview_phase)
	if is_instance_valid(_editor):
		_editor.set_lighting_preview_state(_preview_hour, _preview_playing)


func _advance_lighting_preview(delta: float) -> void:
	if not _preview_playing or not is_finite(delta) or delta <= 0.0:
		return
	var clock := get_node_or_null(^"/root/WorldClock") as WorldClockScript
	var day_minutes := clock.day_length_minutes if clock != null else 16.0
	if day_minutes <= 0.0:
		return
	_preview_hour = fposmod(_preview_hour + delta * HOURS_PER_DAY / (day_minutes * 60.0), HOURS_PER_DAY)
	if is_instance_valid(_context.sky):
		_context.sky.begin_preview(_preview_hour, _preview_phase)
	if is_instance_valid(_editor):
		_editor.set_lighting_preview_state(_preview_hour, true)


func _claim_hud_and_runner_input() -> void:
	_call_no_args(_context.clear_gameplay_input)
	_call_world_modal(true)


func _cleanup_before_restore(reason: StringName) -> void:
	if _preclose_complete:
		return
	_preclose_complete = true
	_preview_playing = false
	_cancel_active_preview(&"session_closing")
	# Closing the session also invalidates an async Undo/Redo response, which
	# has no preview token for the tool's CANCEL envelope to target.
	if _edit_stage != &"":
		_edit_generation += 1
		_edit_stage = &""
	if _context == null:
		return
	# Restore runner interest before releasing its support lease or restoring input.
	_call_no_args(_context.restore_runner_streaming_focus)
	_release_runner_support_lease()
	_restore_sky_preview()
	if reason in [&"system_back", &"ui_cancel"]:
		_call_no_args(_context.guard_system_back)
	_call_no_args(_context.clear_gameplay_input)


func _finish_close(reason: StringName) -> void:
	var closing_editor := _editor
	if _context != null:
		# The addon emits session_closed after restoring camera, focus and mouse.
		_call_world_modal(false)
	_editor = null
	if is_instance_valid(closing_editor) and closing_editor.is_inside_tree():
		closing_editor.queue_free()
	set_process(false)
	_is_closing = false
	closed.emit(reason)


func _acquire_runner_support_lease() -> void:
	if _has_support_lease:
		return
	_support_lease = _context.retain_runner_support.call(_runner_position())
	_has_support_lease = true


func _release_runner_support_lease() -> void:
	if not _has_support_lease:
		return
	if _context != null and _context.release_runner_support.is_valid():
		_context.release_runner_support.call(_support_lease)
	_support_lease = null
	_has_support_lease = false


func _runner_position() -> Vector3:
	if _context == null or not _context.runner_position_query.is_valid():
		return Vector3.ZERO
	var position: Variant = _context.runner_position_query.call()
	return position if position is Vector3 else Vector3.ZERO


func _set_streaming_focus(position: Vector3) -> void:
	if _context != null and _context.set_streaming_focus.is_valid():
		_context.set_streaming_focus.call(position)


func _call_world_modal(active: bool) -> void:
	if _context != null and _context.set_world_modal.is_valid():
		_context.set_world_modal.call(active, active)


func _call_no_args(callback: Callable) -> void:
	if callback.is_valid():
		callback.call()


func _update_history_state() -> void:
	if is_instance_valid(_editor):
		_editor.set_history_state(not _undo_receipts.is_empty(), not _redo_receipts.is_empty(),
			"Undo world edit" if not _undo_receipts.is_empty() else "",
			"Redo world edit" if not _redo_receipts.is_empty() else "")


func _consume_edit_result(result: WorldDesignerEditResult) -> bool:
	if result == null:
		_report_failure(&"unavailable", "The authored-world edit service is unavailable.")
		return false
	if not result.succeeded:
		_report_failure(result.code, result.message)
		return false
	return true


func _report_success(result: WorldDesignerEditResult) -> void:
	var message := result.message
	if message.is_empty() and not result.affected_cells.is_empty():
		message = "World edit committed across %d cell(s)." % result.affected_cells.size()
	if message.is_empty():
		message = "World edit committed."
	_report_command_result(ShWorldEditorCommandResult.success(message, result.history_label))
	edit_result.emit(result)


func _report_failure(code: StringName, message: String) -> void:
	var result := WorldDesignerEditResult.failure(code, message)
	var result_code := ShWorldEditorCommandResult.Code.UNAVAILABLE
	match code:
		&"denied":
			result_code = ShWorldEditorCommandResult.Code.DENIED
		&"stale":
			result_code = ShWorldEditorCommandResult.Code.STALE
		&"cancelled":
			result_code = ShWorldEditorCommandResult.Code.CANCELLED
	_report_command_result(ShWorldEditorCommandResult.failure(result_code, message))
	edit_result.emit(result)


func _report_command_result(result: ShWorldEditorCommandResult) -> void:
	if is_instance_valid(_editor):
		_editor.report_command_result(result)
