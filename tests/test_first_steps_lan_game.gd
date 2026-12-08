extends SceneTree

## Run twice with a shared CHIBI_LAN_TEST_DIR, adding --lan-guest on one process.
## Use --mobile-menu on both processes for landscape touch.
const TITLE := "res://ui/menu/main_menu.tscn"
const VALLEY := "res://levels/first_steps/first_steps_valley.tscn"
const ROOFTOP := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const VALLEY_SPAWN := Vector3(-15.0, 2.08, 48.0)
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
var _last_pose := Vector3.INF


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_folder = OS.get_environment("CHIBI_LAN_TEST_DIR")
	_lan = root.get_node_or_null("ColonyLan") as LanRuntime
	if _folder.is_empty() or _lan == null:
		printerr("Set CHIBI_LAN_TEST_DIR and keep the ColonyLan autoload active.")
		quit(1)
		return
	var arguments := OS.get_cmdline_user_args()
	_guest = arguments.has("--lan-guest")
	_mobile = arguments.has("--mobile-menu")
	root.size = Vector2i(844, 390) if _mobile else Vector2i(1280, 720)
	var role := "guest" if _guest else "host"
	var port_override := OS.get_environment("CHIBI_LAN_TEST_PORT")
	ProjectSettings.set_setting("chibi/lan/port", int(port_override) if port_override.is_valid_int() else 24791)
	_lan.identity_path_override = _folder.path_join(role + "-identity.bin")
	_lan.connection_state_changed.connect(func(_state: StringName, reason: StringName) -> void: _last_reason = reason)
	_lan.remote_pose.connect(func(_peer: int, pose: Transform3D, _item: StringName) -> void: _last_pose = pose.origin)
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
	if not _check(atlas != null and _press(atlas, "LaunchButton") and await _has_scene(VALLEY),
			"Title and Atlas Play load First Steps Valley"):
		return
	if not _check(await _until(_lan.is_host) and _lan.host_mode == &"private",
			"First Steps opens a fresh Private host"):
		return
	var level := current_scene
	_mark("host-private")
	if not await _wait_mark("guest-refused"):
		return
	await _open_session()
	var session_tab := _find_button(current_scene, "SessionTabButton")
	var gear_tab := _find_button(current_scene, "GearTabButton")
	_check(session_tab != null and gear_tab != null and session_tab.accessibility_name == "Session"
			and session_tab.global_position.x < gear_tab.global_position.x,
		"The accessible strawberry tab sits left of Gear")
	_check(await _until(func() -> bool: return _session_shows("First Steps Valley", HOST_NAME)),
		"The strawberry tab shows the Valley, Daytime and the local host")
	var region := current_scene.find_child("SessionRegionLabel", true, false) as Label
	var day := current_scene.find_child("SessionTimeOfDayLabel", true, false) as Label
	_check(region != null and day != null and region.get_global_rect().end.y <= day.get_global_rect().position.y,
		"The full region title fits between the heading and Daytime on the page")
	if not await _open_public():
		return
	_press(current_scene, "AccessDialogCloseButton")
	_mark("host-public")
	if not await _wait_mark("guest-joined"):
		return
	_check(await _until(func() -> bool: return _session_shows("First Steps Valley", GUEST_NAME)),
		"The guest appears in the open Session tab")
	_check(_has_profile(GUEST_NAME, "jade"), "The host sees the guest's saved name and cosmetics")
	await _capture("host-valley-session")
	var valley_map := await _open_map()
	if not await _verify_companion_map(valley_map, GUEST_NAME, &"leaf_walk", "host-valley-map"):
		return
	var spawn_anchor := _marker_anchor(_companion_marker(valley_map))
	_mark("host-valley-map-ready")
	if not await _wait_mark("guest-moved"):
		return
	var valley_companion_moved := func() -> bool:
		var marker := _companion_marker(valley_map)
		return marker != null and _marker_anchor(marker).distance_to(spawn_anchor) > 0.004 and _anchor_matches_avatar(valley_map, marker)
	_check(await _until(valley_companion_moved), "The companion marker moves on the open Valley map")
	_check(await _until(func() -> bool: return _peer_moved(level)),
		"The host sees the guest avatar move away from the Valley spawn")
	_resume()
	_runner().reset_for_respawn(VALLEY_SPAWN + Vector3(-2.0, 0.4, 0.4))
	_mark("host-moved")
	if not await _wait_mark("guest-saw-host"):
		return
	valley_map = await _open_map()
	if not await _verify_companion_map(valley_map, GUEST_NAME, &"", ""):
		return
	var observing := _companion_marker(valley_map)
	observing.grab_focus()
	_mark("host-observing-reconnect")
	_check(await _until(func() -> bool: return _companion_marker(valley_map) == null, 8000),
		"A lost connection removes the companion portrait from the open map")
	var tooltip := valley_map.find_child("MapWaypointTooltipLabel", true, false) as Label
	_check((tooltip == null or not tooltip.is_visible_in_tree() or tooltip.text != GUEST_NAME)
			and (not is_instance_valid(observing) or not observing.has_focus()),
		"A lost connection clears the companion name and focus")
	if not await _wait_mark("guest-reconnected"):
		return
	_check(await _until(func() -> bool: return _companion_marker(valley_map) != null),
		"A fresh pose restores the companion marker after reconnecting")
	_mark("host-valley-cross-ready")
	var approach_visible := func() -> bool:
		var avatar := _remote_avatar()
		var marker := _companion_marker(valley_map)
		return (avatar != null and avatar.global_position.x > 20.0 and avatar.global_position.z > 1.0
			and avatar.global_position.z < 12.0 and marker != null and _anchor_matches_avatar(valley_map, marker))
	_check(await _until(approach_visible), "The companion marker reaches the streamed Valley trail approach")
	_mark("host-valley-cross-seen")
	if not await _wait_mark("guest-crossed-valley"):
		return
	var crosses_on_map := func() -> bool:
		var marker := _companion_marker(valley_map)
		var boundary := valley_map.world_position_to_map_position(Vector3.ZERO)
		return marker != null and _marker_anchor(marker).y < boundary.y and _anchor_matches_avatar(valley_map, marker)
	_check(await _until(crosses_on_map), "The open Valley map tracks the companion across the Creek Lookout cell boundary")
	await _capture("host-valley-companion-crossing")
	_resume()

	atlas = await _open_transfer_atlas()
	var atlas_ref: WeakRef = weakref(atlas)
	if not _check(atlas != null and _press(atlas, "BackButton")
			and await _until(func() -> bool: return atlas_ref.get_ref() == null),
			"The host can cancel region selection with Atlas Back"):
		return
	_check(current_scene == level and _lan.is_host() and _lan.roster_snapshot().size() == 2,
		"Canceling leaves the original region and connected friend in place")

	if not await _host_transfer(&"rooftop_gym", ROOFTOP, ROOFTOP_SPAWN):
		return
	if not await _wait_mark("guest-rooftop"):
		return
	_check(_lan.host_mode == &"public" and _has_profile(GUEST_NAME, "jade"),
		"The transferred host retains the access setting and the guest's profile")
	await _open_session()
	_check(await _until(func() -> bool: return _session_shows("Rooftop Gym", GUEST_NAME)),
		"The strawberry tab refreshes to Rooftop and shows the following player")
	await _capture("host-rooftop-session")
	var rooftop_map := await _open_map()
	if not await _verify_companion_map(rooftop_map, GUEST_NAME, &"flow", "host-rooftop-map"):
		return
	_mark("host-rooftop-map-checked")
	if not await _wait_mark("guest-rooftop-map-sampled"):
		return
	_resume()

	_runner().reset_for_respawn(ROOFTOP_SPAWN + Vector3(2.0, 0.4, 1.0))
	_mark("host-rooftop-moved")
	if not await _wait_mark("guest-rooftop-saw-motion"):
		return
	if not await _host_transfer(&"first_steps", VALLEY, VALLEY_SPAWN):
		return
	if not await _wait_mark("guest-valley"):
		return
	valley_map = await _open_map()
	if not await _verify_companion_map(valley_map, GUEST_NAME, &"leaf_walk", "host-valley-transfer-map"):
		return
	_resume()
	if not await _host_transfer(&"rooftop_gym", ROOFTOP, ROOFTOP_SPAWN):
		return
	if not await _wait_mark("guest-declined"):
		return
	await _open_session()
	var guest_is_gone := func() -> bool:
		return (_lan.roster_snapshot().size() == 1 and _session_shows("Rooftop Gym", HOST_NAME)
			and not _session_shows("Rooftop Gym", GUEST_NAME))
	_check(await _until(guest_is_gone),
		"A guest who chooses Disconnect leaves the host's visible roster")
	var solo_map := await _open_map()
	_check(solo_map != null and _visible_button(solo_map, "MapCharacterMarker_local_player")
			and _companion_marker(solo_map) == null and paused,
		"Disconnect leaves the new region with a local portrait and a pausing solo journal")
	_resume()
	_mark("host-rooftop-rejoin")
	if not await _wait_mark("guest-rejoined"):
		return

	if not await _host_transfer(&"first_steps", VALLEY, VALLEY_SPAWN, true):
		return
	if not await _wait_mark("guest-timeout"):
		return
	_check(_lan.roster_snapshot().size() == 1, "An unanswered offer releases the guest slot")
	_mark("host-valley-rejoin")
	if not await _wait_mark("guest-rejoined-valley"):
		return
	await _open_session()
	_press_gui(current_scene, "OptionsTabButton")
	await process_frame
	var quit_available := func() -> bool: return _visible_button(current_scene, "QuitToMainMenuButton")
	_check(await _until(quit_available, 5000) and _press_gui(current_scene, "QuitToMainMenuButton")
			and await _has_scene(TITLE) and not _lan.is_host(),
		"Returning to the title ends the live host session")
	await _wait_mark("guest-ended")


func _run_guest() -> void:
	if not await _wait_mark("host-private"):
		return
	var atlas := await _open_atlas()
	if not _check(atlas != null and _select_destination(atlas, &"rooftop_gym"),
			"The guest starts Join by IP from the Rooftop Gym postcard"):
		return
	if not await _submit_join(atlas):
		return
	_check(await _until(func() -> bool: return _last_reason == &"host_private")
			and current_scene.scene_file_path == TITLE,
		"Private rejects the connection and leaves the guest on the Atlas")
	_mark("guest-refused")
	if not await _wait_mark("host-public"):
		return
	if not _check(await _submit_join(atlas) and await _has_scene(VALLEY),
			"Join by IP opens the host's actual region"):
		return
	var identity: StringName = _lan.guest_actor_id
	_check(identity.begins_with("guest:") and _at_spawn(VALLEY_SPAWN),
		"The admitted guest has a stable identity and starts at Trailhead")
	await _open_session()
	var guest_view_ready := func() -> bool:
		return _session_shows("First Steps Valley", HOST_NAME) and _session_shows("First Steps Valley", GUEST_NAME)
	_check(await _until(guest_view_ready),
		"The guest's strawberry tab shows the region, time and both names")
	_check(not _visible_button(current_scene, "ChangeRegionButton"),
		"The guest sees the roster without host-only travel controls")
	await _capture("guest-valley-session")
	_resume()
	_mark("guest-joined")
	if not await _wait_mark("host-valley-map-ready"):
		return
	_runner().reset_for_respawn(VALLEY_SPAWN + Vector3(2.0, 0.4, 0.0))
	_mark("guest-moved")
	if not await _wait_mark("host-moved"):
		return
	_check(await _until(func() -> bool: return _peer_moved(current_scene)),
		"The guest sees the host avatar move away from the Valley spawn")
	var valley_map := await _open_map()
	if not await _verify_companion_map(valley_map, HOST_NAME, &"", "guest-valley-map"):
		return
	_mark("guest-saw-host")
	if not await _wait_mark("host-observing-reconnect"):
		return
	var network := root.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if not _check(network != null, "The connected guest has a live ENet peer"):
		return
	network.disconnect_peer(1)
	_check(await _until(func() -> bool: return _lan.connection_state == &"reconnecting", 8000),
		"A temporary ENet disconnect offers reconnection")
	var reconnected := func() -> bool:
		return _lan.connection_state == &"connected" and _lan.guest_actor_id == identity
	_check(await _until(reconnected),
		"The guest reconnects to the same live session and identity")
	_resume()
	_mark("guest-reconnected")
	if not await _wait_mark("host-valley-cross-ready") or not await _cross_valley_cell():
		return
	await _open_map()

	if not await _handle_offer("Rooftop Gym", "FollowButton", "guest-follow-rooftop"):
		return
	if not _check(await _has_scene(ROOFTOP, 12000) and _at_spawn(ROOFTOP_SPAWN) and _lan.guest_actor_id == identity,
			"Follow from the Valley arrives at Rooftop's spawn with the same identity"):
		return
	_mark("guest-rooftop")
	var rooftop_map := await _open_map()
	if not await _verify_companion_map(rooftop_map, HOST_NAME, &"flow", "guest-rooftop-map"):
		return
	var rooftop_anchor := _marker_anchor(_companion_marker(rooftop_map))
	_mark("guest-rooftop-map-sampled")
	if not await _wait_mark("host-rooftop-map-checked") or not await _wait_mark("host-rooftop-moved"):
		return
	var rooftop_companion_moved := func() -> bool:
		var marker := _companion_marker(rooftop_map)
		return marker != null and _marker_anchor(marker).distance_to(rooftop_anchor) > 0.004 and _anchor_matches_avatar(rooftop_map, marker)
	_check(await _until(rooftop_companion_moved), "The guest's Rooftop map tracks the host while the journal stays open")
	_resume()
	_mark("guest-rooftop-saw-motion")

	_runner().reset_for_respawn(ROOFTOP_SPAWN + Vector3(-2.0, 0.4, 1.0))
	if not await _handle_offer("First Steps Valley", "FollowButton", "", true):
		return
	if not _check(await _has_scene(VALLEY) and _at_spawn(VALLEY_SPAWN) and _lan.guest_actor_id == identity,
			"Follow from Rooftop arrives back at Trailhead with the same identity"):
		return
	_mark("guest-valley")
	if not await _handle_offer("Rooftop Gym", "DisconnectButton", "guest-disconnect"):
		return
	if not _check(await _wait_for_own_atlas(),
			"Choosing Disconnect returns the guest to their own Atlas"):
		return
	_mark("guest-declined")
	if not await _wait_mark("host-rooftop-rejoin"):
		return
	atlas = await _open_atlas()
	if not _check(atlas != null and await _submit_join(atlas) and await _has_scene(ROOFTOP),
			"The guest can rejoin the host directly at Rooftop by IP"):
		return
	_mark("guest-rejoined")
	if not await _handle_offer("First Steps Valley", ""):
		return
	if not _check(await _wait_for_own_atlas(),
			"An unanswered offer expires and returns the guest to their own Atlas"):
		return
	_mark("guest-timeout")
	if not await _wait_mark("host-valley-rejoin"):
		return
	atlas = await _open_atlas()
	if not _check(atlas != null and await _submit_join(atlas) and await _has_scene(VALLEY),
			"The guest can join again after the offer expires"):
		return
	_mark("guest-rejoined-valley")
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
		return atlas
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
	_runner().touch_hud.set_menu_open(true)
	if not await _until(func() -> bool: return _visible_button(current_scene, "SessionTabButton")):
		return false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await process_frame
	if not _press_gui(current_scene, "SessionTabButton"):
		return false
	await process_frame
	return true


func _open_map() -> LevelMapView:
	var level_revealed := func() -> bool:
		return (root.get_node_or_null("AtlasCloudTransition") == null
			and root.get_node_or_null("LanRegionTransferOverlay") == null)
	if not await _until(level_revealed, 6000):
		return null
	_runner().touch_hud.set_menu_open(true)
	if not await _until(func() -> bool: return _visible_button(current_scene, "MapTabButton"), 6000):
		return null
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await process_frame
	if not _press_gui(current_scene, "MapTabButton"):
		return null
	await process_frame
	return _runner().touch_hud.find_child("LevelMapContent", true, false) as LevelMapView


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


func _cross_valley_cell() -> bool:
	var valley := current_scene as FirstStepsValleyController
	var runner := _runner()
	var terrain := valley.get_node_or_null(valley.terrain_path) as Terrain3D
	if terrain == null:
		terrain = valley.get_node_or_null("GroveTerrain") as Terrain3D
	var approach := Vector3(24.0, 0.0, 10.0)
	approach.y = (terrain.data.get_height(approach) if terrain != null and terrain.data != null else 2.58) + 0.15
	runner.reset_for_respawn(approach)
	if not await _wait_mark("host-valley-cross-seen"):
		return false
	if not _check(await _until(runner.is_on_floor, 3000), "The guest reaches the Valley crossing approach on foot"):
		return false
	runner.chibi_input.set_touch_mode(true)
	var destination := Vector2(25.0, -5.0)
	var deadline := Time.get_ticks_msec() + 11000
	while Time.get_ticks_msec() < deadline:
		var offset := destination - Vector2(runner.global_position.x, runner.global_position.z)
		if offset.length() < 0.8:
			break
		var direction := Vector3(offset.x, 0.0, offset.y).normalized()
		var facing := atan2(-direction.x, -direction.z)
		runner.camera_ctrl.yaw = lerp_angle(runner.camera_ctrl.yaw, facing, 0.08)
		var basis := Basis(Vector3.UP, runner.camera_ctrl.yaw)
		runner.chibi_input.set_touch_move(Vector2(direction.dot(basis.x), direction.dot(basis.z)))
		await physics_frame
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	runner.chibi_input.set_touch_mode(_mobile)
	var crossed := _check(runner.global_position.z < -3.0,
		"The guest walks across z=0 along the eastern grove crossing toward N")
	_mark("guest-crossed-valley")
	return crossed


func _open_public() -> bool:
	if not _visible_button(current_scene, "PublicAccessButton"):
		_press(current_scene, "ValleyAccessButton")
	await process_frame
	return _check(_press_gui(current_scene, "PublicAccessButton")
			and await _until(func() -> bool: return _lan.host_mode == &"public"),
		"The host opens LAN access from the strawberry tab")


func _resume() -> void:
	_runner().touch_hud.set_menu_open(false)


func _runner() -> ParkourController:
	return current_scene.get_node("ChibiRunner") as ParkourController


func _at_spawn(spawn: Vector3) -> bool:
	var position := _runner().global_position
	var horizontal_offset := Vector2(position.x - spawn.x, position.z - spawn.z)
	return horizontal_offset.length() < 0.35 and absf(position.y - spawn.y) < 0.65


func _peer_moved(level: Node) -> bool:
	return (_last_pose.is_finite() and _last_pose.distance_to(VALLEY_SPAWN) > 0.45
		and level.find_child("LanAvatar*", true, false) != null)


func _has_profile(display_name: String, base: String) -> bool:
	for player: Dictionary in _lan.roster_snapshot():
		if player.get("name") == display_name and player.get("appearance", {}).get("base") == base:
			return true
	return false


func _session_shows(region: String, player: String) -> bool:
	var journal := _runner().touch_hud.find_child("Journal", true, false)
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


func _wait_mark(name: String) -> bool:
	return _check(await _until(func() -> bool: return FileAccess.file_exists(_folder.path_join(name)), 45000),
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
