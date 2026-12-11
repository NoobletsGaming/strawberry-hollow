extends RefCounted

var _tree: SceneTree
var _gym: Node3D
var _runner: ParkourController
var _check: Callable
var _rounded_cap: StaticBody3D


func run(tree: SceneTree, gym: Node3D, runner: ParkourController, check: Callable) -> void:
	_tree = tree
	_gym = gym
	_runner = runner
	_check = check
	_rounded_cap = gym.get_node("RaisedMeadow/FungusBlock/SolidBody") as StaticBody3D
	await _rounded_cap_shimmy(-1.0)
	await _rounded_cap_shimmy(1.0)
	for bar_name in ["VaultBar_Low", "VaultBar_Med", "VaultBar_High"]:
		var bar := gym.get_node("Zone1_FlowAndSlides/" + bar_name) as StaticBody3D
		for flow in [0.0, 1.0]:
			await _vault_input(bar, flow)
	await _interrupted_vault()
	await _look_up_and_mantle()
	await _blocked_dry_mantle()
	await _directional_ledge_drop(KEY_C, 1.0)
	await _directional_ledge_drop(KEY_CTRL, -1.0)
	await _directional_ledge_drop(KEY_C, 0.0)
	await _directional_ledge_drop(KEY_SPACE, 0.0, KEY_S)
	await _directional_ledge_drop(KEY_SPACE, 1.0, KEY_DOWN)
	await _look_down_and_catch_lower_ledge()
	await _outside_corner()
	await _drop_during_corner()
	await _blocked_pool_mantle()
	_runner.chibi_input.clear_touch_input()
	_runner.reset_for_respawn(Vector3(0.0, 0.10, 6.0))
	await _ticks(3)


func _ticks(count: int) -> void:
	for _tick in count:
		await _tree.physics_frame


func _reset(feet: Vector3, yaw: float = 0.0) -> void:
	_runner.chibi_input.clear_touch_input()
	_runner.reset_for_respawn(feet)
	_runner.rotation.y = yaw
	_runner.camera_ctrl.yaw = yaw
	_runner.camera_ctrl.reset_after_teleport()


func _jump() -> void:
	_runner.chibi_input.set_touch_jump(true)
	await _ticks(1)
	_runner.chibi_input.set_touch_jump(false)


func _clear_capsule() -> bool:
	var active := _runner.collision_shape.shape as CapsuleShape3D
	var capsule := CapsuleShape3D.new()
	capsule.radius = active.radius - 0.004
	capsule.height = active.height - 0.008
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.transform = _runner.collision_shape.global_transform
	query.collision_mask = 5
	query.exclude = [_runner.get_rid()]
	return _runner.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _vault_approach(bar: StaticBody3D, flow: float) -> float:
	var collider := bar.get_node("CollisionShape3D") as CollisionShape3D
	var bar_depth := (collider.shape as BoxShape3D).size.z
	var front := collider.global_position.z + bar_depth * 0.5
	_reset(Vector3(bar.global_position.x, 0.04, front + 2.60))
	await _ticks(8)
	_runner.chibi_input.set_touch_move(Vector2.UP)
	for _tick in 38:
		if _runner.global_position.z <= front + 1.58:
			break
		await _ticks(1)
	_runner.flow_level = flow
	await _jump()
	return front - bar_depth


func _vault_input(bar: StaticBody3D, flow: float) -> void:
	var back := await _vault_approach(bar, flow)
	var vaulted := false
	var clear := true
	for _tick in 100:
		if _runner.current_state == "SpeedVault":
			vaulted = true
			clear = clear and _clear_capsule() and _runner.get_collision_mask_value(1)
		elif vaulted:
			break
		await _ticks(1)
	_check.call(vaulted and clear and _runner.current_state == "Locomotion" and _runner.global_position.z < back - 0.28
		and -_runner.velocity.z >= _runner.config.base_run_speed - 0.01,
		"%s clears the entire capsule from approach to landing (Flow %.1f, state %s, z %.2f)" % [bar.name, flow, _runner.current_state, _runner.global_position.z])


func _interrupted_vault() -> void:
	var bar := _gym.get_node("Zone1_FlowAndSlides/VaultBar_Low") as StaticBody3D
	await _vault_approach(bar, 0.0)
	for _tick in 20:
		if _runner.current_state == "SpeedVault":
			break
		await _ticks(1)
	var entered := _runner.current_state == "SpeedVault"
	var obstacle := _box(Vector3(0.0, 1.60, -0.10), Vector3(1.8, 0.35, 0.12))
	for _tick in 65:
		if _runner.current_state != "SpeedVault":
			break
		await _ticks(1)
	_check.call(entered and _runner.current_state == "Locomotion" and _runner.global_position.z > obstacle.global_position.z and _clear_capsule(),
		"An obstruction added during a vault aborts at a clear pose on its near side")
	obstacle.queue_free()
	await _ticks(2)


func _grab_flat_ledge() -> void:
	_reset(Vector3(-24.0, 0.035, 3.73))
	await _ticks(9)
	_runner.chibi_input.set_touch_move(Vector2.UP)
	await _jump()
	for _tick in 40:
		if _runner.current_state == "LedgeHang":
			break
		await _ticks(1)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)


func _grab_rounded_cap() -> bool:
	_reset(Vector3(-19.528, 0.67, 16.978), deg_to_rad(-45.0))
	await _ticks(12)
	await _jump()
	# _jump waits one physics tick with jump held; wait six more so movement starts
	# seven physics ticks after the jump input, matching the reproduced route.
	await _ticks(6)
	_runner.chibi_input.set_touch_move(Vector2.UP)
	for _tick in 42:
		if _runner.current_state == "LedgeHang":
			_runner.chibi_input.set_touch_move(Vector2.ZERO)
			await _ticks(10)
			return true
		await _ticks(1)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	return false


func _rounded_cap_shimmy(direction: float) -> void:
	var grabbed := await _grab_rounded_cap()
	var valid_start := grabbed and _runner.current_state == "LedgeHang"
	var start := _runner.global_position
	var previous_angle := _rounded_cap_angle()
	var angular_travel := 0.0
	var max_tick_travel := 0.0
	var max_yaw_gap := 0.0
	var normal_samples := 0
	var clear := true
	var no_false_corner := true
	var state_ok := true
	var corner_frames := 0
	var invalid_state_frames := 0
	var same_support := true
	var contact_frames := 0
	var empty_contact_run := 0
	var max_empty_contact_run := 0
	var previous_position := start
	_runner.chibi_input.set_touch_move(Vector2(direction, 0.0))
	for _tick in 120:
		await _ticks(1)
		var state := _runner.current_state
		no_false_corner = no_false_corner and state != "LedgeCorner"
		state_ok = state_ok and state in ["LedgeHang", "LedgeShimmy"]
		corner_frames += int(state == "LedgeCorner")
		invalid_state_frames += int(state not in ["LedgeHang", "LedgeShimmy"])
		clear = clear and _clear_capsule()
		max_tick_travel = maxf(max_tick_travel, previous_position.distance_to(_runner.global_position))
		previous_position = _runner.global_position
		var angle := _rounded_cap_angle()
		angular_travel += angle_difference(previous_angle, angle)
		previous_angle = angle
		var yaw_gap := _rounded_cap_yaw_gap()
		if yaw_gap >= 0.0:
			normal_samples += 1
			max_yaw_gap = maxf(max_yaw_gap, yaw_gap)
		var planted := 0
		for side in 2:
			var contact: Dictionary = _runner.pose_mod.get_hand_press_contact(side)
			if not contact.is_empty():
				planted += 1
				contact_frames += 1
				same_support = same_support and contact.get("support") == _rounded_cap
		if planted == 0:
			empty_contact_run += 1
			max_empty_contact_run = maxi(max_empty_contact_run, empty_contact_run)
		else:
			empty_contact_run = 0
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	var stopped_positions: Array[Vector3] = []
	var stable_both_frames := 0
	for tick in 56:
		await _ticks(1)
		if tick >= 44:
			stopped_positions.append(_runner.global_position)
		var left_contact: Dictionary = _runner.pose_mod.get_hand_press_contact(0)
		var right_contact: Dictionary = _runner.pose_mod.get_hand_press_contact(1)
		if _runner.current_state == "LedgeHang" and not left_contact.is_empty() and not right_contact.is_empty() \
				and left_contact.get("support") == _rounded_cap and right_contact.get("support") == _rounded_cap:
			stable_both_frames += 1
	var stable_position := not stopped_positions.is_empty()
	if not stopped_positions.is_empty():
		for position in stopped_positions:
			stable_position = stable_position and position.distance_to(stopped_positions[0]) < 0.035
	var supported_motion := max_empty_contact_run <= 1 and contact_frames > 0
	var directional_progress := angular_travel * direction > 0.45
	_check.call(valid_start and state_ok and no_false_corner and directional_progress and clear
		and same_support and supported_motion and normal_samples >= 90 and max_yaw_gap < deg_to_rad(20.0)
		and max_tick_travel < 0.10,
		"The mushroom rim shimmy %s follows the cap with clearance, local facing, and continuous planted contact (angle %.2f rad, max gap %.1f deg, empty-contact run %d, corner frames %d, invalid states %d, normals %d, same support %s)"
		% ["right" if direction > 0.0 else "left", angular_travel, rad_to_deg(max_yaw_gap), max_empty_contact_run,
			corner_frames, invalid_state_frames, normal_samples, str(same_support)])
	_check.call(_runner.current_state == "LedgeHang" and stable_both_frames >= 10 and stable_position,
		"Stopping the mushroom rim shimmy %s settles into a still two-hand hang (both-contact frames %d)"
		% ["right" if direction > 0.0 else "left", stable_both_frames])
	var reverse_previous_angle := _rounded_cap_angle()
	var reverse_angular_travel := 0.0
	var reverse_empty_run := 0
	var reverse_max_empty_run := 0
	var reverse_clear := true
	var reverse_no_corner := true
	var reverse_same_support := true
	var reverse_corner_frames := 0
	var reverse_max_yaw_gap := 0.0
	var reverse_normal_samples := 0
	_runner.chibi_input.set_touch_move(Vector2(-direction, 0.0))
	for _tick in 30:
		await _ticks(1)
		reverse_no_corner = reverse_no_corner and _runner.current_state != "LedgeCorner"
		reverse_corner_frames += int(_runner.current_state == "LedgeCorner")
		reverse_clear = reverse_clear and _clear_capsule()
		var angle := _rounded_cap_angle()
		reverse_angular_travel += angle_difference(reverse_previous_angle, angle)
		reverse_previous_angle = angle
		var yaw_gap := _rounded_cap_yaw_gap()
		if yaw_gap >= 0.0:
			reverse_normal_samples += 1
			reverse_max_yaw_gap = maxf(reverse_max_yaw_gap, yaw_gap)
		var planted := 0
		for side in 2:
			var contact: Dictionary = _runner.pose_mod.get_hand_press_contact(side)
			if not contact.is_empty():
				planted += 1
				reverse_same_support = reverse_same_support and contact.get("support") == _rounded_cap
		if planted == 0:
			reverse_empty_run += 1
			reverse_max_empty_run = maxi(reverse_max_empty_run, reverse_empty_run)
		else:
			reverse_empty_run = 0
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_check.call(reverse_no_corner and reverse_clear and reverse_same_support and reverse_max_empty_run <= 1
		and reverse_angular_travel * direction < -0.10 and reverse_normal_samples >= 20
		and reverse_max_yaw_gap < deg_to_rad(20.0),
		"A planted mushroom rim hang reverses the %s shimmy with cap contact and clearance (reverse angle %.2f rad, max gap %.1f deg, empty-contact run %d, corner frames %d, normals %d, same support %s)"
		% ["right" if direction > 0.0 else "left", reverse_angular_travel, rad_to_deg(reverse_max_yaw_gap),
			reverse_max_empty_run, reverse_corner_frames, reverse_normal_samples, str(reverse_same_support)])


func _rounded_cap_angle() -> float:
	var radial := _runner.global_position - _rounded_cap.global_position
	return atan2(radial.x, radial.z)


func _rounded_cap_yaw_gap() -> float:
	var inward := (_rounded_cap.global_position - _runner.global_position).slide(Vector3.UP).normalized()
	if inward.is_zero_approx():
		return -1.0
	var from := _runner.global_position + Vector3.UP * 0.39
	var query := PhysicsRayQueryParameters3D.create(from, from + inward * 1.5, 1, [_runner.get_rid()])
	var hit := _runner.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.collider != _rounded_cap:
		return -1.0
	var normal: Vector3 = hit.normal.slide(Vector3.UP).normalized()
	return _runner.global_basis.z.angle_to(normal)


func _directional_ledge_drop(key: Key, direction: float, down_key: Key = KEY_NONE) -> void:
	await _grab_flat_ledge()
	var ready := _runner.current_state == "LedgeHang"
	if direction != 0.0:
		var move_key := KEY_D if direction > 0.0 else KEY_A
		_set_key(move_key, true)
		for _tick in 40:
			await _ticks(1)
			if _runner.current_state == "LedgeShimmy" and _runner.shimmy_phase >= 0.45:
				break
		ready = ready and _runner.current_state == "LedgeShimmy" and _runner.shimmy_phase >= 0.45
		_set_key(move_key, false)
	var start := _runner.global_position
	if down_key != KEY_NONE:
		_set_key(down_key, true)
	_set_key(key, true)
	# physics_frame is emitted before the runner polls its inputs.
	await _ticks(2)
	if down_key != KEY_NONE:
		_set_key(down_key, false)
	await _ticks(2)
	_set_key(key, false)
	var displacement := _runner.global_position - start
	var carried := absf(displacement.x) < 0.005 if direction == 0.0 else displacement.x * direction > 0.06
	var release_input := OS.get_keycode_string(key)
	if down_key != KEY_NONE:
		release_input = OS.get_keycode_string(down_key) + " + " + release_input
	var ledge_action := "hang" if direction == 0.0 else ("right shimmy" if direction > 0.0 else "left shimmy")
	_check.call(ready and carried and displacement.y < -0.06 and displacement.z > 0.0
		and _runner.current_state == "Locomotion" and _runner.velocity.y < 0.0 and _clear_capsule(),
		"%s drops from a %s with the expected lateral carry (travel %s)" % [release_input, ledge_action, displacement])
	if direction != 0.0:
		await _ticks(9)
		var drift := (_runner.global_position.x - start.x) * direction
		var side_speed := _runner.velocity.x * direction
		_check.call(_runner.current_state == "Locomotion" and not _runner.is_on_floor()
			and _runner.chibi_input.move_vec.is_zero_approx() and drift > 0.26 and side_speed > 0.70,
			"%s keeps the shimmy drop drifting after movement input ends (%.2f m at %.2f m/s)" % [release_input, drift, side_speed])


func _look_down_and_catch_lower_ledge() -> void:
	var upper := _box(Vector3(-24.0, 7.65, 2.0), Vector3(2.0, 0.70, 1.50))
	var lower := _box(Vector3(-24.0, 5.88, 2.05), Vector3(2.0, 0.60, 1.50))
	var lower_edge_y := 6.18
	for catch_lower in [false, true]:
		_reset(Vector3(-24.0, 7.40, 3.15))
		await _ticks(2)
		_check.call(_runner.current_state == "LedgeHang" and _runner.ledge_support == upper, "Stacked ledge fixture starts on the upper grip")
		await _ticks(24)
		var original_position := _runner.global_position
		var camera := _runner.camera_ctrl.active_camera
		var original_view_y := (-camera.global_basis.z).y
		_set_key(KEY_S, true)
		await _ticks(24)
		_check.call(_runner.current_state == "LedgeHang" and _runner.global_position.distance_to(original_position) < 0.01
			and (-camera.global_basis.z).y < original_view_y - 0.12, "S tilts the view down while Chibi keeps the upper grip")
		_set_key(KEY_S, false)
		await _ticks(24)
		_check.call(_runner.current_state == "LedgeHang" and absf((-camera.global_basis.z).y - original_view_y) < 0.06,
			"Releasing S restores the ledge view")
		_set_key(KEY_S, true)
		_set_key(KEY_SPACE, true)
		await _ticks(2)
		if not catch_lower:
			_set_key(KEY_S, false)
		var passed_lower := false
		for _frame in 65:
			if _runner.get_capsule_center().y <= lower_edge_y + 0.34:
				passed_lower = true
				break
			await _ticks(1)
		_check.call(passed_lower and _runner.current_state == "Locomotion" and _runner.velocity.y < 0.0,
			"Holding the first Space press does not catch the lower ledge")
		if catch_lower:
			_set_key(KEY_SPACE, false)
			await _ticks(2)
			_set_key(KEY_SPACE, true)
			await _ticks(2)
			_check.call(_runner.current_state == "LedgeHang" and _runner.ledge_support == lower,
				"A fresh Space press catches the reachable lower ledge")
		else:
			await _ticks(16)
			_check.call(_runner.current_state == "Locomotion" and _runner.get_capsule_center().y < lower_edge_y - 0.50,
				"Without a second press Chibi falls past the lower ledge")
		_set_key(KEY_SPACE, false)
		_set_key(KEY_S, false)
		if not catch_lower:
			for _frame in 100:
				if _runner.current_state == "Locomotion" and _runner.is_on_floor():
					break
				await _ticks(1)
			var landed := _runner.is_on_floor()
			_set_key(KEY_SPACE, true)
			await _ticks(2)
			_set_key(KEY_SPACE, false)
			_check.call(landed and _runner.velocity.y > 0.0, "Landing restores the next normal jump (landed %s, state %s, y %.2f, velocity %.2f)" % [
					landed, _runner.current_state, _runner.global_position.y, _runner.velocity.y,
				])
	upper.queue_free()
	lower.queue_free()
	await _ticks(2)


func _set_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = pressed
	event.ctrl_pressed = key == KEY_CTRL and pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _look_up_and_mantle() -> void:
	await _grab_flat_ledge()
	var held_position := _runner.global_position
	var skeleton := _runner.pose_mod.get_skeleton()
	var head := skeleton.find_bone("head")
	var rest_facing := skeleton.get_bone_global_rest(head).basis.inverse() * (
		skeleton.global_basis.inverse() * (_runner.global_basis * Vector3.FORWARD)
	)
	var sample := {"facing": Vector3.ZERO}
	var record := func() -> void:
		sample.facing = (skeleton.global_basis * skeleton.get_bone_global_pose(head).basis * rest_facing).normalized()
	skeleton.skeleton_updated.connect(record)
	await _ticks(20)
	var neutral_facing: Vector3 = sample.facing

	_set_key(KEY_S, true)
	await _ticks(30)
	_set_key(KEY_S, false)
	var down_facing: Vector3 = sample.facing
	_check.call(absf(down_facing.dot(_runner.global_basis.x)) > 0.55 and down_facing.y < neutral_facing.y - 0.10
		and _runner.global_position.distance_to(held_position) < 0.01, "S turns Chibi's head sideways and down on the ledge")

	_set_key(KEY_W, true)
	await _ticks(30)
	_set_key(KEY_W, false)
	var up_facing: Vector3 = sample.facing
	_check.call(up_facing.y > neutral_facing.y + 0.12 and _runner.current_state == "LedgeHang"
		and _runner.global_position.distance_to(held_position) < 0.01, "W makes Chibi look up without moving")
	skeleton.skeleton_updated.disconnect(record)

	await _jump()
	await _ticks(10)
	var held_after_space := _runner.current_state == "LedgeHang"
	_check.call(held_after_space, "Space alone keeps the same ledge grip")
	_set_key(KEY_W, true)
	await _jump()
	await _ticks(1)
	_set_key(KEY_W, false)
	await _ticks(3)
	_check.call(held_after_space and _runner.current_state == "MantleUp", "W plus Space starts a ledge mantle")
	await _ticks(60)


func _blocked_dry_mantle() -> void:
	await _grab_flat_ledge()
	var hung_clear := _runner.current_state == "LedgeHang" and _clear_capsule()
	var obstacle := _box(Vector3(-24.0, 2.35, 2.72), Vector3(1.5, 0.20, 0.72))
	await _ticks(3)
	_set_key(KEY_W, true)
	await _jump()
	await _ticks(1)
	_set_key(KEY_W, false)
	await _ticks(6)
	_check.call(hung_clear and _runner.current_state == "LedgeHang" and _clear_capsule(),
		"A low ceiling blocks a mantle while Chibi stays clear of the flat ledge")
	obstacle.queue_free()
	await _ticks(3)
	_set_key(KEY_W, true)
	await _jump()
	await _ticks(1)
	_set_key(KEY_W, false)
	await _ticks(60)
	_check.call(_runner.current_state == "Locomotion" and _runner.global_position.y > 1.6,
		"The same ledge mantles onto its support after the ceiling is removed")


func _grab_corner_ledge() -> void:
	_reset(Vector3(-24.55, 0.56, -1.71))
	await _ticks(8)
	_runner.chibi_input.set_touch_move(Vector2.UP)
	await _jump()
	for _tick in 50:
		if _runner.current_state == "LedgeHang":
			break
		await _ticks(1)


func _outside_corner() -> void:
	await _grab_corner_ledge()
	_runner.chibi_input.set_touch_move(Vector2.RIGHT)
	var corner := false
	var clear := true
	for _tick in 210:
		if _runner.current_state in ["LedgeHang", "LedgeShimmy", "LedgeCorner"]:
			clear = clear and _clear_capsule()
		corner = corner or _runner.current_state == "LedgeCorner"
		if corner and _runner.current_state == "LedgeHang":
			break
		await _ticks(1)
	_check.call(corner and clear and _runner.current_state == "LedgeHang"
		and _runner.ledge_wall_normal.dot(Vector3.RIGHT) > 0.7,
		"Steering around the actual ledge tower corner keeps the capsule clear")


func _drop_during_corner() -> void:
	await _grab_corner_ledge()
	_runner.chibi_input.set_touch_move(Vector2.RIGHT)
	for _tick in 140:
		await _ticks(1)
		if _runner.current_state == "LedgeCorner" and _runner._corner_alpha >= 0.45:
			break
	var rounding_corner := _runner.current_state == "LedgeCorner"
	var tangent := (-_runner.global_basis.z).cross(Vector3.UP).normalized()
	var start := _runner.global_position
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_set_key(KEY_C, true)
	await _ticks(4)
	_set_key(KEY_C, false)
	var travel := _runner.global_position - start
	_check.call(rounding_corner and _runner.current_state == "Locomotion"
		and travel.dot(tangent) > 0.03 and travel.y < -0.06 and _clear_capsule(),
		"C keeps Chibi moving around the ledge corner as she drops (travel %s)" % travel)


func _blocked_pool_mantle() -> void:
	var pool := _gym.get_node("Zone5_SlopedSwimPool") as ChibiPool
	var start := pool.to_global(Vector3(15.0, 0.42, 3.06))
	var obstacle := _box(start + Vector3(1.05, 1.4, 0.0), Vector3(1.2, 0.22, 2.0))
	_reset(start, -PI / 2.0)
	await _ticks(50)
	_runner.chibi_input.set_touch_move(Vector2.UP)
	_runner.chibi_input.set_touch_jump(true)
	var stayed_swimming := _runner.current_state == "PoolSwim"
	for _tick in 38:
		await _ticks(1)
		stayed_swimming = stayed_swimming and _runner.current_state == "PoolSwim"
	_check.call(stayed_swimming and _runner.get_active_water() == pool.water_body,
		"A blocked pool climb-out keeps Chibi swimming in the same water body")
	obstacle.queue_free()
	_runner.chibi_input.clear_touch_input()
	await _ticks(3)
	_reset(start, -PI / 2.0)
	await _ticks(50)
	_runner.chibi_input.set_touch_move(Vector2.UP)
	_runner.chibi_input.set_touch_jump(true)
	var mantled := false
	var clear := true
	for _tick in 100:
		await _ticks(1)
		if _runner.current_state == "MantleUp":
			mantled = true
			clear = clear and _clear_capsule()
			_runner.chibi_input.clear_touch_input()
		elif mantled:
			break
	_check.call(mantled and clear and _runner.current_state == "Locomotion",
		"The unobstructed pool exit lifts the whole capsule onto the coping")


func _box(center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	_gym.add_child(body)
	body.global_position = center
	return body
