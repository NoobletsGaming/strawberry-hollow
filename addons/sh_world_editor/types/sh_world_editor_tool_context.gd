class_name ShWorldEditorToolContext
extends RefCounted
## Small scene-scoped view supplied to an injected tool.

var camera: Camera3D
var viewport: Viewport
var focus_query: Callable


func _init(value_camera: Camera3D, value_viewport: Viewport,
		value_focus_query: Callable) -> void:
	camera = value_camera
	viewport = value_viewport
	focus_query = value_focus_query


func focus_at(position: Vector2) -> ShWorldEditorFocusResult:
	if not focus_query.is_valid():
		return ShWorldEditorFocusResult.miss()
	var result: Variant = focus_query.call(position)
	if result is ShWorldEditorFocusResult:
		return result
	return ShWorldEditorFocusResult.miss("The host focus callback returned an unsupported value.")
