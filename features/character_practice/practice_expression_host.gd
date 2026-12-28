extends CanvasLayer
## Connects the shared expression picker to practice controls and pause state.

const Director := preload("res://features/runner/expressions/scripts/expression_director.gd")
const InputBridge := preload("res://features/character_adapters/chibi_hud_input.gd")
const Picker := preload("res://ui/emoji_picker.gd")
const SafeArea := preload("res://ui/layout/safe_area.gd")
const Circle := preload("res://ui/hud/touch_control_circle.gd")
const TouchPalette := preload("res://ui/hud/touch_hud_palette.gd")
const SYSTEM_BACK_INTERVAL := 0.2

var menu_open: bool:
	get:
		return is_instance_valid(_session) and bool(_session.call("is_game_paused"))

var _session: Node
var _controls: CharacterPracticeTouchControls
var _button: Button
## Drawn in place of the text button once the player has moved it.
var _circle: Circle
var _picker: Picker
var _picker_open := false
var _blocked := false
var _touch_index := -1
var _back_guard: Timer
var _owns_quit_policy := false
var _prior_quit_policy := true


func bind_session(session: Node, player: ChibiPlayer, controls: CharacterPracticeTouchControls) -> void:
	_session = session
	_controls = controls
	_back_guard = Timer.new()
	_back_guard.one_shot = true
	_back_guard.ignore_time_scale = true
	_back_guard.wait_time = SYSTEM_BACK_INTERVAL
	_back_guard.timeout.connect(_restore_quit_policy_if_idle)
	add_child(_back_guard)
	var director := player.chibi.get_node_or_null("ExpressionDirector")
	if director == null:
		director = Director.new()
		director.name = "ExpressionDirector"
		player.chibi.add_child(director)
	var input := InputBridge.new()
	input.name = "ExpressionInput"
	add_child(input)
	input.bind_player(player, null)
	_picker = Picker.new()
	_picker.name = "EmojiPicker"
	add_child(_picker)
	_picker.setup(player.chibi, self, input)
	_button = Button.new()
	_button.name = "ExpressionsTouch"
	_button.text = "Expressions"
	_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_button)
	_circle = Circle.new()
	_circle.symbol = "expressions"
	_circle.accent = TouchPalette.PEACH
	_circle.hit_padding = 0.0
	_button.add_child(_circle)
	_circle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout()
	if is_instance_valid(_controls):
		_controls.layout_changed.connect(_layout)
	get_viewport().size_changed.connect(_layout)
	SafeArea.watch(self, _layout)


func _layout() -> void:
	if not is_instance_valid(_button):
		return
	var moved := _controls.expressions_rect() if is_instance_valid(_controls) else Rect2()
	_circle.visible = moved.has_area()
	_button.flat = moved.has_area()
	_button.text = "" if moved.has_area() else "Expressions"
	_button.accessibility_name = "Expressions"
	if moved.has_area():
		_button.position = moved.position
		_button.size = moved.size
		return
	var bounds := SafeArea.view_bounds(get_viewport())
	var scale := clampf(minf(bounds.size.x / 520.0, bounds.size.y / 450.0), 0.55, 1.0)
	_button.size = Vector2(92.0, 42.0) * scale
	_button.position = Vector2(bounds.end.x - _button.size.x - 8.0 * scale, bounds.position.y + 104.0 * scale)


func _process(_delta: float) -> void:
	if is_instance_valid(_button):
		_button.visible = (OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")) \
			and not menu_open and not _picker_open and not is_gameplay_input_suppressed()


func _input(event: InputEvent) -> void:
	if is_gameplay_input_suppressed() or not is_instance_valid(_button) or not _button.visible:
		return
	var touch := event as InputEventScreenTouch
	if touch == null or touch.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if touch.pressed and _button_has_point(touch.position):
		_touch_index = touch.index
		get_viewport().set_input_as_handled()
	elif touch.index == _touch_index:
		_touch_index = -1
		if not touch.canceled and _button_has_point(touch.position):
			_picker.open_picker()
		get_viewport().set_input_as_handled()


func _button_has_point(point: Vector2) -> bool:
	return _circle.contains_point(point) if _circle.visible else _button.get_global_rect().has_point(point)


func is_picker_open() -> bool:
	return _picker_open


func set_expression_picker_open(open: bool) -> void:
	_picker_open = open
	if open and not _owns_quit_policy:
		_prior_quit_policy = get_tree().quit_on_go_back
		_owns_quit_policy = true
		get_tree().quit_on_go_back = false
	elif not open:
		_restore_quit_policy_if_idle()
	if is_instance_valid(_controls):
		var touch_layout := OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")
		_controls.set_touch_enabled(touch_layout and not open and not is_gameplay_input_suppressed())


## Reserve expression input while another surface owns the controls.
func set_gameplay_blocked(blocked: bool) -> void:
	_blocked = blocked
	if blocked:
		if is_instance_valid(_picker) and _picker.is_open():
			_picker.close_picker()
		if is_instance_valid(_button):
			_button.hide()


func handle_expression_system_back() -> bool:
	if not is_instance_valid(_picker) or not _picker.is_open():
		return false
	_back_guard.start()
	_picker.close_picker()
	return true


func is_system_back_guarded() -> bool:
	return is_instance_valid(_back_guard) and not _back_guard.is_stopped()


func _restore_quit_policy_if_idle() -> void:
	if _owns_quit_policy and not is_system_back_guarded() and not _picker_open:
		get_tree().quit_on_go_back = _prior_quit_policy
		_owns_quit_policy = false


func _exit_tree() -> void:
	if _owns_quit_policy and is_instance_valid(get_tree()):
		get_tree().quit_on_go_back = _prior_quit_policy
		_owns_quit_policy = false


func is_gameplay_input_suppressed() -> bool:
	if _blocked or menu_open:
		return true
	if not is_instance_valid(_session):
		return false
	var suppressed: Variant = _session.get("_lan_input_suppressed")
	return suppressed != null and bool(suppressed)


func uses_expression_touch_button() -> bool:
	return OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")


func _reset_touches() -> void:
	if is_instance_valid(_controls):
		_controls.call("_reset_touches")
