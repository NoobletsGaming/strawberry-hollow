extends "res://tests/sandboxed_test.gd"

## Exercises planted-foot stamps and surface receivers in the Rooftop Gym.
## Pass CHIBI_FOOTSTEP_CAPTURE_DIR to collect optional screenshots.

const GYM_SCENE := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"

var _capture_dir := ""
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	_capture_dir = OS.get_environment("CHIBI_FOOTSTEP_CAPTURE_DIR").strip_edges()
	var scene := load(GYM_SCENE) as PackedScene
	_check(scene != null, "Rooftop Gym scene loads")
	if scene == null:
		quit(1)
		return
	var gym := scene.instantiate() as RooftopGymController
	root.add_child(gym)
	current_scene = gym
	await _ticks(16)
	await _check_roof()
	for voice in gym.find_children("*", "AudioStreamPlayer3D", true, false):
		voice.stop()
	gym.queue_free()
	await process_frame
	await process_frame
	print("Footstep trails: %d failures" % _failures)
	quit(1 if _failures else 0)


func _check_roof() -> void:
	var player := current_scene.get_node("Player") as ChibiPlayer
	var trail := current_scene.find_child("FootprintTrail", true, false)
	_check(trail != null, "Rooftop initializes its footprint receiver")
	if trail == null:
		return
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(4.0, 0.06, 21.0)))
	await _ticks(8)
	_set_world_move(player, Vector3.FORWARD)
	await _ticks(90)
	player.set_touch_move(Vector2.ZERO)
	var count: int = trail.get("_count")
	var styles: PackedVector4Array = trail.get("_styles")
	var flat := count >= 2
	for index in count:
		flat = flat and styles[index].y == 0.0
	_check(flat, "Rooftop running lays a flat trail (%d stamps)" % count)
	await _capture_frame("rooftop_chase")
	var close_camera := _make_footprint_camera(trail)
	if close_camera != null:
		await _capture_frame("rooftop_low_fresh")
	await _check_expiry(trail)
	await _ticks(30)
	_check(int(trail.get("_count")) == 0, "Standing still creates no new footprints")
	player.travel_to(Transform3D(Basis.IDENTITY, player.chibi.global_position + Vector3.UP * 4.0))
	player.set_touch_move(Vector2.UP)
	await _ticks(8)
	player.set_touch_move(Vector2.ZERO)
	_check(int(trail.get("_count")) == 0, "Airborne travel creates no footprints")
	if close_camera != null:
		await _capture_frame("rooftop_low_expired")
		close_camera.queue_free()
	var ramp := current_scene.get_node("Zone1_FlowAndSlides/SlideSlopeRamp") as StaticBody3D
	await _check_roof_object(player, ramp, 2.4, 72, false)
	var platform := current_scene.get_node("Zone1_FlowAndSlides/RollDropTower") as StaticBody3D
	await _check_roof_object(player, platform, 0.0, 100, true)


func _check_roof_object(player: ChibiPlayer, surface: StaticBody3D, start_z: float,
		ticks: int, move_receiver: bool) -> void:
	var cap := surface.get_node("RouteCap") as MeshInstance3D
	var previous_overlay := cap.material_overlay
	var base_material := cap.material_override
	var collision := surface.get_node("CollisionShape3D") as CollisionShape3D
	var shape := collision.shape as BoxShape3D
	var spawn := surface.to_global(Vector3(0.0, shape.size.y * 0.5 + 0.09, start_z))
	player.travel_to(Transform3D(Basis.IDENTITY, spawn))
	await _ticks(12)
	var soles: Array[Vector3] = []
	for tick in ticks:
		var direction := -surface.global_basis.z
		if move_receiver and int(tick / 20) % 2 == 1:
			direction = surface.global_basis.z
		_set_world_move(player, direction)
		await _ticks(1)
		var receiver := cap.get_node_or_null("RooftopFootprintReceiver") as RooftopFootprintReceiver
		if receiver != null and receiver.active_stamp_count > soles.size():
			var pose: Vector4 = receiver.get("_poses")[receiver.active_stamp_count - 1]
			soles.append(surface.to_local(cap.to_global(Vector3(pose.x, pose.y, pose.z))))
			if soles.size() >= 2:
				break
	player.set_touch_move(Vector2.ZERO)
	var stamp_overlay := cap.material_overlay
	_check(soles.size() >= 2 and stamp_overlay != null and stamp_overlay != previous_overlay
		and cap.material_override == base_material,
		"Running on %s applies dirty marks to its visible cap (%d contacts)" % [surface.name, soles.size()])
	if soles.size() < 2 or stamp_overlay == null or stamp_overlay == previous_overlay:
		return
	var contact := soles[0]
	var original_transform := surface.global_transform
	var render := not _capture_dir.is_empty() and DisplayServer.get_name() != "headless"
	var chase := root.get_camera_3d()
	var camera: Camera3D
	if render:
		camera = Camera3D.new()
		camera.fov = 48.0
		current_scene.add_child(camera)
		_aim_at_roof_object(camera, surface, contact)
		await _capture_frame("rooftop_" + str(surface.name).to_snake_case())
	if not move_receiver:
		if camera != null:
			chase.make_current()
			camera.queue_free()
		await _ticks(138)
		_check(cap.material_overlay == previous_overlay, "%s restores its original overlay after the trail expires" % surface.name)
		return

	if camera != null:
		var edge_contact := Vector3(shape.size.x * 0.5 - 0.025, contact.y, -0.5)
		var environment := current_scene.find_child("RooftopAdaptiveEnvironment", true, false)
		environment.call("_on_ground_footstep_planted", &"foot_r", surface.to_global(edge_contact),
			surface.global_basis.y, -surface.global_basis.z, surface, surface.get_rid())
		_aim_at_roof_object(camera, surface, edge_contact)
		await _capture_frame("rooftop_platform_edge")
	paused = true
	surface.global_position += Vector3(2.0, 0.25, 0.5)
	surface.rotate_y(deg_to_rad(38.0))
	surface.reset_physics_interpolation()
	_check(cap.material_overlay == stamp_overlay and surface.to_global(contact).distance_to(original_transform * contact) > 1.0,
		"The live footprint receiver remains bound after the platform translates and rotates")
	if camera != null:
		_aim_at_roof_object(camera, surface, contact)
		await _capture_frame("rooftop_platform_moved")
		var sample := Vector2i(camera.unproject_position(surface.to_global(contact)))
		var marked := root.get_texture().get_image().get_pixelv(sample)
		current_scene.get_node("AdaptiveSession").call("reset_player")
		await _capture_frame("rooftop_platform_moved_clear")
		var clear := root.get_texture().get_image().get_pixelv(sample)
		_check(clear.get_luminance() - marked.get_luminance() > 0.03,
			"Rendered dirt remains at the same local contact on the moved platform")
		chase.make_current()
		camera.queue_free()
	else:
		current_scene.get_node("AdaptiveSession").call("reset_player")
	_check(cap.material_overlay == previous_overlay, "The moved platform restores its original overlay on respawn")
	surface.global_transform = original_transform
	surface.reset_physics_interpolation()
	paused = false


func _aim_at_roof_object(camera: Camera3D, surface: StaticBody3D, contact: Vector3) -> void:
	camera.global_position = surface.to_global(contact + Vector3(0.34, 0.62, 0.40))
	camera.look_at(surface.to_global(contact), surface.global_basis.y)
	camera.make_current()


func _check_expiry(trail: Node) -> void:
	# Allow the character to decelerate before measuring the stationary fade.
	await _ticks(20)
	await _ticks(48)
	var count: int = trail.get("_count")
	var styles: PackedVector4Array = trail.get("_styles")
	var fading := count > 0
	for index in count:
		fading = fading and styles[index].x > 0.0 and styles[index].x < 1.0
	_check(fading, "Every remaining print fades while Chibi stands still")
	await _ticks(100)
	_check(int(trail.get("_count")) == 0 and not trail.is_processing(), "Prints expire and the trail stops processing")


func _set_world_move(player: ChibiPlayer, direction: Vector3) -> void:
	var move_dir := direction.slide(Vector3.UP).normalized()
	var basis := player.camera.global_basis
	var right := basis.x.slide(Vector3.UP).normalized()
	var forward := (-basis.z).slide(Vector3.UP).normalized()
	player.set_touch_move(Vector2(right.dot(move_dir), -forward.dot(move_dir)).normalized())


func _ticks(count: int) -> void:
	for _index in count:
		await physics_frame
		await process_frame


func _check(passed: bool, message: String) -> void:
	if passed:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)


func _capture_frame(label: String) -> void:
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	var output := _capture_dir.path_join(label + ".png")
	_check(root.get_texture().get_image().save_png(output) == OK, "Saved %s" % output)


func _make_footprint_camera(trail: Node) -> Camera3D:
	var count: int = trail.get("_count")
	if _capture_dir.is_empty() or DisplayServer.get_name() == "headless" or count == 0:
		return null
	var poses: PackedVector4Array = trail.get("_poses")
	var pose := poses[maxi(0, count - 2)]
	var point := Vector3(pose.x, 0.0, pose.y)
	var camera := Camera3D.new()
	camera.fov = 49.0
	camera.near = 0.035
	current_scene.add_child(camera)
	var forward := Vector3(pose.z, 0.0, pose.w)
	var right := Vector3(-pose.w, 0.0, pose.z)
	camera.global_position = point - 0.42 * forward + 0.47 * right + 0.29 * Vector3.UP
	camera.look_at(point - 0.03 * forward, Vector3.UP)
	camera.make_current()
	return camera
