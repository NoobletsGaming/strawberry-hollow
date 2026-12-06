extends PaperDialog

signal access_mode_requested(mode: StringName)
signal close_requested

var _details: Dictionary = {}
var _status_label: Label
var _mode_row: HBoxContainer
var _private_button: Button
var _public_button: Button
var _address_label: Label
var _address_selector: OptionButton
var _copy_button: Button
var _close_button: Button
var _join_addresses: Array[String] = []
var _join_address := ""


func _ready() -> void:
	dialog_title = "Session access"
	preferred_width = 680.0
	super._ready()
	_status_label = _label("AccessStatusLabel", 18)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size.y = 54.0
	body.add_child(_status_label)
	_mode_row = HBoxContainer.new()
	_mode_row.name = "AccessModeRow"
	_mode_row.add_theme_constant_override("separation", 10)
	body.add_child(_mode_row)
	_private_button = _make_action_button("PrivateAccessButton", "Private")
	_private_button.accessibility_name = "Private session access"
	_private_button.accessibility_description = "Close guest joins for this region."
	_private_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_row.add_child(_private_button)
	_private_button.pressed.connect(access_mode_requested.emit.bind(&"private"))
	_public_button = _make_action_button("PublicAccessButton", "Public")
	_public_button.accessibility_name = "Public session access"
	_public_button.accessibility_description = "Allow one guest to join this region over the local network."
	_public_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_row.add_child(_public_button)
	_public_button.pressed.connect(access_mode_requested.emit.bind(&"public"))
	var address_row := HBoxContainer.new()
	address_row.name = "AddressRow"
	address_row.add_theme_constant_override("separation", 10)
	body.add_child(address_row)
	_address_label = _label("JoinAddress", 18)
	_address_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	address_row.add_child(_address_label)
	_address_selector = OptionButton.new()
	_address_selector.name = "JoinAddressSelector"
	_address_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address_selector.custom_minimum_size.y = 46.0
	_address_selector.accessibility_name = "Local IPv4 address"
	_address_selector.accessibility_description = "Choose which local address to share."
	BUTTON_STYLE.apply(_address_selector, BUTTON_STYLE.Role.ACTION)
	address_row.add_child(_address_selector)
	_address_selector.item_selected.connect(_on_address_selected)
	_copy_button = _make_action_button("CopyAddressButton", "Copy IP")
	_copy_button.custom_minimum_size.x = 112.0
	_copy_button.pressed.connect(_copy_address)
	address_row.add_child(_copy_button)
	_close_button = add_action("AccessDialogCloseButton", "Back to Journal")
	_close_button.custom_minimum_size = Vector2(220.0, 50.0)
	_close_button.pressed.connect(close_requested.emit)
	_render_details()
	hide()


func present(details: Dictionary) -> void:
	_details = details.duplicate(true)
	_render_details()
	show()
	call_deferred("focus_initial_control")


func focus_initial_control() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	var control := _private_button if _mode_row.visible else _close_button
	if is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree():
		control.grab_focus()


func set_details(details: Dictionary) -> void:
	_details = details.duplicate(true)
	_render_details()


func _render_details() -> void:
	if _status_label == null:
		return
	var previous_address := _join_address
	var role := StringName(_details.get("role", &""))
	var is_host := role == &"host"
	var mode := StringName(_details.get("mode", &"private"))
	var region_name := str(_details.get("region_name", "the current region")).strip_edges()
	if region_name.is_empty():
		region_name = "the current region"
	_mode_row.visible = is_host
	_private_button.disabled = not is_host
	_public_button.disabled = not is_host
	BUTTON_STYLE.apply(_private_button, BUTTON_STYLE.Role.ACTION, mode == &"private")
	BUTTON_STYLE.apply(_public_button, BUTTON_STYLE.Role.ACTION, mode == &"public")
	_join_addresses.clear()
	_join_address = ""
	_address_selector.clear()
	_address_selector.hide()
	_address_label.hide()
	_copy_button.hide()
	_copy_button.text = "Copy IP"
	if role == &"guest":
		_status_label.text = "Connected as a guest to %s." % region_name
	elif not is_host:
		_status_label.text = "Session access is available to the host."
	elif mode == &"private":
		_status_label.text = "Private · joins are closed. Only the host can enter this region."
	else:
		var addresses: Array = _details.get("addresses", [])
		for value in addresses:
			var address := str(value).strip_edges()
			if not address.is_empty():
				_join_addresses.append(address)
		if not bool(_details.get("available", false)) or _join_addresses.is_empty():
			_status_label.text = "Public is selected, but no local IPv4 address is available."
		else:
			_status_label.text = "Public · share one of these local IPv4 addresses with a friend."
			var selected_index := _join_addresses.find(previous_address)
			if selected_index < 0:
				selected_index = 0
			_join_address = _join_addresses[selected_index]
			if _join_addresses.size() > 1:
				for address in _join_addresses:
					_address_selector.add_item(address)
				_address_selector.select(selected_index)
				_address_selector.show()
			else:
				_address_label.text = "Join by IP: %s" % _join_address
				_address_label.show()
			_copy_button.accessibility_description = "Copy the selected local session IP, %s." % _join_address
			_copy_button.show()
	_wire_focus()


func _on_address_selected(index: int) -> void:
	if index < 0 or index >= _join_addresses.size():
		return
	_join_address = _join_addresses[index]
	_copy_button.accessibility_description = "Copy the selected local session IP, %s." % _join_address


func _copy_address() -> void:
	if _join_address.is_empty():
		return
	DisplayServer.clipboard_set(_join_address)
	_copy_button.text = "Copied"
	_copy_button.accessibility_description = "Session IP copied to the clipboard."


func _wire_focus() -> void:
	var focusable: Array[Control] = []
	if _mode_row.visible:
		focusable.append(_private_button)
		focusable.append(_public_button)
	if _address_selector.visible:
		focusable.append(_address_selector)
	if _copy_button.visible:
		focusable.append(_copy_button)
	focusable.append(_close_button)
	trap_focus(focusable)


func _label(control_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = control_name
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _make_action_button(control_name: String, caption: String) -> Button:
	var button := Button.new()
	button.name = control_name
	button.text = caption
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.custom_minimum_size = Vector2(0.0, 46.0)
	button.add_theme_font_size_override("font_size", 18)
	BUTTON_STYLE.apply(button, BUTTON_STYLE.Role.ACTION)
	return button
