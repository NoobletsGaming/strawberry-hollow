extends SceneTree

## Arranging the intro home with real mouse and key events: book, tray and desk.
## Run windowed with `-- --capture <dir>` to also save screenshots.

const LEVEL := "res://levels/intro_home/intro_home.tscn"
const ITEMS: Array[StringName] = [&"writing_desk", &"milking_stool", &"garden_bench", &"cloth_book",
		&"bentwood_tray", &"enamel_mug", &"daisy_vase", &"mushroom_lamp", &"picnic_cushion",
		&"potted_strawberry", &"watering_can", &"cubby_cabinet", &"moving_crate", &"framed_keepsake", &"braided_rug", &"planter_box",
		&"daisy_plug", &"lavender_plug"]

var _failures: Array[String] = []
var _capture_dir := ""
var _level: Node3D
var _layout: BuildLayout
var _builder: Builder
var _view: BuildView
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
	_desk = _layout.ids()[0]
	_check_art_sizes()
	_check_geometry()
	_view.enter()
	await _frames(40)
	await _look_at(Vector3(1.5, 0.7, -4.0), 2.6)
	await _book_on_desk()
	await _tray_and_stack()
	await _move_the_desk()
	await _refusals()
	await _finish()
	_level.free()
	if _failures.is_empty():
		print("PASS building")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _check_art_sizes() -> void:
	for def_id: StringName in ITEMS:
		var def := _layout.def(def_id)
		var art := def.scene.instantiate() as Node3D
		var box := ModelFit.bounds(art)
		if def_id == &"daisy_plug" or def_id == &"lavender_plug":
			# Keep saved placement footprints even when the art leaves margins.
			var reserved := Vector3(0.22, 0.24, 0.20) if def_id == &"daisy_plug" else Vector3(0.20, 0.32, 0.18)
			_expect(def.size.distance_to(reserved) < 0.001,
					"%s reserved footprint changed from %s to %s." % [def_id, reserved, def.size])
			var margin := 0.01
			_expect(box.position.x >= -reserved.x * 0.5 - margin and box.end.x <= reserved.x * 0.5 + margin \
					and box.position.z >= -reserved.z * 0.5 - margin and box.end.z <= reserved.z * 0.5 + margin \
					and box.position.y >= -margin and box.end.y <= reserved.y + margin,
					"%s art bounds %s exceed reserved envelope %s." % [def_id, box, reserved])
		else:
			_expect(box.size.distance_to(def.size) < 0.03, "%s art is %s, data says %s." % [def_id, box.size, def.size])
		_expect(absf(box.position.y) < 0.01, "%s art base is at %.3f." % [def_id, box.position.y])
		art.free()


## Edges, rotation and scenery, asked of the rules directly.
func _check_geometry() -> void:
	var book := {"id": 0, "def": &"cloth_book", "owner": _desk, "surface": &"desk_top",
			"at": Vector2(0.54, 0.0), "yaw": 0.0}
	_expect(_layout.check(book).is_empty(), "A book flush with the desk edge fits.")
	book.yaw = PI / 12.0
	_expect(_layout.check(book) == "Keep the whole book on the desk", "Turned 15°, the corner overhangs.")
	var desk := _layout.item(_desk)
	desk.at = Vector2(-1.9, -3.7)
	_expect(_layout.check(desk) == "The bed is in the way", "The desk cannot enter the bed.")
	desk.at = Vector2(0.5, -3.0)
	_expect(_layout.check(desk) == "Keep the doorway path clear", "The walking lane stays open.")
	desk.at = Vector2(1.5, 3.0)
	desk.surface = &"garden_ground"
	_expect(_layout.check(desk) == "The desk doesn't go on the grass", "The desk is indoor furniture.")
	var revision := _layout.revision
	_expect(_layout.commit(desk) == 0 and _layout.revision == revision, "A refused commit changes nothing.")


func _book_on_desk() -> void:
	_shelf("ClothBook")
	await _point(Vector3(1.25, 0.7, -3.95))
	_expect(_builder.reason.is_empty(), "Book fits on the desk: %s" % _builder.reason)
	await _shot("10-holding-book")
	await _click()
	_expect(not _builder.holding() and _layout.ids().size() == 2, "Clicking sets the book down.")
	var book := _newest()
	_expect(_layout.item(book).owner == _desk, "The book rests on the desk.")
	_expect(_flat_distance(_layout.world_of(book).origin, Vector3(1.25, 0, -3.95)) < 0.03,
			"The book is where the pointer was, at %s." % _layout.world_of(book).origin)

	_shelf("ClothBook")
	await _point(Vector3(2.19, 0.7, -3.95))
	_expect(_builder.reason == "Keep the whole book on the desk", "Overhang is refused: '%s'." % _builder.reason)
	await _shot("11-overhang")
	await _click()
	_expect(_builder.holding() and _layout.ids().size() == 2, "A refused click keeps hold of the book.")
	await _point(_layout.world_of(book).origin + Vector3.UP * 0.035)
	_expect(_builder.reason == "The book is in the way", "Books do not overlap: '%s'." % _builder.reason)
	await _point(Vector3(0.75, 0.0, -3.5))
	_expect(_builder.reason == "The book doesn't go on the floor", "Books stay off the floor: '%s'." % _builder.reason)
	await _right_click()
	_expect(not _builder.holding() and _layout.ids().size() == 2, "Right-click drops a new book.")


func _tray_and_stack() -> void:
	var book := _layout.ids()[1]
	_shelf("BentwoodTray")
	await _point(Vector3(1.8, 0.7, -4.1))
	await _click()
	var tray := _newest()
	_expect(_layout.def(_layout.item(tray).def).noun == "tray", "The tray is placed.")

	var before := _layout.item(book)
	await _point(_layout.world_of(book).origin + Vector3.UP * 0.035)
	_expect(_builder.hovered == book, "The book under the pointer highlights.")
	await _click()
	_expect(_builder.holding() and _builder.held.id == book, "Clicking the cover picks up the book.")
	await _point(_layout.world_of(tray).origin + Vector3(0, 0.05, 0))
	_expect(_builder.reason.is_empty(), "The book fits in the tray: %s" % _builder.reason)
	await _click()
	_expect(_layout.item(book).owner == tray and before.owner == _desk, "The same book moves into the tray.")

	# A 15° turn with the keyboard.
	await _point(_layout.world_of(book).origin + Vector3.UP * 0.035)
	await _click()
	_expect(_builder.held.id == book, "The book in the tray can be picked again.")
	await _tap_key(KEY_PERIOD)
	await _click()
	_expect(is_equal_approx(_layout.item(book).yaw, PI / 12.0), "A book turns 15°, got %.1f°." % rad_to_deg(_layout.item(book).yaw))
	await _shot("12-book-on-tray")


func _move_the_desk() -> void:
	var tray := _layout.ids()[2]
	var book := _layout.ids()[1]
	var tray_local := _layout.item(tray)
	var book_local := _layout.item(book)
	var start := _layout.world_of(_desk)
	await _look_at(Vector3(0.6, 0.5, -3.5), 5.0)

	# A clear patch of desktop picks the desk.
	var grip := Vector3(1.0, 0.7, -4.3)
	await _point(grip)
	await _click()
	_expect(_builder.holding() and _builder.held.id == _desk, "Clear desktop picks up the desk.")
	_expect(_flat_distance(_layout.trial_poses(_builder.placement)[_desk].origin, start.origin) < 0.2,
			"The desk does not jump when picked up.")
	await _point(grip + Vector3(0.5, 0, 1.5))
	var yaw: float = _builder.held.yaw
	await _tap_key(KEY_PERIOD)
	_expect(is_equal_approx(angle_difference(yaw, _builder.held.yaw), PI / 4.0), "Furniture turns 45°.")
	await _tap_key(KEY_PERIOD)
	_expect(_builder.reason.is_empty(), "The turned desk fits beside the bed: %s" % _builder.reason)
	await _shot("13-moving-desk")
	await _right_click()
	_expect(_layout.world_of(_desk).is_equal_approx(start), "Right-click puts the desk back.")
	_expect(_node(book).global_transform.is_equal_approx(_layout.world_of(book)), "Its contents return too.")

	await _point(grip)
	await _click()
	await _point(grip + Vector3(0.5, 0, 1.5))
	await _tap_key(KEY_PERIOD)
	await _tap_key(KEY_PERIOD)
	await _click()
	await _frames(30)
	_expect(not _builder.holding(), "The desk is set down: '%s'." % _builder.reason)
	_expect(not _layout.world_of(_desk).is_equal_approx(start), "The desk moved.")
	_expect(_layout.item(tray) == tray_local and _layout.item(book) == book_local,
			"Tray and book keep their places on their supports.")
	var expected := _layout.surface_frame(tray, &"inner_base") \
			* Transform3D(Basis(Vector3.UP, book_local.yaw), Vector3(book_local.at.x, 0, book_local.at.y))
	_expect(_node(book).global_transform.is_equal_approx(expected), "The book rode along in the tray.")
	await _shot("14-desk-moved")


func _refusals() -> void:
	var desk := _layout.world_of(_desk)
	var grip := desk * Vector3(-0.5, 0.7, -0.2)
	await _point(grip)
	await _click()
	await _point(Vector3(0.0, 0.7, -1.0))
	_expect(_builder.reason == "Keep the doorway path clear", "Doorway: '%s'." % _builder.reason)
	await _shot("15-doorway")
	await _tap_key(KEY_ESCAPE)
	_expect(not _builder.holding() and _view.active, "Esc puts it back without leaving.")

	# Against the north wall the desk slides flush.
	await _point(grip)
	await _click()
	_builder.held.grab = Vector3(0, 0.7, 0)
	_builder.held.yaw = 0.0
	await _point(Vector3(1.5, 0.7, -4.72))
	_expect(_builder.reason.is_empty() and is_equal_approx(_builder.placement.at.y, -4.675),
			"Flush with the wall: %s %s" % [_builder.placement.at, _builder.reason])

	# G leaves the grid.
	await _point(Vector3(1.83, 0.7, -3.37))
	_expect(_builder.placement.at.is_equal_approx(Vector2(1.75, -3.25)), "Grid snaps to 25 cm: %s" % _builder.placement.at)
	await _tap_key(KEY_G)
	_expect(_builder.placement.at.distance_to(Vector2(1.83, -3.37)) < 0.02, "G places freely: %s" % _builder.placement.at)
	await _tap_key(KEY_ESCAPE)

	# Press and drag turns in place, release sets down.
	await _point(desk * Vector3(-0.5, 0.7, -0.2))
	await _click()
	await _point(desk * Vector3(-0.5, 0.7, -0.2))
	var spot: Vector3 = _layout.trial_poses(_builder.placement)[_desk].origin
	var press := _last_pointer
	await _button(MOUSE_BUTTON_LEFT, press, true)
	await _move(_screen(spot + Vector3(-1.0, 0, 0)))
	await _frames(10)
	_expect(absf(angle_difference(_builder.held.yaw, -PI / 2.0)) < 0.01, "Drag faces it west: %.0f°" % rad_to_deg(_builder.held.yaw))
	_expect(_flat_distance(_layout.trial_poses(_builder.placement)[_desk].origin, spot) < 0.02, "It turns where it is.")
	await _button(MOUSE_BUTTON_LEFT, _screen(spot + Vector3(-1.0, 0, 0)), false)
	_expect(not _builder.holding() and absf(angle_difference(_layout.item(_desk).yaw, -PI / 2.0)) < 0.01,
			"Releasing sets it down turned.")


func _finish() -> void:
	var revision := _layout.revision
	var desk := _layout.world_of(_desk)
	_shelf("ClothBook")
	await _point(Vector3(1.0, 0.0, 3.0))
	_view.leave()
	await _frames(40)
	_expect(not _builder.holding() and _layout.revision == revision, "Done discards an unplaced item.")
	var body := _node(_desk).get_node("Body") as StaticBody3D
	_expect(body.global_transform.is_equal_approx(desk), "The desk's collision is where the desk is.")
	await _shot("16-on-foot")


func _shelf(caption: String) -> void:
	(_view.find_child(caption, true, false) as Button).pressed.emit()


func _newest() -> int:
	return _layout.ids().max()


func _node(id: int) -> Node3D:
	return (_level.get_node("Arrangement") as BuildWorld).node_of(id)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


func _look_at(focus: Vector3, size: float) -> void:
	_view.view_size = size
	# Slide the ground focus so that `focus` sits mid-screen at its own height.
	var back := Vector3(sin(_view.yaw), 0, cos(_view.yaw))
	_view.focus = Vector3(focus.x, 0, focus.z) - back * (focus.y / tan(_view.pitch))
	await _frames(10)


func _screen(point: Vector3) -> Vector2:
	return root.get_camera_3d().unproject_position(point)


## Move the pointer to where a world point appears.
func _point(point: Vector3) -> void:
	await _move(_screen(point))
	await _frames(4)


func _move(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.relative = at - _last_pointer
	_last_pointer = at
	root.push_input(motion, true)
	await process_frame


var _last_pointer := Vector2.ZERO


func _click() -> void:
	await _button(MOUSE_BUTTON_LEFT, _last_pointer, true)
	await _button(MOUSE_BUTTON_LEFT, _last_pointer, false)
	await _frames(4)


func _right_click() -> void:
	await _button(MOUSE_BUTTON_RIGHT, _last_pointer, true)
	await _button(MOUSE_BUTTON_RIGHT, _last_pointer, false)
	await _frames(4)


func _button(button: MouseButton, at: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.global_position = at
	event.pressed = pressed
	root.push_input(event, true)
	await process_frame


func _tap_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
		await process_frame
	await _frames(4)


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
