extends "res://tests/sandboxed_test.gd"
## Begin with a settled bed. Walk back on the actual path, hear the promise,
## then reopen at the porch. The player is never moved during the walk.
const OPEN := preload("res://levels/act_i/opening.tscn")
var scene
var failures := 0
var dt := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)
	return ok

func _open() -> void:
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene

func _tick() -> void:
	await physics_frame
	scene.advance(dt)

func _tap(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _toward(route: Node, player: Node, point: Vector3) -> void:
	var direction: Vector3 = point - route.traversal.local_feet
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		direction = direction.normalized().rotated(Vector3.UP, -player._camera_yaw)
		player.set_touch_move(Vector2(direction.x, direction.z) * 0.62)

func _run() -> void:
	dt = 1.0 / Engine.physics_ticks_per_second
	var hub := root.get_node("SaveHub")
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(
			OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV)),
			"Disposable test scope"):
		quit(1)
		return
	var identity := root.get_node("AdventureIdentity")
	_open()
	var record := {
		"stage": "rest", "chibi_id": identity.chibi_id(), "home_adventure_id": identity.home_adventure_id(),
		"took_dipper": false, "returned_with": 0, "beads": [[1.76, 0.6552, 0.036]],
		"gestures": {"climbed": true, "balanced": false, "swung": true,
			"stood_beside": true, "heard_elders": true},
		"deferred": false, "gathered": 2, "spent": 2, "seams": 2, "helped": true, "delegated": false
	}
	if not _check(scene.trip.enabled and scene.trip.read().is_empty()
			and scene.trip._check(record) == "" and scene.trip._save_world() and scene.trip._store(record),
			"Store a settled bed"):
		scene.queue_free()
		quit(1)
		return
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	_open()
	var route = scene.hollow.route
	var council = route.council
	var player = scene.adaptive_actor.player
	for i in 24:
		await _tick()
	if _check(council.return_phase == &"gather_wait" and not council.returned
			and route.moss.completed and scene.trip.read().stage == "rest",
			"The bed is complete and the answer is still open"):
		# Leave midway. The saved work survives and the next visit still
		# requires the walk back, with no promise played early.
		for i in 1500:
			if route.traversal.local_feet.x < 8.0:
				break
			_toward(route, player, Vector3(0.35, 2.2, -32.65))
			await _tick()
		player.set_touch_move(Vector2.ZERO)
		_check(route.traversal.local_feet.x < 8.0 and not council.returned,
			"Leave partway back with the answer still open")
		scene.queue_free()
		await scene.tree_exited
		await process_frame
		_open()
		route = scene.hollow.route
		council = route.council
		player = scene.adaptive_actor.player
		for i in 24:
			await _tick()
		_check(council.return_phase == &"gather_wait" and not council.returned
			and route.traversal.local_feet.x > 12.0, "Continue at the settled bed")
		var last: Vector3 = route.traversal.local_feet
		for i in 3000:
			if council.return_phase != &"gather_wait":
				break
			var feet: Vector3 = route.traversal.local_feet
			if feet.distance_to(last) >= 0.45 or council.returned:
				_check(false, "Walk without a premature answer")
				break
			last = feet
			_toward(route, player, Vector3(0.35, 2.2, -32.65))
			await _tick()
		player.set_touch_move(Vector2.ZERO)
		_check(council.return_phase == &"return_gather" and not council.returned,
			"The discussion begins only when Chibi reaches the porch")
		var heard_verdict := false
		for i in 1000:
			if council.return_phase == &"verdict":
				heard_verdict = true
				_check(not council.returned and "try" in council.reply._line,
					"The promise is spoken on the return")
				break
			await _tick()
		if heard_verdict:
			for i in 1000:
				if council.return_phase == &"done":
					break
				await _tick()
			_check(council.returned and council.return_phase == &"done" and council.company.host.visible
				and scene.gameplay_camera.current and scene.trip.read().stage == "promise",
				"Nell is introduced and the promise is saved")
		else:
			_check(false, "The return reaches the verdict")
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	_open()
	_check(scene.hollow.route.council.returned and scene.hollow.route.council.return_phase == &"done"
		and scene.trip.read().stage == "promise", "Continue does not repeat the promise")
	await _commons()
	scene.queue_free()
	for i in 4:
		await process_frame
	print("HOLLOW_ROOTS_RETURN ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

func _commons() -> void:
	var route = scene.hollow.route
	var player = scene.adaptive_actor.player
	var commons = route.council.commons
	for point: Vector3 in [Vector3(0.0, 2.2, -32.9), Vector3(-1.47, 2.2, -34.9)]:
		for i in 900:
			if Vector2(route.traversal.local_feet.x - point.x, route.traversal.local_feet.z - point.z).length() < 0.14:
				break
			_toward(route, player, point)
			await _tick()
		player.set_touch_move(Vector2.ZERO)
	for i in 35:
		await _tick()
	if not _check(commons.seat >= 0 and commons.card.armed, "A handmade seat offers a place at the table"):
		return
	_tap(KEY_E)
	for i in 75:
		await _tick()
	if not _check(commons.phase == &"listen" and commons.card.armed, "Sit and listen without being forced to speak"):
		return
	_tap(KEY_E)
	for i in 190:
		await _tick()
	if not _check(commons.phase == &"listen", "Chibi can join the conversation and keep listening"):
		return
	_tap(KEY_Q)
	for i in 75:
		await _tick()
	_check(commons.phase == &"" and scene.gameplay_camera.current, "Stand and resume walking")
