class_name ShWorldEditorTool
extends RefCounted
## Base lifecycle for injected authoring tools. Subclasses override the
## underscored hooks and request opaque operations through `request_operation`.

signal operation_requested(operation: ShWorldEditorOperation)
signal preview_active_changed(active: bool)
signal status_changed(message: String)

var _active: bool = false
var _preview_active: bool = false
var _preview_payload: Variant = null
var _context: ShWorldEditorToolContext


func is_active() -> bool:
	return _active


func has_preview() -> bool:
	return _preview_active


func activate(context: ShWorldEditorToolContext) -> bool:
	if _active or context == null or not is_instance_valid(context.camera):
		return false
	_context = context
	_active = true
	_on_activate(context)
	return true


func handle_pointer(intent: ShWorldEditorPointerIntent) -> void:
	if _active and intent != null:
		_on_pointer_intent(intent)


## Let an active world tool claim a wheel gesture before the camera zooms.
func handle_wheel(screen_position: Vector2, steps: int) -> bool:
	if not _active or not screen_position.is_finite() or steps == 0:
		return false
	return _on_wheel_intent(screen_position, steps)


func cancel(reason: StringName) -> void:
	if not _active:
		return
	if _preview_active:
		request_operation(ShWorldEditorOperation.cancel(_preview_payload, reason))
	_set_preview_active(false)
	_on_cancel(reason)


func deactivate() -> void:
	if not _active:
		return
	cancel(&"tool_changed")
	_on_deactivate()
	_active = false
	_context = null


func request_operation(operation: ShWorldEditorOperation) -> bool:
	if not _active or operation == null:
		return false
	match operation.kind:
		ShWorldEditorOperation.Kind.PREVIEW:
			_preview_payload = operation.payload
			_set_preview_active(true)
		ShWorldEditorOperation.Kind.APPLY, ShWorldEditorOperation.Kind.CANCEL:
			_preview_payload = null
			_set_preview_active(false)
	operation_requested.emit(operation)
	return true


func resolve_operation_result(result: ShWorldEditorCommandResult) -> void:
	if result == null or result.succeeded:
		return
	_preview_payload = null
	_set_preview_active(false)


func report_status(message: String) -> void:
	status_changed.emit(message)


func _set_preview_active(active: bool) -> void:
	if _preview_active == active:
		return
	_preview_active = active
	preview_active_changed.emit(active)


func _on_activate(_context: ShWorldEditorToolContext) -> void:
	pass


func _on_pointer_intent(_intent: ShWorldEditorPointerIntent) -> void:
	pass


func _on_wheel_intent(_screen_position: Vector2, _steps: int) -> bool:
	return false


func _on_cancel(_reason: StringName) -> void:
	pass


func _on_deactivate() -> void:
	pass
