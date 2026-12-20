extends SceneTree
## Matched locomotion film and physics trace. Launch through tools/launch.gd.
## --mode=default|off --view=rear|side --out=/absolute/trace.jsonl

const PLAYER := preload("res://features/character/chibi_player.tscn")
const SLOTS := [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]
const STAGES := [
	{"name": "settle", "ticks": 60, "speed": 0.0, "heading": 0.0},
	{"name": "walk", "ticks": 120, "speed": 1.8, "heading": 0.0},
	{"name": "jog", "ticks": 120, "speed": 3.2, "heading": 0.0},
	{"name": "run", "ticks": 120, "speed": 4.8, "heading": 0.0},
	{"name": "jog_down", "ticks": 100, "speed": 3.2, "heading": 0.0},
	{"name": "walk_down", "ticks": 100, "speed": 1.8, "heading": 0.0},
	{"name": "brake", "ticks": 70, "speed": 0.0, "heading": 0.0},
	{"name": "turn", "ticks": 100, "speed": 3.2, "heading": 90.0},
	{"name": "diagonal", "ticks": 100, "speed": 3.2, "heading": 135.0},
	{"name": "cut", "ticks": 100, "speed": 4.8, "heading": -45.0},
	{"name": "jump", "ticks": 110, "speed": 3.2, "heading": -45.0},
	{"name": "stop", "ticks": 70, "speed": 0.0, "heading": -45.0},
]

class Driver extends Node:
	var advance: Callable
	var view: Callable

	func _physics_process(_delta: float) -> void:
		advance.call()

	func _process(_delta: float) -> void:
		view.call()

var mode := "default"
var view := "rear"
var path := ""
var player: ChibiPlayer
var actor: ShCharacter3D
var presenter: ChibiAnimationPresenter
var modifier: ShPoseModifier3D
var camera: Camera3D
var caption: Label
var output: FileAccess
var stage_index := 0
var tick := 0
var total := 0
var last_frame := -1
var done := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--view="):
			view = arg.trim_prefix("--view=")
		elif arg.begins_with("--out="):
			path = arg.trim_prefix("--out=")
	call_deferred("_setup")


func _setup() -> void:
	if mode not in ["default", "off"] or view not in ["rear", "side"] or not path.is_absolute_path():
		printerr("Expected --mode=default|off --view=rear|side --out=/absolute/trace.jsonl")
		quit(2)
		return
	Engine.physics_ticks_per_second = 60
	Engine.max_physics_steps_per_frame = 1
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	output = FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		printerr("Cannot open ", path)
		quit(2)
		return
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	world.add_child(floor_body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(500, 1, 500)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(500, 500)
	floor_mesh.mesh = plane
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
varying vec3 world_position;
void vertex() { world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 grid = abs(fract(world_position.xz / 2.0 + 0.5) - 0.5);
	float line = 1.0 - smoothstep(0.007, 0.016, min(grid.x, grid.y));
	float tile = mod(floor(world_position.x / 2.0 + 0.5) + floor(world_position.z / 2.0 + 0.5), 2.0);
	ALBEDO = mix(mix(vec3(0.24, 0.36, 0.29), vec3(0.28, 0.40, 0.32), tile), vec3(0.48, 0.55, 0.43), line);
	ROUGHNESS = 1.0;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	floor_mesh.material_override = material
	world.add_child(floor_mesh)
	var environment := WorldEnvironment.new()
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color(0.55, 0.72, 0.84)
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color(0.85, 0.90, 1.0)
	sky.ambient_light_energy = 0.75
	environment.environment = sky
	world.add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	world.add_child(sun)
	player = PLAYER.instantiate() as ChibiPlayer
	player.capture_pointer_on_ready = false
	world.add_child(player)
	player.set_physics_process(false)
	player.set_process(false)
	actor = player.chibi
	presenter = player._animation_presenter
	presenter.face_travel = true
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF if mode == "off" else ChibiPosePreset.default_ground_foot_mode()
	modifier = presenter.pose_modifier
	modifier.use_physics_interpolation = false
	camera = Camera3D.new()
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(camera)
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
	driver.advance = _drive
	driver.view = _update_view
	root.add_child(driver)
	modifier.modification_processed.connect(_sample)
	_write({"type": "metadata", "mode": mode, "view": view, "physics_hz": 60,
		"renderer": RenderingServer.get_current_rendering_method(), "display": DisplayServer.get_name(),
		"viewport": [root.size.x, root.size.y], "face_travel": presenter.face_travel})


func _drive() -> void:
	if done:
		return
	if tick >= int(STAGES[stage_index].ticks):
		tick = 0
		stage_index += 1
		if stage_index == STAGES.size():
			done = true
			_write({"type": "summary", "ticks": total, "last_sample_frame": last_frame})
			output.close()
			print("Gait audit complete: ", path)
			quit()
			return
	var stage: Dictionary = STAGES[stage_index]
	if tick == 0:
		_write({"type": "event", "stage": stage.name, "physics_frame": Engine.get_physics_frames(),
			"process_frame": Engine.get_process_frames(), "speed_requested": stage.speed,
			"heading_deg": stage.heading, "position": _v(actor.global_position)})
	var direction := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(float(stage.heading)))
	var magnitude := float(stage.speed) / actor.jog_speed
	var jump: bool = stage.name == "jump" and tick == 0
	actor.set_intent(direction * magnitude, jump)
	tick += 1
	total += 1


func _update_view() -> void:
	if camera == null or actor == null:
		return
	var facing := actor.snapshot().facing
	if facing.is_zero_approx():
		facing = Vector3.FORWARD
	var offset := -facing * 3.1 if view == "rear" else facing.cross(Vector3.UP) * 3.1
	var focus := actor.global_position + Vector3.UP * 0.72
	camera.global_position = focus + offset + Vector3.UP * 0.3
	camera.look_at(focus)
	var index := mini(stage_index, STAGES.size() - 1)
	caption.text = "Chibi  %s  %s  %s  %.1f m/s  frame %04d" % [
		mode, view, STAGES[index].name, actor.snapshot().speed, total]


func _sample() -> void:
	var frame := Engine.get_physics_frames()
	if done or total == 0 or actor == null or frame == last_frame:
		return
	last_frame = frame
	var state := actor.snapshot()
	var feet := {}
	for slot: StringName in SLOTS:
		var contact := modifier.measure_slot_contact_world(slot)
		var foot := {"valid": contact.get("valid", false), "loaded": modifier.receiver.is_slot_loaded(slot),
			"weight": modifier.receiver.slot_weight(slot), "state": str(modifier.receiver.slot_state(slot))}
		if contact.get("valid", false):
			var sole: Transform3D = contact.transform
			foot["sole"] = _v(sole.origin)
			foot["height_m"] = sole.origin.y
			foot["normal"] = _v(sole.basis.y.normalized())
			foot["rotation"] = _q(sole.basis.get_rotation_quaternion())
		feet[str(slot)] = foot
	var bones := {}
	var skeleton := modifier.get_skeleton()
	if skeleton != null:
		for bone_name in ["pelvis", "spine_01", "spine_02", "thigh_l", "calf_l", "foot_l",
				"thigh_r", "calf_r", "foot_r", "upperarm_l", "upperarm_r"]:
			var idx := skeleton.find_bone(bone_name)
			if idx >= 0:
				var pose := skeleton.get_bone_global_pose(idx)
				bones[bone_name] = {"position": _v(pose.origin),
					"rotation": _q(pose.basis.get_rotation_quaternion())}
	var stage: Dictionary = STAGES[mini(stage_index, STAGES.size() - 1)]
	_write({"type": "sample", "stage": stage.name, "stage_tick": tick - 1, "physics_frame": frame,
		"process_frame": Engine.get_process_frames(), "speed_requested": stage.speed,
		"speed": state.speed, "position": _v(actor.global_position), "velocity": _v(actor.velocity),
		"facing": _v(state.facing), "grounded": state.grounded, "just_jumped": state.just_jumped,
		"vertical_speed": state.vertical_speed, "stride_phase": presenter._stride_state.phase,
		"phase_total": presenter._stride_state.phase_total, "lean": [
			presenter._stride_state.lean.x, presenter._stride_state.lean.y],
		"support": presenter._stride_state.support, "braking": presenter._stride_state.braking,
		"feet": feet, "bones_skeleton_space": bones})


func _v(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _q(q: Quaternion) -> Array:
	return [q.x, q.y, q.z, q.w]


func _write(row: Dictionary) -> void:
	output.store_line(JSON.stringify(row))
