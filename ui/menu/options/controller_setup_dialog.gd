extends PaperDialog
## Asks for one controller action at a time, lets the player check the result,
## then saves it for that controller. Nothing is saved before the player confirms.

signal closed

enum Phase { INTRO, ASK, CHECK }

const SettingsStore := preload("res://settings/game_settings.gd")
const ControllerSetup := preload("res://settings/controller_setup.gd")
const ControllerPicture := preload("res://ui/menu/options/controller_picture.gd")
## How long a button is held to skip a step, or to save.
const HOLD_SECONDS := 1.0
const PUSHED := 0.75
const RESTING := 0.35
## Output, short name, prompt, and where it is on a standard controller.
const STEPS := [
	["lefty", "Move", "Push the left stick up", "The stick you want to move with"],
	["leftx", "Move", "Push the left stick right", "The same stick, after letting go"],
	["righty", "Look", "Push the right stick up", "The stick you want to look around with"],
	["rightx", "Look", "Push the right stick right", "The same stick, after letting go"],
	["a", "Jump", "Press the button for Jump", "Usually the bottom button. It also confirms in menus"],
	["b", "Slide / Roll", "Press the button for Slide / Roll", "Usually the right button. It also goes back in menus"],
	["x", "Pick Up", "Press the button for Pick Up", "Usually the left button"],
	["y", "Inventory", "Press the button for Inventory", "Usually the top button"],
	["leftstick", "Sprint", "Press the button for Sprint", "Usually clicking the left stick straight down"],
	["righttrigger", "Grip", "Press the button for Grip", "Usually the right trigger, the lower one at the back"],
	["dpup", "Map", "Press the button for Map", "Usually up on the D-pad"],
	["dpdown", "Journal", "Press the button for Journal", "Usually down on the D-pad"],
	["dpleft", "D-pad Left", "Press left on the D-pad", "Previous hotbar item"],
	["dpright", "D-pad Right", "Press right on the D-pad", "Next hotbar item"],
	["start", "Pause", "Press the button for Pause", "Usually the small button right of the middle"],
	["back", "Reset Chibi", "Press the button for Reset Chibi", "Usually the small button left of the middle"],
	["leftshoulder", "Left Shoulder", "Press the left shoulder button", "The upper one at the back. It turns items while arranging"],
	["rightshoulder", "Right Shoulder", "Press the right shoulder button", "The upper one at the back. It turns items while arranging"],
	["lefttrigger", "Left Trigger", "Press the left trigger", "The lower one at the back. It zooms while arranging"],
	["rightstick", "Right Stick Click", "Click the right stick straight down", "It looks from above while arranging"],
]

var settings: SettingsStore

var _phase := Phase.INTRO
var _device := -1
var _controller := ""
var _step := 0
var _buttons := {}
## Inputs held down now. A press only counts when nothing else is held.
var _held := {}
var _hold_input := ""
var _hold_time := 0.0
var _lights := {}

var _intro: Label
var _ask: HBoxContainer
var _picture: ControllerPicture
var _progress: Label
var _prompt: Label
var _place: Label
var _note: Label
var _check: VBoxContainer
var _check_note: Label
var _start: Button
var _standard: Button
var _skip: Button
var _previous: Button
var _save: Button
var _again: Button
var _close: Button


func _init() -> void:
	name = "ControllerSetup"
	dialog_title = "Controller Setup"
	preferred_width = 720.0
	focus_mode = FOCUS_ALL


func _ready() -> void:
	super._ready()
	_build_body()
	_standard = add_action("StandardButtonsButton", "Use Standard Buttons")
	_standard.pressed.connect(_use_standard)
	_start = add_action("StartSetupButton", "Start Setup")
	_start.pressed.connect(_begin)
	_skip = add_action("SkipStepButton", "Skip")
	_skip.pressed.connect(_next_step)
	_previous = add_action("PreviousStepButton", "Previous")
	_previous.pressed.connect(_previous_step)
	_again = add_action("StartOverButton", "Start Over")
	_again.pressed.connect(_begin)
	_save = add_action("SaveSetupButton", "Save")
	_save.pressed.connect(_save_setup)
	_close = add_action("CloseSetupButton", "")
	_close.pressed.connect(cancel)
	Input.joy_connection_changed.connect(_on_connection_changed)
	hide()


func _exit_tree() -> void:
	_stop_setup()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_held.clear()
		_hold_input = ""


func open() -> void:
	var devices := settings.connected_controllers()
	_use_device(-1 if devices.is_empty() else devices[0])
	show()
	_show_intro()


## Close, going back to the buttons from before the setup.
func cancel() -> void:
	_stop_setup()
	hide()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if _phase == Phase.INTRO:
		if event is InputEventJoypadButton and event.pressed and event.device != _device:
			_use_device(event.device)
			_show_intro()
		return
	# Menus must not react to the buttons being set up.
	get_viewport().set_input_as_handled()
	if event.device != _device:
		return
	if _phase == Phase.ASK:
		_hear(event)
	else:
		_light(event)


func _process(delta: float) -> void:
	if _hold_input.is_empty() or not is_visible_in_tree():
		return
	_hold_time += delta
	if _hold_time < HOLD_SECONDS:
		return
	_hold_input = ""
	if _phase == Phase.ASK:
		_next_step()
	elif _phase == Phase.CHECK:
		_save_setup()


func _use_device(device: int) -> void:
	_device = device
	_controller = settings.controller_id(device) if device >= 0 else ""


func _show_intro() -> void:
	_phase = Phase.INTRO
	var found := not _controller.is_empty()
	var saved := found and not settings.get_controller_setup(_controller).is_empty()
	if found:
		var controller_name := Input.get_joy_name(_device)
		_intro.text = "%s\n\nPress each button when asked, and the game will remember it for this controller. %s" % [
			controller_name if not controller_name.is_empty() else "Controller",
			"It is using your saved setup." if saved else "It is using the standard buttons."]
	else:
		_intro.text = "Connect a controller or turn it on to set it up."
	_start.disabled = not found
	_close.text = "Back to Options"
	var shown: Array[Control] = [_start, _close]
	if saved:
		shown.push_front(_standard)
	_show_phase(shown, _start if found else _close)


func _begin() -> void:
	settings.begin_controller_setup(_controller)
	_phase = Phase.ASK
	_buttons.clear()
	_held.clear()
	_show_step(0)


func _show_step(step: int) -> void:
	_step = step
	_buttons.erase(_output())
	_hold_input = ""
	_progress.text = "Step %d of %d" % [step + 1, STEPS.size()]
	_prompt.text = STEPS[step][2]
	_place.text = STEPS[step][3]
	_note.text = ""
	_picture.highlight(_output())
	_previous.disabled = step == 0
	_skip.disabled = _output() in ControllerSetup.REQUIRED
	_close.text = "Cancel"
	# The dialog itself holds focus, so a stray Enter does not skip a step.
	_show_phase([_previous, _skip, _close], self)


func _next_step() -> void:
	if _step + 1 < STEPS.size():
		_show_step(_step + 1)
	else:
		_show_check()


func _previous_step() -> void:
	_show_step(maxi(_step - 1, 0))


func _show_check() -> void:
	_phase = Phase.CHECK
	_hold_input = ""
	settings.try_controller_setup(_controller, _buttons)
	for light: ControlLight in _lights.values():
		light.clear()
	_check_note.text = "Try each one. Hold %s to save." % _step_name("start")
	_show_phase([_again, _save, _close], _save)


func _show_phase(shown: Array[Control], focus: Control) -> void:
	_intro.visible = _phase == Phase.INTRO
	_ask.visible = _phase == Phase.ASK
	_check.visible = _phase == Phase.CHECK
	var order: Array[Control] = []
	for button: Button in actions.get_children():
		button.visible = button in shown
		if button.visible and not button.disabled:
			order.append(button)
	trap_focus(order)
	focus_next = get_path_to(order[0])
	focus_previous = get_path_to(order[-1])
	for side in [&"focus_neighbor_left", &"focus_neighbor_right", &"focus_neighbor_top", &"focus_neighbor_bottom"]:
		set(side, focus_next)
	focus.grab_focus.call_deferred()
	_queue_layout()


func _hear(event: InputEvent) -> void:
	var input := ""
	var stick := false
	var down := false
	if event is InputEventJoypadButton:
		input = "b%d" % event.button_index
		down = event.pressed
	else:
		stick = event.axis <= JOY_AXIS_RIGHT_Y
		input = ("a%d" if stick else "+a%d") % event.axis
		var amount: float = absf(event.axis_value) if stick else event.axis_value
		if amount >= RESTING and amount < PUSHED:
			return
		down = amount >= PUSHED
	if not down:
		_held.erase(input)
		if _hold_input == input:
			_hold_input = ""
		return
	if _held.has(input):
		return
	var alone := _held.is_empty()
	_held[input] = true
	if not alone:
		_note.text = "Let go of everything, then try again."
		return
	if stick and (event.axis_value < 0.0) != _output().ends_with("y"):
		input += "~"
	_offer(input, stick)


func _offer(input: String, stick: bool) -> void:
	if ControllerSetup.STICKS.has(_output()) != stick:
		_note.text = "That moved a stick. If you pressed the D-pad, the controller is sending it as a stick." if stick \
			else "That was a button. Push the stick instead."
		return
	for output: String in _buttons:
		if ControllerSetup.source(_buttons[output]) == ControllerSetup.source(input):
			_note.text = "That is already used for %s. Try another." % _step_name(output)
			if not _skip.disabled and not stick:
				_note.text = "That is already used for %s. Try another, or hold it to skip this step." % _step_name(output)
				_hold_input = input
				_hold_time = 0.0
			return
	_buttons[_output()] = input
	_next_step()


func _light(event: InputEvent) -> void:
	var input := ""
	var down := false
	if event is InputEventJoypadButton:
		input = "b%d" % event.button_index
		down = event.pressed
	else:
		input = ("a%d" if event.axis <= JOY_AXIS_RIGHT_Y else "+a%d") % event.axis
		down = absf(event.axis_value) >= 0.5
	var output: Variant = ControllerSetup.STANDARD.find_key(input)
	if output == null:
		return
	(_lights[_light_key(output)] as ControlLight).set_input(input, down)
	if output == "start":
		if down:
			_hold_time = 0.0
		_hold_input = input if down else ""


func _save_setup() -> void:
	if not settings.save_controller_setup(_controller, _buttons):
		_check_note.text = "Your setup could not be saved. Try again."
		return
	_phase = Phase.INTRO
	hide()
	closed.emit()


func _use_standard() -> void:
	settings.save_controller_setup(_controller, {})
	_show_intro()


func _stop_setup() -> void:
	if _phase != Phase.INTRO:
		_phase = Phase.INTRO
		_hold_input = ""
		settings.end_controller_setup()


func _on_connection_changed(device: int, connected: bool) -> void:
	if not is_visible_in_tree():
		return
	if not connected and device == _device:
		_stop_setup()
	if _phase == Phase.INTRO:
		open()


func _output() -> String:
	return STEPS[_step][0]


func _step_name(output: String) -> String:
	for step: Array in STEPS:
		if step[0] == output:
			return step[1]
	return ""


## Both directions of a stick share one light.
func _light_key(output: String) -> String:
	return output.replace("lefty", "leftx").replace("righty", "rightx")


func _build_body() -> void:
	_intro = _text(body, 18)
	_ask = HBoxContainer.new()
	_ask.add_theme_constant_override(&"separation", 22)
	body.add_child(_ask)
	_picture = ControllerPicture.new()
	_picture.custom_minimum_size = Vector2(240, 160)
	_picture.size_flags_vertical = SIZE_SHRINK_CENTER
	_ask.add_child(_picture)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	words.add_theme_constant_override(&"separation", 6)
	_ask.add_child(words)
	_progress = _text(words, 15)
	_prompt = _text(words, 23)
	_place = _text(words, 16)
	_note = _text(words, 16)
	_note.name = "SetupNote"
	_note.accessibility_live = AccessibilityServer.LIVE_POLITE
	_note.add_theme_color_override(&"font_color", Color("#a03a5c"))
	# Room for two lines, so the dialog keeps its size as notes come and go.
	_note.custom_minimum_size.y = 50.0

	_check = VBoxContainer.new()
	_check.add_theme_constant_override(&"separation", 12)
	body.add_child(_check)
	_check_note = _text(_check, 18)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override(&"h_separation", 14)
	grid.add_theme_constant_override(&"v_separation", 4)
	_check.add_child(grid)
	for step: Array in STEPS:
		if _lights.has(_light_key(step[0])):
			continue
		var light := ControlLight.new(step[1])
		light.size_flags_horizontal = SIZE_EXPAND_FILL
		_lights[_light_key(step[0])] = light
		grid.add_child(light)


func _text(parent: Control, font_size: int) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


## One action on the check page: filled while pressed, ringed once tried.
class ControlLight extends Label:
	const INK := Color("#4f1939")
	const PLUM := Color("#795c9f")

	var pressed: Dictionary = {}
	var tried := false

	func _init(caption: String) -> void:
		text = caption
		add_theme_font_size_override(&"font_size", 17)
		var room := StyleBoxEmpty.new()
		room.content_margin_left = 26.0
		add_theme_stylebox_override(&"normal", room)

	func clear() -> void:
		pressed.clear()
		tried = false
		queue_redraw()

	func set_input(input: String, down: bool) -> void:
		if down:
			pressed[input] = true
			tried = true
		else:
			pressed.erase(input)
		queue_redraw()

	func _draw() -> void:
		var centre := Vector2(11.0, size.y * 0.5)
		if not pressed.is_empty():
			draw_circle(centre, 8.0, PLUM)
		elif tried:
			draw_circle(centre, 8.0, Color(PLUM, 0.35))
			draw_polyline(PackedVector2Array([centre + Vector2(-4, 0), centre + Vector2(-1, 3), centre + Vector2(5, -4)]), INK, 2.0, true)
		else:
			draw_arc(centre, 7.0, 0.0, TAU, 24, Color(INK, 0.45), 1.5, true)
