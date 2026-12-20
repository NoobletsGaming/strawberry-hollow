class_name ShWorldEditorSession
extends Node3D
## Scene-scoped runtime editor shell. The host owns policy, streaming, command
## authority, and durable state; this session owns only camera and input state.

signal focus_requested
signal ground_focus_changed(world_position: Vector3)
signal top_view_changed(is_top_view: bool)
signal return_to_runner_requested
signal pan_mode_changed(enabled: bool)
signal undo_requested
signal redo_requested
signal lighting_hour_changed(hour: float)
signal lighting_playback_changed(playing: bool)
signal exit_requested
signal tool_operation_requested(operation: ShWorldEditorOperation)
signal tool_cancelled(reason: StringName)
signal session_started
signal session_closing(reason: StringName)
signal session_closed(reason: StringName)

const VERSION := "0.2.0"
const DEFAULT_TOOLBAR_SCENE := preload("res://addons/sh_world_editor/sh_world_editor_toolbar.tscn")
const MOUSE_POINTER_ID := -1
const TOUCH_POINTER_ID_SCALE := 65536

var camera: Camera3D:
	get:
		return _camera

var toolbar: ShWorldEditorToolbar:
	get:
		return _toolbar

var is_open: bool:
	get:
		return _begun and not _closed

var _options: ShWorldEditorSessionOptions = ShWorldEditorSessionOptions.new()
var _camera_rig: ShWorldEditorCameraRig
var _camera: Camera3D
var _canvas_layer: CanvasLayer
var _toolbar: ShWorldEditorToolbar
var _active_tool: ShWorldEditorTool
var _interactive_controls: Dictionary = {}
var _begun: bool = false
var _closing: bool = false
var _closed: bool = false
var _write_access: bool = false
var _write_reason: String = "Read-only session."
var _can_undo: bool = false
var _can_redo: bool = false
var _undo_label: String = ""
var _redo_label: String = ""
var _touch_pan_mode: bool = true
var _lighting_hour: float = 12.0
var _lighting_playing: bool = false
var _previous_camera: Camera3D
var _previous_focus_owner: Control
var _previous_mouse_mode: int = Input.MOUSE_MODE_VISIBLE
var _previous_quit_on_go_back: bool = true
var _owns_back_policy: bool = false
var _defer_back_policy_restore: bool = false

var _touches: Dictionary = {}
var _touch_started_on_ui: Dictionary = {}
var _touch_tool_pointer_id: int = -1
var _single_touch_pan_pointer_id: int = -1
var _touch_multitouch_active: bool = false
var _tool_rearm_after_touches: bool = false
var _mouse_captures: Dictionary = {}
var _touch_gui_pointer_id: int = -1
var _touch_gui_position: Vector2 = Vector2.ZERO
var _forwarding_touch_gui_event: bool = false


func _ready() -> void:
	_ensure_scene_children()
	_connect_rig()
	_install_toolbar()


func _exit_tree() -> void:
	if not _closed:
		close(&"scene_teardown")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_open:
		_cancel_pointer_interaction(&"application_focus_lost")
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_open:
		_defer_back_policy_restore = true
		close(&"system_back")


func configure(options: ShWorldEditorSessionOptions) -> bool:
	if options == null or _begun or _closed:
		return false
	_options = options
	if is_inside_tree():
		_install_toolbar()
	return true


func begin() -> bool:
	if _begun or _closed or not is_inside_tree() or _camera == null:
		return false
	var viewport := get_viewport()
	if viewport == null:
		return false
	_previous_camera = viewport.get_camera_3d()
	_previous_focus_owner = viewport.gui_get_focus_owner()
	_previous_mouse_mode = Input.mouse_mode
	var tree := get_tree()
	if tree != null:
		_previous_quit_on_go_back = tree.quit_on_go_back
		tree.quit_on_go_back = false
		_owns_back_policy = true
	_begun = true
	_camera_rig.configure_zoom(
		_options.min_zoom_distance,
		_options.default_zoom_distance,
		_options.max_zoom_distance
	)
	if _options.runner_position_query.is_valid():
		var runner_position: Variant = _options.runner_position_query.call()
		if runner_position is Vector3 and runner_position.is_finite():
			_camera_rig.set_focus_point(runner_position)
	_camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_touch_pan_mode = _options.start_in_touch_pan_mode
	_lighting_hour = fposmod(_options.initial_lighting_hour, 24.0)
	_lighting_playing = _options.initial_lighting_playing
	if _toolbar != null:
		_toolbar.set_touch_pan_mode(_touch_pan_mode)
		_toolbar.set_lighting_state(_lighting_hour, _lighting_playing)
		_toolbar.set_write_access(_write_access, _write_reason)
		_toolbar.set_history_state(_can_undo, _can_redo, _undo_label, _redo_label)
	# These are intents only. The host binds them to its local lighting preview.
	lighting_hour_changed.emit(_lighting_hour)
	lighting_playback_changed.emit(_lighting_playing)
	session_started.emit()
	return true


func close(reason: StringName = &"requested") -> void:
	if _closing or _closed:
		return
	_closing = true
	_closed = true
	_cancel_pointer_interaction(&"session_closed")
	if _active_tool != null:
		_active_tool.deactivate()
		_active_tool.operation_requested.disconnect(_on_tool_operation_requested)
		_active_tool.preview_active_changed.disconnect(_on_tool_preview_changed)
		_active_tool.status_changed.disconnect(_on_tool_status_changed)
		_active_tool = null
	_interactive_controls.clear()
	# The game uses this synchronous boundary to restore runner interest, release
	# streaming leases, and clear input guards before this camera is removed.
	session_closing.emit(reason)
	if _begun:
		_restore_previous_state()
		_begun = false
	_restore_quit_on_go_back()
	_closing = false
	session_closed.emit(reason)


func set_write_access(allowed: bool, reason: String = "") -> void:
	var effective_reason := "" if allowed else (reason if reason != "" else "Read-only session.")
	if allowed == _write_access and effective_reason == _write_reason:
		return
	_write_access = allowed
	_write_reason = effective_reason
	if _toolbar != null:
		_toolbar.set_write_access(_write_access, _write_reason)
	if not allowed and _active_tool != null:
		_cancel_pointer_interaction(&"access_revoked")


func set_history_state(can_undo: bool, can_redo: bool, undo_label: String = "",
		redo_label: String = "") -> void:
	_can_undo = can_undo
	_can_redo = can_redo
	_undo_label = undo_label
	_redo_label = redo_label
	if _toolbar != null:
		_toolbar.set_history_state(can_undo, can_redo, undo_label, redo_label)


func report_command_result(result: ShWorldEditorCommandResult) -> void:
	if result == null:
		return
	if _toolbar != null:
		_toolbar.report_command_result(result)
	if _active_tool != null:
		_active_tool.resolve_operation_result(result)


func set_active_tool(tool: ShWorldEditorTool) -> bool:
	if not is_open:
		return false
	if tool != null and not _write_access:
		report_command_result(ShWorldEditorCommandResult.failure(
			ShWorldEditorCommandResult.Code.DENIED,
			_write_reason if _write_reason != "" else "This world is read-only."
		))
		return false
	if _active_tool == tool:
		return true
	if _active_tool != null:
		_active_tool.deactivate()
		_active_tool.operation_requested.disconnect(_on_tool_operation_requested)
		_active_tool.preview_active_changed.disconnect(_on_tool_preview_changed)
		_active_tool.status_changed.disconnect(_on_tool_status_changed)
	_active_tool = tool
	if _active_tool == null:
		return true
	_active_tool.operation_requested.connect(_on_tool_operation_requested)
	_active_tool.preview_active_changed.connect(_on_tool_preview_changed)
	_active_tool.status_changed.connect(_on_tool_status_changed)
	var focus_query := _options.focus_query if _options.focus_query.is_valid() else Callable(self, "_default_focus_query")
	var context := ShWorldEditorToolContext.new(_camera, get_viewport(), focus_query)
	if not _active_tool.activate(context):
		_active_tool.operation_requested.disconnect(_on_tool_operation_requested)
		_active_tool.preview_active_changed.disconnect(_on_tool_preview_changed)
		_active_tool.status_changed.disconnect(_on_tool_status_changed)
		_active_tool = null
		return false
	return true


## Add a scene-scoped overlay and register it so camera and tool gestures stay
## out of the overlay's interactive area. The caller owns the Control lifetime.
func add_overlay_control(control: Control) -> bool:
	if not is_open or control == null or not is_instance_valid(control) \
			or _canvas_layer == null or control.get_parent() != null:
		return false
	if not register_interactive_control(control):
		return false
	_canvas_layer.add_child(control)
	return true


## Register an interactive game-owned panel or contextual bubble. Mouse wheel,
## touch capture and world tools treat its visible rectangle as UI.
func register_interactive_control(control: Control) -> bool:
	if control == null or not is_instance_valid(control):
		return false
	var viewport := get_viewport()
	if control.get_viewport() != viewport and control.is_inside_tree():
		return false
	_interactive_controls[control.get_instance_id()] = weakref(control)
	return true


func remove_overlay_control(control: Control) -> void:
	if control == null or not is_instance_valid(control):
		return
	unregister_interactive_control(control)
	if control.get_parent() == _canvas_layer:
		_canvas_layer.remove_child(control)
		control.queue_free()


func unregister_interactive_control(control: Control) -> void:
	if control == null or not is_instance_valid(control):
		return
	_interactive_controls.erase(control.get_instance_id())


func cancel_active_tool(reason: StringName = &"cancelled") -> void:
	if _active_tool == null or not _active_tool.is_active():
		return
	_active_tool.cancel(reason)
	tool_cancelled.emit(reason)


func focus_at_screen_position(screen_position: Vector2) -> ShWorldEditorFocusResult:
	if not is_open:
		return ShWorldEditorFocusResult.miss("Designer Mode is not open.")
	var focus_query := _options.focus_query if _options.focus_query.is_valid() else Callable(self, "_default_focus_query")
	var value: Variant = focus_query.call(screen_position)
	var result := value as ShWorldEditorFocusResult
	if result == null:
		result = ShWorldEditorFocusResult.miss("The host focus callback returned an unsupported value.")
	if result.status == ShWorldEditorFocusResult.Status.HIT:
		_camera_rig.set_focus_point(result.world_position)
	elif _toolbar != null:
		_toolbar.report_command_result(ShWorldEditorCommandResult.failure(
			ShWorldEditorCommandResult.Code.UNAVAILABLE,
			result.reason if result.reason != "" else "No ready world point was found."
		))
	return result


func focus_view_center() -> ShWorldEditorFocusResult:
	focus_requested.emit()
	var viewport := get_viewport()
	if viewport == null:
		return ShWorldEditorFocusResult.miss("The world viewport is unavailable.")
	return focus_at_screen_position(viewport.get_visible_rect().size * 0.5)


func return_to_runner() -> bool:
	return_to_runner_requested.emit()
	if not is_open or not _options.runner_position_query.is_valid():
		return false
	var value: Variant = _options.runner_position_query.call()
	if not value is Vector3 or not value.is_finite():
		return false
	_camera_rig.set_focus_point(value)
	return true


func toggle_top_view() -> bool:
	if not is_open:
		return false
	_camera_rig.toggle_top_view()
	return _camera_rig.is_top_view()


func set_lighting_preview_state(hour: float, playing: bool) -> void:
	_lighting_hour = fposmod(hour, 24.0)
	_lighting_playing = playing
	if _toolbar != null:
		_toolbar.set_lighting_state(_lighting_hour, _lighting_playing)


func _input(event: InputEvent) -> void:
	if not is_open or _forwarding_touch_gui_event:
		return
	if _is_emulated(event):
		if ((event is InputEventMouseButton or event is InputEventMouseMotion)
				and Input.emulate_mouse_from_touch):
			return
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventMagnifyGesture:
		var magnify := event as InputEventMagnifyGesture
		if not _is_emulated(magnify):
			_camera_rig.zoom_by_factor(1.0 / maxf(magnify.factor, 0.001))
	elif event is InputEventPanGesture:
		var pan := event as InputEventPanGesture
		if not _is_emulated(pan):
			_camera_rig.pan_screen_delta(pan.delta)


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_open or event.is_echo() or not InputMap.has_action("ui_cancel"):
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_defer_back_policy_restore = true
		close(&"ui_cancel")


func _ensure_scene_children() -> void:
	_camera_rig = get_node_or_null("CameraRig") as ShWorldEditorCameraRig
	if _camera_rig == null:
		_camera_rig = ShWorldEditorCameraRig.new()
		_camera_rig.name = "CameraRig"
		add_child(_camera_rig)
	_camera = _camera_rig.get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "Camera3D"
		_camera_rig.add_child(_camera)
	_camera.current = false
	_canvas_layer = get_node_or_null("CanvasLayer") as CanvasLayer
	if _canvas_layer == null:
		_canvas_layer = CanvasLayer.new()
		_canvas_layer.name = "CanvasLayer"
		add_child(_canvas_layer)


func _connect_rig() -> void:
	if _camera_rig == null:
		return
	if not _camera_rig.focus_changed.is_connected(_on_camera_focus_changed):
		_camera_rig.focus_changed.connect(_on_camera_focus_changed)
	if not _camera_rig.top_view_changed.is_connected(_on_camera_top_view_changed):
		_camera_rig.top_view_changed.connect(_on_camera_top_view_changed)


func _install_toolbar() -> void:
	if _canvas_layer == null:
		return
	var old_toolbar := _toolbar
	if old_toolbar == null:
		old_toolbar = _canvas_layer.get_node_or_null("Toolbar") as ShWorldEditorToolbar
	if old_toolbar != null:
		_canvas_layer.remove_child(old_toolbar)
		old_toolbar.free()
	_toolbar = null
	var packed := _options.toolbar_scene if _options.toolbar_scene != null else DEFAULT_TOOLBAR_SCENE
	var candidate := packed.instantiate() if packed != null else null
	_toolbar = candidate as ShWorldEditorToolbar
	if _toolbar == null:
		if candidate != null:
			candidate.free()
		_toolbar = DEFAULT_TOOLBAR_SCENE.instantiate() as ShWorldEditorToolbar
	if _toolbar == null:
		push_error("sh_world_editor could not instantiate its default toolbar.")
		return
	_toolbar.name = "Toolbar"
	_toolbar.set_theme_for_session(_options.theme)
	_canvas_layer.add_child(_toolbar)
	_toolbar.focus_requested.connect(_on_toolbar_focus_requested)
	_toolbar.top_view_toggled.connect(_on_toolbar_top_view_toggled)
	_toolbar.return_to_runner_requested.connect(_on_toolbar_return_to_runner_requested)
	_toolbar.pan_mode_toggled.connect(_on_toolbar_pan_mode_toggled)
	_toolbar.undo_requested.connect(func() -> void: undo_requested.emit())
	_toolbar.redo_requested.connect(func() -> void: redo_requested.emit())
	_toolbar.lighting_hour_changed.connect(_on_toolbar_lighting_hour_changed)
	_toolbar.lighting_playback_changed.connect(_on_toolbar_lighting_playback_changed)
	_toolbar.exit_requested.connect(_on_toolbar_exit_requested)
	_toolbar.set_lighting_controls_visible(_options.show_lighting_controls)
	_toolbar.set_history_controls_visible(_options.show_history_controls)
	_toolbar.set_return_button_label(_options.return_button_label)
	_toolbar.set_safe_area_insets(_options.safe_area_insets)
	_toolbar.set_touch_pan_mode(_touch_pan_mode)
	_toolbar.set_write_access(_write_access, _write_reason)


func _on_toolbar_focus_requested() -> void:
	focus_view_center()


func _on_toolbar_top_view_toggled(enabled: bool) -> void:
	if not is_open:
		return
	_camera_rig.set_top_view(enabled)
	if _toolbar != null:
		_toolbar.set_top_view(enabled)


func _on_toolbar_return_to_runner_requested() -> void:
	return_to_runner()


func _on_toolbar_pan_mode_toggled(enabled: bool) -> void:
	_touch_pan_mode = enabled
	pan_mode_changed.emit(enabled)


func _on_toolbar_lighting_hour_changed(hour: float) -> void:
	_lighting_hour = fposmod(hour, 24.0)
	lighting_hour_changed.emit(_lighting_hour)


func _on_toolbar_lighting_playback_changed(playing: bool) -> void:
	_lighting_playing = playing
	lighting_playback_changed.emit(playing)


func _on_toolbar_exit_requested() -> void:
	exit_requested.emit()
	close(&"toolbar_exit")


func _on_camera_focus_changed(world_position: Vector3) -> void:
	ground_focus_changed.emit(world_position)


func _on_camera_top_view_changed(enabled: bool) -> void:
	if _toolbar != null:
		_toolbar.set_top_view(enabled)
	top_view_changed.emit(enabled)


func _on_tool_operation_requested(operation: ShWorldEditorOperation) -> void:
	if operation == null:
		return
	if operation.kind != ShWorldEditorOperation.Kind.CANCEL and not _write_access:
		var denied := ShWorldEditorCommandResult.failure(
			ShWorldEditorCommandResult.Code.DENIED,
			_write_reason if _write_reason != "" else "The host has not authorised editing."
		)
		report_command_result(denied)
		return
	tool_operation_requested.emit(operation)


func _on_tool_preview_changed(active: bool) -> void:
	if _toolbar != null and active:
		_toolbar.report_command_result(ShWorldEditorCommandResult.success("Preview active."))


func _on_tool_status_changed(message: String) -> void:
	if _toolbar != null:
		_toolbar.report_command_result(ShWorldEditorCommandResult.success(message))


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if _is_emulated(event):
		return
	var pointer_id := event.device * TOUCH_POINTER_ID_SCALE + event.index
	if event.pressed and not event.canceled:
		if _touches.has(pointer_id):
			return
		var previous := _touches.duplicate()
		_touches[pointer_id] = event.position
		_touch_started_on_ui[pointer_id] = _is_over_interactive_ui(event.position)
		if _touches.size() >= 2 and not _touch_multitouch_active:
			_cancel_touch_gui_capture()
			_touch_multitouch_active = true
			_tool_rearm_after_touches = true
			_touch_tool_pointer_id = -1
			_single_touch_pan_pointer_id = -1
			if _toolbar != null:
				_toolbar.set_multitouch_active(true)
			cancel_active_tool(&"multitouch")
			_apply_touch_navigation(previous, _touches)
		elif _touch_multitouch_active:
			# Additional contacts join navigation but never acquire a tool pointer.
			return
		elif bool(_touch_started_on_ui[pointer_id]):
			_start_touch_gui_capture(pointer_id, event.position)
		elif not bool(_touch_started_on_ui[pointer_id]):
			if _touch_pan_mode:
				_single_touch_pan_pointer_id = pointer_id
			else:
				_touch_tool_pointer_id = pointer_id
				_forward_touch_intent(ShWorldEditorPointerIntent.Phase.PRESS,
					pointer_id, event.position, Vector2.ZERO)
		return

	if not _touches.has(pointer_id):
		return
	if event.canceled:
		if pointer_id == _touch_gui_pointer_id:
			_cancel_touch_gui_capture()
		if pointer_id == _touch_tool_pointer_id:
			cancel_active_tool(&"pointer_cancelled")
			_touch_tool_pointer_id = -1
			_tool_rearm_after_touches = true
		_end_touch_pointer(pointer_id)
		return
	var previous_positions := _touches.duplicate()
	_touches[pointer_id] = event.position
	if _touch_multitouch_active:
		_apply_touch_navigation(previous_positions, _touches)
		_end_touch_pointer(pointer_id) if not event.pressed else null
		return
	if pointer_id == _touch_gui_pointer_id:
		if event.pressed:
			_forward_touch_gui_motion(event.position, event.position - previous_positions[pointer_id])
		else:
			_finish_touch_gui_capture(event.position)
		_end_touch_pointer(pointer_id) if not event.pressed else null
		return
	if pointer_id == _touch_tool_pointer_id:
		_forward_touch_intent(
			ShWorldEditorPointerIntent.Phase.RELEASE if not event.pressed else ShWorldEditorPointerIntent.Phase.MOVE,
			pointer_id, event.position, event.position - previous_positions[pointer_id]
		)
		if not event.pressed:
			_touch_tool_pointer_id = -1
	elif pointer_id == _single_touch_pan_pointer_id and event.pressed:
		_camera_rig.pan_screen_delta(event.position - previous_positions[pointer_id])
	if not event.pressed:
		_end_touch_pointer(pointer_id)


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if _is_emulated(event):
		return
	var pointer_id := event.device * TOUCH_POINTER_ID_SCALE + event.index
	if not _touches.has(pointer_id):
		return
	var previous_positions := _touches.duplicate()
	_touches[pointer_id] = event.position
	if _touch_multitouch_active:
		_apply_touch_navigation(previous_positions, _touches)
	elif pointer_id == _touch_gui_pointer_id:
		_forward_touch_gui_motion(event.position, event.relative)
	elif pointer_id == _touch_tool_pointer_id:
		_forward_touch_intent(ShWorldEditorPointerIntent.Phase.MOVE,
			pointer_id, event.position, event.relative)
	elif pointer_id == _single_touch_pan_pointer_id:
		_camera_rig.pan_screen_delta(event.relative)


func _apply_touch_navigation(previous: Dictionary, current: Dictionary) -> void:
	var eligible: Array[int] = []
	for pointer_id in current.keys():
		if not bool(_touch_started_on_ui.get(pointer_id, false)):
			eligible.append(int(pointer_id))
	eligible.sort()
	if eligible.size() >= 2:
		var first_id: int = eligible[0]
		var second_id: int = eligible[1]
		if not previous.has(first_id) or not previous.has(second_id):
			return
		var old_a: Vector2 = previous[first_id]
		var old_b: Vector2 = previous[second_id]
		var new_a: Vector2 = current[first_id]
		var new_b: Vector2 = current[second_id]
		var old_centroid := (old_a + old_b) * 0.5
		var new_centroid := (new_a + new_b) * 0.5
		_camera_rig.pan_between_screen_positions(old_centroid, new_centroid)
		var old_vector := old_b - old_a
		var new_vector := new_b - new_a
		if old_vector.length_squared() > 1.0 and new_vector.length_squared() > 1.0:
			_camera_rig.zoom_by_factor(old_vector.length() / new_vector.length())
			var angle_delta := wrapf(new_vector.angle() - old_vector.angle(), -PI, PI)
			_camera_rig.rotate_around_target(angle_delta)
		return
	if eligible.size() == 1:
		var only_id := eligible[0]
		if previous.has(only_id):
			_camera_rig.pan_screen_delta(current[only_id] - previous[only_id])


func _end_touch_pointer(pointer_id: int) -> void:
	_touches.erase(pointer_id)
	_touch_started_on_ui.erase(pointer_id)
	if pointer_id == _single_touch_pan_pointer_id:
		_single_touch_pan_pointer_id = -1
	if _touches.is_empty():
		_touch_multitouch_active = false
		_tool_rearm_after_touches = false
		if _toolbar != null:
			_toolbar.set_multitouch_active(false)
		_touch_tool_pointer_id = -1
		_single_touch_pan_pointer_id = -1


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if _is_emulated(event):
		return
	if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if event.pressed and not _is_over_interactive_ui(event.position):
			var wheel_steps := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			if _active_tool != null and _write_access \
					and _active_tool.handle_wheel(event.position, wheel_steps):
				return
			_camera_rig.zoom_by_factor(0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14)
		return
	if event.pressed:
		var started_on_ui := _is_over_interactive_ui(event.position)
		_mouse_captures[event.button_index] = {
			"ui": started_on_ui,
			"position": event.position,
		}
		if started_on_ui:
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			_forward_mouse_intent(ShWorldEditorPointerIntent.Phase.PRESS,
				event.position, Vector2.ZERO, event.button_index)
		return
	if not _mouse_captures.has(event.button_index):
		return
	var capture: Dictionary = _mouse_captures[event.button_index]
	if not bool(capture.get("ui", false)) and event.button_index == MOUSE_BUTTON_LEFT:
		_forward_mouse_intent(ShWorldEditorPointerIntent.Phase.RELEASE,
			event.position, Vector2.ZERO, event.button_index)
	_mouse_captures.erase(event.button_index)


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _is_emulated(event):
		return
	if _mouse_captures.has(MOUSE_BUTTON_RIGHT):
		var orbit_capture: Dictionary = _mouse_captures[MOUSE_BUTTON_RIGHT]
		if not bool(orbit_capture.get("ui", false)):
			_camera_rig.orbit_by_pixels(event.relative)
	elif _mouse_captures.has(MOUSE_BUTTON_MIDDLE):
		var pan_capture: Dictionary = _mouse_captures[MOUSE_BUTTON_MIDDLE]
		if not bool(pan_capture.get("ui", false)):
			_camera_rig.pan_screen_delta(event.relative)
	elif _mouse_captures.has(MOUSE_BUTTON_LEFT):
		var left_capture: Dictionary = _mouse_captures[MOUSE_BUTTON_LEFT]
		if not bool(left_capture.get("ui", false)):
			_forward_mouse_intent(ShWorldEditorPointerIntent.Phase.MOVE,
				event.position, event.relative, MOUSE_BUTTON_LEFT)


func _forward_mouse_intent(phase: ShWorldEditorPointerIntent.Phase, position: Vector2,
		relative: Vector2, button: MouseButton) -> void:
	if _active_tool == null or not _write_access:
		return
	_active_tool.handle_pointer(ShWorldEditorPointerIntent.new(
		phase, ShWorldEditorPointerIntent.Source.MOUSE, MOUSE_POINTER_ID,
		position, relative, button
	))


func _forward_touch_intent(phase: ShWorldEditorPointerIntent.Phase, pointer_id: int,
		position: Vector2, relative: Vector2) -> void:
	if _active_tool == null or not _write_access or _tool_rearm_after_touches:
		return
	_active_tool.handle_pointer(ShWorldEditorPointerIntent.new(
		phase, ShWorldEditorPointerIntent.Source.TOUCH, pointer_id,
		position, relative, MOUSE_BUTTON_LEFT
	))


func _start_touch_gui_capture(pointer_id: int, position: Vector2) -> void:
	if _touch_gui_pointer_id >= 0:
		return
	_touch_gui_pointer_id = pointer_id
	_touch_gui_position = position
	_push_touch_gui_mouse_button(position, true)


func _forward_touch_gui_motion(position: Vector2, relative: Vector2) -> void:
	_touch_gui_position = position
	if Input.emulate_mouse_from_touch:
		return
	var event := InputEventMouseMotion.new()
	# Godot 4.8 native Controls ignore DEVICE_ID_EMULATION mouse events.
	# Use the default device and guard reentrant input while forwarding to GUI.
	event.position = position
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	_push_touch_gui_event(event)


func _finish_touch_gui_capture(position: Vector2) -> void:
	if _touch_gui_pointer_id < 0:
		return
	_touch_gui_position = position
	_push_touch_gui_mouse_button(position, false)
	_touch_gui_pointer_id = -1


func _cancel_touch_gui_capture() -> void:
	if _touch_gui_pointer_id < 0:
		return
	# A release outside controls ends a press without activating a button.
	_push_touch_gui_mouse_button(Vector2(-10000.0, -10000.0), false, true)
	_touch_gui_pointer_id = -1


func _push_touch_gui_mouse_button(position: Vector2, pressed: bool,
		force: bool = false) -> void:
	if Input.emulate_mouse_from_touch and not force:
		return
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	_push_touch_gui_event(event)


func _push_touch_gui_event(event: InputEvent) -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	_forwarding_touch_gui_event = true
	viewport.push_input(event, true)
	_forwarding_touch_gui_event = false


func _is_over_interactive_ui(position: Vector2) -> bool:
	if _toolbar != null and _toolbar.contains_interactive_point(position):
		return true
	for id_value: Variant in _interactive_controls.keys():
		var instance_id := int(id_value)
		var reference: WeakRef = _interactive_controls.get(instance_id)
		var control := reference.get_ref() as Control if reference != null else null
		if not is_instance_valid(control):
			_interactive_controls.erase(instance_id)
			continue
		if control.is_visible_in_tree() and control.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				and control.get_global_rect().has_point(position):
			return true
	return false


func _is_emulated(event: InputEvent) -> bool:
	return event.device == InputEvent.DEVICE_ID_EMULATION


func _default_focus_query(screen_position: Vector2) -> ShWorldEditorFocusResult:
	# Standalone default: focus the ground plane through the camera's current
	# view. Game hosts should inject a readiness-aware world query.
	if _camera == null:
		return ShWorldEditorFocusResult.miss("The editor camera is unavailable.")
	var viewport := _camera.get_viewport()
	if viewport == null:
		return ShWorldEditorFocusResult.miss("The editor viewport is unavailable.")
	var origin := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	if absf(direction.y) < 0.0001:
		return ShWorldEditorFocusResult.miss()
	var ray_distance := -origin.y / direction.y
	if ray_distance < 0.0:
		return ShWorldEditorFocusResult.miss()
	return ShWorldEditorFocusResult.hit(origin + direction * ray_distance)


func _cancel_pointer_interaction(reason: StringName) -> void:
	_cancel_touch_gui_capture()
	if _active_tool != null:
		cancel_active_tool(reason)
	_touches.clear()
	_touch_started_on_ui.clear()
	_mouse_captures.clear()
	_touch_tool_pointer_id = -1
	_single_touch_pan_pointer_id = -1
	_tool_rearm_after_touches = false
	_touch_multitouch_active = false
	if _toolbar != null:
		_toolbar.set_multitouch_active(false)


func _restore_previous_state() -> void:
	var viewport := get_viewport()
	if _camera != null and is_instance_valid(_camera):
		_camera.current = false
	if (viewport != null and _previous_camera != null
			and is_instance_valid(_previous_camera)
			and _previous_camera.get_viewport() == viewport):
		_previous_camera.make_current()
	Input.mouse_mode = _previous_mouse_mode
	if (_previous_focus_owner != null and is_instance_valid(_previous_focus_owner)
			and _previous_focus_owner.is_inside_tree()):
		_previous_focus_owner.grab_focus()
	_previous_camera = null
	_previous_focus_owner = null


func _restore_quit_on_go_back() -> void:
	if not _owns_back_policy:
		return
	var tree := get_tree()
	if tree != null:
		if _defer_back_policy_restore:
			tree.call_deferred("set", "quit_on_go_back", _previous_quit_on_go_back)
		else:
			tree.quit_on_go_back = _previous_quit_on_go_back
	_owns_back_policy = false
	_defer_back_policy_restore = false
