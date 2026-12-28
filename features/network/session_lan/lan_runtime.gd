class_name LanRuntime
extends Node

signal host_availability_changed(available: bool, port: int, reason: StringName)
signal host_mode_changed(mode: StringName)
signal connection_state_changed(state: StringName, reason: StringName)
signal join_ready(actor_id: StringName, initial_packet: Dictionary)
signal closed(reason: StringName)
signal guest_state_changed(peer_id: int, state: StringName, reason: StringName)
signal state_packet_received(packet: Dictionary)
signal inventory_result_received(request_id: int, result: Dictionary)
signal remote_pose(peer_id: int, pose: Transform3D, item_id: StringName)
signal remote_peer_left(peer_id: int)
signal roster_changed
signal region_transfer_offered(destination_id: StringName)
signal region_transfer_offer_cancelled(destination_id: StringName)
signal region_transfer_started(destination_id: StringName)
signal region_transfer_rollback(region_id: StringName)
signal guest_session_ended(reason: StringName)
## Opt-in hosting moved between solo, starting, open and failed. Read
## `hosting_snapshot()` for the current value; this only prompts a refresh.
signal hosting_state_changed(state: StringName, reason: StringName)

const DEFAULT_PORT := 24777
## Setting this environment variable to a port number replaces the
## chibi/lan/port project setting for this process, so two copies of the game
## (or tests running side by side) on one machine do not fight over one port.
const PORT_ENV := "CHIBI_LAN_PORT"
const PORT_SETTING := "chibi/lan/port"
const PROTOCOL_VERSION := LanPacketProtocol.PROTOCOL_VERSION
const MAX_PEERS := 8
const MAX_AUTHENTICATED_GUESTS := 1
const HOST_MODE_PRIVATE := &"private"
const HOST_MODE_PUBLIC := &"public"
## Hosting lifecycle. A level attaches solo; the player opts in with
## `open_to_lan()` and leaves with `close_lan()`.
const HOSTING_SOLO := &"solo"
const HOSTING_STARTING := &"starting"
const HOSTING_OPEN := &"open"
const HOSTING_FAILED := &"failed"
const CHANNEL_COUNT := 3
const RELIABLE_CHANNEL := 1
const PRESENCE_CHANNEL := 2
const PRESENCE_HZ := 15.0
const MAX_WIRE_BYTES := 262144
const MAX_WIRE_DEPTH := 24
const MAX_CONTAINER_ITEMS := 4096
const MAX_PRESENCE_PER_SECOND := 24
const MAX_CARRIED_ITEM_ID_LENGTH := 128
const IDENTITY_TOKEN_BYTES := 32
const IDENTITY_PATH := "user://colony_lan_identity.bin"
const AtlasCatalog := preload("res://ui/menu/atlas/atlas_catalog.gd")
const WARDROBE_CATALOG_PATH := "res://config/wardrobe.json"
const DEFAULT_PROFILE := {"name": "Chibi", "appearance": {"base": "chibi", "styles": {}, "colors": {}}}
const PROFILE_STYLE_SLOTS := ["face", "hair", "top", "bottoms", "shoes", "eyewear", "scarf"]

## A test may override this path to keep its temporary identity away from the
## player's persistent token. Leave empty in the game.
var identity_path_override := ""
var connection_state: StringName = &"disconnected"
var guest_actor_id: StringName = &""
var host_mode: StringName = HOST_MODE_PRIVATE
var hosting_state: StringName = HOSTING_SOLO
var hosting_reason: StringName = &""
var current_region_id: StringName = &""
var region_transfer_pending: bool:
	get:
		return not _pending_transfer_destination.is_empty() or _transfer_commit_pending_attach \
			or _transfer_guest_waiting_for_region

var _network_peer: ENetMultiplayerPeer
var _bridge: Object
var _is_host := false
var _host_requested := false
var _is_guest_session := false
var _stopping := false
var _initial_join_completed := false
var _join_ready_emitted := false
var _reconnect_attempt := 0
var _reconnect_timer := -1.0
var _join_address := ""
var _join_port := DEFAULT_PORT
var _host_port := DEFAULT_PORT
var _guest_peer_id := 0
var _open_pending := false
var _identity_token := PackedByteArray()
var _guest_cache := LanClientState.new()
var _authenticated_peers: Dictionary[int, Dictionary] = {}
var _reserved_guest_actor_id: StringName = &""
var _local_profile: Dictionary = DEFAULT_PROFILE.duplicate(true)
var _host_profile: Dictionary = DEFAULT_PROFILE.duplicate(true)
var _remote_host_profile: Dictionary = DEFAULT_PROFILE.duplicate(true)
var _session_id := ""
var _region_catalog_path := ""
var _region_destinations: Dictionary[StringName, Dictionary] = {}
var _region_epoch := 1
var _pending_transfer_destination: StringName = &""
var _pending_transfer_offer_id := 0
var _pending_transfer_timer := -1.0
var _pending_transfer_response := false
var _pending_transfer_follow := false
var _next_transfer_offer_id := 0
var _previous_region_id: StringName = &""
var _transfer_commit_pending_attach := false
var _transfer_guest_waiting_for_region := false
var _guest_offer_suspended_region_id: StringName = &""
var _guest_region_attached := false
var _guest_region_snapshot_ready := false
var _guest_region_attach_ack_sent := false
var _final_session_end_emitted := false
var _remote_profiles: Dictionary[int, Dictionary] = {}
var _final_close_waiting: Dictionary[int, bool] = {}
var _closing_network_peer: ENetMultiplayerPeer
var _final_close_timer := -1.0
var _rate_windows: Dictionary[int, Dictionary] = {}
var _remote_peers: Dictionary[int, bool] = {}
var _presence_timer := 0.0
var _pending_pose := Transform3D.IDENTITY
var _pending_item_id: StringName = &""
var _has_pending_pose := false
var _signal_api: MultiplayerAPI
var _signals_connected := false
var _next_inventory_request := 0


func _enter_tree() -> void:
	apply_port_override()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_connect_multiplayer_signals()


## Applies CHIBI_LAN_PORT, if set to a valid port, to the chibi/lan/port
## setting. Returns true when it did.
static func apply_port_override() -> bool:
	var value := OS.get_environment(PORT_ENV).strip_edges()
	if not value.is_valid_int():
		return false
	var port := int(value)
	if port < 1024 or port > 65535:
		push_warning("%s=%s is not a usable port; keeping %s" % [PORT_ENV, value, PORT_SETTING])
		return false
	ProjectSettings.set_setting(PORT_SETTING, port)
	return true


## LAN is an explicit, session-only developer opt-in. A missing policy denies access.
func _lan_enabled() -> bool:
	var policy := get_node_or_null("/root/DeveloperConsolePolicy") if is_inside_tree() else null
	return policy != null and policy.has_method("is_lan_enabled") \
		and bool(policy.call("is_lan_enabled"))


func host(bridge: Object = null, port: int = DEFAULT_PORT) -> Error:
	if not _lan_enabled():
		return ERR_UNAVAILABLE
	if _host_requested or _is_host or _is_guest_session:
		return ERR_ALREADY_IN_USE
	if port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	if bridge != null and not _bridge_supports_transport(bridge):
		return ERR_INVALID_PARAMETER
	_bridge = bridge
	_host_requested = true
	_stopping = false
	_host_port = port
	_session_id = _new_session_id()
	_region_epoch = 1
	_host_profile = _local_profile.duplicate(true)
	_reset_transfer_state()
	_final_session_end_emitted = false
	_reserved_guest_actor_id = &""
	_authenticated_peers.clear()
	_set_host_mode(HOST_MODE_PRIVATE)
	var error := _start_host_listener()
	if error != OK:
		# Hosting is opt-in, so a failed bind returns to solo instead of
		# retrying in the background. The caller decides whether to retry.
		_host_requested = false
		_session_id = ""
		host_availability_changed.emit(false, port, &"listener_unavailable")
	return error


## Opens the attached solo region to one LAN guest. The listener binds on the
## next frame (after any earlier listener has finished closing), so callers see
## `starting` first and then `open` or `failed` through `hosting_state_changed`.
func open_to_lan() -> Error:
	if not _lan_enabled():
		return ERR_UNAVAILABLE
	if _is_guest_session:
		return ERR_UNAVAILABLE
	if _is_host or _host_requested or _open_pending:
		return ERR_ALREADY_IN_USE
	if current_region_id.is_empty() or _bridge == null or not _bridge_supports_transport(_bridge):
		return ERR_UNCONFIGURED
	_open_pending = true
	_set_hosting_state(HOSTING_STARTING, &"")
	return OK


## Ends hosting and keeps the current region attached for solo play. A
## connected guest is told the host left and returns to their Atlas. Refused
## while a region transfer is committing.
func close_lan() -> bool:
	if _open_pending and not _is_host:
		_open_pending = false
		_set_hosting_state(HOSTING_SOLO, &"closed")
		return true
	if _is_guest_session or not (_is_host or _host_requested):
		return false
	if _transfer_commit_pending_attach or _transfer_guest_waiting_for_region:
		return false
	if not _pending_transfer_destination.is_empty():
		cancel_region_transfer()
	var region_id := current_region_id
	var bridge := _bridge
	var port := _host_port
	stop()
	current_region_id = region_id
	_bridge = bridge
	_host_port = port
	_set_hosting_state(HOSTING_SOLO, &"closed")
	return true


## Current opt-in hosting state for views that bind late.
func hosting_snapshot() -> Dictionary:
	return {
		"state": hosting_state,
		"reason": hosting_reason,
		"port": _host_port,
		"region_id": current_region_id,
	}


func _finish_open_to_lan() -> void:
	_open_pending = false
	if _is_guest_session or current_region_id.is_empty() or _bridge == null:
		_set_hosting_state(HOSTING_SOLO, &"detached")
		return
	var error := host(_bridge, _host_port)
	if error != OK:
		_set_hosting_state(HOSTING_FAILED, _host_failure_reason(error))
		return
	_set_host_mode(HOST_MODE_PUBLIC)
	_emit_host_session_state()
	roster_changed.emit()
	_set_hosting_state(HOSTING_OPEN, &"listening")


static func _host_failure_reason(error: Error) -> StringName:
	match error:
		ERR_CANT_CREATE, ERR_ALREADY_IN_USE:
			return &"port_unavailable"
		ERR_INVALID_PARAMETER:
			return &"invalid_port"
	return &"listener_failed"


func _set_hosting_state(state: StringName, reason: StringName) -> void:
	if hosting_state == state and hosting_reason == reason:
		return
	hosting_state = state
	hosting_reason = reason
	hosting_state_changed.emit(state, reason)


func attach_region(region_id: StringName, bridge: Object, port: int = DEFAULT_PORT) -> Error:
	if not _is_launchable_region(region_id) or port < 1 or port > 65535:
		return ERR_INVALID_PARAMETER
	if _is_host or _host_requested:
		if bridge == null or not _bridge_supports_transport(bridge):
			return ERR_INVALID_PARAMETER
		if current_region_id.is_empty():
			current_region_id = region_id
			_bridge = bridge
			_host_port = port
			return OK
		if region_id != current_region_id:
			return ERR_UNAUTHORIZED
		if _transfer_commit_pending_attach and region_id == _current_transfer_target():
			_bridge = bridge
			_host_port = port
			if not _admit_guest_to_attached_region():
				return ERR_CANT_CREATE
			_transfer_commit_pending_attach = false
			_previous_region_id = &""
			if _authenticated_peers.is_empty():
				_transfer_guest_waiting_for_region = false
			_emit_host_session_state()
			roster_changed.emit()
			return OK
		_bridge = bridge
		_host_port = port
		return OK
	if _is_guest_session:
		if not _session_id.is_empty() and region_id != current_region_id:
			return ERR_UNAUTHORIZED
		if bridge != null and not _bridge_supports_transport(bridge):
			return ERR_INVALID_PARAMETER
		_bridge = bridge
		_guest_offer_suspended_region_id = &""
		_guest_region_attached = true
		_guest_region_attach_ack_sent = false
		_send_guest_region_attached_if_ready()
		return OK
	if bridge == null or not _bridge_supports_transport(bridge):
		return ERR_INVALID_PARAMETER
	# Every local launch starts solo: remember the region so the player can
	# open it to LAN later, but bind nothing yet.
	current_region_id = region_id
	_bridge = bridge
	_host_port = port
	if hosting_state == HOSTING_FAILED:
		_set_hosting_state(HOSTING_SOLO, &"")
	return OK


func detach_region(region_id: StringName) -> void:
	if _is_guest_session and region_id == _guest_offer_suspended_region_id:
		_bridge = null
		return
	if _transfer_commit_pending_attach and region_id == _previous_region_id:
		if _bridge != null:
			_bridge = null
		return
	if region_id != current_region_id:
		return
	if _host_requested or _is_host or _is_guest_session:
		stop()
	else:
		current_region_id = &""
		_bridge = null
		_open_pending = false
		_set_hosting_state(HOSTING_SOLO, &"")


func fail_region_transfer(reason: StringName = &"destination_load_failed") -> StringName:
	if _is_guest_session:
		if _transfer_commit_pending_attach:
			_rpc_region_load_failed.rpc_id(1, _session_id, current_region_id,
				_region_epoch, reason)
		_end_guest_session(reason)
		return &""
	if not _is_host or not _transfer_commit_pending_attach:
		return &""
	var fallback := _previous_region_id
	var peer_ids: Array = _authenticated_peers.keys()
	for peer_id: int in peer_ids:
		_drop_authenticated_peer(peer_id, reason, true, true)
	current_region_id = fallback
	_region_epoch += 1
	_bridge = null
	_reset_transfer_state()
	roster_changed.emit()
	if not fallback.is_empty():
		region_transfer_rollback.emit(fallback)
	return fallback


func cancel_region_transfer() -> bool:
	if not _is_host or _pending_transfer_destination.is_empty():
		return false
	if not _authenticated_peers.is_empty():
		var peer_id := int(_authenticated_peers.keys()[0])
		_rpc_region_transfer_cancelled.rpc_id(peer_id, _session_id, _region_epoch,
			_pending_transfer_offer_id, _pending_transfer_destination)
	_reset_pending_transfer()
	return true


func request_region_transfer(destination_id: StringName) -> bool:
	if not _is_host or not _host_requested or not _is_launchable_region(destination_id) \
			or destination_id == current_region_id or region_transfer_pending:
		return false
	_next_transfer_offer_id += 1
	_pending_transfer_offer_id = _next_transfer_offer_id
	_pending_transfer_destination = destination_id
	_pending_transfer_timer = LanPacketProtocol.TRANSFER_OFFER_TIMEOUT_SECONDS
	_pending_transfer_response = false
	if _authenticated_peers.is_empty():
		_commit_region_transfer(destination_id, false)
		return true
	var peer_id := int(_authenticated_peers.keys()[0])
	var guest: Dictionary = _authenticated_peers[peer_id]
	if not bool(guest.get("region_ready", true)):
		_reset_pending_transfer()
		return false
	_rpc_region_transfer_offer.rpc_id(peer_id, _session_id, _region_epoch,
		_pending_transfer_offer_id, destination_id)
	return true


func region_transfer_seconds_remaining() -> int:
	if not _is_host or _pending_transfer_destination.is_empty() or _pending_transfer_timer < 0.0:
		return 0
	return ceili(maxf(_pending_transfer_timer, 0.0))


func suspend_guest_region_for_offer(region_id: StringName) -> bool:
	if not _is_guest_session or connection_state != &"connected" \
			or _pending_transfer_destination.is_empty() or region_id != current_region_id:
		return false
	if _guest_offer_suspended_region_id == region_id:
		return true
	_guest_offer_suspended_region_id = region_id
	_guest_region_attached = false
	_guest_region_attach_ack_sent = false
	_has_pending_pose = false
	_pending_pose = Transform3D.IDENTITY
	_pending_item_id = &""
	_clear_remote_presence()
	_rpc_guest_region_suspended.rpc_id(1, _session_id, region_id, _region_epoch,
		_pending_transfer_offer_id)
	roster_changed.emit()
	return true


func respond_to_region_transfer(follow: bool) -> void:
	if not _is_guest_session or _pending_transfer_destination.is_empty() \
			or _pending_transfer_response or connection_state != &"connected":
		return
	_pending_transfer_response = true
	_pending_transfer_follow = follow
	_rpc_region_transfer_response.rpc_id(1, _session_id, _region_epoch,
		_pending_transfer_offer_id, follow)


func set_local_profile(profile: Dictionary) -> void:
	var sanitized := _sanitize_profile(profile)
	if sanitized == _local_profile:
		return
	_local_profile = sanitized
	if not _is_host and _is_guest_session and connection_state == &"connected":
		_rpc_guest_profile.rpc_id(1, _session_id, current_region_id,
			_region_epoch, _local_profile.duplicate(true))
	elif _is_host or _host_requested:
		_host_profile = _local_profile.duplicate(true)
		if _is_host:
			_emit_host_session_state()
	roster_changed.emit()


func roster_snapshot() -> Array[Dictionary]:
	var roster: Array[Dictionary] = []
	if _is_host or _host_requested:
		roster.append(_roster_entry(1, _host_profile, true, true, _is_host))
		for peer_id: int in _authenticated_peers:
			var guest: Dictionary = _authenticated_peers[peer_id]
			roster.append(_roster_entry(peer_id, guest.get("profile", DEFAULT_PROFILE),
				false, false, bool(guest.get("connected", false))))
	elif _is_guest_session:
		var connected := connection_state == &"connected"
		if connected:
			roster.append(_roster_entry(1, _remote_host_profile, true, false, true))
		roster.append(_roster_entry(_guest_peer_id, _local_profile, false, true, connected))
	return roster


func host_addresses() -> Array[String]:
	var addresses: Array[String] = []
	if not _is_host and not _host_requested:
		return addresses
	var ordinary_addresses: Array[String] = []
	var link_local_addresses: Array[String] = []
	for address: String in IP.get_local_addresses():
		if "." not in address or ":" in address or address.begins_with("127.") \
				or not _is_ip_literal(address) or address == "0.0.0.0":
			continue
		if address.begins_with("169.254."):
			link_local_addresses.append(address)
		else:
			ordinary_addresses.append(address)
	ordinary_addresses.sort()
	link_local_addresses.sort()
	addresses.append_array(ordinary_addresses)
	addresses.append_array(link_local_addresses)
	return addresses


func bind_bridge(bridge: Object) -> Error:
	if not _is_host or not _bridge_supports_transport(bridge):
		return ERR_UNCONFIGURED
	_bridge = bridge
	return OK


func join_by_ip(address: String) -> Error:
	var port := int(ProjectSettings.get_setting("chibi/lan/port", DEFAULT_PORT))
	return join(address, port)


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	if not _lan_enabled():
		return ERR_UNAVAILABLE
	if _host_requested or _is_host:
		return ERR_ALREADY_IN_USE
	if _is_guest_session and connection_state not in [&"failed", &"disconnected"]:
		return ERR_ALREADY_IN_USE
	var clean_address := address.strip_edges()
	if clean_address.is_empty() or not _is_ip_literal(clean_address) \
			or port < 1 or port > 65535:
		_is_guest_session = true
		_set_connection_state(&"failed", &"invalid_address")
		return ERR_INVALID_PARAMETER
	_join_address = clean_address
	_join_port = port
	_is_guest_session = true
	_stopping = false
	_initial_join_completed = false
	_join_ready_emitted = false
	_reconnect_attempt = 0
	_session_id = ""
	_region_epoch = 0
	current_region_id = &""
	_guest_peer_id = 0
	_remote_host_profile = DEFAULT_PROFILE.duplicate(true)
	_guest_region_attached = false
	_guest_region_snapshot_ready = false
	_guest_region_attach_ack_sent = false
	_reset_transfer_state()
	_final_session_end_emitted = false
	guest_actor_id = &""
	_guest_cache = LanClientState.new()
	return _start_guest_connection(false)


func stop() -> void:
	if _stopping:
		return
	_stopping = true
	_reconnect_timer = -1.0
	_open_pending = false
	var was_host := _host_requested or _is_host
	var was_guest := _is_guest_session
	if was_host:
		var peer_ids: Array = _authenticated_peers.keys()
		for peer_id: int in peer_ids:
			_drop_authenticated_peer(peer_id, &"host_exited", true, true)
		host_availability_changed.emit(false, _host_port, &"closed")
	elif was_guest and connection_state == &"connected":
		_rpc_guest_leave_session.rpc_id(1, _session_id, current_region_id, _region_epoch)
		if _network_peer != null:
			var host_peer := _network_peer.get_peer(1)
			if host_peer != null and host_peer.is_active():
				host_peer.peer_disconnect_later()
	var defer_final_close := _network_peer != null and (
		(was_host and not _final_close_waiting.is_empty()) or (was_guest and connection_state == &"connected"))
	if defer_final_close:
		_closing_network_peer = _network_peer
		_network_peer = null
		_final_close_timer = 2.0 if was_host else 0.5
	else:
		if _network_peer != null:
			_network_peer.close()
		_network_peer = null
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_bridge = null
	_is_host = false
	_host_requested = false
	_is_guest_session = false
	_initial_join_completed = false
	_join_ready_emitted = false
	guest_actor_id = &""
	_identity_token.clear()
	_authenticated_peers.clear()
	_rate_windows.clear()
	_remote_peers.clear()
	_guest_cache = LanClientState.new()
	_set_host_mode(HOST_MODE_PRIVATE)
	_set_connection_state(&"disconnected", &"stopped")
	if was_host or was_guest:
		closed.emit(&"stopped")
	current_region_id = &""
	_guest_peer_id = 0
	_session_id = ""
	_region_epoch = 1
	_reserved_guest_actor_id = &""
	_remote_profiles.clear()
	_reset_transfer_state()
	roster_changed.emit()
	_set_hosting_state(HOSTING_SOLO, &"stopped")
	_stopping = false


func is_host() -> bool:
	return _is_host


func set_host_mode(mode: StringName) -> bool:
	if not _host_requested or _is_guest_session or mode not in [HOST_MODE_PRIVATE, HOST_MODE_PUBLIC]:
		return false
	if host_mode == mode:
		return true
	if mode == HOST_MODE_PRIVATE and not _pending_transfer_destination.is_empty():
		cancel_region_transfer()
	_set_host_mode(mode)
	if mode == HOST_MODE_PRIVATE:
		for peer_id: int in _authenticated_peers.keys():
			_drop_authenticated_peer(peer_id, &"host_private", true, true)
		_reserved_guest_actor_id = &""
	else:
		_emit_host_session_state()
	roster_changed.emit()
	return true


func _set_host_mode(mode: StringName) -> void:
	if host_mode == mode:
		return
	host_mode = mode
	host_mode_changed.emit(mode)
	if _is_host and not _authenticated_peers.is_empty():
		_emit_host_session_state()


func is_guest() -> bool:
	return _is_guest_session


## Returns the full latest state accepted by the guest cache.
func guest_snapshot() -> Dictionary:
	return _guest_cache.snapshot()


## Guest snapshot contains authenticated presence identity and appearance data.
func send_pose(pose: Transform3D, item_id: StringName = &"") -> void:
	if not _is_host and not _is_guest_session:
		return
	if _transfer_commit_pending_attach or _transfer_guest_waiting_for_region:
		return
	if _is_guest_session and (not _guest_region_attached or not _guest_region_snapshot_ready):
		return
	var carried_item := _sanitize_carried_item(item_id)
	if not pose.is_finite() or (not item_id.is_empty() and carried_item.is_empty()):
		return
	_pending_pose = _normalized_pose(pose)
	_pending_item_id = carried_item
	_has_pending_pose = true


func _process(delta: float) -> void:
	if (_host_requested or _is_host or _is_guest_session or _open_pending) and not _lan_enabled():
		stop()
	if _final_close_timer >= 0.0:
		_final_close_timer -= delta
		if _final_close_timer <= 0.0:
			_finish_deferred_host_close()
	if _open_pending and _closing_network_peer == null:
		_finish_open_to_lan()
	if _is_host:
		if not _pending_transfer_destination.is_empty() and _pending_transfer_timer >= 0.0:
			_pending_transfer_timer -= delta
			if _pending_transfer_timer <= 0.0:
				_resolve_transfer_timeout()
		_presence_timer += delta
		if _has_pending_pose and not _transfer_commit_pending_attach \
				and not _transfer_guest_waiting_for_region \
				and _presence_timer >= 1.0 / PRESENCE_HZ:
			_presence_timer = 0.0
			_has_pending_pose = false
			_broadcast_presence(1, _pending_pose, _pending_item_id, 0, _region_epoch)
	elif _is_guest_session:
		_presence_timer += delta
		if _has_pending_pose and _presence_timer >= 1.0 / PRESENCE_HZ \
				and connection_state == &"connected" and not _transfer_guest_waiting_for_region \
			and _guest_region_attached and _guest_region_snapshot_ready \
			and _has_active_network_connection():
			_presence_timer = 0.0
			_has_pending_pose = false
			_rpc_send_pose.rpc_id(1, _session_id, current_region_id, _region_epoch,
				_pending_pose, _pending_item_id)
	if _reconnect_timer >= 0.0:
		_reconnect_timer -= delta
		if _reconnect_timer <= 0.0:
			_reconnect_timer = -1.0
			_start_guest_connection(true)


func _start_host_listener() -> Error:
	if not _lan_enabled():
		return ERR_UNAVAILABLE
	if not _host_requested or _is_host:
		return OK
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip("*")
	var error := peer.create_server(_host_port, MAX_PEERS, CHANNEL_COUNT)
	if error != OK:
		peer.close()
		return error
	_network_peer = peer
	_is_host = true
	_connect_multiplayer_signals()
	multiplayer.multiplayer_peer = peer
	_set_connection_state(&"connected", &"listening")
	host_availability_changed.emit(true, _host_port, &"listening")
	return OK


func _connect_multiplayer_signals() -> void:
	var api := multiplayer
	if _signals_connected and _signal_api == api:
		return
	if _signal_api != null and is_instance_valid(_signal_api):
		_disconnect_multiplayer_signals(_signal_api)
	_signal_api = api
	if not api.peer_connected.is_connected(_on_peer_connected):
		api.peer_connected.connect(_on_peer_connected)
	if not api.peer_disconnected.is_connected(_on_peer_disconnected):
		api.peer_disconnected.connect(_on_peer_disconnected)
	if not api.connected_to_server.is_connected(_on_connected_to_server):
		api.connected_to_server.connect(_on_connected_to_server)
	if not api.connection_failed.is_connected(_on_connection_failed):
		api.connection_failed.connect(_on_connection_failed)
	if not api.server_disconnected.is_connected(_on_server_disconnected):
		api.server_disconnected.connect(_on_server_disconnected)
	_signals_connected = true


func _disconnect_multiplayer_signals(api: MultiplayerAPI) -> void:
	if api.peer_connected.is_connected(_on_peer_connected):
		api.peer_connected.disconnect(_on_peer_connected)
	if api.peer_disconnected.is_connected(_on_peer_disconnected):
		api.peer_disconnected.disconnect(_on_peer_disconnected)
	if api.connected_to_server.is_connected(_on_connected_to_server):
		api.connected_to_server.disconnect(_on_connected_to_server)
	if api.connection_failed.is_connected(_on_connection_failed):
		api.connection_failed.disconnect(_on_connection_failed)
	if api.server_disconnected.is_connected(_on_server_disconnected):
		api.server_disconnected.disconnect(_on_server_disconnected)


func _start_guest_connection(reconnecting: bool) -> Error:
	if not _lan_enabled():
		return ERR_UNAVAILABLE
	if not _is_guest_session or _join_address.is_empty():
		return ERR_UNCONFIGURED
	_identity_token = _load_or_create_identity_token()
	if _identity_token.size() != IDENTITY_TOKEN_BYTES:
		_set_connection_state(&"failed", &"identity_unavailable")
		return ERR_CANT_CREATE
	if _network_peer != null:
		_network_peer.close()
		_network_peer = null
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(_join_address, _join_port, CHANNEL_COUNT)
	if error != OK:
		if reconnecting or _initial_join_completed:
			_schedule_reconnect(&"host_unavailable")
		else:
			_set_connection_state(&"failed", &"host_unavailable")
		return error
	_network_peer = peer
	_connect_multiplayer_signals()
	multiplayer.multiplayer_peer = peer
	_set_connection_state(&"connecting" if not reconnecting else &"reconnecting",
		&"connecting")
	return OK


func _on_connected_to_server() -> void:
	if not _is_guest_session:
		return
	_guest_peer_id = multiplayer.get_unique_id()
	_reconnect_timer = -1.0
	_set_connection_state(&"authenticating", &"authenticating")
	_rpc_authenticate.rpc_id(1, _identity_token, PROTOCOL_VERSION, _session_id,
		current_region_id, _region_epoch, _local_profile.duplicate(true), _local_chibi_id())


func _on_connection_failed() -> void:
	if not _is_guest_session or _stopping:
		return
	if _initial_join_completed:
		_schedule_reconnect(&"host_unavailable")
	else:
		_clear_peer_to_offline()
		_set_connection_state(&"failed", &"host_unavailable")


func _on_server_disconnected() -> void:
	if not _is_guest_session or _stopping:
		return
	_clear_remote_presence()
	_guest_cache = LanClientState.new()
	_guest_region_snapshot_ready = false
	_has_pending_pose = false
	if connection_state == &"reconnecting" and _reconnect_timer >= 0.0:
		roster_changed.emit()
		return
	_schedule_reconnect(&"host_closed")
	roster_changed.emit()


func _on_peer_connected(peer_id: int) -> void:
	if _is_host and peer_id > 1:
		guest_state_changed.emit(peer_id, &"authenticating", &"peer_connected")


func _on_peer_disconnected(peer_id: int) -> void:
	if _final_close_waiting.has(peer_id):
		_final_close_waiting.erase(peer_id)
		if _final_close_waiting.is_empty() and _final_close_timer >= 0.0:
			_finish_deferred_host_close()
	if _is_host and peer_id > 1:
		_drop_authenticated_peer(peer_id, &"disconnected", false, false)
	elif _is_guest_session and peer_id > 1:
		remote_peer_left.emit(peer_id)


func _schedule_reconnect(reason: StringName) -> void:
	_clear_peer_to_offline()
	_set_connection_state(&"reconnecting", reason)
	_reconnect_attempt += 1
	var delay := minf(0.5 * pow(2.0, float(mini(_reconnect_attempt - 1, 4))), 8.0)
	_reconnect_timer = delay


func _clear_peer_to_offline() -> void:
	_has_pending_pose = false
	_pending_pose = Transform3D.IDENTITY
	_pending_item_id = &""
	if _network_peer != null:
		_network_peer.close()
		_network_peer = null
	if is_inside_tree():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _has_active_network_connection() -> bool:
	if _network_peer == null or not is_instance_valid(_network_peer) \
			or _network_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return false
	var host_peer := _network_peer.get_peer(1)
	return host_peer != null and host_peer.is_active() \
		and host_peer.get_state() == ENetPacketPeer.STATE_CONNECTED


@rpc("any_peer", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_authenticate(token: PackedByteArray, version: int, expected_session_id: String,
		expected_region_id: StringName, expected_region_epoch: int,
		guest_profile: Dictionary, chibi_id: String = "") -> void:
	if not _is_host:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if peer_id <= 1 or _authenticated_peers.has(peer_id) \
			or not _consume_rate(peer_id, &"auth", 2):
		return
	if version != PROTOCOL_VERSION:
		_rpc_join_response.rpc_id(peer_id, false, &"version_mismatch", &"", {})
		guest_state_changed.emit(peer_id, &"failed", &"version_mismatch")
		return
	if token.size() != IDENTITY_TOKEN_BYTES:
		_rpc_join_response.rpc_id(peer_id, false, &"authentication_failed", &"", {})
		guest_state_changed.emit(peer_id, &"failed", &"authentication_failed")
		return
	if not _wire_value_valid(guest_profile):
		_rpc_join_response.rpc_id(peer_id, false, &"profile_invalid", &"", {})
		guest_state_changed.emit(peer_id, &"failed", &"profile_invalid")
		return
	var actor_id := _derive_actor_id(token)
	if not expected_session_id.is_empty():
		if expected_session_id != _session_id or expected_region_id != current_region_id \
				or expected_region_epoch != _region_epoch:
			_rpc_join_response.rpc_id(peer_id, false, &"session_ended", &"", {})
			guest_state_changed.emit(peer_id, &"failed", &"session_ended")
			return
		if actor_id != _reserved_guest_actor_id:
			_rpc_join_response.rpc_id(peer_id, false, &"session_identity_mismatch", &"", {})
			guest_state_changed.emit(peer_id, &"failed", &"session_identity_mismatch")
			return
	elif not _reserved_guest_actor_id.is_empty():
		_rpc_join_response.rpc_id(peer_id, false, &"session_occupied", &"", {})
		guest_state_changed.emit(peer_id, &"failed", &"session_occupied")
		return
	if _transfer_commit_pending_attach or not _pending_transfer_destination.is_empty():
		_rpc_join_response.rpc_id(peer_id, false, &"region_transfer_pending", &"", {})
		guest_state_changed.emit(peer_id, &"failed", &"region_transfer_pending")
		return
	if host_mode == HOST_MODE_PRIVATE:
		_rpc_join_response.rpc_id(peer_id, false, &"host_private", &"", {})
		guest_state_changed.emit(peer_id, &"failed", &"host_private")
		return
	if _authenticated_peers.size() >= MAX_AUTHENTICATED_GUESTS:
		_rpc_join_response.rpc_id(peer_id, false, &"session_occupied", &"", {})
		guest_state_changed.emit(peer_id, &"failed", &"session_occupied")
		return
	if _bridge == null or not _bridge_supports_transport(_bridge):
		_rpc_join_response.rpc_id(peer_id, false, &"presence_unavailable", &"", {})
		guest_state_changed.emit(peer_id, &"failed", &"world_unavailable")
		return
	if _bridge.has_method("admit_inventory_identity") and not bool(
			_bridge.call("admit_inventory_identity", actor_id, chibi_id)):
		_rpc_join_response.rpc_id(peer_id, false, &"session_identity_mismatch", &"", {})
		return
	var admission: Variant = _bridge.call("connect_guest", peer_id, actor_id)
	if not admission is Dictionary or not bool(admission.get("ok", false)):
		var reason := StringName(str(admission.get("reason", &"peer_unauthorized"))) \
			if admission is Dictionary else &"peer_unauthorized"
		_rpc_join_response.rpc_id(peer_id, false, reason, &"", {})
		guest_state_changed.emit(peer_id, &"failed", reason)
		return
	var initial: Variant = admission.get("snapshot", {})
	if not initial is Dictionary or not _valid_state_packet(initial) \
			or initial.get("kind") != &"snapshot":
		_bridge.call("disconnect_guest", peer_id)
		_rpc_join_response.rpc_id(peer_id, false, &"snapshot_invalid", &"", {})
		guest_state_changed.emit(peer_id, &"failed", &"snapshot_invalid")
		return
	var sanitized_guest_profile := _sanitize_profile(guest_profile)
	var client_already_attached := expected_session_id == _session_id and not _session_id.is_empty()
	var legacy_region := current_region_id.is_empty()
	_authenticated_peers[peer_id] = {
		"actor_id": actor_id,
		"chibi_id": chibi_id,
		"profile": sanitized_guest_profile,
		"connected": true,
		"bridge_ready": true,
		"client_ready": client_already_attached or legacy_region,
		"region_ready": client_already_attached or legacy_region,
	}
	_reserved_guest_actor_id = actor_id
	var wrapped_initial := _wrap_region_snapshot(initial, sanitized_guest_profile)
	_rpc_join_response.rpc_id(peer_id, true, &"", actor_id, wrapped_initial)
	guest_state_changed.emit(peer_id, &"connected", &"authenticated")
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_join_response(ok: bool, reason: StringName, actor_id: StringName,
		initial_packet: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session:
		return
	if not ok:
		_clear_peer_to_offline()
		if _initial_join_completed:
			if _reconnectable_reason(reason):
				_schedule_reconnect(reason)
			else:
				_end_guest_session(reason)
		else:
			if reason == &"session_ended" or reason == &"session_identity_mismatch":
				_end_guest_session(reason)
			else:
				_set_connection_state(&"failed", reason)
		return
	_set_connection_state(&"synchronizing", &"snapshot_received")
	var expected_actor_id := _derive_actor_id(_identity_token)
	if actor_id != expected_actor_id or not _valid_state_packet(initial_packet) \
			or initial_packet.get("kind") != LanPacketProtocol.PACKET_KIND_SNAPSHOT:
		_clear_peer_to_offline()
		_set_connection_state(&"failed", &"snapshot_invalid")
		return
	var cache := LanClientState.new()
	var packet_session := str(initial_packet.get("session_id", ""))
	var packet_region := StringName(str(initial_packet.get("region_id", &"")))
	var packet_region_epoch := int(initial_packet.get("region_epoch", 0))
	if not cache.begin_region(packet_session, packet_region, packet_region_epoch,
			StringName(str(initial_packet.get("host_mode", HOST_MODE_PRIVATE))),
			initial_packet.get("host_profile", {}), initial_packet.get("guest_profile", {})) \
			or not cache.apply(initial_packet):
		_clear_peer_to_offline()
		_set_connection_state(&"failed", &"snapshot_invalid")
		return
	guest_actor_id = actor_id
	_guest_cache = cache
	_session_id = packet_session
	current_region_id = packet_region
	_region_epoch = packet_region_epoch
	host_mode = cache.host_mode
	_remote_host_profile = cache.host_profile.duplicate(true)
	_local_profile = cache.guest_profile.duplicate(true)
	if current_region_id.is_empty():
		_guest_region_attached = true
	_guest_region_snapshot_ready = true
	_send_guest_region_attached_if_ready()
	_emit_state_packet(initial_packet)
	_initial_join_completed = true
	_reconnect_attempt = 0
	_set_connection_state(&"connected", &"ready")
	roster_changed.emit()
	if not _join_ready_emitted:
		_join_ready_emitted = true
		join_ready.emit(guest_actor_id, initial_packet.duplicate(true))


## Inventory messages contain intents only. The host resolves the Chibi from
## the authenticated connection and the region bridge validates the action.
func send_inventory_intent(request_id: int, intent: Dictionary) -> bool:
	if not _is_guest_session or connection_state != &"connected" or request_id <= 0:
		return false
	if not _wire_value_valid(intent):
		return false
	_rpc_inventory_intent.rpc_id(1, _session_id, current_region_id, _region_epoch, request_id, intent)
	return true


func next_inventory_request_id() -> int:
	_next_inventory_request += 1
	return _next_inventory_request


@rpc("any_peer", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_inventory_intent(session_id: String, region_id: StringName, epoch: int,
		request_id: int, intent: Dictionary) -> void:
	if not _is_host or session_id != _session_id or region_id != current_region_id or epoch != _region_epoch:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var guest: Dictionary = _authenticated_peers.get(peer_id, {})
	if (guest.is_empty() or not bool(guest.get("region_ready", false)) or request_id <= 0
			or not _consume_rate(peer_id, &"inventory", 20) or not _wire_value_valid(intent)):
		return
	if _bridge == null or not _bridge.has_method("handle_inventory_intent"):
		return
	var result: Variant = _bridge.call("handle_inventory_intent", peer_id, request_id, intent)
	if result is Dictionary:
		_rpc_inventory_result.rpc_id(peer_id, _session_id, region_id, epoch, request_id, result)


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_inventory_result(session_id: String, region_id: StringName, epoch: int,
		request_id: int, result: Dictionary) -> void:
	if (multiplayer.get_remote_sender_id() != 1 or not _is_guest_session or session_id != _session_id
			or region_id != current_region_id or epoch != _region_epoch or not _wire_value_valid(result)):
		return
	inventory_result_received.emit(request_id, result.duplicate(true))


func _local_chibi_id() -> String:
	var identity := get_node_or_null("/root/AdventureIdentity")
	return str(identity.call("chibi_id")) if identity != null else ""


@rpc("any_peer", "call_remote", "unreliable_ordered", PRESENCE_CHANNEL)
func _rpc_send_pose(session_id: String, region_id: StringName, region_epoch: int,
		pose: Transform3D, claimed_item_id: StringName) -> void:
	if not _is_host:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _authenticated_peers.has(peer_id) or session_id != _session_id \
			or region_id != current_region_id or region_epoch != _region_epoch \
			or _transfer_commit_pending_attach or not pose.is_finite() \
			or not _consume_rate(peer_id, &"presence", MAX_PRESENCE_PER_SECOND):
		return
	if not claimed_item_id.is_empty() and _sanitize_carried_item(claimed_item_id).is_empty():
		return
	var accepted := pose
	if _bridge != null and bool(_authenticated_peers[peer_id].get("region_ready", false)) \
			and _bridge.has_method("update_guest_pose"):
		var bridge_pose: Variant = _bridge.call("update_guest_pose", peer_id, pose)
		if bridge_pose is Transform3D and bridge_pose.is_finite():
			accepted = _normalized_pose(bridge_pose)
	else:
		return
	var carried_item := _sanitize_carried_item(claimed_item_id)
	_remote_peers[peer_id] = true
	remote_pose.emit(peer_id, accepted, carried_item)
	_broadcast_presence(peer_id, accepted, carried_item, peer_id, _region_epoch)


@rpc("authority", "call_remote", "unreliable_ordered", PRESENCE_CHANNEL)
func _rpc_presence(session_id: String, region_id: StringName, region_epoch: int,
		peer_id: int, pose: Transform3D, item_id: StringName) -> void:
	var sender_id := multiplayer.get_remote_sender_id()
	if not pose.is_finite() or session_id != _session_id or region_id != current_region_id \
			or region_epoch != _region_epoch or _transfer_commit_pending_attach \
			or _transfer_guest_waiting_for_region:
		return
	var carried_item := _sanitize_carried_item(item_id)
	if not item_id.is_empty() and carried_item.is_empty():
		return
	if _is_guest_session:
		if sender_id != 1 or peer_id <= 0 or not _guest_region_attached \
				or not _guest_region_snapshot_ready:
			return
		_remote_peers[peer_id] = true
		remote_pose.emit(peer_id, _normalized_pose(pose), carried_item)
	elif _is_host:
		if sender_id != 1 or peer_id <= 0 or peer_id == 1:
			return
		if not _authenticated_peers.has(peer_id) \
				or not bool(_authenticated_peers[peer_id].get("region_ready", false)):
			return
		_remote_peers[peer_id] = true
		remote_pose.emit(peer_id, _normalized_pose(pose), carried_item)


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_peer_left(session_id: String, region_id: StringName, region_epoch: int,
		peer_id: int) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session or peer_id <= 0 \
			or session_id != _session_id or region_id != current_region_id \
			or region_epoch != _region_epoch:
		return
	_remote_peers.erase(peer_id)
	remote_peer_left.emit(peer_id)


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_host_closing(reason: StringName) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session:
		return
	_schedule_reconnect(reason)


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_region_transfer_offer(session_id: String, region_epoch: int,
		offer_id: int, destination_id: StringName) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session \
			or session_id != _session_id or region_epoch != _region_epoch \
			or offer_id <= 0 or not _is_launchable_region(destination_id) \
			or destination_id == current_region_id or not _pending_transfer_destination.is_empty():
		return
	_pending_transfer_destination = destination_id
	_pending_transfer_offer_id = offer_id
	_pending_transfer_response = false
	region_transfer_offered.emit(destination_id)


@rpc("any_peer", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_region_transfer_response(session_id: String, region_epoch: int,
		offer_id: int, follow: bool) -> void:
	if not _is_host:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _authenticated_peers.has(peer_id) or session_id != _session_id \
			or region_epoch != _region_epoch or offer_id != _pending_transfer_offer_id \
			or _pending_transfer_destination.is_empty() or _pending_transfer_response:
		return
	_pending_transfer_response = true
	if follow:
		_commit_region_transfer(_pending_transfer_destination, true)
	else:
		var destination := _pending_transfer_destination
		_drop_authenticated_peer(peer_id, &"transfer_declined", true, true)
		_commit_region_transfer(destination, false)


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_region_transfer_commit(session_id: String, from_epoch: int, to_epoch: int,
		destination_id: StringName) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session \
			or session_id != _session_id or from_epoch != _region_epoch \
			or to_epoch != from_epoch + 1 or not _is_launchable_region(destination_id) \
			or destination_id == current_region_id \
			or destination_id != _pending_transfer_destination \
			or not _pending_transfer_response or not _pending_transfer_follow:
		return
	_previous_region_id = current_region_id
	current_region_id = destination_id
	_region_epoch = to_epoch
	_guest_offer_suspended_region_id = &""
	_guest_cache.begin_region(_session_id, current_region_id, _region_epoch,
		host_mode, _remote_host_profile, _local_profile)
	_transfer_commit_pending_attach = true
	_transfer_guest_waiting_for_region = true
	_guest_region_attached = false
	_guest_region_snapshot_ready = false
	_guest_region_attach_ack_sent = false
	_has_pending_pose = false
	_pending_pose = Transform3D.IDENTITY
	_pending_item_id = &""
	_clear_remote_presence()
	_reset_pending_transfer()
	roster_changed.emit()
	region_transfer_started.emit(destination_id)


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_region_transfer_cancelled(session_id: String, region_epoch: int,
		offer_id: int, destination_id: StringName) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session \
			or session_id != _session_id or region_epoch != _region_epoch \
			or offer_id != _pending_transfer_offer_id \
			or destination_id != _pending_transfer_destination:
		return
	_reset_pending_transfer()
	region_transfer_offer_cancelled.emit(destination_id)


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_region_ready(session_id: String, region_id: StringName,
		region_epoch: int, packet: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session \
			or session_id != _session_id or region_id != current_region_id \
			or region_epoch != _region_epoch or not _transfer_guest_waiting_for_region:
		return
	if not _apply_region_packet(packet):
		_rpc_region_load_failed.rpc_id(1, _session_id, current_region_id,
			_region_epoch, &"snapshot_invalid")
		_end_guest_session(&"snapshot_invalid")
		return
	_guest_region_snapshot_ready = true
	_send_guest_region_attached_if_ready()
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_guest_region_suspended(session_id: String, region_id: StringName,
		region_epoch: int, offer_id: int) -> void:
	if not _is_host:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _authenticated_peers.has(peer_id) or session_id != _session_id \
			or region_id != current_region_id or region_epoch != _region_epoch \
			or _pending_transfer_destination.is_empty() \
			or offer_id != _pending_transfer_offer_id:
		return
	_authenticated_peers[peer_id]["client_ready"] = false
	_authenticated_peers[peer_id]["region_ready"] = false
	_remote_peers.erase(peer_id)
	remote_peer_left.emit(peer_id)
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_guest_region_attached(session_id: String, region_id: StringName,
		region_epoch: int) -> void:
	if not _is_host:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _authenticated_peers.has(peer_id) or session_id != _session_id \
			or region_id != current_region_id or region_epoch != _region_epoch:
		return
	_authenticated_peers[peer_id]["client_ready"] = true
	_maybe_mark_guest_region_ready(peer_id)


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_guest_session_ended(session_id: String, region_epoch: int,
		reason: StringName) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session \
			or session_id != _session_id or region_epoch != _region_epoch:
		return
	_rpc_guest_session_ended_ack.rpc_id(1)
	_end_guest_session(reason)


@rpc("any_peer", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_guest_session_ended_ack() -> void:
	var peer_id := multiplayer.get_remote_sender_id()
	if not _final_close_waiting.has(peer_id):
		return
	_final_close_waiting.erase(peer_id)
	if _final_close_waiting.is_empty() and _final_close_timer >= 0.0:
		_finish_deferred_host_close()


@rpc("any_peer", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_guest_profile(session_id: String, region_id: StringName,
		region_epoch: int, profile: Dictionary) -> void:
	if not _is_host:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _authenticated_peers.has(peer_id) or session_id != _session_id \
			or region_id != current_region_id or region_epoch != _region_epoch \
			or not _wire_value_valid(profile):
		return
	var sanitized := _sanitize_profile(profile)
	_authenticated_peers[peer_id]["profile"] = sanitized
	_remote_profiles[peer_id] = sanitized.duplicate(true)
	_emit_host_session_state()
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_host_session_state(session_id: String, region_id: StringName,
		region_epoch: int, mode: StringName, host_profile: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session \
			or session_id != _session_id or region_id != current_region_id \
			or region_epoch != _region_epoch or mode not in [HOST_MODE_PRIVATE, HOST_MODE_PUBLIC] \
			or not _wire_value_valid(host_profile):
		return
	host_mode = mode
	_remote_host_profile = _sanitize_profile(host_profile)
	_guest_cache.host_mode = mode
	_guest_cache.host_profile = _remote_host_profile.duplicate(true)
	roster_changed.emit()


@rpc("any_peer", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_region_load_failed(session_id: String, region_id: StringName,
		region_epoch: int, reason: StringName) -> void:
	if not _is_host:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _authenticated_peers.has(peer_id) or session_id != _session_id \
			or region_id != current_region_id or region_epoch != _region_epoch:
		return
	_drop_authenticated_peer(peer_id, reason, true, true)


@rpc("any_peer", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_guest_leave_session(session_id: String, region_id: StringName,
		region_epoch: int) -> void:
	if not _is_host:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	if not _authenticated_peers.has(peer_id) or session_id != _session_id \
			or region_id != current_region_id or region_epoch != _region_epoch:
		return
	_drop_authenticated_peer(peer_id, &"guest_left", false, true)


func _broadcast_presence(peer_id: int, pose: Transform3D, item_id: StringName,
		except_peer_id: int, region_epoch: int) -> void:
	if _is_host:
		for target_peer_id: int in _authenticated_peers.keys():
			if target_peer_id != except_peer_id \
					and bool(_authenticated_peers[target_peer_id].get("region_ready", false)):
				_rpc_presence.rpc_id(target_peer_id, _session_id, current_region_id,
					region_epoch, peer_id, pose, item_id)


func _drop_authenticated_peer(peer_id: int, reason: StringName, notify_peer: bool,
		final_session: bool = false) -> void:
	var admitted: Dictionary = _authenticated_peers.get(peer_id, {})
	if admitted.is_empty():
		return
	if notify_peer and _network_peer != null:
		if final_session:
			_final_close_waiting[peer_id] = true
			_rpc_guest_session_ended.rpc_id(peer_id, _session_id, _region_epoch, reason)
		else:
			_rpc_host_closing.rpc_id(peer_id, reason)
	_authenticated_peers.erase(peer_id)
	_rate_windows.erase(peer_id)
	if _bridge != null and _bridge.has_method("disconnect_guest"):
		_bridge.call("disconnect_guest", peer_id)
	guest_state_changed.emit(peer_id, &"disconnected", reason)
	_remote_profiles.erase(peer_id)
	_remote_peers.erase(peer_id)
	remote_peer_left.emit(peer_id)
	for target_peer_id: int in _authenticated_peers.keys():
		_rpc_peer_left.rpc_id(target_peer_id, _session_id, current_region_id,
			_region_epoch, peer_id)
	if notify_peer and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		var network_peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		var enet_peer := network_peer.get_peer(peer_id)
		if enet_peer != null and enet_peer.is_active():
			enet_peer.peer_disconnect_later()
	if final_session:
		_reserved_guest_actor_id = &""
	roster_changed.emit()


func _reconnectable_reason(reason: StringName) -> bool:
	return reason in [&"host_unavailable", &"host_closed", &"disconnected", &"region_transfer_pending"]


func _clear_remote_presence() -> void:
	for peer_id: int in _remote_peers.keys():
		remote_peer_left.emit(peer_id)
	_remote_peers.clear()


func _emit_state_packet(packet: Dictionary) -> void:
	state_packet_received.emit(packet.duplicate(true))


func latest_guest_state_packet() -> Dictionary:
	return _guest_cache.snapshot() if _guest_cache != null else {}


func broadcast_region_snapshot() -> void:
	if not _is_host or _bridge == null or _transfer_commit_pending_attach:
		return
	for peer_id: int in _authenticated_peers.keys():
		var guest: Dictionary = _authenticated_peers[peer_id]
		if not bool(guest.get("bridge_ready", false)) or not multiplayer.get_peers().has(peer_id):
			continue
		var world_packet: Variant = {}
		if _bridge.has_method("next_snapshot_for_guest"):
			world_packet = _bridge.call("next_snapshot_for_guest", peer_id)
		elif _bridge.has_method("snapshot_for_guest"):
			world_packet = _bridge.call("snapshot_for_guest", peer_id)
		if not world_packet is Dictionary or not _valid_state_packet(world_packet):
			continue
		var profile: Dictionary = guest.get("profile", DEFAULT_PROFILE)
		var wrapped := _wrap_region_snapshot(world_packet, profile)
		_rpc_region_state_update.rpc_id(peer_id, _session_id, current_region_id, _region_epoch, wrapped)


@rpc("authority", "call_remote", "reliable", RELIABLE_CHANNEL)
func _rpc_region_state_update(session_id: String, region_id: StringName,
		region_epoch: int, packet: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1 or not _is_guest_session:
		return
	if session_id != _session_id or region_id != current_region_id or region_epoch != _region_epoch:
		return
	_apply_region_packet(packet)


func _consume_rate(peer_id: int, bucket: StringName, limit: int) -> bool:
	var now := Time.get_ticks_msec()
	var peer_window: Dictionary = _rate_windows.get(peer_id, {})
	var samples: Array = peer_window.get(bucket, [])
	while not samples.is_empty() and now - int(samples[0]) >= 1000:
		samples.pop_front()
	if samples.size() >= limit:
		peer_window[bucket] = samples
		_rate_windows[peer_id] = peer_window
		return false
	samples.append(now)
	peer_window[bucket] = samples
	_rate_windows[peer_id] = peer_window
	return true


func _valid_state_packet(packet: Dictionary) -> bool:
	var epoch: Variant = packet.get("epoch")
	var revision: Variant = packet.get("revision")
	var state: Variant = packet.get("state")
	return packet.get("version", 0) == PROTOCOL_VERSION \
		and epoch is int and epoch >= 1 \
		and revision is int and revision >= 0 \
		and packet.get("kind") == &"snapshot" \
		and state is Dictionary and _wire_value_valid(packet)


func _wire_value_valid(value: Variant) -> bool:
	var budget := [MAX_WIRE_BYTES]
	if not _wire_value_valid_recursive(value, budget, 0):
		return false
	return var_to_bytes(value).size() <= MAX_WIRE_BYTES


func _wire_value_valid_recursive(value: Variant, budget: Array, depth: int) -> bool:
	if depth > MAX_WIRE_DEPTH or budget[0] < 0:
		return false
	budget[0] -= 8
	if value is Dictionary:
		if value.size() > MAX_CONTAINER_ITEMS:
			return false
		for key: Variant in value:
			if not _wire_value_valid_recursive(key, budget, depth + 1) \
					or not _wire_value_valid_recursive(value[key], budget, depth + 1):
				return false
		return budget[0] >= 0
	if value is Array:
		if value.size() > MAX_CONTAINER_ITEMS:
			return false
		for item: Variant in value:
			if not _wire_value_valid_recursive(item, budget, depth + 1):
				return false
		return budget[0] >= 0
	if value is String or value is StringName:
		budget[0] -= String(value).length() * 4
		return String(value).length() <= 4096 and budget[0] >= 0
	if value is PackedByteArray:
		budget[0] -= value.size()
		return value.size() <= MAX_WIRE_BYTES and budget[0] >= 0
	if typeof(value) in [TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID]:
		return false
	if typeof(value) in [TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY,
			TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY,
			TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR2_ARRAY,
			TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY]:
		var packed_size: int = value.size()
		if packed_size > MAX_CONTAINER_ITEMS:
			return false
		budget[0] -= packed_size * 32
	return budget[0] >= 0


func _load_or_create_identity_token() -> PackedByteArray:
	var path := identity_path_override if not identity_path_override.is_empty() else IDENTITY_PATH
	if FileAccess.file_exists(path):
		var input := FileAccess.open(path, FileAccess.READ)
		if input != null:
			var token := input.get_buffer(IDENTITY_TOKEN_BYTES)
			var extra := input.get_buffer(1)
			input.close()
			if token.size() == IDENTITY_TOKEN_BYTES and extra.is_empty():
				return token
	var token := Crypto.new().generate_random_bytes(IDENTITY_TOKEN_BYTES)
	if token.size() != IDENTITY_TOKEN_BYTES:
		return PackedByteArray()
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return PackedByteArray()
	output.store_buffer(token)
	output.flush()
	output.close()
	return token


func _derive_actor_id(token: PackedByteArray) -> StringName:
	if token.size() != IDENTITY_TOKEN_BYTES:
		return &""
	var hashing := HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256) != OK or hashing.update(token) != OK:
		return &""
	return StringName("guest:" + hashing.finish().hex_encode())


func _normalized_pose(pose: Transform3D) -> Transform3D:
	if not pose.is_finite():
		return Transform3D.IDENTITY
	var yaw := pose.basis.orthonormalized().get_euler().y
	if not is_finite(yaw):
		return Transform3D(Basis.IDENTITY, pose.origin)
	return Transform3D(Basis(Vector3.UP, yaw), pose.origin)


func _sanitize_carried_item(item_id: StringName) -> StringName:
	var text := String(item_id)
	if text.is_empty():
		return &""
	if text.length() > MAX_CARRIED_ITEM_ID_LENGTH:
		return &""
	for index in text.length():
		var codepoint := text.unicode_at(index)
		if codepoint < 33 or codepoint > 126:
			return &""
	return item_id


func _is_ip_literal(address: String) -> bool:
	if ":" not in address:
		var octets := address.split(".", true)
		if octets.size() != 4:
			return false
		for octet: String in octets:
			if octet.is_empty() or octet.length() > 3:
				return false
			for index in octet.length():
				var codepoint := octet.unicode_at(index)
				if codepoint < 48 or codepoint > 57:
					return false
			if int(octet) > 255:
				return false
		return true
	if address.count("::") > 1 or "%" in address:
		return false
	var compressed := "::" in address
	if (address.begins_with(":") and not address.begins_with("::")) \
			or (address.ends_with(":") and not address.ends_with("::")):
		return false
	var normalized := address.replace("::", ":") if compressed else address
	var groups := normalized.split(":", false)
	if (compressed and groups.size() >= 8) or (not compressed and groups.size() != 8):
		return false
	for group: String in groups:
		if group.is_empty() or group.length() > 4:
			return false
		for index in group.length():
			var codepoint := group.to_lower().unicode_at(index)
			if not ((codepoint >= 48 and codepoint <= 57) or (codepoint >= 97 and codepoint <= 102)):
				return false
	return compressed or groups.size() == 8


func _bridge_supports_transport(bridge: Object) -> bool:
	if not is_instance_valid(bridge):
		return false
	for method_name: StringName in [&"connect_guest", &"disconnect_guest",
			&"update_guest_pose", &"snapshot_for_guest"]:
		if not bridge.has_method(method_name):
			return false
	return true


func _is_launchable_region(region_id: StringName) -> bool:
	if region_id.is_empty() or not _wire_value_valid(region_id):
		return false
	_ensure_region_catalog()
	var record: Variant = _region_destinations.get(region_id)
	return record is Dictionary and AtlasCatalog.supports_lan(record)


func _ensure_region_catalog() -> void:
	var catalog_path := AtlasCatalog.default_path()
	if catalog_path == _region_catalog_path:
		return
	var catalog := AtlasCatalog.new()
	catalog.read_catalog(catalog_path)
	_region_catalog_path = catalog_path
	_region_destinations = catalog.destinations.duplicate(true)


func _new_session_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(IDENTITY_TOKEN_BYTES)
	if bytes.size() == IDENTITY_TOKEN_BYTES:
		return bytes.hex_encode()
	return "%s-%s" % [str(Time.get_ticks_usec()), str(get_instance_id())]


func _finish_deferred_host_close() -> void:
	_final_close_timer = -1.0
	_final_close_waiting.clear()
	if _closing_network_peer != null:
		_closing_network_peer.close()
		_closing_network_peer = null
	if not _is_host and _network_peer == null and is_inside_tree():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _sanitize_profile(profile: Dictionary) -> Dictionary:
	var clean_name := _sanitize_profile_name(str(profile.get("name", "Chibi")))
	var appearance: Variant = profile.get("appearance", {})
	var record: Dictionary = appearance if appearance is Dictionary else {}
	var catalog: Dictionary = _wardrobe_catalog()
	var presets: Dictionary = catalog.get("presets", {})
	var preset_keys := presets.keys()
	var base := str(record.get("base", "chibi"))
	if not presets.has(base):
		base = "chibi" if presets.has("chibi") else str(preset_keys[0]) if not preset_keys.is_empty() else "chibi"
	var allowed_styles: Dictionary = catalog.get("styles", {})
	var styles_in: Variant = record.get("styles", {})
	var clean_styles: Dictionary = {}
	if styles_in is Dictionary:
		for slot in PROFILE_STYLE_SLOTS:
			if not styles_in.has(slot):
				continue
			var selected := str(styles_in[slot])
			var allowed: Variant = allowed_styles.get(slot, [])
			if allowed is Array and selected in allowed:
				clean_styles[slot] = selected
	var allowed_colors: Dictionary = catalog.get("color_channels", {})
	var colors_in: Variant = record.get("colors", {})
	var clean_colors: Dictionary = {}
	if colors_in is Dictionary:
		for channel in allowed_colors.keys():
			if not colors_in.has(channel):
				continue
			var color_value: Variant = colors_in[channel]
			var color_text: String = "#" + color_value.to_html(true) if color_value is Color \
				else str(color_value).strip_edges()
			if _is_hex_color(color_text):
				clean_colors[str(channel)] = color_text.to_lower()
	return {"name": clean_name, "appearance": {
		"base": base, "styles": clean_styles, "colors": clean_colors}}


func _sanitize_profile_name(raw_name: String) -> String:
	var cleaned := ""
	var trimmed := raw_name.strip_edges()
	for index in trimmed.length():
		var codepoint := trimmed.unicode_at(index)
		if codepoint < 32 or codepoint == 127 or codepoint == 91 or codepoint == 93:
			continue
		cleaned += trimmed.substr(index, 1)
		if cleaned.length() >= LanPacketProtocol.MAX_PROFILE_NAME_LENGTH:
			break
	return cleaned if not cleaned.is_empty() else "Chibi"


func _is_hex_color(value: String) -> bool:
	if value.length() not in [7, 9] or not value.begins_with("#"):
		return false
	for index in range(1, value.length()):
		var codepoint := value.to_lower().unicode_at(index)
		if not ((codepoint >= 48 and codepoint <= 57) or (codepoint >= 97 and codepoint <= 102)):
			return false
	return true


func _wardrobe_catalog() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(WARDROBE_CATALOG_PATH))
	return parsed if parsed is Dictionary else {}


func _roster_entry(peer_id: int, profile_value: Variant, is_peer_host: bool,
		is_local: bool, is_connected: bool = true) -> Dictionary:
	var profile: Dictionary = _sanitize_profile(profile_value) if profile_value is Dictionary \
		else DEFAULT_PROFILE.duplicate(true)
	return {"peer_id": peer_id, "name": profile.name,
		"appearance": profile.appearance.duplicate(true),
		"host": is_peer_host, "local": is_local, "connected": is_connected}


func _wrap_region_snapshot(world_packet: Dictionary, guest_profile: Dictionary) -> Dictionary:
	return LanPacketProtocol.wrap_snapshot(world_packet, _session_id, current_region_id,
		_region_epoch, host_mode, _host_profile, guest_profile)


func _apply_region_packet(packet: Dictionary) -> bool:
	if not _valid_state_packet(packet) or str(packet.get("session_id", "")) != _session_id \
			or StringName(str(packet.get("region_id", &""))) != current_region_id \
			or int(packet.get("region_epoch", 0)) != _region_epoch:
		return false
	var packet_host_profile: Variant = packet.get("host_profile", {})
	var packet_guest_profile: Variant = packet.get("guest_profile", {})
	if not packet_host_profile is Dictionary or not packet_guest_profile is Dictionary:
		return false
	if not _guest_cache.begin_region(_session_id, current_region_id, _region_epoch,
			StringName(str(packet.get("host_mode", HOST_MODE_PRIVATE))),
			packet_host_profile, packet_guest_profile):
		return false
	if not _guest_cache.apply(packet):
		return false
	host_mode = _guest_cache.host_mode
	_remote_host_profile = _guest_cache.host_profile.duplicate(true)
	_local_profile = _guest_cache.guest_profile.duplicate(true)
	_emit_state_packet(packet)
	return true


func _admit_guest_to_attached_region() -> bool:
	for peer_id: int in _authenticated_peers.keys():
		var guest: Dictionary = _authenticated_peers[peer_id]
		if not multiplayer.get_peers().has(peer_id):
			_drop_authenticated_peer(peer_id, &"disconnected", false, false)
			continue
		var actor_id := StringName(str(guest.get("actor_id", &"")))
		if _bridge.has_method("admit_inventory_identity") and not bool(
				_bridge.call("admit_inventory_identity", actor_id, str(guest.get("chibi_id", "")))):
			_drop_authenticated_peer(peer_id, &"session_identity_mismatch", true, true)
			continue
		var admission: Variant = _bridge.call("connect_guest", peer_id, actor_id)
		if not admission is Dictionary or not bool(admission.get("ok", false)):
			_drop_authenticated_peer(peer_id, &"region_unavailable", true, true)
			continue
		var world_packet: Variant = admission.get("snapshot", {})
		if not world_packet is Dictionary or not _valid_state_packet(world_packet) \
				or world_packet.get("kind") != LanPacketProtocol.PACKET_KIND_SNAPSHOT:
			_bridge.call("disconnect_guest", peer_id)
			_drop_authenticated_peer(peer_id, &"snapshot_invalid", true, true)
			continue
		guest["bridge_ready"] = true
		guest["region_ready"] = false
		_authenticated_peers[peer_id] = guest
		var profile: Dictionary = guest.get("profile", DEFAULT_PROFILE)
		var packet := _wrap_region_snapshot(world_packet, profile)
		_rpc_region_ready.rpc_id(peer_id, _session_id, current_region_id,
			_region_epoch, packet)
		_maybe_mark_guest_region_ready(peer_id)
	return true


func _maybe_mark_guest_region_ready(peer_id: int) -> void:
	if not _authenticated_peers.has(peer_id):
		return
	var guest: Dictionary = _authenticated_peers[peer_id]
	if not bool(guest.get("bridge_ready", false)) or not bool(guest.get("client_ready", false)):
		return
	guest["region_ready"] = true
	_authenticated_peers[peer_id] = guest
	_transfer_guest_waiting_for_region = false
	_emit_host_session_state()
	roster_changed.emit()


func _send_guest_region_attached_if_ready() -> void:
	if not _is_guest_session or connection_state != &"connected" \
			or not _guest_region_attached or not _guest_region_snapshot_ready \
			or _guest_region_attach_ack_sent:
		return
	_guest_region_attach_ack_sent = true
	_rpc_guest_region_attached.rpc_id(1, _session_id, current_region_id, _region_epoch)
	_transfer_commit_pending_attach = false
	_transfer_guest_waiting_for_region = false
	_previous_region_id = &""
	roster_changed.emit()


func _emit_host_session_state() -> void:
	if not _is_host:
		return
	for peer_id: int in _authenticated_peers.keys():
		if bool(_authenticated_peers[peer_id].get("region_ready", false)):
			_rpc_host_session_state.rpc_id(peer_id, _session_id, current_region_id,
				_region_epoch, host_mode, _host_profile.duplicate(true))


func _resolve_transfer_timeout() -> void:
	if _pending_transfer_destination.is_empty() or _pending_transfer_response:
		return
	var destination := _pending_transfer_destination
	if not _authenticated_peers.is_empty():
		var peer_id := int(_authenticated_peers.keys()[0])
		_drop_authenticated_peer(peer_id, &"transfer_timeout", true, true)
	else:
		_reserved_guest_actor_id = &""
	_commit_region_transfer(destination, false)


func _commit_region_transfer(destination_id: StringName, keep_guest: bool) -> void:
	if not _is_host or not _is_launchable_region(destination_id):
		_reset_pending_transfer()
		return
	var previous_id := current_region_id
	var previous_epoch := _region_epoch
	var travelling_peer_id := -1
	if keep_guest and not _authenticated_peers.is_empty():
		travelling_peer_id = int(_authenticated_peers.keys()[0])
		if _bridge != null and _bridge.has_method("disconnect_guest"):
			_bridge.call("disconnect_guest", travelling_peer_id)
		_authenticated_peers[travelling_peer_id]["bridge_ready"] = false
		_authenticated_peers[travelling_peer_id]["client_ready"] = false
		_authenticated_peers[travelling_peer_id]["region_ready"] = false
	else:
		for peer_id: int in _authenticated_peers.keys():
			_drop_authenticated_peer(peer_id, &"transfer_declined", true, true)
		_reserved_guest_actor_id = &""
	_previous_region_id = previous_id
	current_region_id = destination_id
	_region_epoch = previous_epoch + 1
	_bridge = null
	_transfer_commit_pending_attach = true
	_transfer_guest_waiting_for_region = travelling_peer_id > 1
	_has_pending_pose = false
	_pending_pose = Transform3D.IDENTITY
	_pending_item_id = &""
	_clear_remote_presence()
	_reset_pending_transfer()
	if travelling_peer_id > 1:
		_rpc_region_transfer_commit.rpc_id(travelling_peer_id, _session_id,
			previous_epoch, _region_epoch, destination_id)
	roster_changed.emit()
	region_transfer_started.emit(destination_id)


func _current_transfer_target() -> StringName:
	return current_region_id


func _reset_pending_transfer() -> void:
	_pending_transfer_destination = &""
	_pending_transfer_offer_id = 0
	_pending_transfer_timer = -1.0
	_pending_transfer_response = false
	_pending_transfer_follow = false


func _reset_transfer_state() -> void:
	_reset_pending_transfer()
	_previous_region_id = &""
	_transfer_commit_pending_attach = false
	_transfer_guest_waiting_for_region = false
	_guest_offer_suspended_region_id = &""
	_guest_region_attached = false
	_guest_region_snapshot_ready = false
	_guest_region_attach_ack_sent = false
	_has_pending_pose = false
	_pending_pose = Transform3D.IDENTITY
	_pending_item_id = &""


func _end_guest_session(reason: StringName) -> void:
	if not _is_guest_session and _final_session_end_emitted:
		return
	_reconnect_timer = -1.0
	_pending_transfer_timer = -1.0
	_stopping = true
	_clear_remote_presence()
	if _network_peer != null:
		_network_peer.close()
		_network_peer = null
	if is_inside_tree():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_is_guest_session = false
	_initial_join_completed = false
	_bridge = null
	_guest_cache = LanClientState.new()
	_reset_transfer_state()
	_guest_region_attached = false
	_guest_region_snapshot_ready = false
	_guest_region_attach_ack_sent = false
	_set_connection_state(&"failed", reason)
	if not _final_session_end_emitted:
		_final_session_end_emitted = true
		guest_session_ended.emit(reason)
		closed.emit(reason)
	_roster_changed_after_guest_end()
	_stopping = false


func _roster_changed_after_guest_end() -> void:
	roster_changed.emit()


func _set_connection_state(state: StringName, reason: StringName) -> void:
	if connection_state == state:
		connection_state_changed.emit(state, reason)
		return
	connection_state = state
	connection_state_changed.emit(state, reason)
