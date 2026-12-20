extends Node3D
## Act I timing and marks. The stage presents these decisions; the runner owns
## movement while the player is outside and after the doorway handoff.

const RIDE := preload("res://features/act_opening/ride.gd")
const SCORE := preload("res://features/act_opening/arrival_score.gd")
const STAGE := preload("res://features/act_opening/arrival_stage.gd")
const ADAPTIVE_ACTOR := preload("res://features/act_opening/adaptive_actor.gd")
const RUNNER := preload("res://features/runner/chibi_runner.tscn")
const HOME := preload("res://features/act_opening/home_discovery.gd")
const LUNCH := preload("res://features/act_opening/lunch.gd")
const WAIT_SECONDS := 38.0
const CALL_RADIUS := 3.0
const CALL_CENTER := Vector3(-5, 0, 7.5)
const EXIT_MARK := Vector3(-6, 0.18, 6.5)
const PHOTO_MARK := Vector3(0, -0.45, 3.5)
const DOOR_MARK := Vector3(3, 0.12, 2.7)
const INSIDE_MARK := Vector3(3, 0.12, -1.4)
const DURATIONS := {&"arrival": 7.0, &"photo": 5.0, &"departure": 8.0, &"dash": 3.5}

signal phase_changed(next: StringName)
signal photograph_taken(lens: Transform3D, fov: float)
signal entered_house

var use_adaptive := "--adaptive-destinations" in OS.get_cmdline_user_args()
var adaptive_actor
var automatic := true
var phase: StringName = &"ride"
var elapsed := 0.0
var phase_time := 0.0
var wait_elapsed := 0.0
var request_count := 0
var shutter_count := 0
var recall_count := 0
var recalling := false
var photo_lens := Transform3D.IDENTITY
var photo_fov := 58.0
var photo_frame: ImageTexture
var runner
var ride
var stage
var photo_camera: Camera3D
var gameplay_camera: Camera3D
var sequence_camera: Camera3D
var score
var home
var lunch
var _beeps_played := 0
var _catch_played := false
var _scrape_played := false
var _request: Button
var _restart: Button
var _last_request := -10.0
var _caption: Label
var _overlay: CanvasLayer
var _photo_start := Vector3.ZERO
var _previous_scripted_pos := Vector3.ZERO

func _ready() -> void:
	process_priority = 100
	var clock := get_node_or_null("/root/WorldClock")
	if clock:
		clock.set_presentation_time(10.5)
	_build_overlay()
	_build_cameras()
	_build_stage()
	_build_runner()
	home = HOME.new()
	home.name = "Home"
	add_child(home)
	home.setup(self)
	_start_ride()

func _build_cameras() -> void:
	photo_camera = Camera3D.new()
	photo_camera.name = "PhotoCamera"
	photo_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	photo_camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(40.0)) / 1.5))
	photo_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	add_child(photo_camera)
	photo_camera.position = Vector3(0, 0.65, 8.5)
	photo_camera.rotation.x = deg_to_rad(15)
	sequence_camera = Camera3D.new()
	sequence_camera.name = "SequenceCamera"
	sequence_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sequence_camera.fov = 62
	add_child(sequence_camera)

func _build_stage() -> void:
	stage = STAGE.new()
	stage.name = "ArrivalStage"
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(stage)
	_add_road_support()
	score = SCORE.new()
	add_child(score)
	# Replace the survey's parked car with the animated arrival proxy.
	for child in $Survey/Street.get_children():
		if child.name in [&"Part072", &"Part073"]:
			child.visible = false
	# Keep the jamb and lintel; the staged leaf moves on the same hinge.
	var leaf: Node3D = $Survey/House/FrontDoor
	for name_to_hide in ["Solid001", "Part002", "Part003", "Part004"]:
		var piece := leaf.get_node_or_null(name_to_hide) as Node3D
		if piece:
			piece.visible = false
			var collision := piece.get_node_or_null("Collision") as CollisionShape3D
			if collision:
				collision.set_deferred("disabled", true)

func _build_runner() -> void:
	if use_adaptive:
		adaptive_actor = ADAPTIVE_ACTOR.new()
		adaptive_actor.name = "AdaptiveActor"
		add_child(adaptive_actor)
		adaptive_actor.attach(self)
		runner = adaptive_actor.body
		gameplay_camera = adaptive_actor.player.camera
		_configure_adaptive_appearance()
		runner.visible = false
		return
	runner = RUNNER.instantiate()
	runner.name = "Runner"
	runner.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	runner.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(runner)
	gameplay_camera = runner.get_node("MainCamera3D")
	var ribbon := runner.get_node_or_null("VisualPivot/RibbonAnchor") as Node3D
	if ribbon:
		ribbon.visible = false
	for part in runner.find_children("*", "MeshInstance3D", true, false):
		var label := str(part.name).to_lower()
		if "eyewear |" in label or "scarf |" in label or "sneaker" in label or "crossed lace" in label:
			part.hide()
	_add_slip_ons()
	var tree: AnimationTree = runner.anim_ctrl.anim_tree
	if tree:
		tree.process_mode = Node.PROCESS_MODE_ALWAYS
	var emoji := runner.get_node_or_null("TouchControlsHUD/EmojiPicker") as CanvasLayer
	if emoji:
		emoji.visible = false
		emoji.set_process_input(false)
		emoji.set_process_unhandled_input(false)
		emoji.set_process_unhandled_key_input(false)
	runner.visible = false

func _start_ride() -> void:
	stage.visible = true
	stage.set_ride_mode(true)
	score.update_stage(&"ride", 0, stage.truck.position, stage.trolley.position)
	if not use_adaptive:
		runner.touch_hud.visible = false
	runner.visible = false
	ride = RIDE.new()
	ride.name = "Ride"
	ride.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ride.route_curve = preload("res://levels/act_i/ride_route.gd").make_curve()
	ride.automatic = false
	add_child(ride)
	ride.finished.connect(_on_ride_finished)
	phase = &"ride"
	ride.get_node("Vehicle/Camera").make_current()

func _on_ride_finished() -> void:
	if phase != &"ride":
		return
	if is_instance_valid(ride):
		# Remove the old viewport camera before selecting the next one. A queued
		# camera can otherwise trigger viewport fallback when it exits later.
		var old_ride: Node = ride
		old_ride.queue_free()
		remove_child(old_ride)
	ride = null
	_change_phase(&"arrival")
	$Terrain.visible = true
	$Survey.visible = true
	$NaturalBoundaries.visible = true
	stage.visible = true
	stage.set_ride_mode(false)
	runner.visible = true
	runner.global_position = EXIT_MARK
	_previous_scripted_pos = EXIT_MARK
	runner.rotation.y = PI
	_update_stage()

func _change_phase(next: StringName) -> void:
	phase = next
	phase_time = 0.0
	_request.visible = next == &"wait"
	_request.text = "Ask to go in  •  E"
	if next == &"wait":
		_request.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_request.offset_left = -204
		_request.offset_right = -20
		_request.offset_top = 20
		_request.offset_bottom = 72
	elif next == &"inside":
		_request.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_request.offset_left = -204
		_request.offset_right = -20
		_request.offset_top = -82
		_request.offset_bottom = -30
	_restart.visible = next == &"home_complete"
	_caption.visible = false
	phase_changed.emit(next)

## Advance the story clock; automatic=false permits repeatable review drives.
func advance(seconds: float) -> void:
	if seconds <= 0:
		return
	var remaining := seconds
	while remaining > 0.00001:
		var step := minf(remaining, 0.05)
		remaining -= step
		elapsed += step
		phase_time += step
		if phase == &"ride":
			if is_instance_valid(ride):
				ride.advance(step)
			continue
		if phase == &"box":
			home.advance(step, phase)
			if not home.opening_box:
				_change_phase(&"inside")
				_enable_runner()
			continue
		if phase == &"lunch":
			lunch.advance(step)
			continue
		if phase == &"wait":
			wait_elapsed += step
			_update_recall(step)
			if wait_elapsed >= WAIT_SECONDS:
				_begin_photo()
		elif phase == &"arrival" and phase_time >= DURATIONS[&"arrival"]:
			_change_phase(&"wait")
			_enable_runner()
		elif phase == &"photo":
			if _beeps_played < 3 and phase_time >= float(_beeps_played) + 0.05:
				score.cue("beep", 1.0 + _beeps_played * 0.08)
				_beeps_played += 1
			if phase_time >= 3.0 and shutter_count == 0:
				_take_photo()
			if phase_time >= DURATIONS[&"photo"]:
				_change_phase(&"departure")
		elif phase == &"departure" and phase_time >= DURATIONS[&"departure"]:
			_change_phase(&"dash")
		elif phase == &"dash" and phase_time >= DURATIONS[&"dash"]:
			_update_stage()
			_finish_inside()
		_update_stage()
		if phase in [&"inside", &"home_complete"]:
			home.advance(step, phase)
			if phase == &"inside" and home.return_called:
				var p: Vector3 = runner.global_position
				if absf(p.y) < 0.65 and Vector2(p.x - 3.0, p.z + 1.0).length() < 1.25:
					_start_lunch()
			_refresh_home_request()

func _process(delta: float) -> void:
	if use_adaptive and (OS.has_feature("mobile") or "--mobile-menu" in OS.get_cmdline_user_args()):
		if phase in [&"wait", &"inside"]:
			_request.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
			_request.offset_left = -92
			_request.offset_right = 92
			_request.offset_top = 20
			_request.offset_bottom = 72
	# Keep the shared movement controls, while removing unrelated adventure HUD.
	if is_instance_valid(runner) and phase in [&"wait", &"inside", &"home_complete"]:
		var hud_root: Control = adaptive_actor.hud.get_node_or_null("HUDRoot") if use_adaptive else runner.get_node_or_null("TouchControlsHUD/HUDRoot")
		if hud_root:
			for widget in ["Expressions", "InventoryHotbarHUD", "PauseGear"]:
				if use_adaptive and widget == "PauseGear":
					continue
				var item := hud_root.get_node_or_null(widget) as CanvasItem
				if item:
					item.hide()
	if automatic:
		advance(delta)
	_ensure_phase_camera()

func _ensure_phase_camera() -> void:
	var expected: Camera3D
	match phase:
		&"arrival", &"departure", &"dash", &"box", &"lunch":
			expected = sequence_camera
		&"photo":
			expected = photo_camera
		&"wait", &"home_complete":
			expected = gameplay_camera
		&"inside":
			expected = sequence_camera if home.window_view else gameplay_camera
		&"ride":
			if is_instance_valid(ride):
				expected = ride.get_node_or_null("Vehicle/Camera") as Camera3D
	if is_instance_valid(expected) and expected.is_inside_tree() \
			and get_viewport().get_camera_3d() != expected:
		expected.make_current()

func request_enter() -> void:
	if phase != &"wait" or recalling or elapsed - _last_request < 0.8:
		return
	_last_request = elapsed
	request_count += 1
	score.cue("ask", 0.95 + request_count * 0.17)
	if request_count >= 3:
		_begin_photo()

func _begin_photo() -> void:
	if phase != &"wait":
		return
	_change_phase(&"photo")
	_disable_runner()
	runner.visible = true
	_photo_start = runner.global_position
	_previous_scripted_pos = _photo_start
	photo_camera.make_current()

func _take_photo() -> void:
	if shutter_count != 0:
		return
	shutter_count = 1
	score.cue("shutter")
	photo_lens = photo_camera.global_transform
	photo_fov = photo_camera.fov
	photograph_taken.emit(photo_lens, photo_fov)
	# Preserve the rendered frame for a later look back when rendering is available.
	if DisplayServer.get_name() != "headless":
		_capture_photo_frame()

func _capture_photo_frame() -> void:
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var image := get_viewport().get_texture().get_image()
	if image != null and not image.is_empty():
		photo_frame = ImageTexture.create_from_image(image)

func _disable_runner() -> void:
	if use_adaptive:
		adaptive_actor.set_scripted(true)
		return
	runner.chibi_input.set_gameplay_input_suppressed(true)
	runner.process_mode = Node.PROCESS_MODE_DISABLED
	var tree: AnimationTree = runner.anim_ctrl.anim_tree
	if tree:
		tree.process_mode = Node.PROCESS_MODE_ALWAYS
	runner.touch_hud.visible = false
	runner.velocity = Vector3.ZERO

func _enable_runner() -> void:
	if use_adaptive:
		runner.reset_physics_interpolation()
		adaptive_actor.set_scripted(false)
		return
	runner.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	runner.reset_physics_interpolation()
	runner.process_mode = Node.PROCESS_MODE_INHERIT
	var tree: AnimationTree = runner.anim_ctrl.anim_tree
	if tree:
		tree.process_mode = Node.PROCESS_MODE_INHERIT
	runner.touch_hud.visible = true
	runner.chibi_input.set_gameplay_input_suppressed(false)
	runner.get_node("MainCamera3D").make_current()
	runner.camera_ctrl.reset_after_teleport(true)

func _finish_inside() -> void:
	if phase != &"dash":
		return
	runner.global_position = INSIDE_MARK
	runner.rotation.y = 0
	runner.visible = true
	_change_phase(&"inside")
	_enable_runner()
	home.enter()
	entered_house.emit()

func request_home_box() -> void:
	if phase != &"inside" or not home.begin_box(runner.global_position):
		return
	_change_phase(&"box")
	_disable_runner()
	runner.visible = true
	_previous_scripted_pos = runner.global_position
	sequence_camera.make_current()

func _refresh_home_request() -> void:
	if phase != &"inside":
		return
	_request.text = "Open box  •  E"
	_request.visible = home.can_open(runner.global_position)

func _start_lunch() -> void:
	if phase != &"inside":
		return
	_change_phase(&"lunch")
	_disable_runner()
	home.leave_for_lunch()
	lunch = LUNCH.new()
	lunch.name = "Lunch"
	add_child(lunch)
	lunch.finished.connect(_finish_lunch)
	lunch.start(self)

func _finish_lunch() -> void:
	runner.global_position = Vector3(3, 0.12, -1)
	runner.rotation = Vector3.ZERO
	runner.visible = true
	_change_phase(&"home_complete")
	_enable_runner()

func _update_recall(delta: float) -> void:
	var here: Vector3 = runner.global_position
	var flat := Vector2(here.x - CALL_CENTER.x, here.z - CALL_CENTER.z)
	if not recalling and flat.length() > CALL_RADIUS:
		recalling = true
		recall_count += 1
		score.cue("call")
		if use_adaptive:
			adaptive_actor.player.set_controls_enabled(false)
			adaptive_actor.set_scripted(true)
		else:
			runner.chibi_input.set_gameplay_input_suppressed(true)
	if recalling:
		var target := Vector3(CALL_CENTER.x + flat.normalized().x * 1.8, here.y,
			CALL_CENTER.z + flat.normalized().y * 1.8)
		runner.global_position = here.move_toward(target, delta * 2.4)
		runner.velocity = Vector3.ZERO
		if runner.global_position.distance_to(target) < 0.05:
			recalling = false
			if use_adaptive:
				_enable_runner()
			else:
				runner.chibi_input.set_gameplay_input_suppressed(false)

## Review controls share the live look and movement paths.
func look_by(delta: Vector2) -> void:
	if phase == &"ride" and is_instance_valid(ride):
		ride.look_by(delta)
	elif phase in [&"wait", &"inside", &"home_complete"]:
		if use_adaptive:
			adaptive_actor.player.look_by(delta / 0.0055)
		else:
			runner.camera_ctrl.apply_look(delta)

func set_player_position(pos: Vector3) -> void:
	if is_instance_valid(runner):
		runner.global_position = pos
		runner.velocity = Vector3.ZERO
		if use_adaptive:
			runner.reset_physics_interpolation()
			adaptive_actor.player.refresh_camera_target()

func replay() -> void:
	if is_instance_valid(lunch):
		lunch.queue_free()
		remove_child(lunch)
		lunch = null
	home.reset()
	if is_instance_valid(ride):
		ride.queue_free()
		ride = null
	_disable_runner()
	request_count = 0
	shutter_count = 0
	recall_count = 0
	recalling = false
	elapsed = 0
	wait_elapsed = 0
	phase_time = 0
	_last_request = -10
	photo_frame = null
	_beeps_played = 0
	_catch_played = false
	_scrape_played = false
	photo_lens = Transform3D.IDENTITY
	stage.close_door(0)
	_start_ride()

func _update_stage() -> void:
	if phase in [&"ride", &"home_complete"]:
		return
	stage.animate(elapsed, phase, request_count, phase_time, elapsed - _last_request)
	score.update_stage(phase, phase_time, stage.truck.position, stage.trolley.position)
	if phase == &"arrival" and phase_time > 1.0 and not _scrape_played:
		_scrape_played = true
		score.cue("scrape")
	if phase == &"arrival":
		var u := smoothstep(0.15, 1.0, phase_time / 7.0)
		var pos := stage.path_point([EXIT_MARK, Vector3(-5.5, 0.18, 7.5),
			CALL_CENTER + Vector3.UP * 0.18], u) as Vector3
		_place_scripted_runner(pos, CALL_CENTER + Vector3(0, 0, 1), 0.05)
		var cam: Camera3D = $SequenceCamera
		cam.position = Vector3(-4.5, 1.5, 9.0).lerp(Vector3(-2.0, 1.5, 7.0), u)
		cam.look_at(runner.global_position + Vector3.UP * 0.9)
		cam.make_current()
	elif phase == &"photo":
		var u := smoothstep(0.0, 1.9, phase_time)
		var pos := stage.path_point([_photo_start, Vector3(-3, 0.18, 8.5),
			Vector3(-0.7, -0.45, 5.0), PHOTO_MARK], u) as Vector3
		var target := Vector3(0, 0, 9) if u >= 1.0 else PHOTO_MARK
		_place_scripted_runner(pos, target, 0.05)
		runner.rotation.z = sin(phase_time * 5) * 0.035 if u >= 1.0 else 0.0
		photo_camera.make_current()
	elif phase == &"departure":
		runner.rotation.z = 0
		_place_scripted_runner(PHOTO_MARK, Vector3(0, 0, 9), 0.05)
		var cam: Camera3D = $SequenceCamera
		var side := smoothstep(0.3, 1.4, phase_time) * (1.0 - smoothstep(3.0, 4.2, phase_time))
		cam.position = Vector3(-1.5, 1.6, 8.0).lerp(Vector3(1.7, 1.25, 8.0), side)
		cam.look_at(Vector3(0, 1.1, 2.0).lerp(Vector3(1.9, 0.65, 4.25), side))
		cam.make_current()
	elif phase == &"dash":
		var u := smoothstep(0.0, 1.7, phase_time)
		var pos := stage.path_point([PHOTO_MARK, Vector3(2.8, -0.45, 3.5),
			Vector3(3, -0.30, 2.45), Vector3(3, -0.15, 2.15),
			Vector3(3, 0, 1.8), Vector3(3, 0, -0.2), INSIDE_MARK], u) as Vector3
		var target := Vector3(3, 0, 1.8) if u < 0.6 else INSIDE_MARK
		_place_scripted_runner(pos, target, 0.05)
		var cam: Camera3D = $SequenceCamera
		var cam_pos := stage.path_point([Vector3(0.4, 1.55, 6.6), Vector3(2.7, 1.5, 2.7),
			Vector3(2.9, 1.45, -0.7)], smoothstep(0.4, 2.0, phase_time)) as Vector3
		cam.position = cam_pos
		cam.look_at(runner.global_position + Vector3.UP * 0.85)
		cam.make_current()
		if phase_time > 3.1:
			stage.close_door((phase_time - 3.1) / 0.4)
	elif phase == &"inside":
		stage.close_door(1.0)
	if phase == &"dash" and phase_time > 3.1 and not _catch_played:
		_catch_played = true
		score.cue("catch")

func _place_scripted_runner(pos: Vector3, target: Vector3, dt: float) -> void:
	var speed := _previous_scripted_pos.distance_to(pos) / dt
	runner.global_position = pos
	_previous_scripted_pos = pos
	var direction := target - pos
	if Vector2(direction.x, direction.z).length_squared() > 0.001:
		runner.rotation.y = atan2(-direction.x, -direction.z)
	if use_adaptive:
		adaptive_actor.stage_walk(speed, dt)
	elif runner.anim_ctrl:
		runner.anim_ctrl.set_locomotion_gait(speed, runner.config, dt)


func _exit_tree() -> void:
	var clock := get_node_or_null("/root/WorldClock")
	if clock:
		clock.reset_presentation_overrides()

func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.name = "Overlay"
	add_child(_overlay)
	_caption = Label.new()
	_caption.name = "Caption"
	_caption.text = "Change can be scary..."
	_caption.add_theme_font_size_override("font_size", 26)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_caption.position = Vector2(0, 70)
	_caption.size = Vector2(500, 44)
	_caption.add_theme_color_override("font_shadow_color", Color(0.12, 0.12, 0.1, 0.9))
	_caption.add_theme_constant_override("shadow_offset_x", 2)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_overlay.add_child(_caption)
	# Anchor once in the viewport after parenting.
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_caption.offset_left = -250
	_caption.offset_right = 250
	_caption.offset_top = 70
	_caption.offset_bottom = 114
	_request = Button.new()
	_request.name = "Request"
	_request.text = "Ask to go in  •  E"
	_request.custom_minimum_size = Vector2(180, 52)
	_overlay.add_child(_request)
	_request.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_request.offset_left = -204
	_request.offset_right = -20
	_request.offset_top = 20
	_request.offset_bottom = 72
	_request.pressed.connect(_on_request_pressed)
	_request.hide()
	_restart = Button.new()
	_restart.name = "Replay"
	_restart.text = "Replay"
	_restart.custom_minimum_size = Vector2(110, 44)
	_overlay.add_child(_restart)
	_restart.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_restart.offset_left = -134
	_restart.offset_right = -20
	_restart.offset_top = 20
	_restart.offset_bottom = 68
	_restart.pressed.connect(replay)
	_restart.hide()
	_caption.hide()

func _on_request_pressed() -> void:
	if phase == &"wait":
		request_enter()
	elif phase == &"inside":
		request_home_box()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and _request.visible and phase in [&"wait", &"inside"] \
			and _request.get_global_rect().has_point(event.position):
		_on_request_pressed()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if phase == &"wait" and (event.is_action_pressed("pick_up") or event.keycode == KEY_ENTER):
			request_enter()
			get_viewport().set_input_as_handled()
		elif phase == &"inside" and (event.is_action_pressed("pick_up") or event.keycode == KEY_ENTER):
			request_home_box()
			get_viewport().set_input_as_handled()
		elif phase in [&"inside", &"home_complete"] and event.keycode == KEY_R:
			replay()
			get_viewport().set_input_as_handled()


func _add_road_support() -> void:
	var body := StaticBody3D.new()
	body.name = "DrivewaySupport"
	add_child(body)
	for oval in [
		[Vector3(-8, 0.12, 6), Vector3(5.4, 0.10, 4.9)],
		[Vector3(-1, 0.12, 10), Vector3(3.25, 0.10, 3.25)]
	]:
		var shape := CollisionShape3D.new()
		var hull := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for j in 32:
			var angle := TAU * j / 32
			for y in [-0.05, 0.05]:
				points.append(Vector3(cos(angle) * oval[1].x, y, sin(angle) * oval[1].z))
		hull.points = points
		shape.shape = hull
		shape.position = oval[0]
		body.add_child(shape)
	var car_shape := CollisionShape3D.new()
	var car_box := BoxShape3D.new()
	car_box.size = Vector3(4.1, 1.35, 1.9)
	car_shape.shape = car_box
	car_shape.position = Vector3(-8, 0.84, 5)
	body.add_child(car_shape)

func _add_slip_ons() -> void:
	# Plain travel shoes; the wardrobe sneakers and their laces are hidden.
	var pivot := runner.get_node("VisualPivot") as Node3D
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("a77a58")
	for x in [-0.13, 0.13]:
		var shoe := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		shoe.mesh = mesh
		shoe.material_override = material
		shoe.scale = Vector3(0.19, 0.13, 0.32)
		shoe.position = Vector3(x, 0.065, -0.035)
		pivot.add_child(shoe)
		shoe.name = "TravelShoe%d" % (1 if x < 0 else 2)

## Shared access to the actor during the home performance.
func player_position() -> Vector3:
	return runner.global_position

func player_transform() -> Transform3D:
	return runner.global_transform

func player_yaw() -> float:
	return runner.rotation.y

func player_skeleton() -> Skeleton3D:
	var skeletons: Array[Node] = runner.find_children("*", "Skeleton3D", true, false)
	return skeletons[0] as Skeleton3D if not skeletons.is_empty() else null

func _configure_adaptive_appearance() -> void:
	for part in runner.find_children("*", "MeshInstance3D", true, false):
		var label := str(part.name).to_lower()
		if ("eyewear" in label or "goggle" in label or "scarf" in label
				or "sneaker" in label or "everyday soles" in label
				or "everyday laces" in label
				or "crossed lace" in label):
			# The Adaptive dive gear can change wardrobe visibility on motion updates.
			# Remove these meshes from rendering for the opening's entire visit.
			part.layers = 0
			part.hide()
	_add_adaptive_slip_ons()

func _add_adaptive_slip_ons() -> void:
	var rig: Skeleton3D = adaptive_actor.rig
	if rig == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("a77a58")
	for side in ["_l", "_r"]:
		var idx := rig.find_bone("foot" + side)
		if idx < 0:
			continue
		var socket := BoneAttachment3D.new()
		rig.add_child(socket)
		socket.bone_name = "foot" + side
		var shoe := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		shoe.mesh = mesh
		shoe.material_override = material
		shoe.name = "TravelShoe" + side
		socket.add_child(shoe)
		var rest := rig.get_bone_global_rest(idx)
		shoe.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + Vector3(0, -0.018, 0.038))
		shoe.scale = Vector3(0.19, 0.13, 0.32)

func player_visual_pivot() -> Node3D:
	return runner.get_node_or_null("VisualPivot") as Node3D
