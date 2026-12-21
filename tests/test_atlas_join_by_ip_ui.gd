extends "res://tests/sandboxed_test.gd"

const LanTestAccess := preload("res://tests/lan_test_access.gd")

const ATLAS_SCENE := preload("res://ui/menu/atlas/atlas_preview.tscn")
const JOIN_DIALOG := preload("res://ui/menu/atlas/atlas_join_dialog.gd")

var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not LanTestAccess.enable(self):
		printerr("Cannot enable LAN test access")
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	var atlas := ATLAS_SCENE.instantiate() as Control
	root.add_child(atlas)
	await process_frame
	var postcard := atlas.get_node_or_null("DesignCanvas/Postcard") as Control
	var join_button := postcard.get_node_or_null("JoinByIPButton") as BaseButton if postcard != null else null
	var launch_label := postcard.get_node_or_null("LaunchButton/LaunchLabel") as Label if postcard != null else null
	if not _check(join_button != null and launch_label != null, "The default Rooftop postcard should expose stable Join by IP and Play controls."):
		return
	if not _check(StringName(atlas.get("selected_destination_id")) == &"rooftop_gym"
			and StringName(postcard.get("current_destination")) == &"rooftop_gym"
			and join_button.visible and join_button.text == "Join by IP",
		"A fresh Atlas should default to playable Rooftop Gym with Join by IP."):
		return
	if not _check(launch_label.text == "Play", "The existing postcard Play label should remain unchanged."):
		return
	if not _check(JOIN_DIALOG.is_valid_ipv4_address("192.168.1.24"), "A valid host IPv4 address should pass validation."):
		return
	if not _check(not JOIN_DIALOG.is_valid_ipv4_address("192.168.1.256"), "IPv4 octets above 255 should be rejected."):
		return
	if not _check(not JOIN_DIALOG.is_valid_ipv4_address("host.local"), "Host names should not be accepted as IP addresses."):
		return

	var requested_addresses: Array[String] = []
	var cancelled := [false]
	var continued := [false]
	atlas.join_requested.connect(func(address: String) -> void:
		requested_addresses.append(address)
	)
	atlas.join_cancelled.connect(func() -> void:
		cancelled[0] = true
	)
	atlas.continue_guest_requested.connect(func() -> void:
		continued[0] = true
	)
	join_button.pressed.emit()
	await process_frame
	var dialog := atlas.get_node_or_null("JoinByIPDialog") as Control
	if not _check(dialog != null, "Join by IP should open the accessible Atlas modal."):
		return
	var address_edit := dialog.find_child("AddressInput", true, false) as LineEdit
	var connect_button := dialog.find_child("ConnectButton", true, false) as BaseButton
	var status_label := dialog.find_child("JoinStatusLabel", true, false) as Label
	var cancel_button := dialog.find_child("CancelButton", true, false) as BaseButton
	if not _check(address_edit != null and connect_button != null and status_label != null and cancel_button != null,
		"The Join modal should provide an address field, status, Connect and Cancel controls."):
		return

	dialog.call("_submit_address")
	if not _check(requested_addresses.is_empty() and status_label.text.contains("valid IPv4"),
		"An empty address should show validation without starting a join."):
		return
	address_edit.text = "not an address"
	dialog.call("_submit_address")
	if not _check(requested_addresses.is_empty() and status_label.text.contains("valid IPv4"),
		"Invalid input should show a clear validation message without starting a join."):
		return
	if not _check(root.gui_get_focus_owner() == address_edit, "Invalid input should retain focus in the Atlas address field."):
		return

	address_edit.text = "192.168.1.24"
	dialog.call("_submit_address")
	if not _check(requested_addresses == ["192.168.1.24"], "A valid address should be forwarded to the session owner."):
		return
	connect_button.grab_focus()
	atlas.call("set_join_connection_state", &"connecting", &"", false)
	if not _check(not address_edit.editable and connect_button.disabled and cancel_button.has_focus(),
		"Connecting should disable duplicate submits and keep Cancel focused."):
		return
	for pressed in [true, false]:
		var tab := InputEventKey.new()
		tab.keycode = KEY_TAB
		tab.pressed = pressed
		root.push_input(tab)
	if not _check(address_edit.has_focus(), "Tab should cycle inside the busy dialog past the disabled action."):
		return
	atlas.call("set_join_connection_state", &"failed", &"version_mismatch", false)
	if not _check(status_label.text.contains("game version does not match")
		and address_edit.editable and not connect_button.disabled and connect_button.text == "Try again",
		"Version mismatch should explain the failure and offer a retry."):
		return
	if not _check(root.gui_get_focus_owner() == address_edit, "A failed connection should keep focus inside the Atlas join flow."):
		return

	atlas.call("set_join_connection_state", &"failed", &"host_private", false)
	if not _check(status_label.text.to_lower().contains("private")
		and join_button.accessibility_description.to_lower().contains("private"),
		"A Private Rooftop refusal should explain the host's access choice in both the dialog and Atlas action."):
		return
	atlas.call("set_join_connection_state", &"failed", &"valley_full", false)
	if not _check((status_label.text.to_lower().contains("full") or status_label.text.to_lower().contains("guest"))
		and (join_button.accessibility_description.to_lower().contains("full")
			or join_button.accessibility_description.to_lower().contains("guest")),
		"A full shared region should explain its guest limit in both the dialog and Atlas action."):
		return

	var escape := InputEventAction.new()
	escape.action = &"ui_cancel"
	escape.pressed = true
	root.push_input(escape)
	await process_frame
	if not _check(cancelled[0] and atlas.get_node_or_null("JoinByIPDialog") == null,
		"Cancel should close the dialog and return to the Atlas."):
		return
	if not _check(root.gui_get_focus_owner() == join_button, "Closing the dialog should return focus to the Rooftop Join action."):
		return

	atlas.call("set_join_connection_state", &"reconnecting", &"host_closed", true)
	if not _check(join_button.disabled and join_button.text == "Reconnecting…",
		"Automatic reconnect should be visible and prevent duplicate connection attempts."):
		return
	atlas.call("set_join_connection_state", &"disconnected", &"host_closed", true)
	if not _check(not join_button.disabled and join_button.text == "Reconnect by IP",
		"A disconnected guest should be able to reopen Join by IP to reconnect."):
		return
	atlas.call("set_join_connection_state", &"connected", &"", true)
	if not _check(join_button.text == "Continue", "A connected guest should be offered a direct return to the shared Rooftop region."):
		return
	join_button.pressed.emit()
	if not _check(continued[0], "Continuing a connected guest session should reuse the shared region launch flow."):
		return
	if not _check(launch_label.text == "Play", "Connection status should not change the existing Play label."):
		return

	var launch_button := postcard.get_node("LaunchButton") as Control
	postcard.call("set_bottom_layout", true, Vector2(844.0, 260.0))
	var join_rect := Rect2(join_button.position, join_button.size)
	var play_rect := Rect2(launch_button.position, launch_button.size)
	var card_size: Vector2 = postcard.size
	if not _check(
		join_rect.end.x <= card_size.x and join_rect.end.y <= card_size.y
		and play_rect.end.x <= card_size.x and play_rect.end.y <= card_size.y
		and not join_rect.intersects(play_rect),
		"Join by IP should fit beside the map without overlapping Play in the landscape touch postcard."
	):
		return
	postcard.call("set_bottom_layout", false)
	# The owning Atlas layout restores the side card's authored dimensions too.
	postcard.size = Vector2(330.0, 720.0)
	join_rect = Rect2(join_button.position, join_button.size)
	play_rect = Rect2(launch_button.position, launch_button.size)
	if not _check(join_rect.end.y <= play_rect.position.y,
		"Join by IP should remain separate from Play in the desktop side postcard."):
		return

	# Valley has no launch scene. Rooftop Gym supports LAN and Act I is solo.
	atlas.call("_set_selected_destination", &"first_steps")
	if not _check(not join_button.visible, "The retired Valley postcard should not offer Join by IP."):
		return
	atlas.call("_set_selected_destination", &"rooftop_gym")
	if not _check(join_button.visible, "The Rooftop Gym is not solo, so it offers Join by IP."):
		return
	atlas.call("_set_selected_destination", &"intro")
	if not _check(not join_button.visible, "The solo Act I intro should not offer Join by IP."):
		return
	atlas.queue_free()
	await process_frame
	atlas = ATLAS_SCENE.instantiate() as Control
	atlas.set("catalog_path", "res://tests/fixtures/solo_atlas.json")
	root.add_child(atlas)
	await process_frame
	postcard = atlas.get_node_or_null("DesignCanvas/Postcard") as Control
	join_button = postcard.get_node_or_null("JoinByIPButton") as BaseButton if postcard != null else null
	if not _check(join_button != null and not join_button.visible,
		"An explicitly solo destination does not offer Join by IP."):
		return

	await _check_transfer_gate()

	print("PASS: Join by IP validation, status, focus, unchanged Play, and LAN-capable vs solo destinations; checks=%d" % _checks)
	atlas.queue_free()
	await process_frame
	quit()


func _check(condition: bool, message: String) -> bool:
	if condition:
		_checks += 1
		return true
	push_error("FAIL: " + message)
	quit(1)
	return false


func _check_transfer_gate() -> void:
	var atlas := ATLAS_SCENE.instantiate() as Control
	root.add_child(atlas)
	await process_frame
	atlas.call("set_region_transfer_mode", true)
	atlas.call("_set_selected_destination", &"intro")
	var play := atlas.find_child("LaunchButton", true, false) as BaseButton
	_check(play != null and play.disabled, "A LAN host cannot travel to solo Intro.")
	atlas.call("_set_selected_destination", &"rooftop_gym")
	_check(play != null and not play.disabled, "A LAN host can travel to Rooftop Gym.")
	atlas.free()
	atlas = ATLAS_SCENE.instantiate() as Control
	atlas.set("catalog_path", "res://tests/fixtures/solo_atlas.json")
	root.add_child(atlas)
	await process_frame
	atlas.call("set_region_transfer_mode", true)
	play = atlas.find_child("LaunchButton", true, false) as BaseButton
	_check(play != null and play.disabled, "A LAN host cannot travel to a solo destination.")
	atlas.free()
