extends "res://tests/sandboxed_test.gd"
## Exercise the actual opening scene with deterministic time steps.
const OPENING := "res://levels/act_i/opening.tscn"
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _open() -> Node:
	var scene: Node = (load(OPENING) as PackedScene).instantiate()
	scene.set("automatic", false)
	root.add_child(scene)
	return scene


func _step(scene: Node, seconds: float) -> void:
	var remaining := seconds
	while remaining > 0.00001:
		var delta := minf(remaining, 0.05)
		scene.call("advance", delta)
		remaining -= delta


func _phase(scene: Node) -> StringName:
	return StringName(scene.get("phase"))


func _wait(scene: Node) -> void:
	_step(scene, 57.1)
	_check(_phase(scene) == &"wait", "Arrival enters free exploration")



func _key(code: Key, pressed: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	root.push_input(event, true)


func _drag_ride(relative: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 1
	touch.position = Vector2(200, 200)
	touch.pressed = true
	root.push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = touch.position + relative
	drag.relative = relative
	root.push_input(drag, true)
	var release := InputEventScreenTouch.new()
	release.index = 1
	release.position = drag.position
	release.pressed = false
	root.push_input(release, true)


func _tap(control: Control) -> void:
	var at := control.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = at
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func _check_camera(expected: Camera3D, phase_name: String) -> void:
	await process_frame
	var active := root.get_camera_3d()
	_check(active == expected, "Active camera during %s" % phase_name)
	if active != null:
		_check(active.global_position.length() > 0.1 and active.global_basis.y.dot(Vector3.UP) > 0.7,
			"Camera has a placed, upright transform during %s" % phase_name)


func _check_photo_framing(scene: Node) -> void:
	var camera: Camera3D = scene.get("photo_camera")
	var stage: Node = scene.get("stage")
	var runner: Node3D = scene.get("runner")
	var old_size := root.size
	var old_scale := root.content_scale_mode
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for size: Vector2i in [Vector2i(1600, 900), Vector2i(844, 390)]:
		root.size = size
		await process_frame
		var bounds := root.get_visible_rect()
		for actor: Node3D in [stage.get("mother"), stage.get("father"), runner]:
			var height := 1.7 if actor == runner else 1.8
			for h: float in [0.02, height]:
				var point := actor.global_position + Vector3.UP * h
				var screen := camera.unproject_position(point)
				_check(not camera.is_position_behind(point) and bounds.has_point(screen),
					"Photo includes %s at %.2fm in %dx%d (screen %s)" % [actor.name, h, size.x, size.y, screen])
	root.size = old_size
	root.content_scale_mode = old_scale


func _run() -> void:
	var scene := _open()
	var photographs := [0]
	scene.connect("photograph_taken", func(_lens: Transform3D, _fov: float) -> void:
		photographs[0] += 1)
	_check(_phase(scene) == &"ride", "Opening begins on the ride")
	var ride: Node = scene.get("ride")
	_check(not bool(scene.get("adaptive_actor").get("hud").get("visible")), "Runner HUD is hidden during the ride")
	_step(scene, 3.0)
	_check(StringName(ride.get("active_gesture")) == &"reach", "Chibi reaches during the first cabin shot")
	_step(scene, 12.0)
	_check(absf(float(ride.get("elapsed")) - 15.0) < 0.1, "Ride advances without input")
	var ride_camera: Camera3D = ride.get_node("Vehicle/Camera")
	var before_look := ride_camera.global_basis
	_drag_ride(Vector2(-500, 0))
	_check(not before_look.is_equal_approx(ride_camera.global_basis), "Touch adjusts the guided ride camera")
	_drag_ride(Vector2(70, 0))
	_check(before_look.is_equal_approx(ride_camera.global_basis), "Touch can return to the guided view")
	var gate_distance := INF
	for _sample in 139:
		_step(scene, 0.25)
		var frame: Transform3D = ride.get("car_frame")
		gate_distance = minf(gate_distance, frame.origin.distance_to(Vector3(-60, 0, 0)))
	_step(scene, 0.2)
	var stopped: Transform3D = ride.get("car_frame")
	_check(gate_distance < 2.0, "Car crosses the surveyed open gate (%.2f m)" % gate_distance)
	_check(stopped.origin.distance_to(Vector3(-8, 0, 5)) < 0.3,
		"Car stops in the surveyed bay at %s" % stopped.origin)
	_check(_phase(scene) == &"ride", "Ride reaches the end of its route before arrival")
	_step(scene, 0.1)
	await _check_camera(scene.get_node("SequenceCamera") as Camera3D, "arrival")
	_step(scene, 7.2)
	_check(_phase(scene) == &"wait", "Looking away still reaches arrival")
	await _check_camera(scene.get("gameplay_camera") as Camera3D, "wait")
	_check(int(scene.get("request_count")) == 0, "Ride never counts as an entry request")
	# Waiting brings the invitation without taking the photograph for the player.
	_step(scene, 60.0)
	_check(bool(scene.get("photo_ready")) and int(scene.get("shutter_count")) == 0,
		"Waiting makes the photo available without forcing it")
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	scene.call("request_photo_join")
	_step(scene, 20.0)
	_check(_phase(scene) == &"inside" and int(scene.get("shutter_count")) == 1,
		"Joining after waiting completes the inside handoff once")
	_step(scene, 10.0)
	_check(int(scene.get("shutter_count")) == 1 and photographs[0] == 1,
		"Completed scene emits exactly one photograph")
	# Replay and wander outside the call radius.
	scene.call("replay")
	_check(_phase(scene) == &"ride" and int(scene.get("shutter_count")) == 0
		and int(scene.get("request_count")) == 0, "Replay resets the opening")
	_wait(scene)
	for _frame in 3:
		await physics_frame
	var player: CharacterBody3D = scene.get("runner")
	var controls: ChibiPlayer = scene.get("adaptive_actor").get("player")
	var ray := PhysicsRayQueryParameters3D.create(player.global_position + Vector3.UP * 5,
		player.global_position - Vector3.UP * 5)
	ray.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	_check(not hit.is_empty(), "Exploration has a collision surface under the player")
	if not hit.is_empty():
		var clearance := player.global_position.y - (hit.position as Vector3).y
		_check(clearance >= -0.1 and clearance < 0.6,
			"Player origin is near the surface grade (%.3f m)" % clearance)
	var before := player.global_position
	controls.set_touch_move(Vector2(1, 0))
	for _frame in 24:
		await physics_frame
		scene.call("advance", 1.0 / 60.0)
	controls.set_touch_move(Vector2.ZERO)
	_check(player.global_position.distance_to(before) > 0.1, "Touch movement drives the real runner")
	scene.call("set_player_position", (scene.get_script().get_script_constant_map()["CALL_CENTER"] as Vector3) + Vector3(6, 0.2, 0))
	for _frame in 12:
		await physics_frame
		scene.call("advance", 1.0 / 60.0)
	_check(int(scene.get("recall_count")) == 0 and _phase(scene) == &"wait",
		"Exploration remains free away from the family")
	_step(scene, 2.0)
	_check(int(scene.get("request_count")) == 0, "Walking never counts as a photo request")
	scene.call("set_player_position", (scene.get_script().get_script_constant_map()["CALL_CENTER"] as Vector3) + Vector3.UP * 0.2)
	_step(scene, 0.2)
	scene.call("set_player_position", (scene.get_script().get_script_constant_map()["CALL_CENTER"] as Vector3) + Vector3(6, 0.2, 0))
	_step(scene, 0.2)
	_check(int(scene.get("recall_count")) == 0, "Returning remains under player control")
	_step(scene, 60.0)
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	scene.call("request_photo_join")
	_step(scene, 20.0)
	_check(_phase(scene) == &"inside" and int(scene.get("shutter_count")) == 1,
		"Wandering completes the same handoff")
	# Use real keyboard events for the three separate requests.
	scene.call("replay")
	_wait(scene)
	_key(KEY_E, true)
	_check(int(scene.get("request_count")) == 1, "E requests entry")
	_key(KEY_E, true, true)
	_check(int(scene.get("request_count")) == 1, "Held key does not repeat requests")
	_key(KEY_E, false)
	_step(scene, 1.5)
	_key(KEY_E, true)
	_key(KEY_E, false)
	_check(int(scene.get("request_count")) == 2 and _phase(scene) == &"wait", "Second press stays in exploration")
	_step(scene, 1.5)
	_key(KEY_E, true)
	_key(KEY_E, false)
	_check(_phase(scene) == &"wait" and bool(scene.get("photo_ready")), "Third request makes the photo available")
	scene.call("request_photo_join")
	_check(_phase(scene) == &"wait", "Joining requires standing near the family")
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	_key(KEY_E, true)
	_key(KEY_E, false)
	var picker: Control = scene.get("photo_choices")
	_check(picker.get_node("PosePicker").visible, "E opens the pose picker near the family")
	picker.call("_select", 1)
	picker.call("cancel_picker")
	_check(_phase(scene) == &"wait" and bool(scene.get("photo_ready")), "Leaving the picker preserves the invitation")
	picker.call("open_picker")
	picker.call("_join_photo")
	_check(_phase(scene) == &"photo" and scene.get("photo_pose") == &"bunny", "Joining starts the selected pose")
	# A movement key held during the handoff must be released before it acts.
	Input.action_press(&"move_forward")
	_step(scene, 3.1)
	await _check_camera(scene.get("photo_camera") as Camera3D, "photo")
	var photo_camera := scene.get("photo_camera") as Camera3D
	var saved_lens: Transform3D = scene.get("photo_lens")
	_check(saved_lens.is_equal_approx(photo_camera.global_transform)
		and is_equal_approx(float(scene.get("photo_fov")), photo_camera.fov),
		"Photograph preserves its lens and field of view")
	await _check_photo_framing(scene)
	_step(scene, 3.9)
	await _check_camera(scene.get_node("SequenceCamera") as Camera3D, "departure")
	_step(scene, 6.1)
	await _check_camera(scene.get_node("SequenceCamera") as Camera3D, "dash")
	_step(scene, 10.0)
	await _check_camera(scene.get("gameplay_camera") as Camera3D, "inside")
	_check(_phase(scene) == &"inside" and int(scene.get("shutter_count")) == 1, "Request route completes once")
	var runner: Node = scene.get("runner")
	if is_instance_valid(runner):
		for _frame in 3:
			await physics_frame
		_check((runner as ShCharacter3D).snapshot().local_intent.is_zero_approx(), "Held movement is guarded at handoff")
		Input.action_release(&"move_forward")
		for _frame in 2:
			await physics_frame
		Input.action_press(&"move_forward")
		for _frame in 2:
			await physics_frame
		_check(not (runner as ShCharacter3D).snapshot().local_intent.is_zero_approx(), "Fresh movement works inside")
	else:
		_check(false, "Inside handoff exposes the playable runner")
	Input.action_release(&"move_forward")
	# Test the third request at the timeout edge, in both orders.
	scene.call("replay")
	_wait(scene)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	_step(scene, 38.0 - float(scene.get("wait_elapsed")) - 0.05)
	scene.call("request_enter")
	_check(bool(scene.get("photo_ready")) and int(scene.get("shutter_count")) == 0,
		"Third request before timeout offers the photo")
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	scene.call("request_photo_join")
	_step(scene, 3.1)
	_check(int(scene.get("shutter_count")) == 1, "Joining after the third request takes one photo")
	_step(scene, 20.0)
	scene.call("replay")
	_wait(scene)
	scene.call("request_enter")
	_step(scene, 1.5)
	scene.call("request_enter")
	_step(scene, 38.0 - float(scene.get("wait_elapsed")) + 0.05)
	scene.call("request_enter")
	_check(bool(scene.get("photo_ready")) and int(scene.get("request_count")) == 2,
		"A request after timeout leaves the invitation available")
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	scene.call("request_photo_join")
	_step(scene, 3.1)
	_check(int(scene.get("shutter_count")) == 1, "Request after timeout cannot duplicate the photo")
	_step(scene, 20.0)
	# Raw touch events go through the actual request button.
	scene.call("replay")
	_wait(scene)
	var button := scene.get_node_or_null("Overlay/Request") as Control
	_check(button != null and button.is_visible_in_tree(), "Touch request button is visible")
	if button != null:
		await process_frame
		await _tap(button)
		_check(int(scene.get("request_count")) == 1, "Touch request reaches the same action")
	_step(scene, 60.0)
	scene.call("set_player_position", Vector3(0, -0.45, 3.5))
	await process_frame
	await _tap(button)
	var touch_picker: Control = scene.get("photo_choices")
	_check(touch_picker.get_node("PosePicker").visible, "Touch opens the pose picker")
	await _tap(touch_picker.get("_join") as Control)
	_step(scene, 20.0)
	_check(_phase(scene) == &"inside" and int(scene.get("shutter_count")) == 1, "Touch route completes")
	scene.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)
