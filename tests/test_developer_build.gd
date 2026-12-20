extends "res://tests/sandboxed_test.gd"

## Exercise /build in real level compositions, including a local authored world.
## For windowed evidence run through tools/launch.gd with this script and
## -- --capture <existing-directory> after the script argument.

const ROOF := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const HOME := "res://levels/intro_home/intro_home.tscn"
const FIXTURE := "res://tests/fixtures/authored_world"
const LOCAL := "user://authored_worlds/build_298_fixture"
const Loader := preload("res://features/world_loading/authored_world_loader.gd")

var failures: Array[String] = []
var capture_dir := ""


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	var args := OS.get_cmdline_user_args()
	if args.has("--capture") and args.find("--capture") + 1 < args.size():
		capture_dir = args[args.find("--capture") + 1]
	_run.call_deferred()


func _expect(ok: bool, message: String) -> bool:
	if not ok:
		failures.append(message)
		printerr("FAIL ", message)
	return ok


func _run() -> void:
	var roof := (load(ROOF) as PackedScene).instantiate() as Node3D
	root.add_child(roof)
	current_scene = roof
	await _frames(40)
	var roof_player := roof.get_node_or_null("Player") as ChibiPlayer
	var roof_hud := roof.get_node_or_null("AdaptiveSession/TouchControlsHUD") as TouchControlsHUD
	var roof_data := await _exercise(roof, roof_player, roof_hud, "roof")
	_close(roof)
	await _frames(10)
	_copy_fixture()
	var local := await _open_local()
	if local != null:
		var local_player := local.get("runner") as ChibiPlayer
		var local_hud := local.get_node_or_null("TouchControlsHUD") as TouchControlsHUD
		var local_data := await _exercise(local, local_player, local_hud, "local")
		_test_disposable(local, local_data)
		_close(local)
		await _frames(10)
		local = await _open_local()
		if local != null:
			var host := local.find_child("DeveloperBuild", true, false)
			if _expect(host != null, "Local world has a build host on reload"):
				_expect(host.get("layout").to_data() == local_data, "Local placement survives a new world session")
			_close(local)
			await _frames(10)
	roof = (load(ROOF) as PackedScene).instantiate() as Node3D
	root.add_child(roof)
	current_scene = roof
	await _frames(40)
	var host := roof.find_child("DeveloperBuild", true, false)
	if _expect(host != null, "Rooftop has a build host on reload"):
		_expect(host.get("layout").to_data() == roof_data, "Rooftop placement survives and remains isolated from local world")
	_close(roof)
	await _frames(10)
	var home := (load(HOME) as PackedScene).instantiate() as Node3D
	home.set("save_path", "")
	root.add_child(home)
	current_scene = home
	await _frames(40)
	var home_player := home.get("player") as ChibiPlayer
	var home_hud := home.get_node_or_null("TouchControlsHUD") as TouchControlsHUD
	await _exercise(home, home_player, home_hud, "home")
	_close(home)
	await _frames(5)
	print("Developer build: %s" % ("PASS" if failures.is_empty() else "FAIL"))
	quit(0 if failures.is_empty() else 1)


func _test_disposable(level: Node, baseline: Dictionary) -> void:
	var host := level.find_child("DeveloperBuild", true, false)
	if not _expect(host != null, "Local playtest has a build host"):
		return
	var layout := host.get("layout") as BuildLayout
	if not _expect(not layout.ids().is_empty(), "Local playtest has an item to edit"):
		return
	host.call("begin_disposable_playtest")
	layout.remove(layout.ids()[0])
	_expect(layout.to_data() != baseline, "Playtest edits change the temporary arrangement")
	var record := host.get("record") as BuildRecord
	_expect(record != null and record.save_now(), "A save during playtest writes the baseline")
	host.call("reset_disposable_playtest")
	_expect(layout.to_data() == baseline, "Reset restores the playtest baseline")
	layout.remove(layout.ids()[0])
	host.call("end_disposable_playtest")
	_expect(layout.to_data() == baseline, "Ending playtest restores the baseline")


func _exercise(level: Node3D, player: ChibiPlayer, hud: TouchControlsHUD, label: String) -> Dictionary:
	if not _expect(player != null and hud != null, label + " has an Adaptive player and shared HUD"):
		return {}
	# Home uses its existing sign and room layout. Other worlds use the shared host.
	var host: Node = level if label == "home" else level.find_child("DeveloperBuild", true, false)
	if not _expect(host != null, label + " has a build host"):
		return {}
	var session: Node = hud.get("_console_session")
	var registry: Object = session.get("registry")
	var policy := root.get_node("DeveloperConsolePolicy")
	policy.set("developer_mode_enabled_state", false)
	var result: ShConsoleResult = await registry.call("execute_line", "/build", session)
	_expect(not result.succeeded and result.message.contains("developer mode"), label + " denies disabled developer mode")
	policy.set("developer_mode_enabled_state", true)
	result = await registry.call("execute_line", "/build extra", session)
	_expect(not result.succeeded and result.message.contains("Usage"), label + " rejects arguments")
	hud.set_world_modal(true)
	result = await registry.call("execute_line", "/build", session)
	_expect(not result.succeeded and result.message.contains("another view"), label + " denies world modal")
	hud.set_world_modal(false)
	hud.set_lan_multiplayer_active(true)
	result = await registry.call("execute_line", "/build", session)
	_expect(not result.succeeded and result.message.to_lower().contains("solo"), label + " denies LAN")
	hud.set_lan_multiplayer_active(false)
	var view := host.get("build_view") as BuildView
	var builder := host.get("builder") as Builder
	var layout := host.get("layout") as BuildLayout
	if not _expect(view != null and builder != null and layout != null, label + " has shared view and layout"):
		return {}
	var before := layout.to_data()
	var play_camera := root.get_camera_3d()
	var start := player.get_read_view().get_world_position()
	if label == "local":
		hud.set_touch_visible(true)
		await _frames(3)
		var opener := hud.get_node("HUDRoot/TouchConsole") as Button
		_touch(opener.get_global_rect().get_center(), 91)
	else:
		hud.call("_open_console_editor", "/build")
	await _frames(3)
	_expect(bool(hud.get("_console_open")), label + " console opens")
	var console: Node = hud.get("_console_hud")
	if label == "local":
		var input := console.find_child("CommandInput", true, false) as LineEdit
		input.text = "/build"
		input.emit_signal("text_changed", input.text)
		await _frames(3)
		var send := console.find_child("SendCommand", true, false) as Button
		_touch(send.get_global_rect().get_center(), 92)
	else:
		console.emit_signal("submitted", "/build")
	await _frames(60)
	_expect(view.is_settled(), label + " /build opens Arrange")
	_expect(hud.is_gameplay_input_suppressed(), label + " play input is suppressed")
	_expect(root.get_camera_3d() != play_camera, label + " overhead camera is active")
	if label != "home":
		_expect(Vector2(view.focus.x, view.focus.z).distance_to(Vector2(start.x, start.z)) < 2.0, label + " opens near Chibi")
	else:
		var sign := level.get_node("ArrangeSign") as ArrangeSign
		_expect(not sign.enabled, "Home sign is disabled while arranging")
		_expect(view == level.get("build_view"), "Home console opens the sign's Arrange view")
	await _shot(label + "-entry")
	if label == "home":
		view.leave()
		await _frames(60)
		_expect(not view.active and root.get_camera_3d() == play_camera, "Home restores gameplay camera")
		_expect((level.get_node("ArrangeSign") as ArrangeSign).enabled, "Home sign is enabled again")
		_expect(not hud.is_gameplay_input_suppressed(), "Home restores gameplay input")
		return layout.to_data()
	builder.take(&"milking_stool")
	builder.point_at(root.get_visible_rect().size * 0.5)
	builder.refresh()
	var yaw: float = builder.held.yaw
	builder.turn(1)
	_expect(not is_equal_approx(yaw, builder.held.yaw), label + " rotates the held stool")
	# Search nearby visible ground through the same camera ray used by the preview.
	var found := false
	for distance: float in [2.0, 3.0, 4.0, 5.0, 6.0]:
		for step in 16:
			var angle := TAU * step / 16.0
			var spot := start + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
			var screen := view.camera().unproject_position(spot)
			if not Rect2(Vector2.ZERO, root.get_visible_rect().size).has_point(screen):
				continue
			builder.point_at(screen)
			builder.refresh()
			if not builder.placement.is_empty() and builder.reason.is_empty():
				found = true
				break
		if found:
			break
	if _expect(found, label + " finds a supported placement from the real camera"):
		var pointer := builder.pointer()
		var preview := builder.placement.duplicate()
		await _shot(label + "-preview")
		# Physics queries must run on a physics frame after the rendered capture.
		await physics_frame
		builder.point_at(pointer)
		builder.refresh()
		if builder.placement.is_empty() or not builder.reason.is_empty():
			# Camera movement during capture can change the original screen ray.
			var point := Vector3(preview.at.x, float(preview.get("ground_y", start.y)) + 0.02, preview.at.y)
			builder.point_at(view.camera().unproject_position(point))
			builder.refresh()
		if not _expect(not builder.placement.is_empty() and builder.reason.is_empty(),
				label + " preview remains supported after capture: %s" % builder.reason):
			builder.cancel()
			view.leave()
			await _frames(60)
			return layout.to_data()
		var placement := builder.placement.duplicate()
		if not _expect(builder.confirm(), label + " places stool: %s" % builder.reason):
			builder.cancel()
			view.leave()
			await _frames(60)
			return layout.to_data()
		var placed := layout.to_data()
		_expect(placed != before, label + " records placement")
		# An identical placement must be rejected without changing the layout.
		builder.take(&"milking_stool")
		builder.point_at(view.camera().unproject_position(Vector3(placement.at.x, float(placement.get("ground_y", start.y)) + 0.02, placement.at.y)))
		builder.refresh()
		_expect(not builder.reason.is_empty() and not builder.confirm(), label + " rejects overlap")
		_expect(layout.to_data() == placed, label + " rejection preserves layout")
		builder.cancel()
		builder.undo()
		_expect(layout.to_data().items == before.items, label + " undo restores layout")
		builder.redo()
		_expect(layout.to_data() == placed, label + " redo restores stool")
		await _shot(label + "-placed")
		if layout.has_method("ground_reason"):
			var unsupported := placement.duplicate()
			unsupported["ground_y"] = float(placement.get("ground_y", start.y)) + 10.0
			_expect(not str(layout.call("ground_reason", unsupported)).is_empty(), label + " rejects unsupported height")
			var occupied := placement.duplicate()
			occupied["at"] = Vector2(start.x, start.z)
			occupied["ground_y"] = start.y
			_expect(layout.check(occupied).contains("Chibi"), label + " protects Chibi's standing spot")
			await _test_physical_edge(level, layout, placement, start, label)
	else:
		builder.cancel()
	var kept := layout.to_data()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc, true)
	await _frames(60)
	_expect(not view.active and root.get_camera_3d() == play_camera, label + " Escape restores camera")
	_expect(not hud.is_gameplay_input_suppressed(), label + " play input restored")
	await _shot(label + "-return")
	result = await registry.call("execute_line", "/build", session)
	await _frames(60)
	_expect(result.succeeded and view.is_settled(), label + " reopens")
	_expect(layout.to_data() == kept, label + " reopening does not duplicate")
	view.leave()
	await _frames(60)
	return kept


func _test_physical_edge(level: Node3D, layout: BuildLayout, placement: Dictionary,
		start: Vector3, label: String) -> void:
	# A small isolated platform gives a repeatable edge and overhead obstruction.
	var platform := _box_body(Vector3(1, 0.2, 1))
	level.add_child(platform)
	platform.global_position = start + Vector3(20, 30, 0)
	await physics_frame
	await physics_frame
	var test := placement.duplicate()
	test["at"] = Vector2(platform.global_position.x, platform.global_position.z)
	test["ground_y"] = platform.global_position.y + 0.1
	_expect(str(layout.call("ground_reason", test)).is_empty(), label + " accepts supported platform centre")
	test["at"] = (test.at as Vector2) + Vector2(0.45, 0)
	_expect(not str(layout.call("ground_reason", test)).is_empty(), label + " rejects a footprint over the edge")
	test["at"] = Vector2(platform.global_position.x, platform.global_position.z)
	var obstacle := _box_body(Vector3(0.3, 0.5, 0.3))
	level.add_child(obstacle)
	obstacle.global_position = platform.global_position + Vector3.UP * 0.4
	await physics_frame
	await physics_frame
	_expect(not str(layout.call("ground_reason", test)).is_empty(), label + " rejects physical obstruction")
	obstacle.free()
	platform.free()


func _box_body(size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	return body


func _touch(point: Vector2, index: int) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = index
		event.position = point
		event.pressed = pressed
		root.push_input(event, true)


func _copy_fixture() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE.path_join("world.json")))
	DirAccess.make_dir_recursive_absolute(LOCAL.path_join("chunks"))
	for chunk: Dictionary in manifest.chunks:
		var file: String = chunk.file
		_write(LOCAL.path_join(file), FileAccess.get_file_as_bytes(FIXTURE.path_join(file)))
	_write(LOCAL.path_join("world.json"), FileAccess.get_file_as_bytes(FIXTURE.path_join("world.json")))


func _write(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)


func _open_local() -> AuthoredWorldRoot:
	var prepared := Loader.prepare_local(LOCAL)
	if not _expect(prepared.ok, "Local fixture prepares: %s" % prepared.detail):
		return null
	var staged := await Loader.stage(prepared.data, self)
	if not _expect(staged.ok, "Local fixture stages: %s" % staged.detail):
		return null
	if not _expect(Loader.activate(staged.data, self) == OK, "Local fixture activates"):
		return null
	for frame in 120:
		await process_frame
		if current_scene == staged.data.root and current_scene.get("runner") != null:
			await _frames(20)
			return current_scene as AuthoredWorldRoot
	_expect(false, "Local fixture becomes current")
	return null


func _close(level: Node) -> void:
	current_scene = null
	level.free()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame


func _shot(name: String) -> void:
	if capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(capture_dir.path_join(name + ".png"))
