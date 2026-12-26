extends CanvasLayer

## Temporary, never merge: a "Test" button on the phone that switches each
## speed change, runs a fixed profile and copies the numbers. It reads its own
## taps, because the game turns touch-to-mouse off, and it stays the last child
## of the root so it sees them before the game does.

const TEST_BUILD := "test build 6"
const SAVED := "user://phone_test_results.txt"
const GYM := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const HOME := "res://levels/intro_home/intro_home.tscn"
## What Low is with every change on.
const NEW_LOW := {"clouds": true, "simple": true, "gentle": true, "scale": 0.6,
	"fill": true, "shadow": false, "tower": true, "body": true}
const OLD_LOW := {"clouds": false, "simple": false, "gentle": false, "scale": 0.7}
const SWITCHES := [["clouds", "Small clouds"], ["simple", "Simpler lighting"], ["gentle", "Gentler sky light"],
	["fill", "Fill light"], ["shadow", "Sun shadow"], ["tower", "Climb tower"], ["body", "Character"]]

var state := NEW_LOW.duplicate()
var results := ""
var buttons := {}
var open_button: Button
var panel: Panel
var message: Label
var readout: Label
var busy := false
var stop := false
var left_app := false
var was_paused := false
var settle := 0.7
var span := 2.5
var steady := 15.0
var copy_text := func(text: String) -> void: DisplayServer.clipboard_set(text)
var _vp: RID
var _frames: Array[float] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 125
	_vp = get_tree().root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	if FileAccess.file_exists(SAVED):
		results = FileAccess.get_file_as_string(SAVED)
	open_button = _button(self, "Test", Rect2(560, 6, 160, 50), _toggle_panel)
	message = _label(self, Rect2(330, 60, 620, 80), 20)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel = Panel.new()
	panel.position = Vector2(690, 64)
	panel.size = Vector2(570, 646)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.13, 0.11, 0.16, 0.93)
	back.set_corner_radius_all(16)
	panel.add_theme_stylebox_override("panel", back)
	panel.visible = false
	add_child(panel)
	readout = _label(panel, Rect2(20, 10, 530, 56), 19)
	var y := 72.0
	for i in SWITCHES.size():
		var key: String = SWITCHES[i][0]
		buttons[key] = _button(panel, "", Rect2(20 + (i % 2) * 270, y + int(i / 2.0) * 64, 260, 56), _flip.bind(key))
	buttons["scale"] = _button(panel, "", Rect2(290, y + 192, 260, 56), _next_scale)
	_button(panel, "All changes on", Rect2(20, y + 264, 260, 56), _use.bind(NEW_LOW))
	_button(panel, "All changes off", Rect2(290, y + 264, 260, 56), _use.bind(OLD_LOW))
	_button(panel, "Go to the Gym", Rect2(20, y + 336, 260, 56), _go.bind(GYM))
	_button(panel, "Go to the bedroom", Rect2(290, y + 336, 260, 56), _go.bind(HOME))
	_button(panel, "Run profile (about 3 minutes)", Rect2(20, y + 408, 530, 66), run_profile)
	_button(panel, "Copy results", Rect2(20, y + 484, 530, 66), _copy)
	get_tree().scene_changed.connect(func() -> void: apply.call_deferred())
	_label_buttons()
	apply.call_deferred()


func _process(delta: float) -> void:
	get_parent().move_child(self, -1)
	get_tree().root.move_child(get_parent(), -1)
	_frames.append(delta * 1000.0)
	if _frames.size() >= 30:
		readout.text = "Now: %.0f frames a second, graphics %.0f ms\nThe game is paused while this is open." % [
			30000.0 / _frames.reduce(func(a: float, b: float) -> float: return a + b),
			RenderingServer.viewport_get_measured_render_time_gpu(_vp)]
		_frames.clear()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		left_app = true


func _input(event: InputEvent) -> void:
	var press: bool = (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed
	if press:
		for button: Button in find_children("*", "Button", true, false):
			if button.is_visible_in_tree() and button.get_global_rect().has_point(event.position):
				get_viewport().set_input_as_handled()
				(button.get_meta(&"tap") as Callable).call()
				return
	if busy or (panel.visible and (event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse)):
		get_viewport().set_input_as_handled()


func _button(parent: Node, text: String, rect: Rect2, tap: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.position = rect.position
	button.size = rect.size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_theme_font_size_override("font_size", 20)
	button.set_meta(&"tap", tap)
	parent.add_child(button)
	return button


func _label(parent: Node, rect: Rect2, font_size: int) -> Label:
	var label := Label.new()
	label.position = rect.position
	label.size = rect.size
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	parent.add_child(label)
	return label


func _label_buttons() -> void:
	for entry: Array in SWITCHES:
		var on: bool = state[entry[0]]
		buttons[entry[0]].text = "%s: %s" % [entry[1], "on" if on else "off"]
		buttons[entry[0]].modulate = Color.WHITE if on else Color(1.0, 0.72, 0.6)
	buttons["scale"].text = "3D size: %d%%" % roundi(float(state.scale) * 100.0)


func _toggle_panel() -> void:
	if busy:
		stop = true
		message.text = "Stopping…"
		return
	panel.visible = not panel.visible
	panel.position.x = get_tree().root.get_visible_rect().size.x - panel.size.x - 20.0
	open_button.text = "Close" if panel.visible else "Test"
	message.text = ""
	if panel.visible:
		was_paused = get_tree().paused
		get_tree().paused = true
	else:
		get_tree().paused = was_paused


func _close() -> void:
	if panel.visible:
		_toggle_panel()


func _flip(key: String) -> void:
	state[key] = not state[key]
	apply()


func _next_scale() -> void:
	state.scale = {0.6: 0.5, 0.5: 0.7, 0.7: 0.6}[state.scale]
	apply()


func _use(values: Dictionary) -> void:
	state = NEW_LOW.merged(values, true)
	apply()


func _go(path: String) -> void:
	_close()
	get_tree().paused = false
	get_tree().change_scene_to_file(path)


func _copy() -> void:
	if results.is_empty():
		message.text = "Run the profile first."
		return
	copy_text.call(results)
	message.text = "Results copied. Paste them into the chat."


## Low graphics with the chosen changes. Works on whatever scene is open.
func apply() -> void:
	_label_buttons()
	var settings := get_node("/root/GameSettings")
	if settings.quality != 0:
		settings.quality = 0
		settings._apply_graphics()
	settings._simple_lighting.set_on(state.simple)
	get_tree().root.scaling_3d_scale = state.scale
	var scene := get_tree().current_scene
	if scene == null:
		return
	var sky := scene.get_node_or_null("WorldSky") as WorldSky
	if sky != null:
		sky.use_quality(0 if state.clouds else 2)
		if is_instance_valid(sky.world_environment) and sky.world_environment.environment.sky != null:
			sky.world_environment.environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL if state.gentle \
				else Sky.PROCESS_MODE_REALTIME
		if is_instance_valid(sky.fill_light):
			sky.fill_light.visible = state.fill
		if is_instance_valid(sky.sun_light):
			sky.sun_light.shadow_enabled = state.shadow
	for pair: Array in [["ClimbTower", "tower"], ["ChibiPlayer", "body"], ["Player", "body"]]:
		var node := scene.get_node_or_null(NodePath(pair[0])) as Node3D
		if node != null:
			node.visible = state[pair[1]]


func run_profile() -> void:
	if busy:
		return
	_close()
	busy = true
	stop = false
	left_app = false
	open_button.text = "Stop"
	get_tree().paused = false
	DisplayServer.screen_set_keep_on(true)
	results = ""
	_say("Strawberry Hollow phone test, %s" % TEST_BUILD)
	_say("%s, %s, %s %s, window %s, screen %.0f Hz, %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name(),
		OS.get_name(), OS.get_version(), get_tree().root.size, DisplayServer.screen_get_refresh_rate(), Time.get_datetime_string_from_system()])
	var began := Time.get_ticks_msec()
	for place: Array in [["Gym", GYM], ["Bedroom", HOME]]:
		if stop:
			break
		await _profile_place(place[0], place[1])
	_say("%s after %d s%s" % ["STOPPED" if stop else "DONE", (Time.get_ticks_msec() - began) / 1000,
		", the app was left during the run" if left_app else ""])
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	_use(NEW_LOW)
	busy = false
	open_button.text = "Test"
	if stop:
		message.text = "Stopped."
	else:
		_toggle_panel()
		message.text = "Finished. Tap Copy results."


func _profile_place(title: String, path: String) -> void:
	message.text = "Opening the %s" % title
	_use(NEW_LOW)
	var began := Time.get_ticks_msec()
	get_tree().change_scene_to_file(path)
	await get_tree().scene_changed
	_say("\n%s, opened in %.1f s" % [title, (Time.get_ticks_msec() - began) / 1000.0])
	_say("case | frame ms | slow frame ms | GPU ms | render CPU ms | draws | triangles")
	await get_tree().create_timer(8.0).timeout
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var cases: Array = [["all changes off", OLD_LOW], ["small clouds", OLD_LOW.merged({"clouds": true}, true)],
		["+ simpler lighting", OLD_LOW.merged({"clouds": true, "simple": true}, true)],
		["+ gentler sky", {"scale": 0.7}], ["all changes on (60%)", {}], ["50% size", {"scale": 0.5}],
		["no fill light", {"fill": false}], ["sun shadow", {"shadow": true}], ["no tower", {"tower": false}],
		["no character", {"body": false}], ["all changes on again", {}]]
	if title != "Gym":
		cases = cases.filter(func(c: Array) -> bool: return not c[0] in ["no fill light", "no tower"])
	for i in cases.size():
		if stop:
			return
		message.text = "%s, %d of %d: %s\nKeep this app open. Tap Stop to end early." % [title, i + 1, cases.size() + 1, cases[i][0]]
		_use(cases[i][1])
		_say(await _measure(cases[i][0], span))
		if cases[i][0] == "all changes on (60%)":
			_say("  " + _passes())
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	message.text = "%s, %d of %d: steady run\nKeep this app open. Tap Stop to end early." % [title, cases.size() + 1, cases.size() + 1]
	_say(await _measure("steady run, as played", steady))


func _measure(title: String, seconds: float) -> String:
	await get_tree().create_timer(settle).timeout
	var frame: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var last := Time.get_ticks_usec()
	var end := last + int(seconds * 1e6)
	while (last < end or frame.size() < 8) and not stop:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_vp))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu())
	return "%s | %.1f | %.1f | %.1f | %.1f | %d | %d" % [title, _at(frame, 0.5), _at(frame, 0.95), _at(gpu, 0.5), _at(cpu, 0.5),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)]


func _at(values: Array[float], part: float) -> float:
	if values.is_empty():
		return 0.0
	values.sort()
	return values[mini(int(values.size() * part), values.size() - 1)]


func _passes() -> String:
	var device := RenderingServer.get_rendering_device()
	if device == null:
		return "passes: not available"
	var parts: PackedStringArray = []
	for i in device.get_captured_timestamps_count() - 1:
		var ms := (device.get_captured_timestamp_gpu_time(i + 1) - device.get_captured_timestamp_gpu_time(i)) / 1e6
		if ms > 0.15:
			parts.append("%s %.1f" % [device.get_captured_timestamp_name(i), ms])
	return "passes: " + ", ".join(parts)


func _say(line: String) -> void:
	print("PT ", line)
	results += line + "\n"
	var file := FileAccess.open(SAVED, FileAccess.WRITE)
	file.store_string(results)
