extends ChibiInput
## Routes the shared HUD's touch and modal controls to an Adaptive player.

var _player: ChibiPlayer
var _pickup: ChibiPickupAdapter
var _menu := false
var _suppressed := false
var _touch_jump := false
var _touch_slide := false
var _capture_on_desktop := true


func bind_player(player: ChibiPlayer, pickup: ChibiPickupAdapter) -> void:
	_player = player
	_capture_on_desktop = player.capture_pointer_on_ready
	_pickup = pickup
	_apply_controls()


func _ready() -> void:
	# The player samples its own input. This node only routes HUD requests.
	pass


func _input(_event: InputEvent) -> void:
	pass


func _unhandled_input(_event: InputEvent) -> void:
	pass


func set_menu_open(open: bool) -> void:
	_menu = open
	_apply_controls()


func is_menu_open() -> bool:
	return _menu


func set_gameplay_input_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	_apply_controls()


func set_touch_mode(enabled: bool) -> void:
	if not is_instance_valid(_player):
		return
	_player.capture_pointer_on_ready = _capture_on_desktop and not enabled
	if enabled:
		_player.release_pointer_for_touch()
	elif _player.capture_pointer_on_ready:
		_player.capture_pointer_for_desktop()


func clear_touch_input() -> void:
	_touch_jump = false
	_touch_slide = false
	if is_instance_valid(_player):
		_player.set_touch_move(Vector2.ZERO)
		_player.set_touch_actions(false, false)
		var stations := _player.get_node_or_null("StationInteractor") as ChibiStationInteractor
		if stations != null:
			stations.set_touch_perch_hold(false)


func set_touch_grip(pressed: bool) -> void:
	if not is_instance_valid(_player):
		return
	var stations := _player.get_node_or_null("StationInteractor") as ChibiStationInteractor
	if stations != null:
		stations.set_touch_perch_hold(pressed and not _menu and not _suppressed)


func has_touch_grip() -> bool:
	return is_instance_valid(_player) and _player.has_node("StationInteractor")


func set_touch_move(direction: Vector2) -> void:
	if is_instance_valid(_player):
		_player.set_touch_move(direction)


func add_touch_look(delta_px: Vector2) -> void:
	if is_instance_valid(_player):
		_player.look_by(delta_px)


func set_touch_jump(pressed: bool, _canceled: bool = false) -> void:
	_touch_jump = pressed
	_apply_actions()


func set_touch_slide(pressed: bool, _canceled: bool = false) -> void:
	_touch_slide = pressed
	_apply_actions()


func trigger_touch_pickup() -> void:
	if is_instance_valid(_pickup) and not _menu and not _suppressed:
		_pickup.try_pickup_nearest()


func cancel_touch_pickup() -> void:
	pass


func _apply_actions() -> void:
	if is_instance_valid(_player):
		_player.set_touch_actions(_touch_jump, _touch_slide)


func _apply_controls() -> void:
	if not is_instance_valid(_player):
		return
	var active := not (_menu or _suppressed)
	if not active:
		clear_touch_input()
	_player.set_controls_enabled(active)
	var settings := _player.get_node_or_null("/root/GameSettings")
	if active and settings != null:
		_player.set_camera_settings(float(settings.get("sensitivity")), bool(settings.get("invert_y")))
	if is_instance_valid(_pickup):
		_pickup.set_controls_enabled(active)
	var stations := _player.get_node_or_null("StationInteractor") as ChibiStationInteractor
	if stations != null:
		stations.set_controls_enabled(active)
