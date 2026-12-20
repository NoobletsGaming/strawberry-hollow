extends "res://tests/sandboxed_test.gd"

## The catalogue tabs and every flat-surface item: where each may go, picking
## things off a bench, and a furnished room. `-- --capture <dir>` saves shots.

const LEVEL := "res://levels/intro_home/intro_home.tscn"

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
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	_level.set("save_path", "")
	root.add_child(_level)
	current_scene = _level
	await _frames(20)
	_layout = _level.get("layout")
	_builder = _level.get("builder")
	_view = _level.get("build_view")
	# Chibi waits just off the sign pad, as after walking up to it.
	_place_actor(Vector3(0.9, 0.02, 2.2))
	await _frames(20)
	_view.enter()
	await _frames(40)
	await _tabs()
	await _bench_by_pointer()
	_rules()
	await _furnish()
	await _climb_from_bench()
	_level.free()
	if _failures.is_empty():
		print("PASS catalogue")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _tabs() -> void:
	var counts := {"TabFurniture": 5, "TabSmall": 6, "TabTextiles": 2, "TabGarden": 5}
	for tab: String in counts:
		var button := _view.find_child(tab, true, false) as Button
		button.pressed.emit()
		await _frames(3)
		var shown := 0
		for def_id in _layout_defs():
			var card := _view.find_child(String(def_id).to_pascal_case(), true, false) as Button
			shown += int(card != null and card.is_visible_in_tree())
		_expect(shown == counts[tab], "%s shows %d cards, wanted %d." % [tab, shown, counts[tab]])
		await _shot("20-" + tab.to_snake_case())
	(_view.find_child("TabFurniture", true, false) as Button).pressed.emit()


func _layout_defs() -> Array[StringName]:
	return [&"writing_desk", &"milking_stool", &"garden_bench", &"cloth_book", &"bentwood_tray",
			&"enamel_mug", &"daisy_vase", &"mushroom_lamp", &"picnic_cushion", &"potted_strawberry",
			&"watering_can", &"cubby_cabinet", &"moving_crate", &"framed_keepsake", &"braided_rug", &"planter_box",
		&"daisy_plug", &"lavender_plug"]


func _bench_by_pointer() -> void:
	await _look_at(Vector3(-2.0, 0.35, 3.0), 3.2)
	_card("GardenBench")
	await _point(Vector3(-2.0, 0.0, 3.0))
	_expect(_builder.reason.is_empty(), "The bench stands on grass: %s" % _builder.reason)
	await _click()
	var bench := _newest()

	_card("PicnicCushion")
	await _point(_layout.world_of(bench) * Vector3(-0.35, 0.344, 0.09))
	_expect(_builder.reason.is_empty(), "The cushion sits on the seat: %s" % _builder.reason)
	await _click()
	var cushion := _newest()
	_expect(_layout.item(cushion).owner == bench, "It rests on the bench.")

	# The backrest must not hide what is on the seat.
	await _point(_layout.world_of(cushion).origin + Vector3.UP * 0.1)
	_expect(_builder.hovered == cushion, "The cushion on the seat can be pointed at.")
	await _point(_layout.world_of(bench) * Vector3(0.0, 0.65, -0.2))
	_expect(_builder.hovered == bench, "The backrest picks the bench.")
	await _point(_layout.world_of(bench) * Vector3(0.4, 0.344, 0.1))
	await _click()
	_expect(_builder.holding() and _builder.held.id == bench, "A clear patch of seat picks the bench.")
	_builder.cancel()


func _rules() -> void:
	var bench := _newest() - 1
	var desk := _layout.ids()[0]
	_expect(_check(&"garden_bench", 0, &"bedroom_floor", Vector2(1.5, -1.5)) == "The bench doesn't go on the floor", "No bench indoors.")
	_expect(_check(&"mushroom_lamp", bench, &"seat", Vector2(0.2, 0.08)) == "The lamp doesn't go on the bench", "No lamp on a bench.")
	_expect(_check(&"watering_can", 0, &"bedroom_floor", Vector2(2.86, -1.0)) == "Keep the whole watering can on the floor", "The spout cannot enter the wall.")
	_expect(_check(&"watering_can", desk, &"desk_top", Vector2(0.52, 0.0)).is_empty(), "A spout may overhang the desk.")
	_expect(_check(&"enamel_mug", desk, &"desk_top", Vector2(0.598, 0.0)).is_empty(), "A mug handle may overhang the desk.")
	_expect(_check(&"milking_stool", 0, &"garden_ground", Vector2(0.9, 2.2)) == "Chibi is standing there", "Nothing lands on Chibi.")
	var stool := _place(&"milking_stool", 0, &"garden_ground", Vector2(-2.0, 4.5))
	_expect(_check(&"cloth_book", stool, &"top", Vector2.ZERO, PI / 12.0).is_empty(), "A book fits mid-stool.")
	_expect(_check(&"cloth_book", stool, &"top", Vector2(0.08, 0.1)) == "Keep the whole book on the stool", "A round top has no corners.")
	_layout.remove(stool)


## One pot travels grass → bench → desk, then the room and garden are dressed.
func _furnish() -> void:
	var desk := _layout.ids()[0]
	var bench := _newest_of(&"garden_bench")
	var pot := _place(&"potted_strawberry", 0, &"garden_ground", Vector2(-0.8, 3.4))
	for target: Array in [[bench, &"seat", Vector2(0.4, 0.08)], [desk, &"desk_top", Vector2(0.45, 0.12)]]:
		var move := _layout.item(pot)
		move.owner = target[0]
		move.surface = target[1]
		move.at = target[2]
		_expect(_layout.commit(move) == pot, "The same pot moves to %s: %s" % [target[1], _layout.check(move)])
	var tray := _place(&"bentwood_tray", desk, &"desk_top", Vector2(-0.38, 0.05))
	_place(&"enamel_mug", tray, &"inner_base", Vector2(-0.13, 0.06))
	_place(&"cloth_book", tray, &"inner_base", Vector2(0.06, -0.04), PI / 12.0)
	_place(&"mushroom_lamp", desk, &"desk_top", Vector2(0.12, -0.14))
	var stool := _place(&"milking_stool", 0, &"bedroom_floor", Vector2(1.75, -3.25))
	_place(&"daisy_vase", stool, &"top", Vector2.ZERO)
	_place(&"picnic_cushion", 0, &"bedroom_floor", Vector2(-1.5, -1.5), PI / 4.0)
	_place(&"potted_strawberry", 0, &"garden_ground", Vector2(-3.0, 3.0))
	_place(&"watering_can", bench, &"seat", Vector2(0.42, 0.08))
	_place(&"daisy_vase", bench, &"seat", Vector2(0.14, 0.05))
	await _frames(10)
	await _look_at(Vector3(1.4, 0.6, -3.8), 2.8)
	await _shot("21-desk")
	await _look_at(Vector3(-2.0, 0.4, 3.0), 2.4)
	await _shot("22-bench")
	_view.frame_plot()
	await _shot("23-whole")
	_view.leave()
	await _frames(40)


## Standing furniture must not become a way over the fence.
func _climb_from_bench() -> void:
	var bench := _layout.item(_newest_of(&"garden_bench"))
	bench.at = Vector2(-2.0, 5.69)
	bench.yaw = PI
	_expect(_layout.commit(bench) != 0, "The bench goes against the fence: %s" % _layout.check(bench))
	_level.set_physics_process(false)
	var runner := _place_actor(Vector3(-2.0, 0.02, 4.4), PI)
	Input.action_press(&"move_forward")
	var furthest := 0.0
	for frame in 240:
		if frame % 30 == 5:
			Input.action_press(&"jump")
		elif frame % 30 == 22:
			Input.action_release(&"jump")
		await physics_frame
		furthest = maxf(furthest, runner.global_position.z)
	Input.action_release(&"move_forward")
	Input.action_release(&"jump")
	_expect(furthest < 6.0, "Chibi stays inside the fence from the bench, reached z %.2f." % furthest)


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


func _check(def_id: StringName, owner: int, surface: StringName, at: Vector2, yaw := 0.0) -> String:
	return _layout.check({"id": 0, "def": def_id, "owner": owner, "surface": surface, "at": at, "yaw": yaw})


func _place(def_id: StringName, owner: int, surface: StringName, at: Vector2, yaw := 0.0) -> int:
	var placement := {"id": 0, "def": def_id, "owner": owner, "surface": surface, "at": at, "yaw": yaw}
	var id := _layout.commit(placement)
	_expect(id != 0, "%s on %s at %s: %s" % [def_id, surface, at, _layout.check(placement)])
	return id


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
