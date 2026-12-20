extends "res://tests/sandboxed_test.gd"

## Rugs, picture pegs, planting hollows, the cubby cabinet, stacked crates and
## colours, through the six arrangements the design asks to be tried, each with
## its deliberate failure. `-- --capture <dir>` saves shots.

const LEVEL := "res://levels/intro_home/intro_home.tscn"
const SAVE := "user://test_homes/special_items.json"

var _failures: Array[String] = []
var _capture_dir := ""
var _level: Node3D
var _layout: BuildLayout
var _builder: Builder
var _view: BuildView
var _pointer := Vector2.ZERO


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--capture"):
		_capture_dir = args[args.find("--capture") + 1]
	root.size = Vector2i(1280, 720)
	_run.call_deferred()


func _run() -> void:
	for suffix: String in ["", ".bak", ".tmp", ".damaged"]:
		DirAccess.remove_absolute(SAVE + suffix)
	await _open_level()
	await _first_night()
	await _colours()
	await _gallery()
	await _reading_corner()
	await _potting_bench()
	await _picnic()
	await _moving_day()
	await _reload()
	await _climb_from_crates()
	_level.free()
	if _failures.is_empty():
		print("PASS special items")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _open_level() -> void:
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	_level.set("save_path", SAVE)
	root.add_child(_level)
	current_scene = _level
	await _frames(20)
	_layout = _level.get("layout")
	_builder = _level.get("builder")
	_view = _level.get("build_view")
	_place_actor(Vector3(0.9, 0.02, 2.2))
	await _frames(20)
	_view.enter()
	await _frames(40)


## A rug under the desk, a blue book and a mug on a tray, a fern above.
func _first_night() -> void:
	var desk := _layout.ids()[0]
	var rug := _place(&"braided_rug", 0, &"bedroom_floor", Vector2(1.5, -3.6), 0.0, &"oat")
	var desk_at := _layout.world_of(desk)
	var tray := _place(&"bentwood_tray", desk, &"desk_top", Vector2(-0.35, 0.05))
	_place(&"cloth_book", tray, &"inner_base", Vector2(0.06, -0.04), PI / 12.0, &"blue")
	var mug := _place(&"enamel_mug", tray, &"inner_base", Vector2(-0.13, 0.06))
	_place(&"framed_keepsake", 0, &"north_right", Vector2.ZERO)

	var move := _layout.item(rug)
	move.at = Vector2(1.25, -3.3)
	_expect(_layout.commit(move) == rug, "The rug slides under the desk: %s" % _layout.check(move))
	_expect(_layout.world_of(desk).is_equal_approx(desk_at), "Moving the rug leaves the desk alone.")
	_expect(_check(&"braided_rug", 0, &"bedroom_floor", Vector2(0.0, -1.0), PI / 2.0).is_empty(),
			"A rug may lie along the doorway path.")
	_expect(_check(&"braided_rug", 0, &"bedroom_floor", Vector2(0.0, -2.35)) == "Keep Chibi's starting spot clear",
			"No rug where Chibi starts.")
	_expect(_check(&"braided_rug", 0, &"bedroom_floor", Vector2(1.5, -3.4)) == "The rug is in the way",
			"Two rugs do not stack.")
	_expect(_check(&"milking_stool", 0, &"bedroom_floor", Vector2(1.0, -3.0)).is_empty(),
			"Furniture stands on a rug.")

	_expect(_check(&"bentwood_tray", desk, &"desk_top", Vector2(0.6, 0.0)) == "Keep the whole tray on the desk",
			"The tray may not hang off the desk.")
	# A shelf end that clears the tray but catches the mug standing on it.
	var spot := _layout.world_of(mug).origin
	_layout.add_obstacle("peg shelf", Vector2(spot.x + 0.14, spot.z), Vector2(0.06, 0.06), 0.2, 0.0, 0.76)
	var carry := _layout.item(tray)
	carry.at += Vector2(0.12, 0.0)
	var before := _layout.revision
	var why := _layout.check(carry)
	_expect(why == "The peg shelf is in the way", "What the tray carries is checked too: '%s'" % why)
	_expect(_layout.commit(carry) == 0 and _layout.revision == before, "A refused move changes nothing.")
	_layout._obstacles.pop_back()
	await _look_at(Vector3(1.4, 0.8, -3.9), 2.8)
	await _shot("30-first-night")
	var controls := _view.find_child("Controls", true, false) as Button
	controls.pressed.emit()
	await _shot("30b-controls")
	controls.pressed.emit()


func _colours() -> void:
	var desk := _layout.ids()[0]
	await _look_at(Vector3(1.55, 0.7, -4.0), 2.4)
	_card("ClothBook")
	await _frames(2)
	var swatch := _builder.find_child("Swatch_sage", true, false) as Button
	_expect(swatch != null and swatch.is_visible_in_tree(), "Colour names show while holding a book.")
	swatch.pressed.emit()
	await _point(_layout.world_of(desk) * Vector3(0.35, 0.7, 0.12))
	await _shot("31-swatches")
	await _click()
	var book := _newest()
	_expect(_layout.item(book).get("finish") == &"sage", "The chosen colour is kept: %s" % _layout.item(book))

	var before := _layout.revision
	await _point(_layout.world_of(book).origin + Vector3.UP * 0.03)
	await _click()
	_expect(_builder.holding(), "The book picks up again.")
	await _tap_key(KEY_R)
	_expect(_builder.held.finish == &"", "R moves on to the next colour, back round to berry.")
	_builder.cancel()
	_expect(_layout.item(book).finish == &"sage" and _layout.revision == before, "Cancel keeps the old colour.")
	_expect(_material_colour(book) != Color(), "The book still shows paint after cancelling.")

	await _point(_layout.world_of(book).origin + Vector3.UP * 0.03)
	await _click()
	(_builder.find_child("Swatch_blue", true, false) as Button).pressed.emit()
	await _frames(4)
	_expect(not _builder.holding() and _layout.item(book).finish == &"blue", "A swatch recolours it in place.")
	_expect(_layout.revision == before + 1, "A colour change is one edit.")
	_builder.undo()
	_expect(_layout.item(book).finish == &"sage", "Undo brings the colour back.")
	_expect(_layout.remove(book).is_empty(), "Tidy the spare book away.")


## Two prints on two pegs: swap, remove, undo, and the two refusals.
func _gallery() -> void:
	await _look_at(Vector3(0.6, 1.4, -4.9), 3.2)
	var fern := _newest_of(&"framed_keepsake")
	_card("FramedKeepsake")
	await _tap_key(KEY_R)
	await _point(Vector3(0.6, 1.5, -4.97))
	_expect(_builder.reason == "Try an empty picture peg", "A blank wall is refused: '%s'" % _builder.reason)
	await _shot("32-blank-wall")
	await _point(Vector3(1.6, 1.5, -4.97))
	_expect(_builder.reason == "Try an empty picture peg", "A full peg is refused: '%s'" % _builder.reason)
	await _point(Vector3(-0.4, 1.5, -4.97))
	_expect(_builder.reason.is_empty(), "The left peg takes a print: %s" % _builder.reason)
	await _tap_key(KEY_PERIOD)
	_expect(is_zero_approx(_builder.placement.yaw), "A picture hangs flat and does not turn.")
	await _shot("33-peg")
	await _click()
	var sketch := _newest()
	_expect(_layout.item(sketch).surface == &"north_left" and _layout.item(sketch).finish == &"strawberry",
			"The strawberry sketch hangs on the left: %s" % _layout.item(sketch))
	_layout.remove(sketch)
	var across := _layout.item(fern)
	across.surface = &"north_left"
	_expect(_layout.commit(across) == fern, "The fern moves across: %s" % _layout.check(across))
	_builder.undo()
	_builder.undo()
	_expect(_layout.item(fern).surface == &"north_right" and _layout.item(sketch).surface == &"north_left",
			"Two undos restore both prints.")
	_view.set_walls(BuildView.Walls.DOWN)
	await _frames(5)
	_expect(not _node(fern).visible, "Pictures go with a cut-away wall.")
	_view.set_walls(BuildView.Walls.CUTAWAY)
	await _frames(5)
	_expect(_node(fern).visible, "And come back with it.")


## A cabinet with a lamp on top and a mug inside, a stool and a book beside it.
func _reading_corner() -> void:
	var cabinet := _place(&"cubby_cabinet", 0, &"bedroom_floor", Vector2(-1.9, -1.0))
	var lamp := _place(&"mushroom_lamp", cabinet, &"top", Vector2(-0.25, 0.0))
	await _look_at(Vector3(-1.9, 0.5, -1.0), 2.4)
	_card("DaisyVase")
	await _tap_key(KEY_I)
	_expect(_layout.inside, "I looks inside.")
	await _point(_layout.world_of(cabinet) * Vector3(0.2, 0.315, 0.05))
	_expect(_builder.reason == "This shelf is too low", "The tall vase does not fit: '%s'" % _builder.reason)
	await _shot("34-too-low")
	_builder.cancel()
	_expect(not _layout.inside, "Cancelling closes the look inside.")

	_card("EnamelMug")
	await _tap_key(KEY_I)
	await _point(_layout.world_of(cabinet) * Vector3(0.2, 0.315, 0.05))
	_expect(_builder.reason.is_empty(), "A mug fits the shelf: %s" % _builder.reason)
	_expect(not _node(lamp).visible and not (_node(cabinet).get_node("Visual/Top") as Node3D).visible,
			"The top and the lamp on it step aside.")
	await _shot("35-inside")
	await _click()
	var mug := _newest()
	_expect(_layout.item(mug).owner == cabinet and _layout.item(mug).surface == &"inside", "The mug is on the shelf.")
	await _frames(5)
	_expect(_node(lamp).visible == not _layout.inside, "The lamp follows the view.")
	_builder.set_inside(false)
	await _frames(5)
	_expect(_node(lamp).visible, "The lamp is back.")

	var moved := _layout.item(cabinet)
	moved.at = Vector2(-2.25, -1.25)
	moved.yaw = PI / 2.0
	var apart := _layout.world_of(cabinet).affine_inverse() * _layout.world_of(mug)
	_expect(_layout.commit(moved) == cabinet, "The cabinet moves: %s" % _layout.check(moved))
	_expect((_layout.world_of(cabinet).affine_inverse() * _layout.world_of(mug)).is_equal_approx(apart),
			"The shelf carries the mug.")
	var stool := _place(&"milking_stool", 0, &"bedroom_floor", Vector2(-2.25, -0.4))
	_place(&"cloth_book", stool, &"top", Vector2.ZERO, PI / 12.0)
	await _look_at(Vector3(-2.2, 0.5, -1.0), 2.4)
	await _shot("36-corner")


## A planter with two plants, and a watering can on a bench beside it.
func _potting_bench() -> void:
	var bench := _place(&"garden_bench", 0, &"garden_ground", Vector2(-2.25, 3.0), 0.0, &"sage")
	_place(&"watering_can", bench, &"seat", Vector2(0.3, 0.08))
	var planter := _place(&"planter_box", 0, &"garden_ground", Vector2(-2.25, 4.25))
	await _look_at(Vector3(-2.25, 0.3, 4.0), 2.6)
	_card("DaisyPlug")
	await _point(Vector3(-0.9, 0.0, 4.0))
	_expect(_builder.reason == "Try an empty planting hollow", "Plants do not go in the grass: '%s'" % _builder.reason)
	await _point(_layout.surface_frame(planter, &"hollow_left").origin)
	_expect(_builder.reason.is_empty(), "The daisy goes in the left hollow: %s" % _builder.reason)
	await _shot("37-hollow")
	await _click()
	var daisy := _newest()
	_card("LavenderPlug")
	await _point(_layout.surface_frame(planter, &"hollow_left").origin)
	_expect(_builder.reason == "Try an empty planting hollow", "A full hollow is refused: '%s'" % _builder.reason)
	await _point(_layout.surface_frame(planter, &"hollow_right").origin)
	await _click()
	var lavender := _newest()
	_expect(_layout.item(daisy).surface == &"hollow_left" and _layout.item(lavender).surface == &"hollow_right",
			"Each plant has its own hollow.")
	var moved := _layout.item(planter)
	moved.at = Vector2(-1.25, 4.5)
	moved.yaw = PI / 4.0
	_expect(_layout.commit(moved) == planter, "The planter moves with its plants: %s" % _layout.check(moved))
	_expect(_layout.world_of(daisy).origin.distance_to(_layout.surface_frame(planter, &"hollow_left").origin) < 0.001,
			"The daisy travelled.")
	await _look_at(Vector3(-1.8, 0.3, 3.8), 2.6)
	await _shot("38-potting")


func _picnic() -> void:
	var bench := _place(&"garden_bench", 0, &"garden_ground", Vector2(2.5, 4.0), -PI / 4.0)
	_place(&"picnic_cushion", bench, &"seat", Vector2(-0.38, 0.08), 0.0, &"cornflower")
	var tray := _place(&"bentwood_tray", bench, &"seat", Vector2(0.35, 0.085))
	_place(&"enamel_mug", tray, &"inner_base", Vector2.ZERO)
	var pot := _place(&"potted_strawberry", 0, &"garden_ground", Vector2(1.25, 5.0))
	var stool := _place(&"milking_stool", 0, &"garden_ground", Vector2(2.0, 5.25))
	var onto := _layout.item(pot)
	onto.owner = stool
	onto.surface = &"top"
	onto.at = Vector2.ZERO
	_expect(_layout.commit(onto) == pot, "The pot goes up onto the stool: %s" % _layout.check(onto))
	var why := _check(&"picnic_cushion", bench, &"seat", Vector2(-0.2, 0.08))
	_expect(why.ends_with("is in the way"), "Cushions do not overlap: '%s'" % why)
	await _look_at(Vector3(2.2, 0.4, 4.4), 2.4)
	await _shot("39-picnic")


## Two crates, a tray and a book; move the bottom one; undo and redo.
func _moving_day() -> void:
	var low := _place(&"moving_crate", 0, &"garden_ground", Vector2(-3.25, 1.25))
	await _look_at(Vector3(-3.25, 0.5, 1.25), 2.4)
	_card("MovingCrate")
	await _point(_layout.world_of(low) * Vector3(0.05, 0.4, 0.04))
	_expect(_builder.reason.is_empty() and _builder.placement.owner == low,
			"A crate sits on a crate: %s" % _builder.reason)
	_expect((_builder.placement.at as Vector2).is_zero_approx(), "It lines up with the one below.")
	await _tap_key(KEY_PERIOD)
	_expect(is_equal_approx(absf(_builder.placement.yaw), PI), "Turning flips it end for end.")
	await _click()
	var high := _newest()
	var why := _check(&"moving_crate", high, &"lid", Vector2.ZERO)
	_expect(why == "Two crates is the highest stack", "No third crate: '%s'" % why)
	var tray := _place(&"bentwood_tray", high, &"lid", Vector2.ZERO)
	_place(&"cloth_book", tray, &"inner_base", Vector2.ZERO)

	var onto_self := _layout.item(low)
	onto_self.owner = high
	onto_self.surface = &"lid"
	onto_self.at = Vector2.ZERO
	var before := _layout.revision
	_expect(_layout.check(onto_self) == "It can't rest on itself", "A crate cannot carry itself.")
	_expect(_layout.commit(onto_self) == 0 and _layout.revision == before, "Neither failure is history.")

	var started := _layout.world_of(tray).origin
	var moved := _layout.item(low)
	moved.at = Vector2(3.25, 1.25)
	_expect(_layout.commit(moved) == low, "The stack crosses the garden: %s" % _layout.check(moved))
	var arrived := _layout.world_of(tray).origin
	_builder.undo()
	_expect(_layout.world_of(tray).origin.is_equal_approx(started), "Undo brings the stack back.")
	_builder.redo()
	_expect(_layout.world_of(tray).origin.is_equal_approx(arrived), "Redo takes it over again.")
	await _look_at(Vector3(3.0, 0.6, 1.25), 2.4)
	await _shot("40-crates")


## Everything, colours and all, is there after leaving and coming back.
func _reload() -> void:
	_view.frame_plot()
	await _shot("41-whole")
	var before := _summary()
	_view.leave()
	await _frames(40)
	_level.free()
	await _open_level()
	var after := _summary()
	_expect(after == before, "The arrangement reloads unchanged:\n%s\n%s" % [before, after])
	var book := 0
	for id in _layout.ids():
		if _layout.item(id).def == &"cloth_book" and _layout.item(id).finish == &"blue":
			book = id
	_expect(book != 0 and _material_colour(book) != Color(), "The blue book is still painted blue.")


func _summary() -> String:
	var lines: PackedStringArray = []
	var ids := _layout.ids()
	ids.sort()
	for id in ids:
		var record := _layout.item(id)
		var at := _layout.world_of(id).origin
		lines.append("%d %s %d %s %s %.2f,%.2f,%.2f" % [id, record.def, record.owner, record.surface,
				record.get("finish", &""), at.x, at.y, at.z])
	return "\n".join(lines)


## Stacked crates against the fence must not become a way over it.
func _climb_from_crates() -> void:
	var low := _newest_of_bottom_crate()
	var moved := _layout.item(low)
	moved.at = Vector2(-3.25, 5.71)
	_expect(_layout.commit(moved) != 0, "The stack goes against the fence: %s" % _layout.check(moved))
	_view.leave()
	await _frames(40)
	_level.set_physics_process(false)
	var runner := _place_actor(Vector3(-3.25, 0.02, 4.4), PI)
	Input.action_press(&"move_forward")
	var furthest := 0.0
	var highest := 0.0
	for frame in 360:
		if frame % 30 == 5:
			Input.action_press(&"jump")
		elif frame % 30 == 22:
			Input.action_release(&"jump")
		await physics_frame
		furthest = maxf(furthest, runner.global_position.z)
		highest = maxf(highest, runner.global_position.y)
	Input.action_release(&"move_forward")
	Input.action_release(&"jump")
	_expect(furthest < 6.0, "Chibi stays inside from the crates, reached z %.2f, y %.2f." % [furthest, highest])


func _place_actor(at: Vector3, yaw := 0.0) -> CharacterBody3D:
	var player := _level.get("player") as ChibiPlayer
	if player != null:
		var pose := Transform3D(Basis(Vector3.UP, yaw), at)
		player.travel_to(pose)
		player.orient_camera_to(pose)
		return player.chibi
	var runner := _level.get("runner") as ParkourController
	runner.global_position = at
	runner.velocity = Vector3.ZERO
	runner.camera_ctrl.yaw = yaw
	return runner


func _newest_of_bottom_crate() -> int:
	for id in _layout.ids():
		if _layout.item(id).def == &"moving_crate" and _layout.item(id).owner == 0:
			return id
	return 0


func _check(def_id: StringName, owner: int, surface: StringName, at: Vector2, yaw := 0.0) -> String:
	return _layout.check({"id": 0, "def": def_id, "owner": owner, "surface": surface, "at": at, "yaw": yaw})


func _place(def_id: StringName, owner: int, surface: StringName, at: Vector2, yaw := 0.0,
		finish: StringName = &"") -> int:
	var placement := {"id": 0, "def": def_id, "owner": owner, "surface": surface, "at": at, "yaw": yaw,
			"finish": finish}
	var id := _layout.commit(placement)
	_expect(id != 0, "%s on %s at %s: %s" % [def_id, surface, at, _layout.check(placement)])
	return id


func _node(id: int) -> Node3D:
	return (_level.get_node("Arrangement") as BuildWorld).node_of(id)


## The paint on the first recoloured part of an item, or black if unpainted.
func _material_colour(id: int) -> Color:
	for mesh in _node(id).find_children("*", "MeshInstance3D", true, false):
		var instance := mesh as MeshInstance3D
		for index in instance.mesh.get_surface_count():
			var material := instance.get_surface_override_material(index) as StandardMaterial3D
			if material != null:
				return material.albedo_color
	return Color()


func _newest() -> int:
	return _layout.ids().max()


func _newest_of(def_id: StringName) -> int:
	var found := 0
	for id in _layout.ids():
		if _layout.item(id).def == def_id:
			found = maxi(found, id)
	return found


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _card(card_name: String) -> void:
	(_view.find_child(card_name, true, false) as Button).pressed.emit()


func _look_at(focus: Vector3, size: float) -> void:
	_view.view_size = size
	var back := Vector3(sin(_view.yaw), 0, cos(_view.yaw))
	_view.focus = Vector3(focus.x, 0, focus.z) - back * (focus.y / tan(_view.pitch))
	await _frames(10)


func _point(point: Vector3) -> void:
	_pointer = root.get_camera_3d().unproject_position(point)
	var motion := InputEventMouseMotion.new()
	motion.position = _pointer
	motion.global_position = _pointer
	root.push_input(motion, true)
	await _frames(4)


func _click() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = _pointer
		event.global_position = _pointer
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame
	await _frames(4)


func _tap_key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)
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
