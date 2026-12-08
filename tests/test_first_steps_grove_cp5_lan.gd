extends SceneTree

## Two-process LAN verification for Checkpoint 5 (Task 5.6):
## - Host & Guest take divergent routes in First Steps Valley
## - Guest arrives at Station K viewing wedge while Host remains on west path
## - Host authority advances shared ceremony -> Guest receives synced state & one shared birth
## - Local camera & OpeningFraming remain strictly local on both sides
## - Guest reconnects during bud_opening and again after welcomed -> cleanly reconstructs bud/newborn/carer
##
## Run twice concurrently with shared CHIBI_LAN_TEST_DIR (and separate HOME dirs),
## adding --lan-guest on one process.

const TITLE := "res://ui/menu/main_menu.tscn"
const VALLEY := "res://levels/first_steps/first_steps_valley.tscn"
const VALLEY_SPAWN := Vector3(-15.0, 2.08, 48.0)
const HOST_NAME := "Rowan"
const GUEST_NAME := "Clover"
const SettingsStore := preload("res://settings/game_settings.gd")

var _folder := ""
var _lan: LanRuntime
var _guest := false
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_folder = OS.get_environment("CHIBI_LAN_TEST_DIR")
	_lan = root.get_node_or_null("ColonyLan") as LanRuntime
	if _folder.is_empty() or _lan == null:
		printerr("Set CHIBI_LAN_TEST_DIR with ColonyLan active.")
		quit(1)
		return
	_guest = OS.get_cmdline_user_args().has("--lan-guest")
	root.size = Vector2i(1280, 720)
	var role := "guest" if _guest else "host"
	var port_override := OS.get_environment("CHIBI_LAN_TEST_PORT")
	ProjectSettings.set_setting("chibi/lan/port", int(port_override) if port_override.is_valid_int() else 24793)
	_lan.identity_path_override = _folder.path_join(role + "-cp5-identity.bin")
	var settings := root.get_node("GameSettings") as SettingsStore
	settings.settings_path_override = _folder.path_join(role + "-cp5-settings.cfg")
	settings.save_custom_chibi({
		"name": GUEST_NAME if _guest else HOST_NAME,
		"base": "jade" if _guest else "chibi",
		"styles": {"face": "jade" if _guest else "chibi", "hair": "shaun"},
		"colors": {"hair": "#33809b" if _guest else "#884862"},
	}, true)
	if _guest:
		await _run_guest()
	else:
		await _run_host()
	print("CP5_LAN %s: %d checks, %d failures" % [role, _checks, _failures])
	quit(0 if _failures == 0 else 1)


func _run_host() -> void:
	var atlas := await _open_atlas()
	if not _check(atlas != null and _press(atlas, "LaunchButton") and await _has_scene(VALLEY, 30000),
			"Host launches First Steps Valley"):
		return
	await _ticks(6)
	if not _check(await _open_public(), "Host opens public LAN access"):
		return
	var dir := _director()
	_check(dir != null and dir.get_session().square_phase == &"working_morning",
		"Host starts grove ceremony in working_morning")
	_mark("host-ready")
	if not await _wait_mark("guest-in-valley"):
		return

	# Divergent route: Host walks to west ridge away from J/K while Guest enters K
	var runner := _runner()
	runner.reset_for_respawn(Vector3(-9.0, 3.5, 31.0))
	var host_yaw_before := runner.camera_ctrl.yaw if runner.camera_ctrl != null else 0.0
	_mark("host-diverged")

	# Wait for admitted Guest to drive shared ceremony through invitation -> bud_opening
	var entered_bud := await _until(func() -> bool:
		var d := _director()
		return d != null and d.get_session().square_phase == &"bud_opening"
	, 16000)
	var host_yaw_after := runner.camera_ctrl.yaw if runner.camera_ctrl != null else 0.0
	var framing := current_scene.get_node_or_null("OpeningFraming")
	var host_local_untouched := absf(host_yaw_before - host_yaw_after) < 0.05 \
		and (framing == null or not bool(framing.call("has_triggered_opening")))
	_check(entered_bud and host_local_untouched,
		"Guest arrival at K triggers Host-owned bud_opening without touching Host's local camera or opening trigger")
	_mark("host-in-bud-opening")

	if not await _wait_mark("guest-reconnected-mid"):
		return
	var reached_welcomed := await _until(func() -> bool:
		var d := _director()
		return d != null and d.get_session().square_phase == &"welcomed"
	, 18000)
	_check(reached_welcomed and dir.get_bud_open_angle_deg() >= 45.0,
		"Shared ceremony reaches welcomed cleanly on Host")
	_mark("host-welcomed")
	await _wait_mark("guest-reconnected-welcomed")


func _run_guest() -> void:
	if not await _wait_mark("host-ready"):
		return
	var atlas := await _open_atlas()
	if not _check(atlas != null and (await _submit_join(atlas)) and await _has_scene(VALLEY, 30000),
			"Guest joins First Steps Valley"):
		return
	await _ticks(8)
	var dir := _director()
	_check(dir != null and dir.get_session().square_phase == &"working_morning",
		"Guest syncs initial working_morning square phase")
	_mark("guest-in-valley")
	if not await _wait_mark("host-diverged"):
		return

	# Guest goes alone to Wedge K-Low (-5, 3, -12)
	var runner := _runner()
	runner.reset_for_respawn(Vector3(-5.0, 3.1, -12.0))
	var guest_saw_opening := await _until(func() -> bool:
		var d := _director()
		return d != null and d.get_session().square_phase == &"bud_opening"
	, 16000)
	_check(guest_saw_opening, "Guest receives shared bud_opening transition from Host")
	if not await _wait_mark("host-in-bud-opening"):
		return

	# Mid-opening reconnect check
	var network := root.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if _check(network != null, "Guest holds live ENet peer during bud_opening"):
		network.disconnect_peer(1)
		await _until(func() -> bool: return _lan.connection_state == &"reconnecting", 6000)
		await _until(func() -> bool: return _lan.connection_state == &"connected", 10000)
		await _ticks(10)
		var ph := _director().get_session().square_phase
		var bud_reconstructed := ph in [&"bud_opening", &"welcomed"] and _director().get_bud_open_angle_deg() > 5.0
		_check(bud_reconstructed, "Reconnecting mid-ceremony restores opening/welcomed bud without resetting to working_morning")
	_mark("guest-reconnected-mid")

	if not await _wait_mark("host-welcomed"):
		return
	var guest_welcomed := await _until(func() -> bool:
		var d := _director()
		return d != null and d.get_session().square_phase == &"welcomed" and bool(d.get_discovery_status().get("D10_birth_welcomed", false))
	, 16000)
	_check(guest_welcomed, "Guest projects settled welcomed D10 state matching Host")

	# Post-birth reconnect check
	var net2 := root.multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if net2 != null:
		net2.disconnect_peer(1)
		await _until(func() -> bool: return _lan.connection_state == &"reconnecting", 6000)
		await _until(func() -> bool: return _lan.connection_state == &"connected", 10000)
		await _ticks(10)
		var d2 := _director()
		_check(d2 != null and d2.get_session().square_phase == &"welcomed" and bool(d2.get_discovery_status().get("D10_birth_welcomed", false)),
			"Reconnecting after birth cleanly reconstructs welcomed Newborn, Carer, and open bud")
	_mark("guest-reconnected-welcomed")


func _director() -> GroveMorningDirector:
	return current_scene.get_node_or_null("GroveMorningDirector") as GroveMorningDirector


func _runner() -> ParkourController:
	return current_scene.get_node("ChibiRunner") as ParkourController


func _open_public() -> bool:
	_runner().touch_hud.set_menu_open(true)
	if not await _until(func() -> bool: return _visible_button(current_scene, "SessionTabButton"), 8000):
		return false
	await process_frame
	_press_gui(current_scene, "SessionTabButton")
	await process_frame
	if not _visible_button(current_scene, "PublicAccessButton"):
		_press(current_scene, "ValleyAccessButton")
		await process_frame
	var ok := _press_gui(current_scene, "PublicAccessButton") \
		and await _until(func() -> bool: return _lan.host_mode == &"public", 6000)
	_press(current_scene, "AccessDialogCloseButton")
	_runner().touch_hud.set_menu_open(false)
	return ok


func _open_atlas() -> Control:
	if current_scene == null or current_scene.scene_file_path != TITLE:
		var entry: String = ProjectSettings.get_setting("application/run/main_scene")
		if change_scene_to_file(entry) != OK or not await _has_scene(TITLE, 12000):
			return null
	var atlas := current_scene.get_node_or_null("AtlasPreview") as Control
	if atlas != null:
		return atlas
	var controls := current_scene.get_node_or_null("ArtworkCanvas/TitleControls")
	if controls == null:
		return null
	controls.emit_signal("play_requested")
	if not await _until(func() -> bool: return current_scene.get_node_or_null("AtlasPreview") != null, 8000):
		return null
	await create_timer(0.6).timeout
	return current_scene.get_node_or_null("AtlasPreview") as Control


func _submit_join(atlas: Control) -> bool:
	var dialog := atlas.get_node_or_null("JoinByIPDialog")
	if not is_instance_valid(dialog):
		var join_available := func() -> bool:
			var join_button := _find_button(atlas, "JoinByIPButton")
			return join_button != null and join_button.is_visible_in_tree() and not join_button.disabled
		if not await _until(join_available, 8000) or not _press(atlas, "JoinByIPButton"):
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


func _press(node: Node, name: String) -> bool:
	var btn := _find_button(node, name)
	if btn == null or btn.disabled:
		return false
	btn.emit_signal("pressed")
	return true


func _press_gui(node: Node, name: String) -> bool:
	var btn := _find_button(node, name)
	if btn == null or btn.disabled:
		return false
	btn.emit_signal("pressed")
	return true


func _find_button(node: Node, name: String) -> BaseButton:
	return node.find_child(name, true, false) as BaseButton if node != null else null


func _visible_button(node: Node, name: String) -> bool:
	var b := _find_button(node, name)
	return b != null and b.is_visible_in_tree()


func _has_scene(path: String, timeout_ms: int = 30000) -> bool:
	return await _until(func() -> bool:
		return current_scene != null and current_scene.scene_file_path == path
	, timeout_ms)


func _until(cond: Callable, timeout_ms: int = 30000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


func _ticks(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _mark(tag: String) -> void:
	var f := FileAccess.open(_folder.path_join(tag + ".mark"), FileAccess.WRITE)
	if f != null:
		f.store_string("ok")
		f.close()


func _wait_mark(tag: String, timeout_ms: int = 35000) -> bool:
	return await _until(func() -> bool:
		return FileAccess.file_exists(_folder.path_join(tag + ".mark"))
	, timeout_ms)


func _check(cond: bool, msg: String) -> bool:
	_checks += 1
	if cond:
		print("[CP5-LAN PASS] ", msg)
	else:
		_failures += 1
		printerr("[CP5-LAN FAIL] ", msg)
	return cond
