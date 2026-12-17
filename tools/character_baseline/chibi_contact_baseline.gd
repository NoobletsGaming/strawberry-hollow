extends SceneTree
## Launch via tools/launch.gd. --out=/absolute/path [--suite=quick|all]
## Add --render to save paired rear/side views at selected physics ticks.
## Physics inputs are identical for OFF and default. Expected phase labels are
## diagnostic estimates from the authored contact convention, independent of IK.

const CHIBI := preload("res://features/character/chibi.tscn")
const LEFT := ShSupportTarget.SLOT_LEFT_FOOT
const RIGHT := ShSupportTarget.SLOT_RIGHT_FOOT

class PelvisProbe extends SkeletonModifier3D:
	var bone_index := -1
	var base_position := Vector3.ZERO
	var sampled_frame := -1
	func _process_modification_with_delta(_delta: float) -> void:
		var skeleton := get_skeleton()
		if skeleton != null and bone_index >= 0:
			base_position = skeleton.get_bone_pose_position(bone_index)
			sampled_frame = Engine.get_physics_frames()

class Driver extends Node:
	var before: Callable
	var after: Callable
	var view: Callable
	func _physics_process(_delta: float) -> void:
		if before.is_valid():
			before.call()
		if after.is_valid():
			after.call()

	func _process(_delta: float) -> void:
		if view.is_valid():
			view.call()

var world: Node3D
var actor: ShCharacter3D
var presenter: ChibiAnimationPresenter
var pelvis_probe: PelvisProbe
var modifier: ShPoseModifier3D
var receiver: ShPoseReceiver
var floor_body: AnimatableBody3D
var rear: Camera3D
var side: Camera3D
var side_view: SubViewport
var cases: Array[Dictionary] = []
var case_index := -1
var tick := 0
var out_dir := "/tmp/243-contact-baseline"
var suite := "all"
var camera_view := "rear"
var caption: Label
var render := false
var pending_capture := ""
var pending_physics_frame := -1
var requested_captures := 0
var matched_captures := 0
var dropped_captures := 0
var capture_busy := false
var capture_ticks: Dictionary = {}
var finished := false
var last_sample_frame := -1
var frames: FileAccess
var rows: FileAccess

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg.begins_with("--suite="):
			suite = arg.trim_prefix("--suite=")
		elif arg.begins_with("--view="):
			camera_view = arg.trim_prefix("--view=")
		elif arg == "--render":
			render = true
	call_deferred("_setup")

func _setup() -> void:
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 1
	DirAccess.make_dir_recursive_absolute(out_dir)
	rows = FileAccess.open(out_dir.path_join("samples.jsonl"), FileAccess.WRITE)
	if rows == null:
		printerr("Cannot open output")
		quit(1)
		return
	if render:
		frames = FileAccess.open(out_dir.path_join("frames.jsonl"), FileAccess.WRITE)
	root.size = Vector2i(1280, 720)
	world = Node3D.new()
	root.add_child(world)
	floor_body = AnimatableBody3D.new()
	floor_body.sync_to_physics = false
	world.add_child(floor_body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24, 1, 80)
	shape.shape = box
	floor_body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var surface := BoxMesh.new()
	surface.size = box.size
	mesh.mesh = surface
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.48, 0.35)
	mesh.material_override = mat
	floor_body.add_child(mesh)
	actor = CHIBI.instantiate() as ShCharacter3D
	world.add_child(actor)
	presenter = actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	presenter.face_travel = true
	modifier = presenter.pose_modifier
	receiver = presenter.pose_receiver
	modifier.use_physics_interpolation = false
	var skeleton := modifier.get_skeleton()
	pelvis_probe = PelvisProbe.new()
	pelvis_probe.name = "BaselinePelvisProbe"
	pelvis_probe.bone_index = skeleton.find_bone(String(modifier.rig_profile.pelvis_bone))
	skeleton.add_child(pelvis_probe)
	skeleton.move_child(pelvis_probe, modifier.get_index())
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.light_energy = 1.4
	light.shadow_enabled = true
	world.add_child(light)
	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.65, 0.78, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.9, 1)
	env.ambient_light_energy = 0.7
	env_node.environment = env
	world.add_child(env_node)
	rear = Camera3D.new()
	rear.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(rear)
	rear.current = true
	if render:
		side_view = SubViewport.new()
		side_view.size = Vector2i(1280, 720)
		side_view.world_3d = root.world_3d
		side_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(side_view)
		side = Camera3D.new()
		side.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		side_view.add_child(side)
		side.current = true
	if suite in ["cinema", "platforms"]:
		var overlay := CanvasLayer.new()
		root.add_child(overlay)
		caption = Label.new()
		caption.position = Vector2(24, 20)
		caption.add_theme_font_size_override("font_size", 22)
		caption.add_theme_color_override("font_color", Color.WHITE)
		caption.add_theme_color_override("font_shadow_color", Color.BLACK)
		caption.add_theme_constant_override("shadow_offset_x", 2)
		caption.add_theme_constant_override("shadow_offset_y", 2)
		overlay.add_child(caption)
	_build_cases()
	var driver := Driver.new()
	driver.process_physics_priority = -100
	driver.before = _drive
	driver.view = _view
	world.add_child(driver)
	modifier.modification_processed.connect(_sample)
	_next_case()

func _build_cases() -> void:
	var file := FileAccess.open("res://tools/character_baseline/chibi_contact_capture_ticks.json", FileAccess.READ)
	if file != null:
		capture_ticks = JSON.parse_string(file.get_as_text())
	if suite == "platforms":
		for surface: String in ["translate", "rotate", "cross20"]:
			var speeds := [1.8, 3.2, 4.8] if surface != "cross20" else [3.2, 4.8]
			for speed: float in speeds:
				for mode in ["off", "default"]:
					cases.append({"surface": surface, "speed": speed, "mode": mode, "trace": "steady"})
		return
	if suite == "review":
		for surface in ["up20", "down20"]:
			for mode in ["off", "default"]:
				cases.append({"surface": surface, "speed": 1.8, "mode": mode, "trace": "steady"})
		return
	if suite == "landing":
		for mode in ["off", "default"]:
			cases.append({"surface": "flat", "speed": 4.8, "mode": mode, "trace": "jump"})
		return
	if suite == "cinema":
		for surface: String in ["up20", "flat"]:
			for mode in ["off", "default"]:
				cases.append({"surface": surface, "speed": 1.8 if surface == "up20" else 3.2, "mode": mode, "trace": "steady"})
		return
	if suite == "focus":
		for surface: String in ["flat", "up20", "down20", "cross20", "translate", "rotate"]:
			var speeds := [0.0, 1.8, 3.2, 4.8] if surface in ["flat", "up20", "down20"] else [0.0, 1.8]
			for speed: float in speeds:
				for mode in ["off", "default"]:
					cases.append({"surface": surface, "speed": speed, "mode": mode, "trace": "steady"})
		for trace in ["start_brake", "turn_cut", "jump", "slide"]:
			for mode in ["off", "default"]:
				cases.append({"surface": "flat", "speed": 4.8, "mode": mode, "trace": trace})
		return
	var surfaces := ["flat", "up20", "down20", "cross20", "translate", "rotate"]
	var speeds := [0.0, 1.8, 3.2, 4.8]
	if suite == "quick":
		surfaces = ["up20"]
		speeds = [1.8]
	for surface: String in surfaces:
		for speed: float in speeds:
			for mode in ["off", "default"]:
				cases.append({"surface": surface, "speed": speed, "mode": mode, "trace": "steady"})
	if suite != "quick":
		for trace in ["start_brake", "turn_cut", "jump", "slide"]:
			for surface in ["flat", "up20", "down20"]:
				for mode in ["off", "default"]:
					cases.append({"surface": surface, "speed": 4.8, "mode": mode, "trace": trace})

func _next_case() -> void:
	case_index += 1
	if case_index >= cases.size():
		finished = true
		rows.flush()
		rows.close()
		print("Baseline complete: ", cases.size(), " cases in ", out_dir)
		if not capture_busy and pending_capture.is_empty():
			_finish_capture_report()
		return
	tick = 0
	var c := cases[case_index]
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF if c.mode == "off" else ChibiPosePreset.GroundFootMode.IDLE_AND_SLOPES
	receiver.clear_all()
	_set_floor(0)
	var surface_top := floor_body.global_transform * Vector3(0, 0.5, 4)
	actor.reset_to(Transform3D(Basis.IDENTITY, surface_top + Vector3.UP * 0.04))
	actor.set_intent(Vector3.ZERO, false)

func _set_floor(t: float) -> void:
	var c := cases[case_index]
	var angle := 0.0
	var roll := 0.0
	if c.surface == "up20":
		angle = deg_to_rad(20)
	elif c.surface == "down20":
		angle = deg_to_rad(-20)
	elif c.surface == "cross20":
		roll = deg_to_rad(20)
	var basis := Basis.from_euler(Vector3(angle, 0, roll))
	var shift := Vector3.ZERO
	if c.surface == "translate":
		shift.x = sin(t * 1.7) * 0.55
		shift.z = sin(t * 1.2) * 0.45
	elif c.surface == "rotate":
		basis = Basis(Vector3.UP, sin(t * 1.7) * deg_to_rad(18))
	floor_body.global_transform = Transform3D(basis, shift - basis * Vector3(0, 0.5, 0))

func _drive() -> void:
	if finished:
		return
	if tick >= 90:
		_next_case()
	if finished:
		return
	var c := cases[case_index]
	_set_floor(float(tick) / 60)
	var direction := Vector3.FORWARD * float(c.speed) / 4.8
	var jump := false
	var slide := false
	if tick < 8:
		direction = Vector3.ZERO
	if c.trace == "start_brake" and tick >= 52:
		direction = Vector3.ZERO
	elif c.trace == "turn_cut":
		if tick >= 35 and tick < 45:
			direction = Vector3.RIGHT
		elif tick >= 45:
			direction = Vector3.BACK
	elif c.trace == "jump":
		jump = tick == 35
	elif c.trace == "slide":
		slide = tick == 35
	actor.set_intent(direction, jump, slide)
	tick += 1

func _v(p: Vector3) -> Array:
	return [p.x, p.y, p.z]

func _sample() -> void:
	if finished or case_index < 0 or tick == 0 or last_sample_frame == Engine.get_physics_frames():
		return
	last_sample_frame = Engine.get_physics_frames()
	var c := cases[case_index]
	var phase := presenter._stride_state.phase
	var sample_tick := tick - 1
	var state := actor.snapshot()
	var row := {
		"case": case_index, "surface": c.surface, "speed_requested": c.speed,
		"mode": c.mode, "trace": c.trace, "tick": sample_tick,
		"physics_frame": Engine.get_physics_frames(), "process_frame": Engine.get_process_frames(),
		"phase": phase, "speed": state.speed, "grounded": state.grounded,
		"sliding": state.sliding, "rolling": state.rolling,
		"position": _v(actor.global_position),
		"pelvis_pose": _v(modifier.last_pelvis_pose_position()),
		"pelvis_probe_current": pelvis_probe.sampled_frame == Engine.get_physics_frames(),
		"pelvis_offset": _v(modifier.last_pelvis_pose_position() - pelvis_probe.base_position),
		"feet": {}
	}
	for slot in [LEFT, RIGHT]:
		var left: bool = slot == LEFT
		# Nominal loading around authored footfall, allowing overlap at walking speed.
		var local_phase := fposmod(phase - (0.0 if left else 0.5), 1.0)
		var stance_fraction := 0.60 if float(c.speed) <= 1.8 else (0.44 if float(c.speed) <= 3.2 else 0.40)
		var expected := "idle" if state.speed < 0.25 else ("stance" if local_phase < stance_fraction else "swing")
		if not state.grounded or state.sliding or state.rolling:
			expected = "free"
		var contact := modifier.measure_slot_contact_world(slot)
		var target := receiver.slot_target(slot)
		var foot := {"expected": expected, "valid": contact.get("valid", false),
			"token": receiver.slot_token(slot), "weight": receiver.slot_weight(slot),
			"state": str(receiver.slot_state(slot)), "source": "", "support_id": 0}
		if contact.get("valid", false):
			var p: Vector3 = contact.position
			foot["position"] = _v(p)
			foot["height"] = (floor_body.global_transform.affine_inverse() * p).y - 0.5
			foot["support_local_position"] = _v(floor_body.global_transform.affine_inverse() * p)
		if target != null:
			var anchor := target.resolve_world_transform(false)
			foot["source"] = str(target.source)
			foot["support_id"] = target.support_id
			foot["local_anchor"] = _v(target.local_transform.origin)
			foot["world_anchor"] = _v(anchor.origin)
			foot["normal_error_deg"] = rad_to_deg(anchor.basis.y.normalized().angle_to(floor_body.global_basis.y.normalized()))
			if contact.get("valid", false):
				foot["error_m"] = (contact.position as Vector3).distance_to(anchor.origin)
				foot["support_local_position"] = _v(floor_body.global_transform.affine_inverse() * (contact.position as Vector3))
		row.feet[str(slot)] = foot
	rows.store_line(JSON.stringify(row))
	var capture_key := "%s|%.1f|%s" % [c.surface, c.speed, c.trace]
	var wanted: Array = capture_ticks.get(capture_key, [34, 40, 50, 60, 70, 82, 86] if c.trace != "steady" else [50])
	if suite == "quick":
		wanted = [45, 50, 55, 60]
	if render and wanted.any(func(t: Variant) -> bool: return int(t) == sample_tick):
		requested_captures += 1
		var name := "case_%03d_tick_%03d" % [case_index, sample_tick]
		if capture_busy or not pending_capture.is_empty():
			_record_dropped_capture(name, "capture still busy")
		else:
			pending_capture = name
			pending_physics_frame = Engine.get_physics_frames()

func _view() -> void:
	if actor == null:
		return
	var focus := actor.global_position + Vector3.UP * 0.85
	if camera_view == "side":
		rear.global_position = focus + Vector3(2.35, 0.30, 0)
	else:
		rear.global_position = focus + Vector3(0, 0.30, 2.35)
	if caption != null and case_index >= 0 and case_index < cases.size():
		var c := cases[case_index]
		caption.text = "%s   %.1f m/s   %s   tick %d" % [c.surface, c.speed, c.mode, tick]

	rear.look_at(focus)
	if side != null:
		side.global_position = focus + Vector3(2.35, 0.30, 0)
		side.look_at(focus)
	if render and not pending_capture.is_empty() and not capture_busy:
		var name := pending_capture
		var expected_frame := pending_physics_frame
		pending_capture = ""
		capture_busy = true
		_capture_views(name, expected_frame)

func _record_dropped_capture(name: String, reason: String) -> void:
	dropped_captures += 1
	push_warning("Dropped capture %s: %s" % [name, reason])
	if frames != null:
		frames.store_line(JSON.stringify({"name": name, "status": "dropped", "reason": reason}))
		frames.flush()

func _finish_capture_report() -> void:
	if render:
		print("Captures requested: %d, matched: %d, dropped or mismatched: %d" % [
			requested_captures, matched_captures, dropped_captures])
		if frames != null:
			frames.close()
	quit()

func _capture_views(name: String, expected_frame: int) -> void:
	await RenderingServer.frame_post_draw
	var actual_frame := Engine.get_physics_frames()
	var matched := actual_frame == expected_frame
	if matched:
		matched_captures += 1
	else:
		dropped_captures += 1
		push_warning("Capture %s missed physics frame %d (got %d)" % [name, expected_frame, actual_frame])
	if frames != null:
		frames.store_line(JSON.stringify({"name": name, "status": "matched" if matched else "mismatched",
			"expected_physics_frame": expected_frame, "physics_frame": actual_frame,
			"process_frame": Engine.get_process_frames()}))
		frames.flush()
	var a := root.get_texture().get_image()
	var b := side_view.get_texture().get_image()
	if a != null and b != null:
		a.save_png(out_dir.path_join(name + "_rear.png"))
		b.save_png(out_dir.path_join(name + "_side.png"))
	capture_busy = false
	if finished and pending_capture.is_empty():
		_finish_capture_report()
