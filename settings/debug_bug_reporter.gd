extends Node
## Rendered desktop-export bug capture (Windows, macOS, Linux). The dialog and
## diagnostics stay dormant in the editor, on mobile, and in headless runs.

const DebugBugReportDialogScript: Script = preload("res://ui/menu/debug_bug_report/debug_bug_report_dialog.gd")
const DiagnosticsScript: Script = preload("res://settings/debug_bug_diagnostics.gd")
const Platform := preload("res://settings/debug_bug_report_platform.gd")
const REPORT_ACTION: StringName = &"debug_bug_report"

var _enabled := false
var _diagnostics: Node
var _capture_pending := false
var _dialog: DebugBugReportDialog
var _dialog_layer: CanvasLayer
var _report_key_held := false
var _capture_image: Image
var _capture_snapshot: Dictionary = {}
var _note_edit: TextEdit
var _status_label: Label
var _save_button: Button
var _cancel_button: Button
var _done_button: Button

var _tree_was_paused := false
var _pause_state_saved := false
var _mouse_mode_before_report := Input.MOUSE_MODE_VISIBLE
var _previous_focus: WeakRef
var _suppressed_inputs: Array[Dictionary] = []
var _suspended_input_nodes: Array[Dictionary] = []
var _suspension_connected := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_enabled = _is_rendered_desktop_export()
	if not _enabled:
		set_process_input(false)
		set_process_shortcut_input(false)
		return

	# project.godot holds the Windows/Linux Alt+B binding. Set the platform's
	# chord here so macOS uses Cmd+B without changing the shared input map.
	InputMap.action_erase_events(REPORT_ACTION)
	InputMap.action_add_event(REPORT_ACTION, Platform.report_shortcut_event(OS.get_name()))

	var diagnostics_node: Node = DiagnosticsScript.new()
	diagnostics_node.name = "DebugBugDiagnostics"
	add_child(diagnostics_node)
	_diagnostics = diagnostics_node
	set_process_input(true)
	set_process_shortcut_input(true)


func _is_rendered_desktop_export() -> bool:
	return Platform.is_supported_desktop(OS.get_name()) \
		and not OS.has_feature("editor") \
		and not Engine.is_editor_hint() \
		and DisplayServer.get_name() != "headless"


func _input(event: InputEvent) -> void:
	if not _enabled:
		return

	if _dialog != null:
		if event.is_action_pressed(&"ui_cancel", false, false):
			get_viewport().set_input_as_handled()
			_close_report()
			return
		# Handle Tab before TextEdit can use it for indentation.
		if event is InputEventKey:
			var next_focus := event.is_action_pressed(&"ui_focus_next", true, true)
			var previous_focus := event.is_action_pressed(&"ui_focus_prev", true, true)
			if next_focus or previous_focus:
				get_viewport().set_input_as_handled()
				if not event.is_echo():
					_move_dialog_focus(previous_focus)
				return
		# Consume the opening B event until it is released. After the opening
		# chord (Alt+B, or Cmd+B on macOS) is released, B is available for notes.
		if _report_key_held and event is InputEventKey \
				and _is_report_key_event(event):
			get_viewport().set_input_as_handled()
			if not event.pressed:
				_report_key_held = false
			return
		return

	if _capture_pending:
		if _report_key_held and event is InputEventKey \
				and _is_report_key_event(event):
			get_viewport().set_input_as_handled()
			if not event.pressed:
				_report_key_held = false
			return
		if event.is_action_pressed(REPORT_ACTION, true, true):
			get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and _text_entry_has_focus():
		return
	if event.is_action_pressed(REPORT_ACTION, false, true):
		get_viewport().set_input_as_handled()
		_report_key_held = true
		_begin_report_capture()


func _is_report_key_event(event: InputEventKey) -> bool:
	return event.keycode == KEY_B or event.physical_keycode == KEY_B


func _text_entry_has_focus() -> bool:
	if not is_inside_tree():
		return false
	var focused := get_viewport().gui_get_focus_owner()
	return focused is LineEdit or focused is TextEdit


func _move_dialog_focus(backward: bool) -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused == null or not _dialog.is_ancestor_of(focused):
		return
	var neighbor_path := focused.focus_previous if backward else focused.focus_next
	var neighbor := focused.get_node_or_null(neighbor_path) as Control
	if neighbor != null and neighbor.is_visible_in_tree():
		neighbor.grab_focus()


func _shortcut_input(event: InputEvent) -> void:
	if not _enabled or _dialog == null:
		return
	# Let focused GUI controls consume text first. Any remaining keyboard or
	# gamepad shortcuts belong to the modal and must not reach the game.
	if event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()


func _begin_report_capture() -> void:
	if _capture_pending or _dialog != null:
		return
	_capture_pending = true
	_capture_snapshot.clear()
	if _diagnostics != null and _diagnostics.has_method("capture_snapshot"):
		var snapshot: Variant = _diagnostics.call("capture_snapshot")
		if snapshot is Dictionary:
			_capture_snapshot = snapshot
	else:
		_capture_snapshot = {"capture_error": "Diagnostics were not available."}

	# Save the user-visible state before pausing or changing focus. The current
	# rendered game image is read after the next draw, before the modal exists.
	var viewport := get_viewport()
	var focus_owner := viewport.gui_get_focus_owner()
	_previous_focus = weakref(focus_owner) if focus_owner != null else null
	_mouse_mode_before_report = Input.mouse_mode
	var tree := get_tree()
	_tree_was_paused = tree.paused
	_pause_state_saved = true
	if not _lan_session_is_active():
		tree.paused = true

	_suppress_local_gameplay_input()
	_suspend_background_input()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _diagnostics != null and _diagnostics.has_method("record_action"):
		_diagnostics.call("record_action", "debug_report_opened", {})
	_capture_report_image()


func _lan_session_is_active() -> bool:
	var lan_runtime := get_node_or_null("/root/ColonyLan")
	if lan_runtime == null:
		return false
	if lan_runtime.has_method("is_host") and bool(lan_runtime.call("is_host")):
		# First Steps can advertise a host with no guests. That remains solo play
		# and should pause while the report is being written.
		var authenticated_peers: Variant = lan_runtime.get("_authenticated_peers")
		return authenticated_peers is Dictionary and not authenticated_peers.is_empty()
	if lan_runtime.has_method("is_guest") and bool(lan_runtime.call("is_guest")):
		var state := StringName(lan_runtime.get("connection_state"))
		return state not in [&"failed", &"disconnected"]
	return false


func _suppress_local_gameplay_input() -> void:
	_suppressed_inputs.clear()
	for node: Node in get_tree().get_nodes_in_group(&"chibi_input"):
		if not node.has_method("set_gameplay_input_suppressed"):
			continue
		var was_suppressed := bool(node.get("_gameplay_input_suppressed"))
		_suppressed_inputs.append({"node": weakref(node), "was_suppressed": was_suppressed})
		node.call("set_gameplay_input_suppressed", true)


func _capture_report_image() -> void:
	await RenderingServer.frame_post_draw
	if not _capture_pending or not is_inside_tree():
		return
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		_capture_pending = false
		_report_key_held = false
		_restore_report_state()
		return
	_capture_image = image.duplicate()
	_capture_pending = false
	_show_report_dialog()


func _show_report_dialog() -> void:
	var report_dialog := DebugBugReportDialogScript.new() as DebugBugReportDialog
	report_dialog.name = "DebugBugReportDialog"
	report_dialog.capture_image = _capture_image
	_dialog = report_dialog
	# A high canvas layer draws above the HUD and Atlas reveal. Keeping it as the
	# newest root child also gives its input callbacks first tree order.
	_dialog_layer = CanvasLayer.new()
	_dialog_layer.name = "DebugBugReportLayer"
	_dialog_layer.layer = 200
	_dialog_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child(_dialog_layer)
	_dialog_layer.add_child(report_dialog)
	report_dialog.save_requested.connect(_save_report)
	report_dialog.cancel_requested.connect(_close_report)
	_note_edit = report_dialog.note_edit
	_status_label = report_dialog.status_label
	_save_button = report_dialog.save_button
	_cancel_button = report_dialog.cancel_button
	_done_button = report_dialog.done_button
	_note_edit.grab_focus.call_deferred()


func _suspend_background_input() -> void:
	_suspended_input_nodes.clear()
	_suspend_node_input_tree(get_tree().root)
	_suspension_connected = true
	get_tree().node_added.connect(_on_tree_node_added)


func _on_tree_node_added(node: Node) -> void:
	_suspend_node_input_tree.call_deferred(node)


func _suspend_node_input_tree(node: Node) -> void:
	if (not _capture_pending and _dialog_layer == null) \
			or not is_instance_valid(node) or not node.is_inside_tree() \
			or node == self or node == _diagnostics or _is_in_report_dialog(node):
		return
	_suspend_node_input_processing(node)
	for child: Node in node.get_children():
		_suspend_node_input_tree(child)


func _suspend_node_input_processing(node: Node) -> void:
	if node == self or node == _diagnostics or _is_in_report_dialog(node):
		return
	var input_enabled := node.is_processing_input()
	var shortcut_enabled := node.is_processing_shortcut_input()
	var unhandled_enabled := node.is_processing_unhandled_input()
	var unhandled_key_enabled := node.is_processing_unhandled_key_input()
	if not input_enabled and not shortcut_enabled and not unhandled_enabled and not unhandled_key_enabled:
		return
	_suspended_input_nodes.append({
		"node": weakref(node),
		"input": input_enabled,
		"shortcut": shortcut_enabled,
		"unhandled": unhandled_enabled,
		"unhandled_key": unhandled_key_enabled,
	})
	node.set_process_input(false)
	node.set_process_shortcut_input(false)
	node.set_process_unhandled_input(false)
	node.set_process_unhandled_key_input(false)


func _is_in_report_dialog(node: Node) -> bool:
	return _dialog_layer != null and (node == _dialog_layer or _dialog_layer.is_ancestor_of(node))


func _save_report() -> void:
	if _dialog == null or _capture_image == null:
		return
	var reports_path := _resolve_reports_path()
	if reports_path.is_empty():
		return

	var reservation := _reserve_report_bundle(reports_path)
	if reservation.has("error"):
		_show_save_error(String(reservation["error"]))
		return
	var final_path := String(reservation["final_path"])
	var staging_path := String(reservation["staging_path"])

	var screenshot_path := staging_path.path_join("screenshot.png")
	var screenshot_error := _capture_image.save_png(screenshot_path)
	if screenshot_error != OK:
		_remove_staging_bundle(staging_path)
		_show_save_error("Could not write the screenshot (%s)." % error_string(screenshot_error))
		return

	var note := _note_edit.text.strip_edges()
	var report_file := FileAccess.open(staging_path.path_join("report.md"), FileAccess.WRITE)
	if report_file == null:
		var report_open_error := FileAccess.get_open_error()
		_remove_staging_bundle(staging_path)
		_show_save_error("Could not write report.md (%s)." % error_string(report_open_error))
		return
	report_file.store_string(_make_report_markdown(note))
	var report_write_error := report_file.get_error()
	report_file.close()
	if report_write_error != OK:
		_remove_staging_bundle(staging_path)
		_show_save_error("Could not finish report.md (%s)." % error_string(report_write_error))
		return

	var diagnostics_file := FileAccess.open(staging_path.path_join("diagnostics.json"), FileAccess.WRITE)
	if diagnostics_file == null:
		var diagnostics_open_error := FileAccess.get_open_error()
		_remove_staging_bundle(staging_path)
		_show_save_error("Could not write diagnostics.json (%s)." % error_string(diagnostics_open_error))
		return
	diagnostics_file.store_string(JSON.stringify(_capture_snapshot, "\t") + "\n")
	var diagnostics_write_error := diagnostics_file.get_error()
	diagnostics_file.close()
	if diagnostics_write_error != OK:
		_remove_staging_bundle(staging_path)
		_show_save_error("Could not finish diagnostics.json (%s)." % error_string(diagnostics_write_error))
		return

	# The staging directory is on the same volume as the destination, so this
	# publishes the complete bundle in one rename. Rename can fail (Windows) or
	# replace an empty folder (macOS, Linux) when the destination already
	# exists; keep this explicit check so no report is lost or merged.
	if _absolute_path_exists(final_path):
		_remove_staging_bundle(staging_path)
		_show_save_error("A report folder with this name already exists.")
		return
	var publish_error := DirAccess.rename_absolute(staging_path, final_path)
	if publish_error != OK:
		_remove_staging_bundle(staging_path)
		_show_save_error("Could not publish the report folder (%s)." % error_string(publish_error))
		return

	if _diagnostics != null and _diagnostics.has_method("record_action"):
		_diagnostics.call("record_action", "debug_report_saved", {})
	_show_save_success(final_path)


func _resolve_reports_path() -> String:
	# Read the environment on every save so account changes and unavailable
	# storage are reported at the point the tester chooses to save.
	var os_name := OS.get_name()
	var resolved := Platform.resolve_reports_root(
		os_name,
		OS.get_environment("LOCALAPPDATA") if os_name == "Windows" else "",
		OS.get_data_dir(),
	)
	if resolved.has("error"):
		_show_save_error(String(resolved["error"]))
		return ""

	var reports_path := String(resolved["path"])
	var make_root_error := DirAccess.make_dir_recursive_absolute(reports_path)
	if make_root_error != OK and not DirAccess.dir_exists_absolute(reports_path):
		_show_save_error("Could not create the reports folder (%s)." % error_string(make_root_error))
		return ""
	return reports_path


func _reserve_report_bundle(parent_path: String) -> Dictionary:
	var date := Time.get_datetime_dict_from_system()
	var base_name := "%04d-%02d-%02d_%02d-%02d-%02d_%06d" % [
		int(date.year), int(date.month), int(date.day),
		int(date.hour), int(date.minute), int(date.second),
		Time.get_ticks_usec() % 1000000,
	]
	for suffix: int in range(10_000):
		var folder_name := base_name if suffix == 0 else "%s_%02d" % [base_name, suffix]
		var final_path := parent_path.path_join(folder_name)
		var staging_path := parent_path.path_join("." + folder_name + ".staging")
		if _absolute_path_exists(final_path):
			continue

		# Creating a directory is an exclusive OS reservation. If another
		# process is saving the same timestamp, it owns this staging name and
		# this process moves to the next candidate.
		var reserve_error := DirAccess.make_dir_absolute(staging_path)
		if reserve_error != OK:
			if _absolute_path_exists(staging_path):
				continue
			return {"error": "Could not prepare a temporary report folder (%s)." % error_string(reserve_error)}

		# Recheck after reserving, in case another writer published this name
		# between the first check and the exclusive staging-directory create.
		if _absolute_path_exists(final_path):
			_remove_staging_bundle(staging_path)
			continue
		return {
			"final_path": final_path,
			"staging_path": staging_path,
		}
	return {"error": "Could not reserve a unique report folder."}


func _absolute_path_exists(path: String) -> bool:
	return DirAccess.dir_exists_absolute(path) or FileAccess.file_exists(path)


func _make_report_markdown(note: String) -> String:
	var captured_at := String(_capture_snapshot.get("captured_at_utc", "Not provided"))
	var body := note if not note.is_empty() else "No additional description provided."
	return "# Bug report\n\nCaptured (UTC): %s\n\n## Tester notes\n\n%s\n" % [captured_at, body]


func _show_save_error(message: String) -> void:
	_dialog.show_save_error(message)


func _show_save_success(report_path: String) -> void:
	_dialog.show_save_success(report_path)


func _remove_staging_bundle(staging_path: String) -> void:
	for file_name: String in ["screenshot.png", "report.md", "diagnostics.json"]:
		var file_path := staging_path.path_join(file_name)
		if FileAccess.file_exists(file_path):
			DirAccess.remove_absolute(file_path)
	if DirAccess.dir_exists_absolute(staging_path):
		DirAccess.remove_absolute(staging_path)


func _close_report() -> void:
	if _capture_pending:
		_capture_pending = false
	_report_key_held = false
	if _dialog == null:
		_restore_report_state()
		return
	if _diagnostics != null and _diagnostics.has_method("record_action"):
		_diagnostics.call("record_action", "debug_report_closed", {})
	var old_dialog := _dialog
	var old_layer := _dialog_layer
	_dialog = null
	_dialog_layer = null
	if is_instance_valid(old_layer):
		old_layer.queue_free()
	elif is_instance_valid(old_dialog):
		old_dialog.queue_free()
	_restore_report_state()
	_capture_image = null
	_capture_snapshot.clear()
	_note_edit = null
	_status_label = null
	_save_button = null
	_cancel_button = null
	_done_button = null
	call_deferred("_restore_previous_focus")


func _restore_report_state() -> void:
	if _suspension_connected and is_inside_tree():
		var tree := get_tree()
		if tree.node_added.is_connected(_on_tree_node_added):
			tree.node_added.disconnect(_on_tree_node_added)
	_suspension_connected = false
	for saved: Dictionary in _suspended_input_nodes:
		var node_ref: WeakRef = saved.get("node")
		var node := node_ref.get_ref() as Node if node_ref != null else null
		if not is_instance_valid(node):
			continue
		node.set_process_input(bool(saved.get("input", false)))
		node.set_process_shortcut_input(bool(saved.get("shortcut", false)))
		node.set_process_unhandled_input(bool(saved.get("unhandled", false)))
		node.set_process_unhandled_key_input(bool(saved.get("unhandled_key", false)))
	_suspended_input_nodes.clear()
	var mouse_mode_restored_by_chibi_input := false
	for saved: Dictionary in _suppressed_inputs:
		var node_ref: WeakRef = saved.get("node")
		var node := node_ref.get_ref() as Node if node_ref != null else null
		if is_instance_valid(node) and node.has_method("set_gameplay_input_suppressed"):
			var was_suppressed := bool(saved.get("was_suppressed", false))
			node.call("set_gameplay_input_suppressed", was_suppressed)
			mouse_mode_restored_by_chibi_input = mouse_mode_restored_by_chibi_input or not was_suppressed
	_suppressed_inputs.clear()
	if _pause_state_saved and is_inside_tree():
		get_tree().paused = _tree_was_paused
	_pause_state_saved = false
	# A live ChibiInput owns pointer visibility and resyncs Alt after modal
	# suppression. Keep the cached mode as fallback for title/non-runner screens.
	if not mouse_mode_restored_by_chibi_input:
		Input.mouse_mode = _mouse_mode_before_report


func _restore_previous_focus() -> void:
	var viewport := get_viewport()
	var previous := _previous_focus.get_ref() as Control if _previous_focus != null else null
	_previous_focus = null
	if is_instance_valid(previous) and previous.is_inside_tree() \
		and previous.is_visible_in_tree() and previous.focus_mode != Control.FOCUS_NONE:
		previous.grab_focus()
	else:
		viewport.gui_release_focus()
