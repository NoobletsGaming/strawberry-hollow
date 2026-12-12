class_name LanRegionTransferOverlay
extends Node
## Keeps a guest's region choice alive while the source level is unloaded.

const CLOUD_TRANSITION_SCRIPT := preload("res://ui/menu/atlas/atlas_cloud_transition.gd")
const OFFER_DIALOG_SCRIPT_PATH := "res://ui/hud/lan_transfer_offer_dialog.gd"
const ATLAS_CATALOG_SCRIPT := preload("res://ui/menu/atlas/atlas_catalog.gd")
const MAIN_MENU_SCRIPT_PATH := "res://ui/menu/scripts/main_menu.gd"
const MAIN_MENU_SCENE_PATH := "res://ui/menu/main_menu.tscn"

var _lan: Object
var _source_region_id: StringName = &""
var _offered_destination_id: StringName = &""
var _source_scene: Node
var _source_scene_path := ""
var _clouds: CanvasLayer
var _dialog_layer: CanvasLayer
var _dialog: Control
var _active := false
var _source_unloaded := false
var _transfer_started := false
var _cancelled := false
var _session_ended := false
var _response_sent := false
var _notice := ""
var _notice_delivered := false
var _load_path := ""
var _load_destination_id: StringName = &""
var _load_is_transfer := false
var _touch_pressed_target: StringName = &""
var _touch_id := -1
var _mouse_pressed_target: StringName = &""
var _reveal_started := false
var _suspended_input_nodes: Dictionary[int, Dictionary] = {}


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func present_offer(lan: Object, source_region_id: StringName,
		destination_id: StringName, source_scene: Node) -> bool:
	if _active or not is_instance_valid(lan) or source_region_id.is_empty() \
			or destination_id.is_empty() or not is_instance_valid(source_scene):
		return false
	if not lan.has_method("suspend_guest_region_for_offer") \
			or not bool(lan.call("suspend_guest_region_for_offer", source_region_id)):
		return false
	_lan = lan
	_source_region_id = source_region_id
	_offered_destination_id = destination_id
	_source_scene = source_scene
	_source_scene_path = source_scene.scene_file_path
	_active = true
	_connect_runtime_signals()
	if not _create_surfaces():
		_disconnect_runtime_signals()
		_active = false
		if _lan.has_method("attach_region"):
			_lan.call("attach_region", _source_region_id, null,
				int(ProjectSettings.get_setting("chibi/lan/port", 24777)))
		return false
	_suspend_current_scene_input()
	return true


func is_offer_active() -> bool:
	return _active and not _reveal_started


func _create_surfaces() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	_clouds = CLOUD_TRANSITION_SCRIPT.new() as CanvasLayer
	_clouds.name = "LanRegionTransferClouds"
	_clouds.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(_clouds)
	_clouds.call("set_loading_card_enabled", false)
	_clouds.call("cover", "")

	_dialog_layer = CanvasLayer.new()
	_dialog_layer.name = "LanRegionTransferDialogLayer"
	_dialog_layer.layer = 121
	_dialog_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child(_dialog_layer)
	var dialog_script := load(OFFER_DIALOG_SCRIPT_PATH) as GDScript
	if dialog_script == null:
		push_error("Could not load the LAN region transfer dialog.")
		_free_surfaces()
		return false
	_dialog = dialog_script.new() as Control
	if _dialog == null:
		_free_surfaces()
		return false
	_dialog.name = "LanTransferOfferDialog"
	_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	var dialog_constants := dialog_script.get_script_constant_map()
	if dialog_constants.has("CLOUD_BACKDROP_SCRIM_COLOR"):
		for property: Dictionary in _dialog.get_property_list():
			if property.get("name") == "scrim_color":
				_dialog.set("scrim_color", dialog_constants["CLOUD_BACKDROP_SCRIM_COLOR"])
				break
	_dialog_layer.add_child(_dialog)
	if _dialog.has_signal("response_requested"):
		_dialog.connect("response_requested", Callable(self, "_on_dialog_response"))
	_dialog.call("present", _region_name(_offered_destination_id))
	return true


func _free_surfaces() -> void:
	if is_instance_valid(_clouds):
		_clouds.queue_free()
	_clouds = null
	if is_instance_valid(_dialog_layer):
		_dialog_layer.queue_free()
	_dialog_layer = null
	_dialog = null


func _connect_runtime_signals() -> void:
	for signal_name: StringName in [
		&"region_transfer_started", &"region_transfer_offer_cancelled", &"guest_session_ended",
	]:
		var callback := Callable(self, "_on_" + String(signal_name))
		if _lan.has_signal(signal_name) and not _lan.is_connected(signal_name, callback):
			_lan.connect(signal_name, callback)


func _disconnect_runtime_signals() -> void:
	if not is_instance_valid(_lan):
		return
	for signal_name: StringName in [
		&"region_transfer_started", &"region_transfer_offer_cancelled", &"guest_session_ended",
	]:
		var callback := Callable(self, "_on_" + String(signal_name))
		if _lan.has_signal(signal_name) and _lan.is_connected(signal_name, callback):
			_lan.disconnect(signal_name, callback)


func _exit_tree() -> void:
	_disconnect_runtime_signals()
	_restore_suspended_scene_input()


func _process(_delta: float) -> void:
	if not _active or not is_inside_tree():
		return
	_suspend_current_scene_input()
	_restore_offer_focus_if_needed()
	if _load_path.is_empty():
		if not _source_unloaded and not _transfer_started and not _cancelled:
			if _clouds_covered():
				_open_atlas_behind_offer()
		elif _session_ended and _source_unloaded and not _reveal_started \
				and _atlas_preview_from_current_menu() != null:
			_reveal_and_finish()
		return
	_poll_scene_load()


func _restore_offer_focus_if_needed() -> void:
	if not is_instance_valid(_dialog) or not _dialog.is_visible_in_tree():
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var focused := viewport.gui_get_focus_owner()
	if focused == null or not _dialog.is_ancestor_of(focused):
		_dialog.call("focus_offer")


func _input(event: InputEvent) -> void:
	if not _active or not is_instance_valid(_dialog):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_handle_mouse_choice(event)
		return
	if event is not InputEventScreenTouch:
		return
	var follow_button := _dialog.find_child("FollowButton", true, false) as Control
	var disconnect_button := _dialog.find_child("DisconnectButton", true, false) as Control
	if event.pressed:
		if _touch_id >= 0:
			return
		_touch_pressed_target = &""
		if is_instance_valid(follow_button) and follow_button.is_visible_in_tree() \
				and follow_button.get_global_rect().has_point(event.position):
			_touch_pressed_target = &"follow"
		elif is_instance_valid(disconnect_button) and disconnect_button.is_visible_in_tree() \
				and disconnect_button.get_global_rect().has_point(event.position):
			_touch_pressed_target = &"disconnect"
		if not _touch_pressed_target.is_empty():
			_touch_id = event.index
			get_viewport().set_input_as_handled()
		return
	if _touch_pressed_target.is_empty() or event.index != _touch_id:
		return
	var pressed_target := _touch_pressed_target
	_touch_pressed_target = &""
	_touch_id = -1
	var follow := pressed_target == &"follow"
	var button := follow_button if follow else disconnect_button
	if is_instance_valid(button) and button.is_visible_in_tree() \
			and button.get_global_rect().has_point(event.position):
		_dialog.call("respond", follow)
	get_viewport().set_input_as_handled()


func _handle_mouse_choice(event: InputEventMouseButton) -> void:
	var follow_button := _dialog.find_child("FollowButton", true, false) as Control
	var disconnect_button := _dialog.find_child("DisconnectButton", true, false) as Control
	if event.pressed:
		_mouse_pressed_target = _choice_at(event.position, follow_button, disconnect_button)
		if not _mouse_pressed_target.is_empty():
			get_viewport().set_input_as_handled()
		return
	if _mouse_pressed_target.is_empty():
		return
	var target := _mouse_pressed_target
	_mouse_pressed_target = &""
	var follow := target == &"follow"
	var button := follow_button if follow else disconnect_button
	if is_instance_valid(button) and button.is_visible_in_tree() \
			and button.get_global_rect().has_point(event.position):
		_dialog.call("respond", follow)
	get_viewport().set_input_as_handled()


func _choice_at(position: Vector2, follow_button: Control, disconnect_button: Control) -> StringName:
	if is_instance_valid(follow_button) and follow_button.is_visible_in_tree() \
			and follow_button.get_global_rect().has_point(position):
		return &"follow"
	if is_instance_valid(disconnect_button) and disconnect_button.is_visible_in_tree() \
			and disconnect_button.get_global_rect().has_point(position):
		return &"disconnect"
	return &""


func _on_dialog_response(follow: bool) -> void:
	if not _active or _response_sent or not is_instance_valid(_lan):
		return
	_response_sent = true
	# This network response must not wait for the Atlas or destination scene to load.
	if _lan.has_method("respond_to_region_transfer"):
		_lan.call("respond_to_region_transfer", follow)


func _on_region_transfer_started(destination_id: StringName) -> void:
	if not _active:
		return
	if not _region_is_playable(destination_id):
		_fail_transfer(&"destination_not_playable")
		return
	_transfer_started = true
	_offered_destination_id = destination_id
	if is_instance_valid(_dialog):
		_dialog.hide()
	_begin_scene_load(destination_id, true)


func _on_region_transfer_offer_cancelled(_destination_id: StringName) -> void:
	if not _active:
		return
	_cancelled = true
	if is_instance_valid(_dialog):
		_dialog.hide()
	if not _source_unloaded:
		if is_instance_valid(_lan) and _lan.has_method("attach_region"):
			_lan.call("attach_region", _source_region_id, null,
				int(ProjectSettings.get_setting("chibi/lan/port", 24777)))
		_reveal_and_finish()
		return
	_begin_scene_load(_source_region_id, false)


func _on_guest_session_ended(reason: StringName) -> void:
	if not _active:
		return
	_session_ended = true
	_transfer_started = false
	_load_path = ""
	_notice = _session_end_notice(reason)
	if is_instance_valid(_dialog):
		_dialog.hide()


func _open_atlas_behind_offer() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var current_scene := tree.current_scene
	if current_scene == null:
		return
	if current_scene == _source_scene:
		_request_atlas_return(_source_region_id)
		var error := tree.change_scene_to_file(MAIN_MENU_SCENE_PATH)
		if error != OK:
			push_warning("Could not open the Atlas after a LAN transfer offer: %s" % error_string(error))
			if is_instance_valid(_lan):
				_lan.call("attach_region", _source_region_id, null,
					int(ProjectSettings.get_setting("chibi/lan/port", 24777)))
			_reveal_and_finish()
			return
		_source_unloaded = true
	elif current_scene.scene_file_path == MAIN_MENU_SCENE_PATH:
		_source_unloaded = true


func _begin_scene_load(region_id: StringName, transfer: bool) -> void:
	var scene_path := _scene_path_for_region(region_id)
	if scene_path.is_empty():
		if transfer:
			_fail_transfer(&"destination_not_playable")
		else:
			_reveal_and_finish()
		return
	_load_destination_id = region_id
	_load_is_transfer = transfer
	var request_error := ResourceLoader.load_threaded_request(scene_path, "PackedScene", false)
	if request_error != OK and request_error != ERR_BUSY:
		if transfer:
			_fail_transfer(&"destination_load_failed")
		else:
			_finish_cancel_reload_failure()
		return
	_load_path = scene_path


func _poll_scene_load() -> void:
	var progress: Array = []
	var status := ResourceLoader.load_threaded_get_status(_load_path, progress)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS or not _clouds_covered():
		return
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		_load_path = ""
		if _load_is_transfer:
			_fail_transfer(&"destination_load_failed")
		else:
			_finish_cancel_reload_failure()
		return
	var packed_scene := ResourceLoader.load_threaded_get(_load_path) as PackedScene
	_load_path = ""
	if packed_scene == null:
		if _load_is_transfer:
			_fail_transfer(&"destination_load_failed")
		else:
			_finish_cancel_reload_failure()
		return
	var tree := get_tree()
	if tree == null:
		return
	var change_error := tree.change_scene_to_packed(packed_scene)
	if change_error != OK:
		if _load_is_transfer:
			_fail_transfer(&"destination_load_failed")
		else:
			_finish_cancel_reload_failure()
		return
	_source_unloaded = true
	if _load_is_transfer:
		_finish_destination_arrival(_load_destination_id, tree)
	else:
		_finish_cancel_arrival(tree)


func _finish_destination_arrival(destination_id: StringName, tree: SceneTree) -> void:
	if not await _wait_for_current_scene(tree, _scene_path_for_region(destination_id)):
		_fail_transfer(&"destination_scene_unavailable")
		return
	if DisplayServer.get_name() == "headless":
		await tree.process_frame
	else:
		await RenderingServer.frame_post_draw
	if not is_instance_valid(self):
		return
	_reveal_and_finish()


func _finish_cancel_arrival(tree: SceneTree) -> void:
	if not await _wait_for_current_scene(tree, _source_scene_path):
		_finish_cancel_reload_failure()
		return
	if DisplayServer.get_name() == "headless":
		await tree.process_frame
	else:
		await RenderingServer.frame_post_draw
	if not is_instance_valid(self):
		return
	_reveal_and_finish()


func _wait_for_current_scene(tree: SceneTree, scene_path: String) -> bool:
	var deadline := Time.get_ticks_msec() + 8000
	while is_instance_valid(self) and Time.get_ticks_msec() < deadline:
		if tree.current_scene != null and tree.current_scene.scene_file_path == scene_path:
			return true
		await tree.process_frame
	return false


func _finish_cancel_reload_failure() -> void:
	_notice = "The host cancelled the move, but this region could not be reopened. Choose a destination from the Atlas."
	_session_ended = true
	_request_atlas_return(_source_region_id, _notice)
	var tree := get_tree()
	if tree != null:
		tree.change_scene_to_file(MAIN_MENU_SCENE_PATH)
	_source_unloaded = true


func _fail_transfer(reason: StringName) -> void:
	_load_path = ""
	if is_instance_valid(_lan) and _lan.has_method("fail_region_transfer"):
		_lan.call("fail_region_transfer", reason)
	else:
		_session_ended = true
		_notice = "The destination could not be opened. Choose a destination from the Atlas."


func _reveal_and_finish() -> void:
	if not is_instance_valid(self) or not _active or _reveal_started:
		return
	_reveal_started = true
	if _session_ended:
		await _wait_for_atlas_ready()
		if not is_instance_valid(self):
			return
		_deliver_notice()
	_active = false
	_disconnect_runtime_signals()
	_restore_suspended_scene_input()
	if is_instance_valid(_dialog):
		_dialog.hide()
	if is_instance_valid(_clouds):
		await _clouds.call("reveal")
	_finish_overlay()


func _wait_for_atlas_ready() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var deadline := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < deadline:
		if _atlas_preview_from_current_menu() != null:
			return
		await tree.process_frame


func _atlas_preview_from_current_menu() -> Control:
	var tree := get_tree()
	if tree == null or tree.current_scene == null \
			or tree.current_scene.scene_file_path != MAIN_MENU_SCENE_PATH \
			or not tree.current_scene.has_method("get_atlas_preview"):
		return null
	return tree.current_scene.call("get_atlas_preview") as Control


func _deliver_notice() -> void:
	if _notice_delivered or _notice.is_empty():
		return
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	var menu := tree.current_scene
	if menu.scene_file_path != MAIN_MENU_SCENE_PATH:
		return
	if menu.has_method("show_atlas_session_notice"):
		menu.call("show_atlas_session_notice", _notice)
		_notice_delivered = true
		return
	var atlas := _atlas_preview_from_current_menu()
	if atlas != null:
		atlas.call("show_session_notice", _notice)
		_notice_delivered = true


func _finish_overlay() -> void:
	_active = false
	_disconnect_runtime_signals()
	_restore_suspended_scene_input()
	if is_instance_valid(_clouds):
		_clouds.queue_free()
	_clouds = null
	if is_instance_valid(_dialog_layer):
		_dialog_layer.queue_free()
	_dialog_layer = null
	_dialog = null
	queue_free()


## Removes a previous offer surface before the next authenticated region offer.
func retire_for_new_offer() -> void:
	_active = false
	_disconnect_runtime_signals()
	_restore_suspended_scene_input()
	_free_surfaces()
	var parent := get_parent()
	if parent != null:
		parent.remove_child(self)
	queue_free()


func _suspend_current_scene_input() -> void:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return
	_suspend_input_recursive(tree.current_scene)


func _suspend_input_recursive(node: Node) -> void:
	var instance_id := node.get_instance_id()
	if not _suspended_input_nodes.has(instance_id):
		_suspended_input_nodes[instance_id] = {
			"node": weakref(node),
			"input": node.is_processing_input(),
			"unhandled": node.is_processing_unhandled_input(),
			"unhandled_key": node.is_processing_unhandled_key_input(),
			"shortcut": node.is_processing_shortcut_input(),
		}
	node.set_process_input(false)
	node.set_process_unhandled_input(false)
	node.set_process_unhandled_key_input(false)
	node.set_process_shortcut_input(false)
	for child in node.get_children():
		_suspend_input_recursive(child)


func _restore_suspended_scene_input() -> void:
	for instance_id: int in _suspended_input_nodes:
		var state: Dictionary = _suspended_input_nodes[instance_id]
		var node_ref := state.get("node") as WeakRef
		var node := node_ref.get_ref() as Node if node_ref != null else null
		if not is_instance_valid(node):
			continue
		node.set_process_input(bool(state.get("input", false)))
		node.set_process_unhandled_input(bool(state.get("unhandled", false)))
		node.set_process_unhandled_key_input(bool(state.get("unhandled_key", false)))
		node.set_process_shortcut_input(bool(state.get("shortcut", false)))
	_suspended_input_nodes.clear()


func _clouds_covered() -> bool:
	return is_instance_valid(_clouds) and bool(_clouds.call("is_covered"))


func _request_atlas_return(destination_id: StringName, notice: String = "") -> void:
	var menu_script := load(MAIN_MENU_SCRIPT_PATH) as Script
	if menu_script != null:
		menu_script.call("request_atlas_return", destination_id, notice)


func _region_is_playable(region_id: StringName) -> bool:
	return not _scene_path_for_region(region_id).is_empty()


func _scene_path_for_region(region_id: StringName) -> String:
	var catalog := ATLAS_CATALOG_SCRIPT.new()
	catalog.read_catalog()
	var record: Variant = catalog.destinations.get(region_id)
	return ATLAS_CATALOG_SCRIPT.launch_scene(record) \
		if record is Dictionary and ATLAS_CATALOG_SCRIPT.supports_lan(record) else ""


func _region_name(region_id: StringName) -> String:
	var catalog := ATLAS_CATALOG_SCRIPT.new()
	catalog.read_catalog()
	var record: Variant = catalog.destinations.get(region_id)
	if record is Dictionary:
		return str(record.get("title", String(region_id).replace("_", " ").capitalize()))
	return String(region_id).replace("_", " ").capitalize()


func _session_end_notice(reason: StringName) -> String:
	if reason in [&"transfer_declined", &"region_transfer_declined"]:
		return "You left the session. Choose a destination from the Atlas."
	if reason in [&"transfer_timeout", &"region_transfer_timeout"]:
		return "The Follow offer expired. Choose a destination from the Atlas."
	if reason in [&"host_exited", &"host_closed", &"host_left", &"host_private"]:
		return "Your friend left the session. Choose a destination from the Atlas."
	return "Your LAN session ended. Choose a destination from the Atlas."
