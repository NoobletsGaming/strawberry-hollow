extends "res://tests/sandboxed_test.gd"
## Covers water pointer capture, grouped wheel edits, and shared tool switching.

const SessionScene := preload("res://addons/sh_world_editor/sh_world_editor_session.tscn")
const WaterToolScript := preload("res://features/world_editor/world_designer_water_tool.gd")
const WaterRuntimeScript := preload("res://features/water/authoring/authored_terrain_water_runtime.gd")
const WaterModel := preload("res://addons/sh_water/water_model.gd")
const Pointer := preload("res://addons/sh_world_editor/types/sh_world_editor_pointer_intent.gd")
const FocusResult := preload("res://addons/sh_world_editor/types/sh_world_editor_focus_result.gd")
const Operation := preload("res://addons/sh_world_editor/types/sh_world_editor_operation.gd")

class PlacementTool extends ShWorldEditorTool:
	pass


var _checks := 0
var _failures := 0
var _operations: Array[ShWorldEditorOperation] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(844, 390)
	var owner := Node3D.new()
	root.add_child(owner)
	var session := SessionScene.instantiate() as ShWorldEditorSession
	var options := ShWorldEditorSessionOptions.new()
	options.focus_query = Callable(self, "_focus_query")
	options.start_in_touch_pan_mode = false
	_check(session.configure(options), "the shared editor accepts a terrain focus callback")
	owner.add_child(session)
	await process_frame
	session.tool_operation_requested.connect(_on_tool_operation)
	session.set_write_access(true)
	_check(session.begin(), "the shared editor starts for water input")

	var runtime := WaterRuntimeScript.new() as AuthoredTerrainWaterRuntime
	owner.add_child(runtime)
	await process_frame
	var snapshot := _water_snapshot()
	_check(runtime.configure_snapshot(snapshot), "the runtime builds its persisted wet sample map")
	var wet := runtime.sample_surface(Vector2(20.0, 20.0))
	var body := runtime.body()
	_check(wet.ok and wet.data.wet and is_instance_valid(body)
		and is_equal_approx(body.get_surface_height_at(Vector3(20.0, 0.0, 20.0)), 0.5),
		"swimmer query and renderer-facing body use the same authored waterline")

	var water_tool := WaterToolScript.new() as WorldDesignerWaterTool
	water_tool.set_runtime(runtime)
	var placement_tool := PlacementTool.new()
	_check(session.set_active_tool(water_tool), "select the Water tool")
	water_tool.set_operation(WaterModel.FILL)
	water_tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 0, Vector2(20.0, 20.0)))
	water_tool.handle_pointer(_pointer(Pointer.Phase.MOVE, 0, Vector2(22.0, 20.0)))
	_check(_operations.is_empty(), "dragging a held water action does no per-frame planning")
	water_tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 0, Vector2(22.0, 20.0)))
	_check(_operations.size() == 2 and _operations[0].kind == Operation.Kind.PREVIEW
		and _operations[1].kind == Operation.Kind.APPLY,
		"one pointer release queues exactly one preview and one Apply")

	water_tool.set_operation(WaterModel.RAISE)
	var wheel_before := _operations.size()
	_check(water_tool.handle_wheel(Vector2(20.0, 20.0), 1)
		and water_tool.handle_wheel(Vector2(20.0, 20.0), 1)
		and water_tool.handle_wheel(Vector2(20.0, 20.0), 1),
		"the water tool claims wheel input only over a wet surface")
	await create_timer(WaterToolScript.WHEEL_DEBOUNCE_SEC + 0.1).timeout
	_check(_operations.size() == wheel_before + 2
		and _operations[wheel_before].kind == Operation.Kind.PREVIEW
		and _operations[wheel_before + 1].kind == Operation.Kind.APPLY,
		"a wheel burst settles as one undoable basin edit")
	var outside_wheel_count := _operations.size()
	_check(not water_tool.handle_wheel(Vector2(40.0, 40.0), 1)
		and _operations.size() == outside_wheel_count,
		"wheel input over dry ground stays available to camera zoom")

	water_tool.set_operation(WaterModel.FILL)
	water_tool.handle_pointer(_pointer(Pointer.Phase.PRESS, 1, Vector2(18.0, 20.0)))
	var switch_count := _operations.size()
	_check(session.set_active_tool(placement_tool),
		"switch to Placement during an unfinished Water pointer capture")
	water_tool.handle_pointer(_pointer(Pointer.Phase.RELEASE, 1, Vector2(18.0, 20.0)))
	_check(_operations.size() == switch_count and not water_tool.is_active()
		and placement_tool.is_active(),
		"switching away cancels a captured pointer before it can submit a stroke")
	_check(session.set_active_tool(water_tool)
		and water_tool.is_active(), "Water can be selected again from Placement")

	session.close(&"test_complete")
	owner.queue_free()
	await process_frame
	print("=== WATER TOOL INTERACTION: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _water_snapshot() -> Dictionary:
	var heights: Array[float] = []
	heights.resize(WaterModel.SAMPLE_COUNT)
	heights.fill(0.0)
	var volumes: Array[float] = []
	volumes.resize(WaterModel.SAMPLE_COUNT)
	volumes.fill(0.0)
	volumes[20 * WaterModel.REGION_SIZE + 20] = 0.5
	return {"manifest": {}, "chunks": {Vector2i.ZERO: {
		"cell": [0, 0], "height_samples_m": heights,
		"water_volume_samples_m3": volumes, "placements": [],
	}}}


func _focus_query(position: Vector2) -> ShWorldEditorFocusResult:
	return FocusResult.hit(Vector3(position.x, 0.0, position.y))


func _pointer(phase: int, pointer_id: int, position: Vector2) -> ShWorldEditorPointerIntent:
	return Pointer.new(phase, Pointer.Source.TOUCH, pointer_id, position)


func _on_tool_operation(operation: ShWorldEditorOperation) -> void:
	_operations.append(operation)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		printerr("FAIL: ", description)
