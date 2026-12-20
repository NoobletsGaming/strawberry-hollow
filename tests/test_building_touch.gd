extends "res://tests/sandboxed_test.gd"

## Arranging the intro home with touch events only, from the sign and back.
## The events are simulated; a real phone is checked by hand.
## Run with `-- --mobile-menu` to include the on-foot touch controls, and
## windowed with `--capture <dir>` to also save screenshots.

const LEVEL := "res://levels/intro_home/intro_home.tscn"
const DESK_SPOT := Vector3(1.25, 0.7, -3.95)

var _failures: Array[String] = []
var _capture_dir := ""
var _level: Node3D
var _layout: BuildLayout
var _builder: Builder
var _view: BuildView
var _sign: ArrangeSign
var _desk := 0
var _at: Dictionary[int, Vector2] = {}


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
	await _place_a_book()
	await _edit_the_book()
	await _move_the_view()
	await _back_and_leave()
	_level.free()
	if _failures.is_empty():
		print("PASS building touch")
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
		(_level.get("runner") as ParkourController).global_position = at
	await _frames(20)
	_expect(_sign.is_in_range(), "Chibi stands at the sign.")
	var prompt := _sign.find_children("*", "PanelContainer", true, false)[0] as Control
	await _shot("30-touch-sign")
	await _tap(prompt.get_global_rect().get_center())
	await _frames(40)
	_expect(_view.is_settled(), "Tapping the prompt starts arranging.")
	_expect(_view.using_touch(), "The view knows it is being touched.")
	_expect(_strip().begins_with("Tap something"), "Hints speak of tapping: %s" % _strip())
	await _tap_button("Controls")
	_expect(_view.help_open(), "The Controls button answers a finger.")
	await _shot("31-touch-controls")
	await _tap_button("Controls")


func _place_a_book() -> void:
	await _tap_button("TabSmall")
	await _tap_button("ClothBook")
	_expect(_builder.holding(), "Tapping a card brings out a book.")
	_expect(_action("Place").is_visible_in_tree(), "Place and the other buttons appear.")
	var screen := root.get_visible_rect().size
	_expect(_builder.pointer().distance_to(Vector2(screen.x, screen.y - BuildView.BAR_HEIGHT) * 0.5) < 2.0,
			"The new book starts mid-floor.")
	await _drag(_builder.pointer(), _screen(DESK_SPOT))
	_expect(_builder.reason.is_empty(), "Dragged onto the desk it fits: %s" % _builder.reason)
	_expect(_layout.ids().size() == 1, "Lifting the finger does not set it down.")
	await _shot("32-touch-holding")
	await _tap_button("Place")
	_expect(not _builder.holding() and _layout.ids().size() == 2, "Place sets the book down.")
	_expect(_layout.item(_newest()).owner == _desk, "The book rests on the desk.")


func _edit_the_book() -> void:
	var book := _newest()
	await _tap(_book_screen(book))
	_expect(_builder.holding() and _builder.held.id == book, "Tapping the book picks it up.")
	await _tap_button("TurnRight")
	var turned: float = _builder.held.yaw
	_expect(not is_zero_approx(turned), "Turn right turns it.")
	var elsewhere := _screen(Vector3(1.9, 0.7, -3.95))
	await _tap(elsewhere)
	_expect(_builder.holding() and _builder.pointer().distance_to(elsewhere) < 2.0,
			"A tap moves what is held, without setting it down.")
	await _tap_button("Place")
	_expect(not _builder.holding() and is_equal_approx(_layout.item(book).yaw, turned),
			"Place keeps the turn: %s" % _builder.reason)

	# A drag on a book not yet held picks it up and carries it.
	var was := _layout.world_of(book).origin
	await _drag(_book_screen(book), _screen(DESK_SPOT + Vector3(0.0, 0.035, 0.0)))
	_expect(_builder.holding() and _builder.held.id == book, "Dragging the book picks it up.")
	await _tap_button("Place")
	_expect(_layout.world_of(book).origin.distance_to(was) > 0.4, "And moves it.")

	await _tap(_book_screen(book))
	var finishes := _builder.ui().get_node("Swatches").get_children()
	var finish: StringName = _builder.held.finish
	await _tap((finishes[1] as Button).get_global_rect().get_center())
	_expect(_layout.item(book).finish != finish, "A colour button recolours it.")

	await _tap(_book_screen(book))
	await _tap_button("Copy")
	_expect(_builder.holding() and _builder.held.id == 0, "Copy hands over a new one.")
	await _tap_button("Cancel")
	_expect(not _builder.holding() and _layout.ids().size() == 2, "Cancel drops it.")

	await _tap(_book_screen(book))
	await _tap_button("Remove")
	_expect(_layout.ids().size() == 1, "Remove takes the book away.")
	await _tap_button("Undo")
	_expect(_layout.ids().size() == 2, "Undo brings it back.")

	await _tap_button("KeepPlacing")
	_expect(_builder.keep_placing, "Keep placing answers a finger.")
	await _tap_button("ClothBook")
	await _drag(_builder.pointer(), _screen(Vector3(2.0, 0.7, -3.95)))
	await _tap_button("Place")
	_expect(_layout.ids().size() == 3 and _builder.holding(), "Another book stays in hand: %s" % _builder.reason)
	await _tap_button("Cancel")
	await _tap_button("KeepPlacing")


func _move_the_view() -> void:
	var grass := Vector2(300, 200)
	var focus := _view.focus
	await _drag(grass, grass + Vector2(120, 40))
	_expect(not _view.focus.is_equal_approx(focus), "One finger on empty space moves the view.")

	await _tap_button("ClothBook")
	await _drag(_builder.pointer(), _screen(DESK_SPOT))
	var spot: Vector2 = _builder.placement.at
	focus = _view.focus
	await _drag(grass, grass + Vector2(-90, -30))
	await _frames(10)
	_expect(not _view.focus.is_equal_approx(focus), "The view moves while holding.")
	_expect((_builder.placement.get("at", Vector2.INF) as Vector2).distance_to(spot) < 0.05,
			"The held book stays on its spot as the view moves.")

	var size := _view.view_size
	await _two(Vector2(560, 250), Vector2(720, 250), Vector2(460, 250), Vector2(820, 250))
	_expect(_view.view_size < size, "Spreading two fingers zooms in.")
	size = _view.view_size
	await _two(Vector2(460, 250), Vector2(820, 250), Vector2(560, 250), Vector2(720, 250))
	_expect(_view.view_size > size, "Pinching zooms out.")
	var yaw := _view.yaw
	await _two(Vector2(540, 250), Vector2(740, 250), Vector2(640, 150), Vector2(640, 350))
	_expect(absf(angle_difference(yaw, _view.yaw)) > 0.5, "Twisting two fingers turns the view.")
	var pitch := _view.pitch
	await _two(Vector2(540, 300), Vector2(740, 300), Vector2(540, 200), Vector2(740, 200))
	_expect(not is_equal_approx(pitch, _view.pitch), "Sliding two fingers tilts.")
	_expect(_builder.holding() and _layout.ids().size() == 3, "Gestures leave the held item alone.")
	await _tap_button("Cancel")


func _back_and_leave() -> void:
	var book := _newest()
	var emulated := InputEventScreenTouch.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.position = _book_screen(book)
	for pressed: bool in [true, false]:
		emulated.pressed = pressed
		root.push_input(emulated, true)
		await process_frame
	_expect(not _builder.holding(), "A touch made from a mouse click is ignored.")

	await _tap_button("ClothBook")
	_view.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_expect(not _builder.holding() and _view.active, "A phone's Back puts the item back first.")
	await _tap_button("Done")
	await _frames(40)
	_expect(not _view.active, "Done finishes.")


func _book_screen(book: int) -> Vector2:
	return _screen(_layout.world_of(book).origin + Vector3.UP * 0.035)


func _screen(point: Vector3) -> Vector2:
	return root.get_camera_3d().unproject_position(point)


func _action(button_name: String) -> Button:
	return _builder.ui().get_node("TouchActions/" + button_name) as Button


func _tap_button(button_name: String) -> void:
	for button in _view.bar_buttons():
		if String(button.name) == button_name:
			await _tap(button.get_global_rect().get_center())
			return
	_expect(false, "No button called %s is showing." % button_name)


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	_at[index] = at
	root.push_input(event, true)
	await process_frame


func _slide(index: int, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = to
	event.relative = to - _at[index]
	_at[index] = to
	root.push_input(event, true)
	await process_frame


func _tap(at: Vector2) -> void:
	await _touch(0, at, true)
	await _touch(0, at, false)
	await _frames(6)


func _drag(from: Vector2, to: Vector2) -> void:
	await _touch(0, from, true)
	for step in range(1, 11):
		await _slide(0, from.lerp(to, step / 10.0))
	await _touch(0, to, false)
	await _frames(6)


func _two(a: Vector2, b: Vector2, a_to: Vector2, b_to: Vector2) -> void:
	await _touch(0, a, true)
	await _touch(1, b, true)
	for step in range(1, 9):
		await _slide(0, a.lerp(a_to, step / 8.0))
		await _slide(1, b.lerp(b_to, step / 8.0))
	await _touch(0, a_to, false)
	await _touch(1, b_to, false)
	await _frames(20)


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
