extends "res://tests/sandboxed_test.gd"

## Arranging the intro home with gamepad events only, from the sign and back.
## The events are simulated; a real controller is checked by hand.
## Run windowed with `-- --capture <dir>` to also save screenshots.

const LEVEL := "res://levels/intro_home/intro_home.tscn"

var _failures: Array[String] = []
var _capture_dir := ""
var _level: Node3D
var _layout: BuildLayout
var _builder: Builder
var _view: BuildView
var _sign: ArrangeSign
var _desk := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--capture"):
		_capture_dir = args[args.find("--capture") + 1]
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _run() -> void:
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	_level.set("save_path", "")
	root.add_child(_level)
	current_scene = _level
	await _frames(30)
	_layout = _level.get("layout")
	_builder = _level.get("builder")
	_view = _level.get("build_view")
	_sign = _level.get("arrange_sign")
	_desk = _layout.ids()[0]
	await _enter_from_the_sign()
	await _every_button_is_reachable()
	await _place_a_book()
	await _edit_the_book()
	await _camera()
	await _keep_placing()
	await _leave()
	_level.free()
	if _failures.is_empty():
		print("PASS building controller")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _enter_from_the_sign() -> void:
	var player := _level.get("player") as ChibiPlayer
	var at := _sign.global_position + _sign.pad_offset
	if player != null:
		player.travel_to(Transform3D(Basis.IDENTITY, at))
	else:
		(_level.get("player") as ChibiPlayer).chibi.global_position = at
	await _frames(20)
	_expect(_sign.is_in_range(), "Chibi stands at the sign.")
	await _press(JOY_BUTTON_X)
	await _frames(40)
	_expect(_view.is_settled(), "West at the sign starts arranging.")
	_expect(_view.using_pad(), "The view knows a gamepad is in use.")
	_expect((_view.find_child("HandCursor", true, false) as Control).visible, "The hand cursor shows.")
	_expect(_strip().begins_with("South picks things up"), "Hints name gamepad buttons: %s" % _strip())
	var settings := root.get_node("GameSettings")
	settings.controller_ids_override = {0: "swapped-pad"} as Dictionary[int, String]
	settings.save_controller_setup("swapped-pad", {"a": "b1", "b": "b0", "start": "b6"})
	await _frames(4)
	_expect(_strip().begins_with("East picks things up"), "Hints follow a controller setup: %s" % _strip())
	settings.save_controller_setup("swapped-pad", {})
	settings.controller_ids_override.clear()
	await _frames(4)
	_expect(_strip().begins_with("South picks things up"), "Hints return with the standard buttons: %s" % _strip())
	await _press(JOY_BUTTON_START)
	_expect(_view.help_open(), "Menu opens the controls card.")
	await _shot("20-pad-controls")
	await _press(JOY_BUTTON_B)
	_expect(not _view.help_open() and _view.active, "East closes the card, not the view.")


func _every_button_is_reachable() -> void:
	await _press(JOY_BUTTON_Y)
	_expect(_view.browsing(), "North with empty hands steps into the bar.")
	await _shot("21-pad-catalogue")
	var start := _focused()
	var seen: Array[Control] = [start]
	var index := 0
	while index < seen.size():
		for way: JoyButton in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
			seen[index].focus_mode = Control.FOCUS_ALL
			_view.get_node("Pad").call("_focus", seen[index])
			await _press(way)
			_expect(_focused() != null, "A button stays focused after %d from %s (bar open: %s, pad: %s)." % [
					way, seen[index].name, _view.browsing(), _view.using_pad()])
			if _focused() != null and not seen.has(_focused()):
				seen.append(_focused())
		index += 1
	var missed := _view.bar_buttons().filter(func(each: Button) -> bool: return not seen.has(each))
	_expect(missed.is_empty(), "The D-pad reaches every button, missed %s." % [missed.map(
			func(each: Button) -> String: return String(each.name))])
	await _press(JOY_BUTTON_B)
	_expect(not _view.browsing() and _view.active, "East leaves the bar, not the view.")


func _place_a_book() -> void:
	await _press(JOY_BUTTON_Y)
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	_expect(String(_focused().name) == "ClothBook", "The next tab starts on the book, got %s." % _focused().name)
	await _press(JOY_BUTTON_A)
	_expect(_builder.holding() and not _view.browsing(), "South takes a book and returns to the room.")
	await _drive_to(Vector3(1.25, 0.7, -3.95))
	_expect(_builder.reason.is_empty(), "Book fits on the desk: %s" % _builder.reason)
	await _shot("22-pad-holding")
	await _press(JOY_BUTTON_A)
	_expect(not _builder.holding() and _layout.ids().size() == 2, "South sets the book down.")
	_expect(_layout.item(_newest()).owner == _desk, "The book rests on the desk.")


func _edit_the_book() -> void:
	var book := _newest()
	var top := _layout.world_of(book).origin + Vector3.UP * 0.035
	await _drive_to(top)
	_expect(_builder.hovered == book, "The book under the cursor highlights.")

	await _press(JOY_BUTTON_X)
	_expect(_builder.holding() and _builder.held.id == 0, "West copies with empty hands.")
	await _press(JOY_BUTTON_B)
	_expect(not _builder.holding() and _layout.ids().size() == 2, "East drops the copy.")

	await _press(JOY_BUTTON_A)
	_expect(_builder.holding() and _builder.held.id == book, "South picks the book up.")
	var finish: StringName = _builder.held.finish
	await _press(JOY_BUTTON_Y)
	_expect(_builder.held.finish != finish and not _view.browsing(), "North changes colour while holding.")
	await _press(JOY_BUTTON_RIGHT_SHOULDER)
	var step: float = _builder.held.yaw
	_expect(not is_zero_approx(step), "A shoulder turns the held book.")
	var grid: int = _builder.held.grid
	await _press(JOY_BUTTON_LEFT_STICK)
	_expect(_builder.held.grid != grid, "Clicking the left stick switches the grid.")
	await _press(JOY_BUTTON_LEFT_STICK)
	await _press(JOY_BUTTON_A)
	_expect(not _builder.holding() and is_equal_approx(_layout.item(book).yaw, step), "The turn is kept.")

	await _drive_to(_layout.world_of(book).origin + Vector3.UP * 0.035)
	await _press(JOY_BUTTON_A)
	await _press(JOY_BUTTON_X)
	_expect(not _builder.holding() and _layout.ids().size() == 1, "West removes what is held.")
	await _press(JOY_BUTTON_DPAD_LEFT)
	_expect(_layout.ids().size() == 2, "D-pad left undoes the removal.")
	await _press(JOY_BUTTON_DPAD_RIGHT)
	_expect(_layout.ids().size() == 1, "D-pad right redoes it.")


func _camera() -> void:
	var yaw := _view.yaw
	await _hold(JOY_AXIS_RIGHT_X, 1.0, 20)
	_expect(not is_equal_approx(_view.yaw, yaw), "The right stick turns the view.")
	var size := _view.view_size
	await _hold(JOY_AXIS_TRIGGER_RIGHT, 1.0, 20)
	_expect(_view.view_size < size, "The right trigger zooms in.")
	size = _view.view_size
	await _hold(JOY_AXIS_TRIGGER_LEFT, 1.0, 20)
	_expect(_view.view_size > size, "The left trigger zooms out.")
	yaw = _view.yaw
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	_expect(is_equal_approx(absf(angle_difference(yaw, _view.yaw)), BuildView.KEY_TURN),
			"A shoulder turns the view 45° with empty hands.")
	var walls := _view.walls
	await _press(JOY_BUTTON_DPAD_UP)
	_expect(_view.walls == mini(walls + 1, BuildView.Walls.UP), "D-pad up raises the walls.")
	await _press(JOY_BUTTON_DPAD_DOWN)
	var pitch := _view.pitch
	await _press(JOY_BUTTON_RIGHT_STICK)
	_expect(is_equal_approx(_view.pitch, BuildView.TOP_PITCH), "Right stick click looks straight down.")
	await _press(JOY_BUTTON_RIGHT_STICK)
	_expect(is_equal_approx(_view.pitch, pitch), "And back again.")

	var focus := _view.focus
	await _hold(JOY_AXIS_LEFT_X, 0.1, 20)
	_expect(_view.focus == focus, "A slightly off-centre stick does nothing.")
	await _hold(JOY_AXIS_LEFT_X, -1.0, 90)
	_expect(not _view.focus.is_equal_approx(focus), "The view follows the cursor at the edge.")
	var screen := root.get_visible_rect().size
	_expect(_view.pad_cursor().x > screen.y * BuildPad.EDGE - 2.0, "The cursor stops short of the edge.")


func _keep_placing() -> void:
	var keep := _builder.ui().get_node("KeepPlacing") as Button
	await _press(JOY_BUTTON_Y)
	_view.get_node("Pad").call("_focus", keep)
	await _press(JOY_BUTTON_A)
	_expect(_builder.keep_placing and keep.button_pressed, "The toggle turns keep placing on.")
	await _press(JOY_BUTTON_B)
	await _press(JOY_BUTTON_Y)
	await _press(JOY_BUTTON_A)
	_expect(_builder.holding(), "A card is in hand: %s" % _builder.held)
	var before := _layout.ids().size()
	await _drive_to(Vector3(1.25, 0.7, -3.95))
	await _press(JOY_BUTTON_A)
	_expect(_layout.ids().size() == before + 1 and _builder.holding(),
			"Placing leaves another in hand: %s" % _builder.reason)
	await _shot("23-pad-keep-placing")
	await _press(JOY_BUTTON_B)
	_builder.keep_placing = false


func _leave() -> void:
	await _press(JOY_BUTTON_B)
	await _frames(40)
	_expect(not _view.active, "East with empty hands finishes.")
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(20, 0)
	_view.enter()
	await _frames(40)
	motion.relative = Vector2(400, 0)
	await _press(JOY_BUTTON_DPAD_DOWN)
	root.push_input(motion, true)
	await _frames(4)
	_expect(_view.using_pad(), "One cursor jump does not take over from the gamepad.")
	for step in 4:
		root.push_input(motion, true)
	await _frames(4)
	_expect(not _view.using_pad(), "Moving the mouse hands control back to it.")
	_expect(_strip().begins_with("Click"), "Hints return to the mouse: %s" % _strip())
	_view.leave()
	await _frames(40)


## Steer the cursor with the left stick until it is over a point in the world.
func _drive_to(point: Vector3) -> void:
	for frame in 600:
		var off := root.get_camera_3d().unproject_position(point) - _view.pad_cursor()
		if off.length() < 3.0:
			break
		var push := BuildPad.DEADZONE + (1.0 - BuildPad.DEADZONE) * sqrt(minf(off.length() / 90.0, 1.0))
		_axis(JOY_AXIS_LEFT_X, off.normalized().x * push)
		_axis(JOY_AXIS_LEFT_Y, off.normalized().y * push)
		await _frames(1)
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	await _frames(8)
	var left := root.get_camera_3d().unproject_position(point).distance_to(_view.pad_cursor())
	_expect(left < 6.0, "The cursor reached %s, %.0f px short." % [point, left])


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	root.push_input(event, true)


func _hold(axis: JoyAxis, value: float, frames: int) -> void:
	_axis(axis, value)
	await _frames(frames)
	_axis(axis, 0.0)
	await _frames(20)


func _press(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await _frames(4)


func _focused() -> Control:
	return root.gui_get_focus_owner()


func _strip() -> String:
	return (_builder.ui().get_node("Strip") as Label).text


func _newest() -> int:
	return _layout.ids()[-1]


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame


func _shot(shot_name: String) -> void:
	if _capture_dir.is_empty():
		return
	await _frames(20)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_capture_dir.path_join(shot_name + ".png"))
