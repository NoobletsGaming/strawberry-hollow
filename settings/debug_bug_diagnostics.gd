extends Node
class_name DebugBugDiagnostics

## Capture-time, privacy-conscious runtime diagnostics for the desktop debug reporter.

const ACTION_WINDOW_MSEC := 60_000
const MAX_ACTION_EVENTS := 256
const BUILD_INFO_FILENAME := "build_info.json"
const LEVEL_CAMERA_CONTROLLER_PROPERTY: StringName = &"_camera_ctrl"
const LEVEL_TOUCH_HUD_PROPERTY: StringName = &"_touch_hud"
const ALLOWED_DETAIL_KEYS := [
	"active", "amount", "area", "cell", "count", "direction", "from", "item",
	"outcome", "result", "scene", "slot", "source", "stage", "state", "to",
]
const OBSERVED_INPUT_ACTIONS: Array[StringName] = [
	&"open_map", &"open_journal", &"open_inventory",
	&"toggle_touch", &"hotbar_slot_1", &"hotbar_slot_2", &"hotbar_slot_3",
	&"hotbar_slot_4", &"hotbar_slot_5", &"hotbar_slot_6",
]


class BoundedGodotLogger extends Logger:
	const WINDOW_MSEC := 60_000
	const MAX_EVENTS := 128
	const MAX_MESSAGE_CHARS := 700

	var _mutex := Mutex.new()
	var _events: Array[Dictionary] = []


	func _log_message(message: String, error: bool) -> void:
		if not error:
			return
		_append({
			"severity": "error",
			"message": _scrub_log_text(message),
		})


	func _log_error(
		function: String,
		file: String,
		line: int,
		code: String,
		rationale: String,
		_editor_notify: bool,
		error_type: int,
		_script_backtraces: Array[ScriptBacktrace]
	) -> void:
		var severity := "warning" if error_type == Logger.ERROR_TYPE_WARNING else "error"
		var message := rationale if not rationale.is_empty() else code
		var source := _safe_source(file)
		var source_line := maxi(line, 0)
		var source_function := _safe_token(function)
		var engine_source := source
		var engine_line := maxi(line, 0)
		var gdscript_backtrace: ScriptBacktrace
		for backtrace: ScriptBacktrace in _script_backtraces:
			if backtrace.get_language_name() == "GDScript":
				gdscript_backtrace = backtrace
				break
		if gdscript_backtrace != null and gdscript_backtrace.get_frame_count() > 0:
			var script_source := _safe_source(gdscript_backtrace.get_frame_file(0))
			if script_source.begins_with("res://"):
				source = script_source
				source_line = gdscript_backtrace.get_frame_line(0)
				source_function = _safe_token(gdscript_backtrace.get_frame_function(0))
		_append({
			"severity": severity,
			"message": _scrub_log_text(message),
			"source": source,
			"line": source_line,
			"function": source_function,
			"engine_source": engine_source,
			"engine_line": engine_line,
			"error_type": error_type,
		})


	func recent_events(now_msec: int) -> Array[Dictionary]:
		_mutex.lock()
		_prune_locked(now_msec)
		var copy: Array[Dictionary] = _events.duplicate(true)
		_mutex.unlock()
		return copy


	func _append(event: Dictionary) -> void:
		var now_msec := Time.get_ticks_msec()
		var entry := event.duplicate(true)
		entry["time_msec"] = now_msec
		_mutex.lock()
		_events.append(entry)
		_prune_locked(now_msec)
		_mutex.unlock()


	func _prune_locked(now_msec: int) -> void:
		var cutoff := now_msec - WINDOW_MSEC
		while not _events.is_empty() and int(_events[0].get("time_msec", 0)) < cutoff:
			_events.pop_front()
		while _events.size() > MAX_EVENTS:
			_events.pop_front()


	func _scrub_log_text(raw_text: String) -> String:
		var text := raw_text.replace("\r", " ")
		text = _replace_regex(text, "(?i)user://[^\\s]*", "<user-file>")
		text = _replace_regex(text, "\\b(?:[0-9]{1,3}\\.){3}[0-9]{1,3}(?::[0-9]{1,5})?\\b", "<address>")
		text = _replace_regex(text, "(?i)\\b(?:[0-9a-f]{0,4}:){2,7}[0-9a-f]{0,4}\\b", "<address>")
		if text.length() > MAX_MESSAGE_CHARS:
			text = text.substr(0, MAX_MESSAGE_CHARS) + "…"
		return text.strip_edges()


	func _replace_regex(text: String, pattern: String, replacement: String) -> String:
		var regex := RegEx.new()
		if regex.compile(pattern) != OK:
			return text
		return regex.sub(text, replacement, true)


	func _safe_source(file_path: String) -> String:
		var resource_start := file_path.find("res://")
		if resource_start >= 0:
			return file_path.substr(resource_start).substr(0, 220)
		if file_path.begins_with("user://"):
			return "<user-file>"
		return file_path.get_file().substr(0, 120)


	func _safe_token(raw_value: String) -> String:
		var result := ""
		for index in range(mini(raw_value.length(), 100)):
			var character := raw_value.substr(index, 1)
			var codepoint := character.unicode_at(0)
			if (codepoint >= 48 and codepoint <= 57) \
					or (codepoint >= 65 and codepoint <= 90) \
					or (codepoint >= 97 and codepoint <= 122) \
					or codepoint in [45, 46, 95]:
				result += character
		return result.substr(0, 72)


var _logger: BoundedGodotLogger
var _recent_actions: Array[Dictionary] = []
var _build_info: Dictionary = {}
var _observed_scene: Node
var _observed_runner: ChibiPlayer
var _observed_input: Node
var _observed_streamer: Node
var _last_scene_path := ""
var _last_menu_open: Variant = null
var _last_title_menu_page := ""
var _last_atlas_destination := ""


func _init() -> void:
	_logger = BoundedGodotLogger.new()
	OS.add_logger(_logger)
	_build_info = _load_build_info()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sync_scene_observers()


func _exit_tree() -> void:
	if _logger != null:
		OS.remove_logger(_logger)


func _process(_delta: float) -> void:
	_sync_scene_observers()
	_observe_title_menu_page()
	_observe_named_input_actions()
	_observe_menu_state()
	_prune_actions(Time.get_ticks_msec())


## Add a meaningful, named event. Details are restricted to safe labels and scalar values.
func record_action(action_name: String, details: Dictionary = {}) -> void:
	var safe_action := _safe_label(action_name)
	if safe_action.is_empty():
		return
	var event := {
		"time_msec": Time.get_ticks_msec(),
		"action": safe_action,
	}
	var safe_details := _safe_action_details(details)
	if not safe_details.is_empty():
		event["details"] = safe_details
	_recent_actions.append(event)
	_prune_actions(int(event["time_msec"]))


## Return a JSON-ready snapshot of the current game and the preceding minute.
func capture_snapshot() -> Dictionary:
	_sync_scene_observers()
	_observe_title_menu_page()
	_observe_menu_state()
	var scene := get_tree().current_scene if get_tree() != null else null
	var menu_open: Variant = _read_menu_open()
	return {
		"captured_at_utc": Time.get_datetime_string_from_system(true, true),
		"build": _build_info.duplicate(true),
		"runtime": _runtime_snapshot(),
		"scene": _scene_snapshot(scene, menu_open),
		"player": _player_snapshot(),
		"world": _world_snapshot(),
		"recent_actions": _recent_actions_snapshot(),
		"godot_logs": _logger.recent_events(Time.get_ticks_msec()) if _logger != null else [],
	}


func _sync_scene_observers() -> void:
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	if scene == _observed_scene:
		return
	_observed_scene = scene
	_observed_runner = _find_runner(scene)
	_observed_input = null
	if is_instance_valid(scene):
		for hud in scene.find_children("*", "CanvasLayer", true, false):
			if hud is TouchControlsHUD:
				_observed_input = _get_property(hud, &"chibi_input") as Node
				break
	_observed_streamer = null
	var scene_path := String(scene.scene_file_path) if is_instance_valid(scene) else ""
	if scene_path != _last_scene_path:
		_last_scene_path = scene_path
		if is_instance_valid(scene):
			record_action("scene_changed", {"scene": String(scene.name)})
	if is_instance_valid(_observed_input):
		_connect_signal(_observed_input, &"diagnostic_action", Callable(self, "_on_input_action"))
	if is_instance_valid(_observed_runner):
		_connect_signal(_observed_runner.chibi, &"motion_updated", Callable(self, "_on_motion_updated"))
		var current_state := _observed_runner.get_read_view().get_movement_mode()
		if not current_state.is_empty():
			record_action("runner_state_observed", {"state": current_state})
	_bind_valley_observers(scene)
	_bind_lan_observer()
	_last_menu_open = _read_menu_open()


func _bind_valley_observers(scene: Node) -> void:
	if not is_instance_valid(scene):
		return
	_observed_streamer = _get_property(scene, &"_chunk_streamer") as Node
	if is_instance_valid(_observed_streamer):
		_connect_signal(_observed_streamer, &"chunk_activated", Callable(self, "_on_chunk_activated"))
		_connect_signal(_observed_streamer, &"chunk_retiring", Callable(self, "_on_chunk_retiring"))
		_connect_signal(_observed_streamer, &"chunk_failed", Callable(self, "_on_chunk_failed"))


func _bind_lan_observer() -> void:
	var lan := get_node_or_null("/root/ColonyLan")
	if not is_instance_valid(lan):
		return
	_connect_signal(lan, &"connection_state_changed", Callable(self, "_on_lan_connection_state_changed"))
	_connect_signal(lan, &"host_availability_changed", Callable(self, "_on_lan_host_availability_changed"))
	_connect_signal(lan, &"guest_state_changed", Callable(self, "_on_lan_guest_state_changed"))


func _connect_signal(source: Object, signal_name: StringName, callback: Callable) -> void:
	if source.has_signal(signal_name) and not source.is_connected(signal_name, callback):
		source.connect(signal_name, callback)


func _find_runner(scene: Node) -> ChibiPlayer:
	if not is_instance_valid(scene):
		return null
	if scene is ChibiPlayer:
		return scene as ChibiPlayer
	for candidate in scene.find_children("*", "Node3D", true, false):
		if candidate is ChibiPlayer:
			return candidate as ChibiPlayer
	return null


func _observe_named_input_actions() -> void:
	var menu_open: Variant = _read_menu_open()
	if menu_open == true:
		return
	var viewport := get_viewport()
	var focus_owner := viewport.gui_get_focus_owner() if viewport != null else null
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return
	for action: StringName in OBSERVED_INPUT_ACTIONS:
		if InputMap.has_action(action) and Input.is_action_just_pressed(action):
			var name := String(action)
			if name.begins_with("hotbar_slot_"):
				record_action("hotbar_slot_selected", {"slot": name.trim_prefix("hotbar_slot_")})
			else:
				record_action("input_action", {"result": name})


func _observe_menu_state() -> void:
	var menu_open: Variant = _read_menu_open()
	if not menu_open is bool:
		_last_menu_open = null
		return
	if _last_menu_open == null:
		_last_menu_open = menu_open
		return
	if menu_open != _last_menu_open:
		record_action("menu_opened" if menu_open == true else "menu_closed")
		_last_menu_open = menu_open


func _observe_title_menu_page() -> void:
	var tree := get_tree()
	var scene := tree.current_scene if tree != null else null
	if not is_instance_valid(scene) or String(scene.scene_file_path) != "res://ui/menu/main_menu.tscn":
		_last_title_menu_page = ""
		_last_atlas_destination = ""
		return
	var menu_state := _scene_snapshot(scene, _read_menu_open())
	var page := _as_string(menu_state.get("menu_page", ""))
	if not page.is_empty() and not _last_title_menu_page.is_empty() and page != _last_title_menu_page:
		record_action("title_menu_page_changed", {"from": _last_title_menu_page, "to": page})
	_last_title_menu_page = page
	var destination := _as_string(menu_state.get("selected_destination", ""))
	if page == "roaming_atlas" and destination != _last_atlas_destination:
		if not _last_atlas_destination.is_empty() and not destination.is_empty():
			record_action("atlas_destination_changed", {"area": destination})
		_last_atlas_destination = destination
	elif page != "roaming_atlas":
		_last_atlas_destination = ""


func _on_input_action(action_name: StringName, detail: StringName) -> void:
	var details: Dictionary = {"direction": detail} if not detail.is_empty() else {}
	record_action(String(action_name), details)


var _last_observed_motion := ""

func _on_motion_updated(_snapshot: ShCharacterSnapshot) -> void:
	if not is_instance_valid(_observed_runner):
		return
	var state := _observed_runner.get_read_view().get_movement_mode()
	if state != _last_observed_motion:
		record_action("runner_state_changed", {"from": _last_observed_motion, "to": state})
		_last_observed_motion = state


func _on_chunk_activated(cell: Vector2i, _chunk: Node3D) -> void:
	record_action("chunk_loaded", {"cell": _cell_label(cell)})


func _on_chunk_retiring(cell: Vector2i, _chunk: Node3D) -> void:
	record_action("chunk_unloaded", {"cell": _cell_label(cell)})


func _on_chunk_failed(cell: Vector2i, _reason: String) -> void:
	record_action("chunk_load_failed", {"cell": _cell_label(cell)})


func _on_lan_connection_state_changed(state: StringName, _reason: StringName) -> void:
	record_action("lan_connection_state_changed", {"state": state})


func _on_lan_host_availability_changed(available: bool, _port: int, _reason: StringName) -> void:
	record_action("lan_host_availability_changed", {"active": available})


func _on_lan_guest_state_changed(_peer_id: int, state: StringName, _reason: StringName) -> void:
	record_action("lan_guest_state_changed", {"state": state})


func _runtime_snapshot() -> Dictionary:
	var viewport_size := Vector2i.ZERO
	if get_viewport() != null:
		var visible_size := get_viewport().get_visible_rect().size
		viewport_size = Vector2i(roundi(visible_size.x), roundi(visible_size.y))
	var window_size := DisplayServer.window_get_size()
	return {
		"platform": OS.get_name(),
		"display_server": DisplayServer.get_name(),
		"godot_version": _as_string(Engine.get_version_info().get("string", "")),
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"gpu": RenderingServer.get_video_adapter_name(),
		"gpu_vendor": RenderingServer.get_video_adapter_vendor(),
		"window_size": _vector2i_json(window_size),
		"viewport_size": _vector2i_json(viewport_size),
		"fps": Engine.get_frames_per_second(),
		"paused": get_tree() != null and get_tree().paused,
	}


func _scene_snapshot(scene: Node, menu_open: Variant) -> Dictionary:
	if not is_instance_valid(scene):
		return {"path": "", "name": "", "menu_page": "unknown", "menu_open": menu_open}
	var menu_page := "gameplay"
	var selected_destination := ""
	if String(scene.scene_file_path) == "res://ui/menu/main_menu.tscn":
		var atlas_preview := _get_property(scene, &"_atlas_preview") as Node
		if is_instance_valid(atlas_preview):
			menu_page = "roaming_atlas"
			selected_destination = _as_string(_get_property(atlas_preview, &"selected_destination_id", ""))
		elif is_instance_valid(scene.find_child("OptionsBook", true, false)):
			menu_page = "options"
		else:
			menu_page = "title"
	elif menu_open == true:
		var hud := _get_property(scene, LEVEL_TOUCH_HUD_PROPERTY) as Node
		var pause_open := _as_bool(_get_property(hud, &"menu_open", false))
		var expression_picker := _get_property(hud, &"_expression_picker") as Node
		if pause_open or (get_tree() != null and get_tree().paused):
			menu_page = "pause_menu"
		elif is_instance_valid(expression_picker) and _as_bool(_get_property(expression_picker, &"_is_open", false)):
			menu_page = "expressions"
		else:
			menu_page = "gameplay_modal"
	return {
		"path": String(scene.scene_file_path),
		"name": String(scene.name),
		"menu_page": menu_page,
		"selected_destination": _safe_label(selected_destination),
		"menu_open": menu_open,
		"paused": get_tree() != null and get_tree().paused,
	}


func _player_snapshot() -> Dictionary:
	if not is_instance_valid(_observed_runner):
		return {}
	var runner := _observed_runner
	var read_view := runner.get_read_view()
	var runner_position := read_view.get_world_position()
	var camera_data := {}
	var camera_controller := _get_property(_observed_scene, LEVEL_CAMERA_CONTROLLER_PROPERTY) as Node
	if is_instance_valid(camera_controller):
		var camera := _get_property(camera_controller, &"active_camera") as Camera3D
		if not is_instance_valid(camera) and get_viewport() != null:
			camera = get_viewport().get_camera_3d()
		if is_instance_valid(camera):
			camera_data = {
				"position": _vector3_json(camera.global_position),
				"rotation": _vector3_json(camera.global_rotation),
			}
	else:
		var viewport := get_viewport()
		var viewport_camera := viewport.get_camera_3d() if viewport != null else null
		if is_instance_valid(viewport_camera):
			camera_data = {
				"position": _vector3_json(viewport_camera.global_position),
				"rotation": _vector3_json(viewport_camera.global_rotation),
			}
	var carry_presenter := runner.get_parent().find_child("CarryAdapter", true, false) as Node
	var carried_item := ""
	var carry_state := "none"
	if is_instance_valid(carry_presenter):
		var selected_item := _as_string(_get_property(carry_presenter, &"selected_item_id", ""))
		var selected_root := _get_property(carry_presenter, &"selected_root") as Node3D
		var acknowledgement_root := _get_property(carry_presenter, &"acknowledgement_root") as Node3D
		if is_instance_valid(acknowledgement_root) and acknowledgement_root.visible:
			carried_item = _as_string(_get_property(carry_presenter, &"acknowledgement_item_id", ""))
			carry_state = "pickup_acknowledgement"
		elif is_instance_valid(selected_root) and selected_root.visible:
			carried_item = selected_item
			carry_state = "held"
	return {
		"position": _vector3_json(runner_position),
		"velocity": _vector3_json(runner.chibi.velocity),
		"state": read_view.get_movement_mode(),
		"animation": _as_string(_get_property(runner, &"current_anim_label", "")),
		"flow": _finite_number(_get_property(runner, &"flow_level", 0.0)),
		"on_floor": read_view.is_grounded(),
		"carried_item": carried_item,
		"carry_state": carry_state,
		"camera": camera_data,
	}


func _world_snapshot() -> Dictionary:
	var world_data := {}
	var streamer := _observed_streamer
	if is_instance_valid(streamer):
		var cells: Array = []
		if streamer.has_method("get_loaded_cells"):
			for cell in streamer.call("get_loaded_cells"):
				cells.append(_vector2i_json(cell))
		world_data["loaded_chunks"] = cells
		if is_instance_valid(_observed_runner) and streamer.has_method("cell_for_position"):
			var runner_position := _observed_runner.get_read_view().get_world_position()
			world_data["current_cell"] = _vector2i_json(
				streamer.call("cell_for_position", runner_position)
			)
	world_data["lan"] = _lan_snapshot()
	return world_data


func _lan_snapshot() -> Dictionary:
	var lan := get_node_or_null("/root/ColonyLan")
	if not is_instance_valid(lan):
		return {"role": "solo", "state": "unavailable"}
	var is_host := _as_bool(lan.call("is_host")) if lan.has_method("is_host") else false
	var is_guest := _as_bool(lan.call("is_guest")) if lan.has_method("is_guest") else false
	var role := "host" if is_host else ("guest" if is_guest else "solo")
	return {
		"role": role,
		"state": _safe_label(_as_string(_get_property(lan, &"connection_state", ""))),
	}


func _read_menu_open() -> Variant:
	if is_instance_valid(_observed_input) and _observed_input.has_method("is_menu_open"):
		return _as_bool(_observed_input.call("is_menu_open"))
	var hud := _get_property(_observed_scene, LEVEL_TOUCH_HUD_PROPERTY) as Node
	if is_instance_valid(hud):
		return _as_bool(_get_property(hud, &"menu_open", false))
	return null


func _recent_actions_snapshot() -> Array[Dictionary]:
	_prune_actions(Time.get_ticks_msec())
	return _recent_actions.duplicate(true)


func _prune_actions(now_msec: int) -> void:
	var cutoff := now_msec - ACTION_WINDOW_MSEC
	while not _recent_actions.is_empty() and int(_recent_actions[0].get("time_msec", 0)) < cutoff:
		_recent_actions.pop_front()
	while _recent_actions.size() > MAX_ACTION_EVENTS:
		_recent_actions.pop_front()


func _safe_action_details(details: Dictionary) -> Dictionary:
	var safe: Dictionary = {}
	for key_variant in details.keys():
		var key := String(key_variant).to_lower()
		if key not in ALLOWED_DETAIL_KEYS:
			continue
		var value: Variant = details[key_variant]
		match typeof(value):
			TYPE_BOOL, TYPE_INT:
				safe[key] = value
			TYPE_FLOAT:
				if is_finite(value):
					safe[key] = value
			TYPE_STRING, TYPE_STRING_NAME:
				safe[key] = _safe_label(String(value))
			TYPE_VECTOR2I:
				safe[key] = _vector2i_json(value)
	return safe


func _safe_label(raw_value: String) -> String:
	if raw_value.contains("://") or _contains_ip_address(raw_value):
		return ""
	var result := ""
	for index in range(mini(raw_value.length(), 120)):
		var character := raw_value.substr(index, 1)
		var codepoint := character.unicode_at(0)
		if (codepoint >= 48 and codepoint <= 57) \
				or (codepoint >= 65 and codepoint <= 90) \
				or (codepoint >= 97 and codepoint <= 122) \
				or codepoint in [45, 46, 95]:
			result += character
	return result.substr(0, 72)


func _contains_ip_address(value: String) -> bool:
	var ipv4 := RegEx.new()
	if ipv4.compile("\\b(?:[0-9]{1,3}\\.){3}[0-9]{1,3}(?::[0-9]{1,5})?\\b") == OK \
			and ipv4.search(value) != null:
		return true
	var ipv6 := RegEx.new()
	return ipv6.compile("(?i)\\b(?:[0-9a-f]{0,4}:){2,7}[0-9a-f]{0,4}\\b") == OK \
		and ipv6.search(value) != null


func _get_property(object: Object, property_name: StringName, fallback: Variant = null) -> Variant:
	if not is_instance_valid(object):
		return fallback
	for property_info in object.get_property_list():
		if StringName(property_info.get("name", "")) == property_name:
			return object.get(property_name)
	return fallback


func _vector3_json(value: Vector3) -> Array[float]:
	if not value.is_finite():
		return [0.0, 0.0, 0.0]
	return [value.x, value.y, value.z]


func _vector2i_json(value: Vector2i) -> Array[int]:
	return [value.x, value.y]


func _cell_label(cell: Vector2i) -> String:
	return "%d_%d" % [cell.x, cell.y]


func _finite_number(value: Variant) -> float:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return 0.0
	var number := float(value)
	return number if is_finite(number) else 0.0


func _as_bool(value: Variant, fallback: bool = false) -> bool:
	return value if value is bool else fallback


func _as_string(value: Variant, fallback: String = "") -> String:
	return String(value) if value is String or value is StringName else fallback


func _load_build_info() -> Dictionary:
	var sidecar_path := OS.get_executable_path().get_base_dir().path_join(BUILD_INFO_FILENAME)
	if not FileAccess.file_exists(sidecar_path):
		return {}
	var file := FileAccess.open(sidecar_path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return _parse_build_info(parsed)


func _parse_build_info(parsed: Variant) -> Dictionary:
	if not parsed is Dictionary:
		return {}
	var info: Dictionary = parsed
	var schema_value: Variant = info.get("schema_version", null)
	if typeof(schema_value) not in [TYPE_INT, TYPE_FLOAT]:
		return {}
	if float(schema_value) != 1.0:
		return {}
	var schema_version := int(schema_value)
	if schema_version != 1:
		return {}
	var dirty: Variant = info.get("git_worktree_dirty", null)
	if not (dirty is bool or dirty == null):
		dirty = null
	var revision: Variant = info.get("git_revision", null)
	if revision is String or revision is StringName:
		revision = _safe_label(String(revision))
		if String(revision).is_empty():
			revision = null
	else:
		revision = null
	return {
		"schema_version": schema_version,
		"target": _sidecar_string(info, "target", 64),
		"preset": _sidecar_string(info, "preset", 64),
		"export_mode": _sidecar_string(info, "export_mode", 24),
		"built_at_utc": _sidecar_string(info, "built_at_utc", 40),
		"godot_version": _sidecar_string(info, "godot_version", 40),
		"git_revision": revision,
		"git_worktree_dirty": dirty,
	}


func _sidecar_string(info: Dictionary, field: String, max_length: int) -> String:
	var value: Variant = info.get(field, "")
	if not (value is String or value is StringName):
		return ""
	return String(value).replace("\r", " ").replace("\n", " ").substr(0, max_length)
