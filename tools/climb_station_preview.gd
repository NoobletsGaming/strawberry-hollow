extends SceneTree
## Records New Chibi climbing the Climb Tower station in the New Chibi gym, one frame
## per physics tick: catch a hold from a jump, shimmy to its end, leap sideways to
## the next hold, hop up four holds, hop down one, then let go. Frames are tiled
## into JPEG sheets plus a meta.json that a page can replay. It also reports which
## way her knees swing while one hand reaches (they should swing under the planted
## hand). Needs a rendering window and --fixed-fps 60:
## godot --headless --path . --script res://tools/launch.gd -- -- --fixed-fps 60 --script res://tools/climb_station_preview.gd -- --output=C:/abs/dir

const GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const WINDOW := Vector2i(960, 600)
const FRAME := Vector2i(480, 300)
const COLS := 8
const ROWS := 8
const FACE := 2
const START_HOLD := "LedgeHold_03_Side_2_Negative"

var _output := ""
var _gym: Node3D
var _player: ChibiPlayer
var _climb: ParkourClimbBehavior
var _wall: ParkourClimbWallCapability
var _skeleton: Skeleton3D
var _camera: Camera3D
var _frames: Array[Image] = []
var _events: Array = []
var _last_phase := -1
var _lean_samples := 0
var _lean_toward_planted := 0
var _still_pending := -1
var _still_label := ""
var _still_count := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			_output = arg.trim_prefix("--output=")
	if not _output.is_absolute_path() or DisplayServer.get_name() == "headless":
		printerr("Provide --output=/absolute/dir and use a rendering window.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	Engine.physics_ticks_per_second = 60
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = WINDOW
	_gym = GYM_SCENE.instantiate() as Node3D
	root.add_child(_gym)
	current_scene = _gym
	for _i in 12:
		await process_frame
	_player = _gym.get_node("Player") as ChibiPlayer
	_climb = (_gym.get_node("Player/StationInteractor") as ChibiStationInteractor).climb_behavior
	_wall = _gym.get_node("ClimbTower/ClimbWall") as ParkourClimbWallCapability
	_skeleton = _player.chibi.get_node_or_null("VisualPivot/ChibiModel/Armature/Skeleton3D") as Skeleton3D
	_camera = Camera3D.new()
	_camera.fov = 42.0
	_gym.add_child(_camera)

	var hold := _wall.hold_named(START_HOLD)
	var normal := hold.world_normal()
	var right := (-normal).cross(Vector3.UP)
	var lip := hold.point_at(hold.length() * 0.5)
	_player.travel_to(Transform3D(Basis.IDENTITY, lip + normal * 0.9 + Vector3.DOWN * lip.y))
	await _record(10)
	_mark("Jump and catch")
	_move(-normal)
	await _press_jump()
	await _record(50)
	_move(Vector3.ZERO)
	await _record(20)
	_mark("Shimmy to the end")
	_move(right)
	await _record(90)
	_mark("Leap right")
	await _jump_toward(right)
	_mark("Climb up")
	for _hop in 4:
		await _jump_toward(-normal)
	_mark("Hop down")
	await _jump_toward(normal)
	_mark("Shimmy left")
	_move(-right)
	await _record(60)
	_move(Vector3.ZERO)
	await _record(20)
	_mark("Let go")
	_player.set_touch_actions(false, true)
	await _record(2)
	_player.set_touch_actions(false, false)
	await _record(50)
	print("LEAN knees under the planted hand in %d of %d reaching ticks" % [_lean_toward_planted, _lean_samples])
	_write_sheets()
	quit()


func _jump_toward(direction: Vector3) -> void:
	_move(direction)
	await _record(14)
	await _press_jump()
	for _i in 50:
		await _record(1)
		if _climb.phase == ParkourClimbBehavior.Phase.HANGING:
			break
	_move(Vector3.ZERO)
	await _record(24)


func _press_jump() -> void:
	_player.set_touch_actions(true, false)
	await _record(2)
	_player.set_touch_actions(false, false)


func _move(world: Vector3) -> void:
	var flat := Vector3(world.x, 0.0, world.z)
	if flat.length_squared() < 0.0001:
		_player.set_touch_move(Vector2.ZERO)
		return
	var local := flat.normalized().rotated(Vector3.UP, -float(_player.get("_camera_yaw")))
	_player.set_touch_move(Vector2(local.x, local.z))


func _record(count: int) -> void:
	for _i in count:
		await physics_frame
		_follow()
		_sample_lean()
		var phase := int(_climb.phase)
		if phase != _last_phase:
			if phase == ParkourClimbBehavior.Phase.HOPPING:
				_mark("Hop")
			elif phase == ParkourClimbBehavior.Phase.TOPPING:
				_mark("Climb out")
			_last_phase = phase
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if _still_pending == 0:
			image.save_jpg(_output.path_join("still_%02d_%s.jpg" % [_still_count, _still_label.to_snake_case()]), 0.9)
			_still_count += 1
		_still_pending -= 1
		image.resize(FRAME.x, FRAME.y, Image.INTERPOLATE_BILINEAR)
		_frames.append(image)


## While one hand steps along the lip, the knees should hang toward the other hand.
func _sample_lean() -> void:
	if _skeleton == null or _climb.phase != ParkourClimbBehavior.Phase.HANGING:
		return
	var stepping: StringName = _climb.get("_step_slot")
	var t: float = _climb.get("_step_t")
	if stepping == &"" or t < 0.3 or t > 0.7:
		return
	var hold := _climb.get_hold()
	var right := (-hold.world_normal()).cross(Vector3.UP)
	var knees := Vector3.ZERO
	for bone_name in ["calf_l", "calf_r"]:
		var bone := _skeleton.find_bone(bone_name)
		knees += _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin
	var pelvis := _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("pelvis")).origin
	var lean := (knees * 0.5 - pelvis).dot(right)
	var planted_side := -1.0 if stepping == ShSupportTarget.SLOT_RIGHT_HAND else 1.0
	_lean_samples += 1
	if lean * planted_side > 0.0:
		_lean_toward_planted += 1


func _mark(label: String) -> void:
	_events.append({"frame": _frames.size(), "label": label})
	_still_pending = 18
	_still_label = label


## From behind and a little below, easing along with Chibi. The game HUD is hidden.
func _follow() -> void:
	for layer in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var hold := _climb.get_hold()
	var normal := hold.world_normal() if hold != null else Vector3.BACK
	var p := _player.chibi.global_position
	# Three-quarter view from her left and a little below the hands.
	var target := p + Vector3.UP * 1.05 - normal * 0.1
	var eye := p + normal * 1.3 + Vector3.UP * 0.8 - normal.cross(Vector3.UP) * 2.4
	if _camera.current:
		eye = _camera.global_position.lerp(eye, 0.12)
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
