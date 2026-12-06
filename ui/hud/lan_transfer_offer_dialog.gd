extends PaperDialog
## Guest choice shown while the host moves to another playable region.

signal response_requested(follow: bool)

const CLOUD_BACKDROP_SCRIM_COLOR := Color("#27152740")

var _destination_label: Label
var _follow_button: Button
var _disconnect_button: Button
var _responded := false
var _compact_layout := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var window_size := DisplayServer.window_get_size()
	_compact_layout = OS.has_feature("mobile") or (window_size.y > 0 and window_size.y <= 520)
	preferred_width = 1160.0 if _compact_layout else 620.0
	scrim_color = CLOUD_BACKDROP_SCRIM_COLOR
	dialog_title = "Follow your host?"
	super._ready()
	var title_label := find_child("DialogTitle", true, false) as Label
	if _compact_layout and is_instance_valid(title_label):
		title_label.add_theme_font_size_override("font_size", 36)
	_destination_label = Label.new()
	_destination_label.name = "TransferDestinationLabel"
	_destination_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_destination_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_destination_label.custom_minimum_size.y = 108.0 if _compact_layout else 68.0
	_destination_label.add_theme_font_size_override("font_size", 28 if _compact_layout else 20)
	_destination_label.accessibility_name = "Region transfer destination"
	body.add_child(_destination_label)
	_follow_button = add_action("FollowButton", "Follow")
	_follow_button.custom_minimum_size = Vector2(300.0, 84.0) if _compact_layout else Vector2(180.0, 52.0)
	_follow_button.add_theme_font_size_override("font_size", 22 if _compact_layout else 18)
	_follow_button.accessibility_name = "Follow the host to this region"
	_follow_button.pressed.connect(_respond.bind(true))
	_disconnect_button = add_action("DisconnectButton", "Disconnect")
	_disconnect_button.custom_minimum_size = Vector2(300.0, 84.0) if _compact_layout else Vector2(180.0, 52.0)
	_disconnect_button.add_theme_font_size_override("font_size", 22 if _compact_layout else 18)
	_disconnect_button.accessibility_name = "Disconnect and return to the Atlas"
	_disconnect_button.pressed.connect(_respond.bind(false))
	trap_focus([_follow_button, _disconnect_button])
	hide()


func present(destination_name: String) -> void:
	_responded = false
	var safe_name := destination_name.strip_edges()
	if safe_name.is_empty():
		safe_name = "a new region"
	_destination_label.text = "Your host is heading to %s. Follow to arrive at its entry point, or disconnect and return to your Atlas." % safe_name
	_destination_label.accessibility_description = _destination_label.text
	show()
	focus_offer.call_deferred()


func focus_offer() -> void:
	if is_inside_tree() and is_instance_valid(_follow_button) \
			and _follow_button.is_inside_tree() and _follow_button.is_visible_in_tree():
		_follow_button.grab_focus()


func respond(follow: bool) -> void:
	_respond(follow)


func _respond(follow: bool) -> void:
	if _responded:
		return
	_responded = true
	hide()
	response_requested.emit(follow)
