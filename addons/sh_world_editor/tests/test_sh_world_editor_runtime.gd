extends "res://tests/sandboxed_test.gd"
## Scene-level and input lifecycle coverage for a clean copy of sh_world_editor.

class PreviewTool extends ShWorldEditorTool:
	var pointer_phases: Array[int] = []
	var wheel_calls: Array[Dictionary] = []
	var consumes_wheel := false

	func _on_pointer_intent(intent: ShWorldEditorPointerIntent) -> void:
		pointer_phases.append(intent.phase)
		if intent.phase == ShWorldEditorPointerIntent.Phase.PRESS:
			request_operation(ShWorldEditorOperation.preview("touch-token"))
		elif intent.phase == ShWorldEditorPointerIntent.Phase.RELEASE and has_preview():
			request_operation(ShWorldEditorOperation.apply("touch-token"))

	func _on_wheel_intent(screen_position: Vector2, steps: int) -> bool:
		wheel_calls.append({"position": screen_position, "steps": steps})
		return consumes_wheel


var _failures: int = 0
var _focus_status: int = ShWorldEditorFocusResult.Status.HIT
var _focus_positions: Array[Vector2] = []
var _runner_position := Vector3(145.25, 8.4, -12.5)
var _operations: Array[ShWorldEditorOperation] = []
var _ground_focus_events: Array[Vector3] = []
var _undo_requests: int = 0
var _light_hours: Array[float] = []
var _light_playback: Array[bool] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var previous_camera := Camera3D.new()
	root.add_child(previous_camera)
	previous_camera.make_current()
	var original_mouse_mode := Input.mouse_mode
	var original_quit_on_go_back := quit_on_go_back
	var options := ShWorldEditorSessionOptions.new()
	options.focus_query = Callable(self, "_focus_query")
	options.runner_position_query = Callable(self, "_runner_position_query")
	options.start_in_touch_pan_mode = false
	options.initial_lighting_hour = 6.5
	options.initial_lighting_playing = false
	var packed := load("res://addons/sh_world_editor/sh_world_editor_session.tscn") as PackedScene
	_check(packed != null, "packed session scene loads without project content")
	if packed == null:
		quit(1)
		return
	var host := Node3D.new()
	host.position = Vector3(900.0, 4.0, -500.0)
	root.add_child(host)
	var session := packed.instantiate() as ShWorldEditorSession
	_check(session.configure(options), "configure accepts host callbacks before tree entry")
	host.add_child(session)
	await process_frame
	session.ground_focus_changed.connect(func(position: Vector3) -> void: _ground_focus_events.append(position))
	session.tool_operation_requested.connect(func(operation: ShWorldEditorOperation) -> void: _operations.append(operation))
	session.undo_requested.connect(func() -> void: _undo_requests += 1)
	session.lighting_hour_changed.connect(func(hour: float) -> void: _light_hours.append(hour))
	session.lighting_playback_changed.connect(func(playing: bool) -> void: _light_playback.append(playing))
	_check(session.begin(), "begin opens the session once")
	_check(session.is_open and session.camera.current, "session uses its scene-scoped camera")
	_check(quit_on_go_back == false, "session disables SceneTree auto-quit while active")
	_check(session.get_node("CameraRig").global_position.is_equal_approx(_runner_position),
		"camera pivot starts at the host player position despite a transformed parent")
	_check(_light_hours == [6.5] and _light_playback == [false],
		"begin emits local lighting preview intents without writing simulation time")
	_check(is_equal_approx(session.toolbar.lighting_slider.value, 6.5),
		"toolbar starts with the configured preview hour")
	await process_frame

	var rig := session.get_node("CameraRig") as ShWorldEditorCameraRig
	var focus := rig.focus_point
	var center := root.get_visible_rect().size * 0.5
	var ray_origin := session.camera.project_ray_origin(center)
	var ray_direction := session.camera.project_ray_normal(center)
	var ray_distance := (focus.y - ray_origin.y) / ray_direction.y
	_check(ray_distance >= 0.0 and (ray_origin + ray_direction * ray_distance).is_equal_approx(focus),
		"camera centre ray hits its focus pivot")
	var starting_yaw := rig.yaw_degrees
	var starting_elevation := rig.elevation_degrees
	rig.orbit_by_pixels(Vector2(32.0, 5000.0))
	_check(not is_equal_approx(rig.yaw_degrees, starting_yaw)
		and rig.elevation_degrees <= ShWorldEditorCameraRig.DEFAULT_ELEVATION_MAX,
		"desktop orbit changes yaw and clamps tilt")
	var orbit_elevation := rig.elevation_degrees
	session.toggle_top_view()
	_check(rig.is_top_view() and is_equal_approx(rig.elevation_degrees,
		ShWorldEditorCameraRig.TOP_VIEW_ELEVATION), "top view has a near-vertical centre ray")
	session.toggle_top_view()
	_check(not rig.is_top_view() and is_equal_approx(rig.elevation_degrees, orbit_elevation),
		"top view toggles back to the previous orbit")

	var host_focus := Vector3(-64.0, 2.0, 128.0)
	var hit := session.focus_at_screen_position(Vector2(17.0, 39.0))
	_check(hit.status == ShWorldEditorFocusResult.Status.HIT
		and _focus_positions.back() == Vector2(17.0, 39.0),
		"focus callback receives the requested pointer coordinate")
	_check(rig.focus_point == host_focus and _ground_focus_events.back() == host_focus,
		"ready focus moves the camera and emits a raw streaming pivot")
	_focus_status = ShWorldEditorFocusResult.Status.NOT_READY
	var previous_focus := rig.focus_point
	var not_ready := session.focus_at_screen_position(Vector2(28.0, 64.0))
	_check(not_ready.status == ShWorldEditorFocusResult.Status.NOT_READY and rig.focus_point == previous_focus,
		"not-ready focus leaves camera and streaming pivot unchanged")
	_focus_status = ShWorldEditorFocusResult.Status.MISS
	var miss := session.focus_at_screen_position(Vector2(2.0, 4.0))
	_check(miss.status == ShWorldEditorFocusResult.Status.MISS and rig.focus_point == previous_focus,
		"miss focus leaves camera and streaming pivot unchanged")
	_focus_status = ShWorldEditorFocusResult.Status.HIT
	_check(session.return_to_runner() and rig.focus_point == _runner_position,
		"Return to Player focuses the current actor without moving it")
	_check(session.toolbar.return_button.text == "Return to Player",
		"generic addon label avoids a game-specific term")

	session.set_history_state(true, false, "Place marker", "")
	session.toolbar.undo_button.emit_signal("pressed")
	_check(_undo_requests == 1 and not session.toolbar.undo_button.disabled
		and session.toolbar.redo_button.disabled,
		"default toolbar sends host-owned undo requests and reflects availability")
	var focus_query_count := _focus_positions.size()
	var focus_button_position := session.toolbar.focus_button.get_global_rect().get_center()
	root.push_input(_touch(30, focus_button_position, true), true)
	root.push_input(_touch(30, focus_button_position, false), true)
	await process_frame
	_check(_focus_positions.size() == focus_query_count + 1,
		"native screen touch reaches the default toolbar Focus button")
	var before_native_slider := session.toolbar.lighting_slider.value
	var slider_rect := session.toolbar.lighting_slider.get_global_rect()
	var slider_start := Vector2(slider_rect.position.x + 4.0, slider_rect.get_center().y)
	var slider_end := Vector2(slider_rect.end.x - 4.0, slider_rect.get_center().y)
	root.push_input(_touch(31, slider_start, true), true)
	root.push_input(_drag(31, slider_end, slider_end - slider_start), true)
	root.push_input(_touch(31, slider_end, false), true)
	await process_frame
	_check(session.toolbar.lighting_slider.value > before_native_slider,
		"native touch drag and release reach the default lighting slider")
	session.toolbar.lighting_slider.value = 19.25
	_check(is_equal_approx(_light_hours.back(), 19.25)
		and session.toolbar.lighting_hour_label.text == "19:15",
		"daylight slider emits a preview hour and displays HH:MM")
	session.toolbar.lighting_play_button.set_pressed_no_signal(true)
	session.toolbar.lighting_play_button.emit_signal("toggled", true)
	_check(_light_playback.back(), "lighting play control emits a local playback intent")
	session.toolbar.pan_button.set_pressed_no_signal(true)
	session.toolbar.pan_button.emit_signal("toggled", true)
	_check(session.toolbar.pan_button.button_pressed, "touch Pan control exposes its active state")
	session.toolbar.pan_button.set_pressed_no_signal(false)
	session.toolbar.pan_button.emit_signal("toggled", false)

	var denied_tool := PreviewTool.new()
	_check(not session.set_active_tool(denied_tool), "read-only session refuses an injected edit tool")
	session.set_write_access(true)
	session.report_command_result(ShWorldEditorCommandResult.failure(
		ShWorldEditorCommandResult.Code.STALE, "This preview expired."))
	session.set_write_access(true)
	session.set_history_state(true, false, "Move marker", "")
	_check(session.toolbar.status_label.text == "This preview expired.",
		"unchanged write access and history refresh preserve the command feedback")
	var tool := PreviewTool.new()
	_check(session.set_active_tool(tool), "host-authorised session activates the injected tool")
	var overlay_button := Button.new()
	overlay_button.text = "Placement Bubble"
	# Keep this sample away from the center world gesture and the later camera
	# navigation positions so it tests UI routing without masking those inputs.
	overlay_button.position = Vector2(950.0, 300.0)
	overlay_button.size = Vector2(210.0, 72.0)
	var overlay_presses := [0]
	overlay_button.pressed.connect(func() -> void: overlay_presses[0] += 1)
	_check(session.add_overlay_control(overlay_button),
		"session attaches and registers a game-owned interactive overlay")
	tool.consumes_wheel = true
	var claimed_wheel := InputEventMouseButton.new()
	claimed_wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	claimed_wheel.pressed = true
	claimed_wheel.position = Vector2(640.0, 360.0)
	var zoom_before_claimed_wheel := rig.distance
	session._input(claimed_wheel)
	_check(tool.wheel_calls.size() == 1 and tool.wheel_calls[0].steps == 1
		and is_equal_approx(rig.distance, zoom_before_claimed_wheel),
		"active tools can consume wheel input at a world position")
	tool.consumes_wheel = false
	claimed_wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	session._input(claimed_wheel)
	_check(tool.wheel_calls.size() == 2 and tool.wheel_calls[1].steps == -1
		and not is_equal_approx(rig.distance, zoom_before_claimed_wheel),
		"unclaimed wheel input keeps its camera zoom behavior")
	var zoom_before_overlay_wheel := rig.distance
	var overlay_wheel := InputEventMouseButton.new()
	overlay_wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	overlay_wheel.pressed = true
	overlay_wheel.position = overlay_button.get_global_rect().get_center()
	session._input(overlay_wheel)
	_check(is_equal_approx(rig.distance, zoom_before_overlay_wheel),
		"wheel input over a registered overlay does not zoom the camera")
	var pointer_phases_before_overlay := tool.pointer_phases.size()
	var overlay_center := overlay_button.get_global_rect().get_center()
	root.push_input(_touch(33, overlay_center, true), true)
	root.push_input(_touch(33, overlay_center, false), true)
	await process_frame
	_check(overlay_presses[0] == 1 and tool.pointer_phases.size() == pointer_phases_before_overlay,
		"native touch activates the overlay without forwarding a world-tool pointer")
	var fake_touch := _touch(32, focus_button_position, true, -1)
	root.push_input(fake_touch, true)
	root.push_input(_touch(32, focus_button_position, false, -1), true)
	await process_frame
	_check(session._touches.is_empty() and _focus_positions.size() == focus_query_count + 1,
		"emulated touch marker is consumed instead of duplicating a toolbar action")

	# Starting on a toolbar control is left to the GUI. A second finger there
	# still cancels the active world preview before the toolbar receives it.
	var focus_center := session.toolbar.focus_button.get_global_rect().get_center()
	root.push_input(_touch(0, Vector2(640.0, 360.0), true), true)
	_check(tool.pointer_phases == [ShWorldEditorPointerIntent.Phase.PRESS]
		and _operations.size() == 1
		and _operations[0].kind == ShWorldEditorOperation.Kind.PREVIEW,
		"first viewport touch begins one preview")
	root.push_input(_touch(1, focus_center, true), true)
	_check(not tool.has_preview() and _operations.size() == 2
		and _operations[1].kind == ShWorldEditorOperation.Kind.CANCEL
		and _operations[1].payload == "touch-token",
		"second contact over toolbar immediately cancels the active preview token")
	var phases_after_cancel := tool.pointer_phases.size()
	session._input(_touch(2, Vector2(1000.0, 600.0), true))
	_check(tool.pointer_phases.size() == phases_after_cancel and session._touch_tool_pointer_id == -1,
		"third contact cannot acquire or reassign tool capture")
	root.push_input(_touch(1, focus_center, false), true)
	session._input(_touch(2, Vector2(1000.0, 600.0), false))
	root.push_input(_touch(0, Vector2(640.0, 360.0), false), true)
	_check(session._touches.is_empty() and not session._touch_multitouch_active,
		"reverse-order releases clear all captured fingers")
	session._input(_touch(3, Vector2(640.0, 360.0), true))
	session._input(_touch(3, Vector2(640.0, 360.0), false))
	_check(tool.pointer_phases.size() == phases_after_cancel + 2
		and tool.pointer_phases[-1] == ShWorldEditorPointerIntent.Phase.RELEASE
		and _operations.back().kind == ShWorldEditorOperation.Kind.APPLY,
		"a fresh touch after all fingers lift can finish one apply on release")

	# A separate navigation gesture changes focus, distance, and orbit with two
	# native contacts. The third-finger test above remains isolated from this.
	session.set_active_tool(null)
	session.set_write_access(false)
	session.toolbar.pan_button.emit_signal("toggled", true)
	var nav_start_focus := rig.focus_point
	var nav_start_distance := rig.distance
	var nav_start_yaw := rig.yaw_degrees
	var nav_center := root.get_visible_rect().size * 0.5
	session._input(_touch(10, nav_center + Vector2(-80.0, 0.0), true))
	session._input(_touch(11, nav_center + Vector2(80.0, 0.0), true))
	session._input(_drag(11, nav_center + Vector2(150.0, 100.0)))
	_check(rig.distance < nav_start_distance and not is_equal_approx(rig.yaw_degrees, nav_start_yaw)
		and not rig.focus_point.is_equal_approx(nav_start_focus),
		"two-finger navigation pans, pinches, and twists the camera")
	session._input(_touch(10, nav_center + Vector2(-80.0, 0.0), false))
	var focus_before_survivor_pan := rig.focus_point
	session._input(_drag(11, nav_center + Vector2(20.0, 110.0)))
	var focus_after_survivor_pan := rig.focus_point
	session._input(_touch(11, nav_center + Vector2(20.0, 110.0), false))
	_check(not focus_before_survivor_pan.is_equal_approx(focus_after_survivor_pan),
		"a surviving finger can finish camera navigation but not restart a tool")

	var close_reasons: Array[StringName] = []
	session.session_closing.connect(func(reason: StringName) -> void: close_reasons.append(reason))
	session._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(not session.is_open and close_reasons == [&"system_back"],
		"native system Back closes through the pre-restore signal")
	_check(previous_camera.current, "close restores the camera that was current before entry")
	_check(Input.mouse_mode == original_mouse_mode, "close restores mouse capture mode")
	_check(quit_on_go_back == false, "Back restoration waits until the request finishes")
	await process_frame
	_check(quit_on_go_back == original_quit_on_go_back,
		"Back restores the prior SceneTree policy after the event")
	previous_camera.queue_free()
	host.queue_free()
	await process_frame
	print("=== SH_WORLD_EDITOR RUNTIME: %d failures ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _focus_query(position: Vector2) -> ShWorldEditorFocusResult:
	_focus_positions.append(position)
	match _focus_status:
		ShWorldEditorFocusResult.Status.HIT:
			return ShWorldEditorFocusResult.hit(Vector3(-64.0, 2.0, 128.0))
		ShWorldEditorFocusResult.Status.NOT_READY:
			return ShWorldEditorFocusResult.not_ready("Loading test cell.")
		_:
			return ShWorldEditorFocusResult.miss("No test cell.")


func _runner_position_query() -> Vector3:
	return _runner_position


func _touch(index: int, position: Vector2, pressed: bool, device: int = 0) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.device = device
	event.index = index
	event.position = position
	event.pressed = pressed
	return event


func _drag(index: int, position: Vector2, relative: Vector2 = Vector2.ZERO) -> InputEventScreenDrag:
	var event := InputEventScreenDrag.new()
	event.device = 0
	event.index = index
	event.position = position
	event.relative = relative
	return event


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
	else:
		print("PASS: " + description)
