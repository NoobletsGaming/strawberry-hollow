extends "res://tests/sandboxed_test.gd"
## Exercise clock synchronization and save isolation over loopback.

const ClockScript := preload("res://features/world_time/world_clock.gd")
const TEST_DIR := "user://test_world_clock_lan"
const TEST_PORT := 24785
const LanTestAccess := preload("res://tests/lan_test_access.gd")
var _passed := 0
var _failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not LanTestAccess.enable(self):
		printerr("Cannot enable LAN test access")
		quit(1)
		return
	_reset_dir()
	await _test_lan_guest_follows_host_and_restores()
	_reset_dir()
	print("=== WORLD CLOCK LAN: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)

func _new_clock(file: String) -> Node:
	var clock: Node = ClockScript.new()
	clock.save_path = TEST_DIR.path_join(file)
	clock.lan_runtime_path = NodePath()
	return clock

## A host and a guest in one process, each with its own multiplayer scope.
func _test_lan_guest_follows_host_and_restores() -> void:
	var host_scope := Node.new()
	host_scope.name = "HostClockRoot"
	root.add_child(host_scope)
	set_multiplayer(SceneMultiplayer.new(), host_scope.get_path())
	var guest_scope := Node.new()
	guest_scope.name = "GuestClockRoot"
	root.add_child(guest_scope)
	set_multiplayer(SceneMultiplayer.new(), guest_scope.get_path())

	var host_clock := _new_clock("lan_host.json")
	host_clock.name = "WorldClock"
	host_scope.add_child(host_clock)
	var guest_clock := _new_clock("lan_guest.json")
	guest_clock.name = "WorldClock"
	guest_scope.add_child(guest_clock)
	host_clock.advance_minutes(ClockScript.MINUTES_PER_DAY * 9 + 200.0)
	guest_clock.advance_minutes(40.0)
	guest_clock.save()
	var guest_file_before := FileAccess.get_file_as_string(guest_clock.save_path)
	var guest_minutes_before: float = guest_clock.world_minutes

	var server := ENetMultiplayerPeer.new()
	_check(server.create_server(TEST_PORT, 4) == OK, "Test host opens a port")
	get_multiplayer(host_scope.get_path()).multiplayer_peer = server
	var client := ENetMultiplayerPeer.new()
	_check(client.create_client("127.0.0.1", TEST_PORT) == OK, "Test guest connects")
	get_multiplayer(guest_scope.get_path()).multiplayer_peer = client
	var connected := false
	for _frame in 300:
		await process_frame
		if not get_multiplayer(host_scope.get_path()).get_peers().is_empty() \
				and client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			connected = true
			break
	_check(connected, "Host and guest connect over loopback")

	var followed := false
	for _frame in 300:
		host_clock.broadcast_to_guests()
		await process_frame
		if guest_clock.day == host_clock.day:
			followed = true
			break
	_check(followed and guest_clock._following_host, "The guest shows the host's day (%d)" % host_clock.day)
	_check(not guest_clock.save() and FileAccess.get_file_as_string(guest_clock.save_path) == guest_file_before,
		"The guest's save file is unchanged during the visit")

	client.close()
	get_multiplayer(guest_scope.get_path()).multiplayer_peer = null
	for _frame in 5:
		await process_frame
	_check(not guest_clock._following_host and is_equal_approx(guest_clock.world_minutes, guest_minutes_before),
		"After the visit the guest's world is back to its own count")
	_check(FileAccess.get_file_as_string(guest_clock.save_path) == guest_file_before,
		"The guest's save file is byte-for-byte what it was before the visit")
	get_multiplayer(host_scope.get_path()).multiplayer_peer = null
	server.close()
	host_scope.free()
	guest_scope.free()


func _reset_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir != null and dir.dir_exists("test_world_clock_lan"):
		for file in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(file))
		DirAccess.remove_absolute(TEST_DIR)
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
