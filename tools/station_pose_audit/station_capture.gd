extends SceneTree
## Render live New Chibi station contact sequences with a side-follow camera.
## Launch through tools/launch.gd. Pass --output=/absolute/path after --.

const GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const SwingSolverScript := preload("res://addons/sh_stations/swing/parkour_swing_solver.gd")
const SLOTS := [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT,
	ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]

var player: ChibiPlayer
var interactor: ChibiStationInteractor
var presenter: ChibiAnimationPresenter
var camera: Camera3D
var output := "/tmp/243station"
var rows: Array[Dictionary] = []
var case_name := ""
var atlas_entry := false
var entry_only := false
var frame_count := 0
var case_start := 0
var last_sample_tick := -1
var capture_images := true
var reverse_view := false
var reverse_rope := false
var hands_view := false
var marks: Array[Dictionary] = []
var turn_at := 4.2
var selected_cases := PackedStringArray(["beam", "rope", "pole", "zip", "sloth", "swing", "trampoline"])
var receiver_modes := PackedStringArray(["on", "off"])
var receiver_mode := "on"
var outcomes: Array[Dictionary] = []
var events: Array[Dictionary] = []
var route_metrics: Dictionary = {}
var failures: Array[String] = []
var intended_move := Vector2.ZERO
var intended_jump := false
var intended_slide := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--entry-only":
			entry_only = true
		if arg == "--atlas":
			atlas_entry = true
		if arg == "--no-images":
			capture_images = false
		if arg == "--reverse-view":
			reverse_view = true
		if arg == "--reverse-rope":
			reverse_rope = true
		if arg == "--hands":
			hands_view = true
		if arg.begins_with("--turn-at="):
			turn_at = float(arg.trim_prefix("--turn-at="))
		if arg.begins_with("--cases="):
			selected_cases = arg.trim_prefix("--cases=").split(",", false)
		if arg.begins_with("--receiver="):
			var mode := arg.trim_prefix("--receiver=")
			receiver_modes = PackedStringArray(["on", "off"]) if mode == "both" else PackedStringArray([mode])
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	Engine.physics_ticks_per_second = 60
	Engine.max_fps = 60
	var gym: Node3D
	if atlas_entry:
		gym = await _enter_atlas()
		if gym == null:
			quit(1)
			return
	else:
		gym = GYM.instantiate() as Node3D
		root.add_child(gym)
		current_scene = gym
	if entry_only:
		quit()
		return
	player = gym.get_node("Player") as ChibiPlayer
	interactor = player.get_node("StationInteractor") as ChibiStationInteractor
	presenter = player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
	player.capture_pointer_on_ready = false
	player.call("_release_mouse_capture")
	player.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	presenter.pose_modifier.use_physics_interpolation = false
	presenter.pose_modifier.modification_processed.connect(_on_modified)
	interactor.station_entered.connect(_on_entered)
	interactor.station_released.connect(_on_released)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 42.0
	if hands_view:
		process_frame.connect(_follow)
	await _ticks(8)
	for mode in receiver_modes:
		if mode not in ["on", "off"]:
			printerr("Unknown receiver mode: ", mode)
			quit(1)
			return
		receiver_mode = mode
		if mode == "on":
			interactor.clear_pose_receiver_override()
		else:
			interactor.set_pose_receiver(null)
		for route in selected_cases:
			if route not in ["beam", "rope", "pole", "zip", "sloth", "swing", "trampoline"]:
				printerr("Unknown station route: ", route)
				quit(1)
				return
			await _route(gym, route)
	interactor.clear_pose_receiver_override()
	var file := FileAccess.open(output.path_join("contacts.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine": Engine.get_version_info(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"resolution": str(root.size), "hands_view": hands_view, "marks": marks,
		"failures": failures, "outcomes": outcomes, "events": events, "rows": rows}, "  "))
	file.close()
	print("station audit: ", rows.size(), " ticks, ", frame_count, " images at ", output)
	if not failures.is_empty():
		printerr("station audit failed: ", failures)
	quit(1 if not failures.is_empty() else 0)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
		# The window can lose focus during movie capture and clear touch input.
		# Restore the scripted controls before the next physics update.
		if is_instance_valid(player):
			player.set_touch_move(intended_move)
			player.set_touch_actions(intended_jump, intended_slide)
		await process_frame


func _set_move(direction: Vector2) -> void:
	intended_move = direction
	player.set_touch_move(direction)


func _set_actions(jump: bool, slide: bool) -> void:
	intended_jump = jump
	intended_slide = slide
	player.set_touch_actions(jump, slide)


func _place(pose: Transform3D) -> void:
	interactor.set_perch_hold_override(false)
	interactor.release_active_station(&"reset")
	_set_move(Vector2.ZERO)
	_set_actions(false, false)
	# Scripted movement uses the world-aligned camera frame for every route.
	# Prevent prior interactive camera input from changing its direction.
	player.set("_camera_yaw", 0.0)
	player.set("_look_accum", Vector2.ZERO)
	player.travel_to(pose)
	await _ticks(6)


func _route(gym: Node3D, route: String) -> void:
	# Starting positions and control thresholds match the Gym integration tests.
	var starts := {
		"rope": Vector3(-8.57, 0.88, -34.45),
		"pole": Vector3(0.0, 0.62, -22.45),
		"zip": Vector3(16.5, 2.92, -22.70),
		"sloth": Vector3(12.0, 2.22, -22.90),
		"swing": Vector3(-11.5, 2.24, -23.25),
	}
	var start: Vector3
	if route == "beam":
		var pad := gym.get_node("Zone4_AerialCircuit/BeamStartPad") as StaticBody3D
		start = pad.global_position + Vector3(0, 0.82, -1.08)
	elif route == "trampoline":
		var tramp := gym.get_node("Zone4_AerialCircuit/Trampoline_01") as Node3D
		start = tramp.global_position + Vector3.UP * 2.35
	else:
		start = starts[route]
	var start_basis := Basis.IDENTITY
	if route == "rope" and reverse_rope:
		start = Vector3(-13.55, 0.88, -39.43)
		start_basis = Basis(Vector3.UP, -PI * 0.5)
	await _place(Transform3D(start_basis, start))
	if route == "swing":
		var swing := gym.get_node("Zone4_AerialCircuit/RopeSwing_01") as ParkourRopeSwing
		swing.reset_fixture()
	case_name = route
	case_start = Engine.get_physics_frames()
	last_sample_tick = -1
	route_tick = 0
	route_metrics = {}
	_mark("start")
	var row_start := rows.size()
	var event_start := events.size()
	match route:
		"beam", "rope":
			await _balance_route(route == "rope")
		"pole":
			await _pole_route()
		"zip", "sloth":
			await _line_route(route == "sloth")
		"swing":
			await _swing_route()
		"trampoline":
			await _trampoline_route()
	var final_position := player.chibi.global_position
	var result := {"case": route, "receiver": receiver_mode, "iterations": route_tick,
		"reverse_rope": route == "rope" and reverse_rope,
		"position": _vec(final_position), "velocity": _vec(player.chibi.velocity), "on_floor": player.chibi.is_on_floor(),
		"active": interactor.has_active_station()}
	var loaded_samples := 0
	var locked_samples := 0
	var brace_samples := 0
	var free_samples := 0
	var peak_y := -INF
	var peak_line := 0.0
	var peak_balance := 0.0
	for i in range(row_start, rows.size()):
		var row := rows[i]
		peak_y = maxf(peak_y, float(row.position[1]))
		peak_line = maxf(peak_line, float(row.line_progress))
		peak_balance = maxf(peak_balance, float(row.progress))
		for contact: Dictionary in row.contacts.values():
			if contact.get("source", "") == "STATION" and contact.loaded:
				loaded_samples += 1
				if contact.get("intent", "") == "LOCKED":
					locked_samples += 1
				elif contact.get("intent", "") == "SOFT_BRACE":
					brace_samples += 1
			elif contact.state == "free":
				free_samples += 1
	var entries: Array[String] = []
	var releases: Array[String] = []
	for i in range(event_start, events.size()):
		var event := events[i]
		if event.event == "entered":
			entries.append(str(event.support).get_file())
		else:
			releases.append(str(event.reason))
	route_metrics.merge({"peak_y": peak_y, "peak_line_progress": peak_line, "peak_balance_progress": peak_balance,
		"station_loaded_slot_samples": loaded_samples, "locked_slot_samples": locked_samples,
		"brace_slot_samples": brace_samples, "free_slot_samples": free_samples,
		"entered_supports": entries, "release_reasons": releases})
	result["metrics"] = route_metrics
	result["success"] = _route_succeeded(route, result)
	if not result.success:
		failures.append("%s (%s) did not complete" % [route, receiver_mode])
	outcomes.append(result)
	print("station audit outcome ", result)
	_mark("end")
	case_name = ""
	_set_move(Vector2.ZERO)
	_set_actions(false, false)
	interactor.clear_perch_hold_override()


func _route_succeeded(route: String, result: Dictionary) -> bool:
	var metrics: Dictionary = result.metrics
	var releases: Array = metrics.release_reasons
	var entries: Array = metrics.entered_supports
	match route:
		"beam", "rope", "zip":
			return not entries.is_empty() and releases.has("completed") and not result.active
		"pole":
			return entries.size() == 5 and releases.count("hopped") == 4 and releases.has("jumped") \
				and result.on_floor and float(result.position[1]) > 2.3
		"sloth":
			return releases.has("jumped") and metrics.has("line_forward") and metrics.has("line_reverse") \
				and float(metrics.line_forward) > float(metrics.line_before) + 0.35 \
				and float(metrics.line_reverse) < float(metrics.line_forward) - 0.35
		"swing":
			return releases.has("jumped") and metrics.get("release_kind", "") == "backflip" \
				and result.on_floor and float(result.position[1]) > 2.1 and float(result.position[2]) < -33.7
		"trampoline":
			var peaks: Array = metrics.get("launch_peaks", [])
			return peaks.size() == 3 and float(peaks[2]) >= 4.6 and result.on_floor \
				and float(result.position[1]) >= 4.19
	return false


var route_tick := 0
var capture_index := 0

func _step(count: int = 1) -> void:
	for _i in count:
		await _ticks(1)
		route_tick += 1
		if not hands_view:
			_follow()
		if capture_images and route_tick % 6 == 0:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if image != null and not image.is_empty():
				image.save_png(output.path_join("%s_%s_%03d.png" % [case_name, receiver_mode, route_tick]))
				frame_count += 1


func _balance_route(bend: bool) -> void:
	interactor.set_perch_hold_override(true)
	_set_move(Vector2.RIGHT if bend and reverse_rope else Vector2.UP)
	var turned := false
	var mounted := false
	var reverse_turn := 0.0
	if bend and reverse_rope:
		var rope := current_scene.get_node("Zone4_AerialCircuit/BalanceRopePractice/BalanceRope") as BalanceRope
		reverse_turn = rope.geometry.bends[0].start - 0.30
	for _i in 420:
		await _step()
		mounted = mounted or interactor.has_active_station()
		var turn_now := interactor.balance_progress < reverse_turn if reverse_rope else interactor.balance_progress > turn_at
		if bend and interactor.has_active_station() and not turned and turn_now:
			_mark("turn_input")
			_set_move(Vector2.DOWN if reverse_rope else Vector2.LEFT)
			turned = true
		if mounted and not interactor.has_active_station():
			break


func _run_to_z(z: float, limit: int) -> void:
	_set_move(Vector2.UP)
	for _i in limit:
		await _step()
		if player.chibi.global_position.z <= z:
			break


func _jump(ticks: int = 2) -> void:
	_set_actions(true, false)
	await _step(ticks)
	_set_actions(false, false)


func _pole_route() -> void:
	await _run_to_z(-22.95, 25)
	await _jump(5)
	await _step(12)
	_set_move(Vector2.ZERO)
	interactor.set_perch_hold_override(true)
	for _i in 55:
		await _step()
		if interactor.perch_phase == ChibiStationInteractor.PerchPhase.PERCHING:
			break
	await _step(6)
	for _hop in 4:
		if interactor.perch_phase != ChibiStationInteractor.PerchPhase.PERCHING:
			return
		_set_move(Vector2.UP)
		await _step(2)
		await _jump()
		_set_move(Vector2.ZERO)
		var hopped := false
		for _i in 65:
			await _step()
			if interactor.perch_phase == ChibiStationInteractor.PerchPhase.HOPPING:
				hopped = true
			if hopped and interactor.perch_phase == ChibiStationInteractor.PerchPhase.PERCHING:
				break
		if not hopped:
			return
		# Allow the landing contact to reach the held state before the next hop.
		await _step(6)
	_set_move(Vector2.UP)
	await _step(2)
	await _jump()
	interactor.set_perch_hold_override(false)
	for _i in 75:
		await _step()
		if player.chibi.is_on_floor() and player.chibi.global_position.z < -39.20:
			break
	await _step(6)


func _line_route(sloth: bool) -> void:
	await _run_to_z(-25.00 if sloth else -25.15, 70)
	await _jump()
	if sloth:
		_set_move(Vector2.ZERO)
	var mode := ChibiStationInteractor.MOVEMENT_MODE_SLOTH_LINE if sloth else ChibiStationInteractor.MOVEMENT_MODE_ZIP_LINE
	for _i in 45:
		await _step()
		if interactor.get_movement_mode() == mode:
			break
	if sloth and interactor.get_movement_mode() == mode:
		await _step(18)
		_set_move(Vector2.UP)
		route_metrics["line_before"] = interactor.line_distance
		await _step(40)
		route_metrics["line_forward"] = interactor.line_distance
		_set_move(Vector2.DOWN)
		await _step(40)
		route_metrics["line_reverse"] = interactor.line_distance
		_set_move(Vector2.ZERO)
		await _jump()
		await _step(8)
	else:
		for _i in 220:
			if interactor.get_movement_mode() != mode:
				break
			await _step()
		_set_move(Vector2.ZERO)
		await _step(60)


func _swing_route() -> void:
	interactor.set_perch_hold_override(true)
	await _run_to_z(-25.85, 80)
	await _jump()
	for _i in 50:
		await _step()
		if interactor.get_movement_mode() == ChibiStationInteractor.MOVEMENT_MODE_ROPE_SWING:
			break
	if interactor.get_movement_mode() != ChibiStationInteractor.MOVEMENT_MODE_ROPE_SWING:
		return
	interactor.set_perch_hold_override(false)
	var swing := interactor.get_active_support() as ParkourRopeSwing
	if swing == null:
		return
	var full_arc := SwingSolverScript.maximum_arc(swing.get_swing_max_angle())
	for _i in 260:
		_set_move(Vector2.UP if interactor.swing_angular_velocity >= 0.0 else Vector2.DOWN)
		await _step()
		if interactor.get_movement_mode() != ChibiStationInteractor.MOVEMENT_MODE_ROPE_SWING:
			return
		var ratio := absf(interactor.swing_angle) / maxf(full_arc, 0.1)
		if interactor.swing_angle > 0.0 and interactor.swing_angular_velocity > 0.55 and ratio >= 0.65 and ratio < 0.90:
			route_metrics["flip_window_ratio"] = ratio
			_set_move(Vector2.UP)
			await _jump()
			route_metrics["release_kind"] = str(interactor.last_swing_release_kind)
			break
	for _i in 120:
		await _step()
		if player.chibi.is_on_floor():
			break
	_set_move(Vector2.ZERO)
	await _step(6)


func _trampoline_route() -> void:
	# Hold Jump through compression and rebound for the three-stage pump.
	_set_actions(true, false)
	var cycles := 0
	var compressing := false
	var airborne := false
	var peaks: Array[float] = []
	var peak := -INF
	for _i in 600:
		await _step()
		if interactor.trampoline_phase == ChibiStationInteractor.TrampolinePhase.COMPRESSING:
			compressing = true
			if cycles == 2:
				_set_move(Vector2.UP)
		elif compressing and interactor.trampoline_phase == ChibiStationInteractor.TrampolinePhase.AIRBORNE:
			airborne = true
			peak = maxf(peak, player.chibi.global_position.y)
			if cycles == 2:
				_set_move(Vector2.UP)
		elif compressing and airborne and not interactor.has_active_station():
			peaks.append(maxf(peak, player.chibi.global_position.y))
			peak = -INF
			cycles += 1
			compressing = false
			airborne = false
			if cycles >= 3:
				break
	_set_actions(false, false)
	route_metrics["launch_peaks"] = peaks
	for _i in 100:
		await _step()
		if player.chibi.is_on_floor() and not interactor.has_active_station():
			break
	_set_move(Vector2.ZERO)
	await _step(6)


func _on_entered(mode: ParkourStationOffer.Mode, support: ParkourStationSupport) -> void:
	if not case_name.is_empty():
		_mark("entered_" + ParkourStationOffer.Mode.keys()[mode])
		events.append({"case": case_name, "receiver": receiver_mode, "tick": Engine.get_physics_frames() - case_start,
			"process_frame": Engine.get_process_frames(), "physics_frame": Engine.get_physics_frames(),
			"event": "entered", "mode": ParkourStationOffer.Mode.keys()[mode],
			"support": str(support.get_path()) if is_instance_valid(support) else ""})


func _on_released(mode: ParkourStationOffer.Mode, reason: StringName) -> void:
	if not case_name.is_empty():
		_mark("released_" + str(reason))
		events.append({"case": case_name, "receiver": receiver_mode, "tick": Engine.get_physics_frames() - case_start,
			"process_frame": Engine.get_process_frames(), "physics_frame": Engine.get_physics_frames(),
			"event": "released", "mode": ParkourStationOffer.Mode.keys()[mode], "reason": str(reason)})


func _mark(label: String) -> void:
	marks.append({"case": case_name, "receiver": receiver_mode, "reverse_rope": case_name == "rope" and reverse_rope,
		"phase": label, "tick": Engine.get_physics_frames() - case_start,
		"process_frame": Engine.get_process_frames(), "physics_frame": Engine.get_physics_frames()})


func _follow() -> void:
	if not is_instance_valid(player) or not is_instance_valid(camera) or case_name.is_empty():
		return
	if root.get_camera_3d() != camera:
		camera.make_current()
	var position := player.chibi.global_position
	var forward := -player.chibi.global_basis.z
	forward.y = 0
	forward = forward.normalized()
	var side := forward.cross(Vector3.UP).normalized() * (-1.0 if case_name == "rope" else 1.0)
	if reverse_view:
		side = -side
	if hands_view:
		var focus := position + Vector3.UP * 1.15
		var receiver := presenter.pose_receiver
		var total := Vector3.ZERO
		var count := 0
		for slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
			if receiver.has_active_or_releasing_pose(slot):
				total += receiver.slot_world_transform(slot).origin
				count += 1
		if count > 0:
			focus = total / float(count)
		var offset := side * 1.55 - forward * 0.48 + Vector3.UP * 0.38
		match case_name:
			"rope":
				var tangent := forward
				var radial := side
				var rope := interactor.get_active_support() as ParkourBalanceRopeCapability
				if rope != null:
					tangent = rope.get_balance_axis_at(interactor.balance_progress)
					var bend := rope.get_balance_bend_at(interactor.balance_progress, 100.0)
					if bend != null:
						radial = rope.get_balance_feet_at(interactor.balance_progress) - bend.center
						radial.y = 0.0
						if radial.length_squared() > 0.0001:
							radial = radial.normalized()
						else:
							radial = tangent.cross(Vector3.UP) * float(bend.turn)
				if reverse_view:
					tangent = -tangent
				offset = (tangent + radial * 0.25 + Vector3.UP * 0.12).normalized() * 1.1
			"zip", "swing":
				offset = forward * 1.05 + side * 0.55 + Vector3.UP * 0.20
			"sloth":
				offset = side * 1.55 - forward * 0.15 - Vector3.UP * 0.18
		camera.global_position = focus + offset
		camera.look_at(focus, Vector3.UP)
		return
	camera.global_position = position + side * 3.0 - forward * 1.15 + Vector3.UP * 1.45
	camera.look_at(position + Vector3.UP * 0.85, Vector3.UP)


func _on_modified() -> void:
	if case_name.is_empty() or Engine.get_physics_frames() == last_sample_tick:
		return
	last_sample_tick = Engine.get_physics_frames()
	var tick := last_sample_tick - case_start
	var receiver := presenter.pose_receiver
	var position := player.chibi.global_position
	var contacts := {}
	for slot in SLOTS:
		var target := receiver.slot_effective_target(slot)
		var entry := {"state": str(receiver.slot_state(slot)), "weight": receiver.slot_weight(slot),
			"token": receiver.slot_token(slot), "transferring": receiver.is_slot_transferring(slot),
			"loaded": receiver.is_slot_loaded(slot)}
		var measured := presenter.pose_modifier.measure_slot_contact_world(slot)
		if measured.valid and slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
			var palm: Transform3D = measured.transform
			entry["palm_position"] = _vec(palm.origin)
			entry["palm_up"] = _vec(palm.basis.y.normalized())
			entry["fingers_forward"] = _vec(-palm.basis.z.normalized())
		if target != null:
			entry["source"] = ShSupportTarget.Source.keys()[target.source]
			entry["intent"] = ShSupportTarget.Intent.keys()[target.intent]
			entry["effective_token"] = target.token
			var support := target.get_support()
			if measured.valid and receiver.has_active_or_releasing_pose(slot):
				var expected := receiver.slot_world_transform(slot)
				var actual: Transform3D = measured.transform
				entry["support"] = str(support.get_path()) if support != null else ""
				entry["local"] = _vec(target.local_transform.origin)
				entry["expected"] = _vec(expected.origin)
				entry["actual"] = _vec(actual.origin)
				entry["error_cm"] = actual.origin.distance_to(expected.origin) * 100.0
				if slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
					entry["target_up"] = _vec(expected.basis.y.normalized())
					entry["target_forward"] = _vec(-expected.basis.z.normalized())
					entry["palm_angle_deg"] = rad_to_deg(actual.basis.y.angle_to(expected.basis.y))
					entry["finger_angle_deg"] = rad_to_deg((-actual.basis.z).angle_to(-expected.basis.z))
				if support != null:
					var support_expected := support.global_transform * target.local_transform
					entry["support_expected"] = _vec(support_expected.origin)
					entry["support_error_cm"] = actual.origin.distance_to(support_expected.origin) * 100.0
		contacts[str(slot)] = entry
	rows.append({"case": case_name, "receiver": receiver_mode,
		"reverse_rope": case_name == "rope" and reverse_rope,
		"receiver_active": interactor.get_pose_receiver() != null,
		"capture_index": capture_index, "tick": tick, "physics_frame": Engine.get_physics_frames(),
		"process_frame": Engine.get_process_frames(),
		"mode": str(interactor.get_movement_mode()), "active": interactor.has_active_station(),
		"progress": interactor.balance_progress, "line_progress": interactor.line_progress,
		"line_distance": interactor.line_distance, "swing_angle": interactor.swing_angle,
		"swing_velocity": interactor.swing_angular_velocity,
		"trampoline_phase": str(interactor.trampoline_phase), "pump_tier": interactor.trampoline_pump_tier,
		"perch_phase": str(interactor.perch_phase), "on_floor": player.chibi.is_on_floor(),
		"position": _vec(position), "velocity": _vec(player.chibi.velocity),
		"animation": str(presenter.get("_requested_state")), "contacts": contacts})
	capture_index += 1


func _vec(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _enter_atlas() -> Node3D:
	var title := str(ProjectSettings.get_setting("application/run/main_scene"))
	if change_scene_to_file(title) != OK:
		return _entry_failed("entry failed near original line 179")
	for i in 3600:
		if current_scene != null and current_scene.scene_file_path == "res://ui/menu/main_menu.tscn":
			break
		await process_frame
	if current_scene == null:
		return _entry_failed("entry failed near original line 185")
	await process_frame
	var play := current_scene.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if play == null:
		return _entry_failed("entry failed near original line 189")
	await _click(_center(play))
	var menu := current_scene
	for i in 3600:
		if menu.get_node_or_null("AtlasPreview") != null:
			break
		await process_frame
	var atlas := menu.get_node_or_null("AtlasPreview") as Control
	if atlas == null:
		return _entry_failed("entry failed near original line 198")
	await create_timer(0.5).timeout
	var viewport := atlas.get_node("DesignCanvas/MapViewport") as Control
	if not await _move_pin_into_view(atlas, viewport, &"character_practice"):
		return _entry_failed("pin not reachable")
	# The bounding-box center may fall on transparent ribbon pixels. Click the
	# portrait, which lies inside the pin's alpha-tested badge.
	var pin_nodes: Dictionary = atlas.get("_pin_nodes")
	var pin := pin_nodes.get(&"character_practice") as Control
	if pin == null:
		return _entry_failed("pin missing")
	await _click(_center(pin.get_node("Portrait") as Control))
	if str(atlas.get("selected_destination_id")) != "character_practice":
		# Headless viewports do not always dispatch pointer hover. Use the pin's
		# keyboard focus path in that case, then accept through the viewport.
		pin.grab_focus()
		await process_frame
		for pressed in [true, false]:
			var accept := InputEventAction.new()
			accept.action = &"ui_accept"
			accept.pressed = pressed
			root.push_input(accept, true)
		await process_frame
	var launch := atlas.get_node("DesignCanvas/Postcard/LaunchButton") as BaseButton
	if launch.disabled or str(atlas.get("selected_destination_id")) != "character_practice":
		return _entry_failed("selection failed: %s disabled=%s" % [atlas.get("selected_destination_id"), launch.disabled])
	await _click(_center(launch))
	for i in 3600:
		if current_scene != null and current_scene.scene_file_path == GYM.resource_path:
			break
		await process_frame
	if current_scene == null or current_scene.scene_file_path != GYM.resource_path:
		return _entry_failed("entry failed near original line 213")
	for i in 180:
		if root.get_node_or_null("AtlasCloudTransition") == null and root.get_node_or_null("TransitionRevealOwner") == null:
			break
		await process_frame
	print("station audit: Title > Play > Atlas > character_practice > Launch reached ", current_scene.scene_file_path)
	return current_scene as Node3D

func _entry_failed(reason: String) -> Node3D:
	printerr("station audit atlas: ", reason)
	return null


func _move_pin_into_view(atlas: Control, map_viewport: Control, destination: StringName) -> bool:
	var viewport_rect := Rect2(Vector2.ZERO, map_viewport.size)
	var min_x := float(atlas.get("map_scroll_min_x"))
	var max_x := float(atlas.get("map_scroll_max_x"))
	var min_y := float(atlas.get("map_scroll_min_y")) if atlas.get("map_scroll_min_y") != null else 0.0
	var max_y := float(atlas.get("map_scroll_max_y"))
	for _attempt in 12:
		var screen_point: Vector2 = atlas.call("get_pin_center_screen", destination)
		var local_point := map_viewport.get_global_transform_with_canvas().affine_inverse() * screen_point
		if viewport_rect.has_point(local_point):
			return true
		var scroll_x := float(atlas.get("map_scroll_x"))
		var scroll_y := float(atlas.get("map_scroll_y"))
		if local_point.x < viewport_rect.position.x and scroll_x > min_x + 0.01:
			await _drag_map_axis(map_viewport, &"x", 1.0)
		elif local_point.x >= viewport_rect.end.x and scroll_x < max_x - 0.01:
			await _drag_map_axis(map_viewport, &"x", -1.0)
		elif local_point.y < viewport_rect.position.y and scroll_y > min_y + 0.01:
			await _drag_map_axis(map_viewport, &"y", 1.0)
		elif local_point.y >= viewport_rect.end.y and scroll_y < max_y - 0.01:
			await _drag_map_axis(map_viewport, &"y", -1.0)
		else:
			return false
	return false


func _drag_map_axis(map_viewport: Control, axis: StringName, direction: float) -> void:
	var transform := map_viewport.get_global_transform_with_canvas()
	var start_local := Vector2.ZERO
	var delta_local := Vector2.ZERO
	if axis == &"x":
		start_local = Vector2(map_viewport.size.x * (0.10 if direction > 0.0 else 0.90), map_viewport.size.y * 0.5)
		delta_local = Vector2(map_viewport.size.x * 0.75 * direction, 0.0)
	else:
		start_local = Vector2(map_viewport.size.x * 0.5, map_viewport.size.y * (0.10 if direction > 0.0 else 0.90))
		delta_local = Vector2(0.0, map_viewport.size.y * 0.75 * direction)
	var start := transform * start_local
	var delta := transform.basis_xform(delta_local)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.position = start
	press.global_position = start
	press.pressed = true
	root.push_input(press, true)
	var motion := InputEventMouseMotion.new()
	motion.position = start + delta
	motion.global_position = start + delta
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = start + delta
	release.global_position = start + delta
	root.push_input(release, true)
	await process_frame


func _click(position: Vector2) -> void:
	for pressed in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		mouse.position = position
		mouse.global_position = position
		mouse.pressed = pressed
		root.push_input(mouse, true)
	await process_frame


func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)
