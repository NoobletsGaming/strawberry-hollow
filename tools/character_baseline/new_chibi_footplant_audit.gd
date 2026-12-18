extends SceneTree
## Live New Chibi Gym footplant trace. Run through tools/launch.gd.

const GYM := "res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn"
const COURSE := preload("res://features/footplant_course/footplant_course.gd")
const SLOTS := [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]
const START := Vector3(0, 0.08, 24.4)
const MIDCOURSE_Z := 17.5
const FAR_Z := 10.6

class Driver extends Node:
	var step: Callable

	func _physics_process(_delta: float) -> void:
		if step.is_valid():
			step.call()

var player: ChibiPlayer
var actor: ShCharacter3D
var modifier: ShPoseModifier3D
var receiver: ShPoseReceiver
var course: Node3D
var deck_shape: CollisionShape3D
var camera: Camera3D
var caption: Label
var output: FileAccess
var mode := "default"
var view := "rear"
var suite := "route"
var path := ""
var route_path := "straight"
var offset_x := 0.0
var offset_valid := true
var stage := "warmup"
var stage_ticks := 0
var speed_index := 0
var speeds := [1.8, 4.8, 4.8 * ChibiPlayer.KEYBOARD_SPRINT_MULTIPLIER]
var last_frame := -1
var previous := {}
var counts := {"samples": 0, "sample_frame_gaps": 0, "missing_sole_samples": 0,
	"missing_loaded": 0, "over_3cm": 0, "face_missing": 0, "distinct_normal_ticks": 0,
	"simultaneous_loaded_ticks": 0, "distinct_face_ticks": 0,
	"loaded_left_ticks": 0, "loaded_right_ticks": 0,
	"over_3deg_left_ticks": 0, "over_3deg_right_ticks": 0}
var finished := false
var total_ticks := 0
var start_recoveries := 0
var vertices: PackedVector3Array
var indices: PackedInt32Array


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--view="):
			view = arg.trim_prefix("--view=")
		elif arg.begins_with("--suite="):
			suite = arg.trim_prefix("--suite=")
		elif arg.begins_with("--out="):
			path = arg.trim_prefix("--out=")
		elif arg.begins_with("--path="):
			route_path = arg.trim_prefix("--path=")
		elif arg.begins_with("--offset-x="):
			var value := arg.trim_prefix("--offset-x=")
			offset_valid = value.is_valid_float()
			if offset_valid:
				offset_x = float(value)
				offset_valid = is_finite(offset_x) and absf(offset_x) <= 2.0
		elif arg.begins_with("--speeds="):
			var requested := arg.trim_prefix("--speeds=").split(",")
			speeds.clear()
			for item in requested:
				if item.is_valid_float() and float(item) >= 0.5 and float(item) <= 6.0:
					speeds.append(float(item))
				else:
					speeds.clear()
					break
	call_deferred("_setup")


func _setup() -> void:
	if route_path not in ["straight", "diagonal", "winding"] or (route_path != "straight" and absf(offset_x) > 0.6) or not offset_valid or speeds.is_empty() or mode not in ["default", "off"] or view not in ["rear", "side", "low"] or suite not in ["route", "film"] or not path.is_absolute_path():
		printerr("Expected --mode=default|off --view=rear|side|low --suite=route|film --path=straight|diagonal|winding --speeds=1.8,4.8,6.0 --offset-x=0 --out=/absolute/file.jsonl")
		quit(2)
		return
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 1
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	output = FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		printerr("Cannot open trace: ", path)
		quit(2)
		return
	print("[AUDIT] Loading New Chibi Gym")
	if change_scene_to_file(GYM) != OK:
		printerr("Cannot load New Chibi Gym")
		quit(2)
		return
	while current_scene == null or current_scene.scene_file_path != GYM:
		await process_frame
	print("[AUDIT] Gym loaded")
	player = current_scene.get_node("Player") as ChibiPlayer
	actor = player.chibi
	modifier = player._animation_presenter.pose_modifier
	receiver = modifier.receiver
	course = current_scene.find_child("FootplantCourse", true, false) as Node3D
	if course == null:
		printerr("Missing FootplantCourse")
		quit(2)
		return
	deck_shape = current_scene.get_node("RooftopDeck/MainDeck/CollisionShape3D") as CollisionShape3D
	vertices = COURSE.surface_vertices()
	indices = COURSE.surface_indices()
	player.set_physics_process(false)
	player._animation_presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF if mode == "off" else ChibiPosePreset.default_ground_foot_mode()
	# Physics-space transforms keep measurements tied to the actual simulation tick.
	modifier.use_physics_interpolation = false
	actor.reset_to(_start_transform())
	camera = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(camera)
	camera.current = true
	var overlay := CanvasLayer.new()
	root.add_child(overlay)
	caption = Label.new()
	caption.position = Vector2(24, 20)
	caption.add_theme_font_size_override("font_size", 22)
	caption.add_theme_color_override("font_shadow_color", Color.BLACK)
	caption.add_theme_constant_override("shadow_offset_x", 2)
	caption.add_theme_constant_override("shadow_offset_y", 2)
	overlay.add_child(caption)
	var driver := Driver.new()
	driver.process_physics_priority = -1000
	driver.step = _drive
	root.add_child(driver)
	modifier.modification_processed.connect(_sample)
	_write({"type": "metadata", "mode": mode, "suite": suite, "view": view, "offset_x": offset_x, "path": route_path,
		"physics_hz": 60, "renderer": RenderingServer.get_current_rendering_method(),
		"display": DisplayServer.get_name(), "viewport": [root.size.x, root.size.y]})


func _drive() -> void:
	if finished:
		return
	total_ticks += 1
	if total_ticks > 6000:
		printerr("Footplant route timed out in ", stage)
		output.close()
		finished = true
		quit(1)
		return
	stage_ticks += 1
	var z := actor.global_position.z
	var direction := Vector3.ZERO
	var facing := Vector3.ZERO
	var jump := false
	var speed: float = speeds[speed_index]
	# Match the player's keyboard sprint speed for the run pass.
	actor.jog_speed = maxf(4.8, speed)
	match stage:
		"warmup":
			if not _at_start():
				_recover_start()
				return
			if stage_ticks >= 12:
				_stage("approach")
		"approach":
			# The level can reset the player after the last warmup tick.
			if stage_ticks == 1 and not _at_start():
				_recover_start()
				return
			direction = _route_direction(-1.0, speed)
			# Include braking distance and a tick of input latency.
			if z <= MIDCOURSE_Z + speed * speed / (2.0 * actor.ground_braking) + speed / 60.0:
				_stage("brake")
				direction = Vector3.ZERO
		"brake":
			if stage_ticks >= 48:
				if suite == "film":
					_finish()
				else:
					_stage("onward")
		"onward":
			direction = _route_direction(-1.0, speed)
			if z <= FAR_Z + speed * speed / (2.0 * actor.ground_braking) + speed / 60.0:
				_stage("far_brake")
				direction = Vector3.ZERO
		"far_brake":
			if stage_ticks >= 30:
				_stage("turn")
		"turn":
			facing = Vector3.BACK
			if stage_ticks >= 40:
				_stage("reverse")
		"reverse":
			direction = _route_direction(1.0, speed)
			if z >= 15.5 and actor.is_on_floor():
				jump = true
				_stage("return_jump")
		"return_jump":
			direction = _route_direction(1.0, speed)
			if z >= 24.4 - speed * speed / (2.0 * actor.ground_braking) - speed / 60.0:
				_stage("near_brake")
				direction = Vector3.ZERO
		"near_brake":
			if stage_ticks >= 30:
				_stage("recover")
		"recover":
			if stage_ticks >= 30:
				speed_index += 1
				if speed_index >= speeds.size():
					_finish()
				else:
					start_recoveries = 0
					actor.reset_to(_start_transform())
					_stage("warmup")
	if finished:
		return
	actor.set_intent(direction, jump, false, facing)
	_update_view()


func _start_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(_path_x(START.z), START.y, START.z))


func _at_start() -> bool:
	var delta := actor.global_position - _start_transform().origin
	return Vector2(delta.x, delta.z).length() <= 0.15 and absf(delta.y) <= 0.5


func _recover_start() -> void:
	start_recoveries += 1
	_write({"type": "start_recovery", "attempt": start_recoveries,
		"position": _v(actor.global_position), "physics_frame": Engine.get_physics_frames()})
	if start_recoveries > 3:
		printerr("Footplant actor failed to remain at the route start")
		output.close()
		finished = true
		quit(1)
		return
	actor.reset_to(_start_transform())
	actor.set_intent(Vector3.ZERO, false)
	_stage("warmup")


# Curves begin after the flat entry and finish before the opposite apron.
# The same world-space curve is sampled in reverse on the return.
func _path_x(z: float) -> float:
	if route_path == "straight":
		return offset_x
	var t := clampf((22.5 - z) / 10.0, 0.0, 1.0)
	if route_path == "diagonal":
		return offset_x + lerpf(-0.95, 0.95, smoothstep(0.0, 1.0, t))
	return offset_x + 1.05 * sin(3.0 * PI * t) * sin(PI * t)


func _route_direction(z_sign: float, speed: float) -> Vector3:
	if route_path == "straight":
		return Vector3(0, 0, z_sign) * (speed / actor.jog_speed)
	var lookahead := 0.65
	var target_x := _path_x(actor.global_position.z + z_sign * lookahead)
	var lateral := target_x - actor.global_position.x
	return Vector3(lateral, 0, z_sign * lookahead).normalized() * (speed / actor.jog_speed)


func _stage(next: String) -> void:
	stage = next
	stage_ticks = 0
	previous.clear()
	_write({"type": "event", "stage": stage, "speed_requested": speeds[speed_index],
		"physics_frame": Engine.get_physics_frames(), "process_frame": Engine.get_process_frames(),
		"position": _v(actor.global_position)})


func _update_view() -> void:
	if camera == null:
		return
	# Fixed world-side views keep the same section visible during the turn.
	var focus := actor.global_position + Vector3.UP * 0.72
	var offset := Vector3(0, 0.35, 2.3)
	if view == "side":
		offset = Vector3(2.3, 0.35, 0)
	elif view == "low":
		focus = actor.global_position + Vector3.UP * 0.28
		offset = Vector3(1.8, 0.12, 0.65)
	camera.global_position = focus + offset
	camera.look_at(focus)
	caption.text = "New Chibi   %s   %s   %.1f m/s   %s   %03d" % [mode, view, speeds[speed_index], stage, stage_ticks]
	if not is_zero_approx(offset_x):
		caption.text += "   x=%+.2f" % offset_x
	if route_path != "straight":
		caption.text += "   %s" % route_path


func _sample() -> void:
	var frame := Engine.get_physics_frames()
	if finished or actor == null or frame == last_frame:
		return
	if last_frame >= 0 and frame > last_frame + 1:
		counts.sample_frame_gaps += frame - last_frame - 1
	last_frame = frame
	var state := actor.snapshot()
	var feet := {}
	var normals: Array[Vector3] = []
	for slot: StringName in SLOTS:
		var contact := modifier.measure_slot_contact_world(slot)
		var target := receiver.slot_effective_target(slot)
		var loaded := receiver.is_slot_loaded(slot)
		var foot := {"valid": contact.get("valid", false), "loaded": loaded,
			"state": str(receiver.slot_state(slot)), "weight": receiver.slot_weight(slot),
			"token": receiver.slot_token(slot)}
		if target != null:
			foot["source"] = str(ShSupportTarget.Source.keys()[int(target.source)])
			foot["support_id"] = target.support_id
		if contact.get("valid", false):
			var sole: Vector3 = contact.position
			foot["sole"] = _v(sole)
			var face := _face_at(sole)
			if face.is_empty():
				foot["face"] = -1
				if loaded:
					counts.face_missing += 1
			else:
				var normal: Vector3 = face.normal
				var plane_point: Vector3 = face.point
				var height := (sole - plane_point).dot(normal)
				foot["face"] = face.index
				foot["normal"] = _v(normal)
				foot["sole_height_m"] = height
				foot["surface"] = face.surface
				var sole_transform: Transform3D = contact.transform
				foot["sole_normal_error_deg"] = rad_to_deg(sole_transform.basis.y.normalized().angle_to(normal))
				foot["over_3cm"] = loaded and absf(height) > 0.03
				foot["over_3deg"] = loaded and float(foot["sole_normal_error_deg"]) > 3.0
				if loaded:
					normals.append(normal)
					if absf(height) > 0.03:
						counts.over_3cm += 1
			if target != null and target.get_support() != null:
				var anchor := target.resolve_world_transform(false)
				var anchor_face := _face_at(anchor.origin)
				if not anchor_face.is_empty():
					var anchor_normal: Vector3 = anchor_face.normal
					var anchor_point: Vector3 = anchor_face.point
					foot["target_normal_error_deg"] = rad_to_deg(anchor.basis.y.normalized().angle_to(anchor_normal))
					foot["target_plane_error_m"] = (anchor.origin - anchor_point).dot(anchor_normal)
				foot["sole_target_error_m"] = sole.distance_to(anchor.origin)
				var support := target.get_support()
				var local := support.global_transform.affine_inverse() * sole
				foot["support_local_sole"] = _v(local)
				var old: Dictionary = previous.get(slot, {})
				if loaded and old.get("loaded", false) and old.get("support_id", 0) == target.support_id and old.get("token", 0) == target.token:
					var delta: Vector3 = local - (old.local as Vector3)
					foot["support_drift_m"] = Vector2(delta.x, delta.z).length()
					var right_local := (support.global_basis.inverse() * state.facing.cross(Vector3.UP)).normalized()
					foot["support_lateral_drift_m"] = absf(delta.dot(right_local))
				previous[slot] = {"local": local, "loaded": loaded, "support_id": target.support_id, "token": target.token}
			else:
				previous.erase(slot)
		else:
			counts.missing_sole_samples += 1
			if loaded:
				counts.missing_loaded += 1
		if loaded:
			var side := "left" if slot == ShSupportTarget.SLOT_LEFT_FOOT else "right"
			counts["loaded_" + side + "_ticks"] += 1
			if foot.get("over_3deg", false):
				counts["over_3deg_" + side + "_ticks"] += 1
		feet[str(slot)] = foot
	var left: Dictionary = feet[str(ShSupportTarget.SLOT_LEFT_FOOT)]
	var right: Dictionary = feet[str(ShSupportTarget.SLOT_RIGHT_FOOT)]
	var simultaneous: bool = left.loaded and right.loaded
	var distinct_faces: bool = simultaneous and int(left.get("face", -1)) != -1 and int(right.get("face", -1)) != -1 and left.face != right.face
	if simultaneous:
		counts.simultaneous_loaded_ticks += 1
	if distinct_faces:
		counts.distinct_face_ticks += 1
	var distinct := normals.size() == 2 and normals[0].dot(normals[1]) < cos(deg_to_rad(3.0))
	if distinct:
		counts.distinct_normal_ticks += 1
	counts.samples += 1
	_write({"type": "sample", "stage": stage, "stage_tick": stage_ticks,
		"physics_frame": frame, "process_frame": Engine.get_process_frames(),
		"speed_requested": speeds[speed_index], "position": _v(actor.global_position),
		"velocity": _v(actor.velocity), "facing": _v(state.facing), "speed": state.speed,
		"grounded": state.grounded, "just_jumped": state.just_jumped,
		"vertical_speed": state.vertical_speed, "stride_phase": player._animation_presenter._stride_state.phase,
		"simultaneous_loaded": simultaneous, "distinct_faces": distinct_faces,
		"distinct_normals": distinct, "feet": feet})


func _face_at(world_point: Vector3) -> Dictionary:
	var p := course.global_transform.affine_inverse() * world_point
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var ac := Vector2(c.x - a.x, c.z - a.z)
		var ap := Vector2(p.x - a.x, p.z - a.z)
		var det := ab.cross(ac)
		if absf(det) < 0.000001:
			continue
		var u := ap.cross(ac) / det
		var v := ab.cross(ap) / det
		if u < -0.0001 or v < -0.0001 or u + v > 1.0001:
			continue
		var wa := course.global_transform * a
		var wb := course.global_transform * b
		var wc := course.global_transform * c
		var normal := (wb - wa).cross(wc - wa).normalized()
		if normal.y < 0:
			normal = -normal
		return {"index": floori(float(i) / 3.0), "normal": normal, "point": wa, "surface": "triangle"}
	# Outside the strip, evaluate the independently authored main deck box top.
	if deck_shape != null and deck_shape.shape is BoxShape3D:
		var local := deck_shape.global_transform.affine_inverse() * world_point
		var half := (deck_shape.shape as BoxShape3D).size * 0.5
		if absf(local.x) <= half.x and absf(local.z) <= half.z:
			return {"index": -2, "normal": deck_shape.global_basis.y.normalized(),
				"point": deck_shape.global_transform * Vector3(0, half.y, 0), "surface": "deck"}
	return {}


func _v(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _write(row: Dictionary) -> void:
	if output != null:
		output.store_line(JSON.stringify(row))


func _finish() -> void:
	finished = true
	_write({"type": "summary", "counts": counts})
	output.close()
	print("Footplant audit: ", counts, " -> ", path)
	quit()
