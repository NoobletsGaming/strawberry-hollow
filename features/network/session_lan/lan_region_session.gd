class_name LanRegionSession
extends Node

## Binds one playable region to the app-lifetime LAN runtime. The runtime keeps
## the authenticated session alive while a scene is replaced for a region move.

signal region_state_received(state: Dictionary)

const PresenceBridge := preload("res://features/network/session_lan/lan_presence_bridge.gd")
const AtlasPreviewScene := preload("res://ui/menu/atlas/atlas_preview.tscn")
const AtlasCatalog := preload("res://ui/menu/atlas/atlas_catalog.gd")
const AvatarScript := preload("res://features/network/session_lan/lan_avatar.gd")
const TransferOverlayScript := preload("res://features/network/session_lan/lan_region_transfer_overlay.gd")
const MAIN_MENU_SCRIPT_PATH := "res://ui/menu/scripts/main_menu.gd"
const MAIN_MENU_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const DEFAULT_STATUS_DURATION := 3.0
const POSE_INTERVAL := 0.05

var _lan: Node
var _runner: ParkourController
var _camera_ctrl: ChibiCameraController
var _hud: Node
var _player: ChibiPlayer
var _actor: Node3D
var _level_root: Node3D
var _player_inventory: PlayerInventory
var _player_hotbar: PlayerHotbar
var _bridge: RefCounted
var _region_id: StringName = &""
var _guest := false
var _attached := false
var _transfer_requested := false
var _transfer_started := false
var _guest_region_suspended := false
var _transfer_loading_path := ""
var _pose_timer := 0.0
var _avatars: Dictionary[int, LanAvatar] = {}
var _connected_companion_peers: Dictionary[int, bool] = {}
var _region_atlas_layer: CanvasLayer
var _region_atlas: Control
var _shown_transfer_seconds := 0
var _status_label: Label
var _status_time := 0.0
var _final_guest_exit := false
var _reconnect_visible := false
var _atlas_catalog_path := ""
var _atlas_destinations: Dictionary[StringName, Dictionary] = {}
var _atlas_default_id: StringName = &""


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func configure(runner: ParkourController, camera_ctrl: ChibiCameraController,
		touch_hud: TouchControlsHUD, region_id: StringName,
		spawn_transform: Transform3D) -> bool:
	if runner == null:
		return false
	_runner = runner
	_actor = runner
	_level_root = runner.get_parent() as Node3D
	_camera_ctrl = camera_ctrl
	return _configure(touch_hud, region_id, spawn_transform)


## Bind the Adaptive actor and journal to the same region session as the legacy
## runner. The journal adapter forwards only presentation and local input state.
func configure_player(player: ChibiPlayer, journal: Control, set_live_journal: Callable,
		region_id: StringName, spawn_transform: Transform3D, set_input_suppressed: Callable,
		inventory: PlayerInventory = null, hotbar: PlayerHotbar = null) -> bool:
	if (not is_instance_valid(player) or not is_instance_valid(player.chibi)
			or not is_instance_valid(journal)):
		return false
	_player = player
	_actor = player.chibi
	_level_root = player.get_parent() as Node3D
	_player_inventory = inventory
	_player_hotbar = hotbar
	var adapter := preload("res://features/network/session_lan/lan_journal_adapter.gd").new()
	adapter.name = "LanJournalAdapter"
	add_child(adapter)
	adapter.bind(journal, set_live_journal, set_input_suppressed)
	return _configure(adapter, region_id, spawn_transform)


func _configure(hud: Node, region_id: StringName, spawn_transform: Transform3D) -> bool:
	if not is_instance_valid(_actor) or region_id.is_empty() or not spawn_transform.is_finite():
		return false
	_hud = hud
	_region_id = region_id
	_lan = get_node_or_null("/root/ColonyLan")
	if not is_instance_valid(_lan):
		return false
	_guest = bool(_lan.call("is_guest"))
	_place_runner_at_spawn(spawn_transform)
	if not _guest:
		_bridge = PresenceBridge.new(spawn_transform)
	else:
		_bridge = null
	_publish_local_profile()
	_connect_runtime_signals()
	_connect_hud_signals()
	var port := int(ProjectSettings.get_setting("chibi/lan/port", 24777))
	var attach_error := int(_lan.call("attach_region", region_id, _bridge, port))
	if attach_error != OK and _guest:
		_show_status("LAN session could not attach to this region.")
		return false
	# A host-side attach only fails for a region that is not a LAN
	# destination; the level still plays solo and the Strawberry tab simply
	# has nothing to open.
	_attached = true
	if is_instance_valid(_hud):
		if _hud.has_method("set_level_map_companion_marker_provider"):
			_hud.call("set_level_map_companion_marker_provider", Callable(self, "companion_marker_snapshot"))
		_update_lan_pause_mode()
	_refresh_details()
	_sync_avatars_from_roster()
	if _guest:
		_on_connection_state_changed(
			StringName(str(_lan.get("connection_state"))),
			&""
		)
	return true


func _process(delta: float) -> void:
	if _transfer_requested and not _guest:
		_update_transfer_countdown()
	if _status_time > 0.0:
		_status_time -= delta
		if _status_time <= 0.0 and is_instance_valid(_status_label):
			_sync_status_surface()
	if _transfer_loading_path.is_empty():
		if not _transfer_started:
			_send_presence(delta)
		return
	_poll_transfer_load()


func _exit_tree() -> void:
	_disconnect_runtime_signals()
	_disconnect_hud_signals()
	_clear_companion_presence()
	if is_instance_valid(_hud) and _hud.is_inside_tree() \
			and _hud.has_method("set_level_map_companion_marker_provider"):
		_hud.call("set_level_map_companion_marker_provider", Callable())
	if is_instance_valid(_lan) and _attached:
		_lan.call("detach_region", _region_id)
	_attached = false


func current_region_id() -> StringName:
	return _region_id


func is_guest_session() -> bool:
	return _guest


func set_region_state_provider(provider: Callable) -> void:
	if not _guest and _bridge != null and _bridge.has_method("set_extra_state_provider"):
		_bridge.call("set_extra_state_provider", provider)


func broadcast_region_state() -> void:
	if not _guest and _attached and is_instance_valid(_lan) and _lan.has_method("broadcast_region_snapshot"):
		_lan.call("broadcast_region_snapshot")


func get_remote_companion_world_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	if not _attached or _transfer_started or _guest_region_suspended \
			or not _transfer_loading_path.is_empty():
		return positions
	for peer_id: int in _connected_companion_peers.keys():
		var avatar := _avatars.get(peer_id) as LanAvatar
		if is_instance_valid(avatar) and avatar.has_current_pose():
			positions.append(avatar.global_position)
	if positions.is_empty() and not _guest and _bridge != null and _bridge.has_method("get_guest_poses"):
		var bridge_poses: Variant = _bridge.call("get_guest_poses")
		if bridge_poses is Array:
			for p: Variant in bridge_poses:
				if p is Vector3:
					positions.append(p)
	return positions


func get_initial_region_state() -> Dictionary:
	if _guest and is_instance_valid(_lan) and _lan.has_method("latest_guest_state_packet"):
		var state: Variant = _lan.call("latest_guest_state_packet")
		return (state as Dictionary).duplicate(true) if state is Dictionary else {}
	return {}


## Returns admitted peers with a usable smoothed pose in this loaded region.
func companion_marker_snapshot() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	if not _attached or _transfer_started or _guest_region_suspended \
			or not _transfer_loading_path.is_empty():
		return snapshot
	if not is_instance_valid(_actor):
		return snapshot
	var level_root := _level_root
	if level_root == null:
		return snapshot
	for peer_id: int in _connected_companion_peers.keys():
		var avatar := _avatars.get(peer_id) as LanAvatar
		if not is_instance_valid(avatar) or not avatar.has_current_pose():
			continue
		var profile := avatar.map_marker_profile()
		if profile.is_empty():
			continue
		var local_position := level_root.to_local(avatar.global_position)
		if not local_position.is_finite():
			continue
		snapshot.append({
			"id": StringName("companion_%d" % peer_id),
			"display_name": str(profile.get("display_name", "Chibi")),
			"appearance": profile.get("appearance", {}),
			"position": local_position,
		})
	return snapshot


func _publish_local_profile() -> void:
	if not is_instance_valid(_lan) or not is_instance_valid(_actor):
		return
	var level_root := _level_root
	if level_root == null:
		return
	var profile: Dictionary
	if is_instance_valid(_runner):
		profile = _runner.get_map_character_marker(level_root)
	else:
		var settings := get_node_or_null("/root/GameSettings")
		var selected := str(settings.call("get_selected_chibi")) if settings != null else "chibi"
		var record: Dictionary = settings.call("get_custom_chibi", selected) if settings != null else {}
		var base := str(record.get("base", selected))
		profile = {"display_name": str(record.get("name", base.capitalize())),
			"appearance": {"base": base, "styles": record.get("styles", {}),
				"colors": record.get("colors", {})}}
	if profile.is_empty():
		return
	_lan.call("set_local_profile", {
		"name": str(profile.get("display_name", "Chibi")),
		"appearance": profile.get("appearance", {}).duplicate(true),
	})


func _connect_runtime_signals() -> void:
	for signal_name: StringName in [
		&"remote_pose", &"remote_peer_left", &"host_availability_changed",
		&"host_mode_changed", &"connection_state_changed", &"roster_changed",
		&"region_transfer_offered", &"region_transfer_offer_cancelled", &"region_transfer_started",
		&"region_transfer_rollback", &"guest_session_ended", &"state_packet_received",
		&"hosting_state_changed",
	]:
		_connect_signal(_lan, signal_name, Callable(self, "_on_" + String(signal_name)))


func _disconnect_runtime_signals() -> void:
	if not is_instance_valid(_lan):
		return
	for signal_name: StringName in [
		&"remote_pose", &"remote_peer_left", &"host_availability_changed",
		&"host_mode_changed", &"connection_state_changed", &"roster_changed",
		&"region_transfer_offered", &"region_transfer_offer_cancelled", &"region_transfer_started",
		&"region_transfer_rollback", &"guest_session_ended", &"state_packet_received",
		&"hosting_state_changed",
	]:
		_disconnect_signal(_lan, signal_name, Callable(self, "_on_" + String(signal_name)))


func _connect_hud_signals() -> void:
	if not is_instance_valid(_hud):
		return
	_connect_signal(_hud, &"lan_hosting_requested",
		Callable(self, "_on_lan_hosting_requested"))
	_connect_signal(_hud, &"lan_change_region_requested",
		Callable(self, "_on_lan_change_region_requested"))
	_connect_signal(_hud, &"lan_transfer_response_requested",
		Callable(self, "_on_lan_transfer_response_requested"))


func _disconnect_hud_signals() -> void:
	if not is_instance_valid(_hud):
		return
	_disconnect_signal(_hud, &"lan_hosting_requested",
		Callable(self, "_on_lan_hosting_requested"))
	_disconnect_signal(_hud, &"lan_change_region_requested",
		Callable(self, "_on_lan_change_region_requested"))
	_disconnect_signal(_hud, &"lan_transfer_response_requested",
		Callable(self, "_on_lan_transfer_response_requested"))


func _connect_signal(target: Object, signal_name: StringName, callback: Callable) -> void:
	if is_instance_valid(target) and target.has_signal(signal_name) \
			and not target.is_connected(signal_name, callback):
		target.connect(signal_name, callback)


func _disconnect_signal(target: Object, signal_name: StringName, callback: Callable) -> void:
	if is_instance_valid(target) and target.has_signal(signal_name) \
			and target.is_connected(signal_name, callback):
		target.disconnect(signal_name, callback)


func _on_remote_pose(peer_id: int, pose: Transform3D, item_id: StringName = &"") -> void:
	if not _connected_companion_peers.has(peer_id) or _transfer_started \
			or _guest_region_suspended or not _transfer_loading_path.is_empty():
		return
	if _guest and (not is_instance_valid(_lan)
			or StringName(str(_lan.get("connection_state"))) != &"connected"):
		return
	var avatar := _avatar_for_peer(peer_id)
	if avatar != null:
		avatar.apply_pose(pose, item_id)


func _on_state_packet_received(packet: Dictionary) -> void:
	var state: Variant = packet.get("state", {})
	if state is Dictionary:
		region_state_received.emit((state as Dictionary).duplicate(true))


func _on_remote_peer_left(peer_id: int) -> void:
	_connected_companion_peers.erase(peer_id)
	var avatar := _avatars.get(peer_id) as LanAvatar
	_avatars.erase(peer_id)
	if is_instance_valid(avatar):
		avatar.queue_free()
	_refresh_details()


func _on_host_availability_changed(_available: bool, _port: int, _reason: StringName) -> void:
	_refresh_details()


func _on_hosting_state_changed(state: StringName, reason: StringName) -> void:
	_refresh_details()
	if _guest:
		return
	match state:
		&"starting":
			_show_status("Opening %s to LAN…" % _region_name(_region_id))
		&"open":
			_show_status("%s is open to LAN · share your IP from the Strawberry tab" % _region_name(_region_id))
		&"failed":
			_show_status(_hosting_failure_text(reason), 8.0)
		&"solo":
			if reason == &"closed":
				_show_status("LAN closed · playing solo")


func _hosting_failure_text(reason: StringName) -> String:
	var port := int(ProjectSettings.get_setting("chibi/lan/port", 24777))
	if reason == &"port_unavailable":
		return "Couldn't open to LAN: port %d is in use. Close the other game and retry." % port
	return "Couldn't open to LAN. Check your network and retry."


func _on_host_mode_changed(_mode: StringName) -> void:
	_refresh_details()


func _on_connection_state_changed(state: StringName, reason: StringName) -> void:
	_refresh_details()
	if _guest and state != &"connected":
		_clear_companion_presence()
	elif _guest and state == &"connected":
		_sync_avatars_from_roster()
	if not _guest or _final_guest_exit:
		return
	if is_instance_valid(_lan) and _lan.has_method("is_guest") \
			and not bool(_lan.call("is_guest")):
		return
	if _is_final_session_reason(reason):
		return
	if state == &"connected":
		if is_instance_valid(_hud):
			_hud.call("hide_colony_reconnect")
		_reconnect_visible = false
		_show_status("Connected to the %s host" % _region_name(_region_id))
		return
	if state == &"disconnected" and reason == &"stopped":
		if is_instance_valid(_hud):
			_hud.call("hide_colony_reconnect")
		_reconnect_visible = false
		return
	if state in [&"reconnecting", &"connecting", &"authenticating", &"synchronizing", &"failed", &"disconnected"]:
		var message := _guest_connection_message(state, reason)
		if is_instance_valid(_hud):
			if _reconnect_visible and _hud.has_method("update_colony_reconnect_status"):
				_hud.call("update_colony_reconnect_status", message)
			else:
				_hud.call("show_colony_reconnect", message, _region_id)
				_reconnect_visible = true
		_show_status(message, 8.0)


func _guest_connection_message(state: StringName, reason: StringName) -> String:
	if reason == &"host_private":
		return "The host made this region private. Return to the Atlas to leave."
	if reason in [&"session_occupied", &"valley_full"]:
		return "This region already has a guest. Return to the Atlas to try another one."
	if state == &"reconnecting":
		return "The region connection was lost. Reconnecting to the host…"
	if state in [&"connecting", &"authenticating", &"synchronizing"]:
		return "Syncing %s…" % _region_name(_region_id)
	return "The host is unavailable. Return to the Atlas to leave."


func _is_final_session_reason(reason: StringName) -> bool:
	return reason in [
		&"host_exited", &"host_left", &"host_private", &"transfer_declined",
		&"transfer_timeout", &"region_transfer_declined", &"region_transfer_timeout",
		&"session_ended", &"session_closed",
	]


func _on_roster_changed(_roster: Array = []) -> void:
	_update_lan_pause_mode()
	_refresh_details()
	_sync_avatars_from_roster()


func _on_region_transfer_offered(destination_id: StringName) -> void:
	if not _guest or not is_instance_valid(_lan):
		return
	_transfer_requested = true
	var tree := get_tree()
	var overlay: Node
	if tree != null:
		overlay = tree.root.get_node_or_null("LanRegionTransferOverlay")
		if is_instance_valid(overlay) and overlay.has_method("retire_for_new_offer"):
			overlay.call("retire_for_new_offer")
		overlay = TransferOverlayScript.new() as Node
		overlay.name = "LanRegionTransferOverlay"
		overlay.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child(overlay)
	if is_instance_valid(overlay) and tree != null and is_instance_valid(tree.current_scene) \
			and bool(overlay.call("present_offer", _lan, _region_id, destination_id, tree.current_scene)):
		_guest_region_suspended = true
		_clear_companion_presence()
		_set_runner_input_suppressed(true)
		_update_lan_pause_mode()
		_refresh_details()
		return
	if is_instance_valid(overlay) and overlay.has_method("retire_for_new_offer"):
		overlay.call("retire_for_new_offer")
	if is_instance_valid(_hud):
		_hud.call("show_lan_transfer_offer", _region_name(destination_id))
	_update_lan_pause_mode()
	_refresh_details()


func _on_region_transfer_offer_cancelled(_destination_id: StringName) -> void:
	if not _guest:
		return
	_transfer_requested = false
	_transfer_started = false
	_guest_region_suspended = false
	if _active_transfer_overlay() == null and is_instance_valid(_lan):
		_lan.call("attach_region", _region_id, null,
			int(ProjectSettings.get_setting("chibi/lan/port", 24777)))
	_clear_companion_presence()
	_sync_avatars_from_roster()
	_restore_runner_input_after_failure()
	_refresh_details()


func _on_region_transfer_started(destination_id: StringName) -> void:
	if not _region_is_playable(destination_id):
		_fail_region_transfer(&"destination_not_playable")
		return
	_transfer_requested = false
	_transfer_started = true
	_guest_region_suspended = true
	_clear_companion_presence()
	if _guest and _active_transfer_overlay() != null:
		_set_runner_input_suppressed(true)
		_refresh_details()
		return
	if is_instance_valid(_region_atlas):
		_region_atlas.call("set_launch_pending", true)
	_set_runner_input_suppressed(true)
	_update_lan_pause_mode()
	_refresh_details()
	_begin_transfer_load(destination_id)


func _on_region_transfer_rollback(fallback_id: StringName) -> void:
	if fallback_id.is_empty():
		_return_to_atlas(_region_id, "The region could not be opened. Choose another destination from the Atlas.")
		return
	if fallback_id != _region_id:
		_transfer_started = true
		_begin_transfer_load(fallback_id, true)
		return
	_transfer_started = false
	_transfer_requested = false
	_guest_region_suspended = false
	_transfer_loading_path = ""
	_region_id = fallback_id
	_clear_companion_presence()
	_sync_avatars_from_roster()
	if not _guest and _bridge != null:
		var port := int(ProjectSettings.get_setting("chibi/lan/port", 24777))
		var attach_error := int(_lan.call("attach_region", fallback_id, _bridge, port))
		if attach_error != OK:
			_show_status("The previous region could not resume LAN play. Return to the Atlas to leave.", 8.0)
	_refresh_details()
	_restore_runner_input_after_failure()
	_show_atlas_transfer_error("The destination could not be opened. Choose another region or press Back.")


func _on_guest_session_ended(reason: StringName) -> void:
	if not _guest or _final_guest_exit:
		return
	_final_guest_exit = true
	_reconnect_visible = false
	_guest_region_suspended = true
	_clear_companion_presence()
	var notice := "Your LAN session ended. Choose a destination from the Atlas."
	if reason in [&"region_transfer_declined", &"transfer_declined"]:
		notice = "You left the session. Choose a destination from the Atlas."
	elif reason in [&"region_transfer_timeout", &"transfer_timeout"]:
		notice = "The Follow offer expired. Choose a destination from the Atlas."
	elif reason in [&"host_exited", &"host_closed", &"host_left", &"host_private"]:
		notice = "Your friend left the session. Choose a destination from the Atlas."
	if _active_transfer_overlay() != null:
		return
	_return_to_atlas(_region_id, notice)


func _on_lan_hosting_requested(open: bool) -> void:
	if _guest or not is_instance_valid(_lan):
		return
	if open:
		if int(_lan.call("open_to_lan")) != OK:
			_refresh_details()
	elif not bool(_lan.call("close_lan")):
		_show_status("Wait for the region change to finish before closing LAN.")


func _on_lan_change_region_requested() -> void:
	if not _guest and is_instance_valid(_lan) and bool(_lan.call("is_host")) \
			and _has_alternate_lan_region(_region_id):
		_open_region_atlas()


func _on_lan_transfer_response_requested(follow: bool) -> void:
	if not _guest or not _transfer_requested or not is_instance_valid(_lan):
		return
	_lan.call("respond_to_region_transfer", follow)
	_update_lan_pause_mode()
	_refresh_details()


func _on_region_atlas_back_requested() -> void:
	if is_instance_valid(_lan) and bool(_lan.get("region_transfer_pending")):
		_lan.call("cancel_region_transfer")
	_transfer_requested = false
	_update_lan_pause_mode()
	_close_region_atlas()
	_refresh_details()


func _open_region_atlas() -> void:
	if is_instance_valid(_region_atlas) or not is_instance_valid(_actor) \
			or not _has_alternate_lan_region(_region_id):
		return
	_region_atlas_layer = CanvasLayer.new()
	_region_atlas_layer.name = "LanRegionAtlasLayer"
	_region_atlas_layer.layer = 100
	_region_atlas_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var scene_root := get_tree().current_scene
	if not is_instance_valid(scene_root):
		return
	scene_root.add_child(_region_atlas_layer)
	_region_atlas = AtlasPreviewScene.instantiate() as Control
	if _region_atlas == null:
		_region_atlas_layer.queue_free()
		_region_atlas_layer = null
		return
	_region_atlas.name = "LanRegionAtlas"
	_region_atlas.process_mode = Node.PROCESS_MODE_ALWAYS
	_region_atlas_layer.add_child(_region_atlas)
	_connect_signal(_region_atlas, &"back_requested", Callable(self, "_on_region_atlas_back_requested"))
	_connect_signal(_region_atlas, &"launch_requested", Callable(self, "_on_region_atlas_launch_requested"))
	_region_atlas.call("set_region_transfer_mode", true)
	_region_atlas.call("_set_selected_destination", _region_id)
	_region_atlas.call("fit_to_visible_area")
	_region_atlas.call("focus_back")


func _close_region_atlas() -> void:
	if is_instance_valid(_region_atlas):
		_region_atlas.queue_free()
	_region_atlas = null
	if is_instance_valid(_region_atlas_layer):
		_region_atlas_layer.queue_free()
	_region_atlas_layer = null


func _on_region_atlas_launch_requested(scene_path: String) -> void:
	if _transfer_requested or _transfer_started or not is_instance_valid(_region_atlas) \
			or not is_instance_valid(_lan):
		return
	var destination_id := StringName(str(_region_atlas.get("selected_destination_id")))
	if not _region_is_playable(destination_id) or _scene_path_for_region(destination_id) != scene_path:
		_region_atlas.call("show_launch_error", "Choose a playable region to travel to.")
		return
	_transfer_requested = true
	if not bool(_lan.call("request_region_transfer", destination_id)):
		_transfer_requested = false
		_region_atlas.call("show_launch_error", "Could not offer this region. Please try again.")
		return
	if not _transfer_started and is_instance_valid(_region_atlas):
		_region_atlas.call("set_interaction_enabled", false)
		_region_atlas.call("set_launch_pending", true)
		_shown_transfer_seconds = 0
		_update_transfer_countdown()
	_update_lan_pause_mode()


func _update_transfer_countdown() -> void:
	if not is_instance_valid(_region_atlas) or not is_instance_valid(_lan):
		return
	var seconds := int(_lan.call("region_transfer_seconds_remaining"))
	if seconds > 0 and seconds != _shown_transfer_seconds:
		_shown_transfer_seconds = seconds
		_region_atlas.call("show_region_transfer_countdown", seconds)


func _begin_transfer_load(destination_id: StringName, is_rollback: bool = false) -> void:
	_set_runner_input_suppressed(true)
	var scene_path := _scene_path_for_region(destination_id)
	if scene_path.is_empty():
		if is_rollback:
			_return_to_atlas(destination_id, "The previous region could not be reopened. Choose a destination from the Atlas.")
		else:
			_fail_region_transfer(&"destination_not_playable")
		return
	_transfer_loading_path = scene_path
	var request_error := ResourceLoader.load_threaded_request(scene_path, "PackedScene", false)
	if request_error != OK and request_error != ERR_BUSY:
		_transfer_loading_path = ""
		if is_rollback:
			_return_to_atlas(destination_id, "The previous region could not be reopened. Choose a destination from the Atlas.")
		else:
			_fail_region_transfer(&"destination_load_failed")


func _poll_transfer_load() -> void:
	var progress: Array = []
	var status := ResourceLoader.load_threaded_get_status(_transfer_loading_path, progress)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	if status != ResourceLoader.THREAD_LOAD_LOADED:
		_transfer_loading_path = ""
		_fail_region_transfer(&"destination_load_failed")
		return
	var scene_path := _transfer_loading_path
	_transfer_loading_path = ""
	var target_scene := ResourceLoader.load_threaded_get(scene_path) as PackedScene
	if target_scene == null:
		_fail_region_transfer(&"destination_load_failed")
		return
	if not is_inside_tree():
		return
	var scene_tree := get_tree()
	if scene_tree == null:
		return
	var change_error := scene_tree.change_scene_to_packed(target_scene)
	if change_error != OK:
		_fail_region_transfer(&"destination_load_failed")
		return


func _fail_region_transfer(reason: StringName) -> void:
	_transfer_loading_path = ""
	_transfer_started = false
	_transfer_requested = false
	if is_instance_valid(_lan) and _lan.has_method("fail_region_transfer"):
		var fallback_id := StringName(str(_lan.call("fail_region_transfer", reason)))
		if not fallback_id.is_empty():
			_region_id = fallback_id
			if not _guest and _bridge != null:
				var port := int(ProjectSettings.get_setting("chibi/lan/port", 24777))
				var attach_error := int(_lan.call("attach_region", fallback_id, _bridge, port))
				if attach_error != OK:
					_show_status("The previous region could not resume LAN play. Return to the Atlas to leave.", 8.0)
			_refresh_details()
			_restore_runner_input_after_failure()
			_show_atlas_transfer_error("The destination could not be opened. Choose another region or press Back.")
		elif _guest and not _final_guest_exit:
			_return_to_atlas(_region_id, "The destination could not be opened. Choose another region from the Atlas.")
			return
	_restore_runner_input_after_failure()
	if is_instance_valid(_region_atlas):
		_region_atlas.call("set_launch_pending", false)
		_region_atlas.call("set_interaction_enabled", true)
		_region_atlas.call("show_launch_error", "The destination could not be opened. Choose another region or press Back.")
	else:
		_show_status("The destination could not be opened. Return to the Atlas to choose another region.", 8.0)


func _show_atlas_transfer_error(message: String) -> void:
	if is_instance_valid(_region_atlas):
		_region_atlas.call("set_launch_pending", false)
		_region_atlas.call("set_interaction_enabled", true)
		_region_atlas.call("show_launch_error", message)
	else:
		_show_status(message, 8.0)


func _return_to_atlas(destination_id: StringName, notice: String = "") -> void:
	if _active_transfer_overlay() != null:
		return
	if is_instance_valid(_hud) and _hud.is_inside_tree() and _hud.has_method("return_to_atlas"):
		_hud.call("return_to_atlas", destination_id, notice)
		return
	if not is_inside_tree():
		return
	var menu_script := load(MAIN_MENU_SCRIPT_PATH) as Script
	if menu_script != null:
		menu_script.call("request_atlas_return", destination_id, notice)
	var scene_tree := get_tree()
	if scene_tree != null:
		scene_tree.change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _active_transfer_overlay() -> Node:
	if not is_inside_tree():
		return null
	var tree := get_tree()
	if tree == null:
		return null
	var overlay := tree.root.get_node_or_null("LanRegionTransferOverlay")
	if is_instance_valid(overlay) and overlay.has_method("is_offer_active") \
			and bool(overlay.call("is_offer_active")):
		return overlay
	return null


func _send_presence(delta: float) -> void:
	if not _attached or not is_instance_valid(_actor) or not is_instance_valid(_lan):
		return
	_pose_timer += delta
	if _pose_timer < POSE_INTERVAL:
		return
	_pose_timer = 0.0
	_lan.call("send_pose", _actor.global_transform, _carried_item())


func _carried_item() -> StringName:
	var hotbar := _runner.hotbar if is_instance_valid(_runner) else _player_hotbar
	var inventory := _runner.inventory if is_instance_valid(_runner) else _player_inventory
	if hotbar == null or inventory == null:
		return &""
	var item := hotbar.selected_item_id
	if item not in [&"strawberry", &"material.river_pebble"]:
		return &""
	return item if inventory.get_quantity(item) > 0 else &""


func _refresh_details() -> void:
	if not is_instance_valid(_lan) or not is_instance_valid(_hud) \
			or not _hud.has_method("set_colony_lan_details"):
		return
	var hosting: Dictionary = _lan.call("hosting_snapshot") if _lan.has_method("hosting_snapshot") else {}
	var hosting_state := StringName(str(hosting.get("state", &"solo")))
	var host := not _guest and bool(_lan.call("is_host"))
	var role: StringName = &"guest" if _guest else (&"host" if host else &"solo")
	var players: Array[Dictionary] = []
	if _lan.has_method("roster_snapshot"):
		var roster: Variant = _lan.call("roster_snapshot")
		if roster is Array:
			for entry: Variant in roster:
				if entry is Dictionary:
					players.append(entry.duplicate(true))
	var port := int(ProjectSettings.get_setting("chibi/lan/port", 24777))
	var available := host
	var addresses: Array[String] = []
	if host and _lan.has_method("host_addresses"):
		var address_result: Variant = _lan.call("host_addresses")
		if address_result is Array:
			for address: Variant in address_result:
				addresses.append(str(address))
	_hud.call("set_colony_lan_details", {
		"role": role,
		"hosting_state": &"" if _guest else hosting_state,
		"hosting_reason": StringName(str(hosting.get("reason", &""))),
		"hosting_failure_text": _hosting_failure_text(StringName(str(hosting.get("reason", &"")))) \
			if hosting_state == &"failed" else "",
		"mode": StringName(str(_lan.get("host_mode"))) if host else &"",
		"port": port,
		"available": available,
		"addresses": addresses,
		"region_name": _region_name(_region_id),
		"has_alternate_lan_region": _has_alternate_lan_region(_region_id),
		"time_of_day": "Daytime",
		"players": players,
		"transfer_pending": bool(_lan.get("region_transfer_pending")),
		"multiplayer_active": _should_keep_journal_live(),
	})
	_update_lan_pause_mode()


func _sync_avatars_from_roster() -> void:
	if not is_instance_valid(_lan) or not _lan.has_method("roster_snapshot"):
		return
	var roster: Variant = _lan.call("roster_snapshot")
	if not roster is Array:
		return
	var present: Dictionary[int, bool] = {}
	for entry: Variant in roster:
		if not entry is Dictionary or bool(entry.get("local", false)) \
				or not bool(entry.get("connected", false)):
			continue
		var peer_id := int(entry.get("peer_id", 0))
		if peer_id <= 0:
			continue
		present[peer_id] = true
		var avatar := _avatar_for_peer(peer_id)
		if avatar != null:
			avatar.call("set_profile", entry)
	_connected_companion_peers = present
	for peer_id: int in _avatars.keys():
		if present.has(peer_id):
			continue
		var avatar := _avatars[peer_id] as LanAvatar
		_avatars.erase(peer_id)
		if is_instance_valid(avatar):
			avatar.queue_free()


func _avatar_for_peer(peer_id: int) -> LanAvatar:
	if peer_id <= 0 or not is_instance_valid(_level_root):
		return null
	var avatar := _avatars.get(peer_id) as LanAvatar
	if is_instance_valid(avatar):
		return avatar
	avatar = AvatarScript.new() as LanAvatar
	if avatar == null:
		return null
	avatar.name = "LanAvatar%d" % peer_id
	_level_root.add_child(avatar)
	var profile := _profile_for_peer(peer_id)
	if not avatar.configure(peer_id, profile):
		avatar.queue_free()
		return null
	_avatars[peer_id] = avatar
	return avatar


func _profile_for_peer(peer_id: int) -> Dictionary:
	if not is_instance_valid(_lan) or not _lan.has_method("roster_snapshot"):
		return {}
	var roster: Variant = _lan.call("roster_snapshot")
	if not roster is Array:
		return {}
	for entry: Variant in roster:
		if entry is Dictionary and int(entry.get("peer_id", 0)) == peer_id:
			return entry.duplicate(true)
	return {}


func _clear_avatars() -> void:
	for peer_id: int in _avatars.keys():
		var avatar := _avatars[peer_id] as LanAvatar
		if is_instance_valid(avatar):
			avatar.queue_free()
	_avatars.clear()


func _clear_companion_presence() -> void:
	_connected_companion_peers.clear()
	_clear_avatars()


func _place_runner_at_spawn(spawn_transform: Transform3D) -> void:
	if is_instance_valid(_player):
		_player.travel_to(spawn_transform)
		_player.orient_camera_to(spawn_transform)
		return
	if not is_instance_valid(_runner):
		return
	_runner.reset_for_respawn(spawn_transform.origin)
	_runner.global_transform = Transform3D(
		spawn_transform.basis.orthonormalized(), spawn_transform.origin
	)
	_runner.reset_physics_interpolation()
	if is_instance_valid(_camera_ctrl):
		var camera_pitch := _camera_ctrl.pitch
		_camera_ctrl.yaw = spawn_transform.basis.orthonormalized().get_euler().y
		_camera_ctrl.pitch = camera_pitch
		_camera_ctrl.reset_after_teleport()


func _update_lan_pause_mode() -> void:
	if not is_inside_tree() or not is_instance_valid(_hud) or not _hud.is_inside_tree() \
			or not is_instance_valid(_lan):
		return
	_hud.call("set_lan_multiplayer_active", _should_keep_journal_live())


func _should_keep_journal_live() -> bool:
	if not is_instance_valid(_lan):
		return false
	var active := bool(_lan.get("region_transfer_pending"))
	if _guest:
		active = active or StringName(str(_lan.get("connection_state"))) in [
			&"connected", &"connecting", &"authenticating", &"synchronizing", &"reconnecting",
		]
	else:
		if _lan.has_method("roster_snapshot"):
			for entry: Dictionary in _lan.call("roster_snapshot"):
				if not bool(entry.get("local", false)):
					active = true
					break
	return active


func _set_runner_input_suppressed(suppressed: bool) -> void:
	if is_instance_valid(_runner) and _runner.chibi_input != null:
		_runner.chibi_input.set_gameplay_input_suppressed(suppressed)
	if is_instance_valid(_hud) and _hud.has_method("set_gameplay_input_suppressed"):
		_hud.call("set_gameplay_input_suppressed", suppressed)


func _restore_runner_input_after_failure() -> void:
	if is_instance_valid(_hud) and bool(_hud.get("menu_open")):
		return
	_set_runner_input_suppressed(false)


func _region_is_playable(region_id: StringName) -> bool:
	return not _scene_path_for_region(region_id).is_empty()


func _scene_path_for_region(region_id: StringName) -> String:
	_ensure_atlas_catalog()
	var record: Variant = _atlas_destinations.get(region_id)
	return AtlasCatalog.launch_scene(record) if record is Dictionary and AtlasCatalog.supports_lan(record) else ""


func _has_alternate_lan_region(region_id: StringName) -> bool:
	_ensure_atlas_catalog()
	for destination_id: StringName in _atlas_destinations:
		if destination_id == region_id:
			continue
		if AtlasCatalog.supports_lan(_atlas_destinations[destination_id]):
			return true
	return false


func _region_name(region_id: StringName) -> String:
	_ensure_atlas_catalog()
	var record: Variant = _atlas_destinations.get(region_id)
	if record is Dictionary:
		return str(record.get("title", String(region_id).replace("_", " ").capitalize()))
	return String(region_id).replace("_", " ").capitalize()


func _ensure_atlas_catalog() -> void:
	var catalog_path := AtlasCatalog.default_path()
	if catalog_path == _atlas_catalog_path:
		return
	var catalog := AtlasCatalog.new()
	catalog.read_catalog(catalog_path)
	_atlas_catalog_path = catalog_path
	_atlas_destinations = catalog.destinations.duplicate(true)
	_atlas_default_id = catalog.default_id


func _show_status(message: String, duration: float = DEFAULT_STATUS_DURATION) -> void:
	if not is_instance_valid(_status_label):
		var layer := CanvasLayer.new()
		layer.layer = 110
		layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(layer)
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		margin.add_theme_constant_override("margin_top", 14)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(margin)
		_status_label = Label.new()
		_status_label.name = "LanRegionStatus"
		_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_status_label.add_theme_color_override("font_color", Color("fff1d7"))
		_status_label.add_theme_color_override("font_outline_color", Color("392434"))
		_status_label.add_theme_constant_override("outline_size", 7)
		_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(_status_label)
	_status_label.text = message
	_status_label.show()
	_status_time = duration
	_sync_status_surface()


func _sync_status_surface() -> void:
	if not is_instance_valid(_status_label):
		return
	var open := is_instance_valid(_hud) and bool(_hud.get("menu_open"))
	var message := _status_label.text if _status_time > 0.0 else ""
	if is_instance_valid(_hud):
		_hud.call("set_colony_lan_status", message if open else "")
	_status_label.visible = not open and not message.is_empty()
