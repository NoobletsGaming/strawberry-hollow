extends SceneTree
## Launch via tools/launch.gd. --out=/absolute/path [--suite=quick|all]
## Add --render to save paired rear/side views at selected physics ticks.
## Physics inputs are identical for OFF and default. Expected phase labels are
## diagnostic estimates from the authored contact convention, independent of IK.

const CHIBI := preload("res://features/character/chibi.tscn")
const SkinProbe := preload("res://tools/character_baseline/chibi_skin_contact_probe.gd")
const NoActionGrounding := preload("res://tools/character_baseline/chibi_no_action_grounding.gd")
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
var skin_probe: SkinProbe
var floor_body: PhysicsBody3D
var crest_exit: StaticBody3D
var rear: Camera3D
var side: Camera3D
var side_view: SubViewport
var cases: Array[Dictionary] = []
var case_index := -1
var tick := 0
var out_dir := "/tmp/243-contact-baseline"
var suite := "all"
var camera_view := "rear"
var action_grounding := true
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
var action_ticks := 0
var recovered_ticks := 0
var missing_actions := 0
var roll_requested := false
var warmup_ticks := 0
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
		elif arg == "--actions=off":
			action_grounding = false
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
	if suite == "body":
		floor_body = StaticBody3D.new()
	else:
		var moving_floor := AnimatableBody3D.new()
		moving_floor.sync_to_physics = false
		floor_body = moving_floor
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
	if suite == "body":
		crest_exit = StaticBody3D.new()
		world.add_child(crest_exit)
		var exit_shape := CollisionShape3D.new()
		var exit_box := BoxShape3D.new()
		exit_box.size = Vector3(24, 1, 24)
		exit_shape.shape = exit_box
		crest_exit.add_child(exit_shape)
		var exit_mesh := MeshInstance3D.new()
		var exit_surface := BoxMesh.new()
		exit_surface.size = exit_box.size
		exit_mesh.mesh = exit_surface
		exit_mesh.material_override = mat
		crest_exit.add_child(exit_mesh)
	actor = CHIBI.instantiate() as ShCharacter3D
	world.add_child(actor)
	presenter = actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	presenter.face_travel = true
	if not action_grounding:
		presenter._accessory_motion._action_grounding = NoActionGrounding.new()
	modifier = presenter.pose_modifier
	receiver = presenter.pose_receiver
	modifier.use_physics_interpolation = false
	var skeleton := modifier.get_skeleton()
	if suite == "body":
		skin_probe = SkinProbe.new()
		skin_probe.bind(skeleton)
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
	if suite in ["cinema", "platforms", "body"]:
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
	if suite == "body":
		for surface in ["flat", "up20", "down20"]:
			for trace in ["slide_hold", "roll_land"]:
				for mode in ["body_off", "body_on"]:
					cases.append({"surface": surface, "speed": 4.8 if trace == "slide_hold" else 1.8,
						"mode": mode, "trace": trace})
		for surface in ["crest20", "cross20"]:
			for mode in ["body_off", "body_on"]:
				cases.append({"surface": surface, "speed": 3.2, "mode": mode, "trace": "steady"})
		return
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
	if suite == "body" and case_index >= 0:
		var previous := cases[case_index]
		if previous.trace in ["slide_hold", "roll_land"] and action_ticks == 0:
			missing_actions += 1
			printerr("Missing requested action in body case ", case_index, " ", previous)
		elif previous.trace == "roll_land" and recovered_ticks == 0:
			missing_actions += 1
			printerr("Missing roll recovery in body case ", case_index)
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
	action_ticks = 0
	recovered_ticks = 0
	roll_requested = false
	var c := cases[case_index]
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF if c.mode == "off" else ChibiPosePreset.GroundFootMode.IDLE_AND_SLOPES
	if suite == "body":
		modifier.body_alignment_enabled = c.mode == "body_on"
		# A slightly higher diagnostic jump permits a valid roll even uphill.
		actor.jump_velocity = 7.0 if c.trace == "roll_land" else 5.5
	receiver.clear_all()
	_set_floor(0)
	var surface_top := floor_body.global_transform * Vector3(0, 0.5, -10.5 if c.surface == "crest20" else 4)
	actor.reset_to(Transform3D(Basis.IDENTITY, surface_top + Vector3.UP * 0.04))
	actor.set_intent(Vector3.ZERO, false)
	if suite == "body":
		# Let the new static surface reach the physics server before spawning.
		warmup_ticks = 3
		actor.set_physics_process(false)

func _set_floor(t: float) -> void:
	var c := cases[case_index]
	var angle := 0.0
	var roll := 0.0
	if c.surface in ["up20", "crest20"]:
		angle = deg_to_rad(20)
	elif c.surface == "down20":
		angle = deg_to_rad(-20)
	elif c.surface == "cross20":
		roll = deg_to_rad(20)
	var basis := Basis.from_euler(Vector3(angle, 0, roll))
	var shift := Vector3.ZERO
	if suite == "body":
		var crest: bool = c.surface == "crest20"
		var floor_shape := floor_body.get_child(0) as CollisionShape3D
		var floor_mesh := floor_body.get_child(1) as MeshInstance3D
		(floor_shape.shape as BoxShape3D).size.z = 24 if crest else 80
		(floor_mesh.mesh as BoxMesh).size.z = 24 if crest else 80
		crest_exit.collision_layer = 1 if crest else 0
		(crest_exit.get_child(1) as MeshInstance3D).visible = crest
		var exit_basis := Basis(Vector3.RIGHT, deg_to_rad(-20))
		crest_exit.global_transform = Transform3D(exit_basis, exit_basis * Vector3(0, -0.5, -12))
		if crest:
			shift = basis * Vector3(0, 0, 12)
	if c.surface == "translate":
		shift.x = sin(t * 1.7) * 0.55
		shift.z = sin(t * 1.2) * 0.45
	elif c.surface == "rotate":
		basis = Basis(Vector3.UP, sin(t * 1.7) * deg_to_rad(18))
	floor_body.global_transform = Transform3D(basis, shift - basis * Vector3(0, 0.5, 0))

func _drive() -> void:
	if finished:
		return
	if warmup_ticks > 0:
		warmup_ticks -= 1
		if warmup_ticks == 0:
			var current := cases[case_index]
			var top := floor_body.global_transform * Vector3(0, 0.5, -10.5 if current.surface == "crest20" else 4)
			receiver.clear_all()
			actor.reset_to(Transform3D(Basis.IDENTITY, top + Vector3.UP * 0.04))
			actor.set_physics_process(true)
		return
	if tick >= (145 if suite == "body" and cases[case_index].trace == "roll_land" else 90):
		_next_case()
		if warmup_ticks > 0:
			return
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
	elif c.trace == "slide_hold":
		slide = tick >= 35 and tick < 65
	elif c.trace == "roll_land":
		jump = tick == 15
		var state := actor.snapshot()
		if not roll_requested and not state.grounded and state.vertical_speed < -3.0:
			slide = true
			roll_requested = true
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
	if suite == "body":
		var trace: String = c.trace
		if (trace == "slide_hold" and state.sliding) or (trace == "roll_land" and state.rolling):
			action_ticks += 1
		elif action_ticks > 0 and state.grounded and not state.sliding and not state.rolling:
			recovered_ticks += 1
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
	if suite == "body":
		row["jump_velocity"] = actor.jump_velocity
		row["action_grounding"] = action_grounding
		row["skin_rest_error_max_m"] = skin_probe.rest_error_max_m
		row["skin_clearance"] = skin_probe.measure(floor_body, crest_exit if c.surface == "crest20" else null)
		var skeleton := modifier.get_skeleton()
		var lower_spine := skeleton.find_bone("spine_01")
		var upper_spine := skeleton.find_bone("spine_02")
		row["torso_valid"] = lower_spine >= 0 and upper_spine >= 0
		if lower_spine >= 0 and upper_spine >= 0:
			var a := skeleton.global_transform * skeleton.get_bone_global_pose(lower_spine).origin
			var b := skeleton.global_transform * skeleton.get_bone_global_pose(upper_spine).origin
			var up := (b - a).normalized()
			var forward := Vector3(state.facing.x, 0, state.facing.z).normalized()
			var right := forward.cross(Vector3.UP)
			row["torso_lean_deg"] = rad_to_deg(atan2(up.dot(forward), up.dot(Vector3.UP)))
			row["torso_side_deg"] = rad_to_deg(atan2(up.dot(right), up.dot(Vector3.UP)))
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
		var surface_body := floor_body
		if contact.get("valid", false):
			var p: Vector3 = contact.position
			if c.surface == "crest20" and p.z < 0:
				surface_body = crest_exit
			foot["position"] = _v(p)
			foot["height"] = (surface_body.global_transform.affine_inverse() * p).y - 0.5
			foot["support_local_position"] = _v(surface_body.global_transform.affine_inverse() * p)
		if target != null:
			var anchor := target.resolve_world_transform(false)
			var target_support := target.get_support()
			if c.surface == "crest20" and (target_support == floor_body or target_support == crest_exit):
				surface_body = target_support as PhysicsBody3D
			foot["source"] = str(target.source)
			foot["support_id"] = target.support_id
			foot["local_anchor"] = _v(target.local_transform.origin)
			foot["world_anchor"] = _v(anchor.origin)
			foot["normal_error_deg"] = rad_to_deg(anchor.basis.y.normalized().angle_to(surface_body.global_basis.y.normalized()))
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
	elif camera_view == "ground":
		focus = actor.global_position + Vector3.UP * 0.30
		rear.global_position = actor.global_position + Vector3(1.65, 0.30, 0)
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
	quit(1 if missing_actions > 0 else 0)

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
