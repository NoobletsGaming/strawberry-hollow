extends "res://tests/sandboxed_test.gd"

const LanTestAccess := preload("res://tests/lan_test_access.gd")
## Two real ENet processes exercise host authority and private restoration.

const ATLAS := preload("res://ui/menu/atlas/atlas_catalog.gd")
const TEST_CATALOG := "res://tests/fixtures/adventure_lan_atlas.json"
const INTRO := "res://levels/intro_home/intro_home.tscn"
const GYM := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const BERRY := preload("res://features/items/inventory/strawberry.tres")
const PICKUP := preload("res://features/items/strawberry/strawberry_pickup.tscn")

var _dir := ""
var _guest := false
var _lan: LanRuntime
var _identity: Node
var _failures := 0
var _offers: Array[StringName] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not LanTestAccess.enable(self):
		printerr("Cannot enable LAN test access")
		quit(1)
		return
	_dir = OS.get_environment("CHIBI_LAN_TEST_DIR")
	_guest = OS.get_cmdline_user_args().has("--lan-guest")
	_lan = root.get_node("ColonyLan") as LanRuntime
	_identity = root.get_node("AdventureIdentity")
	if _dir.is_empty():
		quit(1)
		return
	# Production Intro is solo. This pair exercises the standalone home as a
	# transferable region using a catalog available only to editor tests.
	OS.unset_environment(ATLAS.TEST_CATALOG_PATH_ENV)
	var production := ATLAS.new()
	production.read_catalog(ATLAS.DEFAULT_PATH)
	var intro: Dictionary = production.destinations.get(&"intro", {})
	_check(not intro.is_empty() and not ATLAS.supports_lan(intro),
		"Production Intro stays unavailable for LAN")
	OS.set_environment(ATLAS.TEST_CATALOG_PATH_ENV, TEST_CATALOG)
	var port := int(OS.get_environment("CHIBI_LAN_TEST_PORT")) if _guest else randi_range(30000, 44000)
	ProjectSettings.set_setting("chibi/lan/port", port)
	_lan.identity_path_override = _dir.path_join("guest-token" if _guest else "host-token")
	var settings := root.get_node("GameSettings")
	settings.set("settings_path_override", _dir.path_join("guest-settings.cfg" if _guest else "host-settings.cfg"))
	var look: Dictionary = settings.call("save_custom_chibi", {
		"name": "Rosie" if _guest else "Clover", "base": "jade",
		"styles": {"face": "jade", "hair": "shaun"}, "colors": {"hair": "#33809b"},
	}, true)
	_check(bool(_identity.call("select_character", str(look.get("id", "")))), "Select Chibi")
	await _intro()
	var pickup := _pickup()

	_check(pickup != null and pickup.adventure_record != null, "Open home inventory")
	if pickup == null or pickup.adventure_record == null:
		quit(1)
		return
	pickup.equipment.grant(PlayerEquipment.SCARF)
	if _guest:
		await _run_guest(port)
	else:
		await _run_host()
	print("ADVENTURE_LAN %s failures=%d" % ["guest" if _guest else "host", _failures])
	quit(0 if _failures == 0 else 1)


func _run_host() -> void:
	_add_fixture()
	_write_port(int(ProjectSettings.get_setting("chibi/lan/port")))
	_check(await _open_host(), "Open host")
	_mark("host-open")
	if not await _wait_mark("guest-ready"):
		return
	var session := current_scene.get("lan_session") as LanRegionSession
	var bridge: RefCounted = session.get("_bridge")
	var avatar := current_scene.find_child("LanAvatar*", true, false) as LanAvatar
	var animator := avatar.get("_animation_player") as AnimationPlayer if avatar != null else null
	_check(avatar != null and animator != null and animator.has_animation("Anim_Chibi_Idle")
		and animator.has_animation("Anim_Chibi_Run"), "Remote avatar supports idle and run animations")
	var item := current_scene.get_node("StrawberryPickup") as Node3D
	var target := item.global_position
	_check(await _until(func() -> bool:
		var poses: Array = bridge.call("get_guest_poses")
		return not poses.is_empty() and (poses[0] as Vector3).distance_to(target) < 1.2),
		"Host receives the guest's validated nearby pose")
	_place_at_berry()
	await physics_frame
	_mark("race")
	await physics_frame
	var local_count := _pickup().try_pickup_nearest()
	_check(local_count in [0, 1], "Host races for the last strawberry")
	if not await _wait_mark("guest-raced"):
		return
	var record := _pickup().adventure_record
	var guest_ids: Array = (bridge.get("_chibis_by_actor") as Dictionary).values()
	_check(guest_ids.size() == 1, "Host recognizes one private Chibi")
	if guest_ids.is_empty():
		return
	var guest_id := str(guest_ids[0])
	var host_id := str(_identity.call("chibi_id"))
	var guest_entry := record.private_snapshot(guest_id)
	var guest_count := int((guest_entry.inventory.quantities as Dictionary).get("strawberry", 0))
	_check(local_count + guest_count == 1 and record.pickup_remaining("intro", "intro_home_strawberry", BERRY, 1) == 0,
		"Exactly one player receives the last berry")
	_check(not (guest_entry.equipment.owned as Array).has(String(PlayerEquipment.SCARF))
		and _pickup().equipment.is_equipped(PlayerEquipment.SCARF), "Host equipment stays private")
	_check(record.set_loot_mode(&"instanced"), "Switch host loot mode to Instanced")
	_lan.broadcast_region_snapshot()
	if not await _wait_mark("guest-saw-instanced"):
		return
	_check(record.set_loot_mode(&"shared"), "Switch host loot mode to Shared")
	_lan.broadcast_region_snapshot()
	if not await _wait_mark("guest-saw-shared"):
		return
	# A trusted fixture grant ensures the guest has a loadout action to persist
	# regardless of which player won the race.
	_check(record.claim_for_player(guest_id, "fixture", "gift", BERRY, 1, 1, 1) == 1,
		"Grant a private fixture item to the guest")
	_lan.broadcast_region_snapshot()
	_mark("guest-gift")
	if not await _wait_mark("guest-loadout"):
		return
	_check(await _until(func() -> bool:
		return int(record.private_snapshot(guest_id).hotbar.selected_slot) == 2),
		"Host receives the guest's loadout before proceeding")
	guest_entry = record.private_snapshot(guest_id)
	_check(int(guest_entry.hotbar.selected_slot) == 2, "Guest selection persists on host")
	_check(not record.private_snapshot(host_id).is_empty(), "Host retains its own record")
	_mark("host-loadout")
	if not await _wait_mark("guest-left"):
		return
	var before := record.pickup_remaining("intro", "disconnect_fixture", BERRY, 1)
	var guest_before := int((record.private_snapshot(guest_id).inventory.quantities as Dictionary).get("strawberry", 0))
	_check(before in [0, 1] and guest_before + before == int(guest_entry.inventory.quantities.get("strawberry", 0)) + 1,
		"Disconnect leaves either the complete claim or the untouched source")
	_lan.stop()
	await _intro()
	_add_fixture()
	_check(_pickup().adventure_record != null, "Reopen the host's saved adventure")
	_check(await _open_host(), "Restart host session")
	_mark("host-restarted")
	if not await _wait_mark("guest-near-retry"):
		return
	var restarted_bridge: RefCounted = (current_scene.get("lan_session") as LanRegionSession).get("_bridge")
	_check(await _until(func() -> bool:
		var poses: Array = restarted_bridge.call("get_guest_poses")
		return not poses.is_empty() and (poses[0] as Vector3).distance_to(Vector3(0.7, 0.24, -1.35)) < 1.2),
		"Host receives the retry pose")
	_mark("host-near-retry")
	if not await _wait_mark("guest-rejoined"):
		return
	_check(_pickup().adventure_record.pickup_remaining("intro", "intro_home_strawberry", BERRY, 1) == 0,
		"Source remains empty after host restart")
	var after_record := _pickup().adventure_record
	var after_guest := int((after_record.private_snapshot(guest_id).inventory.quantities as Dictionary).get("strawberry", 0))
	_check(after_record.pickup_remaining("intro", "disconnect_fixture", BERRY, 1) == 0
		and after_guest == guest_before + before,
		"Rejoin and retry grant the disconnected claim exactly once")
	_check(_lan.request_region_transfer(&"rooftop_gym"), "Host offers the practice Gym")
	if not await _has_region(GYM, &"rooftop_gym") or not await _wait_mark("guest-in-gym"):
		return
	_check(_lan.request_region_transfer(&"intro"), "Host offers the return to Intro Home")
	if not await _has_region(INTRO, &"intro") or not await _wait_mark("guest-back-in-intro"):
		return
	_check(int((_pickup().adventure_record.private_snapshot(guest_id).inventory.quantities as Dictionary).get("strawberry", 0)) == after_guest
		and _pickup().equipment.is_equipped(PlayerEquipment.SCARF), "Practice leaves adventure belongings unchanged")


func _run_guest(port: int) -> void:
	_lan.region_transfer_offered.connect(func(destination: StringName) -> void: _offers.append(destination))
	# Joining normally starts from the Atlas, which owns no region session.
	await _blank()
	if not await _wait_mark("host-open"):
		return
	port = int(FileAccess.get_file_as_string(_dir.path_join("port")))
	ProjectSettings.set_setting("chibi/lan/port", port)
	_check(_lan.join("127.0.0.1", port) == OK, "Connect to host")
	if not await _until(func() -> bool: return _lan.connection_state == &"connected"):
		_check(false, "Guest connected")
		return
	await _intro()
	var pickup := _pickup()
	_check(pickup != null and pickup.adventure_record == null and not pickup.equipment.owns(PlayerEquipment.SCARF),
		"Home glider cannot enter the host's adventure")
	_place_at_berry()
	_mark("guest-ready")
	if not await _wait_mark("race"):
		return
	var snapshot: Dictionary = pickup.get("_remote_snapshot")
	var balance: Dictionary = (snapshot.get("pickups", {}) as Dictionary).get("intro_home_strawberry", {})
	var intent := {"operation": "claim", "placement": "intro_home_strawberry", "token": balance.get("token", ""),
		"observed": 1, "requested": 1}
	var request_id := _lan.next_inventory_request_id()
	var results: Array = []
	_lan.inventory_result_received.connect(func(id: int, result: Dictionary) -> void:
		if id == request_id:
			results.append(result.accepted))
	_check(_lan.send_inventory_intent(request_id, intent), "Send a claim intent")
	if not await _until(func() -> bool: return results.size() == 1):
		_check(false, "Receive claim result")
		return
	_check(_lan.send_inventory_intent(request_id, intent), "Retry the same request")
	_check(await _until(func() -> bool: return results.size() == 2) and results[0] == results[1],
		"Retry returns the same result without another grant")
	_mark("guest-raced")
	if not await _until(func() -> bool: return str((pickup.get("_remote_snapshot") as Dictionary).get("loot_mode")) == "instanced"):
		_check(false, "Observe Instanced")
		return
	_mark("guest-saw-instanced")
	if not await _until(func() -> bool: return str((pickup.get("_remote_snapshot") as Dictionary).get("loot_mode")) == "shared"):
		_check(false, "Observe Shared")
		return
	_mark("guest-saw-shared")
	if not await _wait_mark("guest-gift"):
		return
	if not await _until(func() -> bool: return pickup.inventory.get_quantity(BERRY.id) > 0):
		_check(false, "Receive private fixture grant")
		return
	pickup.hotbar.assign(2, BERRY.id)
	pickup.hotbar.select(2)
	_mark("guest-loadout")
	if not await _wait_mark("host-loadout"):
		return
	var balance2: Dictionary = ((pickup.get("_remote_snapshot") as Dictionary).pickups as Dictionary).disconnect_fixture
	var interrupted := {"operation": "claim", "placement": "disconnect_fixture",
		"token": balance2.token, "observed": 1, "requested": 1}
	_check(_lan.send_inventory_intent(_lan.next_inventory_request_id(), interrupted),
		"Send a second claim before disconnect")
	_lan.stop()
	(_identity as Node).call("clear_guest_adventure")
	await _intro()
	_check(_pickup().equipment.is_equipped(PlayerEquipment.SCARF), "Home glider remains equipped")
	_mark("guest-left")
	await _blank()
	if not await _wait_mark("host-restarted"):
		return
	_check(_lan.join("127.0.0.1", port) == OK, "Reconnect to restarted host")
	if not await _until(func() -> bool: return _lan.connection_state == &"connected"):
		_check(false, "Reconnect succeeds")
		return
	await _intro()
	pickup = _pickup()
	_check(pickup != null and pickup.hotbar.selected_slot == 2
		and not pickup.equipment.owns(PlayerEquipment.SCARF),
		"Rejoin restores only host-held belongings")
	_add_fixture()
	_place_at_berry()
	_mark("guest-near-retry")
	if not await _wait_mark("host-near-retry"):
		return
	# The host may have committed before the connection closed. Replaying the
	# original token can only succeed if that first request never committed.
	var replies: Array = []
	_lan.inventory_result_received.connect(func(_id: int, result: Dictionary) -> void: replies.append(result.accepted))
	_check(_lan.send_inventory_intent(_lan.next_inventory_request_id(), interrupted), "Retry the interrupted claim")
	_check(await _until(func() -> bool: return not replies.is_empty()), "Receive the retry result")
	_mark("guest-rejoined")
	if not await _follow_region(GYM, &"rooftop_gym"):
		return
	_mark("guest-in-gym")
	if not await _follow_region(INTRO, &"intro"):
		return
	pickup = _pickup()
	_check(pickup != null and pickup.hotbar.selected_slot == 2
		and not pickup.equipment.owns(PlayerEquipment.SCARF), "Returning from practice restores the guest's host-held loadout")
	_mark("guest-back-in-intro")


func _follow_region(scene_path: String, region_id: StringName) -> bool:
	var offered := func() -> bool:
		var dialog := root.get_node_or_null("LanRegionTransferDialogLayer/LanTransferOfferDialog") as Control
		return _offers.has(region_id) and is_instance_valid(dialog) and dialog.is_visible_in_tree()
	if not await _until(offered):
		_check(false, "Receive the transfer offer for %s" % region_id)
		return false
	root.get_node("LanRegionTransferDialogLayer/LanTransferOfferDialog").call("respond", true)
	if not await _has_region(scene_path, region_id):
		return false
	# The scene is usable before the transfer's cloud reveal finishes. Wait
	# for the overlay to release its dialog before requesting another offer.
	var revealed := await _until(func() -> bool: return not root.has_node("LanRegionTransferOverlay"))
	_check(revealed, "Finish the %s transfer reveal" % region_id)
	return revealed


func _has_region(scene_path: String, region_id: StringName) -> bool:
	var ready := func() -> bool:
		if not is_instance_valid(current_scene) or current_scene.scene_file_path != scene_path \
				or _lan.current_region_id != region_id or current_scene.get("lan_session") == null:
			return false
		return region_id != &"intro" or _pickup() != null
	var ok := await _until(ready, 30000)
	_check(ok, "Load the playable %s region" % region_id)
	return ok


func _intro() -> void:
	change_scene_to_file(INTRO)
	await scene_changed
	await process_frame
	while is_instance_valid(current_scene) and current_scene.get("pickup") == null:
		await process_frame


func _blank() -> void:
	var node := Node.new()
	var scene := PackedScene.new()
	scene.pack(node)
	node.free()
	change_scene_to_packed(scene)
	await scene_changed
	await process_frame


func _pickup() -> ChibiPickupAdapter:
	return current_scene.get("pickup") as ChibiPickupAdapter if is_instance_valid(current_scene) else null


func _place_at_berry() -> void:
	var item := current_scene.get_node("StrawberryPickup") as Node3D
	var player := current_scene.get("player") as ChibiPlayer
	player.travel_to(Transform3D(Basis.IDENTITY, item.global_position + Vector3(0, 0.1, 0.5)))


func _add_fixture() -> void:
	var item := PICKUP.instantiate() as Node3D
	item.set("placement_id", "disconnect_fixture")
	item.position = Vector3(0.7, 0.24, -1.35)
	current_scene.add_child(item)
	var pickup := _pickup()
	if pickup.adventure_record != null:
		item.call("bind_inventory_record", pickup.adventure_record, "intro")
	else:
		var snapshot: Dictionary = pickup.get("_remote_snapshot")
		var balances: Dictionary = snapshot.get("pickups", {})
		var balance: Dictionary = balances.get("disconnect_fixture", {})
		item.call("set_remote_balance", int(balance.get("remaining", 0)))


func _open_host() -> bool:
	if _lan.open_to_lan() != OK:
		return false
	return await _until(func() -> bool: return _lan.hosting_state == LanRuntime.HOSTING_OPEN)


func _mark(name: String) -> void:
	var file := FileAccess.open(_dir.path_join(name), FileAccess.WRITE)
	file.store_string("ready")
	file.close()


func _write_port(port: int) -> void:
	var file := FileAccess.open(_dir.path_join("port"), FileAccess.WRITE)
	file.store_string(str(port))
	file.close()


func _wait_mark(name: String) -> bool:
	var ok := await _until(func() -> bool: return FileAccess.file_exists(_dir.path_join(name)), 30000)
	_check(ok, "Wait for " + name)
	return ok


func _until(predicate: Callable, timeout: int = 15000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout
	while Time.get_ticks_msec() < deadline:
		if bool(predicate.call()):
			return true
		await process_frame
	return false


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
