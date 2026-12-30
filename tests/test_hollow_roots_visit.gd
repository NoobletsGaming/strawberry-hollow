extends "res://tests/sandboxed_test.gd"
## The later visit is optional. Looking at the mouse must leave the completed
## work and story intact, and both exit paths must restore the walking view.
const OPEN := preload("res://levels/act_i/opening.tscn")
var scene
var failures := 0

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

func _step(seconds: float) -> void:
	while seconds > 0.0001:
		var dt := minf(seconds, 0.05)
		scene.advance(dt)
		seconds -= dt

func _run() -> void:
	var hub := root.get_node("SaveHub")
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(
			OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV)),
			"Disposable test scope"):
		quit(1)
		return
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	scene.trip.disable()
	# Stage a completed bed without writing a journey or replaying the work.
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
	var route = scene.hollow.route
	route._walk()
	route.traversal.restore_east()
	route._arrive()
	var work = route.moss
	work.beat = &"rest"
	work.completed = true
	work.gathered = 2
	work.spent = 2
	work.seams = 2
	work.helped = true
	work.nook.advance(0.0, &"rest", 0.0, 2, Vector3.ZERO, true)
	work._mouse(0.0)
	route.council.finish_return()
	# finish_return is normally followed by release after the host's line.
	# The fixture skips that line, so restore the same walking controls here.
	route.council._release_player()
	route.traversal.at_mark(Vector3(15.56, 2.24, -30.84), 0.0)
	for i in 45:
		await physics_frame
		_step(1.0 / 60.0)
		if route.traversal.grounded:
			break
	_step(0.35)
	print("VISIT FIXTURE beat=", work.beat, " returned=", route.council.returned,
		" grounded=", route.traversal.grounded, " feet=", route.traversal.local_feet,
		" floor=", scene.runner.is_on_floor(), " external=", scene.runner.is_external_control_active(),
		" process=", scene.runner.can_process(),
		" near=", work._close_to(work.nook.BED), " paused=", scene._is_paused(),
		" prompt=", work.reply.first, " armed=", work.armed)
	_check(work.reply.first == "Watch the mouse" and work.armed, "A finished bed offers a quiet visit")
	_tap(KEY_E)
	_step(0.90)
	_check(work._visit >= 0.0 and work._locked and scene.sequence_camera.current, "The watch opens its close view")
	_check(work.mouse._ears[1].rotation.z < -0.55, "The sleeping mouse flicks one ear")
	_tap(KEY_Q)
	_step(0.25)
	_check(work._visit < 0.0 and not work._locked and scene.gameplay_camera.current, "Step back restores the walking view")
	_step(0.35)
	_tap(KEY_E)
	_step(3.80)
	_check(work._visit < 0.0 and not work._locked and scene.gameplay_camera.current,
		"The quiet visit also ends on its own")
	_check(work.beat == &"rest" and work.completed and work.gathered == 2 and work.spent == 2
		and work.seams == 2 and work.helped and route.council.returned, "The visit leaves the completed work intact")
	# Sitting invites the Elder around the table. Leaving sends her back to
	# her station without moving the table or changing the completed task.
	# Approach the stool from the aisle. Its solid seat is above the floor,
	# so standing at its centre would put Chibi on top of it.
	route.traversal.at_mark(Vector3(-2.73, 2.24, -33.15), 0.0)
	for i in 45:
		await physics_frame
		_step(1.0 / 60.0)
		if route.traversal.grounded:
			break
	_step(0.35)
	var table = route.council.commons
	var company = route.council.company
	print("TABLE FIXTURE seat=", table.seat, " grounded=", route.traversal.grounded,
		" feet=", route.traversal.local_feet, " phase=", table.phase)
	_check(table.seat == 3 and route.traversal.grounded, "The near seat can be reached")
	var start: Vector3 = company.elder.position
	table._choose(true)
	_step(0.65)
	_check(company._table_guest and company.elder.position.distance_to(start) > 0.45,
		"The Elder walks toward the table")
	_check(not company.at_table(), "The Elder has not reached the chair yet")
	if not company.host.visible or company.host.position.distance_to(Vector3(-1.70, 2.20, -34.11)) >= 2.1:
		_check(is_zero_approx(table._talk_time), "The first line waits for the Elder to arrive")
	_step(2.8)
	_check(table.phase == &"listen" and company.at_table(),
		"The Elder arrives across from Chibi")
	_step(0.20)
	_check(table._talk_time > 0.0, "The conversation starts when the Elder arrives")
	table._choose(false)
	_step(1.0)
	_check(table.phase == &"" and not company._table_guest, "Standing ends the conversation")
	_step(4.0)
	_check(company.elder.position.distance_to(company.HOME) < 0.03 and not company._table_returning,
		"The Elder walks back to her place")
	_check(work.completed and work.helped and route.council.returned, "The conversation leaves progress intact")
	scene.queue_free()
	for i in 4:
		await process_frame
	print("HOLLOW_ROOTS_VISIT ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
