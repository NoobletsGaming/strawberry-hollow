extends SceneTree

const VALLEY := "res://levels/first_steps/first_steps_valley.tscn"
const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const ROUTE := [Vector2(-18.38, -8.0), Vector2(-20.72, -8.0),
	Vector2(-23.22, -8.0), Vector2(-20.72, -8.0)]
const HOLD_TICKS := [30, 37, 31, 37]
const SAMPLE_USEC := 30000000
const DESKTOP_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_forward", &"move_back"]

var _runner: ParkourController
var _prototype: Node3D
var _target := 1
var _rest_ticks := 0
var _route_ticks := 0
var _waypoints := 0
var _dry := true
var _desktop_route := false
var _peaks := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0])


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var capture := arguments.has("--capture")
	var smoke := arguments.has("--smoke")
	var active := not arguments.has("--vegetation-response=off")
	var breeze_enabled := not arguments.has("--wind=off")
	_desktop_route = arguments.has("--desktop-route")
	var output := ""
	for argument in arguments:
		if argument.begins_with("--output="):
			output = argument.trim_prefix("--output=")
	if output.is_empty() or not await _launch_from_title():
		_fail("Could not start the creek-bank route.")
		return
	DirAccess.make_dir_recursive_absolute(output)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var valley := current_scene
	var breeze := valley.get_node("AmbientBreeze") as FirstStepsAmbientBreeze
	breeze.set_breeze_enabled(breeze_enabled)
	if smoke and not FileAccess.file_exists("res://addons/simplegrasstextured/LICENSE"):
		_fail("The bundled grass license is missing.")
		return
	_runner = valley.get_node("ChibiRunner") as ParkourController
	_prototype = valley.get_node("Dressing/Bend/CreekVegetation") as Node3D
	if _prototype.response_enabled != active or _prototype.is_physics_processing() != active:
		_fail("The prototype response mode was not applied.")
		return
	var terrain := valley.get_node("CreekTerrain") as Terrain3D
	var start: Vector2 = ROUTE[0]
	var spawn := Vector3(start.x, 0.0, start.y)
	spawn.y = terrain.data.get_height(spawn) + 0.10
	_runner.reset_for_respawn(spawn)
	_runner.camera_ctrl.yaw = 0.0
	_runner.camera_ctrl.reset_after_teleport()
	_runner.chibi_input.set_touch_mode(not _desktop_route)
	_runner.touch_hud.hide()
	root.scaling_3d_scale = 1.0
	if smoke and not await _check_player_camera(output, arguments.has("--capture-player-camera"), active):
		_fail("The player camera or grass distance pass has the wrong interaction layer mask.")
		return
	var camera := Camera3D.new()
	camera.set_cull_mask_value(17, false)
	valley.add_child(camera)
	camera.position = Vector3(-20.8, 4.43, -12.72)
	camera.look_at(Vector3(-20.85, 2.98, -8.0))
	camera.fov = 46.0
	camera.make_current()
	for tick in range(24):
		await physics_frame
	var grass_system := root.get_node("SimpleGrass")
	var meadow := _prototype.get_node("InteractiveMeadow")
	var grass_batches: Array[MultiMeshInstance3D] = meadow.grass_batches_near(spawn, 9.0)
	var proxy := _runner.get_node_or_null("GrassInteractionProxy") as MeshInstance3D
	var grass_ready: bool = not grass_batches.is_empty() \
		and grass_system.is_interactive() == active \
		and (proxy != null and proxy.visible and proxy.layers == 65536) == active
	for grass in grass_batches:
		var material := grass.material_override as ShaderMaterial
		grass_ready = grass_ready and grass.multimesh.instance_count > 0 \
			and material.shader.resource_path.ends_with("/reactive_grass_tinted.gdshader") \
			and material.get_shader_parameter("interactive_mode") == active
	if not grass_ready:
		_fail("The grass geometry, tint, or interactive render pass is absent.")
		return
	var plant_material := _prototype.flower.mesh.get_active_material(0) as ShaderMaterial
	var shrub_material := _prototype.shrub.mesh.get_active_material(0) as ShaderMaterial
	if plant_material == null or shrub_material == null:
		_fail("The flower or shrub lost its woodland material.")
		return
	var breeze_ok: bool = (plant_material.get_shader_parameter("wind_amplitude") > 0.0) == breeze_enabled \
		and (shrub_material.get_shader_parameter("wind_amplitude") > 0.0) == breeze_enabled
	if not breeze_ok:
		_fail("Flowers and shrubs did not follow the requested breeze mode.")
		return
	print("SETUP response=", active, " breeze=", breeze_enabled, " grass=", meadow.grass_positions.size(),
		" flowers=", meadow.flower_positions.size(),
		" grass_interactive=", grass_system.is_interactive(), " size=", root.size,
		" scale=", root.scaling_3d_scale, " vsync=", DisplayServer.window_get_vsync_mode(),
		" cap=", Engine.max_fps, " spawn=", _runner.global_position, " camera=", root.get_camera_3d() == camera)
	physics_frame.connect(_drive)
	if capture:
		await _capture(output)
	elif smoke:
		for tick in range(690):
			await physics_frame
	else:
		await _measure(output)
	physics_frame.disconnect(_drive)
	_set_route_move(Vector2.ZERO)
	print("ROUTE waypoints=", _waypoints, " dry=", _dry)
	print("RESPONSE flower=", _peaks[0], " shrub=", _peaks[1], " sole=", _peaks[2],
		" depress=", _peaks[3], " lean=", _peaks[4], " rebound=", _peaks[5])
	var response_ok := _peaks[0] > 0.10 and _peaks[1] > 0.10 and _peaks[2] > 0.50 \
		and _peaks[3] > 0.14 and _peaks[4] > 0.06 and _peaks[5] > 0.012
	var inactive_ok := _peaks.count(0.0) == _peaks.size()
	var passed := _dry and _waypoints >= 4 and (response_ok if active else inactive_ok)
	change_scene_to_file(TITLE_SCENE_PATH)
	await scene_changed
	await process_frame
	var released: bool = not is_instance_valid(_prototype) and not grass_system.is_interactive()
	print("EXIT vegetation_freed=", released)
	if smoke and passed and released:
		passed = await _check_reentry(active, spawn)
	quit(0 if passed and released else 2)


func _check_player_camera(output: String, capture: bool, response_active: bool) -> bool:
	var controller := _runner.camera_ctrl
	var grass_system := root.get_node("SimpleGrass")
	var distance_camera := grass_system.get_node("DistanceView/Camera") as Camera3D
	var layer := 17
	var passed := distance_camera.get_cull_mask_value(layer)
	for mode in ["parkour", "climb", "parkour-return"]:
		var climbing: bool = mode == "climb"
		controller.set_climbing_camera(climbing)
		for tick in range(25):
			await physics_frame
		var pcam := controller.climb_pcam if climbing else controller.parkour_pcam
		var proxy := _runner.get_node_or_null("GrassInteractionProxy") as MeshInstance3D
		var proxy_active := proxy != null and proxy.is_visible_in_tree()
		var player_camera := root.get_camera_3d()
		var sphere_visible := player_camera.get_cull_mask_value(layer)
		passed = passed and player_camera == controller.active_camera and pcam.is_active() \
			and not sphere_visible and proxy_active == response_active \
			and grass_system.is_interactive() == response_active
		print("PLAYER CAMERA ", mode, " active=", pcam.is_active(), " proxy_active=", proxy_active,
			" sphere_layer_visible=", sphere_visible, " distance_layer=", distance_camera.get_cull_mask_value(layer))
		if capture:
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			passed = frame.save_png(output.path_join(mode + ".png")) == OK and passed
	return passed


func _check_reentry(active: bool, spawn: Vector3) -> bool:
	if not await _launch_from_title():
		return false
	var grass_system := root.get_node("SimpleGrass")
	var runner := current_scene.get_node("ChibiRunner") as ParkourController
	var spawn_starts_idle: bool = not grass_system.is_interactive()
	runner.reset_for_respawn(spawn)
	for tick in range(14):
		await physics_frame
	var reactivated: bool = grass_system.is_interactive() == active
	var trailhead := current_scene.get_node("SafeSpawn") as Marker3D
	runner.reset_for_respawn(trailhead.global_position)
	for tick in range(14):
		await physics_frame
	var paused_when_far: bool = not grass_system.is_interactive()
	print("REENTRY idle_at_spawn=", spawn_starts_idle, " response_near_patch=", reactivated,
		" passes_off_when_far=", paused_when_far)
	return spawn_starts_idle and reactivated and paused_when_far


func _drive() -> void:
	var player := _runner.global_position
	_dry = _dry and _runner.get_active_water() == null and _runner.current_state == "Locomotion"
	_route_ticks += 1
	_peaks[0] = maxf(_peaks[0], _prototype.flower.bend.length())
	_peaks[1] = maxf(_peaks[1], _prototype.shrub.bend.length())
	_peaks[2] = maxf(_peaks[2], maxf(_prototype.sole_contacts[0].z, _prototype.sole_contacts[1].z))
	var pose: Vector3 = _prototype.cushion_pose
	_peaks[3] = maxf(_peaks[3], pose.y)
	_peaks[4] = maxf(_peaks[4], Vector2(pose.x, pose.z).length())
	_peaks[5] = maxf(_peaks[5], -pose.y)
	var destination: Vector2 = ROUTE[_target]
	var movement := destination - Vector2(player.x, player.z)
	if _rest_ticks > 0:
		_rest_ticks -= 1
		_set_route_move(Vector2.ZERO)
	elif movement.length() < 0.14:
		_rest_ticks = HOLD_TICKS[_target]
		_target = (_target + 1) % ROUTE.size()
		_waypoints += 1
		_set_route_move(Vector2.ZERO)
	else:
		_set_route_move(movement.normalized() * 0.42)


func _set_route_move(movement: Vector2) -> void:
	if not _desktop_route:
		_runner.chibi_input.set_touch_move(movement)
		return
	# Undo Input.get_vector's circular deadzone so both replays use the same speed.
	if movement != Vector2.ZERO:
		var deadzone := InputMap.action_get_deadzone(&"move_right")
		movement = movement.normalized() * lerpf(deadzone, 1.0, movement.length())
	var strengths := [-movement.x, movement.x, -movement.y, movement.y]
	for index in DESKTOP_ACTIONS.size():
		var action := DESKTOP_ACTIONS[index]
		var strength: float = strengths[index]
		if strength > 0.0:
			Input.action_press(action, strength)
		else:
			Input.action_release(action)


func _measure(output: String) -> void:
	for tick in range(420):
		await physics_frame
	var samples := PackedInt64Array()
	var start := Time.get_ticks_usec()
	var previous := start
	while previous - start < SAMPLE_USEC:
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append(now - previous)
		previous = now
	var file := FileAccess.open(output.path_join("frames.csv"), FileAccess.WRITE)
	file.store_line("frame_us")
	for sample in samples:
		file.store_line(str(sample))
	samples.sort()
	print("FRAME n=", samples.size(), " median_ms=", samples[samples.size() / 2] / 1000.0,
		" p95_ms=", samples[ceili(samples.size() * 0.95) - 1] / 1000.0)


func _capture(output: String) -> void:
	var frame := 0
	var route := FileAccess.open(output.path_join("route.csv"), FileAccess.WRITE)
	var response := FileAccess.open(output.path_join("response.csv"), FileAccess.WRITE)
	var moss := current_scene.get_node("BoulderMossResponse")
	route.store_line("frame,x,y,z")
	response.store_line("frame,flower,shrub,sole_left,sole_right,cushion_x,cushion_y,cushion_z,active_plants,active_moss_contacts")
	while _route_ticks < 690:
		await RenderingServer.frame_post_draw
		if _route_ticks < frame * 4:
			continue
		root.get_texture().get_image().save_png(output.path_join("%04d.png" % frame))
		var player := _runner.global_position
		route.store_line("%d,%.5f,%.5f,%.5f" % [frame, player.x, player.y, player.z])
		var pose: Vector3 = _prototype.cushion_pose
		response.store_line("%d,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%d,%d" % [frame,
			_prototype.flower.bend.length(), _prototype.shrub.bend.length(),
			_prototype.sole_contacts[0].z, _prototype.sole_contacts[1].z, pose.x, pose.y, pose.z,
			_prototype.get_active_plant_count(), moss.get_active_contact_count()])
		frame += 1


func _launch_from_title() -> bool:
	ProjectSettings.set_setting("chibi/lan/port", 31000 + OS.get_process_id() % 20000)
	if current_scene == null:
		change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
		var title_deadline := Time.get_ticks_msec() + 15000
		while current_scene == null or current_scene.scene_file_path != TITLE_SCENE_PATH:
			if Time.get_ticks_msec() >= title_deadline:
				return false
			await process_frame
	elif current_scene.scene_file_path != TITLE_SCENE_PATH:
		change_scene_to_file(TITLE_SCENE_PATH)
		await scene_changed
	await process_frame
	var title := current_scene
	var play := title.get_node("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	play.pressed.emit()
	await create_timer(0.7).timeout
	var launch := title.get_node_or_null("AtlasPreview/DesignCanvas/Postcard/LaunchButton") as BaseButton
	if launch == null or launch.disabled:
		return false
	launch.pressed.emit()
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == VALLEY \
				and root.get_node_or_null("AtlasCloudTransition") == null \
				and root.get_node_or_null("TransitionRevealOwner") == null:
			return true
	return false


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
