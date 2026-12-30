extends "res://tests/sandboxed_test.gd"
## The guest-room view is voluntary and leaves the walking, journal and
## album owners unchanged. Stage the room, then use its real prompt.
const OPEN := preload("res://levels/act_i/opening.tscn")
const VIEW := preload("res://features/hollow/home/window_view.gd")
var scene
var failures := 0

class NearbyDesk extends Node3D:
	var phase := &""
	var asks := 0
	var dismissed := false
	func ask(_delta: float) -> bool:
		asks += 1
		return true
	func interrupted() -> void:
		phase = &""
		dismissed = true
	func frame(_delta: float) -> void:
		pass

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)
	return ok

func _tap(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = true
	root.push_input(key, true)
	key.pressed = false
	root.push_input(key, true)

func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
		scene.advance(1.0 / 60.0)

func _run() -> void:
	var hub := root.get_node("SaveHub")
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(
			OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV)),
			"Disposable test scope"):
		quit(1)
		return
	_check(VIEW.mood(7.0) == &"dawn" and VIEW.mood(12.0) == &"day"
		and VIEW.mood(19.0) == &"dusk" and VIEW.mood(23.0) == &"night"
		and VIEW.mood(3.0) == &"night", "The view follows the time of day")
	_check(VIEW.near(VIEW.STAND) and not VIEW.near(VIEW.STAND + Vector3.UP)
		and not VIEW.near(VIEW.STAND + Vector3.RIGHT), "The prompt stays at the window")
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	scene.trip.disable()
	scene._start_bank()
	scene.bank.phase = &"free"
	scene.bank.control_restored = true
	scene.bank._flash.hide()
	scene.meeting.begin()
	scene.meeting.phase = &"clearing"
	scene.meeting.finished = true
	scene._change_phase(&"hollow")
	scene.hollow.begin()
	scene.hollow._leave_clearing()
	# The staged bank skips the normal transition that reveals and enables
	# the runner. Restore the same walking camera used after the council.
	scene.runner.visible = true
	scene._enable_runner()
	var route = scene.hollow.route
	route._walk()
	route.traversal.restore_east()
	route._arrive()
	route.moss.beat = &"rest"
	route.moss.completed = true
	route.council.finish_return()
	route.council._release_player()
	var day = route.day
	day._prepare()
	day._enter(&"home")
	# The album only checks eligibility here. The fixture never writes a page.
	scene.album.opening = scene
	scene.album.trip = scene.trip
	var view = day.window_view
	var mark: Vector3 = route.traversal.to_local(day.house.to_global(VIEW.STAND))
	route.traversal.at_mark(mark, 0.0)
	await _ticks(75)
	print("WINDOW FIXTURE safe=", view._safe(day), " available=", view.available(day),
		" beat=", day.beat, " prompt=", day.reply.first, " armed=", day.armed,
		" feet=", day.house.to_local(scene.runner.global_position), " grounded=", route.traversal.grounded,
		" floor=", scene.runner.is_on_floor(), " external=", scene.runner.is_external_control_active(),
		" camera=", scene.gameplay_camera.current, " visible=", scene.runner.visible,
		" paused=", scene._is_paused(), " garden=", day._garden_problem,
		" preparing=", scene._preparing_bank, " invitation=", scene._invitation_frozen,
		" modal=", scene.adaptive_actor.hud.is_world_modal(), " photo=", scene.photo_choices.previewing())
	if _check(view.available(day) and day.reply.first == "Look out" and day.armed,
			"The guest-room window offers a voluntary look"):
		# The desk and window share an edge of the rug. Its automatic offer
		# must not take over the window's prompt or the active view.
		var desk := NearbyDesk.new()
		day.add_child(desk)
		day.desk = desk
		desk.phase = &"offer"
		await _ticks(14)
		_check(desk.dismissed and desk.asks == 0 and day.reply.first == "Look out",
			"The nearby desk leaves the window prompt free")
		_tap(KEY_E)
		await _ticks(65)
		_check(view.active and day.reply.second == "Look away" and day.armed,
			"The window opens with a way back")
		_check(day.lens.window_shot() and scene.sequence_camera.current,
			"The window has its own framed view")
		_check(desk.asks == 0, "The desk stays closed while looking")
		day.desk = null
		desk.queue_free()
		var hud: TouchControlsHUD = scene.adaptive_actor.hud
		_check(not scene.book.can_open() and not scene.album._ready_for_page(false),
			"Journal and manual saving wait while looking")
		hud.set_menu_open(true)
		_check(not hud.menu_open and not paused, "The shared journal cannot open over the view")
		_tap(KEY_Q)
		await _ticks(8)
		_check(not view.active and scene.book.can_open() and scene.album._ready_for_page(false),
			"Closing the view immediately releases journal and save eligibility")
		hud.set_menu_open(true)
		_check(hud.menu_open and paused, "The journal opens normally after looking")
		hud.set_menu_open(false)
		await _ticks(45)
		_check(scene.gameplay_camera.current, "The walking camera returns after the window")
		if _check(view.begin(day), "The window can be visited again"):
			var drag := InputEventScreenDrag.new()
			drag.relative = Vector2(8.0, 0.0)
			view._input(drag)
			_check(not view.active, "Touch camera movement ends the gentle aim")
		if _check(view.begin(day), "The window can be visited after touch cancellation"):
			var mouse := InputEventMouseMotion.new()
			mouse.relative = Vector2(5.0, 0.0)
			view._input(mouse)
			_check(not view.active, "Mouse camera movement ends the gentle aim")
	_check(day.beat == &"home" and route.council.returned and route.moss.completed,
		"Looking leaves the story and the finished shelter intact")
	# Orbit from just outside the breakfast invitation. The original wall
	# stopped the eye inside the woven doorpost at z = -39.89.
	var porch := Vector3(26.82, 2.24, -38.15)
	var walker = scene.adaptive_actor.player
	var shield: StaticBody3D = day.house.porch_trim
	var solid_layer: int = day.house.walls.collision_layer
	route.traversal.at_mark(porch, atan2(porch.x - 19.62, porch.z + 28.13))
	walker._camera_pitch = -0.16
	await _ticks(48)
	var eye: Vector3 = route.traversal.to_local(scene.gameplay_camera.get_camera_transform().origin)
	_check(scene.gameplay_camera.current and eye.z >= -39.63 and eye.z < -38.7,
		"The spring arm stops in front of the actual porch trim, eye " + str(eye))
	_check(shield.collision_layer == route.traversal.LENS_BIT and shield.collision_mask == 0
		and (shield.collision_layer & walker.chibi.collision_mask) == 0,
		"The porch guard is seen by the camera alone")
	route.traversal.at_mark(day.DOOR + Vector3(0, 0.04, -1.5), 0.0)
	await _ticks(48)
	_check(scene.sequence_camera.current and shield.collision_layer == 0
		and day.house.walls.collision_layer == solid_layer,
		"The room view releases the outside guard without changing walking walls")
	scene.queue_free()
	for i in 4:
		await process_frame
	print("HOLLOW_ROOTS_WINDOW ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
