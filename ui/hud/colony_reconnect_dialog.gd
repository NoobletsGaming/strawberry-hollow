extends PaperDialog

signal back_to_atlas_requested

var _status_label: Label
var _back_button: Button


func _ready() -> void:
	dialog_title = "Session connection interrupted"
	preferred_width = 610.0
	super._ready()
	_status_label = Label.new()
	_status_label.name = "ConnectionStatusLabel"
	_status_label.text = "Waiting for the host…"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size.y = 54.0
	_status_label.accessibility_name = "Guest connection status"
	body.add_child(_status_label)
	_back_button = add_action("BackToAtlasButton", "Return to Atlas")
	_back_button.custom_minimum_size = Vector2(230.0, 52.0)
	_back_button.accessibility_name = "Return to the Atlas"
	_back_button.accessibility_description = "Leave this guest session and return to your Atlas."
	_back_button.pressed.connect(back_to_atlas_requested.emit)
	trap_focus([_back_button])
	hide()


func show_connection_status(status: String) -> void:
	update_connection_status(status)
	show()
	call_deferred("focus_back_button")


func focus_back_button() -> void:
	if is_inside_tree() and is_visible_in_tree() and is_instance_valid(_back_button) \
			and _back_button.is_inside_tree() and _back_button.is_visible_in_tree():
		_back_button.grab_focus()


func update_connection_status(status: String) -> void:
	if _status_label == null:
		return
	var message := status.strip_edges()
	_status_label.text = message if not message.is_empty() else "Waiting for the host…"
	_status_label.accessibility_description = _status_label.text
