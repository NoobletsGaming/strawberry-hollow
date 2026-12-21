extends "res://tests/sandboxed_test.gd"

const LanTestAccess := preload("res://tests/lan_test_access.gd")

## Run twice with a shared CHIBI_LAN_TEST_DIR, adding --lan-guest on one process.
## Use --mobile-menu on both processes for landscape touch.
const TITLE := "res://ui/menu/main_menu.tscn"
const ROOFTOP := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const LAN_FIXTURE := "res://tests/fixtures/lan_test_region.tscn"
const TEST_CATALOG := "res://tests/fixtures/lan_atlas.json"
const CATALOG_ENV := "CHIBI_ATLAS_CATALOG_PATH"
const ROOFTOP_SPAWN := Vector3(0.0, 0.1, 6.0)
const HOST_NAME := "Juniper"
const GUEST_NAME := "Clover"
const SettingsStore := preload("res://settings/game_settings.gd")

var _folder := ""
var _lan: LanRuntime
var _guest := false
var _mobile := false
var _checks := 0
var _failures := 0
var _last_reason: StringName
var _connection_history: Array[String] = []
var _last_pose := Vector3.INF
var _rollback_region: StringName = &""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not LanTestAccess.enable(self):
		printerr("Cannot enable LAN test access")
		quit(1)
		return
	_folder = OS.get_environment("CHIBI_LAN_TEST_DIR")
	_lan = root.get_node_or_null("ColonyLan") as LanRuntime
	if _folder.is_empty() or _lan == null:
		printerr("Set CHIBI_LAN_TEST_DIR and keep the ColonyLan autoload active.")
		quit(1)
		return
	var arguments := OS.get_cmdline_user_args()
	_guest = arguments.has("--lan-guest")
	_mobile = arguments.has("--mobile-menu")
	if _guest:
		OS.set_environment(CATALOG_ENV, TEST_CATALOG)
	root.size = Vector2i(844, 390) if _mobile else Vector2i(1280, 720)
	var role := "guest" if _guest else "host"
	var port_override := OS.get_environment("CHIBI_LAN_TEST_PORT")
	ProjectSettings.set_setting("chibi/lan/port", int(port_override) if port_override.is_valid_int() else 24791)
	_lan.identity_path_override = _folder.path_join(role + "-identity.bin")
	_lan.connection_state_changed.connect(func(state: StringName, reason: StringName) -> void:
		_last_reason = reason
		_connection_history.append("%s/%s" % [state, reason])
	)
	_lan.remote_pose.connect(func(_peer: int, pose: Transform3D, _item: StringName) -> void: _last_pose = pose.origin)
	_lan.region_transfer_rollback.connect(func(region_id: StringName) -> void: _rollback_region = region_id)
	_lan.region_transfer_started.connect(func(region: StringName) -> void: print("LAN transfer committed to ", region))
	_lan.guest_session_ended.connect(func(reason: StringName) -> void: print("Guest session ended with ", reason))
	var settings := root.get_node("GameSettings") as SettingsStore
	settings.settings_path_override = _folder.path_join(role + "-settings.cfg")
	var wardrobe := settings.save_custom_chibi({
		"name": GUEST_NAME if _guest else HOST_NAME,
		"base": "jade" if _guest else "chibi",
		"styles": {"face": "jade" if _guest else "chibi", "hair": "shaun"},
		"colors": {"hair": "#33809b" if _guest else "#884862"},
	}, true)
	if _check(not wardrobe.is_empty(), "The test player has a saved customized character"):
		if _guest:
			await _run_guest()
		else:
			await _run_host()
	print("LEVEL_LAN %s: %d checks, %d failures" % [role, _checks, _failures])
	quit(0 if _failures == 0 else 1)


func _run_host() -> void:
	var atlas := await _open_atlas()
	if not _check(atlas != null and StringName(str(atlas.get("selected_destination_id"))) == &"rooftop_gym",
			"A fresh Atlas opens with Rooftop Gym selected"):
		return
	if not _check(atlas != null and _press(atlas, "LaunchButton") and await _has_scene(ROOFTOP),
			"Title and Atlas Play load Rooftop Gym"):
		return
	if not await _check_launched_solo("Rooftop Gym"):
		return
	if not await _open_session():
		return
	_check(await _until(func() -> bool: return _session_shows("Rooftop Gym", "Playing solo")),
		"The solo Session page shows Rooftop Gym, daytime, and Playing solo")
	var open_offered := current_scene.find_child("LanAccessButton", true, false) as Button
	_check(open_offered != null and open_offered.is_visible_in_tree() and open_offered.text == "Open to LAN",
		"The solo Strawberry tab offers Open to LAN")
	await _capture("host-solo-session")
	_check(not _visible_button(current_scene, "ChangeRegionButton"),
		"Change Region is hidden while playing solo")
	_mark("host-solo")
	if not await _wait_mark("guest-refused", 60000):
		return
	_check(not _lan.is_host() and _lan.hosting_state == LanRuntime.HOSTING_SOLO,
		"A refused join leaves the solo host without a listener")
	if not await _open_to_lan():
		return
	_check(await _until(func() -> bool: return _session_shows("Rooftop Gym", HOST_NAME)),
		"Once open to LAN, the Session page lists the local host")
	await _capture("host-open-to-lan")
	_check(not _visible_button(current_scene, "ChangeRegionButton"),
		"Production has no second LAN region while Intro is solo")
	OS.set_environment(CATALOG_ENV, TEST_CATALOG)
	var lan_session := current_scene.find_child("LanSession", true, false)
	if lan_session != null:
		lan_session.call("_refresh_details")
	_check(_visible_button(current_scene, "ChangeRegionButton"),
		"The test-only second region exposes Change Region for transfer coverage")
	_check(not _lan.request_region_transfer(&"first_steps"),
		"A stale request for retired First Steps cannot start a LAN transfer")
	_mark("host-public")
	if not await _wait_mark("guest-joined"):
		return
	if not await _open_session():
		return
	_check(await _until(func() -> bool:
		return _session_shows("Rooftop Gym", HOST_NAME) and _session_shows("Rooftop Gym", GUEST_NAME)),
		"The Session page shows both saved players in Rooftop Gym")
	_check(_has_profile(GUEST_NAME, "jade"), "The host sees the guest's saved name and cosmetics")
	await _capture("host-rooftop-session")
	var rooftop_map := await _open_map()
	if not await _verify_companion_map(rooftop_map, GUEST_NAME, &"flow", "host-rooftop-map"):
		return
	var spawn_anchor := _marker_anchor(_companion_marker(rooftop_map))
	_mark("host-rooftop-map-ready")
	if not await _wait_mark("guest-moved"):
		return
	var companion_moved := func() -> bool:
		var marker := _companion_marker(rooftop_map)
		return marker != null and _marker_anchor(marker).distance_to(spawn_anchor) > 0.004 \
			and _anchor_matches_avatar(rooftop_map, marker)
	_check(await _until(companion_moved), "The Rooftop map tracks the guest's live marker")
	_check(await _until(func() -> bool: return _peer_moved(current_scene)),
		"The host sees the guest avatar move away from the Rooftop spawn")
	_resume()
	_move_actor(ROOFTOP_SPAWN + Vector3(-2.0, 0.4, 1.0))
	rooftop_map = await _open_map()
	if not _check(await _until(func() -> bool: return _companion_marker(rooftop_map) != null),
			"The open map restores the live guest marker after the host moves"):
		return
	_mark("host-moved")
	if not await _wait_mark("guest-saw-host"):
		return
	var pose_before_reconnect := _last_pose
	_mark("host-observing-reconnect")
	_check(await _until(func() -> bool: return _companion_marker(rooftop_map) == null, 8000),
		"A lost connection removes the companion portrait from the open map")
	if not await _wait_mark("guest-reconnected"):
		return
	var fresh_pose_received := func() -> bool:
		return _last_pose.is_finite() and _last_pose.distance_to(pose_before_reconnect) > 0.45 \
			and _companion_marker(rooftop_map) != null
	_check(await _until(fresh_pose_received, 12000),
		"A fresh guest pose reaches the host and restores its map marker")
	_mark("host-reconnected")
	_resume()

	if not await _host_transfer(&"lan_test_region", LAN_FIXTURE, ROOFTOP_SPAWN):
		return
	_mark("host-fixture")
	if not await _wait_mark("guest-fixture"):
		return
	if not await _host_transfer(&"rooftop_gym", ROOFTOP, ROOFTOP_SPAWN):
		return
	_mark("host-rooftop-returned")
	if not await _wait_mark("guest-rooftop-returned"):
		return
	if not await _host_transfer(&"lan_test_region", LAN_FIXTURE, ROOFTOP_SPAWN):
		return
	_mark("host-fixture-disconnect")
	if not await _wait_mark("guest-declined"):
		return
	await _open_session()
	var guest_is_gone := func() -> bool:
		return _lan.roster_snapshot().size() == 1 and _session_shows("LAN Test Region", HOST_NAME)
	if not _check(await _until(guest_is_gone),
		"Disconnect removes the guest from the host's roster"):
		return
	_resume()
	_mark("host-fixture-rejoin")
	if not await _wait_mark("guest-rejoined"):
		return
	if not await _host_transfer(&"rooftop_gym", ROOFTOP, ROOFTOP_SPAWN, true):
		return
	_mark("host-timeout")
	if not await _wait_mark("guest-timeout"):
		return
	if not await _host_transfer_rollback():
		return
	_mark("host-rollback")
	if not await _wait_mark("guest-rejoined-after-rollback"):
		return
	await _open_session()
	_press_gui(current_scene, "OptionsTabButton")
	await process_frame
	var exit_button := "ReturnToAtlasButton" if current_scene.has_node("Player") else "QuitToMainMenuButton"
	var quit_available := func() -> bool: return _visible_button(current_scene, exit_button)
	_check(await _until(quit_available, 5000) and _press_gui(current_scene, exit_button)
			and await _has_scene(TITLE) and not _lan.is_host(),
		"Returning to the title ends the live host session")
	await _wait_mark("guest-ended")
	var relaunch_atlas := await _open_atlas()
	if not _check(relaunch_atlas != null and _select_destination(relaunch_atlas, &"rooftop_gym")
			and _press(relaunch_atlas, "LaunchButton") and await _has_scene(ROOFTOP),
			"The host relaunches Rooftop Gym after leaving a LAN session"):
		return
	if not await _check_launched_solo("A relaunched Rooftop Gym"):
		return
	if not await _open_to_lan():
		return
	var close_visible := func() -> bool: return _visible_button(current_scene, "CloseLanButton")
	var back_to_solo := func() -> bool:
		return _lan.hosting_state == LanRuntime.HOSTING_SOLO and not _lan.is_host()
	var dialog_ready := _press(current_scene, "LanAccessButton") and await _until(close_visible)
	for _frame in 3:
		await process_frame
	await _capture("host-session-access")
	_check(dialog_ready and _press_gui(current_scene, "CloseLanButton") and await _until(back_to_solo),
		"Close LAN from the Strawberry tab returns the host to solo play")
	_check(_lan.current_region_id == &"rooftop_gym" and await _port_is_free(),
		"Closing LAN keeps the region attached and releases the LAN port")
	var open_button := current_scene.find_child("LanAccessButton", true, false) as Button
	_check(open_button != null and open_button.text == "Open to LAN",
		"The Strawberry tab offers Open to LAN again after closing")


func _run_guest() -> void:
	if not await _wait_mark("host-solo"):
		return
	var atlas := await _open_atlas()
	if not _check(atlas != null and StringName(str(atlas.get("selected_destination_id"))) == &"rooftop_gym",
			"The guest Atlas opens with Rooftop Gym selected"):
		return
	if not _check(_select_destination(atlas, &"first_steps")
			and (_find_button(atlas, "LaunchButton") == null or _find_button(atlas, "LaunchButton").disabled)
			and (_find_button(atlas, "JoinByIPButton") == null
				or not _find_button(atlas, "JoinByIPButton").is_visible_in_tree()),
			"The retired Valley postcard cannot launch or join by IP"):
		return
	if not _check(_select_destination(atlas, &"rooftop_gym"),
			"The guest can return to Rooftop Gym before Join by IP"):
		return
	if not await _submit_join(atlas):
		return
	var refused_on_atlas := func() -> bool:
		return (_last_reason == &"host_unavailable" and current_scene != null
			and current_scene.scene_file_path == TITLE and current_scene.get_node_or_null("AtlasPreview") == atlas)
	var refused := await _until(refused_on_atlas, 50000)
	if not refused:
		printerr("Refusal diagnostics: states=", _connection_history, " scene=",
			current_scene.scene_file_path if current_scene != null else "<none>",
			" connected=", _lan.connection_state, " reason=", _last_reason,
			" port=", ProjectSettings.get_setting("chibi/lan/port"))
	_check(refused, "A solo host has no listener, so Join by IP fails and the guest stays on the Atlas")
	_mark("guest-refused")
	if not await _wait_mark("host-public"):
		return
	if not _check(await _submit_join(atlas) and await _has_scene(ROOFTOP),
			"Join by IP opens the host's Rooftop region"):
		return
	var identity: StringName = _lan.guest_actor_id
	_check(identity.begins_with("guest:") and _at_spawn(ROOFTOP_SPAWN),
		"The guest keeps a stable identity and starts at the Rooftop spawn")
	await _open_session()
	var guest_view_ready := func() -> bool:
		return _session_shows("Rooftop Gym", HOST_NAME) and _session_shows("Rooftop Gym", GUEST_NAME)
	_check(await _until(guest_view_ready),
		"The Session page shows the host, guest, and Rooftop region")
	_check(not _visible_button(current_scene, "ChangeRegionButton"),
		"The guest does not see host-only Change Region controls")
	await _capture("guest-rooftop-session")
	var initial_rooftop_map := await _open_map()
	if not await _verify_companion_map(initial_rooftop_map, HOST_NAME, &"flow", "guest-rooftop-initial-map"):
		return
	_resume()
	_mark("guest-joined")
	if not await _wait_mark("host-rooftop-map-ready"):
		return
	var player := current_scene.get_node("Player") as ChibiPlayer
	_check(player != null and player.camera.current, "The guest owns the active Adaptive camera")
	var world := current_scene.get("world_session") as WorldSession
	_check(world != null and world.role == WorldSession.Role.GUEST,
		"The guest cannot commit authoritative world changes")
	Input.action_press(&"move_right")
	for _tick in 30:
		await physics_frame
	Input.action_release(&"move_right")
	_check(_actor().global_position.distance_to(ROOFTOP_SPAWN) > 0.45,
		"Guest movement advances the Adaptive actor")
	_mark("guest-moved")
	if not await _wait_mark("host-moved"):
		return
	_check(await _until(func() -> bool: return _peer_moved(current_scene)),
		"The guest sees the host move away from the Rooftop spawn")
	var rooftop_map := await _open_map()
	if not await _verify_companion_map(rooftop_map, HOST_NAME, &"", "guest-rooftop-map"):
		return
	_mark("guest-saw-host")
	if not await _wait_mark("host-observing-reconnect"):
		return
	var network := root.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if not _check(network != null, "The connected guest has a live ENet peer"):
		return
	network.disconnect_peer(1)
	_check(await _until(func() -> bool: return _lan.connection_state == &"reconnecting", 8000),
		"A temporary ENet disconnect starts reconnection")
	_check(await _until(func() -> bool:
		return _lan.connection_state == &"connected" and _lan.guest_actor_id == identity),
		"The guest reconnects with the same session identity")
	_resume()
	_move_actor(ROOFTOP_SPAWN + Vector3(4.0, 0.4, 0.0))
	_mark("guest-reconnected")
	if not await _wait_mark("host-reconnected"):
		return

	if not await _handle_offer("LAN Test Region", "FollowButton", "guest-fixture"):
		return
	if not _check(await _has_scene(LAN_FIXTURE, 12000) and _lan.current_region_id == &"lan_test_region"
			and _lan.guest_actor_id == identity,
		"Follow loads the shared test region while preserving guest identity"):
		return
	_mark("guest-fixture")
	if not await _handle_offer("Rooftop Gym", "FollowButton"):
		return
	if not _check(await _has_scene(ROOFTOP, 12000) and _at_spawn(ROOFTOP_SPAWN),
		"Follow returns the guest to the playable Rooftop region"):
		return
	var returned_map := await _open_map()
	if not await _verify_companion_map(returned_map, HOST_NAME, &"flow", "guest-rooftop-return-map"):
		return
	_resume()
	_mark("guest-rooftop-returned")
	if not await _handle_offer("LAN Test Region", "DisconnectButton", "guest-disconnect"):
		return
	if not await _wait_for_own_atlas():
		return
	_mark("guest-declined")
	if not await _wait_mark("host-fixture-rejoin"):
		return
	atlas = await _open_atlas()
	if not _check(atlas != null and await _submit_join(atlas) and await _has_scene(LAN_FIXTURE),
		"The guest can rejoin the host directly by IP at the test region"):
		return
	_mark("guest-rejoined")
	if not await _handle_offer("Rooftop Gym", ""):
		return
	if not await _wait_for_own_atlas():
		return
	_mark("guest-timeout")
	if not await _wait_mark("host-rollback"):
		return
	atlas = await _open_atlas()
	if not _check(atlas != null and await _submit_join(atlas) and await _has_scene(ROOFTOP),
		"The guest can rejoin the host after the host rolls back"):
		return
	_mark("guest-rejoined-after-rollback")
	_check(await _wait_for_own_atlas(),
		"An explicit host exit returns the guest directly to their Atlas")
	_mark("guest-ended")


func _host_transfer(destination: StringName, scene_path: String, spawn: Vector3, expect_timeout := false) -> bool:
	var atlas := await _open_transfer_atlas()
	var selection_time := Time.get_ticks_msec()
	if not _check(atlas != null and _select_destination(atlas, destination) and _press(atlas, "LaunchButton"),
			"The host selects %s through Change Region" % destination):
		return false
	if expect_timeout:
		var countdown := atlas.find_child("RegionTransferCountdown", true, false) as Label
		if not _check(countdown != null and countdown.is_visible_in_tree() and countdown.text.contains("5"),
				"The visible wait starts at five seconds"):
			return false
		await _capture("host-countdown")
		var countdown_ref: WeakRef = weakref(countdown)
		var counts_down := func() -> bool:
			var label := countdown_ref.get_ref() as Label
			return label != null and label.is_visible_in_tree() and label.text.contains("3")
		_check(await _until(counts_down, 3000), "The waiting message shows the count decreasing")
		var expires := func() -> bool: return _lan.region_transfer_seconds_remaining() == 0
		_check(await _until(expires, 5000) and Time.get_ticks_msec() - selection_time >= 4700
				and Time.get_ticks_msec() - selection_time <= 6500,
			"The unanswered offer ends after five seconds")
	return _check(await _has_scene(scene_path, 45000) and _at_spawn(spawn) and _lan.is_host(),
		"The host arrives at %s's normal spawn" % destination)


func _host_transfer_rollback() -> bool:
	var atlas := await _open_transfer_atlas()
	_rollback_region = &""
	if not _check(atlas != null and _select_destination(atlas, &"lan_failed_region")
			and _press(atlas, "LaunchButton"),
		"The host starts the controlled failure fixture"):
		return false
	var rollback_ready := func() -> bool:
		return _rollback_region == &"rooftop_gym" and _lan.current_region_id == &"rooftop_gym" \
			and current_scene != null and current_scene.scene_file_path == ROOFTOP \
			and current_scene.find_child("LanSession", true, false) != null
	var rolled_back := await _until(rollback_ready, 12000)
	return _check(rolled_back and _lan.is_host(),
		"A destination failure rolls the host back to Rooftop and reattaches LAN")


func _open_transfer_atlas() -> Control:
	if not await _open_session() or not _press_gui(current_scene, "ChangeRegionButton"):
		return null
	if not await _until(func() -> bool: return _visible_button(current_scene, "LaunchButton")):
		return null
	var launch := _find_button(current_scene, "LaunchButton")
	var node := launch.get_parent()
	while node != null and not node.has_method("_on_pin_activated"):
		node = node.get_parent()
	return node as Control


func _handle_offer(destination_name: String, button_name: String, capture := "", respond_immediately := false) -> bool:
	var source_scene: WeakRef = weakref(current_scene)
	var offer_visible := func() -> bool:
		return _visible_button(root, "FollowButton") and _visible_button(root, "DisconnectButton")
	if not _check(await _until(offer_visible),
			"The guest receives a popup with Follow and Disconnect for %s" % destination_name):
		return false
	await process_frame
	var follow := _find_button(root, "FollowButton")
	var dialog := follow.get_parent()
	while dialog != null and not dialog is PaperDialog:
		dialog = dialog.get_parent()
	if not _check(dialog != null and _visible_text(dialog).contains(destination_name),
			"The guest popup names %s" % destination_name):
		return false
	if respond_immediately:
		return _check(_press_gui(root, button_name) and bool(dialog.get("_responded")),
			"The guest can answer while the clouds are closing")
	_check(await _until(func() -> bool: return source_scene.get_ref() == null, 2800) and offer_visible.call(),
		"The guest's choice remains open after the source region unloads")
	var choice_focused := func() -> bool:
		var focused := root.gui_get_focus_owner()
		return focused != null and focused.name in [&"FollowButton", &"DisconnectButton"]
	_check(await _until(choice_focused, 800),
		"The popup keeps keyboard or controller focus on its choices over the clouds")
	_check(_clouds_cover_view(), "Clouds cover the unloaded guest scene")
	if not capture.is_empty():
		await _capture(capture)
	if button_name.is_empty():
		return true
	return _check(_press_gui(root, button_name) and bool(dialog.get("_responded")),
		"The guest's %s choice activates over the clouds" % button_name.trim_suffix("Button"))


func _open_atlas() -> Control:
	if current_scene == null or current_scene.scene_file_path != TITLE:
		var entry: String = ProjectSettings.get_setting("application/run/main_scene")
		if change_scene_to_file(entry) != OK or not await _has_scene(TITLE):
			return null
	var atlas := current_scene.get_node_or_null("AtlasPreview") as Control
	if atlas != null:
		var atlas_ready := func() -> bool:
			return (is_instance_valid(atlas) and bool(atlas.get("_interaction_enabled"))
				and not bool(current_scene.get("_transitioning")))
		return atlas if await _until(atlas_ready, 12000) else null
	var controls := current_scene.get_node_or_null("ArtworkCanvas/TitleControls")
	if controls == null:
		return null
	controls.emit_signal("play_requested")
	if not await _until(func() -> bool: return current_scene.get_node_or_null("AtlasPreview") != null):
		return null
	await create_timer(0.6).timeout
	return current_scene.get_node_or_null("AtlasPreview") as Control


func _select_destination(atlas: Control, destination: StringName) -> bool:
	atlas.call("_on_pin_activated", destination)
	return atlas.get("selected_destination_id") == destination


func _submit_join(atlas: Control) -> bool:
	var dialog := atlas.get_node_or_null("JoinByIPDialog")
	if not is_instance_valid(dialog):
		var join_available := func() -> bool:
			var join_button := _find_button(atlas, "JoinByIPButton")
			return join_button != null and join_button.is_visible_in_tree() and not join_button.disabled
		if not await _until(join_available) or not _press(atlas, "JoinByIPButton"):
			return false
		await process_frame
		dialog = atlas.get_node_or_null("JoinByIPDialog")
	if not is_instance_valid(dialog):
		return false
	var input := dialog.find_child("AddressInput", true, false) as LineEdit
	if input == null:
		return false
	input.text = "127.0.0.1"
	return _press(dialog, "ConnectButton")


func _open_session() -> bool:
	if not await _until(func() -> bool: return root.get_node_or_null("AtlasCloudTransition") == null, 12000):
		return false
	_set_menu(true)
	if not await _until(func() -> bool: return _visible_button(current_scene, "SessionTabButton")):
		return false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await process_frame
	if not _press_gui(current_scene, "SessionTabButton"):
		return false
	await process_frame
	var region_label := current_scene.find_child("SessionRegionLabel", true, false) as Control
	return region_label != null and region_label.is_visible_in_tree()


func _open_map() -> LevelMapView:
	var level_revealed := func() -> bool:
		return (root.get_node_or_null("AtlasCloudTransition") == null
			and root.get_node_or_null("LanRegionTransferOverlay") == null)
	if not await _until(level_revealed, 6000):
		return null
	_set_menu(true)
	if not await _until(func() -> bool: return _visible_button(current_scene, "MapTabButton"), 6000):
		return null
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await process_frame
	if not _press_gui(current_scene, "MapTabButton"):
		return null
	await process_frame
	return current_scene.find_child("LevelMapContent", true, false) as LevelMapView


func _verify_companion_map(map: LevelMapView, friend_name: String, spawn_pin: StringName, capture_name: String) -> bool:
	if not _check(map != null and map.is_visible_in_tree() and not paused,
			"The LAN journal opens the map while the region continues to run"):
		return false
	if not _check(await _until(func() -> bool: return _companion_marker(map) != null, 6000),
			"The current map shows a companion marker from a live peer pose"):
		return false
	var friend := _companion_marker(map)
	var local := _find_button(map, "MapCharacterMarker_local_player")
	if not _check(local != null and local.is_visible_in_tree() and friend.accessibility_name == friend_name
			and not friend.get_global_rect().intersects(local.get_global_rect()),
			"Both saved characters have separate selectable portrait markers"):
		return false
	_check(await _until(func() -> bool: return _anchor_matches_avatar(map, friend), 3000),
		"The companion anchor projects the region avatar's live position")
	if DisplayServer.get_name() != "headless":
		var local_face := local.get_node_or_null("Portrait") as TextureRect
		var friend_face := friend.get_node_or_null("Portrait") as TextureRect
		var portraits_ready := func() -> bool: return _distinct_portraits(local_face, friend_face)
		_check(await _until(portraits_ready, 6000), "Both actual customized face textures render and are distinct")
	var tooltip := map.find_child("MapWaypointTooltipLabel", true, false) as Label
	if _mobile:
		_press_gui(map, str(friend.name))
	else:
		_hover(friend)
	await process_frame
	_check(tooltip != null and tooltip.is_visible_in_tree() and tooltip.text == friend_name,
		"Hovering or tapping the companion portrait reveals the friend's saved name")
	if not _mobile:
		_move_mouse_to(Vector2(8.0, 8.0))
		local.grab_focus()
		var tab := InputEventKey.new()
		tab.keycode = KEY_TAB
		tab.pressed = true
		root.push_input(tab)
		await process_frame
		_check(friend.has_focus() and tooltip != null and tooltip.is_visible_in_tree() and tooltip.text == friend_name,
			"Tab from the local portrait focuses the companion and reveals its name")
	if not capture_name.is_empty():
		await _capture(capture_name)
	if not spawn_pin.is_empty():
		var waypoint := _find_button(map, "MapWaypointPin_%s" % spawn_pin)
		var anchor := _marker_anchor(friend)
		var local_anchor := _marker_anchor(local)
		var displaced := (_center(friend).distance_to(map.map_to_screen(anchor)) > 8.0
			or _center(local).distance_to(map.map_to_screen(local_anchor)) > 8.0)
		_check(waypoint != null and not waypoint.get_global_rect().intersects(friend.get_global_rect())
				and not waypoint.get_global_rect().intersects(local.get_global_rect())
				and anchor.distance_to(local_anchor) < 0.008 and displaced,
			"The shared spawn separates both portraits and its pin without moving their anchors (%s / %s)"
			% [anchor, local_anchor])
		if _press_gui(map, "MapWaypointPin_%s" % spawn_pin):
			await process_frame
		var travel := _find_button(map, "MapTravelButton")
		_check(map.get_selected_map_waypoint_id() == spawn_pin and travel != null
				and (travel.is_visible_in_tree() == (current_scene.scene_file_path == ROOFTOP)),
			"The nearby pin remains selectable with its existing landmark or Travel behavior")
		if not _guest:
			await _exercise_map_transform(map, friend)
	return true


func _distinct_portraits(local_face: TextureRect, friend_face: TextureRect) -> bool:
	return (is_instance_valid(local_face) and is_instance_valid(friend_face) and local_face.texture != null
		and friend_face.texture != null and local_face.texture != friend_face.texture)


func _companion_marker(map: LevelMapView) -> Button:
	for node in map.find_children("MapCharacterMarker_companion_*", "Button", true, false):
		var marker := node as Button
		if marker.is_visible_in_tree():
			return marker
	return null


func _marker_anchor(marker: Button) -> Vector2:
	return marker.get_meta("map_normalized_position", Vector2.INF)


func _remote_avatar() -> LanAvatar:
	return current_scene.find_child("LanAvatar*", true, false) as LanAvatar


func _anchor_matches_avatar(map: LevelMapView, marker: Button) -> bool:
	var avatar := _remote_avatar()
	var level := current_scene as Node3D
	return (avatar != null and avatar.visible and level != null
		and _marker_anchor(marker).distance_to(map.world_position_to_map_position(level.to_local(avatar.global_position))) < 0.004)


func _exercise_map_transform(map: LevelMapView, marker: Button) -> void:
	var zoom := map.find_child("MapZoomSlider", true, false) as VSlider
	var viewport := map.find_child("MapViewport", true, false) as Control
	if not _check(zoom != null and viewport != null, "The live map exposes the shared zoom and pan controls"):
		return
	zoom.value = 1.4
	await process_frame
	var before_pan := map.map_to_screen(_marker_anchor(marker))
	_check(is_equal_approx(map.get_map_zoom(), 1.4) and _anchor_matches_avatar(map, marker),
		"Zoom keeps the companion anchor aligned to its avatar")
	var start := viewport.get_global_transform_with_canvas() * (viewport.size * Vector2(0.29, 0.38))
	await _drag_map(start, start + Vector2(47.0, 21.0))
	var after_pan := map.map_to_screen(_marker_anchor(marker))
	_check(before_pan.distance_to(after_pan) > 4.0 and _anchor_matches_avatar(map, marker),
		"Panning moves the companion on screen while its world anchor stays aligned")
	map.call("_reset_map_view")


func _drag_map(start: Vector2, finish: Vector2) -> void:
	_push_pointer_button(start, true)
	await process_frame
	if _mobile:
		var finger := InputEventScreenDrag.new()
		finger.index = 1
		finger.position = finish
		finger.relative = finish - start
		root.push_input(finger, true)
	else:
		_move_mouse_to(finish, finish - start, MOUSE_BUTTON_MASK_LEFT)
	await process_frame
	_push_pointer_button(finish, false)
	await process_frame


func _open_to_lan() -> bool:
	if not await _open_session():
		return false
	var open_ready := func() -> bool:
		var button := current_scene.find_child("LanAccessButton", true, false) as Button
		return button != null and button.is_visible_in_tree() and button.text == "Open to LAN"
	return _check(await _until(open_ready) and _press_gui(current_scene, "LanAccessButton")
			and await _until(func() -> bool: return _lan.hosting_state == LanRuntime.HOSTING_OPEN)
			and _lan.is_host() and _lan.host_mode == LanRuntime.HOST_MODE_PUBLIC,
		"The host opens to LAN from the Strawberry tab")


func _check_launched_solo(label: String) -> bool:
	for _frame in 10:
		await process_frame
	return _check(not _lan.is_host() and _lan.hosting_state == LanRuntime.HOSTING_SOLO
			and _lan.current_region_id == &"rooftop_gym" and await _port_is_free(),
		"%s launches solo without binding the LAN port" % label)


func _port_is_free() -> bool:
	var probe := ENetMultiplayerPeer.new()
	var port := int(ProjectSettings.get_setting("chibi/lan/port", 24791))
	var error := probe.create_server(port, 1, LanRuntime.CHANNEL_COUNT)
	probe.close()
	return error == OK


func _resume() -> void:
	_set_menu(false)


func _actor() -> Node3D:
	var player := current_scene.get_node("Player") as ChibiPlayer
	return player.chibi


func _move_actor(position: Vector3) -> void:
	var player := current_scene.get_node("Player") as ChibiPlayer
	player.travel_to(Transform3D(player.chibi.global_basis, position))


func _set_menu(open: bool) -> void:
	current_scene.call("pause_game" if open else "resume_game")


func _at_spawn(spawn: Vector3) -> bool:
	var position := _actor().global_position
	var horizontal_offset := Vector2(position.x - spawn.x, position.z - spawn.z)
	return horizontal_offset.length() < 0.35 and absf(position.y - spawn.y) < 0.65


func _peer_moved(level: Node) -> bool:
	return (_last_pose.is_finite() and _last_pose.distance_to(ROOFTOP_SPAWN) > 0.45
		and level.find_child("LanAvatar*", true, false) != null)


func _has_profile(display_name: String, base: String) -> bool:
	for player: Dictionary in _lan.roster_snapshot():
		if player.get("name") == display_name and player.get("appearance", {}).get("base") == base:
			return true
	return false


func _session_shows(region: String, player: String) -> bool:
	var journal := current_scene.find_child("Journal", true, false)
	if journal == null:
		return false
	var copy := _visible_text(journal)
	return copy.contains(region) and copy.contains("Daytime") and copy.contains(player)


func _visible_text(node: Node) -> String:
	if node is CanvasItem and not node.is_visible_in_tree():
		return ""
	var chunks := PackedStringArray()
	if node is Label or node is RichTextLabel or node is Button:
		chunks.append(node.text)
	for child in node.get_children():
		chunks.append(_visible_text(child))
	return "\n".join(chunks)


func _press(scope: Node, node_name: String) -> bool:
	var button := _find_button(scope, node_name)
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


func _press_gui(scope: Node, node_name: String) -> bool:
	var button := _find_button(scope, node_name)
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	var position := _center(button)
	_push_pointer_button(position, true)
	_push_pointer_button(position, false)
	return true


func _push_pointer_button(position: Vector2, pressed: bool) -> void:
	if _mobile:
		var touch := InputEventScreenTouch.new()
		touch.index = 1
		touch.position = position
		touch.pressed = pressed
		root.push_input(touch, true)
	else:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		mouse.position = position
		mouse.global_position = position
		mouse.pressed = pressed
		root.push_input(mouse, true)


func _hover(control: Control) -> void:
	_move_mouse_to(_center(control))


func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _move_mouse_to(position: Vector2, relative := Vector2.ZERO, buttons := 0) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	motion.relative = relative
	motion.button_mask = buttons
	root.push_input(motion, true)


func _find_button(scope: Node, node_name: String) -> BaseButton:
	return scope.find_child(node_name, true, false) as BaseButton


func _visible_button(scope: Node, node_name: String) -> bool:
	var button := _find_button(scope, node_name)
	return button != null and button.is_visible_in_tree()


func _clouds_cover_view() -> bool:
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if layer is AtlasCloudTransition and layer.is_covered():
			return true
	return false


func _capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await _until(func() -> bool: return root.get_node_or_null("AtlasCloudTransition") == null, 5000)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(_folder.path_join(name + ".png"))


func _has_scene(scene_path: String, timeout_ms := 30000) -> bool:
	var is_scene := func() -> bool:
		return current_scene != null and current_scene.scene_file_path == scene_path
	return await _until(is_scene, timeout_ms)


func _wait_for_own_atlas() -> bool:
	var atlas_restored := func() -> bool:
		return (current_scene != null and current_scene.scene_file_path == TITLE
			and current_scene.get_node_or_null("AtlasPreview") != null
			and root.get_node_or_null("LanRegionTransferOverlay") == null and not _lan.is_guest())
	return await _until(atlas_restored, 15000)


func _wait_mark(name: String, timeout_ms := 45000) -> bool:
	return _check(await _until(func() -> bool: return FileAccess.file_exists(_folder.path_join(name)), timeout_ms),
		"Reached the shared %s checkpoint" % name)


func _mark(name: String) -> void:
	var file := FileAccess.open(_folder.path_join(name), FileAccess.WRITE)
	if file != null:
		file.store_string("ready")


func _until(predicate: Callable, timeout_ms := 30000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await process_frame
	return predicate.call()


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
	return condition
