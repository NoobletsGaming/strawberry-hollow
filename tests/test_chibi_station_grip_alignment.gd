extends "res://tests/sandboxed_test.gd"

## Live station grips measured on the evaluated skeleton against the visible
## equipment. Geometry is taken from the equipment meshes and rope centerline.
const GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const SWING_SOLVER := preload("res://addons/sh_stations/swing/parkour_swing_solver.gd")
const HANDS := [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]
const MAX_SURFACE_ERROR := 0.03
const MIN_NORMAL_DOT := 0.70

var player: ChibiPlayer
var interactor: ChibiStationInteractor
var presenter: ChibiAnimationPresenter
var gym: Node3D
var route := ""
var last_frame := -1
var results: Dictionary = {}
var failures := 0
var posts: Array[BalanceRopePost] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	gym = GYM.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	player = gym.get_node("Player") as ChibiPlayer
	interactor = player.get_node("StationInteractor") as ChibiStationInteractor
	presenter = player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
	player.capture_pointer_on_ready = false
	player.call("_release_mouse_capture")
	player.set_process_unhandled_input(false)
	presenter.pose_modifier.use_physics_interpolation = false
	presenter.pose_modifier.modification_processed.connect(_sample)
	var rope := gym.get_node("Zone4_AerialCircuit/BalanceRopePractice/BalanceRope") as BalanceRope
	posts = rope.posts()
	await _ticks(8)
	await _rope_route(false)
	await _rope_route(true)
	await _line_route(false)
	await _line_route(true)
	await _swing_route()
	route = ""
	for key: String in ["rope_left", "rope_right", "zip", "sloth", "swing"]:
		var stats: Dictionary = results.get(key, {})
		var count := int(stats.get("count", 0))
		var error := float(stats.get("error", INF))
		var dot := float(stats.get("dot", -1.0))
		print("%s loaded=%d (L=%d R=%d) max_surface_cm=%.2f max_angle_deg=%.1f worst_frame=%s" % [
			key, count, stats.get("left", 0), stats.get("right", 0), error * 100.0,
			rad_to_deg(acos(clampf(dot, -1.0, 1.0))), stats.get("worst_frame", "missing")])
		print("  worst distance: ", stats.get("distance_sample", {}))
		print("  worst facing: ", stats.get("normal_sample", {}))
		_check(count >= 15, key + " has sustained loaded samples")
		_check(error <= MAX_SURFACE_ERROR, key + " palm stays within 3 cm of equipment")
		_check(dot >= MIN_NORMAL_DOT, key + " palm faces the equipment")
		if key in ["zip", "sloth", "swing"]:
			_check(int(stats.get("left", 0)) >= 15 and int(stats.get("right", 0)) >= 15,
				key + " loads both hands")
		if key in ["zip", "swing"]:
			_check(int(stats.get("paired", 0)) >= 15, key + " loads both grips together")
			_check(float(stats.get("axial_error", INF)) <= 0.035,
				key + " palms remain on their assigned grip lengths")
		elif key == "rope_left":
			_check(int(stats.get("left", 0)) >= 15, "Forward rope turn loads the left hand")
		else:
			_check(int(stats.get("right", 0)) >= 15, "Reverse rope turn loads the right hand")
		if key.begins_with("rope"):
			_check(float(stats.get("sweep", 0.0)) >= 45.0,
				key + " follows at least 45 degrees around one post")
			_check(int(stats.get("lead_out", 0)) > 0, key + " yields through a soft brace")
			print("  guide finger dot=%s elbow step=%s deg elbow pole dot=%s" % [
				stats.get("finger_dot"), stats.get("elbow_step"), stats.get("elbow_dot")])
			_check(float(stats.get("finger_dot", -1.0)) > 0.70,
				key + " fingers remain upright with a slight forward inclination")
			_check(float(stats.get("elbow_step", INF)) < 55.0,
				key + " elbow bend remains continuous")
			_check(float(stats.get("elbow_dot", -1.0)) > 0.70,
				key + " elbow bends below and behind the guide hand")
	_check(int(results.get("free", {}).get("count", 0)) >= 3, "Rope leaves the unused hand free")
	print("Station grip alignment: %d failures" % failures)
	presenter.pose_modifier.modification_processed.disconnect(_sample)
	gym.queue_free()
	current_scene = null
	await process_frame
	await process_frame
	quit(1 if failures else 0)


func _place(position: Vector3, basis := Basis.IDENTITY) -> void:
	route = ""
	interactor.set_perch_hold_override(false)
	interactor.release_active_station(&"reset")
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.set("_camera_yaw", 0.0)
	player.set("_look_accum", Vector2.ZERO)
	player.travel_to(Transform3D(basis, position))
	await _ticks(6)


func _rope_route(reverse: bool) -> void:
	if reverse:
		await _place(Vector3(-13.55, 0.88, -39.43), Basis(Vector3.UP, -PI * 0.5))
	else:
		await _place(Vector3(-8.57, 0.88, -34.45))
	route = "rope_right" if reverse else "rope_left"
	last_frame = -1
	interactor.set_perch_hold_override(true)
	player.set_touch_move(Vector2.RIGHT if reverse else Vector2.UP)
	var mounted := false
	var turned := false
	var turn_at := 4.2
	if reverse:
		var rope := gym.get_node("Zone4_AerialCircuit/BalanceRopePractice/BalanceRope") as BalanceRope
		turn_at = rope.geometry.bends[0].start - 0.30
	for _i in 420:
		await _ticks(1)
		mounted = mounted or interactor.has_active_station()
		if interactor.has_active_station() and not turned 			and (interactor.balance_progress < turn_at if reverse else interactor.balance_progress > turn_at):
			player.set_touch_move(Vector2.DOWN if reverse else Vector2.LEFT)
			turned = true
		if mounted and not interactor.has_active_station():
			break
	_check(mounted and turned, route + " reaches and turns at the post")
	player.set_touch_move(Vector2.ZERO)
	interactor.clear_perch_hold_override()
	await _check_cleared(route)


func _line_route(sloth: bool) -> void:
	await _place(Vector3(12.0, 2.22, -22.90) if sloth else Vector3(16.5, 2.92, -22.70))
	route = "sloth" if sloth else "zip"
	last_frame = -1
	player.set_touch_move(Vector2.UP)
	for _i in 70:
		await _ticks(1)
		if player.chibi.global_position.z <= (-25.0 if sloth else -25.15):
			break
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)
	if sloth:
		player.set_touch_move(Vector2.ZERO)
	var mode := ChibiStationInteractor.MOVEMENT_MODE_SLOTH_LINE if sloth else ChibiStationInteractor.MOVEMENT_MODE_ZIP_LINE
	for _i in 45:
		await _ticks(1)
		if interactor.get_movement_mode() == mode:
			break
	_check(interactor.get_movement_mode() == mode, route + " catches the line")
	if sloth:
		await _ticks(18)
		player.set_touch_move(Vector2.UP)
		await _ticks(40)
		player.set_touch_move(Vector2.DOWN)
		await _ticks(40)
		player.set_touch_move(Vector2.ZERO)
		player.set_touch_actions(true, false)
		await _ticks(2)
		player.set_touch_actions(false, false)
	else:
		await _ticks(180)
	player.set_touch_move(Vector2.ZERO)
	await _check_cleared(route)


func _swing_route() -> void:
	await _place(Vector3(-11.5, 2.24, -23.25))
	var swing := gym.get_node("Zone4_AerialCircuit/RopeSwing_01") as ParkourRopeSwing
	swing.reset_fixture()
	route = "swing"
	last_frame = -1
	interactor.set_perch_hold_override(true)
	player.set_touch_move(Vector2.UP)
	for _i in 80:
		await _ticks(1)
		if player.chibi.global_position.z <= -25.85:
			break
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)
	for _i in 50:
		await _ticks(1)
		if interactor.get_movement_mode() == ChibiStationInteractor.MOVEMENT_MODE_ROPE_SWING:
			break
	var mounted := interactor.get_movement_mode() == ChibiStationInteractor.MOVEMENT_MODE_ROPE_SWING
	_check(mounted, "Swing catches the handle")
	if mounted:
		interactor.set_perch_hold_override(false)
		var arc := SWING_SOLVER.maximum_arc(swing.get_swing_max_angle())
		for _i in 260:
			player.set_touch_move(Vector2.UP if interactor.swing_angular_velocity >= 0.0 else Vector2.DOWN)
			await _ticks(1)
			if interactor.get_movement_mode() != ChibiStationInteractor.MOVEMENT_MODE_ROPE_SWING:
				break
			var ratio := absf(interactor.swing_angle) / maxf(arc, 0.1)
			if interactor.swing_angle > 0.0 and interactor.swing_angular_velocity > 0.55 and ratio >= 0.65 and ratio < 0.90:
				player.set_touch_move(Vector2.UP)
				player.set_touch_actions(true, false)
				await _ticks(2)
				player.set_touch_actions(false, false)
				break
	player.set_touch_move(Vector2.ZERO)
	await _check_cleared(route)


func _check_cleared(label: String) -> void:
	# Allow the optional release blend to finish before checking ownership.
	await _ticks(12)
	var cleared := not interactor.has_active_station()
	for slot: StringName in HANDS:
		var target := presenter.pose_receiver.slot_target(slot)
		if target != null and target.source == ShSupportTarget.Source.STATION:
			cleared = false
	_check(cleared, label + " clears station contacts after release")


func _sample() -> void:
	if route.is_empty() or not interactor.has_active_station():
		return
	var frame := Engine.get_physics_frames()
	if frame == last_frame:
		return
	last_frame = frame
	var receiver := presenter.pose_receiver
	var support := interactor.get_active_support()
	var loaded_hands := 0
	var free_hands := 0
	for side in 2:
		var slot: StringName = HANDS[side]
		var target := receiver.slot_target(slot)
		if target == null or target.source != ShSupportTarget.Source.STATION:
			if route.begins_with("rope") and receiver.slot_state(slot) == ShPoseSlotFsm.STATE_FREE:
				free_hands += 1
			continue
		if route.begins_with("rope") and target.intent == ShSupportTarget.Intent.SOFT_BRACE:
			var rope_stats: Dictionary = results.get(route, {})
			if rope_stats.has("last_locked") and int(rope_stats.last_locked) == side:
				rope_stats.lead_out = int(rope_stats.get("lead_out", 0)) + 1
				results[route] = rope_stats
		if target.intent != ShSupportTarget.Intent.LOCKED or not receiver.is_slot_loaded(slot):
			continue
		loaded_hands += 1
		var sample := _physical_palm(side)
		if sample.is_empty():
			_check(false, route + " evaluated palm missing")
			continue
		var palm: Vector3 = sample.position
		var surface: Dictionary
		if route.begins_with("rope"):
			surface = _post_surface(palm)
		elif route == "zip":
			var line := support as ParkourLine
			var handle := line.get_pulley_node().get_node("Handle") as Node3D
			var mesh := handle.get_node("LeftHandGrip" if side == 0 else "RightHandGrip") as MeshInstance3D
			surface = _cylinder_surface(palm, mesh)
			surface.axial_error = absf(mesh.to_local(palm).y)
		elif route == "sloth":
			surface = _rope_surface(palm, support as ParkourLine)
		else:
			var handle := (support as ParkourRopeSwing).get_swing_handle_node()
			var mesh := handle.get_node("LeftHandGrip" if side == 0 else "RightHandGrip") as MeshInstance3D
			surface = _cylinder_surface(palm, mesh)
			surface.axial_error = absf(mesh.to_local(palm).y)
		if surface.is_empty():
			_check(false, route + " equipment surface missing")
			continue
		var key := route
		var error: float = surface.error
		var dot := (sample.outward as Vector3).dot(surface.normal as Vector3)
		var stats: Dictionary = results.get(key, {"count": 0, "error": 0.0, "dot": 1.0})
		var target_frame := receiver.slot_world_transform(slot)
		var measured_frame: Transform3D = presenter.pose_modifier.measure_slot_contact_world(slot).transform
		var diagnostic := {"frame": frame, "side": side, "progress": interactor.line_progress,
			"balance": interactor.balance_progress, "palm": palm, "outward": sample.outward,
			"surface_normal": surface.normal, "error_cm": error * 100.0, "dot": dot,
			"target_dot": target_frame.basis.y.normalized().dot(surface.normal as Vector3),
			"measured_dot": measured_frame.basis.y.normalized().dot(surface.normal as Vector3),
			"target_error_cm": palm.distance_to(target_frame.origin) * 100.0}
		stats.count = int(stats.count) + 1
		var side_key := "left" if side == 0 else "right"
		stats[side_key] = int(stats.get(side_key, 0)) + 1
		if route in ["zip", "swing"]:
			stats.axial_error = maxf(float(stats.get("axial_error", 0.0)), float(surface.axial_error))
		if route.begins_with("rope"):
			stats.last_locked = side
			_sample_guide_pose(stats, side, support as ParkourStationBalanceSupport, frame, surface.normal as Vector3)
			var post_key := "post_" + str(surface.post)
			if not stats.has(post_key):
				stats[post_key] = surface.normal
			var first_normal: Vector3 = stats[post_key]
			var sweep := rad_to_deg(acos(clampf(first_normal.dot(surface.normal as Vector3), -1.0, 1.0)))
			stats.sweep = maxf(float(stats.get("sweep", 0.0)), sweep)
		if error > float(stats.error):
			stats.error = error
			stats.worst_frame = frame
			stats.distance_sample = diagnostic
		if dot < float(stats.dot):
			stats.dot = dot
			stats.normal_sample = diagnostic
		results[key] = stats
	if route.begins_with("rope") and loaded_hands == 1 and free_hands == 1:
		_count_free()
	if route in ["zip", "swing"] and loaded_hands == 2:
		var paired_stats: Dictionary = results.get(route, {})
		paired_stats.paired = int(paired_stats.get("paired", 0)) + 1
		results[route] = paired_stats


func _physical_palm(side: int) -> Dictionary:
	# Reconstruct the palm from the evaluated wrist and knuckles. This does not
	# use the solver's contact transform or the submitted station target.
	var skeleton := presenter.pose_modifier.get_skeleton()
	var suffix := "l" if side == 0 else "r"
	var hand := skeleton.find_bone("hand_" + suffix)
	var middle := skeleton.find_bone("hand_" + suffix + "_middle_01")
	var index := skeleton.find_bone("hand_" + suffix + "_index_01")
	var pinky := skeleton.find_bone("hand_" + suffix + "_pinky_01")
	if mini(mini(hand, middle), mini(index, pinky)) < 0:
		return {}
	var wrist := skeleton.global_transform * skeleton.get_bone_global_pose(hand).origin
	var knuckle := skeleton.global_transform * skeleton.get_bone_global_pose(middle).origin
	var index_pos := skeleton.global_transform * skeleton.get_bone_global_pose(index).origin
	var pinky_pos := skeleton.global_transform * skeleton.get_bone_global_pose(pinky).origin
	var forward := (knuckle - wrist).normalized()
	var across := (index_pos - pinky_pos).normalized()
	var inward := forward.cross(across).normalized() * (1.0 if side == 0 else -1.0)
	if inward.length_squared() < 0.99:
		return {}
	return {"position": wrist.lerp(knuckle, 0.55) + inward * 0.012, "outward": -inward}


func _sample_guide_pose(stats: Dictionary, side: int, rope: ParkourStationBalanceSupport, frame: int, normal: Vector3) -> void:
	# Measure the rendered joint chain, independently of the contact transform.
	var skeleton := presenter.pose_modifier.get_skeleton()
	var suffix := "l" if side == 0 else "r"
	var upper := skeleton.find_bone("upperarm_" + suffix)
	var lower := skeleton.find_bone("lowerarm_" + suffix)
	var hand := skeleton.find_bone("hand_" + suffix)
	var middle := skeleton.find_bone("hand_" + suffix + "_middle_01")
	if mini(mini(upper, lower), mini(hand, middle)) < 0:
		_check(false, route + " guide joints exist")
		return
	var shoulder := skeleton.global_transform * skeleton.get_bone_global_pose(upper).origin
	var elbow := skeleton.global_transform * skeleton.get_bone_global_pose(lower).origin
	var wrist := skeleton.global_transform * skeleton.get_bone_global_pose(hand).origin
	var knuckle := skeleton.global_transform * skeleton.get_bone_global_pose(middle).origin
	var travel := rope.get_balance_axis_at(interactor.balance_progress).normalized()
	if route == "rope_right":
		travel = -travel
	var finger_direction := (knuckle - wrist).normalized()
	var desired_fingers := (Vector3.UP + travel * 0.25).slide(normal).normalized()
	var finger_dot := finger_direction.dot(desired_fingers)
	stats.finger_dot = minf(float(stats.get("finger_dot", 1.0)), finger_dot)
	var arm_axis := (wrist - shoulder).normalized()
	var bend := (elbow - shoulder).slide(arm_axis).normalized()
	var expected_bend := (-travel * 0.35 + Vector3.DOWN * 0.94 + normal * 0.25).slide(arm_axis).normalized()
	if bend.is_zero_approx() or expected_bend.is_zero_approx():
		return
	stats.elbow_dot = minf(float(stats.get("elbow_dot", 1.0)), bend.dot(expected_bend))
	var previous_key := "elbow_previous_" + str(side)
	var frame_key := "elbow_frame_" + str(side)
	if int(stats.get(frame_key, -2)) == frame - 1:
		var previous: Vector3 = stats[previous_key]
		var step := rad_to_deg(acos(clampf(previous.dot(bend), -1.0, 1.0)))
		stats.elbow_step = maxf(float(stats.get("elbow_step", 0.0)), step)
	stats[previous_key] = bend
	stats[frame_key] = frame


func _post_surface(point: Vector3) -> Dictionary:
	var nearest: Dictionary = {}
	for post in posts:
		var mesh := post.get_node("Grip") as MeshInstance3D
		var candidate := _cylinder_surface(point, mesh)
		candidate.post = str(post.get_path())
		if nearest.is_empty() or float(candidate.error) < float(nearest.error):
			nearest = candidate
	return nearest


func _cylinder_surface(point: Vector3, mesh: MeshInstance3D) -> Dictionary:
	var cylinder := mesh.mesh as CylinderMesh
	var local := mesh.to_local(point)
	var radius := cylinder.top_radius
	var radial := Vector3(local.x, 0.0, local.z)
	var normal := radial.normalized() if radial.length_squared() > 0.0000001 else Vector3.RIGHT
	var surface := Vector3(normal.x * radius, clampf(local.y, -cylinder.height * 0.5, cylinder.height * 0.5), normal.z * radius)
	return {"error": point.distance_to(mesh.to_global(surface)), "normal": (mesh.global_basis * normal).normalized()}


func _rope_surface(point: Vector3, line: ParkourLine) -> Dictionary:
	var nearest := Vector3.ZERO
	var best := INF
	var a := line.get_rope_world_pos_at_t(0.0)
	for i in range(1, 97):
		var b := line.get_rope_world_pos_at_t(float(i) / 96.0)
		var candidate := Geometry3D.get_closest_point_to_segment(point, a, b)
		var distance := point.distance_squared_to(candidate)
		if distance < best:
			best = distance
			nearest = candidate
		a = b
	var normal := (point - nearest).normalized()
	return {"error": absf(sqrt(best) - line.get_line_rope_radius()), "normal": normal}


func _count_free() -> void:
	var stats: Dictionary = results.get("free", {"count": 0})
	stats.count = int(stats.count) + 1
	results["free"] = stats


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", description)
	else:
		print("PASS: ", description)
