extends RefCounted

## Android filters movement at the touch centroid by default. Symmetric pinch
## gestures need drag updates even when that centroid stays still.
const SCROLL_DEADZONE_SETTING := "input_devices/pointing/android/disable_scroll_deadzone"

var _active := false
var _configured_deadzone_disabled := false


func set_active(active: bool) -> void:
	if not OS.has_feature("android") or _active == active:
		return
	var android_runtime: Variant = Engine.get_singleton("AndroidRuntime")
	var java_class_wrapper: Variant = Engine.get_singleton("JavaClassWrapper")
	if android_runtime == null or java_class_wrapper == null:
		return
	var godot_class: Variant = java_class_wrapper.wrap("org.godotengine.godot.Godot")
	var godot_instance: Variant = godot_class.getInstance(android_runtime.getApplicationContext())
	if godot_instance == null:
		push_warning("Could not update the Android touch scroll deadzone: Godot instance unavailable.")
		return
	var input_handler: Variant = godot_instance.getGodotInputHandler()
	var activity: Variant = android_runtime.getActivity()
	if input_handler == null or activity == null:
		push_warning("Could not update the Android touch scroll deadzone: input handler unavailable.")
		return
	if active:
		_configured_deadzone_disabled = bool(ProjectSettings.get_setting(SCROLL_DEADZONE_SETTING, false))
	var disabled := active or _configured_deadzone_disabled
	var update_handler := func() -> void:
		input_handler.disableScrollDeadzone(disabled)
	var java_runnable: Variant = android_runtime.createRunnableFromGodotCallable(update_handler)
	activity.runOnUiThread(java_runnable)
	_active = active
