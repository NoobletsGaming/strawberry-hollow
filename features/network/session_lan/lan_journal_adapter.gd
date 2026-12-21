extends Node

## Presents the LAN session through the Adaptive journal. The course owns
## pausing and local controls; this adapter only forwards requests.
signal lan_hosting_requested(open: bool)
signal lan_change_region_requested
signal lan_transfer_response_requested(follow: bool)

const ReconnectDialog := preload("res://ui/hud/colony_reconnect_dialog.gd")
const TransferDialog := preload("res://ui/hud/lan_transfer_offer_dialog.gd")
const MainMenu := preload("res://ui/menu/scripts/main_menu.gd")
const MAIN_MENU_SCENE := "res://ui/menu/main_menu.tscn"

var _journal: Node
var _set_live: Callable
var _set_suppressed: Callable
var _reconnect: Control
var _transfer: Control
var _transfer_opened_menu := false
var _destination: StringName

var menu_open: bool:
	get:
		if not is_instance_valid(_journal):
			return false
		return bool(_journal.get("menu_open")) if _journal is CanvasLayer else (_journal as Control).is_visible_in_tree()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func bind(journal: Node, set_live: Callable, set_suppressed: Callable) -> void:
	_journal = journal
	_set_live = set_live
	_set_suppressed = set_suppressed
	_journal.connect("lan_hosting_requested", lan_hosting_requested.emit)
	_journal.connect("lan_change_region_requested", lan_change_region_requested.emit)
	_journal.connect("lan_transfer_response_requested", lan_transfer_response_requested.emit)


func set_colony_lan_details(details: Dictionary) -> void:
	if is_instance_valid(_journal):
		_journal.call("set_colony_lan_details", details)


func set_colony_lan_status(message: String) -> void:
	if is_instance_valid(_journal):
		_journal.call("set_colony_lan_status", message)


func set_level_map_companion_marker_provider(provider: Callable) -> void:
	if is_instance_valid(_journal) and _journal.has_method("set_companion_marker_provider"):
		_journal.call("set_companion_marker_provider", provider)


func set_lan_multiplayer_active(active: bool) -> void:
	if _set_live.is_valid():
		_set_live.call(active)


func set_gameplay_input_suppressed(suppressed: bool) -> void:
	if _set_suppressed.is_valid():
		_set_suppressed.call(suppressed)


func show_colony_reconnect(status: String, destination: StringName) -> void:
	_destination = destination
	set_gameplay_input_suppressed(true)
	if not is_instance_valid(_reconnect):
		_reconnect = ReconnectDialog.new()
		_reconnect.name = "ColonyReconnectDialog"
		add_child(_reconnect)
		_reconnect.connect("back_to_atlas_requested", _return_to_reconnect_atlas, CONNECT_DEFERRED)
	_reconnect.call("show_connection_status", status)


func update_colony_reconnect_status(status: String) -> void:
	if is_instance_valid(_reconnect):
		_reconnect.call("update_connection_status", status)


func hide_colony_reconnect() -> void:
	if is_instance_valid(_reconnect):
		_reconnect.hide()
		set_gameplay_input_suppressed(false)


func show_lan_transfer_offer(destination_name: String) -> void:
	# Normally the session's transfer overlay owns this prompt. Keep a
	# fallback for callers without a current scene.
	if not is_instance_valid(_transfer):
		_transfer = TransferDialog.new()
		add_child(_transfer)
		_transfer.connect("response_requested", _on_transfer_response)
	_transfer_opened_menu = not menu_open
	if _transfer_opened_menu:
		set_gameplay_input_suppressed(true)
	_transfer.call("present", destination_name)


func _on_transfer_response(follow: bool) -> void:
	if is_instance_valid(_transfer):
		_transfer.hide()
	lan_transfer_response_requested.emit(follow)
	if _transfer_opened_menu:
		_transfer_opened_menu = false
		set_gameplay_input_suppressed(false)


func _return_to_reconnect_atlas() -> void:
	return_to_atlas(_destination)


func return_to_atlas(destination: StringName, notice: String = "") -> void:
	var lan := get_node_or_null("/root/ColonyLan")
	if lan != null:
		lan.call("stop")
	MainMenu.request_atlas_return(destination, notice)
	get_tree().paused = false
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)


func _exit_tree() -> void:
	if _set_live.is_valid():
		_set_live.call(false)
