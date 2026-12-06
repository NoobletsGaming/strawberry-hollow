extends SceneTree

const RuntimeScript := preload("res://features/network/session_lan/lan_runtime.gd")
const PresenceBridge := preload("res://features/network/session_lan/valley_lan_presence.gd")
const TEST_PORT := 24779
const IDENTITY_A := "user://test-valley-lan-identity-a.bin"
const IDENTITY_B := "user://test-valley-lan-identity-b.bin"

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
	var occupied := ENetMultiplayerPeer.new()
	_check(occupied.create_server(TEST_PORT, RuntimeScript.MAX_PEERS, RuntimeScript.CHANNEL_COUNT) == OK,
		"The test can reserve the port before the Valley listener starts")
	_check(host.host(bridge, TEST_PORT) != OK and not host.is_host(),
		"A port conflict leaves the automatic Valley host in its retry state")
	occupied.close()
	_check(await _wait_for(func() -> bool: return host.is_host(), 240),
		"The Private Valley listener recovers when the port is available")
	_check(guest.join("127.0.0.1", TEST_PORT) == OK, "Join by IP starts while the Valley is Private")
	_check(await _wait_for(func() -> bool: return _guest_state == &"failed", 120)
		and guest.connection_state == &"failed" and guest.guest_snapshot().is_empty(),
		"Private mode refuses admission without sending a presence snapshot")
	_check(host.set_host_mode(&"public"), "The host can open the Valley to one friend")
	_check(guest.join("127.0.0.1", TEST_PORT) == OK
		and await _wait_for(func() -> bool: return guest.connection_state == &"connected", 240),
		"An IP retry authenticates and receives the safe-spawn snapshot")
	var actor_id: StringName = guest.guest_actor_id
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
		"An admitted guest is disconnected cleanly when the host closes the Valley")
	_check(host.set_host_mode(&"public") and guest.join("127.0.0.1", TEST_PORT) == OK
		and await _wait_for(func() -> bool: return guest.connection_state == &"connected", 240)
		and guest.guest_actor_id == actor_id,
		"The same guest can manually reconnect with the same persistent identity")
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
	print("Valley LAN transport fixture: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _wait_for(predicate: Callable, frames: int) -> bool:
	for _frame in frames:
		if predicate.call():
			return true
		await process_frame
	return predicate.call()


func _remove_identity(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
