extends "res://tests/sandboxed_test.gd"
## Stage only the original bank. From the invitation on, the same runner
## crosses the real moss, branch and water one physics tick at a time.
const OPENING := preload("res://levels/act_i/opening.tscn")
var failures := 0
var scene
var story
var route
var path
var player
var touch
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

func _tap(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame
		scene.advance(dt)

func _from_bank(help: bool) -> bool:
	scene._on_ride_finished()
	scene._start_bank()
	scene.advance(12.1)
	scene.set_player_position(scene.trail.mini_point(190, 45, 0))
	for tick in 1200:
		if story.phase == &"offer" and story.armed:
			break
		scene.advance(0.05)
	if not _check(story.phase == &"offer" and story.armed, "Invitation available after the original line"):
		return false
	if help:
		_tap(KEY_E)
		scene.advance(1.65)
		for i in 3:
			_tap(KEY_E)
			scene.advance(0.64)
	_tap(KEY_Q)
	scene.advance(2.5)
	route = story.route
	if not _check(is_instance_valid(route) and route.phase == &"map", "Handback and refusal both lead to the map"):
		return false
	path = route.traversal
	_check(story.took_dipper == help and story.returned_with == (3 if help else 0)
		and route.silk.count == story.returned_with, "The real water stays with the spider")
	scene.advance(1.75)
	_check(scene.sequence_camera.current and scene.bank._paper.visible and route.paper._unfold > 0.99
		and scene.meeting._card._root.visible == false, "The original marked map opens between them")
	_check(scene.sequence_camera.is_position_in_frustum(route.paper._focal), "Home is in frame")
	for tick in 500:
		if route.phase == &"trail":
			break
		scene.advance(0.05)
	return _check(route.phase == &"trail" and scene.gameplay_camera.current
		and not scene.bank._paper.visible and scene.meeting.phase == &"idle", "Walk from the same seat under player control")

func _walk() -> void:
	# Use the fast path on both visits, one ordinary movement input per physics
	# tick. No story clock jumps, forced camera, retry or relocation on trail.
	var state := &"climb"
	var elapsed := 0.0
	var step := 0
	var jump_ticks := 0
	var just_jumped := false
	var old_d := 0.0
	for tick in 22 * Engine.physics_ticks_per_second:
		await physics_frame
		if failures > 0:
			return
		scene.advance(dt)
		if route.phase == &"tree":
			break
		var d: float = path.distance_along
		var stand: bool = path.grounded
		if route.phase != &"trail" or absf(d - old_d) >= 1.5 or path.misses != 0:
			_check(false, "Problem walking at " + String(state))
			return
		old_d = d
		var prior := state
		var move := Vector2.ZERO
		match state:
			&"climb":
				move = Vector2.UP
				if step < 2 and d >= 3.55 + step * 3.0 and stand:
					step += 1
					jump_ticks = 2
				if d >= 15.90:
					move = Vector2.ZERO
					state = &"wait"
			&"wait":
				if path.vine_free and elapsed >= 0.96:
					state = &"arm"
			&"arm":
				if elapsed >= 0.25 and stand:
					touch.set_touch_grip(true)
					touch.set_touch_grip(false)
					if not _check(path.stations.grip_armed, "tap to arm grip"):
						return
					state = &"grip"
			&"grip":
				move = Vector2.UP
				if not just_jumped and stand and d >= 18.85:
					jump_ticks = 2
					just_jumped = true
				if path.stations.has_active_station():
					state = &"swing"
			&"swing":
				var angle: float = path.stations.swing_angle
				var omega: float = path.stations.swing_angular_velocity
				move = Vector2.UP if omega >= 0.0 else Vector2.DOWN
				if angle >= 0.86 and angle <= 1.18 and omega > 0.55:
					jump_ticks = 2
					state = &"flight"
			&"flight":
				move = Vector2.UP
		if state != prior:
			print("WALK ", prior, " -> ", state, " feet=", path.local_feet, " t=", route.since)
			elapsed = 0.0
		else:
			elapsed += dt
		player.set_touch_move(move)
		player.set_touch_actions(jump_ticks > 0, false)
		jump_ticks = maxi(0, jump_ticks - 1)
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	touch.clear_touch_input()
	_check(route.phase == &"tree" and path.has_swung and path.grounded, "Same journey reaches the Tree")

func _run() -> void:
	dt = 1.0 / Engine.physics_ticks_per_second
	scene = OPENING.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	story = scene.hollow
	player = scene.adaptive_actor.player
	touch = scene.adaptive_actor.hud.chibi_input
	if _from_bank(true):
		await _walk()
		if failures == 0:
			await _listen()
	scene.replay()
	_check(scene.phase == &"ride" and story.route == null and player.get_node_or_null("StationInteractor") == null,
		"Replaying the intro detaches the workroom and traversal")
	scene.queue_free()
	for i in 4:
		await process_frame
	print("HOLLOW_COUNCIL ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)

func _listen() -> void:
	var company = route.council
	await _ticks(17)
	if not _check(company.beat == &"arrival" and scene.sequence_camera.current and not path.retry_enabled,
			"Chibi arrives in the middle of a work day"):
		return
	var at: Vector3 = scene.runner.global_position
	_check(not player._controls_enabled, "Hold locomotion without disabling the runner")
	player.set_touch_move(Vector2.RIGHT)
	_tap(KEY_R)
	await _ticks(3)
	player.set_touch_move(Vector2.ZERO)
	_check(at.distance_to(scene.runner.global_position) < 0.08, "Cannot reset the walker during the gathering")
	var held := InputEventKey.new()
	held.keycode = KEY_E
	held.physical_keycode = KEY_E
	held.pressed = true
	root.push_input(held, true)
	var heard := {}
	for i in 930:
		scene.advance(0.05)
		var beat: StringName = company.beat
		if not heard.has(beat) and company.elapsed >= (2.75 if beat == &"stand" else 0.65):
			heard[beat] = company.reply._line
			print("LISTEN ", beat, " ", company.reply._line)
			if beat == &"stand":
				var beside: Vector3 = scene.meeting._pip.global_position - scene.runner.global_position
				_check(absf(beside.y) < 0.09 and beside.x < -0.34 and beside.length() < 0.73
					and company.acting._reach > 0.69, "Pip has crossed the floor to take Chibi’s hand")
		if heard.has(&"offer"):
			break
	var all_beats := true
	for beat in company.BEATS:
		all_beats = all_beats and heard.has(beat)
	_check(all_beats and company.stood_beside and company.heard_elders,
		"The elders speak, listen and answer")
	_check("lost and crying" in str(heard.get(&"stand", ""))
		and "make room for her" in str(heard.get(&"appeal", ""))
		and "stay here" in str(heard.get(&"try", "")),
		"Pip defends Chibi and the elders keep their answer open")
	_check(not company.armed and not company.joined, "Holding an earlier input never chooses for the player")
	held.pressed = false
	root.push_input(held, true)
	scene.advance(0.30)
	if not _check(company.armed and company.reply._take.visible and company.reply._back.visible, "Both answers available"):
		return
	_tap(KEY_Q)
	await _ticks(26)
	_check(company.deferred and not company.joined and company.beat == &"wait"
		and scene.gameplay_camera.current and path.retry_enabled, "Take time without losing the invitation")
	for tick in 100:
		var gap: Vector3 = company.company.builder.global_position - scene.runner.global_position
		gap.y = 0
		if gap.length() < 1.7:
			break
		var heading := gap.normalized().rotated(Vector3.UP, -player._camera_yaw)
		player.set_touch_move(Vector2(heading.x, heading.z) * 0.52)
		await _ticks(1)
	player.set_touch_move(Vector2.ZERO)
	await _ticks(30)
	_check(company.near_builder and company.armed and not company.joined, "Walking closer still leaves the choice to Chibi")
	# In free movement A also means Jump. Only X may confirm while walking.
	var jump := InputEventJoypadButton.new()
	jump.button_index = JOY_BUTTON_A
	for down in [true, false]:
		jump.pressed = down
		root.push_input(jump, true)
	_check(not company.joined, "Jump at the edge of the conversation does not accept")
	await _ticks(74)
	if not _check(company.near_builder and company.armed and path.grounded, "Invitation survives a jump"):
		return
	_tap(KEY_E)
	await _ticks(6)
	_check(company.joined and company.beat == &"follow" and not company.reply.visible
		and scene.gameplay_camera.current and story.returned_with == 3, "Ask to come along after a pause")
	for tick in 56:
		scene.advance(0.05)
	_check(company.company.builder.position.x > 3.45 and path.grounded, "Briar shows the way east")
