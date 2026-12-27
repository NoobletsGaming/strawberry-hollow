extends Node
class_name HudInputHint
## Observes presentation input without consuming it or changing action bindings.

signal mode_changed
enum Mode { KEYBOARD, CONTROLLER, TOUCH }
const MenuTouchPointer := preload("res://ui/hud/menu_touch_pointer.gd")
const ControllerSetup := preload("res://settings/controller_setup.gd")
var mode := Mode.KEYBOARD


func _ready() -> void:
	if OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu"):
		mode = Mode.TOUCH
	var settings := get_node_or_null(^"/root/GameSettings")
	if settings != null:
		settings.setting_changed.connect(_on_setting_changed)


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	if key == &"controller_setup":
		mode_changed.emit()


func _input(event: InputEvent) -> void:
	var next := mode
	if (event is InputEventScreenTouch or event is InputEventScreenDrag) \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		next = Mode.TOUCH
	elif event is InputEventJoypadButton and event.pressed:
		next = Mode.CONTROLLER
	elif event is InputEventJoypadMotion and absf(event.axis_value) >= 0.55:
		next = Mode.CONTROLLER
	elif event is InputEventKey and event.pressed and not event.echo:
		next = Mode.KEYBOARD
	elif event is InputEventMouseButton and event.pressed \
			and event.device != InputEvent.DEVICE_ID_EMULATION \
			and not MenuTouchPointer.is_forwarded_event(event):
		next = Mode.KEYBOARD
	use(next)


## For input this does not watch itself, such as mouse movement.
func use(next: Mode) -> void:
	if next != mode:
		mode = next
		mode_changed.emit()


func for_device(keyboard: String, controller: String, touch: String) -> String:
	match mode:
		Mode.CONTROLLER:
			return pad_text(controller)
		Mode.TOUCH:
			return touch
	return keyboard


## Text naming standard gamepad buttons, with the names from the player's own controller setup.
func pad_text(text: String) -> String:
	var settings := get_node_or_null(^"/root/GameSettings") if is_inside_tree() else null
	return ControllerSetup.relabel(text, settings.current_controller_setup()) if settings != null else text


func caption(action: String, keyboard: String, controller: String) -> String:
	var binding := for_device(keyboard, controller, "")
	return action if binding.is_empty() else "%s · %s" % [action, binding]


func mapped_caption(caption_text: String, action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if mode == Mode.KEYBOARD and event is InputEventKey:
			var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
			return caption(caption_text, OS.get_keycode_string(key), "")
		if mode == Mode.CONTROLLER and event is InputEventJoypadButton:
			var button := _joy_button(event.button_index)
			return caption(caption_text, "", button)
	return caption_text


static func _joy_button(button: JoyButton) -> String:
	match button:
		JOY_BUTTON_A: return "South"
		JOY_BUTTON_B: return "East"
		JOY_BUTTON_X: return "West"
		JOY_BUTTON_Y: return "North"
		JOY_BUTTON_LEFT_SHOULDER: return "Left shoulder"
		JOY_BUTTON_RIGHT_SHOULDER: return "Right shoulder"
	return ""
