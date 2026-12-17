extends SceneTree
## Film two live sloth-line mounts through the disposable launcher.

const GYM := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")

var player: ChibiPlayer
var interactor: ChibiStationInteractor
var camera: Camera3D
var phase := "entry"
var output := "/tmp/sloth-capture"
var marks: Array[Dictionary] = []
var filming := false
var seen := {}
var intended_move := Vector2.ZERO
var reverse_view := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output = arg.trim_prefix("--output=")
		elif arg == "--reverse":
			reverse_view = true
	DirAccess.make_dir_recursive_absolute(output)
	Engine.physics_ticks_per_second = 60
	var gym := GYM.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	player = gym.get_node("Player") as ChibiPlayer
	interactor = player.get_node("StationInteractor") as ChibiStationInteractor
	player.capture_pointer_on_ready = false
	player.call("_release_mouse_capture")
	player.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	camera = Camera3D.new()
	root.add_child(camera)
	camera.current = true
	camera.fov = 42.0
	process_frame.connect(_follow)
	await _ticks(8)
	for moving in [false, true]:
		var prefix := "moving" if moving else "idle"
		interactor.release_active_station(&"reset")
		_set_move(Vector2.ZERO)
		player.set_touch_actions(false, false)
		player.set("_camera_yaw", 0.0)
		player.set("_look_accum", Vector2.ZERO)
		player.travel_to(Transform3D(Basis.IDENTITY, Vector3(12.0, 2.22, -22.90)))
		filming = true
		_mark(prefix + "_settle")
		await _ticks(12)
		_mark(prefix + "_approach")
		_set_move(Vector2.UP)
		for _i in 65:
			await _ticks(1)
			if player.chibi.global_position.z <= -25.00:
				break
		_mark(prefix + "_jump")
		player.set_touch_actions(true, false)
		await _ticks(2)
		player.set_touch_actions(false, false)
		if not moving:
			_set_move(Vector2.ZERO)
		var mounted := false
		for _i in 45:
			await _ticks(1)
			if interactor.get_movement_mode() == ChibiStationInteractor.MOVEMENT_MODE_SLOTH_LINE:
				mounted = true
				break
		if not mounted:
			printerr("Sloth mount failed: ", prefix)
			quit(1)
			return
		_mark(prefix + "_mounted")
		await _ticks(78 if not moving else 8)
		_mark(prefix + "_crawl")
		_set_move(Vector2.UP)
		await _ticks(60 if moving else 50)
		_mark(prefix + "_drop")
		_set_move(Vector2.ZERO)
		player.set_touch_actions(true, false)
		await _ticks(2)
		player.set_touch_actions(false, false)
		await _ticks(24)
		_mark(prefix + "_end")
		filming = false
	var file := FileAccess.open(output.path_join("sloth_frames.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine": Engine.get_version_info(),
		"renderer": RenderingServer.get_current_rendering_method(), "resolution": str(root.size),
		"marks": marks, "seen": seen}, "  "))
	file.close()
	print("Sloth capture marks: ", marks)
	quit(0)


func _ticks(count: int) -> void:
	for _i in count:
		# Application focus loss clears touch input on the player.
		if is_instance_valid(player):
			player.set_touch_move(intended_move)
		await physics_frame
		await process_frame


func _set_move(direction: Vector2) -> void:
	intended_move = direction
	player.set_touch_move(direction)


func _mark(label: String) -> void:
	phase = label
	var p := player.chibi.global_position
	marks.append({"phase": label, "process_frame": Engine.get_process_frames(),
		"physics_frame": Engine.get_physics_frames(), "position": [p.x, p.y, p.z]})


func _follow() -> void:
	if not filming or not is_instance_valid(player):
		return
	if root.get_camera_3d() != camera:
		camera.make_current()
	var position := player.chibi.global_position
	# Fixed world side keeps the full body in profile during the mount.
	var focus := position + Vector3.UP * 0.90 + Vector3.FORWARD * 0.12
	var offset := Vector3(-2.95, 1.0, 1.3) if reverse_view else Vector3(-2.65, 1.3, -0.30)
	camera.global_position = position + offset
	camera.look_at(focus, Vector3.UP)
	var mode := str(interactor.get_movement_mode())
	seen[phase + "/" + mode] = true
