extends "res://tests/sandboxed_test.gd"

const LanTestAccess := preload("res://tests/lan_test_access.gd")

const RuntimeScript := preload("res://features/network/session_lan/lan_runtime.gd")
const PresenceBridge := preload("res://features/network/session_lan/lan_presence_bridge.gd")
const TEST_PORT := 24779
const IDENTITY_A := "user://test-lan-identity-a.bin"
const IDENTITY_B := "user://test-lan-identity-b.bin"

var _passed := 0
var _failed := 0
var _host_pose_peer := 0
var _guest_pose_peer := 0
var _guest_state: StringName = &""
var _second_guest_state: StringName = &""


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)


func _run() -> void:
	if not LanTestAccess.enable(self):
		printerr("Cannot enable LAN test access")
		quit(1)
		return
	_remove_identity(IDENTITY_A)
	_remove_identity(IDENTITY_B)
	var host_scope := Node.new()
	host_scope.name = "HostRpcRoot"
	root.add_child(host_scope)
	var host_api := SceneMultiplayer.new()
	set_multiplayer(host_api, host_scope.get_path())
	var guest_scope := Node.new()
	guest_scope.name = "GuestRpcRoot"
	root.add_child(guest_scope)
	var guest_api := SceneMultiplayer.new()
	set_multiplayer(guest_api, guest_scope.get_path())
	var second_scope := Node.new()
	second_scope.name = "SecondRpcRoot"
	root.add_child(second_scope)
	var second_api := SceneMultiplayer.new()
	set_multiplayer(second_api, second_scope.get_path())
	var bridge := PresenceBridge.new(Transform3D(Basis.IDENTITY, Vector3(2.0, 3.0, 4.0)))
	var host: Node = RuntimeScript.new()
	host_scope.add_child(host, true)
	var guest: Node = RuntimeScript.new()
	guest.identity_path_override = IDENTITY_A
	guest_scope.add_child(guest, true)
	var second_guest: Node = RuntimeScript.new()
	second_guest.identity_path_override = IDENTITY_B
	second_scope.add_child(second_guest, true)
	host.remote_pose.connect(func(peer_id: int, _pose: Transform3D, _item_id: StringName) -> void: _host_pose_peer = peer_id)
	guest.remote_pose.connect(func(peer_id: int, _pose: Transform3D, _item_id: StringName) -> void: _guest_pose_peer = peer_id)
	guest.connection_state_changed.connect(func(state: StringName, _reason: StringName) -> void: _guest_state = state)
	second_guest.connection_state_changed.connect(func(state: StringName, _reason: StringName) -> void: _second_guest_state = state)
	var hosting_states: Array[StringName] = []
	host.hosting_state_changed.connect(
		func(state: StringName, _reason: StringName) -> void: hosting_states.append(state))
	_check(host.attach_region(&"rooftop_gym", bridge, TEST_PORT) == OK and not host.is_host()
		and host.hosting_state == RuntimeScript.HOSTING_SOLO and _port_is_free(),
		"Attaching a level starts solo without binding the LAN port")
	for _frame in 5:
		await process_frame
	_check(not host.is_host() and _port_is_free(), "A solo level never binds the port in the background")
	var occupied := ENetMultiplayerPeer.new()
	_check(occupied.create_server(TEST_PORT, RuntimeScript.MAX_PEERS, RuntimeScript.CHANNEL_COUNT) == OK,
		"The test can reserve the port before opening to LAN")
	_check(host.open_to_lan() == OK and host.hosting_state == RuntimeScript.HOSTING_STARTING,
		"Open to LAN reports starting before the listener binds")
	_check(await _wait_for(func() -> bool: return host.hosting_state == RuntimeScript.HOSTING_FAILED, 30)
		and host.hosting_reason == &"port_unavailable" and not host.is_host()
		and host.roster_snapshot().is_empty() and host.current_region_id == &"rooftop_gym",
		"A port conflict fails with a typed reason and leaves solo play attached")
	for _frame in 90:
		await process_frame
	_check(not host.is_host() and host.hosting_state == RuntimeScript.HOSTING_FAILED,
		"A failed open does not retry in the background")
	occupied.close()
	_check(host.open_to_lan() == OK
		and await _wait_for(func() -> bool: return host.hosting_state == RuntimeScript.HOSTING_OPEN, 30)
		and host.is_host() and host.host_mode == RuntimeScript.HOST_MODE_PUBLIC,
		"Retrying Open to LAN binds the listener once the port is free")
	_check(hosting_states == [RuntimeScript.HOSTING_STARTING, RuntimeScript.HOSTING_FAILED,
			RuntimeScript.HOSTING_STARTING, RuntimeScript.HOSTING_OPEN],
		"Hosting state changes are reported in order")
	_check(host.open_to_lan() == ERR_ALREADY_IN_USE, "Opening twice is refused")
	host.set_host_mode(&"private")
	_check(guest.join("127.0.0.1", TEST_PORT) == OK, "Join by IP starts while the host is Private")
	_check(await _wait_for(func() -> bool: return _guest_state == &"failed", 120)
		and guest.connection_state == &"failed" and guest.guest_snapshot().is_empty(),
		"Private mode refuses admission without sending a presence snapshot")
	_check(host.set_host_mode(&"public"), "The host can open the session to one friend")
	_check(guest.join("127.0.0.1", TEST_PORT) == OK
		and await _wait_for(func() -> bool: return guest.connection_state == &"connected", 240),
		"An IP retry authenticates and receives the safe-spawn snapshot")
	var actor_id: StringName = guest.guest_actor_id
	# A hosted level is region-bound, so the guest attaches the same region as
	# its region session would before presence flows.
	_check(guest.attach_region(guest.current_region_id, null, TEST_PORT) == OK
		and guest.current_region_id == &"rooftop_gym",
		"The guest attaches the host's region")
	for _frame in 10:
		await process_frame
	var snapshot: Dictionary = guest.call("guest_snapshot")
	_check(actor_id.begins_with("guest:") and FileAccess.get_file_as_bytes(IDENTITY_A).size() == 32
		and snapshot.get("player", {}).get("actor_id") == actor_id
		and snapshot.get("player", {}).get("appearance") == "chibi"
		and snapshot.get("player", {}).get("spawn_transform", Transform3D.IDENTITY).origin == Vector3(2.0, 3.0, 4.0),
		"The guest keeps stable identity, Chibi appearance, and host safe spawn")
	_check(second_guest.join("127.0.0.1", TEST_PORT) == OK
		and await _wait_for(func() -> bool: return _second_guest_state == &"failed", 120)
		and second_guest.connection_state == &"failed",
		"A second friend is refused while the one guest slot is occupied")
	guest.send_pose(Transform3D(Basis(Vector3.UP, 0.4), Vector3(5.0, 3.0, 4.0)))
	_check(await _wait_for(func() -> bool: return _host_pose_peer > 1, 120),
		"The host receives guest presence through the unreliable pose channel")
	host.send_pose(Transform3D(Basis(Vector3.UP, -0.3), Vector3(8.0, 3.0, 4.0)))
	_check(await _wait_for(func() -> bool: return _guest_pose_peer == 1, 120),
		"The guest receives the host Chibi's pose")
	_check(host.set_host_mode(&"private") and host.is_host(),
		"Closing access preserves solo play and the host listener")
	_check(await _wait_for(func() -> bool: return guest.connection_state == &"failed", 120)
		and guest.guest_actor_id == actor_id and guest.get("_reconnect_timer") < 0.0,
		"An admitted guest is disconnected cleanly when the host closes access")
	_check(host.set_host_mode(&"public") and guest.join("127.0.0.1", TEST_PORT) == OK
		and await _wait_for(func() -> bool: return guest.connection_state == &"connected", 240)
		and guest.guest_actor_id == actor_id,
		"The same guest can manually reconnect with the same persistent identity")
	var guest_end_reason: Array[StringName] = []
	guest.connection_state_changed.connect(func(state: StringName, reason: StringName) -> void:
		if state == &"failed":
			guest_end_reason.append(reason))
	_check(host.close_lan() and not host.is_host() and host.hosting_state == RuntimeScript.HOSTING_SOLO
		and host.current_region_id == &"rooftop_gym" and host.roster_snapshot().is_empty(),
		"Close LAN with a guest returns the host to solo play in the same region")
	_check(await _wait_for(func() -> bool: return guest.connection_state == &"failed", 240)
		and guest_end_reason.has(&"host_exited") and guest.get("_reconnect_timer") < 0.0,
		"The guest is told the host left and does not try to reconnect")
	_check(await _wait_for(func() -> bool: return _port_is_free(), 240),
		"Closing LAN releases the port with no stale listener")
	_check(host.open_to_lan() == OK
		and await _wait_for(func() -> bool: return host.hosting_state == RuntimeScript.HOSTING_OPEN, 240)
		and guest.join("127.0.0.1", TEST_PORT) == OK
		and await _wait_for(func() -> bool: return guest.connection_state == &"connected", 240)
		and guest.guest_actor_id == actor_id,
		"Reopening to LAN lets the same guest rejoin with the same identity")
	host.detach_region(&"rooftop_gym")
	_check(not host.is_host() and host.hosting_state == RuntimeScript.HOSTING_SOLO
		and host.current_region_id.is_empty(),
		"Leaving the level while hosting ends hosting, as on return to title")
	guest.stop()
	second_guest.stop()
	host.stop()
	host_scope.queue_free()
	guest_scope.queue_free()
	second_scope.queue_free()
	_remove_identity(IDENTITY_A)
	_remove_identity(IDENTITY_B)
	for _frame in 2:
		await process_frame
	print("LAN transport fixture: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_for(predicate: Callable, frames: int) -> bool:
	for _frame in frames:
		if predicate.call():
			return true
		await process_frame
	return predicate.call()


func _port_is_free() -> bool:
	var probe := ENetMultiplayerPeer.new()
	var error := probe.create_server(TEST_PORT, 1, RuntimeScript.CHANNEL_COUNT)
	probe.close()
	return error == OK


func _remove_identity(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
