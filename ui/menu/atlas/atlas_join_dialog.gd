extends PaperDialog

signal join_requested(address: String)
signal cancel_requested

var _address_edit: LineEdit
var _status_label: Label
var _connect_button: Button
var _cancel_button: Button
var _connection_state: StringName = &"disconnected"


func _ready() -> void:
	dialog_title = "Join a Region"
	preferred_width = 690.0
	super._ready()
	panel.name = "JoinDialogPanel"
	_make_label("Enter the host’s local IPv4 address. Both players need to be on the same local network. Port 24777.")

	_address_edit = LineEdit.new()
	_address_edit.name = "AddressInput"
	_address_edit.theme_type_variation = &"PaperInput"
	_address_edit.custom_minimum_size.y = 53
	_address_edit.add_theme_font_size_override(&"font_size", 21)
	_address_edit.placeholder_text = "192.168.1.24"
	_address_edit.max_length = 15
	_address_edit.clear_button_enabled = true
	_address_edit.accessibility_name = "Host IPv4 address"
	_address_edit.accessibility_description = "Enter your friend's local IPv4 address. You will join the region they are playing."
	_address_edit.tooltip_text = "Host IP address"
	_address_edit.text_submitted.connect(_on_address_submitted)
	body.add_child(_address_edit)

	_status_label = _make_label("")
	_status_label.name = "JoinStatusLabel"
	_status_label.accessibility_name = "Connection status"

	_connect_button = add_action("ConnectButton", "Connect")
	_connect_button.pressed.connect(_submit_address)
	_cancel_button = add_action("CancelButton", "Cancel")
	_cancel_button.accessibility_description = "Close Join by IP and return to the Atlas."
	_cancel_button.pressed.connect(cancel_requested.emit)
	set_connection_state(&"disconnected")


func present(address: String, state: StringName, reason: StringName) -> void:
	if not address.is_empty():
		_address_edit.text = address
	set_connection_state(state, reason)
	_address_edit.grab_focus.call_deferred()
	_address_edit.caret_column = _address_edit.text.length()


func set_connection_state(state: StringName, reason: StringName = &"") -> void:
	_connection_state = state
	_status_label.text = _status_for(state, reason)
	_status_label.accessibility_description = _status_label.text
	var failed := state == &"failed"
	_status_label.add_theme_color_override(&"font_color", PaperStatusCard.status_color(failed))
	var busy := state in [&"connecting", &"authenticating", &"synchronizing", &"reconnecting"]
	var can_connect := not busy and state != &"connected"
	_address_edit.editable = can_connect
	if not can_connect and _connect_button.has_focus():
		_cancel_button.grab_focus()
	_connect_button.disabled = not can_connect
	_connect_button.focus_mode = FOCUS_ALL if can_connect else FOCUS_NONE
	_connect_button.text = "Try again" if failed else "Connect"
	_connect_button.accessibility_description = (
		"Try connecting to the host again." if failed else "Connect to this host's current region."
	)
	var focus_order: Array[Control] = [_address_edit]
	if can_connect:
		focus_order.append(_connect_button)
	focus_order.append(_cancel_button)
	trap_focus(focus_order)
	_address_edit.focus_neighbor_left = NodePath(".")
	_address_edit.focus_neighbor_right = NodePath(".")


static func is_valid_ipv4_address(address: String) -> bool:
	var octets := address.strip_edges().split(".", false)
	if octets.size() != 4:
		return false
	for octet in octets:
		if (octet.is_empty() or octet.length() > 3 or not octet.is_valid_int()
				or octet.contains("+") or octet.contains("-")):
			return false
		var value := octet.to_int()
		if value < 0 or value > 255:
			return false
	return true


func _submit_address() -> void:
	if _connect_button.disabled:
		return
	var address := _address_edit.text.strip_edges()
	if not is_valid_ipv4_address(address):
		set_connection_state(&"failed", &"invalid_address")
		_address_edit.grab_focus()
		_address_edit.select_all()
		return
	join_requested.emit(address)


func _on_address_submitted(_address: String) -> void:
	_submit_address()


func _status_for(state: StringName, reason: StringName) -> String:
	match state:
		&"connecting":
			return "Connecting to the host…"
		&"authenticating":
			return "Checking the host…"
		&"synchronizing":
			return "Syncing the host's region…"
		&"connected":
			return "Connected. Preparing the region…"
		&"reconnecting":
			return "Connection interrupted. Reconnecting…"
		&"failed":
			return _failure_message(reason)
		&"disconnected":
			if reason.is_empty():
				return "Enter the host’s local IP address."
			return _failure_message(reason)
	return "Enter the host’s local IP address."


func _failure_message(reason: StringName) -> String:
	match reason:
		&"invalid_address":
			return "Enter a valid IPv4 address, such as 192.168.1.24."
		&"host_unavailable", &"timeout":
			return "Could not reach that host. Check the IP and local network."
		&"host_private":
			return "The host's region is Private. Ask the host to allow guest joins before connecting."
		&"valley_full":
			return "The host's region already has a guest. Wait until they leave, then try again."
		&"authentication_failed":
			return "This host could not verify the connection."
		&"host_closed":
			return "The host closed the session. Enter its IP to reconnect."
		&"version_mismatch":
			return "Your game version does not match the host."
		&"snapshot_invalid":
			return "This host's region snapshot is not compatible with this game version."
		&"join_in_progress":
			return "A connection attempt is already active. Wait or cancel it first."
	return "Could not join this host. Check the address and try again."


func _make_label(value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", 18)
	body.add_child(label)
	return label
