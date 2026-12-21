extends "res://tests/sandboxed_test.gd"

## Plays the intro home with real input actions: door, sign, arranging view and
## fence. Run windowed with `-- --capture <dir>` to also save screenshots.

const LEVEL := "res://levels/intro_home/intro_home.tscn"
const HomeShell := preload("res://levels/intro_home/home_shell.gd")
const Catalog := preload("res://ui/menu/atlas/atlas_catalog.gd")

var _failures: Array[String] = []
var _capture_dir := ""
var _level: Node3D
var _runner: CharacterBody3D
var _player: ChibiPlayer
var _view: BuildView
var _sign: ArrangeSign


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--capture"):
		_capture_dir = args[args.find("--capture") + 1]
	_run.call_deferred()


func _run() -> void:
	_check_catalog()
	await _check_transfer_gate()
	_level = (load(LEVEL) as PackedScene).instantiate() as Node3D
	_level.set("save_path", "")
	root.add_child(_level)
	current_scene = _level
	await _frames(40)
	_player = _level.get("player") as ChibiPlayer
	if _player != null:
		_runner = _player.chibi
	if not is_instance_valid(_runner):
		printerr("FAIL missing Home actor: player=", _player, " children=", _level.get_children())
		quit(1)
		return
	_view = _level.get("build_view")
	_sign = _level.get("arrange_sign")
	_check_plot()
	await _shot("01-spawn")
	await _walk_to_sign()
	await _check_arranging()
	await _check_containment()
	await _check_roof()
	_level.free()
	if _failures.is_empty():
		print("PASS intro home")
		quit(0)
	else:
		for failure in _failures:
			printerr("FAIL ", failure)
		quit(1)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _check_catalog() -> void:
	var catalog := Catalog.new()
	catalog.read_catalog()
	var intro: Dictionary = catalog.destinations.get(&"intro", {})
	_expect(intro.get("title") == "Change can be scary...", "Intro keeps its title.")
	_expect(Catalog.launch_scene(intro) == "res://levels/act_i/opening.tscn", "Intro launches Act I.")
	_expect(not Catalog.supports_lan(intro), "Intro remains solo.")
	var retired_valley: Dictionary = catalog.destinations.get(&"first_steps", {})
	_expect(not retired_valley.get("enabled", true)
		and retired_valley.get("scene", "not empty") == ""
		and Catalog.launch_scene(retired_valley).is_empty(),
		"First Steps Valley keeps its pin but cannot launch.")
	var rooftop: Dictionary = catalog.destinations.get(&"rooftop_gym", {})
	_expect(Catalog.supports_lan(rooftop), "Rooftop Gym keeps LAN hosting and joining.")


func _check_transfer_gate() -> void:
	var atlas := (load("res://ui/menu/atlas/atlas_preview.tscn") as PackedScene).instantiate() as Control
	root.add_child(atlas)
	await _frames(5)
	atlas.call("set_region_transfer_mode", true)
	atlas.call("_set_selected_destination", &"intro")
	var play := atlas.find_child("LaunchButton", true, false) as BaseButton
	_expect(play.disabled, "A LAN host cannot travel to solo Intro.")
	atlas.call("_set_selected_destination", &"rooftop_gym")
	_expect(not play.disabled, "A LAN host can still travel to Rooftop Gym.")
	atlas.free()
	# Preserve the transfer restriction for an explicitly solo destination.
	atlas = (load("res://ui/menu/atlas/atlas_preview.tscn") as PackedScene).instantiate() as Control
	atlas.set("catalog_path", "res://tests/fixtures/solo_atlas.json")
	root.add_child(atlas)
	await _frames(5)
	atlas.call("set_region_transfer_mode", true)
	play = atlas.find_child("LaunchButton", true, false) as BaseButton
	_expect(play != null and play.disabled, "A LAN host cannot travel to a solo destination.")
	atlas.free()


func _check_plot() -> void:
	_expect(get_nodes_in_group(&"fence_bay").size() == 22, "22 fence bays.")
	_expect(get_nodes_in_group(&"fence_post").size() == 23, "23 fence posts.")
	_expect(_runner.global_position.distance_to(Vector3(0, 0, -2.35)) < 0.2, "Spawns beside the bed, on the floor.")
	_expect(not _sign.is_in_range(), "No prompt at spawn.")


func _walk_to_sign() -> void:
	_face(Vector3.BACK)
	Input.action_press(&"move_forward")
	for frame in 400:
		await physics_frame
		if _runner.global_position.z >= 1.2:
			break
	Input.action_release(&"move_forward")
	_expect(_runner.global_position.z >= 1.1, "Walks out through the doorway, reached z %.2f." % _runner.global_position.z)
	await _frames(30)
	await _shot("02-garden")
	_face(Vector3.RIGHT)
	Input.action_press(&"move_forward")
	for frame in 200:
		await physics_frame
		if _runner.global_position.x >= 0.6:
			break
	Input.action_release(&"move_forward")
	await _frames(40)
	_expect(_sign.is_in_range(), "Prompt shows on the pad at %s." % _runner.global_position)
	await _shot("03-sign")


func _check_arranging() -> void:
	var camera := root.get_camera_3d()
	var waiting := _runner.global_position
	await _tap_key(KEY_E)
	await _frames(40)
	_expect(_view.is_settled(), "E opens the arranging view.")
	var layout: BuildLayout = _level.get("layout")
	var visitor: Dictionary = layout.get("_visitor")
	_expect(not visitor.is_empty() and (visitor.get("centre", Vector2.INF) as Vector2).distance_to(
		Vector2(waiting.x, waiting.z)) < 0.05, "The arranging view reserves Chibi's actual standing spot.")
	_expect(root.get_camera_3d() != camera, "The build camera takes over.")
	_expect(root.get_camera_3d().projection == Camera3D.PROJECTION_PERSPECTIVE, "The overhead view has depth.")
	_expect_cut({"South": true, "East": true, "North": false, "West": false})
	await _shot("04-arrange")
	var focus := _view.focus
	Input.action_press(&"move_forward")
	await _frames(20)
	Input.action_release(&"move_forward")
	_expect(_view.focus.distance_to(focus) > 0.1, "WASD pans the view.")
	_expect(_runner.global_position.distance_to(waiting) < 0.05, "Chibi waits while the view moves.")
	var size := _view.view_size
	for step in 8:
		_view.zoom_by(0.88, root.get_visible_rect().size * 0.4)
	_expect(_view.view_size < size * 0.5, "Zooms in.")
	await _frames(4)
	await _shot("05-zoomed")
	_view.frame_plot()
	await _check_panning()
	await _check_camera_controls()
	await _tap_key(KEY_ESCAPE)
	await _frames(40)
	_expect(not _view.active, "Esc leaves the view.")
	_expect(layout.get("_visitor") == null, "Leaving releases the standing spot.")
	_expect(root.get_camera_3d() == camera, "The runner camera returns.")
	_expect(not paused, "The leaving press does not also open the journal.")
	_expect_cut({"South": false, "East": false, "North": false, "West": false})
	_expect(_sign.is_in_range(), "Chibi is still by the sign.")
	await _tap_key(KEY_E)
	await _frames(40)
	_expect(_view.is_settled(), "The view opens a second time.")
	_view.leave()
	await _frames(40)
	var before := _runner.global_position
	Input.action_press(&"move_forward")
	await _frames(20)
	Input.action_release(&"move_forward")
	_expect(_runner.global_position.distance_to(before) > 0.2, "Movement works again afterwards.")


## Panning goes across the floor the way it is asked, at any turn and tilt.
func _check_panning() -> void:
	var first_yaw := _view.yaw
	var first_pitch := _view.pitch
	var middle := Vector3(0.0, 0.0, 0.5)
	_view.pitch = BuildView.MIN_PITCH
	await _frames(40)
	var travelled: Array[float] = []
	for action: StringName in [&"move_forward", &"move_right"]:
		_view.focus = middle
		Input.action_press(action)
		_view._process(0.05) # A fixed step, since headless frame times vary.
		Input.action_release(action)
		travelled.append(_view.focus.distance_to(middle))
	_expect(travelled[0] < travelled[1] * 1.3 and travelled[1] < travelled[0] * 1.3,
			"At a low tilt W covers as much floor as D: %s" % [travelled])

	for view_yaw: float in [BuildView.FIRST_YAW, deg_to_rad(-70.0)]:
		_view.yaw = view_yaw
		await _frames(40)
		_view.focus = middle
		_view.pan_screen(Vector2(0.0, -1.0))
		var heading := (_view.focus - middle).normalized()
		var strayed := 0.0
		for step in 200:
			var before := _view.focus
			_view.pan_screen(Vector2(0.0, -10.0))
			var moved := _view.focus - before
			strayed = maxf(strayed, (moved - heading * moved.dot(heading)).length())
		_expect(strayed < 0.001, "The edge stops the view instead of sliding it aside: %.3f" % strayed)
		var edge := _view.focus
		_view.pan_screen(Vector2(0.0, 10.0))
		_expect(_view.focus.distance_to(edge) > 0.05, "Panning back leaves the edge.")
	_view.yaw = first_yaw
	_view.pitch = first_pitch
	await _frames(40)
	_view.frame_plot()


func _check_camera_controls() -> void:
	var yaw := _view.yaw
	await _drag(MOUSE_BUTTON_MIDDLE, Vector2(-120, 0))
	_expect(absf(angle_difference(yaw, _view.yaw)) > 0.5, "Dragging the wheel rotates the view.")
	var pitch := _view.pitch
	await _drag(MOUSE_BUTTON_MIDDLE, Vector2(0, 60))
	_expect(_view.pitch > pitch + 0.2, "Dragging the wheel tilts the view.")
	var focus := _view.focus
	await _drag(MOUSE_BUTTON_RIGHT, Vector2(90, 40))
	_expect(_view.focus.distance_to(focus) > 0.2, "Right-drag moves the view.")
	yaw = _view.yaw
	await _drag(MOUSE_BUTTON_RIGHT, Vector2(-80, 0), true)
	_expect(absf(angle_difference(yaw, _view.yaw)) > 0.3, "Ctrl + right-drag rotates for trackpads.")
	var size := _view.view_size
	await _hold_key(KEY_Z, 20)
	_expect(_view.view_size < size, "Z zooms in.")
	size = _view.view_size
	await _hold_key(KEY_X, 20)
	_expect(_view.view_size > size, "X zooms out.")

	_view.yaw = PI * 0.75 # From the north-east.
	_view.pitch = BuildView.FIRST_PITCH
	_view.frame_plot()
	await _frames(30)
	_expect_cut({"East": true, "North": true, "South": false, "West": false})
	await _shot("06-turned")
	await _tap_key(KEY_HOME)
	_expect_cut({"East": false, "North": false, "South": false, "West": false})
	await _tap_key(KEY_END)
	await _tap_key(KEY_END)
	_expect_cut({"East": true, "North": true, "South": true, "West": true})
	await _shot("07-walls-down")
	await _tap_key(KEY_HOME)
	_expect(_view.walls == BuildView.Walls.CUTAWAY, "Home steps the walls back up.")
	pitch = _view.pitch
	await _tap_key(KEY_T)
	await _frames(30)
	_expect(_view.pitch > deg_to_rad(88.0), "T looks straight down.")
	_view.frame_plot()
	await _shot("08-top-down")
	await _tap_key(KEY_T)
	_expect(is_equal_approx(_view.pitch, pitch), "T again restores the angle.")
	(_view.find_child("Controls", true, false) as Button).pressed.emit()
	await _frames(10)
	await _shot("09-controls")
	var card := _view.find_child("ControlsCard", true, false) as Control
	_expect(card.visible, "Controls shows the reminder card.")
	await _tap_key(KEY_ESCAPE)
	_expect(not card.visible and _view.active, "Esc closes the card first.")


func _drag(button: MouseButton, by: Vector2, ctrl := false) -> void:
	var from := root.get_visible_rect().size * 0.4
	await _mouse_button(button, from, true, ctrl)
	var motion := InputEventMouseMotion.new()
	motion.position = from + by
	motion.global_position = motion.position
	motion.relative = by
	root.push_input(motion, true)
	await process_frame
	await _mouse_button(button, from + by, false, ctrl)
	await _frames(20)


func _mouse_button(button: MouseButton, at: Vector2, pressed: bool, ctrl: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = at
	event.global_position = at
	event.pressed = pressed
	event.ctrl_pressed = ctrl
	root.push_input(event, true)
	await process_frame


func _hold_key(code: Key, frames: int) -> void:
	await _send_key(code, true)
	await _frames(frames)
	await _send_key(code, false)


func _expect_cut(expected: Dictionary) -> void:
	for side: String in expected:
		var stub := _level.get_node("HomeShell/Walls/%s/Stub" % side) as Node3D
		_expect(stub.visible == expected[side], "%s wall cutaway should be %s." % [side, expected[side]])


## Sprint and jump at every edge and corner with the safety respawn switched off.
func _check_containment() -> void:
	_level.set_physics_process(false)
	var attempts := [
		[Vector3(-3.3, 0, 5.3), Vector3(-1, 0, 1)], [Vector3(3.3, 0, 5.3), Vector3(1, 0, 1)],
		[Vector3(-3.3, 0, 0.7), Vector3(-1, 0, -1)], [Vector3(3.3, 0, 0.7), Vector3(1, 0, -1)],
		[Vector3(0, 0, 4.5), Vector3(0, 0, 1)], [Vector3(-2.5, 0, 3), Vector3(-1, 0, 0)],
		[Vector3(2.5, 0, 3), Vector3(1, 0, 0)], [Vector3(2.6, 0, 1.8), Vector3(0, 0, -1)],
		[Vector3(-2.6, 0, 1.8), Vector3(0, 0, -1)], [Vector3(-1.9, 0.6, -3.2), Vector3(-1, 0, 0)],
		[Vector3(1.5, 0.8, -4.0), Vector3(0, 0, -1)],
	]
	for attempt: Array in attempts:
		_runner.global_position = attempt[0] + Vector3.UP * 0.05
		_runner.velocity = Vector3.ZERO
		_face(attempt[1])
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		var escaped := Vector3.ZERO
		for frame in 240:
			if frame % 30 == 5:
				Input.action_press(&"jump")
			elif frame % 30 == 22:
				Input.action_release(&"jump")
			await physics_frame
			var at := _runner.global_position
			if escaped == Vector3.ZERO and not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), HomeShell.OUTLINE):
				escaped = at
		for action: StringName in [&"move_forward", &"sprint", &"jump"]:
			Input.action_release(action)
		_expect(escaped == Vector3.ZERO, "Escaped from %s toward %s at %s." % [attempt[0], attempt[1], escaped])
		await _frames(20)
	_level.set_physics_process(true)


## The roof is a place to be: Chibi can climb onto it from the garden and hop
## back down, and the boundary still holds from up there.
func _check_roof() -> void:
	_level.set_physics_process(false)
	for x: float in [-2.6, 2.6]:
		await _place(Vector3(x, 0, 1.8))
		_face(Vector3(0, 0, -1))
		var stood := await _run_and_jump(240, func() -> bool:
			return _runner.is_on_floor() and _runner.global_position.y > HomeShell.WALL_HEIGHT)
		_expect(stood, "Chibi did not get onto the roof from x %.1f; ended at %s." % [x, _runner.global_position])
	for direction: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, -1),
			Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		await _place(Vector3(0, 3.4, -2.5))
		_face(direction)
		var escaped := await _run_and_jump(240, func() -> bool:
			var at := _runner.global_position
			return not Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), HomeShell.OUTLINE))
		_expect(not escaped, "Escaped from the roof toward %s at %s." % [direction, _runner.global_position])
	await _place(Vector3(0, 3.4, -2.5))
	_face(Vector3(0, 0, 1))
	var down := await _run_and_jump(240, func() -> bool:
		var at := _runner.global_position
		return _runner.is_on_floor() and at.y < 0.5 and at.z > 0.5)
	_expect(down, "Chibi could not get from the roof back to the garden; ended at %s." % _runner.global_position)
	_level.set_physics_process(true)


func _place(point: Vector3) -> void:
	_player.travel_to(Transform3D(_runner.global_basis, point + Vector3.UP * 0.05))
	await _frames(20)


## Sprints forward, jumping repeatedly, until done answers true or time runs out.
func _run_and_jump(ticks: int, done: Callable) -> bool:
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var met := false
	for tick in ticks:
		if tick % 30 == 5:
			Input.action_press(&"jump")
		elif tick % 30 == 22:
			Input.action_release(&"jump")
		await physics_frame
		if done.call():
			met = true
			break
	for action: StringName in [&"move_forward", &"sprint", &"jump"]:
		Input.action_release(action)
	return met


func _face(direction: Vector3) -> void:
	var yaw := atan2(-direction.x, -direction.z)
	_player.orient_camera_to(Transform3D(Basis(Vector3.UP, yaw), _runner.global_position))


func _tap_key(code: Key) -> void:
	await _send_key(code, true)
	await _send_key(code, false)


func _send_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	await process_frame
	await process_frame


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame


func _shot(shot_name: String) -> void:
	if _capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_capture_dir.path_join(shot_name + ".png"))
