extends SceneTree
## Render live New Chibi station contact sequences with a side-follow camera.
## Launch through tools/launch.gd. Pass --output=/absolute/path after --.

const GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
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


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--entry-only":
			entry_only = true
		if arg == "--atlas":
			atlas_entry = true
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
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
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	presenter.pose_modifier.use_physics_interpolation = false
	presenter.pose_modifier.modification_processed.connect(_on_modified)
	camera = Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 42.0
	await _ticks(8)
	await _beam(gym)
	await _rope()
	var file := FileAccess.open(output.path_join("contacts.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine": Engine.get_version_info(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"resolution": str(root.size), "rows": rows}, "  "))
	print("station audit: ", rows.size(), " ticks, ", frame_count, " images at ", output)
	quit()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame


func _beam(gym: Node3D) -> void:
	var pad := gym.get_node("Zone4_AerialCircuit/BeamStartPad") as StaticBody3D
	await _place(Transform3D(Basis.IDENTITY, pad.global_position + Vector3(0, 0.82, -1.08)))
	await _record("beam", Vector2.UP, 210, false)


func _rope() -> void:
	await _place(Transform3D(Basis.IDENTITY, Vector3(-8.57, 0.88, -34.45)))
	await _record("rope", Vector2.UP, 420, true)


func _place(pose: Transform3D) -> void:
	interactor.set_perch_hold_override(false)
	interactor.release_active_station(&"reset")
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.travel_to(pose)
	await _ticks(6)


func _record(label: String, direction: Vector2, limit: int, bend: bool) -> void:
	case_name = label
	case_start = Engine.get_physics_frames()
	last_sample_tick = -1
	interactor.set_perch_hold_override(true)
	player.set_touch_move(direction)
	var mounted := false
	var turned := false
	var released := false
	for tick in limit:
		await physics_frame
		await process_frame
		if interactor.has_active_station():
			mounted = true
		if bend and mounted and not turned and interactor.balance_progress > 4.2:
			player.set_touch_move(Vector2.LEFT)
			turned = true
		if mounted and not interactor.has_active_station():
			released = true
		_follow()
		if tick % 6 == 0:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if image != null and not image.is_empty():
				image.save_png(output.path_join("%s_%03d.png" % [label, tick]))
				frame_count += 1
	case_name = ""
	player.set_touch_move(Vector2.ZERO)
	interactor.clear_perch_hold_override()
	print("station audit ", label, " mounted=", mounted, " released=", released, " turned=", turned)


func _follow() -> void:
	var position := player.chibi.global_position
	var forward := -player.chibi.global_basis.z
	forward.y = 0
	forward = forward.normalized()
	var side := forward.cross(Vector3.UP).normalized() * (-1.0 if case_name == "rope" else 1.0)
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
		var target := receiver.slot_target(slot)
		var entry := {"state": str(receiver.slot_state(slot)), "weight": receiver.slot_weight(slot),
			"token": receiver.slot_token(slot)}
		if target != null:
			entry["source"] = ShSupportTarget.Source.keys()[target.source]
			entry["intent"] = ShSupportTarget.Intent.keys()[target.intent]
			var support := target.get_support()
			var measured := presenter.pose_modifier.measure_slot_contact_world(slot)
			if support != null and measured.valid:
				var expected := support.global_transform * target.local_transform
				var actual: Transform3D = measured.transform
				entry["support"] = str(support.get_path())
				entry["local"] = _vec(target.local_transform.origin)
				entry["expected"] = _vec(expected.origin)
				entry["actual"] = _vec(actual.origin)
				entry["error_cm"] = actual.origin.distance_to(expected.origin) * 100.0
		contacts[str(slot)] = entry
	rows.append({"case": case_name, "tick": tick, "physics_frame": Engine.get_physics_frames(),
		"mode": str(interactor.get_movement_mode()), "active": interactor.has_active_station(),
		"progress": interactor.balance_progress, "position": _vec(position),
		"animation": str(presenter.get("_requested_state")), "contacts": contacts})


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
	await _click(atlas.call("get_pin_center_screen", &"character_practice"))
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
