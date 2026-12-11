extends SceneTree

const RUNNER_SCENE := preload("res://features/runner/chibi_runner.tscn")
const TOWER_SCENE := preload("res://levels/rooftop_gym/stations/rooftop_climb_tower.tscn")
const WALL_MOTION := preload("res://features/runner/climbing/wall_climb_motion.gd")
const LEDGE_OFFER := preload("res://features/runner/movement/parkour_ledge_anchor_offer.gd")
const NEAR_EDGE := Vector3(-0.24, 1.65, 0.8)

var _fixture := Node3D.new()
var _runner: ParkourController
var _near: StaticBody3D
var _far: StaticBody3D
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.add_child(_fixture)
	_add_box("Floor", Vector3(0, -0.15, 0), Vector3(10, 0.30, 10))
	_near = _add_box("Near", Vector3(-0.825, 0.825, 0), Vector3(1.65, 1.65, 1.6))
	_far = _add_box("Far", Vector3(1.625, 0.90, 0), Vector3(1.45, 1.80, 1.6))
	# Block the side return while leaving the two front ledges and flight path clear.
	_add_box("Blocked side return", Vector3(0.16, 2.10, 0.27), Vector3(0.32, 4.20, 0.65))
	_runner = RUNNER_SCENE.instantiate() as ParkourController
	_fixture.add_child(_runner)
	await _ticks(12)

	await _check_shimmy_pullback()
	await _check_shimmy_commit()
	await _check_plain_target()
	await _check_held_jump_misses_gap()
	await _check_unreachable_gap()
	await _check_touch_gap_jump()
	await _check_preload_cancel()
	await _check_blocked_target()
	await _check_up_mantle()
	await _check_moving_target()
	await _check_removed_target()
	await _check_wall_pullback()

	_release_inputs()
	_fixture.queue_free()
	await _ticks(3)
	print("Shared parkour failures: ", _failures)
	quit(int(_failures > 0))


func _check_shimmy_pullback() -> void:
	if not await _hang():
		return
	var source := _runner.ledge_edge_point
	Input.action_press(&"move_left")
	await _ticks(8)
	_check(_runner.current_state == "LedgeShimmy", "left input begins a supported shimmy")
	Input.action_release(&"move_left")
	await _wait_for_state("LedgeHang", 64)
	_check(_runner.current_state == "LedgeHang" and _runner.ledge_edge_point.distance_to(source) < 0.025,
		"early release returns to the same point on the source ledge")


func _check_plain_target() -> void:
	if not await _hang():
		return
	var stopped := await _move_to_gap()
	_check(stopped and _runner.ledge_edge_point.x > NEAR_EDGE.x + 0.04,
		"Chibi stops at the unsupported gap while the stick remains held")
	await _jump_right()
	var caught := await _press_to_catch(_far)
	_check(caught, "a fresh keyboard press near the target catches the ordinary ledge")
	if caught:
		var facing := _runner.global_basis.z.slide(Vector3.UP).normalized()
		_check(facing.dot(_runner.ledge_wall_normal) > 0.98,
			"the runner aligns to the new ledge before the catch becomes a hang")


func _check_held_jump_misses_gap() -> void:
	if not await _hang():
		return
	await _move_to_gap()
	await process_frame
	_send_key(KEY_SPACE, true)
	var flew := false
	var grabbed := false
	for _tick in 95:
		await _ticks(1)
		flew = flew or _runner.get_contact_snapshot().committed
		grabbed = grabbed or (_runner.current_state == "LedgeHang" and _runner.ledge_support == _far)
	_send_key(KEY_SPACE, false)
	_check(flew and not grabbed and _runner.current_state == "Locomotion",
		"holding the first Space press lets Chibi fall without catching the target")


func _check_unreachable_gap() -> void:
	var far_position := _far.position
	_far.position.x = 7.0
	await _ticks(2)
	if await _hang():
		await _move_to_gap()
		var last_grip := _runner.global_position
		await _jump_right()
		await _ticks(30)
		_check(_runner.current_state == "LedgeHang" and _runner.ledge_support == _near
			and _runner.global_position.distance_to(last_grip) < 0.025,
			"an unreachable gap leaves Chibi at the last supported grip")
	_far.position = far_position
	await _ticks(2)


func _check_shimmy_commit() -> void:
	if not await _hang():
		return
	var source := _runner.ledge_edge_point
	Input.action_press(&"move_left")
	for tick in 50:
		await _ticks(1)
		if _runner.get_contact_snapshot().committed:
			break
	var reached_catch := _runner.current_state == "LedgeShimmy" and _runner.get_contact_snapshot().committed
	Input.action_release(&"move_left")
	await _wait_for_state("LedgeHang", 40)
	_check(reached_catch and _runner.current_state == "LedgeHang" and _runner.ledge_edge_point.x < source.x - 0.10,
		"release after the shimmy catch completes the transfer")


func _check_touch_gap_jump() -> void:
	if not await _hang(-0.68):
		return
	var input := _runner.chibi_input
	input.set_touch_mode(true)
	input.set_touch_move(Vector2.RIGHT)
	await _ticks(7)
	_check(_runner.current_state == "LedgeShimmy", "touch stick starts a shimmy")
	await _ticks(76)
	input.set_touch_move(Vector2.ZERO)
	await _ticks(3)
	input.set_touch_jump(true)
	await _ticks(2)
	input.set_touch_jump(false)
	_check(await _press_to_catch(_far, true), "two fresh touch Jump taps cross and catch the target")
	input.set_touch_mode(false)


func _check_preload_cancel() -> void:
	var original_far_position := _far.position
	_far.position += Vector3.RIGHT * 0.65
	await _ticks(3)
	if await _hang():
		await _move_to_gap()
		var source := _runner.global_position
		await process_frame
		_send_key(KEY_D, true)
		_send_key(KEY_SPACE, true)
		await _ticks(3)
		_send_key(KEY_SPACE, false)
		_send_key(KEY_D, false)
		var wind_up := _runner.get_contact_snapshot()
		_check(wind_up.phase == &"preload" and not wind_up.committed,
			"long jump exposes a wind-up before takeoff")
		_send_key(KEY_A, true)
		await _ticks(2)
		_send_key(KEY_A, false)
		var returned := await _wait_for_grip(_near)
		_check(returned and _runner.global_position.distance_to(source) < 0.025,
			"reversing during wind-up restores the source hang")
	_far.position = original_far_position
	await _ticks(2)


func _check_blocked_target() -> void:
	var blocker := _add_box("Blocked arc", Vector3(0.46, 2.10, 1.1), Vector3(0.16, 4.2, 2.3))
	await _ticks(2)
	if await _hang():
		await _move_to_gap()
		var source := _runner.ledge_edge_point
		await _jump_right()
		await _ticks(45)
		_check(_runner.current_state == "LedgeHang" and _runner.ledge_support == _near
			and _runner.ledge_edge_point.distance_to(source) < 0.025,
			"an obstacle across the arc leaves Chibi on her source grip")
	blocker.queue_free()
	await _ticks(2)


func _check_up_mantle() -> void:
	if not await _hang(-0.80):
		return
	await process_frame
	_send_key(KEY_W, true)
	_send_key(KEY_SPACE, true)
	await _ticks(2)
	_send_key(KEY_SPACE, false)
	_send_key(KEY_W, false)
	await _ticks(65)
	_check(_runner.is_on_floor() and _runner.global_position.y >= NEAR_EDGE.y - 0.02,
		"W plus Space still pulls up")


func _check_moving_target() -> void:
	var original_far_position := _far.position
	_far.position = Vector3(7, 0.90, 0)
	var moving := AnimatableBody3D.new()
	moving.position = original_far_position
	_add_collision(moving, Vector3(1.45, 1.80, 1.6))
	var offer := LEDGE_OFFER.new()
	offer.position = Vector3(-0.32, 0.90, 0.8)
	moving.add_child(offer)
	_fixture.add_child(moving)
	await _ticks(3)
	if await _hang():
		await _move_to_gap()
		var source_x := _runner.global_position.x
		await _jump_right()
		for tick in 45:
			await _ticks(1)
			if _runner.global_position.x > source_x + 0.29:
				break
		for tick in 8:
			moving.position.x += 0.015
			await _ticks(1)
		if await _press_to_catch(moving):
			var grip := _runner.ledge_edge_point
			moving.position.x += 0.12
			await _ticks(8)
			var expected := grip + Vector3.RIGHT * 0.12
			_check(_runner.ledge_edge_point.distance_to(expected) < 0.035,
				"a caught authored grip follows the moving platform")
		else:
			_check(false, "Chibi catches the authored target after it moves in flight")
	moving.queue_free()
	_far.position = original_far_position
	await _ticks(2)


func _check_removed_target() -> void:
	if not await _hang():
		return
	await _move_to_gap()
	var launch_x := _runner.global_position.x
	await _jump_right()
	for tick in 45:
		await _ticks(1)
		if _runner.global_position.x > launch_x + 0.35:
			break
	_check(_runner.current_state == "LedgeTransfer" and _runner.get_contact_snapshot().committed
		and _runner.global_position.x > launch_x + 0.35, "Chibi leaves the source before target removal")
	_far.queue_free()
	await _ticks(20)
	_check(_runner.current_state == "Locomotion" and _runner.velocity.y < 0.0,
		"a removed destination releases Chibi to airborne movement")


func _check_wall_pullback() -> void:
	var tower := TOWER_SCENE.instantiate() as Node3D
	tower.position = Vector3(12, 0, -8)
	_fixture.add_child(tower)
	_add_box("Tower floor", tower.position + Vector3(0, -0.15, 0), Vector3(10, 0.30, 10))
	_runner.rotation.y = 0.0
	_runner.camera_ctrl.yaw = 0.0
	_runner.reset_for_respawn(tower.to_global(Vector3(0, 0.08, 3.25)))
	await _ticks(16)

	Input.action_press(&"move_forward")
	var wall := _runner._wall_climb
	var count := 0
	var previous := WALL_MOTION.Phase.IDLE
	for tick in 360:
		_runner.chibi_input.set_touch_jump(wall.phase == WALL_MOTION.Phase.HOLD and not _runner.chibi_input.jump_held)
		await _ticks(1)
		if wall.phase == WALL_MOTION.Phase.HOLD and previous != WALL_MOTION.Phase.HOLD:
			count += 1
			if count == 3:
				break
		previous = wall.phase
	Input.action_release(&"move_forward")
	_runner.chibi_input.set_touch_jump(false)
	await _ticks(12)
	_check(count == 3 and wall.phase == WALL_MOTION.Phase.HOLD,
		"Up plus Jump reaches the north tower hold shared by both directions")
	if wall.phase != WALL_MOTION.Phase.HOLD:
		return

	var source_position := _runner.global_position
	var source_contacts := wall.contacts.duplicate(true)
	Input.action_press(&"move_left")
	for tick in 30:
		await _ticks(1)
		if wall.phase == WALL_MOTION.Phase.REACH and wall._elapsed >= wall._duration * 0.35:
			break
	_check(wall.phase == WALL_MOTION.Phase.REACH, "native Left begins a supported wall reach")
	Input.action_release(&"move_left")
	await _ticks(26)
	_check(wall.phase == WALL_MOTION.Phase.HOLD and wall.contacts == source_contacts
		and _runner.global_position.distance_to(source_position) < 0.025,
		"early wall release restores position and grip ownership")


func _hang(x := NEAR_EDGE.x) -> bool:
	_release_inputs()
	_runner.rotation.y = 0.0
	_runner.camera_ctrl.yaw = 0.0
	_runner.reset_for_respawn(Vector3(x, NEAR_EDGE.y - 0.62, NEAR_EDGE.z + 0.49))
	await _ticks(2)
	if _runner.current_state == "Locomotion":
		_runner.try_grab_ledge()
	await _ticks(12)
	var holding := _runner.current_state == "LedgeHang" and _runner.ledge_support == _near
	_check(holding, "fixture reaches the source through normal ledge detection")
	return holding


func _move_to_gap() -> bool:
	_send_key(KEY_D, true)
	await _ticks(65)
	var end_position := _runner.global_position
	await _ticks(20)
	var stopped := _runner.current_state == "LedgeHang" and _runner.ledge_support == _near \
		and _runner.global_position.distance_to(end_position) < 0.025
	_send_key(KEY_D, false)
	await _ticks(3)
	return stopped


func _jump_right() -> void:
	await process_frame
	_send_key(KEY_SPACE, true)
	await _ticks(3)
	_send_key(KEY_SPACE, false)


func _press_to_catch(support: Node3D, touch: bool = false) -> bool:
	for _tick in 65:
		if _runner.current_state == "LedgeTransfer" and _runner._ledge_transfer.can_request_manual_catch():
			if touch:
				_runner.chibi_input.set_touch_jump(true)
				await _ticks(2)
				_runner.chibi_input.set_touch_jump(false)
			else:
				await process_frame
				_send_key(KEY_SPACE, true)
				await _ticks(2)
				_send_key(KEY_SPACE, false)
			return await _wait_for_grip(support)
		await _ticks(1)
	return false


func _send_key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _wait_for_grip(support: Node3D) -> bool:
	for tick in 120:
		await _ticks(1)
		if _runner.current_state == "LedgeHang" and _runner.ledge_support == support:
			return true
	return false


func _wait_for_state(state: String, limit: int) -> void:
	for tick in limit:
		await _ticks(1)
		if _runner.current_state == state:
			break


func _add_box(label: String, position: Vector3, size: Vector3) -> StaticBody3D:
	var platform := StaticBody3D.new()
	platform.name = label
	platform.position = position
	_add_collision(platform, size)
	_fixture.add_child(platform)
	return platform


func _add_collision(platform: PhysicsBody3D, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	platform.add_child(collider)


func _release_inputs() -> void:
	for action in [&"move_left", &"move_right", &"move_forward", &"jump"]:
		Input.action_release(action)
	_runner.chibi_input.clear_touch_input()


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(condition: bool, description: String) -> void:
	print(("PASS: " if condition else "FAIL: ") + description)
	if not condition:
		_failures += 1
