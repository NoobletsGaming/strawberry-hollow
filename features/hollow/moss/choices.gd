extends "res://features/hollow/dew_choices.gd"
## The corner of the page where we ask a favour. Keep jump on A while
## walking. Release on the same leaf to complete a touch or click.
signal chose(primary: bool)
var armed := false
var first := ""
var second := ""
var message := ""
var notes_above := false
var _opening: Node
var _down := {}
var _owner := ""
var _hit := &""
var _quiet := 0.0
var _appear := 0.0
var _serial := &""
var _single_left := false

func setup(opening: Node, mode: StringName) -> void:
	_opening = opening
	_mode = mode
	layer = 38
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sound.hide()

func clear() -> void:
	armed = false
	_quiet = 0.0
	_owner = ""
	_hit = &""
	_over = &""
	_shown = 0.0
	_appear = 0.0
	hide()

func ask(delta: float, identity: StringName, action: String, help: String, text: String,
		single_left := false) -> void:
	if _serial != identity or first != action or second != help or _single_left != single_left:
		clear()
		_serial = identity
		_single_left = single_left
		first = action
		second = help
		_layout()
	if message != text:
		message = text
		_paper.accessibility_name = message
	visible = not (first.is_empty() and second.is_empty() and message.is_empty())
	if not visible or _opening._is_paused():
		hide()
		return
	_appear += delta
	if not armed and (first != "" or second != ""):
		# Do not penalise a player for holding a virtual movement stick.
		_quiet = _quiet + delta if _down.is_empty() else 0.0
		armed = _quiet >= 0.19
	_shown = smoothstep(0.0, 0.22, _appear)
	if _mode == &"mouse":
		hover(_paper.get_local_mouse_position())
	_paper.queue_redraw()

func _layout() -> void:
	if not is_instance_valid(_sound):
		return
	super._layout()
	_sound.hide()
	_take.accessibility_name = first
	_back.accessibility_name = second
	_take.visible = not first.is_empty()
	_back.visible = not second.is_empty()
	var low := _paper.size.y - (121 if _mode == &"touch" else 93)
	# Grow toward the outside of the spread, leaving the central gutter
	# and touch-stick corners clear. Both targets follow the printed edges.
	var width := maxf(_measure(first, LEAF_TYPE), _measure(second, LEAF_TYPE)) + LEAF_MARGIN
	width = clampf(width, _take.size.x, maxf(_take.size.x, minf(330.0, (_paper.size.x - 68.0) * .5)))
	_take.size.x = width
	_back.size.x = width
	_take.position = Vector2(_paper.size.x * .5 - width - 9.0, low)
	_back.position = Vector2(_paper.size.x * .5 + 9.0, low)
	if first.is_empty() or second.is_empty():
		# The two-choice layout already reserves a safe slot on the left.
		if not _single_left:
			_take.position.x = (_paper.size.x - _take.size.x) * 0.5
		_back.position.x = _take.position.x

func _paint() -> void:
	if not is_instance_valid(_paper) or not visible:
		return
	if _take.visible:
		_leaf(_take.get_global_rect(), first, "E", "X", true, armed and _over == &"take")
	if _back.visible:
		_leaf(_back.get_global_rect(), second, "Q", "B", false, armed and _over == &"back")
	# Keep the boots clear, including the optional sound caption.
	if notes_above and not message.is_empty():
		var top := 48.0
		for line in message.split("\n"):
			_note(line, Vector2(_paper.size.x * 0.5, top), _shown)
			top += 46.0
	elif not message.is_empty():
		var pos := _paper.size.y - (158.0 if _take.visible or _back.visible else 52.0)
		if _mode == &"touch":
			pos -= 18.0
		_note(message, Vector2(_paper.size.x * 0.5, pos), _shown)

func _process(_delta: float) -> void:
	if visible and is_instance_valid(_opening) and _opening._is_paused():
		clear()

func _enter_tree() -> void:
	Input.joy_connection_changed.connect(_controller)


func _exit_tree() -> void:
	if Input.joy_connection_changed.is_connected(_controller):
		Input.joy_connection_changed.disconnect(_controller)


func _controller(device: int, connected: bool) -> void:
	# A removed pad may never send its release. Preserve the stick,
	# fingers and keys that still belong to a player.
	if not connected:
		for key: String in _down.keys():
			if key.begins_with("pad-%d-" % device):
				_down.erase(key)


func _notification(event: int) -> void:
	if event in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_PAUSED,
			NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		_down.clear()
		clear()

func _input(event: InputEvent) -> void:
	if not is_instance_valid(_opening) or _opening.phase != &"hollow" or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var id := ""
	var down := false
	var choice := &""
	var cancel := false
	var point := false
	var mode := _mode
	if event is InputEventKey:
		if event.echo:
			return
		var key: int = event.keycode if event.keycode != 0 else event.physical_keycode
		if key in [KEY_E, KEY_ENTER, KEY_KP_ENTER]:
			choice = &"take"
		elif key in [KEY_Q, KEY_BACKSPACE]:
			choice = &"back"
		else:
			return
		down = event.pressed
		id = "key-%s" % key
		mode = &"keys"
	elif event is InputEventJoypadButton:
		if event.button_index == JOY_BUTTON_X:
			choice = &"take"
		elif event.button_index == JOY_BUTTON_B:
			choice = &"back"
		else:
			return
		down = event.pressed
		id = "pad-%s-%s" % [event.device, event.button_index]
		mode = &"pad"
	elif event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		point = true
		cancel = event.canceled
		down = event.pressed and not cancel
		choice = target_at(event.position)
		if event is InputEventScreenTouch:
			id = "touch-%s" % event.index
			mode = &"touch"
		else:
			id = "mouse"
			mode = &"mouse"
	elif event is InputEventMouseMotion and event.relative.length_squared() > 0.1:
		if _mode != &"mouse" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_mode = &"mouse"
			_layout()
		return
	else:
		return
	if down and mode != _mode:
		_mode = mode
		_layout()
	var held := _down.has(id)
	if not down:
		_down.erase(id)
	elif not point or choice != &"":
		_down[id] = true
	if not visible or _opening._is_paused():
		return
	if (choice == &"take" and first.is_empty()) or (choice == &"back" and second.is_empty()):
		choice = &""
	if choice == &"" and _owner != id:
		return
	get_viewport().set_input_as_handled()
	if not armed:
		return
	if point:
		if down and not held and _owner.is_empty():
			_owner = id
			_hit = choice
		elif not down and id == _owner:
			_owner = ""
			if not cancel and choice == _hit:
				clear()
				chose.emit(choice == &"take")
	elif down and not held:
		clear()
		chose.emit(choice == &"take")
