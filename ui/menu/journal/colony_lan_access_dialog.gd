extends PaperDialog

## The host confirmed Close LAN. A connected guest is asked to confirm first.
signal close_lan_requested
signal close_requested

var _details: Dictionary = {}
var _status_label: Label
var _close_lan_button: Button
var _confirming_close := false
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
	_close_lan_button = _make_action_button("CloseLanButton", "Close LAN")
	_close_lan_button.accessibility_name = "Close LAN"
	_close_lan_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close_lan_button.pressed.connect(_on_close_lan_pressed)
	body.add_child(_close_lan_button)
	_close_button = add_action("AccessDialogCloseButton", "Back to Journal")
	_close_button.custom_minimum_size = Vector2(220.0, 50.0)
	_close_button.pressed.connect(close_requested.emit)
	_render_details()
	hide()


func present(details: Dictionary) -> void:
	_details = details.duplicate(true)
	_confirming_close = false
	_render_details()
	show()
	call_deferred("focus_initial_control")


func focus_initial_control() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	var control := _copy_button if _copy_button.visible else _close_button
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
	var region_name := str(_details.get("region_name", "the current region")).strip_edges()
	if region_name.is_empty():
		region_name = "the current region"
	if not is_host or not _has_connected_guest():
		_confirming_close = false
	_close_lan_button.visible = is_host
	if _confirming_close:
		_close_lan_button.text = "End visit and close LAN"
		_close_lan_button.accessibility_description = \
			"Your guest returns to their Atlas and you keep playing solo."
	else:
		_close_lan_button.text = "Close LAN"
		_close_lan_button.accessibility_description = \
			"Stop hosting and keep playing %s solo." % region_name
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
	elif _confirming_close:
		_status_label.text = "Closing LAN ends your guest's visit and sends them back to their Atlas."
	else:
		var addresses: Array = _details.get("addresses", [])
		for value in addresses:
			var address := str(value).strip_edges()
			if not address.is_empty():
				_join_addresses.append(address)
		if not bool(_details.get("available", false)) or _join_addresses.is_empty():
			_status_label.text = "Open to LAN, but no local IPv4 address is available."
		else:
			_status_label.text = "Open to LAN · share one of these local IPv4 addresses with a friend."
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


func _has_connected_guest() -> bool:
	var players: Array = _details.get("players", [])
	for entry in players:
		if entry is Dictionary and not bool(entry.get("local", false)) \
				and bool(entry.get("connected", false)):
			return true
	return false


func _on_close_lan_pressed() -> void:
	if _has_connected_guest() and not _confirming_close:
		_confirming_close = true
		_render_details()
		_close_lan_button.grab_focus()
		return
	_confirming_close = false
	close_lan_requested.emit()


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
	if _address_selector.visible:
		focusable.append(_address_selector)
	if _copy_button.visible:
		focusable.append(_copy_button)
	if _close_lan_button.visible:
		focusable.append(_close_lan_button)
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
