extends SceneTree
## Minimal standalone session and injected test tool. No game autoloads or
## project content are needed.

class PreviewTool extends ShWorldEditorTool:
	var pointer_phases: Array[int] = []

	func begin_preview(payload: Variant) -> void:
		request_operation(ShWorldEditorOperation.preview(payload))

	func apply_preview(payload: Variant) -> void:
		if has_preview():
			request_operation(ShWorldEditorOperation.apply(payload))

	func _on_pointer_intent(intent: ShWorldEditorPointerIntent) -> void:
		pointer_phases.append(intent.phase)
		if intent.phase == ShWorldEditorPointerIntent.Phase.PRESS:
			begin_preview("example-preview")
		elif intent.phase == ShWorldEditorPointerIntent.Phase.RELEASE:
			apply_preview("example-apply")


var _operation_kinds: Array[int] = []
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var previous_camera := Camera3D.new()
	root.add_child(previous_camera)
	previous_camera.make_current()
	var options := ShWorldEditorSessionOptions.new()
	options.runner_position_query = Callable(self, "_runner_position")
	options.focus_query = Callable(self, "_focus_query")
	options.start_in_touch_pan_mode = false
	var session_scene := load("res://addons/sh_world_editor/sh_world_editor_session.tscn") as PackedScene
	_expect(session_scene != null, "the portable session scene loads")
	if session_scene == null:
		quit(1)
		return
	var session := session_scene.instantiate() as ShWorldEditorSession
	var host := Node3D.new()
	host.position = Vector3(900.0, 4.0, -500.0)
	root.add_child(host)
	session.configure(options)
	host.add_child(session)
	await process_frame
	session.tool_operation_requested.connect(_record_operation)
	_expect(session.begin(), "session begins")
	_expect(session.camera.current, "session owns its editor camera while open")
	_expect(session.get_node("CameraRig").global_position.is_equal_approx(_runner_position()),
		"session opens on the host-supplied player position in world space")
	session.set_write_access(true)
	var tool := PreviewTool.new()
	_expect(session.set_active_tool(tool), "host injects a test-only tool")
	tool.begin_preview("example-preview")
	_expect(_operation_kinds == [ShWorldEditorOperation.Kind.PREVIEW],
		"preview request crosses the typed host boundary")
	session.report_command_result(ShWorldEditorCommandResult.success("Preview ready", "Place test marker"))
	tool.apply_preview("example-apply")
	_expect(_operation_kinds.size() == 2 and _operation_kinds[1] == ShWorldEditorOperation.Kind.APPLY,
		"apply request is separate from preview")
	session.report_command_result(ShWorldEditorCommandResult.success("Committed", "Place test marker"))
	session.set_history_state(true, false, "Place test marker", "")
	_expect(not session.toolbar.undo_button.disabled and session.toolbar.redo_button.disabled,
		"history availability controls the default toolbar")
	_expect(session.focus_at_screen_position(Vector2(123.0, 45.0)).status == ShWorldEditorFocusResult.Status.HIT,
		"host focus callback returns a ready typed result")
	session.set_lighting_preview_state(18.25, true)
	_expect(is_equal_approx(session.toolbar.lighting_slider.value, 18.25)
		and session.toolbar.lighting_play_button.button_pressed,
		"lighting controls accept a host-provided initial state")
	session.close(&"example")
	_expect(previous_camera.current, "close restores the camera that was current before entry")
	previous_camera.queue_free()
	host.queue_free()
	await process_frame
	print("=== SH_WORLD_EDITOR EXAMPLE: %d failures ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _record_operation(operation: ShWorldEditorOperation) -> void:
	_operation_kinds.append(operation.kind)
	print("OPERATION %s" % ShWorldEditorOperation.Kind.keys()[operation.kind])


func _runner_position() -> Vector3:
	return Vector3(145.25, 8.4, -12.5)


func _focus_query(screen_position: Vector2) -> ShWorldEditorFocusResult:
	return ShWorldEditorFocusResult.hit(Vector3(screen_position.x, 3.0, screen_position.y))


func _expect(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
	else:
		print("PASS: " + description)
