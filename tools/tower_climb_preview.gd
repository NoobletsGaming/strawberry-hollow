extends SceneTree
## Records original Chibi climbing the Climb Tower from a follow camera, one frame per
## physics tick: grab a hold, shimmy to its end, climb up four courses, then hop down
## one. Frames are tiled into JPEG sheets plus a meta.json that a page can replay.
## `--mode=wall` drives the wall climbing that #284 removed, so the same script records
## a before run on an older checkout. Needs a rendering window and --fixed-fps 60:
## godot --headless --path . --script res://tools/launch.gd -- -- --fixed-fps 60 --script res://tools/tower_climb_preview.gd -- --output=C:/abs/dir [--mode=wall]

const TOWER_SCENE := preload("res://levels/rooftop_gym/stations/rooftop_climb_tower.tscn")
const RUNNER_SCENE := preload("res://features/runner/chibi_runner.tscn")
const WINDOW := Vector2i(960, 600)
const FRAME := Vector2i(480, 300)
const COLS := 8
const ROWS := 8
## Front face of the tower (side 0, normal -Z), first hold above head height.
const HOLD_EDGE := Vector3(0.5, 1.11, -2.40)
const CLIMB_HOPS := 4
## Wall-climb phases of the removed WallClimbMotion.
const WALL_HOLD := 2
const WALL_JUMP := 4

var _output := ""
var _wall_mode := false
var _runner: ParkourController
var _camera: Camera3D
var _frames: Array[Image] = []
var _events: Array = []
var _hops := 0
var _last_key := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			_output = arg.trim_prefix("--output=")
		elif arg == "--mode=wall":
			_wall_mode = true
	if not _output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide --output=/absolute/dir and use a rendering window.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	Engine.physics_ticks_per_second = 60
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = WINDOW
	var stage := Node3D.new()
	root.add_child(stage)
	_add_lighting(stage)
	_add_floor(stage)
	stage.add_child(TOWER_SCENE.instantiate())
	_runner = RUNNER_SCENE.instantiate() as ParkourController
	stage.add_child(_runner)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	stage.add_child(_camera)
	for _i in 12:
		await process_frame

	await _grab()
	_mark("Shimmy to the end")
	await _hold_move(Vector2.RIGHT, 80)
	await _hold_move(Vector2.ZERO, 12)
	_mark("Climb up")
	await _climb(Vector2.UP, CLIMB_HOPS)
	_mark("Climb down")
	await _climb(Vector2.DOWN, 1)
	await _hold_move(Vector2.ZERO, 40)
	_write_sheets()
	quit()


func _grab() -> void:
	_runner.chibi_input.clear_touch_input()
	_runner.rotation.y = PI
	if _wall_mode:
		_runner.reset_for_respawn(Vector3(HOLD_EDGE.x, 0.035, -3.06))
		for _i in 4:
			await physics_frame
		_runner.call("_try_mount_wall", Vector3.BACK, true)
	else:
		_runner.reset_for_respawn(HOLD_EDGE + Vector3(0.0, -0.62, -0.49))
		for _i in 2:
			await physics_frame
		_runner.try_grab_ledge()
	_mark("Grab")
	await _record(40)


func _hold_move(move: Vector2, ticks: int) -> void:
	_runner.chibi_input.set_touch_move(move)
	await _record(ticks)


## Holds Up (Vector2.UP) or Down (Vector2.DOWN) and taps Jump each time Chibi has settled on a
## grip, until `hops` hops have landed.
func _climb(move: Vector2, hops: int) -> void:
	var target := _hops + hops
	_runner.chibi_input.set_touch_move(move)
	for _i in 600:
		if _hops >= target:
			break
		var settled := false
		if _wall_mode:
			var wall = _runner.get("_wall_climb")
			settled = int(wall.get("phase")) == WALL_HOLD
		else:
			settled = _runner.current_state == "LedgeHang" and _runner.ledge_hang_time > 0.15
		_runner.chibi_input.set_touch_jump(settled and not _runner.chibi_input.jump_held)
		await _record(1)
	_runner.chibi_input.set_touch_jump(false)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	await _record(24)


## Advance `count` ticks, saving one frame per tick.
func _record(count: int) -> void:
	for _i in count:
		await physics_frame
		_follow()
		var key := _motion_key()
		if key != _last_key:
			if key == "hop":
				_mark("Hop")
			elif key == "hold" and _last_key == "hop":
				_hops += 1
				_mark("Catch")
			_last_key = key
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.resize(FRAME.x, FRAME.y, Image.INTERPOLATE_BILINEAR)
		_frames.append(image)


func _motion_key() -> String:
	if _wall_mode:
		var phase := int(_runner.get("_wall_climb").get("phase"))
		return "hop" if phase == WALL_JUMP else ("hold" if phase == WALL_HOLD else "other")
	match _runner.current_state:
		"LedgeTransfer":
			return "hop"
		"LedgeHang":
			return "hold"
	return "other"


func _mark(label: String) -> void:
	_events.append({"frame": _frames.size(), "label": label})


## A view from behind and a little below at hand height that sees both hands on the
## holds, easing along with Chibi. The game HUD is hidden.
func _follow() -> void:
	for layer in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var p := _runner.global_position
	var target := Vector3(p.x, p.y + 0.85, p.z + 0.3)
	var eye := Vector3(p.x - 0.45, p.y + 0.75, p.z - 3.2)
	if _camera.current:
		eye = _camera.global_position.lerp(eye, 0.12)
		target.x = eye.x + 0.45
	_camera.look_at_from_position(eye, target, Vector3.UP)
	_camera.make_current()


func _write_sheets() -> void:
	var per_sheet := COLS * ROWS
	var sheet_count := ceili(float(_frames.size()) / per_sheet)
	for s in sheet_count:
		var sheet := Image.create(FRAME.x * COLS, FRAME.y * ROWS, false, Image.FORMAT_RGB8)
		for i in per_sheet:
			var index := s * per_sheet + i
			if index >= _frames.size():
				break
			var frame := _frames[index]
			frame.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, FRAME), Vector2i((i % COLS) * FRAME.x, (i / COLS) * FRAME.y))
		sheet.save_jpg(_output.path_join("sheet_%d.jpg" % s), 0.82)
	var meta := {"frames": _frames.size(), "fps": 60, "cols": COLS, "rows": ROWS,
		"frame_w": FRAME.x, "frame_h": FRAME.y, "sheets": sheet_count, "events": _events}
	var file := FileAccess.open(_output.path_join("meta.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(meta, "  "))
	file.close()
	print("PREVIEW frames=%d sheets=%d -> %s" % [_frames.size(), sheet_count, _output])


func _add_lighting(parent: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.72, 0.82, 0.92)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.85, 0.9)
	env.ambient_light_energy = 0.6
	var world := WorldEnvironment.new()
	world.environment = env
	parent.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	parent.add_child(sun)


func _add_floor(parent: Node3D) -> void:
	var floor := StaticBody3D.new()
	floor.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = Vector3(80.0, 0.20, 80.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	floor.add_child(collision)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	mesh.mesh = box
	floor.add_child(mesh)
	floor.position.y = -0.10
	parent.add_child(floor)
