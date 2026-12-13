extends "res://tests/sandboxed_test.gd"

const ToolScript := preload("res://features/world_editor/world_designer_placement_tool.gd")
const ContextScript := preload("res://addons/sh_world_editor/types/sh_world_editor_tool_context.gd")
const FocusResultScript := preload("res://addons/sh_world_editor/types/sh_world_editor_focus_result.gd")
const PointerIntentScript := preload("res://addons/sh_world_editor/types/sh_world_editor_pointer_intent.gd")
const PlacementOperationScript := preload("res://addons/sh_placement/types/sh_placement_operation.gd")
const EditorOperationScript := preload("res://addons/sh_world_editor/types/sh_world_editor_operation.gd")

var _checks := 0
var _failures := 0
var _focus_misses := true
var _selection_events := 0
var _operations: Array[ShWorldEditorOperation] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	var tool := ToolScript.new() as WorldDesignerPlacementTool
	tool.selection_query = Callable(self, "_placement_at")
	tool.selection_changed.connect(_on_selection_changed)
	tool.operation_requested.connect(_on_operation_requested)
	var context := ContextScript.new(camera, root, Callable(self, "_focus_at"))
	_check(tool.activate(context), "placement tool activates with a typed focus callback")

	tool.handle_pointer(_intent(PointerIntentScript.Phase.PRESS, -1, Vector2(100.0, 100.0)))
	_check(tool.selected_ids() == [StringName("placement-mouse")]
		and tool.context_anchor() == Vector3(0.0, 2.0, 0.0),
		"a mouse selection uses its placement proxy even when the ground ray misses")
	tool.handle_pointer(_intent(PointerIntentScript.Phase.RELEASE, -1, Vector2(100.0, 100.0)))
	_check(_selection_events >= 3, "mouse release completes selection and publishes its bubble anchor")
	_check(_operations.is_empty(), "a placement click does not start a world edit")

	_focus_misses = false
	tool.handle_pointer(_intent(PointerIntentScript.Phase.PRESS, -1, Vector2(100.0, 100.0)))
	tool.handle_pointer(_intent(PointerIntentScript.Phase.MOVE, -1, Vector2(130.0, 100.0)))
	tool.handle_pointer(_intent(PointerIntentScript.Phase.RELEASE, -1, Vector2(130.0, 100.0)))
	_check(_operations.size() == 1, "desktop mouse drag completes on pointer ID -1")
	if not _operations.is_empty():
		var submitted := _operations[0]
		var payload := submitted.payload as ShPlacementOperation
		_check(submitted.kind == ShWorldEditorOperation.Kind.PREVIEW
			and payload != null and payload.kind == ShPlacementOperation.Kind.TRANSFORM,
			"mouse drag sends one typed group transform preview")

	tool.deactivate()
	camera.queue_free()
	print("Placement mouse pointer: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _intent(phase: int, pointer_id: int, position: Vector2) -> ShWorldEditorPointerIntent:
	return PointerIntentScript.new(phase, ShWorldEditorPointerIntent.Source.MOUSE,
		pointer_id, position)


func _placement_at(_position: Vector2) -> Dictionary:
	return {
		"placement_id": &"placement-mouse",
		"world_position": Vector3(0.0, 2.0, 0.0),
	}


func _focus_at(position: Vector2) -> ShWorldEditorFocusResult:
	if _focus_misses:
		return FocusResultScript.miss("test terrain miss")
	return FocusResultScript.hit(Vector3(position.x * 0.1, 0.0, position.y * 0.1))


func _on_selection_changed(_placement_ids: Array, _anchor: Vector3) -> void:
	_selection_events += 1


func _on_operation_requested(operation: ShWorldEditorOperation) -> void:
	_operations.append(operation)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
